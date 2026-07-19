import AppKit

enum ScreenPlacement {
    /// Screen under the mouse cursor; falls back to main / first.
    static func screenUnderMouse() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        if let hit = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) {
            return hit
        }
        return NSScreen.main ?? NSScreen.screens.first!
    }

    static func centerOrigin(size: NSSize, on screen: NSScreen, yOffset: CGFloat = 0) -> CGPoint {
        let frame = screen.visibleFrame
        return CGPoint(
            x: frame.midX - size.width / 2,
            y: frame.midY - size.height / 2 + yOffset
        )
    }

    static func center(_ window: NSWindow, yOffset: CGFloat = 0) {
        let screen = screenUnderMouse()
        let size = window.frame.size
        window.setFrameOrigin(centerOrigin(size: size, on: screen, yOffset: yOffset))
    }
}
