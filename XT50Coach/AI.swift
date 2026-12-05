import Foundation
import Security
import SwiftUI

// MARK: - Providers and models

enum AIProvider: String, CaseIterable, Identifiable {
    case claude, gemini

    var id: String { rawValue }

    var title: String {
        switch self {
        case .claude: return "Claude"
        case .gemini: return "Gemini"
        }
    }

    var company: String {
        switch self {
        case .claude: return "Anthropic"
        case .gemini: return "Google"
        }
    }

    var models: [AIModel] { AIModel.all.filter { $0.provider == self } }
    var defaultModel: AIModel { models[0] }

    var keyPlaceholder: String {
        switch self {
        case .claude: return "Anthropic API key (sk-ant-…)"
        case .gemini: return "Gemini API key (from AI Studio)"
        }
    }

    /// Keychain service name. The Claude one predates Gemini support, so existing keys keep working.
    var keychainService: String {
        switch self {
        case .claude: return "com.xt50coach.anthropic"
        case .gemini: return "com.xt50coach.gemini"
        }
    }

    var spendKey: String {
        switch self {
        case .claude: return "claudeSpendUSD"
        case .gemini: return "geminiSpendUSD"
        }
    }

    var modelKey: String {
        switch self {
        case .claude: return "claudeModel"
        case .gemini: return "geminiModel"
        }
    }

    var settingsFooter: String {
        switch self {
        case .claude:
            return "Each tap sends one downscaled photo and the light reading to Anthropic, billed to your API key; prices are estimates. Create a key in the Claude Console at platform.claude.com. The key stays in this iPhone's Keychain and is only sent to api.anthropic.com."
        case .gemini:
            return "Each tap sends one downscaled photo and the light reading to Google; prices are paid-tier estimates. Create a key in Google AI Studio (aistudio.google.com). Hydrogen and Flash-Lite also work with a free-tier key, but Google may use free-tier requests to improve its products. The key stays in this iPhone's Keychain and is only sent to generativelanguage.googleapis.com."
        }
    }
}

struct AIModel: Identifiable, Hashable {
    let id: String
    let provider: AIProvider
    let title: String
    /// USD per million tokens.
    let inputPrice: Double
    let outputPrice: Double
    var note: String? = nil

    static let all: [AIModel] = [
        AIModel(id: "claude-opus-5-5", provider: .claude, title: "Opus 5.5", inputPrice: 4, outputPrice: 20),
        AIModel(id: "claude-sonnet-5-5", provider: .claude, title: "Sonnet 5.5", inputPrice: 2, outputPrice: 10),
        AIModel(id: "claude-haiku-5-5", provider: .claude, title: "Haiku 5.5", inputPrice: 0.10, outputPrice: 0.50),
        AIModel(id: "gemini-4-hydrogen", provider: .gemini, title: "Gemini 4 Hydrogen", inputPrice: 1.50,
                outputPrice: 7.50, note: "free tier"),
        AIModel(id: "gemini-4-carbon", provider: .gemini, title: "Gemini 4 Carbon", inputPrice: 4, outputPrice: 20),
        AIModel(id: "gemini-4-neon", provider: .gemini, title: "Gemini 4 Neon", inputPrice: 3, outputPrice: 15),
        AIModel(id: "gemini-3.5-flash-lite", provider: .gemini, title: "Gemini 3.5 Flash-Lite", inputPrice: 0.30,
                outputPrice: 2.50, note: "free tier"),
    ]

    static func find(_ id: String, provider: AIProvider) -> AIModel {
        all.first { $0.id == id && $0.provider == provider } ?? provider.defaultModel
    }

    /// Anthropic's server-side refusal fallback is available on Opus 5.5 and Sonnet 5.5.
    var supportsFallback: Bool { provider == .claude && id != "claude-haiku-5-5" }

    func cost(input: Int, output: Int) -> Double {
        Double(input) * inputPrice / 1_000_000 + Double(output) * outputPrice / 1_000_000
    }

    /// Rough per-ask estimate: ~1.8K input tokens (1024px photo + prompt), ~1K output including thinking.
    var estimateLabel: String { Self.format(cost(input: 1800, output: 1000)) }

    var pickerLabel: String {
        "\(title) · ≈\(estimateLabel)" + (note.map { " · \($0)" } ?? "")
    }

    static func format(_ usd: Double) -> String {
        if usd < 0.001 { return "<0.1¢" }
        if usd < 0.01 { return String(format: "%.1f¢", usd * 100) }
        if usd < 1 { return String(format: "%.0f¢", usd * 100) }
        return String(format: "$%.2f", usd)
    }
}

// MARK: - Structured advice (same schema for every provider)

struct AIAdvice: Codable, Equatable {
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

    /// Names as they appear in the camera's PHOTOMETRY menu.
    var meteringLabel: String {
        switch meteringMode {
        case "spot": return "Spot"
        case "center_weighted": return "Center weighted"
        case "average": return "Average"
        default: return "Multi"
        }
    }

    /// Snap the model's numbers to values the camera and lens can actually set.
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
                              metering: meteringMode == "multi" ? nil : meteringLabel,
                              ignoresMeter: shot == .astro)
    }

    static let demo = AIAdvice(
        sceneSummary: "Backlit portrait against a bright sky",
        shotType: "portrait",
        trickyLight: "The bright sky behind your subject will fool the meter into making their face too dark.",
        aperture: 2.8, shutterSeconds: 1.0 / 500, iso: 125, meterBiasStops: 1.3, meteringMode: "spot",
        focusTip: "Put the focus point on the nearest eye.",
        explanation: "Expose for the face, not the sky: these settings are about 1⅓ stops brighter than the meter suggests. The sky will go bright, which looks airy and natural.")
}

