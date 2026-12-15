import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

enum AIError: LocalizedError {
    case missingKey(Provider)
    case api(String)
    case empty

    var errorDescription: String? {
        switch self {
        case .missingKey(let p): return Lf("Add your %@ API key in Settings.", p.title)
        case .api(let msg): return msg
        case .empty: return L("The model returned no text.")
        }
    }
}

/// Sends one prompt to the selected provider and returns plain text.
enum AIClient {
    static var systemPrompt: String { Settings.shared.systemPrompt }

    static let defaultSystemPrompt = """
    You are a translation and writing assistant inside a popup. \
    Output only the requested text — no preface, no quotes, no notes. \
    Keep the original formatting such as line breaks and lists.
    """

    static func generate(_ prompt: String) async throws -> String {
        let s = Settings.shared
        let key = s.currentKey
        if s.provider.needsKey && key.isEmpty { throw AIError.missingKey(s.provider) }
        try await MainActor.run { try CloudConsent.ensure(s.provider) }
        switch s.provider {
        case .gemini: return try await gemini(prompt, key: key, model: s.currentModel)
        case .claude: return try await claude(prompt, key: key, model: s.currentModel)
        case .apple: return try await apple(prompt)
        case .appleTranslate: throw AIError.api(L("Apple Translation only translates. Pick an AI provider to rewrite text."))
        case .local: return try await local(prompt, baseURL: s.localBaseURL, model: s.currentModel)
        case .openai: return try await local(prompt, baseURL: openAIBaseURL, model: s.currentModel, key: key)
        }
    }

    // MARK: - Apple Intelligence (on-device, free, offline)

