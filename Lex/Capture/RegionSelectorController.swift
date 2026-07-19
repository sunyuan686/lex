import AppKit

final class RegionSelectorController {
    static let shared = RegionSelectorController()

    private var windows: [SelectionOverlayWindow] = []
    private var completion: ((CGRect?) -> Void)?
    private var keyMonitor: Any?
    private var globalKeyMonitor: Any?
    private var finished = false

    private init() {}

    func beginSelection(completion: @escaping (CGRect?) -> Void) {
        forceTearDown()
        finished = false
        self.completion = completion

        for screen in NSScreen.screens {
            let window = SelectionOverlayWindow(
                contentRect: NSRect(origin: .zero, size: screen.frame.size),
                styleMask: .borderless,
                backing: .buffered,
                defer: false
            )
            window.setFrame(screen.frame, display: true)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            window.ignoresMouseEvents = false
            window.acceptsMouseMovedEvents = true
            window.isReleasedWhenClosed = false

            let view = RegionSelectView(frame: NSRect(origin: .zero, size: screen.frame.size))
            view.onFinish = { [weak self] rect in
                self?.finish(rect)
            }
            window.contentView = view
            window.orderFrontRegardless()
            windows.append(window)
        }

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                self?.finish(nil)
                return nil
            }
            return event
        }
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                self?.finish(nil)
            }
        }

        NSApp.activate(ignoringOtherApps: true)
        // Prefer the screen under cursor so the first drag isn't eaten by activation.
        let mouse = NSEvent.mouseLocation
        let target = windows.first(where: { $0.frame.contains(mouse) }) ?? windows.first
        target?.makeKeyAndOrderFront(nil)
        if let view = target?.contentView as? RegionSelectView {
            target?.makeFirstResponder(view)
        }
    }

    private func finish(_ rect: CGRect?) {
        guard !finished else { return }
        finished = true
        let callback = completion
        completion = nil
        DispatchQueue.main.async { [weak self] in
            self?.forceTearDown()
            callback?(rect)
        }
    }

    private func forceTearDown() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if let globalKeyMonitor {
            NSEvent.removeMonitor(globalKeyMonitor)
            self.globalKeyMonitor = nil
        }
        let closing = windows
        windows.removeAll()
        for window in closing {
            window.contentView = nil
            window.orderOut(nil)
            window.close()
        }
    }
}

final class SelectionOverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class RegionSelectView: NSView {
    var onFinish: ((CGRect?) -> Void)?

    private var cursorPoint: CGPoint?
    private var startPoint: CGPoint?
    private var currentPoint: CGPoint?
    private var didSubmit = false
    private var tracking: NSTrackingArea?

    private let guideColor = NSColor.systemYellow.withAlphaComponent(0.95)
    private let dimColor = NSColor.black.withAlphaComponent(0.45)

    override var acceptsFirstResponder: Bool { true }

    /// First click on inactive overlay must start selection, not just activate window.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
        window?.acceptsMouseMovedEvents = true
        updateTracking()
        // Seed cursor from current mouse if this screen contains it.
        if let window, let screen = window.screen {
            let mouse = NSEvent.mouseLocation
            if screen.frame.contains(mouse) {
                let inWindow = window.convertPoint(fromScreen: mouse)
                cursorPoint = convert(inWindow, from: nil)
                needsDisplay = true
            }
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        updateTracking()
    }

