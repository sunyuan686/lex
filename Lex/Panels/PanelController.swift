import AppKit
import SwiftUI

/// Borderless floating panel that can still become key (needed for typing + Esc).
final class LexPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    static let shared = PanelController()

    private var translatePanel: LexPanel?
    private var ocrPanel: LexPanel?
    private var escMonitor: Any?

    private override init() {
        super.init()
    }

    func showTranslate(source: String = "", translated: String = "") {
        hideOCR(force: true)
        AppState.shared.translateSource = source
        AppState.shared.translateResult = translated

        if translatePanel == nil {
            let host = NSHostingController(rootView: TranslatePanelView())
            let panel = makePanel(content: host.view, size: NSSize(width: LexTheme.panelWidth, height: LexTheme.translateHeight))
            translatePanel = panel
        }
        present(translatePanel, size: NSSize(width: LexTheme.panelWidth, height: LexTheme.translateHeight))
        NotificationCenter.default.post(name: .lexFocusTranslateInput, object: nil)
    }

    /// Keep an already-open translate panel frontmost without resetting text.
    func ensureTranslateVisible() {
        guard let translatePanel else {
            showTranslate(
                source: AppState.shared.translateSource,
                translated: AppState.shared.translateResult
            )
            return
        }
        if !translatePanel.isVisible {
            present(translatePanel, size: NSSize(width: LexTheme.panelWidth, height: LexTheme.translateHeight))
        } else {
            translatePanel.makeKeyAndOrderFront(nil)
        }
    }

    func hideTranslate(force: Bool = false) {
        if !force, AppState.shared.translatePinned { return }
        translatePanel?.orderOut(nil)
        clearEscMonitorIfNeeded()
    }

    func showOCR(text: String, autoCopied: Bool) {
        hideTranslate(force: true)
        AppState.shared.ocrText = text
        AppState.shared.ocrBaseline = text
        AppState.shared.ocrStatus = autoCopied ? .copied : .idle
        if !text.isEmpty {
            AppState.shared.ocrError = nil
        }

        if ocrPanel == nil {
            let host = NSHostingController(rootView: OCRPanelView())
            let panel = makePanel(content: host.view, size: NSSize(width: LexTheme.panelWidth, height: LexTheme.ocrHeight))
            ocrPanel = panel
        }
        present(ocrPanel, size: NSSize(width: LexTheme.panelWidth, height: LexTheme.ocrHeight))
        NotificationCenter.default.post(name: .lexFocusOCRInput, object: nil)
    }

    func hideOCR(force: Bool = false) {
        if !force, AppState.shared.ocrPinned { return }
        ocrPanel?.orderOut(nil)
        clearEscMonitorIfNeeded()
    }

    func hideAll(force: Bool = false) {
        hideTranslate(force: force)
        hideOCR(force: force)
    }

    func windowDidResignKey(_ notification: Notification) {
        guard SettingsStore.shared.dismissOnResign else { return }
        guard let window = notification.object as? NSWindow else { return }
        if window === translatePanel {
            hideTranslate()
        } else if window === ocrPanel {
            hideOCR()
        }
    }

    private func makePanel(content: NSView, size: NSSize) -> LexPanel {
        let panel = LexPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = true
        content.wantsLayer = true
        content.layer?.cornerRadius = LexTheme.corner
        content.layer?.masksToBounds = true
        panel.contentView = content
        panel.delegate = self
        return panel
    }

    /// Instant present — panels are keyboard-first (100+/day). Never animate.
    private func present(_ panel: LexPanel?, size: NSSize) {
        guard let panel else { return }
        panel.setContentSize(size)
        panel.alphaValue = 1
        ScreenPlacement.center(panel, yOffset: 40)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        installEscMonitor()
    }

    private func installEscMonitor() {
        if escMonitor != nil { return }
        escMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            guard event.keyCode == 53 else { return event } // Esc
            // Don't steal Esc from settings / other key windows.
            if let key = NSApp.keyWindow, key !== self.translatePanel, key !== self.ocrPanel {
                return event
            }
            if self.translatePanel?.isVisible == true {
                self.hideTranslate(force: true)
                return nil
            }
            if self.ocrPanel?.isVisible == true {
                self.hideOCR(force: true)
                return nil
            }
            return event
        }
    }

    private func clearEscMonitorIfNeeded() {
        let translateVisible = translatePanel?.isVisible == true
        let ocrVisible = ocrPanel?.isVisible == true
        guard !translateVisible, !ocrVisible else { return }
        if let escMonitor {
            NSEvent.removeMonitor(escMonitor)
            self.escMonitor = nil
        }
    }
}

extension Notification.Name {
    static let lexFocusTranslateInput = Notification.Name("lexFocusTranslateInput")
    static let lexFocusOCRInput = Notification.Name("lexFocusOCRInput")
}
