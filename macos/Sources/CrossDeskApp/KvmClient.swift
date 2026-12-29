import AppKit
import CoreGraphics
import CrossDeskCore

/// Native macOS KVM & Bidirectional Clipboard engine.
/// Injects hardware-grade mouse, scroll, and keyboard events via CoreGraphics (`CGEventSource`),
/// enforces per-display physical edge boundaries, and syncs `NSPasteboard.general` without echo loops.
final class KvmClient {
    var onSendCommand: ((WireOutboundCommand) -> Void)?
    var onRemoteActiveChanged: ((Bool) -> Void)?

    private let eventSource: CGEventSource?
    private var kvmConfig: KVMConfig
    private var sharedMonitorConfig: SharedMonitorConfig
    private let isDemo: Bool

    private(set) var isRemoteActive: Bool = false
    private(set) var activeDisplay: ActiveMacDisplay = .builtIn
    private var cursorX: Double = 0
    private var cursorY: Double = 0

    // Anti-stuck-key / button tracking
    private var pressedKeys: Set<UInt16> = []
    private var pressedModifierKeys: Set<UInt16> = []
    private var pressedButtons: Set<UInt8> = []
    private var capsLockActive: Bool = false
    private var inheritedEnterModifiers: KvmModifierBit = []

    // Multi-click (double/triple-click) tracking
    private var lastClickTime: TimeInterval = 0
    private var lastClickPos: CGPoint = .zero
    private var lastClickButton: UInt8 = 255
    private var clickCount: Int = 1

    // Bidirectional clipboard sync state (anti-echo)
    private var sessionConnected: Bool = false
    private var clipboardTimer: Timer?
    private var lastKnownChangeCount: Int = NSPasteboard.general.changeCount
    private var lastRemoteClipboardText: String?
    private var outboundClipboardSeq: UInt32 = 0

    // Apple IOLLEvent.h device-dependent modifier masks (left vs right keys)
    private static let nxDeviceLCtlMask: UInt64   = 0x0000_0001
    private static let nxDeviceLShiftMask: UInt64 = 0x0000_0002
    private static let nxDeviceRShiftMask: UInt64 = 0x0000_0004
    private static let nxDeviceLCmdMask: UInt64   = 0x0000_0008
    private static let nxDeviceRCmdMask: UInt64   = 0x0000_0010
    private static let nxDeviceLAltMask: UInt64   = 0x0000_0020
    private static let nxDeviceRAltMask: UInt64   = 0x0000_0040
    private static let nxDeviceRCtlMask: UInt64   = 0x0000_2000

    init(
        kvmConfig: KVMConfig = KVMConfig(),
        sharedMonitorConfig: SharedMonitorConfig = SharedMonitorConfig(),
        demo: Bool = false
    ) {
        self.kvmConfig = kvmConfig
        self.sharedMonitorConfig = sharedMonitorConfig
        self.isDemo = demo
        self.eventSource = demo ? nil : CGEventSource(stateID: .hidSystemState)
    }

    deinit {
        clipboardTimer?.invalidate()
    }

    func updateConfig(kvm: KVMConfig, sharedMonitor: SharedMonitorConfig) {
        self.kvmConfig = kvm
        self.sharedMonitorConfig = sharedMonitor
        updateClipboardTimer()
    }

    func setSessionConnected(_ connected: Bool) {
        guard sessionConnected != connected else {
            updateClipboardTimer()
            return
        }
        sessionConnected = connected
        if !connected {
            resetRemoteInput()
            lastRemoteClipboardText = nil
        }
        updateClipboardTimer()
    }

    func resetSession() {
        sessionConnected = false
        resetRemoteInput()
        lastRemoteClipboardText = nil
        clipboardTimer?.invalidate()
        clipboardTimer = nil
    }

    func resetRemoteInput() {
        releaseAllInputs()
        setRemoteActive(false)
    }

