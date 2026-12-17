import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// The real network and on-device calls behind `AIClient`.
enum AIClientLive {
    static func generate(_ r: AIRequest) async throws -> String {
        if r.provider.needsKey && r.key.isEmpty { throw AIError.missingKey(r.provider) }
        switch r.provider {
        case .gemini: return try await gemini(r)
        case .claude: return try await claude(r)
        case .apple: return try await apple(r)
        case .appleTranslate: throw AIError.api(String(localized: "Apple Translation only translates. Pick an AI provider to rewrite text."))
        case .local: return try await local(r, baseURL: r.localBaseURL)
        case .openai: return try await local(r, baseURL: openAIBaseURL)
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
                case .deviceNotEligible: return String(localized: "This Mac does not support Apple Intelligence.")
                case .appleIntelligenceNotEnabled: return String(localized: "Turn on Apple Intelligence in System Settings.")
                case .modelNotReady: return String(localized: "The Apple model is still downloading. Try again soon.")
                @unknown default: return String(localized: "Apple Intelligence is not available right now.")
                }
            }
            return nil
        }
        #endif
        return String(localized: "Apple Intelligence needs macOS 26 or later.")
    }

    static func apple(_ r: AIRequest) async throws -> String {
        if let reason = appleUnavailableReason() { throw AIError.api(reason) }
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let session = LanguageModelSession(instructions: r.systemPrompt)
            let response = try await session.respond(to: r.prompt)
            let text = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw AIError.empty }
            return text
        }
        #endif
        throw AIError.empty
    }

    // MARK: - Local server (Ollama, LM Studio, … — OpenAI-compatible API)

    static func localModels(baseURL: String) async throws -> [String] {
        guard let url = URL(string: trimSlash(baseURL) + "/models") else { throw AIError.api(String(localized: "Bad server URL.")) }
        let json = try await send(URLRequest(url: url, timeoutInterval: 5))
        let list = json["data"] as? [[String: Any]] ?? []
        return list.compactMap { $0["id"] as? String }.sorted()
    }

    static let openAIBaseURL = "https://api.openai.com/v1"

    static func local(_ r: AIRequest, baseURL: String) async throws -> String {
        var model = r.model
        do {
            if model.isEmpty {
                // No model chosen yet: use the first one the server has.
                guard let first = try await localModels(baseURL: baseURL).first else {
                    throw AIError.api(String(localized: "No models found on the local server. Run `ollama pull <model>` first."))
                }
                model = first
            }
            guard let url = URL(string: trimSlash(baseURL) + "/chat/completions") else {
                throw AIError.api(String(localized: "Bad server URL."))
            }
            var req = URLRequest(url: url, timeoutInterval: 180)
            req.httpMethod = "POST"
            if !r.key.isEmpty { req.setValue("Bearer \(r.key)", forHTTPHeaderField: "Authorization") }
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let body: [String: Any] = [
                "model": model,
                "stream": false,
                "temperature": 0.3,
                "messages": [
                    ["role": "system", "content": r.systemPrompt],
                    ["role": "user", "content": r.prompt],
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
            throw AIError.api(String(localized: "Can't reach the local server at \(baseURL). Is Ollama or LM Studio running?"))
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

    static func gemini(_ r: AIRequest) async throws -> String {
        let name = r.model.hasPrefix("models/") ? String(r.model.dropFirst(7)) : r.model
        let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(name):generateContent")!
        var req = URLRequest(url: url, timeoutInterval: 60)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(r.key, forHTTPHeaderField: "x-goog-api-key")
        let body: [String: Any] = [
            "systemInstruction": ["parts": [["text": r.systemPrompt]]],
            "contents": [["role": "user", "parts": [["text": r.prompt]]]],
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

    static func claude(_ r: AIRequest) async throws -> String {
        var req = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!, timeoutInterval: 120)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(r.key, forHTTPHeaderField: "x-api-key")
        req.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")

        var body: [String: Any] = [
            "model": r.model,
            "max_tokens": 16000,
            "system": r.systemPrompt,
            "messages": [["role": "user", "content": r.prompt]],
            // Translation is simple work; low effort keeps the popup fast.
            "output_config": ["effort": "low"],
        ]
        if fallbackModels.contains(r.model) {
            // If a safety classifier declines, the API retries on a fallback model in the same call.
            req.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
            body["fallbacks"] = "default"
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let json = try await send(req)
        if (json["stop_reason"] as? String) == "refusal" {
            throw AIError.api(String(localized: "Claude declined to process this text."))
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
