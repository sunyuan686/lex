import AppKit
import CoreGraphics
import Foundation

enum ScreenCaptureError: LocalizedError {
    case permissionDenied
    case failed

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "未获得屏幕录制权限。请在系统设置中开启后重试。"
        case .failed:
            return "截图失败"
        }
    }
}

enum ScreenCapture {
    private static let promptedKey = "screenCapture.permissionPrompted.v1"

    static func hasPermission() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// Call once at first launch — don't interrupt screenshot flow later.
    static func promptOnFirstLaunchIfNeeded() {
        if hasPermission() {
            UserDefaults.standard.set(true, forKey: promptedKey)
            return
        }
        guard !UserDefaults.standard.bool(forKey: promptedKey) else { return }
        UserDefaults.standard.set(true, forKey: promptedKey)

        // System dialog / TCC registration. Do not open Settings here unless still denied.
        let granted = CGRequestScreenCaptureAccess()
        if !granted && !hasPermission() {
            // On some macOS versions the API only registers the app; user must toggle in Settings.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                openSystemSettings()
            }
        }
    }

    static func openSystemSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!
        NSWorkspace.shared.open(url)
    }

    /// Capture a global AppKit rect; returns CGImage for thread-safe OCR.
    static func capture(rectInScreen: CGRect) throws -> CGImage {
        guard hasPermission() else {
            throw ScreenCaptureError.permissionDenied
        }

        guard let screen = screenContaining(rect: rectInScreen) else {
            throw ScreenCaptureError.failed
        }

        let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
            ?? CGMainDisplayID()
        guard let full = CGDisplayCreateImage(displayID) else {
            throw ScreenCaptureError.failed
        }

        let scale = screen.backingScaleFactor
        let screenFrame = screen.frame
        let clipped = rectInScreen.intersection(screenFrame)
        guard !clipped.isNull, clipped.width > 1, clipped.height > 1 else {
            throw ScreenCaptureError.failed
        }

        let localX = clipped.origin.x - screenFrame.origin.x
        let localYFromBottom = clipped.origin.y - screenFrame.origin.y
        let crop = CGRect(
            x: localX * scale,
            y: (screenFrame.height - localYFromBottom - clipped.height) * scale,
            width: clipped.width * scale,
            height: clipped.height * scale
        ).integral

        guard crop.width > 1, crop.height > 1,
              let cropped = full.cropping(to: crop) else {
            throw ScreenCaptureError.failed
        }
        return cropped
    }

    private static func screenContaining(rect: CGRect) -> NSScreen? {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        if let hit = NSScreen.screens.first(where: { $0.frame.contains(center) }) {
            return hit
        }
        return NSScreen.screens.max { a, b in
            a.frame.intersection(rect).area < b.frame.intersection(rect).area
        }
    }
}

private extension CGRect {
    var area: CGFloat { max(0, width) * max(0, height) }
}
