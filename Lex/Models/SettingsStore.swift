import Foundation
import ServiceManagement
import SwiftUI

@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    @Published var launchAtLogin: Bool {
        didSet {
            UserDefaults.standard.set(launchAtLogin, forKey: "launchAtLogin")
            guard !isHydrating else { return }
            syncLoginItem()
        }
    }

    @Published var showMenuBarIcon: Bool {
        didSet { UserDefaults.standard.set(showMenuBarIcon, forKey: "showMenuBarIcon") }
    }

    @Published var dismissOnResign: Bool {
        didSet { UserDefaults.standard.set(dismissOnResign, forKey: "dismissOnResign") }
    }

    @Published var autoTranslateAfterOCR: Bool {
        didSet { UserDefaults.standard.set(autoTranslateAfterOCR, forKey: "autoTranslateAfterOCR") }
    }

    @Published var targetLanguageRaw: String {
        didSet { UserDefaults.standard.set(targetLanguageRaw, forKey: "targetLanguage") }
    }

    @Published var currentTranslateServiceID: String {
        didSet { UserDefaults.standard.set(currentTranslateServiceID, forKey: "currentTranslateServiceID") }
    }

    @Published var currentOCRServiceID: String {
        didSet { UserDefaults.standard.set(currentOCRServiceID, forKey: "currentOCRServiceID") }
    }

    @Published var translateServices: [ServiceProvider] = []
    @Published var ocrServices: [ServiceProvider] = []

    var targetLanguage: TargetLanguage {
        get { TargetLanguage(rawValue: targetLanguageRaw) ?? .zh }
        set { targetLanguageRaw = newValue.rawValue }
    }

    private let translateKey = "translateServices.v1"
    private let ocrKey = "ocrServices.v1"
    private var isHydrating = true

    private init() {
        let d = UserDefaults.standard
        launchAtLogin = d.bool(forKey: "launchAtLogin")
        showMenuBarIcon = d.object(forKey: "showMenuBarIcon") as? Bool ?? true
        dismissOnResign = d.object(forKey: "dismissOnResign") as? Bool ?? true
        autoTranslateAfterOCR = d.object(forKey: "autoTranslateAfterOCR") as? Bool ?? true
        targetLanguageRaw = d.string(forKey: "targetLanguage") ?? TargetLanguage.zh.rawValue
        currentTranslateServiceID = d.string(forKey: "currentTranslateServiceID") ?? "system-translate"
        currentOCRServiceID = d.string(forKey: "currentOCRServiceID") ?? "system-ocr"
        loadServices()
        isHydrating = false
    }

    var enabledTranslateServices: [ServiceProvider] {
        translateServices.filter(\.isEnabled)
    }

    var enabledOCRServices: [ServiceProvider] {
        ocrServices.filter(\.isEnabled)
    }

    var currentTranslateService: ServiceProvider {
        enabledTranslateServices.first { $0.id == currentTranslateServiceID }
            ?? enabledTranslateServices.first
            ?? .systemTranslate()
    }

    var currentOCRService: ServiceProvider {
        enabledOCRServices.first { $0.id == currentOCRServiceID }
            ?? enabledOCRServices.first
            ?? .systemOCR()
    }

    func loadServices() {
        translateServices = load(key: translateKey) ?? [.systemTranslate()]
        ocrServices = load(key: ocrKey) ?? [.systemOCR()]
        ensureBuiltinPresent()
        normalizeCurrentIDs()
    }

    func saveServices() {
        save(translateServices, key: translateKey)
        save(ocrServices, key: ocrKey)
        normalizeCurrentIDs()
    }

    func upsertTranslate(_ provider: ServiceProvider) {
        if let idx = translateServices.firstIndex(where: { $0.id == provider.id }) {
            translateServices[idx] = provider
        } else {
            translateServices.append(provider)
        }
        saveServices()
    }

    func upsertOCR(_ provider: ServiceProvider) {
        if let idx = ocrServices.firstIndex(where: { $0.id == provider.id }) {
            ocrServices[idx] = provider
        } else {
            ocrServices.append(provider)
        }
        saveServices()
    }

    func deleteTranslate(id: String) {
        translateServices.removeAll { $0.id == id && !$0.isBuiltin }
        saveServices()
    }

    func deleteOCR(id: String) {
        ocrServices.removeAll { $0.id == id && !$0.isBuiltin }
        saveServices()
    }

    private func ensureBuiltinPresent() {
        if !translateServices.contains(where: { $0.id == "system-translate" }) {
            translateServices.insert(.systemTranslate(), at: 0)
        }
        if !ocrServices.contains(where: { $0.id == "system-ocr" }) {
            ocrServices.insert(.systemOCR(), at: 0)
        }
    }

    private func normalizeCurrentIDs() {
        if !enabledTranslateServices.contains(where: { $0.id == currentTranslateServiceID }) {
            currentTranslateServiceID = enabledTranslateServices.first?.id ?? "system-translate"
        }
        if !enabledOCRServices.contains(where: { $0.id == currentOCRServiceID }) {
            currentOCRServiceID = enabledOCRServices.first?.id ?? "system-ocr"
        }
    }

    private func syncLoginItem() {
        let enabled = launchAtLogin
        DispatchQueue.global(qos: .utility).async {
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                NSLog("LEX login item sync failed: \(error.localizedDescription)")
            }
        }
    }

    private func load(key: String) -> [ServiceProvider]? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode([ServiceProvider].self, from: data)
    }

    private func save(_ value: [ServiceProvider], key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