    func resyncCursorFromSystem() {
        guard isRemoteActive, let pos = CGEvent(source: nil)?.location else { return }
        if let sh = sharedDisplayRect(),
           pos.x >= sh.minX && pos.x < sh.maxX && pos.y >= sh.minY && pos.y < sh.maxY {
            activeDisplay = .shared
        } else {
            activeDisplay = .builtIn
        }
        cursorX = Double(pos.x)
        cursorY = Double(pos.y)
    }

    // MARK: - Inbound KVM Event Dispatch

    func handle(_ event: KvmEvent, allowInput: Bool) {
        switch event {
        case .clipboardText(let seq, let text):
            handleClipboardText(seq: seq, text: text)

        case .leaveMac:
            releaseAllInputs()
            setRemoteActive(false)

        case .releaseAll:
            releaseAllInputs()

        case .enterMac(let entryEdge, let normY, let modifiers):
            guard allowInput else { return }
            handleEnterMac(entryEdge: entryEdge, normY: normY, modifiers: modifiers)

        case .mouseMoveRelative(let dx, let dy):
            guard allowInput else { return }
            handleMouseMoveRelative(dx: dx, dy: dy)

        case .mouseButton(let button, let pressed):
            if !allowInput {
                if !pressed && pressedButtons.contains(button) {
                    postMouseButton(button: button, pressed: false, clickState: 1)
                    pressedButtons.remove(button)
                }
                return
            }
            handleMouseButton(button: button, pressed: pressed)

        case .mouseWheel(let deltaX, let deltaY):
            guard allowInput else { return }
            handleMouseWheel(deltaX: deltaX, deltaY: deltaY)

        case .keyEvent(let scanCode, let extended, let pressed, let isRepeat):
            if !allowInput {
                if !pressed, let mapped = KeyCodeMap.mapKey(
                    scanCode: scanCode,
                    extended: extended,
                    swapCtrlCmd: kvmConfig.swapMacCtrlCmd
                ), pressedKeys.contains(mapped.keyCode) {
                    releaseSingleKey(mapped.keyCode, modifierBit: mapped.modifierBit)
                }
                return
            }
            handleKeyEvent(scanCode: scanCode, extended: extended, pressed: pressed, isRepeat: isRepeat)
        }
    }

    // MARK: - Display Bounds Helpers

    private func builtInDisplayRect() -> KvmDisplayRect {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        CGGetOnlineDisplayList(16, &ids, &count)
        let builtInID = ids.prefix(Int(count)).first(where: {
            CGDisplayIsBuiltin($0) != 0 && CGDisplayIsActive($0) != 0
        }) ?? CGMainDisplayID()
        let b = CGDisplayBounds(builtInID)
        return KvmDisplayRect(
            minX: Double(b.minX),
            minY: Double(b.minY),
            width: Double(b.width),
            height: Double(b.height)
        )
    }

    private func sharedDisplayRect() -> KvmDisplayRect? {
        guard let id = DisplayManager.resolveSharedDisplay(config: sharedMonitorConfig),
              CGDisplayIsActive(id) != 0,
              CGDisplayIsInMirrorSet(id) == 0 else {
            return nil
        }
        let b = CGDisplayBounds(id)
        guard b.width > 0, b.height > 0 else { return nil }
        return KvmDisplayRect(
            minX: Double(b.minX),
            minY: Double(b.minY),
            width: Double(b.width),
            height: Double(b.height)
        )
    }

    private func setRemoteActive(_ active: Bool) {
        guard isRemoteActive != active else { return }
        isRemoteActive = active
        onRemoteActiveChanged?(active)
    }

    // MARK: - Enter / Mouse Motion / Click / Wheel