    /// True when this Mac can run the Apple model (it may still need turning on or downloading).
    static func appleSupported() -> Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            if case .unavailable(.deviceNotEligible) = SystemLanguageModel.default.availability { return false }
            return true
        }
        #endif
        return false
    }

    /// nil when the on-device model is ready, otherwise a reason to show the user.
    static func appleUnavailableReason() -> String? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            if case .unavailable(let reason) = SystemLanguageModel.default.availability {
                switch reason {
                case .deviceNotEligible: return L("This Mac does not support Apple Intelligence.")
                case .appleIntelligenceNotEnabled: return L("Turn on Apple Intelligence in System Settings.")
                case .modelNotReady: return L("The Apple model is still downloading. Try again soon.")
                @unknown default: return L("Apple Intelligence is not available right now.")
                }
            }
            return nil
        }
        #endif
        return L("Apple Intelligence needs macOS 26 or later.")
    }

    static func apple(_ prompt: String) async throws -> String {
        if let reason = appleUnavailableReason() { throw AIError.api(reason) }
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let session = LanguageModelSession(instructions: systemPrompt)
            let response = try await session.respond(to: prompt)
            let text = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw AIError.empty }
            return text
        }
        #endif
        throw AIError.empty
    }

    // MARK: - Local server (Ollama, LM Studio, … — OpenAI-compatible API)

    static func localModels(baseURL: String) async throws -> [String] {
        guard let url = URL(string: trimSlash(baseURL) + "/models") else { throw AIError.api(L("Bad server URL.")) }
        let json = try await send(URLRequest(url: url, timeoutInterval: 5))
        let list = json["data"] as? [[String: Any]] ?? []
        return list.compactMap { $0["id"] as? String }.sorted()
    }

    static let openAIBaseURL = "https://api.openai.com/v1"

    static func local(_ prompt: String, baseURL: String, model: String, key: String = "") async throws -> String {
        var model = model
        do {
            if model.isEmpty {
                // No model chosen yet: use the first one the server has.
                guard let first = try await localModels(baseURL: baseURL).first else {
                    throw AIError.api(L("No models found on the local server. Run `ollama pull <model>` first."))
                }
                model = first
            }
            guard let url = URL(string: trimSlash(baseURL) + "/chat/completions") else {
                throw AIError.api(L("Bad server URL."))
            }
            var req = URLRequest(url: url, timeoutInterval: 180)
            req.httpMethod = "POST"
            if !key.isEmpty { req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let body: [String: Any] = [
                "model": model,
                "stream": false,
                "temperature": 0.3,
                "messages": [
                    ["role": "system", "content": systemPrompt],
                    ["role": "user", "content": prompt],
                ],
            ]
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            let json = try await send(req)
            let choices = json["choices"] as? [[String: Any]] ?? []
            let raw = (choices.first?["message"] as? [String: Any])?["content"] as? String ?? ""
            let text = stripThinking(raw)
            guard !text.isEmpty else { throw AIError.empty }
            return text
        } catch let error as URLError where error.code == .cannotConnectToHost || error.code == .timedOut {
            throw AIError.api(Lf("Can't reach the local server at %@. Is Ollama or LM Studio running?", baseURL))
        }
    }

    /// Reasoning models (Qwen, DeepSeek-R1…) wrap their thoughts in <think> tags.
    static func stripThinking(_ s: String) -> String {
        var out = s
        while let start = out.range(of: "<think>"), let end = out.range(of: "</think>", range: start.upperBound..<out.endIndex) {
            out.removeSubrange(start.lowerBound..<end.upperBound)
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func trimSlash(_ s: String) -> String {
        var s = s.trimmingCharacters(in: .whitespaces)
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    // MARK: - Gemini

    static func gemini(_ prompt: String, key: String, model: String) async throws -> String {
        let name = model.hasPrefix("models/") ? String(model.dropFirst(7)) : model
        let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(name):generateContent")!
        var req = URLRequest(url: url, timeoutInterval: 60)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        let body: [String: Any] = [
            "systemInstruction": ["parts": [["text": systemPrompt]]],
            "contents": [["role": "user", "parts": [["text": prompt]]]],
            "generationConfig": ["temperature": 0.3],
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let json = try await send(req)
        let candidates = json["candidates"] as? [[String: Any]] ?? []
        let parts = (candidates.first?["content"] as? [String: Any])?["parts"] as? [[String: Any]] ?? []
        let text = parts
            .filter { ($0["thought"] as? Bool) != true }
            .compactMap { $0["text"] as? String }
            .joined()
        guard !text.isEmpty else {
            if let reason = candidates.first?["finishReason"] as? String, reason != "STOP" {
                throw AIError.api("Gemini stopped: \(reason)")
            }
            throw AIError.empty
        }
        return text
    }

    // MARK: - Claude

    /// Models that accept server-side refusal fallbacks (`fallbacks: "default"`).
    static let fallbackModels: Set<String> = [
        "claude-fable-5-2", "claude-fable-5-1", "claude-opus-5-5", "claude-opus-5", "claude-sonnet-5-5",
    ]

    static func claude(_ prompt: String, key: String, model: String) async throws -> String {
        var req = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!, timeoutInterval: 120)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(key, forHTTPHeaderField: "x-api-key")
        req.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")

        var body: [String: Any] = [
            "model": model,
            "max_tokens": 16000,
            "system": systemPrompt,
            "messages": [["role": "user", "content": prompt]],
            // Translation is simple work; low effort keeps the popup fast.
            "output_config": ["effort": "low"],
        ]
        if fallbackModels.contains(model) {
            // If a safety classifier declines, the API retries on a fallback model in the same call.
            req.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
            body["fallbacks"] = "default"
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let json = try await send(req)
        if (json["stop_reason"] as? String) == "refusal" {
            throw AIError.api(L("Claude declined to process this text."))
        }
        let blocks = json["content"] as? [[String: Any]] ?? []
        let text = blocks
            .filter { ($0["type"] as? String) == "text" }
            .compactMap { $0["text"] as? String }
            .joined()
        guard !text.isEmpty else { throw AIError.empty }
        return text
    }

    // MARK: - HTTP

    static func send(_ req: URLRequest) async throws -> [String: Any] {
        let (data, resp) = try await URLSession.shared.data(for: req)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            // Both Gemini and Claude return {"error": {"message": "..."}}.
            let msg = (json["error"] as? [String: Any])?["message"] as? String
            throw AIError.api("HTTP \(status): \(msg ?? String(data: data, encoding: .utf8) ?? "unknown error")")
        }
        return json
    }
}
