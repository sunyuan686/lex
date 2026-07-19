import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController {
    static let shared = SettingsWindowController()

    private var window: NSWindow?

    private init() {}

    func show() {
        if window == nil {
            let host = NSHostingController(rootView: SettingsRootView())
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 580, height: 440),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = "LEX 设置"
            window.contentViewController = host
            window.isReleasedWhenClosed = false
            window.delegate = SettingsWindowDelegate.shared
            self.window = window
        }

        // Accessory apps need a brief regular activation to show a normal window.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        if let window {
            ScreenPlacement.center(window)
            window.collectionBehavior = [.moveToActiveSpace]
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
        }
    }

    func handleDidClose() {
        // Return to menu-bar-only policy after settings closes.
        DispatchQueue.main.async {
            if self.window?.isVisible != true {
                NSApp.setActivationPolicy(.accessory)
            }
        }
    }
}

final class SettingsWindowDelegate: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowDelegate()

    func windowWillClose(_ notification: Notification) {
        SettingsWindowController.shared.handleDidClose()
    }
}