    private func handleEnterMac(entryEdge: UInt8, normY: UInt16, modifiers: UInt16) {
        releaseAllInputs()

        var inherited: KvmModifierBit = []
        if (modifiers & (1 << 0)) != 0 { inherited.insert(.shift) }
        if (modifiers & (1 << 1)) != 0 {
            inherited.insert(kvmConfig.swapMacCtrlCmd ? .command : .control)
        }
        if (modifiers & (1 << 2)) != 0 { inherited.insert(.option) }
        if (modifiers & (1 << 3)) != 0 {
            inherited.insert(kvmConfig.swapMacCtrlCmd ? .control : .command)
        }
        capsLockActive = (modifiers & (1 << 4)) != 0
        inheritedEnterModifiers = inherited

        let builtIn = builtInDisplayRect()
        let shared = sharedDisplayRect()
        let entry = KvmEdgeTopology.computeEntryPoint(
            entryEdge: entryEdge,
            normY: normY,
            builtIn: builtIn,
            shared: shared
        )
        activeDisplay = entry.display
        cursorX = entry.x
        cursorY = entry.y
        setRemoteActive(true)

        let pt = CGPoint(x: cursorX, y: cursorY)
        CGWarpMouseCursorPosition(pt)
        CGAssociateMouseAndMouseCursorPosition(boolean_t(1))

        if let ev = CGEvent(
            mouseEventSource: eventSource,
            mouseType: .mouseMoved,
            mouseCursorPosition: pt,
            mouseButton: .left
        ) {
            ev.flags = currentCGEventFlags()
            ev.post(tap: .cghidEventTap)
        }
    }

    private func handleMouseMoveRelative(dx: Int16, dy: Int16) {
        guard isRemoteActive else { return }

        let sens = KVMConfig.clampSensitivity(kvmConfig.mouseSensitivity)
        let scaledDX = Double(dx) * sens
        let scaledDY = Double(dy) * sens

        let bounds: KvmDisplayRect
        switch activeDisplay {
        case .builtIn:
            bounds = builtInDisplayRect()
        case .shared:
            if let sh = sharedDisplayRect() {
                bounds = sh
            } else {
                // Shared display became inactive mid-session; seamlessly fall back to built-in.
                activeDisplay = .builtIn
                bounds = builtInDisplayRect()
                cursorX = min(max(cursorX, bounds.minX), bounds.maxX - 1.0)
                cursorY = min(max(cursorY, bounds.minY), bounds.maxY - 1.0)
            }
        }

        let step = KvmEdgeTopology.stepCursor(
            activeDisplay: activeDisplay,
            currentX: cursorX,
            currentY: cursorY,
            dx: scaledDX,
            dy: scaledDY,
            bounds: bounds,
            cornerSize: kvmConfig.switchCornerSize
        )

        switch step {
        case .returnToWindows(let exitEdge, let normY):
            releaseAllInputs()
            setRemoteActive(false)
            onSendCommand?(.returnToWindows(exitEdge: exitEdge, normY: normY))

        case .moved(let nextX, let nextY):
            cursorX = nextX
            cursorY = nextY
            let pt = CGPoint(x: cursorX, y: cursorY)
            let (eventType, mouseButton, buttonNumber) = moveEventDescriptor()
            if let ev = CGEvent(
                mouseEventSource: eventSource,
                mouseType: eventType,
                mouseCursorPosition: pt,
                mouseButton: mouseButton
            ) {
                if let btnNum = buttonNumber {
                    ev.setIntegerValueField(.mouseEventButtonNumber, value: Int64(btnNum))
                }
                ev.setIntegerValueField(.mouseEventDeltaX, value: Int64(scaledDX.rounded()))
                ev.setIntegerValueField(.mouseEventDeltaY, value: Int64(scaledDY.rounded()))
                ev.flags = currentCGEventFlags()
                ev.post(tap: .cghidEventTap)
            }
        }
    }

    private func moveEventDescriptor() -> (CGEventType, CGMouseButton, UInt8?) {
        if pressedButtons.contains(0) {
            return (.leftMouseDragged, .left, nil)
        }
        if pressedButtons.contains(1) {
            return (.rightMouseDragged, .right, nil)
        }
        if pressedButtons.contains(2) {
            return (.otherMouseDragged, .center, 2)
        }
        if pressedButtons.contains(3), let btn = CGMouseButton(rawValue: 3) {
            return (.otherMouseDragged, btn, 3)
        }
        if pressedButtons.contains(4), let btn = CGMouseButton(rawValue: 4) {
            return (.otherMouseDragged, btn, 4)
        }
        return (.mouseMoved, .left, nil)
    }

