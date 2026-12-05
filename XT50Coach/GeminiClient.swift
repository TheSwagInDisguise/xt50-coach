import Foundation

/// Gemini Interactions API over raw HTTPS.
enum GeminiClient {
    static let endpoint = URL(string: "https://generativelanguage.googleapis.com/v1beta/interactions")!

    static func ask(apiKey: String, model: AIModel, jpeg: Data, context: String) async throws
        -> (advice: AIAdvice, cost: Double) {
        let body: [String: Any] = [
            "model": model.id,
            "system_instruction": AIPrompt.system,
            "input": [
                ["type": "image", "data": jpeg.base64EncodedString(), "mime_type": "image/jpeg"],
                ["type": "text", "text": context],
            ],
            "response_format": [
                "type": "text",
                "mime_type": "application/json",
                "schema": AIPrompt.schema,
            ],
            // Low thinking keeps the bill small; this is a short, focused judgement.
            "generation_config": [
                "thinking_level": "low",
                "max_output_tokens": 8192,
            ],
            // Don't keep the photo on Google's side for later retrieval.
            "store": false,
        ]

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.setValue("2026-05-20", forHTTPHeaderField: "Api-Revision")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]

        guard status == 200 else {
            let message = AIPrompt.errorMessage(json, data: data)
            if status == 401 || status == 403 || message.localizedCaseInsensitiveContains("API key") {
                throw AIError.badKey(.gemini)
            }
            throw AIError.http(.gemini, status, message)
        }

        switch json["status"] as? String {
        case "incomplete": throw AIError.truncated(.gemini)
        case "failed", "cancelled": throw AIError.badResponse(.gemini, "the request didn't finish")
        default: break
        }

        // Thinking tokens are billed at the output rate.
        let usage = json["usage"] as? [String: Any] ?? [:]
        let output = (usage["total_output_tokens"] as? Int ?? 0) + (usage["total_thought_tokens"] as? Int ?? 0)
        let cost = model.cost(input: usage["total_input_tokens"] as? Int ?? 0, output: output)

        // The answer is the text content of the model_output step(s); thought steps are skipped.
        let text = (json["steps"] as? [[String: Any]] ?? [])
            .filter { $0["type"] as? String == "model_output" }
            .flatMap { $0["content"] as? [[String: Any]] ?? [] }
            .filter { $0["type"] as? String == "text" }
            .compactMap { $0["text"] as? String }
            .joined()
        if text.isEmpty { throw AIError.refusal(.gemini) }
        return (try AIPrompt.decode(text, provider: .gemini), cost)
    }
}
