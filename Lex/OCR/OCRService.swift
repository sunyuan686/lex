import AppKit
import CoreGraphics
import Foundation
import Vision

enum OCRError: LocalizedError {
    case emptyResult
    case customNotConfigured
    case http(String)

    var errorDescription: String? {
        switch self {
        case .emptyResult: return "未识别到文本"
        case .customNotConfigured: return "OCR 服务未配置完整"
        case .http(let message): return message
        }
    }
}

enum OCRService {
    static func recognize(cgImage: CGImage, provider: ServiceProvider) async throws -> String {
        if provider.isBuiltin {
            return try await VisionOCR.recognize(cgImage: cgImage)
        }
        return try await CustomOCRclient.recognize(cgImage: cgImage, provider: provider)
    }
}

enum VisionOCR {
    static func recognize(cgImage: CGImage) async throws -> String {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            var resumed = false
            let resumeOnce: (Result<String, Error>) -> Void = { result in
                guard !resumed else { return }
                resumed = true
                continuation.resume(with: result)
            }

            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest { request, error in
                    if let error {
                        resumeOnce(.failure(error))
                        return
                    }
                    let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                    let lines = observations.compactMap { $0.topCandidates(1).first?.string }
                    let text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                    if text.isEmpty {
                        resumeOnce(.failure(OCRError.emptyResult))
                    } else {
                        resumeOnce(.success(text))
                    }
                }
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en", "ja", "ko"]

                let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                do {
                    try handler.perform([request])
                    // If perform returns without invoking callback (shouldn't), fail safely.
                    resumeOnce(.failure(OCRError.emptyResult))
                } catch {
                    resumeOnce(.failure(error))
                }
            }
        }
    }
}

enum CustomOCRclient {
    struct Response: Decodable {
        let text: String?
        let content: String?
    }

    static func recognize(cgImage: CGImage, provider: ServiceProvider) async throws -> String {
        guard !provider.apiKey.isEmpty, !provider.baseURL.isEmpty,
              let url = URL(string: provider.baseURL) else {
            throw OCRError.customNotConfigured
        }

        let bitmap = NSBitmapImageRep(cgImage: cgImage)
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            throw OCRError.emptyResult
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(provider.apiKey)", forHTTPHeaderField: "Authorization")
        let body: [String: Any] = [
            "image_base64": png.base64EncodedString()
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? "OCR 请求失败"
            throw OCRError.http(msg)
        }
        if let decoded = try? JSONDecoder().decode(Response.self, from: data) {
            let text = (decoded.text ?? decoded.content ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { throw OCRError.emptyResult }
            return text
        }
        throw OCRError.http("无法解析 OCR 响应")
    }
}