    private func handleMouseButton(button: UInt8, pressed: Bool) {
        if !isRemoteActive {
            if !pressed && pressedButtons.contains(button) {
                postMouseButton(button: button, pressed: false, clickState: 1)
                pressedButtons.remove(button)
            }
            return
        }

        if pressed {
            let now = ProcessInfo.processInfo.systemUptime
            let interval = NSEvent.doubleClickInterval
            let dist = hypot(cursorX - lastClickPos.x, cursorY - lastClickPos.y)
            if button == lastClickButton && (now - lastClickTime) <= interval && dist <= 4.0 {
                clickCount = (clickCount >= 3) ? 1 : (clickCount + 1)
            } else {
                clickCount = 1
            }
            lastClickTime = now
            lastClickPos = CGPoint(x: cursorX, y: cursorY)
            lastClickButton = button
            pressedButtons.insert(button)
        } else {
            pressedButtons.remove(button)
        }

        postMouseButton(button: button, pressed: pressed, clickState: clickCount)
    }

    private func postMouseButton(button: UInt8, pressed: Bool, clickState: Int) {
        let pt = CGPoint(x: cursorX, y: cursorY)
        let eventType: CGEventType
        let cgButton: CGMouseButton
        switch button {
        case 0:
            eventType = pressed ? .leftMouseDown : .leftMouseUp
            cgButton = .left
        case 1:
            eventType = pressed ? .rightMouseDown : .rightMouseUp
            cgButton = .right
        case 2:
            eventType = pressed ? .otherMouseDown : .otherMouseUp
            cgButton = .center
        case 3, 4:
            guard let extra = CGMouseButton(rawValue: UInt32(button)) else { return }
            eventType = pressed ? .otherMouseDown : .otherMouseUp
            cgButton = extra
        default:
            return
        }

        guard let ev = CGEvent(
            mouseEventSource: eventSource,
            mouseType: eventType,
            mouseCursorPosition: pt,
            mouseButton: cgButton
        ) else { return }

        ev.setIntegerValueField(.mouseEventClickState, value: Int64(max(1, clickState)))
        if button >= 2 {
            ev.setIntegerValueField(.mouseEventButtonNumber, value: Int64(button))
        }
        ev.flags = currentCGEventFlags()
        ev.post(tap: .cghidEventTap)
    }

    private func handleMouseWheel(deltaX: Int16, deltaY: Int16) {
        guard isRemoteActive else { return }
        guard deltaX != 0 || deltaY != 0 else { return }

        // Win32 wheel uses 120 units per detent; map 1 detent to ~42 px for smooth scrolling
        // while preserving sub-detent deltas from high-resolution scroll wheels.
        let pixelsPerWinUnit = 42.0 / 120.0

        var py = Int32((Double(deltaY) * pixelsPerWinUnit).rounded())
        if deltaY != 0 && py == 0 {
            py = deltaY > 0 ? 1 : -1
        }
        var px = Int32((Double(deltaX) * pixelsPerWinUnit).rounded())
        if deltaX != 0 && px == 0 {
            px = deltaX > 0 ? 1 : -1
        }

        let wheel1: Int32 = kvmConfig.naturalScroll ? -py : py
        let wheel2: Int32 = kvmConfig.naturalScroll ? px : -px

        guard let ev = CGEvent(
            scrollWheelEvent2Source: eventSource,
            units: .pixel,
            wheelCount: 2,
            wheel1: wheel1,
            wheel2: wheel2,
            wheel3: 0
        ) else { return }

        ev.flags = currentCGEventFlags()
        ev.post(tap: .cghidEventTap)
    }

    // MARK: - Keyboard Injection & Modifier State

