import Foundation
import SwiftUI
import AppKit
import Combine
import Carbon
import CrossDeskCore

final class GlobalHotkeys {
    private var modeRef: EventHotKeyRef?
    private var findRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private var onMode: (() -> Void)?
    private var onFind: (() -> Void)?

    func register(onMode: @escaping () -> Void, onFind: @escaping () -> Void) {
        self.onMode = onMode
        self.onFind = onFind
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let ptr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData -> OSStatus in
            guard let userData = userData, let event = event else { return noErr }
            var hkID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hkID
            )
            guard status == noErr else { return noErr }
            let obj = Unmanaged<GlobalHotkeys>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async {
                if hkID.id == 1 { obj.onMode?() }
                else if hkID.id == 2 { obj.onFind?() }
            }
            return noErr
        }, 1, &eventType, ptr, &handlerRef)

        let sig = OSType(0x43524453) // "CRDS"
        // 1: Ctrl + Alt + M (toggle desktop mode)
        RegisterEventHotKey(
            UInt32(kVK_ANSI_M),
            UInt32(controlKey | optionKey),
            EventHotKeyID(signature: sig, id: 1),
            GetApplicationEventTarget(),
            0,
            &modeRef
        )
        // 2: Ctrl + Alt + F (find cursor)
        RegisterEventHotKey(
            UInt32(kVK_ANSI_F),
            UInt32(controlKey | optionKey),
            EventHotKeyID(signature: sig, id: 2),
            GetApplicationEventTarget(),
            0,
            &findRef
        )
    }

    func unregister() {
        if let ref = modeRef { UnregisterEventHotKey(ref); modeRef = nil }
        if let ref = findRef { UnregisterEventHotKey(ref); findRef = nil }
        if let h = handlerRef { RemoveEventHandler(h); handlerRef = nil }
    }

    deinit { unregister() }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    let controller: Controller
    let hotkeys = GlobalHotkeys()
    var statusItem: NSStatusItem!
    var mainWindow: NSWindow?
    var setupWindow: NSWindow?
    private var bag = Set<AnyCancellable>()
    private let screenshotOutputDir: String?

    init(demo: Bool, screenshotOutputDir: String?) {
        self.controller = Controller(demo: demo || screenshotOutputDir != nil)
        self.screenshotOutputDir = screenshotOutputDir
        super.init()
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        if let outputDir = screenshotOutputDir {
            do {
                try ScreenshotExporter.exportAll(controller: controller, toDirectory: outputDir)
                exit(0)
            } catch {
                fputs("CrossDesk screenshot capture failed: \(error)\n", stderr)
                exit(1)
            }
        }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateStatusButton()

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(self, selector: #selector(sleeping), name: NSWorkspace.willSleepNotification, object: nil)
        nc.addObserver(self, selector: #selector(woke), name: NSWorkspace.didWakeNotification, object: nil)

        controller.$cursorLocked.receive(on: DispatchQueue.main).sink { [weak self] _ in
            self?.updateStatusButton()
        }.store(in: &bag)

        controller.$profile.receive(on: DispatchQueue.main).sink { [weak self] _ in
            self?.updateStatusButton()
            self?.mainWindow?.title = self?.controller.l10n.windowTitle ?? "CrossDesk"
            self?.setupWindow?.title = self?.controller.l10n.setupTitle ?? "Hardware Setup"
        }.store(in: &bag)

        hotkeys.register(
            onMode: { [weak self] in
                guard let self = self, self.controller.paired, !self.controller.busy else { return }
                self.controller.changeMode(toDual: !self.controller.dual)
            },
            onFind: { [weak self] in
                self?.controller.triggerFindHotkey()
            }
        )

        controller.begin()

        if CommandLine.arguments.contains("--panel") || controller.isDemo {
            openMainWindow()
        }
    }

    private func updateStatusButton() {
        let l10n = controller.l10n
        statusItem?.button?.image = NSImage(
            systemSymbolName: controller.cursorLocked ? "lock.display" : "display.2",
            accessibilityDescription: l10n.appName
        )
        statusItem?.button?.imagePosition = .imageLeading
        statusItem?.button?.title = controller.cursorLocked ? " \(l10n.menuBarTitle) 🔒" : ""
        statusItem?.button?.toolTip = l10n.menuBarTooltip
    }

    @objc func sleeping() { controller.sleep() }
    @objc func woke() { controller.wake() }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let l10n = controller.l10n

        func addItem(_ text: String, _ sel: Selector? = nil, _ key: String = "") -> NSMenuItem {
            let item = NSMenuItem(title: text, action: sel, keyEquivalent: key)
            item.target = self
            item.isEnabled = sel != nil
            menu.addItem(item)
            return item
        }

        menu.autoenablesItems = false
        _ = addItem(l10n.menuOpenPanel, #selector(openMainWindow), ",")
        _ = addItem(l10n.menuOpenSetup, #selector(openSetupWindow))
        if !controller.axTrusted && !controller.isDemo {
            _ = addItem(l10n.menuGrantAx, #selector(grantAx))
            _ = addItem(l10n.restartAppButton, #selector(relaunchApp))
        }
        if controller.cursorLocked {
            _ = addItem("🔒 \(l10n.cursorLockedBanner)")
        }

        menu.addItem(.separator())
        _ = addItem(controller.layout)
        let daily = addItem(
            "\(l10n.dailyModeTitle) · \(controller.sharedDisplayLabel) (\(controller.macDDCShortLabel))",
            #selector(dailyMode)
        )
        let dual = addItem(
            "\(l10n.dualModeTitle) · \(controller.sharedDisplayLabel) (\(controller.winDDCShortLabel))",
            #selector(dualMode)
        )
        daily.isEnabled = controller.paired && !controller.busy
        dual.isEnabled = daily.isEnabled
        if controller.paired && !controller.busy && controller.layoutError.isEmpty {
            (controller.dual ? dual : daily).state = .on
        }

        menu.addItem(.separator())
        _ = addItem(l10n.menuFindCursorHighlight, #selector(findCursorNow))
        let center = addItem(l10n.menuFindCursorPrimary(primary: controller.windowsPrimaryLabel), #selector(findCursorPrimary))
        center.isEnabled = controller.paired

        menu.addItem(.separator())
        let volTitle = l10n.menuVolumeSummary(percent: Int(round(controller.masterVolume)), muted: controller.masterMuted)
        _ = addItem(volTitle, #selector(muteToggle))
        let syncItem = addItem(l10n.volumeSyncToggle, #selector(toggleVolSync))
        syncItem.state = controller.syncVolume ? .on : .off

        menu.addItem(.separator())
        _ = addItem("\(l10n.tabKVM) · \(controller.link)   \(l10n.tabAudio) · \(controller.label)")
        for (i, name) in controller.routeNames.enumerated() where !controller.dual || i < 2 {
            let label = (controller.dual && i == 1) ? "\(controller.sharedDisplayLabel) \(l10n.directSuffix)" : name
            let m = addItem(label, #selector(selectRoute(_:)))
            m.isEnabled = !controller.busy
            m.tag = i
            m.state = (controller.direct ? 1 : controller.mode) == i ? .on : .off
        }
        if !(controller.dual && controller.direct) {
            _ = addItem(controller.wantSound ? l10n.pauseForwarding : l10n.resumeForwarding, #selector(toggleSound))
        }
        _ = addItem(controller.wantKeys ? l10n.disconnectKeys : l10n.connectKeys, #selector(toggleKeys))
        let clipItem = addItem(l10n.clipboardSyncLabel, #selector(toggleClipboard))
        clipItem.state = controller.clipboardSync ? .on : .off

        menu.addItem(.separator())
        _ = addItem(l10n.quitButton, #selector(quit), "q")
    }

    @objc func grantAx() { controller.requestAccessibility() }
    @objc func relaunchApp() { controller.relaunchApp() }
    @objc func findCursorNow() { controller.findCursor(centerPrimary: false) }
    @objc func findCursorPrimary() { controller.findCursor(centerPrimary: true) }
    @objc func muteToggle() { controller.toggleMute() }
    @objc func toggleVolSync() { controller.syncVolume.toggle() }
    @objc func toggleSound() { controller.toggleAudio() }
    @objc func toggleKeys() { controller.toggleKeys() }
    @objc func toggleClipboard() { controller.clipboardSync.toggle() }
    @objc func quit() { NSApp.terminate(nil) }
    @objc func dailyMode() { controller.changeMode(toDual: false) }
    @objc func dualMode() { controller.changeMode(toDual: true) }
    @objc func selectRoute(_ sender: NSMenuItem) { controller.chooseAudioRoute(sender.tag) }

    @objc func openMainWindow() {
        if mainWindow == nil {
            let root = MainPanelView(
                controller: controller,
                onOpenSetup: { [weak self] in self?.openSetupWindow() },
                onHide: { [weak self] in self?.mainWindow?.close() },
                onQuit: { NSApp.terminate(nil) }
            )
            let vc = NSHostingController(rootView: root)
            vc.sizingOptions = [.preferredContentSize]
            let w = NSWindow(contentViewController: vc)
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.title = controller.l10n.windowTitle
            w.delegate = self
            w.isReleasedWhenClosed = false
            w.center()
            mainWindow = w
        }
        controller.visible(true)
        NSApp.activate(ignoringOtherApps: true)
        mainWindow?.makeKeyAndOrderFront(nil)
    }

    @objc func openSetupWindow() {
        setupWindow?.close()
        let root = SetupSheetView(controller: controller) { [weak self] in
            self?.setupWindow?.close()
        }
        let vc = NSHostingController(rootView: root)
        vc.sizingOptions = [.preferredContentSize]
        let w = NSWindow(contentViewController: vc)
        w.styleMask = [.titled, .closable]
        w.title = controller.l10n.setupTitle
        w.isReleasedWhenClosed = false
        w.center()
        setupWindow = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ note: Notification) {
        if (note.object as? NSWindow) === mainWindow {
            controller.visible(false)
        }
    }

    func windowDidMiniaturize(_ note: Notification) {
        if (note.object as? NSWindow) === mainWindow {
            controller.visible(false)
        }
    }

    func windowDidDeminiaturize(_ note: Notification) {
        if (note.object as? NSWindow) === mainWindow {
            controller.visible(true)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openMainWindow()
        return true
    }

    func applicationWillTerminate(_ n: Notification) {
        hotkeys.unregister()
        controller.finish()
    }
}

/// Window subclass that reports key/main focus during offscreen snapshot rendering
/// so AppKit sliders, switches, segmented controls, and prominent buttons draw full accent tints.
private final class ActiveSnapshotWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Offscreen 2x Retina native AppKit+SwiftUI screenshot exporter for QA and README assets.
enum ScreenshotExporter {
    static func exportAll(controller: Controller, toDirectory path: String) throws {
        let dirURL = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)

        controller.configureForScreenshot(language: .en, expandedAdvanced: true)

        let mainLight = MainPanelView(
            controller: controller,
            onOpenSetup: {},
            onHide: {},
            onQuit: {}
        )
        try renderRetinaPNG(
            view: mainLight,
            appearanceName: .aqua,
            colorScheme: .light,
            width: 520,
            to: dirURL.appendingPathComponent("main-panel-light.png")
        )

        let mainDark = MainPanelView(
            controller: controller,
            onOpenSetup: {},
            onHide: {},
            onQuit: {}
        )
        try renderRetinaPNG(
            view: mainDark,
            appearanceName: .darkAqua,
            colorScheme: .dark,
            width: 520,
            to: dirURL.appendingPathComponent("main-panel-dark.png")
        )

        let setupLight = SetupSheetView(controller: controller, initialTab: .displays, onClose: {})
        try renderRetinaPNG(
            view: setupLight,
            appearanceName: .aqua,
            colorScheme: .light,
            width: 560,
            to: dirURL.appendingPathComponent("setup-sheet-light.png")
        )

        let setupKvmLight = SetupSheetView(controller: controller, initialTab: .kvm, onClose: {})
        try renderRetinaPNG(
            view: setupKvmLight,
            appearanceName: .aqua,
            colorScheme: .light,
            width: 560,
            to: dirURL.appendingPathComponent("setup-kvm-light.png")
        )
    }

    private static func renderRetinaPNG<V: View>(
        view: V,
        appearanceName: NSAppearance.Name,
        colorScheme: ColorScheme,
        width: CGFloat,
        to fileURL: URL
    ) throws {
        let appearance = NSAppearance(named: appearanceName)
        let styled = view
            .environment(\.colorScheme, colorScheme)
            .frame(width: width)
            .fixedSize(horizontal: false, vertical: true)

        let hosting = NSHostingView(rootView: styled)
        hosting.appearance = appearance
        hosting.wantsLayer = true
        hosting.layoutSubtreeIfNeeded()

        let targetSize = CGSize(width: width, height: hosting.fittingSize.height)
        let bounds = NSRect(origin: .zero, size: targetSize)

        let window = ActiveSnapshotWindow(
            contentRect: bounds,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = appearance
        window.isOpaque = true
        window.backgroundColor = colorScheme == .dark
            ? NSColor(calibratedRed: 0x11 / 255.0, green: 0x13 / 255.0, blue: 0x17 / 255.0, alpha: 1.0)
            : NSColor(calibratedRed: 0xF5 / 255.0, green: 0xF6 / 255.0, blue: 0xF8 / 255.0, alpha: 1.0)
        window.contentView = hosting
        hosting.frame = bounds
        hosting.layoutSubtreeIfNeeded()

        // Allow one brief main RunLoop pass so AppKit controls settle geometry & tint.
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        hosting.layoutSubtreeIfNeeded()

        let scale: CGFloat = 2.0
        let pixelW = max(2, Int(ceil(targetSize.width * scale)))
        let pixelH = max(2, Int(ceil(targetSize.height * scale)))

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelW,
            pixelsHigh: pixelH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            throw CocoaError(.fileWriteUnknown)
        }
        rep.size = targetSize

        appearance?.performAsCurrentDrawingAppearance {
            hosting.cacheDisplay(in: hosting.bounds, to: rep)
        }

        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try pngData.write(to: fileURL, options: .atomic)
        window.orderOut(nil)
    }
}

@main
struct CrossDeskMain {
    static func main() {
        let args = CommandLine.arguments
        let isDemo = args.contains("--demo")
        var captureDir: String?
        if let idx = args.firstIndex(of: "--capture-screenshots"), idx + 1 < args.count {
            captureDir = args[idx + 1]
        }

        let app = NSApplication.shared
        app.setActivationPolicy(captureDir != nil ? .prohibited : .accessory)
        let delegate = AppDelegate(demo: isDemo, screenshotOutputDir: captureDir)
        app.delegate = delegate
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}
