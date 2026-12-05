import Foundation

/// Claude Messages API over raw HTTPS (there's no official Swift SDK).
enum ClaudeClient {
    static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    static func ask(apiKey: String, model: AIModel, jpeg: Data, context: String) async throws
        -> (advice: AIAdvice, cost: Double) {
        var body: [String: Any] = [
            "model": model.id,
            "max_tokens": 16000,
            "system": AIPrompt.system,
            // Low effort keeps thinking (and the bill) small; this is a short, focused judgement.
            "output_config": [
                "effort": "low",
                "format": ["type": "json_schema", "schema": AIPrompt.schema],
            ],
            "messages": [[
                "role": "user",
                "content": [
                    ["type": "image",
                     "source": ["type": "base64", "media_type": "image/jpeg", "data": jpeg.base64EncodedString()]],
                    ["type": "text", "text": context],
                ],
            ]],
        ]

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        if model.supportsFallback {
            // If a safety classifier declines, the API retries on a suitable fallback model in the same call.
            request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
            body["fallbacks"] = "default"
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]

        guard status == 200 else {
            if status == 401 { throw AIError.badKey(.claude) }
            throw AIError.http(.claude, status, AIPrompt.errorMessage(json, data: data))
        }

        switch json["stop_reason"] as? String {
        case "refusal": throw AIError.refusal(.claude)
        case "max_tokens": throw AIError.truncated(.claude)
        default: break
        }

        let usage = json["usage"] as? [String: Any] ?? [:]
        let cost = model.cost(input: usage["input_tokens"] as? Int ?? 0, output: usage["output_tokens"] as? Int ?? 0)

        // The JSON answer is in the text block(s); thinking and fallback blocks are skipped.
        let text = (json["content"] as? [[String: Any]] ?? [])
            .filter { $0["type"] as? String == "text" }
            .compactMap { $0["text"] as? String }
            .joined()
        return (try AIPrompt.decode(text, provider: .claude), cost)
    }
}
