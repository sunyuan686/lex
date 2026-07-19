import Foundation

enum ServiceKind: String, Codable, CaseIterable {
    case translate
    case ocr
}

struct ServiceProvider: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var kind: ServiceKind
    var isBuiltin: Bool
    var isEnabled: Bool
    var apiKey: String
    var baseURL: String

    static func systemTranslate() -> ServiceProvider {
        ServiceProvider(
            id: "system-translate",
            name: "系统翻译",
            kind: .translate,
            isBuiltin: true,
            isEnabled: true,
            apiKey: "",
            baseURL: ""
        )
    }

    static func systemOCR() -> ServiceProvider {
        ServiceProvider(
            id: "system-ocr",
            name: "系统 OCR",
            kind: .ocr,
            isBuiltin: true,
            isEnabled: true,
            apiKey: "",
            baseURL: ""
        )
    }
}

enum TargetLanguage: String, Codable, CaseIterable, Identifiable {
    case zh = "zh-Hans"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case ru = "ru"
    case fr = "fr"
    case de = "de"
    case es = "es"
    case pt = "pt"
    case it = "it"
    case ar = "ar"
    case th = "th"
    case vi = "vi"
    case id = "id"
    case hi = "hi"
    case tr = "tr"
    case nl = "nl"
    case pl = "pl"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .zh: return "中文"
        case .en: return "English"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .ru: return "Русский"
        case .fr: return "Français"
        case .de: return "Deutsch"
        case .es: return "Español"
        case .pt: return "Português"
        case .it: return "Italiano"
        case .ar: return "العربية"
        case .th: return "ไทย"
        case .vi: return "Tiếng Việt"
        case .id: return "Indonesia"
        case .hi: return "हिन्दी"
        case .tr: return "Türkçe"
        case .nl: return "Nederlands"
        case .pl: return "Polski"
        }
    }

    /// Google Translate `tl` code.
    var googleCode: String {
        switch self {
        case .zh: return "zh-CN"
        default: return rawValue
        }
    }

    /// MyMemory langpair target code.
    var myMemoryCode: String {
        switch self {
        case .zh: return "zh-CN"
        default: return rawValue
        }
    }
}
