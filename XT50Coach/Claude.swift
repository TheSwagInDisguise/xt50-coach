import Foundation
import Security
import SwiftUI

// MARK: - Models the user can pick

enum ClaudeModel: String, CaseIterable, Identifiable {
    case opus = "claude-opus-5-5"
    case sonnet = "claude-sonnet-5-5"
    case haiku = "claude-haiku-5-5"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .opus: return "Claude Opus 5.5 (best)"
        case .sonnet: return "Claude Sonnet 5.5 (balanced)"
        case .haiku: return "Claude Haiku 5.5 (cheapest)"
        }
    }

    /// USD per million tokens (input, output).
    var prices: (input: Double, output: Double) {
        switch self {
        case .opus: return (4, 20)
        case .sonnet: return (2, 10)
        case .haiku: return (0.10, 0.50)
        }
    }

    /// Server-side refusal fallback is available on Opus 5.5 and Sonnet 5.5.
    var supportsFallback: Bool { self != .haiku }

    func cost(input: Int, output: Int) -> Double {
        Double(input) * prices.input / 1_000_000 + Double(output) * prices.output / 1_000_000
    }

    /// Rough per-ask estimate: ~1.8K input tokens (1024px photo + prompt), ~1K output incl. thinking.
    var estimateLabel: String { Self.format(cost(input: 1800, output: 1000)) }

    static func format(_ usd: Double) -> String {
        if usd < 0.001 { return "<0.1¢" }
        if usd < 0.01 { return String(format: "%.1f¢", usd * 100) }
        if usd < 1 { return String(format: "%.0f¢", usd * 100) }
        return String(format: "$%.2f", usd)
    }
}

// MARK: - Structured advice returned by Claude

struct ClaudeAdvice: Codable, Equatable {
    var sceneSummary: String
    var shotType: String
    var trickyLight: String
    var aperture: Double
    var shutterSeconds: Double
    var iso: Int
    var meterBiasStops: Double
    var meteringMode: String
    var focusTip: String
    var explanation: String

    var shot: ShotType? { ShotType(rawValue: shotType) }

    var meteringLabel: String {
        switch meteringMode {
        case "spot": return "Spot"
        case "center_weighted": return "Centre-weighted"
        case "average": return "Average"
        default: return "Multi"
        }
    }

    /// Snap Claude's numbers to values the camera and lens can actually set.
    func recommendation(lens: Lens) -> Recommendation {
        let validApertures = Scales.apertures.filter { $0 >= lens.widest - 0.01 }
        let n = Scales.nearest(max(aperture, lens.widest), in: validApertures)
        let t = Scales.nearest(min(max(shutterSeconds, 1.0 / 4000), 30), in: Scales.shutters)
        let s = Scales.nearestISO(Double(min(max(iso, 125), 12800)))
        var warnings: [String] = []
        if !trickyLight.isEmpty { warnings.append(trickyLight) }
        let reasoning = [explanation, focusTip].filter { !$0.isEmpty }.joined(separator: " ")
        return Recommendation(aperture: n, shutter: t, iso: s, priority: sceneSummary, reasoning: reasoning,
                              warnings: warnings, meterBias: meterBiasStops,
                              metering: meteringMode == "multi" ? nil : meteringLabel)
    }

    static let demo = ClaudeAdvice(
        sceneSummary: "Backlit portrait against a bright sky",
        shotType: "portrait",
        trickyLight: "The bright sky behind your subject will fool the meter into making their face too dark.",
        aperture: 2.8, shutterSeconds: 1.0 / 500, iso: 125, meterBiasStops: 1.3, meteringMode: "spot",
        focusTip: "Put the focus point on the nearest eye.",
        explanation: "Expose for the face, not the sky: these settings are about 1⅓ stops brighter than the meter suggests. The sky will go bright, which looks airy and natural.")
}

enum ClaudeError: LocalizedError {
    case noFrame
    case http(Int, String)
    case refusal
    case truncated
    case badResponse(String)

    var errorDescription: String? {
        switch self {
        case .noFrame: return "Couldn't grab a frame from the camera."
        case .http(401, _): return "Your API key was rejected. Check it in Settings."
        case .http(429, _): return "Rate limited. Wait a moment and try again."
        case let .http(code, message): return "Claude API error \(code): \(message)"
        case .refusal: return "Claude declined this request."
        case .truncated: return "Claude's answer was cut off. Try again."
        case let .badResponse(detail): return "Unexpected response from Claude: \(detail)"
        }
    }
}

// MARK: - API client (raw HTTPS; there's no official Swift SDK)

enum ClaudeClient {
    static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    static let systemPrompt = """
    You are a photography coach helping a beginner shoot in full manual on a Fujifilm X-T50 \
    (APS-C, in-body stabilisation, base ISO 125, ISO 125-12800, mechanical shutter 1/4000s-30s, \
    electronic shutter to 1/32000s). You receive a phone photo of the scene and a reflected-light \
    reading from the phone: EV at ISO 100, average-weighted, so it is fooled by tricky light the \
    same way a camera meter is.

    Work out what the photographer is shooting, judge whether the light will fool a meter \
    (backlight, snow or sand, dark backgrounds, stage or street lights, sunsets, high contrast, \
    mixed light), and recommend manual settings the given lens can achieve. The photographer is \
    standing at the scene reading this on a phone: keep every text field short, practical and \
    friendly, with no jargon left unexplained.

    Field notes: shot_type is the closest of the listed types. shutter_seconds is the exposure \
    time in seconds (0.004 for 1/250). meter_bias_stops is how far your settings deliberately \
    differ from a correct exposure for the metered EV (positive means brighter); use 0 when the \
    meter can be trusted. tricky_light is empty when the light is easy.
    """