    private func updateTracking() {
        if let tracking {
            removeTrackingArea(tracking)
        }
        let options: NSTrackingArea.Options = [
            .activeAlways,
            .mouseMoved,
            .mouseEnteredAndExited,
            .inVisibleRect,
            .cursorUpdate
        ]
        let area = NSTrackingArea(rect: bounds, options: options, owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func cursorUpdate(with event: NSEvent) {
        NSCursor.crosshair.set()
    }

    override func draw(_ dirtyRect: NSRect) {
        // Dim background; punch clear hole while dragging.
        if let start = startPoint, let current = currentPoint {
            let rect = normalizedRect(start, current)
            let path = NSBezierPath(rect: bounds)
            path.append(NSBezierPath(rect: rect))
            path.windingRule = .evenOdd
            dimColor.setFill()
            path.fill()

            // Selection border
            NSColor.white.setStroke()
            let border = NSBezierPath(rect: rect.insetBy(dx: 0.5, dy: 0.5))
            border.lineWidth = 2
            border.stroke()

            // Guide lines through current corner
            drawCrosshair(at: current)
            drawSizeLabel(for: rect)
        } else {
            dimColor.setFill()
            bounds.fill()
            drawHint()
            if let cursorPoint {
                drawCrosshair(at: cursorPoint)
            }
        }
    }

    private func drawCrosshair(at point: CGPoint) {
        let path = NSBezierPath()
        path.lineWidth = 1
        // Horizontal
        path.move(to: CGPoint(x: bounds.minX, y: point.y + 0.5))
        path.line(to: CGPoint(x: bounds.maxX, y: point.y + 0.5))
        // Vertical
        path.move(to: CGPoint(x: point.x + 0.5, y: bounds.minY))
        path.line(to: CGPoint(x: point.x + 0.5, y: bounds.maxY))

        NSColor.black.withAlphaComponent(0.35).setStroke()
        path.lineWidth = 3
        path.stroke()

        guideColor.setStroke()
        path.removeAllPoints()
        path.lineWidth = 1
        path.move(to: CGPoint(x: bounds.minX, y: point.y + 0.5))
        path.line(to: CGPoint(x: bounds.maxX, y: point.y + 0.5))
        path.move(to: CGPoint(x: point.x + 0.5, y: bounds.minY))
        path.line(to: CGPoint(x: point.x + 0.5, y: bounds.maxY))
        path.stroke()
    }

    private func drawSizeLabel(for rect: CGRect) {
        let w = Int(rect.width.rounded())
        let h = Int(rect.height.rounded())
        let text = "\(w) × \(h)"
        let attrs: [NSAttributedString.Key: Any] = [
            .foregroundColor: NSColor.white,
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        ]
        let size = text.size(withAttributes: attrs)
        var origin = CGPoint(x: rect.midX - size.width / 2, y: rect.minY - size.height - 8)
        if origin.y < 8 {
            origin.y = rect.maxY + 8
        }
        origin.x = min(max(8, origin.x), bounds.maxX - size.width - 8)

        let bg = NSRect(x: origin.x - 6, y: origin.y - 3, width: size.width + 12, height: size.height + 6)
        NSColor.black.withAlphaComponent(0.65).setFill()
        NSBezierPath(roundedRect: bg, xRadius: 4, yRadius: 4).fill()
        text.draw(at: origin, withAttributes: attrs)
    }

    private func drawHint() {
        let text = "拖拽选择区域 · Esc 取消"
        let attrs: [NSAttributedString.Key: Any] = [
            .foregroundColor: NSColor.white,
            .font: NSFont.systemFont(ofSize: 14, weight: .medium)
        ]
        let size = text.size(withAttributes: attrs)
        let origin = CGPoint(x: (bounds.width - size.width) / 2, y: bounds.height - 80)
        let bg = NSRect(x: origin.x - 10, y: origin.y - 6, width: size.width + 20, height: size.height + 12)
        NSColor.black.withAlphaComponent(0.55).setFill()
        NSBezierPath(roundedRect: bg, xRadius: 6, yRadius: 6).fill()
        text.draw(at: origin, withAttributes: attrs)
    }

    override func mouseMoved(with event: NSEvent) {
        cursorPoint = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseEntered(with event: NSEvent) {
        NSCursor.crosshair.set()
        cursorPoint = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(self)
        NSCursor.crosshair.set()
        let p = convert(event.locationInWindow, from: nil)
        cursorPoint = p
        startPoint = p
        currentPoint = p
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        cursorPoint = p
        currentPoint = p
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        cursorPoint = p
        currentPoint = p
        needsDisplay = true
        guard !didSubmit else { return }
        guard let start = startPoint, let current = currentPoint, let window else {
            submit(nil)
            return
        }
        let local = normalizedRect(start, current)
        guard local.width > 4, local.height > 4 else {
            submit(nil)
            return
        }
        let g1 = window.convertPoint(toScreen: local.origin)
        let g2 = window.convertPoint(toScreen: CGPoint(x: local.maxX, y: local.maxY))
        let global = CGRect(
            x: min(g1.x, g2.x),
            y: min(g1.y, g2.y),
            width: abs(g2.x - g1.x),
            height: abs(g2.y - g1.y)
        )
        submit(global)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            submit(nil)
            return
        }
        super.keyDown(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        submit(nil)
    }

    private func submit(_ rect: CGRect?) {
        guard !didSubmit else { return }
        didSubmit = true
        onFinish?(rect)
    }

    private func normalizedRect(_ a: CGPoint, _ b: CGPoint) -> CGRect {
        CGRect(
            x: min(a.x, b.x),
            y: min(a.y, b.y),
            width: abs(a.x - b.x),
            height: abs(a.y - b.y)
        )
    }
}