    private func handleKeyEvent(scanCode: UInt16, extended: Bool, pressed: Bool, isRepeat: Bool) {
        guard let mapped = KeyCodeMap.mapKey(
            scanCode: scanCode,
            extended: extended,
            swapCtrlCmd: kvmConfig.swapMacCtrlCmd
        ) else { return }

        if !isRemoteActive {
            if !pressed && pressedKeys.contains(mapped.keyCode) {
                releaseSingleKey(mapped.keyCode, modifierBit: mapped.modifierBit)
            }
            return
        }

        if let modBit = mapped.modifierBit {
            if modBit == .capsLock {
                if pressed {
                    guard !isRepeat else { return }
                    capsLockActive.toggle()
                    pressedKeys.insert(mapped.keyCode)
                } else {
                    pressedKeys.remove(mapped.keyCode)
                }
                postFlagsChanged(keyCode: mapped.keyCode, pressed: pressed)
                return
            }

            if pressed && isRepeat {
                return
            }
            if pressed {
                pressedModifierKeys.insert(mapped.keyCode)
                pressedKeys.insert(mapped.keyCode)
            } else {
                pressedModifierKeys.remove(mapped.keyCode)
                pressedKeys.remove(mapped.keyCode)
            }
            // Explicit modifier key event supersedes any inherited bit from EnterMac.
            inheritedEnterModifiers.remove(modBit)
            postFlagsChanged(keyCode: mapped.keyCode, pressed: pressed)
            return
        }

        if pressed {
            pressedKeys.insert(mapped.keyCode)
        } else {
            pressedKeys.remove(mapped.keyCode)
        }

        guard let ev = CGEvent(
            keyboardEventSource: eventSource,
            virtualKey: CGKeyCode(mapped.keyCode),
            keyDown: pressed
        ) else { return }

        var flags = currentCGEventFlags()
        if KeyCodeMap.isArrowKey(mapped.keyCode) {
            flags.insert(.maskNumericPad)
            flags.insert(.maskSecondaryFn)
        } else if KeyCodeMap.isNumpadKey(mapped.keyCode) {
            flags.insert(.maskNumericPad)
        } else if KeyCodeMap.isFunctionOrNavKey(mapped.keyCode) {
            flags.insert(.maskSecondaryFn)
        }

        ev.flags = flags
        ev.setIntegerValueField(.keyboardEventAutorepeat, value: isRepeat ? 1 : 0)
        ev.post(tap: .cghidEventTap)
    }

    private func postFlagsChanged(keyCode: UInt16, pressed: Bool) {
        guard let ev = CGEvent(
            keyboardEventSource: eventSource,
            virtualKey: CGKeyCode(keyCode),
            keyDown: pressed
        ) else { return }
        ev.type = .flagsChanged
        ev.flags = currentCGEventFlags()
        ev.post(tap: .cghidEventTap)
    }

    private func releaseSingleKey(_ keyCode: UInt16, modifierBit: KvmModifierBit?) {
        pressedKeys.remove(keyCode)
        if let modBit = modifierBit {
            if modBit != .capsLock {
                pressedModifierKeys.remove(keyCode)
                inheritedEnterModifiers.remove(modBit)
            }
            postFlagsChanged(keyCode: keyCode, pressed: false)
        } else if let ev = CGEvent(
            keyboardEventSource: eventSource,
            virtualKey: CGKeyCode(keyCode),
            keyDown: false
        ) {
            ev.flags = currentCGEventFlags()
            ev.post(tap: .cghidEventTap)
        }
    }