enum AIError: LocalizedError {
    case noFrame
    case http(AIProvider, Int, String)
    case badKey(AIProvider)
    case refusal(AIProvider)
    case truncated(AIProvider)
    case badResponse(AIProvider, String)

    var errorDescription: String? {
        switch self {
        case .noFrame: return "Couldn't grab a frame from the camera."
        case let .badKey(p): return "Your \(p.title) API key was rejected. Check it in Settings."
        case .http(_, 429, _): return "Rate limited. Wait a moment and try again."
        case let .http(p, code, message): return "\(p.title) API error \(code): \(message)"
        case let .refusal(p): return "\(p.title) declined this request."
        case let .truncated(p): return "\(p.title)'s answer was cut off. Try again."
        case let .badResponse(p, detail): return "Unexpected response from \(p.title): \(detail)"
        }
    }
}

/// Prompt and output schema shared by the Claude and Gemini clients.
enum AIPrompt {
    static let system = """
    You are a photography coach helping a beginner shoot in full manual on a Fujifilm X-T50 \
    (APS-C, in-body stabilisation, base ISO 125, ISO 125-12800, mechanical shutter 1/4000s-30s, \
    electronic shutter to 1/32000s). You receive a phone photo of the scene and a reflected-light \
    reading from the phone: EV at ISO 100, average-weighted, so it is fooled by tricky light the \
    same way a camera meter is. In very dark scenes the phone reading is unreliable.

    Work out what the photographer is shooting, judge whether the light will fool a meter \
    (backlight, snow or sand, dark backgrounds, stage or street lights, sunsets, high contrast, \
    mixed light, night sky), and recommend manual settings the given lens can achieve. The \
    photographer is standing at the scene reading this on a phone: keep every text field short, \
    practical and friendly, with no jargon left unexplained.

    Field notes: shot_type is the closest of the listed types (astro means stars or the Milky Way). \
    shutter_seconds is the exposure time in seconds (0.004 for 1/250). meter_bias_stops is how far \
    your settings deliberately differ from a correct exposure for the metered EV (positive means \
    brighter); use 0 when the meter can be trusted. tricky_light is empty when the light is easy.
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

    static func decode(_ text: String, provider: AIProvider) throws -> AIAdvice {
        guard let data = text.data(using: .utf8), !text.isEmpty else {
            throw AIError.badResponse(provider, "no text in reply")
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        do {
            return try decoder.decode(AIAdvice.self, from: data)
        } catch {
            throw AIError.badResponse(provider, "couldn't read the settings")
        }
    }

    static func errorMessage(_ json: [String: Any], data: Data) -> String {
        ((json["error"] as? [String: Any])?["message"] as? String) ?? String(data: data, encoding: .utf8) ?? ""
    }
}

// MARK: - Keychain storage for API keys (one per provider)

enum APIKeyStore {
    private static let account = "apiKey"

    private static func baseQuery(_ provider: AIProvider) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: provider.keychainService,
         kSecAttrAccount as String: account]
    }

    static func read(_ provider: AIProvider) -> String? {
        var query = baseQuery(provider)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ key: String, for provider: AIProvider) {
        delete(provider)
        var query = baseQuery(provider)
        query[kSecValueData as String] = Data(key.utf8)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(query as CFDictionary, nil)
    }

    static func delete(_ provider: AIProvider) {
        SecItemDelete(baseQuery(provider) as CFDictionary)
    }
}

// MARK: - State for the "Ask AI" feature

@MainActor
final class AIAssistant: ObservableObject {
    @Published var advice: AIAdvice?
    @Published var answeredBy: AIProvider?
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var lastCost: Double?
    @Published var useAdvice = true

    func ask(camera: CameraManager, ev: Double, shot: ShotType, baseline: Recommendation, lens: Lens,
             note: String, model: AIModel) {
        let provider = model.provider
        guard let apiKey = APIKeyStore.read(provider), !apiKey.isEmpty else {
            errorMessage = "Add your \(provider.company) API key in Settings first."
            return
        }
        isLoading = true
        errorMessage = nil

        var context = """
        Metered brightness: EV \(String(format: "%.1f", ev)) at ISO 100.
        \(camera.phoneReading)
        Lens on the X-T50: \(lens.name), widest aperture \(Scales.apertureLabel(lens.widest)), \
        focal length \(Int(lens.shortest))\(lens.isZoom ? "-\(Int(lens.focal))" : "")mm, \
        \(lens.hasRing ? "has an aperture ring" : "no aperture ring").
        The app's simple rule-based suggestion for "\(shot.title)": \(Scales.apertureLabel(baseline.aperture)), \
        \(Scales.shutterLabel(baseline.shutter)), ISO \(baseline.iso). Improve on it if the photo shows tricky light.
        """
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { context += "\nPhotographer's note: \(trimmed)" }

        let send: (Data?) -> Void = { jpeg in
            Task { @MainActor in
                defer { self.isLoading = false }
                guard let jpeg else {
                    self.errorMessage = AIError.noFrame.errorDescription
                    return
                }
                do {
                    let result: (advice: AIAdvice, cost: Double)
                    switch provider {
                    case .claude:
                        result = try await ClaudeClient.ask(apiKey: apiKey, model: model, jpeg: jpeg, context: context)
                    case .gemini:
                        result = try await GeminiClient.ask(apiKey: apiKey, model: model, jpeg: jpeg, context: context)
                    }
                    self.advice = result.advice
                    self.answeredBy = provider
                    self.useAdvice = true
                    self.lastCost = result.cost
                    let defaults = UserDefaults.standard
                    defaults.set(defaults.double(forKey: provider.spendKey) + result.cost, forKey: provider.spendKey)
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
        answeredBy = nil
        errorMessage = nil
        lastCost = nil
    }
}
