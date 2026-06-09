import Foundation
import Combine
import CoreGraphics // For CGPoint formatting

@MainActor
class AICoachingViewModel: ObservableObject {
    @Published var coachingResponse: String?
    @Published var isLoading: Bool = false
    @Published var error: String?

    private let openAIService = OpenAIService.shared

    // System prompt describing the coaching persona and constraints.
    private func getSystemPrompt() -> String {
        return """
        You are an expert baseball and softball swing coach named 'Coach B'.
        Your goal is to analyze swing metrics provided by the user and offer 2-3 actionable drills or tips to help them improve.
        Focus on:
        1. Positive and encouraging language.
        2. Clear, concise, and easy-to-understand advice.
        3. Drills that can be performed with minimal equipment if possible.
        4. Explaining *why* a particular drill or adjustment is beneficial.

        When you receive swing data, identify areas for improvement and suggest specific drills.
        If bat speed is low, suggest drills for power.
        If bat path is incorrect, suggest drills for staying on plane.
        If eye contact seems off (based on proxy data like head position), emphasize keeping eyes on the ball.

        Structure your response clearly, perhaps using bullet points for drills.
        Do not make up data or metrics not provided. Base your advice solely on the input.
        Keep responses under 150 words if possible.
        """
    }

    func getCoachingAdvice(swingMetrics: [String: Any]) {
        isLoading = true
        error = nil
        coachingResponse = nil
        print("AICoachingViewModel: Getting coaching advice for metrics: \(swingMetrics)")

        // Convert metrics dictionary to a user-friendly, stably-ordered string.
        let metricsString = swingMetrics.keys.sorted().map { key -> String in
            let value: Any = swingMetrics[key] ?? "N/A"
            let label = key.replacingOccurrences(of: "_", with: " ").capitalized
            if let doubleValue = value as? Double {
                return "\(label): \(String(format: "%.2f", doubleValue))"
            } else if let intValue = value as? Int {
                return "\(label): \(intValue)"
            } else if let cgPointValue = value as? CGPoint {
                return "\(label): (x: \(String(format: "%.0f", cgPointValue.x)), y: \(String(format: "%.0f", cgPointValue.y)))"
            }
            return "\(label): \(value)"
        }.joined(separator: "\n")

        let userMessageContent = "Here are my latest swing metrics:\n\(metricsString)\nPlease provide coaching advice."
        print("AICoachingViewModel: User message content for AI:\n\(userMessageContent)")

        Task {
            do {
                let response = try await openAIService.chatCompletion(
                    systemPrompt: getSystemPrompt(),
                    userMessage: userMessageContent,
                    model: "gpt-4o",
                    temperature: 0.5,
                    maxTokens: 300
                )
                self.coachingResponse = response
                self.isLoading = false
                print("AICoachingViewModel: Received coaching response.")
            } catch {
                self.error = error.localizedDescription
                self.isLoading = false
                print("AICoachingViewModel: Error getting coaching advice - \(error.localizedDescription)")
            }
        }
    }
}
