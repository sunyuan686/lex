import Foundation
import NaturalLanguage

enum TranslateError: LocalizedError {
    case empty
    case customNotConfigured
    case http(String)

    var errorDescription: String? {
        switch self {
        case .empty: return "原文为空"
        case .customNotConfigured: return "翻译服务未配置完整"
        case .http(let message): return message
        }
    }
}

enum LanguageDetector {
    enum Detected {
        case chinese
        case english
        case japanese
        case korean
        case russian
        case other

        var title: String {
            switch self {
            case .chinese: return "中文"
            case .english: return "English"
            case .japanese: return "日本語"
            case .korean: return "한국어"
            case .russian: return "Русский"
            case .other: return "自动检测"
            }
        }

        var googleSourceCode: String {
            switch self {
            case .chinese: return "zh-CN"
            case .english: return "en"
            case .japanese: return "ja"
            case .korean: return "ko"
            case .russian: return "ru"
            case .other: return "autodetect"
            }
        }
    }

    struct Route {
        let source: Detected
        let target: TargetLanguage
    }

    static func detect(_ text: String) -> Detected {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let language = recognizer.dominantLanguage else {
            return heuristic(text)
        }
        switch language {
        case .simplifiedChinese, .traditionalChinese: return .chinese
        case .english: return .english
        case .japanese: return .japanese
        case .korean: return .korean
        case .russian: return .russian
        default: return heuristic(text)
        }
    }

    static func route(text: String, preferred: TargetLanguage) -> Route {
        let source = detect(text)
        let target: TargetLanguage
        switch (source, preferred) {
        case (.chinese, .zh): target = .en
        case (.english, .en): target = .zh
        case (.japanese, .ja): target = .en
        case (.korean, .ko): target = .en
        case (.russian, .ru): target = .en
        default: target = preferred
        }
        return Route(source: source, target: target)
    }

    /// If source already matches preferred target, pick a sensible opposite.
    static func resolvedTarget(text: String, preferred: TargetLanguage) -> TargetLanguage {
        route(text: text, preferred: preferred).target
    }

    private static func heuristic(_ text: String) -> Detected {
        let chinese = text.unicodeScalars.filter { (0x4E00...0x9FFF).contains($0.value) }.count
        let hangul = text.unicodeScalars.filter { (0xAC00...0xD7AF).contains($0.value) }.count
        let cyrillic = text.unicodeScalars.filter { (0x0400...0x04FF).contains($0.value) }.count
        let latin = text.unicodeScalars.filter { CharacterSet.letters.contains($0) && $0.isASCII }.count
        if hangul > chinese, hangul > latin { return .korean }
        if cyrillic > latin, cyrillic > chinese { return .russian }
        if chinese > latin { return .chinese }
        if latin > 0 { return .english }
        return .other
    }
}

enum TranslateService {
    static func translate(
        text: String,
        to target: TargetLanguage,
        provider: ServiceProvider
    ) async throws -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TranslateError.empty }
        let effectiveTarget = LanguageDetector.resolvedTarget(text: trimmed, preferred: target)

        if provider.isBuiltin {
            return try await SystemTranslator.translate(text: trimmed, to: effectiveTarget)
        }
        return try await HTTPTranslator.translate(text: trimmed, to: effectiveTarget, provider: provider)
    }
}

enum SystemTranslator {
    static func translate(text: String, to target: TargetLanguage) async throws -> String {
        let variants = TranslateNormalizer.queryVariants(for: text)
        var lastError: Error?
        for variant in variants {
            do {
                let result = try await GoogleTranslateClient.translate(text: variant, to: target)
                if !TranslateNormalizer.isNoOp(source: text, result: result, target: target) {
                    return result
                }
                // Same-script / unchanged — try next variant.
                if variant == variants.last {
                    return result
                }
            } catch {
                lastError = error
            }
        }
        // Fallback
        for variant in variants {
            do {
                let result = try await MyMemoryTranslator.translate(text: variant, to: target)
                if !TranslateNormalizer.isNoOp(source: text, result: result, target: target) {
                    return result
                }
                if variant == variants.last { return result }
            } catch {
                lastError = error
            }
        }
        throw lastError ?? TranslateError.http("翻译失败")
    }
}