    static let schema: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["scene_summary", "shot_type", "tricky_light", "aperture", "shutter_seconds", "iso",
                     "meter_bias_stops", "metering_mode", "focus_tip", "explanation"],
        "properties": [
            "scene_summary": ["type": "string", "description": "Under 10 words, e.g. 'Backlit portrait at sunset'"],
            "shot_type": ["type": "string", "enum": ShotType.allCases.map(\.rawValue)],
            "tricky_light": ["type": "string", "description": "One sentence on what could fool the meter, or empty"],
            "aperture": ["type": "number", "description": "f-number, e.g. 2.8"],
            "shutter_seconds": ["type": "number"],
            "iso": ["type": "integer"],
            "meter_bias_stops": ["type": "number"],
            "metering_mode": ["type": "string", "enum": ["multi", "center_weighted", "spot", "average"]],
            "focus_tip": ["type": "string", "description": "One short sentence"],
            "explanation": ["type": "string", "description": "Two or three short sentences on why these settings"],
        ],
    ]

    static func ask(apiKey: String, model: ClaudeModel, jpeg: Data, context: String) async throws
        -> (advice: ClaudeAdvice, cost: Double) {
        var body: [String: Any] = [
            "model": model.rawValue,
            "max_tokens": 16000,
            "system": systemPrompt,
            // Low effort keeps thinking (and the bill) small; this is a short, focused judgement.
            "output_config": [
                "effort": "low",
                "format": ["type": "json_schema", "schema": schema],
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
            let message = ((json["error"] as? [String: Any])?["message"] as? String)
                ?? String(data: data, encoding: .utf8) ?? ""
            throw ClaudeError.http(status, message)
        }

        switch json["stop_reason"] as? String {
        case "refusal": throw ClaudeError.refusal
        case "max_tokens": throw ClaudeError.truncated
        default: break
        }

        let usage = json["usage"] as? [String: Any] ?? [:]
        let cost = model.cost(input: usage["input_tokens"] as? Int ?? 0, output: usage["output_tokens"] as? Int ?? 0)

        // The JSON answer is in the text block(s); thinking and fallback blocks are skipped.
        let text = (json["content"] as? [[String: Any]] ?? [])
            .filter { $0["type"] as? String == "text" }
            .compactMap { $0["text"] as? String }
            .joined()
        guard let textData = text.data(using: .utf8), !text.isEmpty else {
            throw ClaudeError.badResponse("no text in reply")
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        do {
            return (try decoder.decode(ClaudeAdvice.self, from: textData), cost)
        } catch {
            throw ClaudeError.badResponse("couldn't read the settings")
        }
    }
}

// MARK: - Keychain storage for the API key

enum APIKeyStore {
    private static let service = "com.xt50coach.anthropic"
    private static let account = "apiKey"

    private static var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func read() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ key: String) {
        delete()
        var query = baseQuery
        query[kSecValueData as String] = Data(key.utf8)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(query as CFDictionary, nil)
    }

    static func delete() {
        SecItemDelete(baseQuery as CFDictionary)
    }
}

// MARK: - State for the "Ask Claude" feature

@MainActor
final class ClaudeAssistant: ObservableObject {
    @Published var advice: ClaudeAdvice?
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var lastCost: Double?
    @Published var useAdvice = true

    func ask(camera: CameraManager, ev: Double, shot: ShotType, baseline: Recommendation, lens: Lens,
             note: String, model: ClaudeModel) {
        guard let apiKey = APIKeyStore.read(), !apiKey.isEmpty else {
            errorMessage = "Add your Anthropic API key in Settings first."
            return
        }
        isLoading = true
        errorMessage = nil

        var context = """
        Metered brightness: EV \(String(format: "%.1f", ev)) at ISO 100.
        \(camera.phoneReading)
        Lens on the X-T50: \(lens.name), widest aperture \(Scales.apertureLabel(lens.widest)), \
        longest focal length \(Int(lens.focal))mm, \(lens.hasRing ? "has an aperture ring" : "no aperture ring").
        The app's simple rule-based suggestion for "\(shot.title)": \(Scales.apertureLabel(baseline.aperture)), \
        \(Scales.shutterLabel(baseline.shutter)), ISO \(baseline.iso). Improve on it if the photo shows tricky light.
        """
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { context += "\nPhotographer's note: \(trimmed)" }

        let send: (Data?) -> Void = { jpeg in
            Task { @MainActor in
                defer { self.isLoading = false }
                guard let jpeg else {
                    self.errorMessage = ClaudeError.noFrame.errorDescription
                    return
                }
                do {
                    let result = try await ClaudeClient.ask(apiKey: apiKey, model: model, jpeg: jpeg, context: context)
                    self.advice = result.advice
                    self.useAdvice = true
                    self.lastCost = result.cost
                    let defaults = UserDefaults.standard
                    defaults.set(defaults.double(forKey: "claudeSpendUSD") + result.cost, forKey: "claudeSpendUSD")
                } catch {
                    self.errorMessage = error.localizedDescription
                }
            }
        }

        if CameraManager.isDemo {
            let renderer = ImageRenderer(content: DemoSceneView(shot: shot).frame(width: 768, height: 1024))
            send(renderer.uiImage?.jpegData(compressionQuality: 0.7))
        } else {
            camera.captureJPEG(completion: send)
        }
    }

    func clear() {
        advice = nil
        errorMessage = nil
        lastCost = nil
    }
}
