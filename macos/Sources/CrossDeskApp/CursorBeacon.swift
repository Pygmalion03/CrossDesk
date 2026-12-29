import AppKit

/// High-DPI 60 FPS cursor radar beacon with Signal Cobalt palette and Reduce Motion support.
final class CursorBeacon {
    static let shared = CursorBeacon()

    private let size: CGFloat = 280
    private var window: NSWindow?
    private var view: BeaconView?
    private var timer: Timer?
    private var startAt: TimeInterval = 0
    private var lastHotkeyAt: TimeInterval = 0

    func handleHotkey() {
        let now = ProcessInfo.processInfo.systemUptime
        let doubleTap = (now - lastHotkeyAt) < 1.2
        lastHotkeyAt = now
        show(centerScreen: doubleTap)
    }

    func show(centerScreen: Bool = false) {
        DispatchQueue.main.async {
            if centerScreen {
                self.warpToCurrentScreenCenter()
            }
            self.startPulse()
        }
    }

    private func warpToCurrentScreenCenter() {
        let loc = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(loc, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let s = screen else { return }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? s.frame.height
        let cgX = s.frame.midX
        let cgY = primaryHeight - s.frame.midY
        CGWarpMouseCursorPosition(CGPoint(x: cgX, y: cgY))
    }

    private func startPulse() {
        if window == nil {
            let w = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: size, height: size),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            w.isOpaque = false
            w.backgroundColor = .clear
            w.hasShadow = false
            w.hidesOnDeactivate = false
            w.ignoresMouseEvents = true
            w.isReleasedWhenClosed = false
            w.level = .screenSaver
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
            let v = BeaconView(frame: NSRect(x: 0, y: 0, width: size, height: size))
            w.contentView = v
            window = w
            view = v
        }

        startAt = ProcessInfo.processInfo.systemUptime
        positionAtCursor()
        view?.reducedMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        view?.progress = 0
        view?.needsDisplay = true
        window?.orderFrontRegardless()

        timer?.invalidate()
        let t = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func positionAtCursor() {
        let loc = NSEvent.mouseLocation
        window?.setFrameOrigin(NSPoint(x: loc.x - size / 2, y: loc.y - size / 2))
    }

    private func tick() {
        let duration: TimeInterval = (view?.reducedMotion == true) ? 0.80 : 0.95
        let elapsed = ProcessInfo.processInfo.systemUptime - startAt
        let p = CGFloat(elapsed / duration)
        if p >= 1.0 {
            timer?.invalidate()
            timer = nil
            window?.orderOut(nil)
            return
        }
        positionAtCursor()
        view?.progress = p
        view?.needsDisplay = true
    }
}

private final class BeaconView: NSView {
    var progress: CGFloat = 0
    var reducedMotion: Bool = false

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        bounds.fill()

        let t = max(0, min(1, progress))
        let mid = NSPoint(x: bounds.midX, y: bounds.midY)

        if reducedMotion {
            let fade: CGFloat = t < 0.60 ? 1.0 : max(0, (1 - t) / 0.40)
            let ringR: CGFloat = 42
            let ringRect = NSRect(x: mid.x - ringR, y: mid.y - ringR, width: ringR * 2, height: ringR * 2)

            NSColor(calibratedRed: 0.04, green: 0.40, blue: 0.76, alpha: fade * 0.22).setFill()
            NSBezierPath(ovalIn: ringRect).fill()

            let ring = NSBezierPath(ovalIn: ringRect)
            ring.lineWidth = 5.5
            NSColor(calibratedRed: 0.04, green: 0.40, blue: 0.76, alpha: fade * 0.95).setStroke()
            ring.stroke()

            let inner = NSBezierPath(ovalIn: ringRect)
            inner.lineWidth = 2.0
            NSColor(calibratedWhite: 1.0, alpha: fade * 0.90).setStroke()
            inner.stroke()

            drawCenterDot(at: mid, fade: fade)
            return
        }

        let ease = 1 - pow(1 - t, 3)
        let fade: CGFloat = t < 0.72 ? 1 : max(0, (1 - t) / 0.28)

        // Soft glowing cobalt halo
        let haloR = 18 + (1 - ease) * 96
        let haloRect = NSRect(x: mid.x - haloR, y: mid.y - haloR, width: haloR * 2, height: haloR * 2)
        NSColor(calibratedRed: 0.30, green: 0.64, blue: 1.0, alpha: fade * 0.20).setFill()
        NSBezierPath(ovalIn: haloRect).fill()

        // Contracting radar ring (Signal Cobalt + white inner stroke)
        let outerR = 18 + (1 - ease) * 102
        let outerRect = NSRect(x: mid.x - outerR, y: mid.y - outerR, width: outerR * 2, height: outerR * 2)
        let outerPath = NSBezierPath(ovalIn: outerRect)
        outerPath.lineWidth = 6.5
        NSColor(calibratedRed: 0.04, green: 0.40, blue: 0.76, alpha: fade * 0.95).setStroke()
        outerPath.stroke()

        let innerPath = NSBezierPath(ovalIn: outerRect)
        innerPath.lineWidth = 2.2
        NSColor(calibratedWhite: 1.0, alpha: fade * 0.92).setStroke()
        innerPath.stroke()

        // Expanding shockwave ring
        let expR = 12 + ease * 88
        let expRect = NSRect(x: mid.x - expR, y: mid.y - expR, width: expR * 2, height: expR * 2)
        let expPath = NSBezierPath(ovalIn: expRect)
        expPath.lineWidth = 3.2
        NSColor(calibratedRed: 0.30, green: 0.64, blue: 1.0, alpha: (1 - ease) * 0.85).setStroke()
        expPath.stroke()

        drawCenterDot(at: mid, fade: fade)
    }

    private func drawCenterDot(at mid: NSPoint, fade: CGFloat) {
        let dotRect = NSRect(x: mid.x - 5.5, y: mid.y - 5.5, width: 11, height: 11)
        let dotPath = NSBezierPath(ovalIn: dotRect)
        NSColor(calibratedWhite: 1.0, alpha: fade * 0.98).setFill()
        dotPath.fill()
        dotPath.lineWidth = 2.5
        NSColor(calibratedRed: 0.04, green: 0.40, blue: 0.76, alpha: fade * 0.98).setStroke()
        dotPath.stroke()
    }
}
