import AppKit
import Foundation
import SwiftUI

enum OCRPanelStatus: Equatable {
    case idle
    case copied
    case dirty
}

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var translateSource = ""
    @Published var translateResult = ""
    @Published var translatePinned = false
    @Published var isTranslating = false
    @Published var translateError: String?
    @Published var routeSourceTitle = "自动检测"
    @Published var routeTargetTitle = TargetLanguage.zh.title

    @Published var ocrText = ""
    @Published var ocrBaseline = ""
    @Published var ocrPinned = false
    @Published var ocrStatus: OCRPanelStatus = .idle
    @Published var ocrError: String?

    let settings = SettingsStore.shared
    private var translateGeneration = 0

    private init() {
        routeTargetTitle = settings.targetLanguage.title
    }

    func setupHotKeys() {
        let hotkeys = HotKeyManager.shared
        hotkeys.onInputTranslate = { [weak self] in
            self?.openInputTranslate()
        }
        hotkeys.onOCRTranslate = { [weak self] in
            self?.startOCRTranslate()
        }
        hotkeys.onPureOCR = { [weak self] in
            self?.startPureOCR()
        }
        hotkeys.start()
    }

    func openInputTranslate() {
        translateGeneration += 1
        isTranslating = false
        translateSource = ""
        translateResult = ""
        translateError = nil
        routeSourceTitle = "自动检测"
        routeTargetTitle = settings.targetLanguage.title
        PanelController.shared.showTranslate(source: "", translated: "")
    }

    func setTargetLanguage(_ language: TargetLanguage) {
        guard settings.targetLanguage != language else { return }
        settings.targetLanguage = language
        routeTargetTitle = language.title
        let text = translateSource.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            translateCurrent()
        }
    }

    func openSettings() {
        SettingsWindowController.shared.show()
    }

    func translateCurrent() {
        let text = translateSource
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        translateGeneration += 1
        let generation = translateGeneration
        isTranslating = true
        translateError = nil
        let provider = settings.currentTranslateService
        let preferred = settings.targetLanguage
        let route = LanguageDetector.route(text: text, preferred: preferred)
        routeSourceTitle = route.source.title
        routeTargetTitle = route.target.title
        Task {
            do {
                let result = try await TranslateService.translate(text: text, to: preferred, provider: provider)
                await MainActor.run {
                    guard generation == self.translateGeneration else { return }
                    // Don't call showTranslate — it would clobber edits made while translating.
                    self.translateResult = result
                    self.isTranslating = false
                    PanelController.shared.ensureTranslateVisible()
                }
            } catch {
                await MainActor.run {
                    guard generation == self.translateGeneration else { return }
                    self.translateError = error.localizedDescription
                    self.isTranslating = false
                }
            }
        }
    }

    func startOCRTranslate() {
        RegionSelectorController.shared.beginSelection { [weak self] rect in
            guard let self, let rect else { return }
            Task { await self.handleOCRTranslate(rect: rect) }
        }
    }

    func startPureOCR() {
        RegionSelectorController.shared.beginSelection { [weak self] rect in
            guard let self, let rect else { return }
            Task { await self.handlePureOCR(rect: rect) }
        }
    }

    private func handleOCRTranslate(rect: CGRect) async {
        let provider = settings.currentOCRService
        let autoTranslate = settings.autoTranslateAfterOCR
        do {
            let image = try await Task.detached(priority: .userInitiated) {
                try ScreenCapture.capture(rectInScreen: rect)
            }.value
            let text = try await OCRService.recognize(cgImage: image, provider: provider)
            translateGeneration += 1
            isTranslating = false
            translateSource = text
            translateError = nil
            translateResult = ""
            routeSourceTitle = "自动检测"
            routeTargetTitle = settings.targetLanguage.title
            PanelController.shared.showTranslate(source: text, translated: "")
            if autoTranslate {
                translateCurrent()
            }
        } catch {
            translateGeneration += 1
            isTranslating = false
            translateError = error.localizedDescription
            translateSource = ""
            translateResult = ""
            PanelController.shared.showTranslate(source: "", translated: "")
        }
    }

    private func handlePureOCR(rect: CGRect) async {
        let provider = settings.currentOCRService
        do {
            let image = try await Task.detached(priority: .userInitiated) {
                try ScreenCapture.capture(rectInScreen: rect)
            }.value
            let text = try await OCRService.recognize(cgImage: image, provider: provider)
            ocrError = nil
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            PanelController.shared.showOCR(text: text, autoCopied: true)
        } catch {
            ocrError = error.localizedDescription
            PanelController.shared.showOCR(text: "", autoCopied: false)
        }
    }

    func copyOCRManually() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(ocrText, forType: .string)
        ocrBaseline = ocrText
        ocrStatus = .copied
    }

    func noteOCREdited() {
        if ocrText == ocrBaseline {
            ocrStatus = ocrBaseline.isEmpty ? .idle : .copied
        } else {
            ocrStatus = .dirty
        }
    }
}
