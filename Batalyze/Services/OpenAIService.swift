import Foundation

/// Lightweight OpenAI Chat Completions client built directly on `URLSession`.
///
/// This intentionally avoids a third-party SDK so the project has one fewer
/// dependency to resolve. It reads the API key from `OpenAIConfig.plist`; when
/// the key is missing or still a placeholder, `isConfigured` is `false` and
/// `chatCompletion` throws `OpenAIError.notConfigured` instead of crashing.
///
/// NOTE: Shipping an OpenAI key inside the app bundle is insecure — anyone can
/// extract it from a distributed binary. Before release, move these calls behind
/// a backend proxy (e.g. a Supabase Edge Function) that holds the key server-side.
struct OpenAIService {
    static let shared = OpenAIService()

    let apiKey: String
    let isConfigured: Bool

    private init() {
        var key = ""
        var configured = false

        if let plistPath = Bundle.main.path(forResource: "OpenAIConfig", ofType: "plist"),
           let plist = NSDictionary(contentsOfFile: plistPath),
           let apiKey = plist["OPENAI_API_KEY"] as? String,
           !apiKey.uppercased().contains("YOUR_OPENAI_API_KEY_HERE"),
           !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            key = apiKey
            configured = true
        } else {
            print("⚠️ OpenAIService: OpenAIConfig.plist is missing or still contains a placeholder key. " +
                  "AI coaching is disabled until a real key is provided.")
        }

        self.apiKey = key
        self.isConfigured = configured
    }

    /// Sends a single-turn chat completion request and returns the assistant's reply text.
    func chatCompletion(systemPrompt: String,
                        userMessage: String,
                        model: String = "gpt-4o",
                        temperature: Double = 0.5,
                        maxTokens: Int = 300) async throws -> String {
        guard isConfigured else { throw OpenAIError.notConfigured }

        var request = URLRequest(url: URL(string: "https://api.openai.com/v1/chat/completions")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let body: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userMessage]
            ],
            "temperature": temperature,
            "max_tokens": maxTokens
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw OpenAIError.api(message: "No HTTP response from OpenAI.")
        }
        guard (200..<300).contains(http.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? "Unknown error (status \(http.statusCode))"
            throw OpenAIError.api(message: message)
        }

        let decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
        guard let content = decoded.choices.first?.message.content, !content.isEmpty else {
            throw OpenAIError.api(message: "OpenAI returned no message content.")
        }
        return content
    }

    private struct ChatResponse: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable { let content: String }
            let message: Message
        }
        let choices: [Choice]
    }

    enum OpenAIError: LocalizedError {
        case notConfigured
        case api(message: String)

        var errorDescription: String? {
            switch self {
            case .notConfigured:
                return "OpenAI API key not configured. Add your key to OpenAIConfig.plist."
            case .api(let message):
                return message
            }
        }
    }
}