    private func currentCGEventFlags() -> CGEventFlags {
        var raw: UInt64 = 0

        if pressedModifierKeys.contains(KeyCodeMap.kVK_Shift) {
            raw |= CGEventFlags.maskShift.rawValue | Self.nxDeviceLShiftMask
        }
        if pressedModifierKeys.contains(KeyCodeMap.kVK_RightShift) {
            raw |= CGEventFlags.maskShift.rawValue | Self.nxDeviceRShiftMask
        }
        if pressedModifierKeys.contains(KeyCodeMap.kVK_Control) {
            raw |= CGEventFlags.maskControl.rawValue | Self.nxDeviceLCtlMask
        }
        if pressedModifierKeys.contains(KeyCodeMap.kVK_RightControl) {
            raw |= CGEventFlags.maskControl.rawValue | Self.nxDeviceRCtlMask
        }
        if pressedModifierKeys.contains(KeyCodeMap.kVK_Option) {
            raw |= CGEventFlags.maskAlternate.rawValue | Self.nxDeviceLAltMask
        }
        if pressedModifierKeys.contains(KeyCodeMap.kVK_RightOption) {
            raw |= CGEventFlags.maskAlternate.rawValue | Self.nxDeviceRAltMask
        }
        if pressedModifierKeys.contains(KeyCodeMap.kVK_Command) {
            raw |= CGEventFlags.maskCommand.rawValue | Self.nxDeviceLCmdMask
        }
        if pressedModifierKeys.contains(KeyCodeMap.kVK_RightCommand) {
            raw |= CGEventFlags.maskCommand.rawValue | Self.nxDeviceRCmdMask
        }

        if inheritedEnterModifiers.contains(.shift) {
            raw |= CGEventFlags.maskShift.rawValue
        }
        if inheritedEnterModifiers.contains(.control) {
            raw |= CGEventFlags.maskControl.rawValue
        }
        if inheritedEnterModifiers.contains(.option) {
            raw |= CGEventFlags.maskAlternate.rawValue
        }
        if inheritedEnterModifiers.contains(.command) {
            raw |= CGEventFlags.maskCommand.rawValue
        }
        if capsLockActive {
            raw |= CGEventFlags.maskAlphaShift.rawValue
        }

        return CGEventFlags(rawValue: raw)
    }

    // MARK: - Emergency Release All (Anti-Stuck-Key Failsafe)

    func releaseAllInputs() {
        let nonModifiers = pressedKeys.subtracting(pressedModifierKeys)
        let modifiersToRelease = pressedModifierKeys
        let buttonsToRelease = pressedButtons

        for keyCode in nonModifiers {
            if let ev = CGEvent(
                keyboardEventSource: eventSource,
                virtualKey: CGKeyCode(keyCode),
                keyDown: false
            ) {
                ev.flags = currentCGEventFlags()
                ev.post(tap: .cghidEventTap)
            }
        }

        pressedKeys.removeAll()
        pressedModifierKeys.removeAll()
        inheritedEnterModifiers = []

        for modKey in modifiersToRelease {
            postFlagsChanged(keyCode: modKey, pressed: false)
        }

        pressedButtons.removeAll()
        for button in buttonsToRelease {
            postMouseButton(button: button, pressed: false, clickState: 1)
        }
    }

    // MARK: - Bidirectional Clipboard Sync

    private func updateClipboardTimer() {
        let shouldMonitor = sessionConnected && kvmConfig.clipboardSync && !isDemo
        if shouldMonitor {
            if clipboardTimer == nil {
                lastKnownChangeCount = NSPasteboard.general.changeCount
                let t = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in
                    self?.pollLocalClipboard()
                }
                t.tolerance = 0.05
                RunLoop.main.add(t, forMode: .common)
                clipboardTimer = t
            }
        } else {
            clipboardTimer?.invalidate()
            clipboardTimer = nil
        }
    }

    private func handleClipboardText(seq: UInt32, text: String) {
        guard kvmConfig.clipboardSync, !isDemo else { return }
        guard text.utf8.count <= Int(WireConstants.maxKvmFrameBytes) - 5 else { return }

        lastRemoteClipboardText = text
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        lastKnownChangeCount = pb.changeCount
    }

    private func pollLocalClipboard() {
        guard sessionConnected, kvmConfig.clipboardSync, !isDemo else { return }
        let pb = NSPasteboard.general
        let currentCount = pb.changeCount
        guard currentCount != lastKnownChangeCount else { return }
        lastKnownChangeCount = currentCount

        guard let text = pb.string(forType: .string), !text.isEmpty else { return }
        guard text != lastRemoteClipboardText else { return }
        guard text.utf8.count <= Int(WireConstants.maxKvmFrameBytes) - 4 else { return }

        lastRemoteClipboardText = nil
        outboundClipboardSeq &+= 1
        onSendCommand?(.clipboardText(seq: outboundClipboardSeq, text: text))
    }
}
