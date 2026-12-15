import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Streaming versions of the AI calls: text appears word by word instead of all at the end.
/// Each stream yields the full text so far (not just the new piece).
extension AIClient {
    static func stream(_ prompt: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let s = Settings.shared
                    let key = s.currentKey
                    if s.provider.needsKey && key.isEmpty { throw AIError.missingKey(s.provider) }
                    try await MainActor.run { try CloudConsent.ensure(s.provider) }
                    let emit: (String) -> Void = { continuation.yield($0) }
                    switch s.provider {
                    case .gemini: try await streamGemini(prompt, key: key, model: s.currentModel, emit: emit)
                    case .claude: try await streamClaude(prompt, key: key, model: s.currentModel, emit: emit)
                    case .apple: try await streamApple(prompt, emit: emit)
                    case .appleTranslate: throw AIError.api(L("Apple Translation only translates. Pick an AI provider to rewrite text."))
                    case .local: try await streamLocal(prompt, baseURL: s.localBaseURL, model: s.currentModel, emit: emit)
                    case .openai: try await streamLocal(prompt, baseURL: openAIBaseURL, model: s.currentModel, key: key, emit: emit)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: Gemini (server-sent events)

    private static func streamGemini(_ prompt: String, key: String, model: String, emit: (String) -> Void) async throws {
        let name = model.hasPrefix("models/") ? String(model.dropFirst(7)) : model
        let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(name):streamGenerateContent?alt=sse")!
        var req = URLRequest(url: url, timeoutInterval: 120)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "systemInstruction": ["parts": [["text": systemPrompt]]],
            "contents": [["role": "user", "parts": [["text": prompt]]]],
            "generationConfig": ["temperature": 0.3],
        ] as [String: Any])

        var text = ""
        try await sse(req) { json in
            if let err = json["error"] as? [String: Any] {
                throw AIError.api(err["message"] as? String ?? "Gemini error")
            }
            let candidates = json["candidates"] as? [[String: Any]] ?? []
            let parts = (candidates.first?["content"] as? [String: Any])?["parts"] as? [[String: Any]] ?? []
            let piece = parts
                .filter { ($0["thought"] as? Bool) != true }
                .compactMap { $0["text"] as? String }
                .joined()
            if !piece.isEmpty {
                text += piece
                emit(text)
            }
        }
        if text.isEmpty { throw AIError.empty }
    }

    // MARK: Claude (server-sent events)

    private static func streamClaude(_ prompt: String, key: String, model: String, emit: (String) -> Void) async throws {
        var req = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!, timeoutInterval: 300)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(key, forHTTPHeaderField: "x-api-key")
        req.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")

        var body: [String: Any] = [
            "model": model,
            "max_tokens": 64000,
            "stream": true,
            "system": systemPrompt,
            "messages": [["role": "user", "content": prompt]],
            "output_config": ["effort": "low"],
        ]
        if fallbackModels.contains(model) {
            req.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
            body["fallbacks"] = "default"
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        var text = ""
        try await sse(req) { json in
            switch json["type"] as? String {
            case "content_block_delta":
                let delta = json["delta"] as? [String: Any]
                if (delta?["type"] as? String) == "text_delta", let piece = delta?["text"] as? String {
                    text += piece
                    emit(text)
                }
            case "message_delta":
                let delta = json["delta"] as? [String: Any]
                if (delta?["stop_reason"] as? String) == "refusal" {
                    throw AIError.api(L("Claude declined to process this text."))
                }
            case "error":
                let err = json["error"] as? [String: Any]
                throw AIError.api(err?["message"] as? String ?? "Claude error")
            default:
                break
            }
        }
        if text.isEmpty { throw AIError.empty }
    }

    // MARK: Apple on-device

    private static func streamApple(_ prompt: String, emit: (String) -> Void) async throws {
        if let reason = appleUnavailableReason() { throw AIError.api(reason) }
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let session = LanguageModelSession(instructions: systemPrompt)
            var last = ""
            for try await snapshot in session.streamResponse(to: prompt) {
                try Task.checkCancellation()
                last = snapshot.content // full text so far
                // The small model can fall into a loop on some languages. Stop it and cut the loop.
                if let clean = trimmingRunaway(last) { last = clean; emit(last); break }
                emit(last)
            }
            if last.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { throw AIError.empty }
            return
        }
        #endif
        throw AIError.empty
    }

    /// Returns the text without its repeating tail if the model is looping, else nil.
    private static func trimmingRunaway(_ text: String) -> String? {
        let words = text.split(whereSeparator: { $0.isWhitespace })
        guard words.count >= 16 else { return nil }
        let tail = words.suffix(12)
        guard Set(tail.map { $0.lowercased() }).count <= 2 else { return nil }
        // Keep the text up to where the repeated words begin.
        let loop = Set(tail.map { $0.lowercased() })
        var keep = words.count
        while keep > 0, loop.contains(words[keep - 1].lowercased()) { keep -= 1 }
        return words.prefix(keep).joined(separator: " ")
    }

    // MARK: Local server (OpenAI-compatible SSE)

    private static func streamLocal(_ prompt: String, baseURL: String, model: String, key: String = "", emit: (String) -> Void) async throws {
        var model = model
        do {
            if model.isEmpty {
                guard let first = try await localModels(baseURL: baseURL).first else {
                    throw AIError.api(L("No models found on the local server. Run `ollama pull <model>` first."))
                }
                model = first
            }
            guard let url = URL(string: trimSlash(baseURL) + "/chat/completions") else {
                throw AIError.api(L("Bad server URL."))
            }
            var req = URLRequest(url: url, timeoutInterval: 300)
            req.httpMethod = "POST"
            if !key.isEmpty { req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: [
                "model": model,
                "stream": true,
                "temperature": 0.3,
                "messages": [
                    ["role": "system", "content": systemPrompt],
                    ["role": "user", "content": prompt],
                ],
            ] as [String: Any])

            var raw = ""
            try await sse(req) { json in
                if let err = json["error"] as? [String: Any] {
                    throw AIError.api(err["message"] as? String ?? "Local server error")
                }
                let choices = json["choices"] as? [[String: Any]] ?? []
                if let piece = (choices.first?["delta"] as? [String: Any])?["content"] as? String, !piece.isEmpty {
                    raw += piece
                    // Hide a reasoning model's <think> section, even while it is still open.
                    var visible = raw
                    if let open = visible.range(of: "<think>"), visible.range(of: "</think>") == nil {
                        visible = String(visible[..<open.lowerBound])
                    }
                    let shown = stripThinking(visible)
                    if !shown.isEmpty { emit(shown) }
                }
            }
            if stripThinking(raw).isEmpty { throw AIError.empty }
        } catch let error as URLError where error.code == .cannotConnectToHost || error.code == .timedOut {
            throw AIError.api(Lf("Can't reach the local server at %@. Is Ollama or LM Studio running?", baseURL))
        }
    }

    // MARK: SSE reader

    /// Sends the request and calls `onEvent` with each `data:` JSON object from the response.
    private static func sse(_ req: URLRequest, onEvent: ([String: Any]) throws -> Void) async throws {
        let (bytes, resp) = try await URLSession.shared.bytes(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            var data = Data()
            for try await byte in bytes { data.append(byte) }
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let msg = (json?["error"] as? [String: Any])?["message"] as? String
            throw AIError.api("HTTP \(status): \(msg ?? String(data: data, encoding: .utf8) ?? "unknown error")")
        }
        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            guard let json = (try? JSONSerialization.jsonObject(with: Data(payload.utf8))) as? [String: Any] else { continue }
            try onEvent(json)
        }
    }
}
