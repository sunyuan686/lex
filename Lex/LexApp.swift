import AppKit
import SwiftUI

@main
struct LexApp: App {
    @AppStorage("showMenuBarIcon") private var showMenuBarIcon = true

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra(isInserted: $showMenuBarIcon) {
            Button("输入翻译") {
                AppState.shared.openInputTranslate()
            }
            .keyboardShortcut("a", modifiers: .option)

            Button("OCR翻译") {
                AppState.shared.startOCRTranslate()
            }
            .keyboardShortcut("s", modifiers: .option)

            Button("OCR") {
                AppState.shared.startPureOCR()
            }
            .keyboardShortcut("s", modifiers: [.option, .shift])

            Divider()

            Button("设置…") {
                AppState.shared.openSettings()
            }

            Divider()

            Button("退出 LEX") {
                NSApp.terminate(nil)
            }
        } label: {
            Label("LEX", image: "MenuBarIcon")
        }
        // Settings scene kept as fallback for ⌘, but menu opens our own window.
        Settings {
            SettingsRootView()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        AppState.shared.setupHotKeys()
        // Defer slightly so menu bar is up before TCC prompt.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            ScreenCapture.promptOnFirstLaunchIfNeeded()
        }
    }
}