enum TranslateNormalizer {
    /// Produce query variants: original, separators→spaces, camelCase split.
    static func queryVariants(for text: String) -> [String] {
        var list: [String] = []
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        func push(_ s: String) {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty, !list.contains(t) else { return }
            list.append(t)
        }
        push(trimmed)
        let spaced = trimmed
            .replacingOccurrences(of: "[-_./]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        push(spaced)
        let camel = spaced.replacingOccurrences(
            of: "([a-z])([A-Z])",
            with: "$1 $2",
            options: .regularExpression
        )
        push(camel.lowercased())
        return list
    }

    static func isNoOp(source: String, result: String, target: TargetLanguage) -> Bool {
        let a = source.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = result.trimmingCharacters(in: .whitespacesAndNewlines)
        if a.compare(b, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame {
            return true
        }
        // en→zh but result still has no CJK
        if target == .zh {
            let hasCJK = b.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
            let sourceLatin = a.unicodeScalars.filter { CharacterSet.letters.contains($0) && $0.isASCII }.count > 0
            if sourceLatin && !hasCJK { return true }
        }
        return false
    }
}

enum GoogleTranslateClient {
    static func translate(text: String, to target: TargetLanguage) async throws -> String {
        var components = URLComponents(string: "https://translate.googleapis.com/translate_a/single")!
        components.queryItems = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: "auto"),
            URLQueryItem(name: "tl", value: target.googleCode),
            URLQueryItem(name: "dt", value: "t"),
            URLQueryItem(name: "q", value: text)
        ]
        guard let url = components.url else { throw TranslateError.http("无效请求") }
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw TranslateError.http("系统翻译请求失败")
        }
        // Response shape: [[["译文","原文",...],...],...]
        guard let root = try JSONSerialization.jsonObject(with: data) as? [Any],
              let sentences = root.first as? [Any] else {
            throw TranslateError.http("无法解析翻译结果")
        }
        var parts: [String] = []
        for item in sentences {
            guard let row = item as? [Any], let piece = row.first as? String else { continue }
            parts.append(piece)
        }
        let result = parts.joined().trimmingCharacters(in: .whitespacesAndNewlines)
        if result.isEmpty { throw TranslateError.http("翻译结果为空") }
        return result
    }
}

enum MyMemoryTranslator {
    struct Response: Decodable {
        struct DataPayload: Decodable {
            let translatedText: String
        }
        let responseData: DataPayload
        let responseStatus: Int?
    }

    static func translate(text: String, to target: TargetLanguage) async throws -> String {
        let source = LanguageDetector.detect(text)
        let sourceCode = source.googleSourceCode
        let targetCode = target.myMemoryCode

        var components = URLComponents(string: "https://api.mymemory.translated.net/get")!
        components.queryItems = [
            URLQueryItem(name: "q", value: text),
            URLQueryItem(name: "langpair", value: "\(sourceCode)|\(targetCode)")
        ]
        guard let url = components.url else { throw TranslateError.http("无效请求") }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw TranslateError.http("系统翻译请求失败")
        }
        let decoded = try JSONDecoder().decode(Response.self, from: data)
        let result = decoded.responseData.translatedText.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.isEmpty { throw TranslateError.http("翻译结果为空") }
        if isProviderError(result) {
            throw TranslateError.http("翻译失败，请稍后重试或更换服务")
        }
        return result
    }

    private static func isProviderError(_ text: String) -> Bool {
        let upper = text.uppercased()
        return upper.contains("PLEASE SELECT TWO DISTINCT LANGUAGES")
            || upper.contains("INVALID")
            || upper.contains("MYMEMORY WARNING")
    }
}

enum HTTPTranslator {
    struct ChatRequest: Encodable {
        struct Message: Encodable {
            let role: String
            let content: String
        }
        let model: String
        let messages: [Message]
        let temperature: Double
    }

    struct ChatResponse: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable {
                let content: String?
            }
            let message: Message
        }
        let choices: [Choice]?
    }

    static func translate(text: String, to target: TargetLanguage, provider: ServiceProvider) async throws -> String {
        guard !provider.apiKey.isEmpty else { throw TranslateError.customNotConfigured }
        let base = provider.baseURL.isEmpty
            ? "https://api.openai.com/v1"
            : provider.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: base + "/chat/completions") else {
            throw TranslateError.customNotConfigured
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(provider.apiKey)", forHTTPHeaderField: "Authorization")

        let prompt = """
        Translate the following text into \(target.title). Return only the translation, no explanation.

        \(text)
        """
        let body = ChatRequest(
            model: "gpt-4o-mini",
            messages: [.init(role: "user", content: prompt)],
            temperature: 0.2
        )
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw TranslateError.http("翻译请求失败")
        }
        let decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
        let result = decoded.choices?.first?.message.content?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if result.isEmpty { throw TranslateError.http("翻译结果为空") }
        return result
    }
}
