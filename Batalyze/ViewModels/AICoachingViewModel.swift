import Foundation
import Combine
import OpenAIKit // Assuming OpenAIKit is used

class AICoachingViewModel: ObservableObject {
    @Published var coachingResponse: String?
    @Published var isLoading: Bool = false
    @Published var error: String?

    private let openAIService = OpenAIService.shared

    // System prompt incorporating the Assistant's instructions
    private func getSystemPrompt() -> String {
        // This should mirror the instructions given to the Assistant in the OpenAI dashboard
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
        DispatchQueue.main.async {
            self.isLoading = true
            self.error = nil
            self.coachingResponse = nil // Clear previous response
        }
        print("AICoachingViewModel: Getting coaching advice for metrics: \(swingMetrics)")

        // Convert metrics dictionary to a user-friendly string
        // Sort by key for consistent ordering if that's desirable
        let metricsString = swingMetrics.keys.sorted().map { key in
            // Format values nicely, e.g., Floats/Doubles to 2 decimal places
            let value: Any = swingMetrics[key] ?? "N/A"
            if let doubleValue = value as? Double {
                return "\(key.replacingOccurrences(of: "_", with: " ").capitalized): \(String(format: "%.2f", doubleValue))"
            } else if let intValue = value as? Int {
                return "\(key.replacingOccurrences(of: "_", with: " ").capitalized): \(intValue)"
            } else if let cgPointValue = value as? CGPoint {
                return "\(key.replacingOccurrences(of: "_", with: " ").capitalized): (x: \(String(format: "%.0f", cgPointValue.x)), y: \(String(format: "%.0f", cgPointValue.y)))"
            }
            return "\(key.replacingOccurrences(of: "_", with: " ").capitalized): \(value)"
        }.joined(separator: "\n")
        
        let userMessageContent = "Here are my latest swing metrics:\n\(metricsString)\nPlease provide coaching advice."
        print("AICoachingViewModel: User message content for AI:\n\(userMessageContent)")

        // Prepare messages for Chat Completion
        let systemMessage = ChatMessage(role: .system, content: getSystemPrompt())
        let userMessage = ChatMessage(role: .user, content: userMessageContent)
        
        let messages = [systemMessage, userMessage]

        Task {
            do {
                // Using OpenAIKit's chat completion endpoint
                // Ensure the model identifier is correct (e.g., .gpt4o, .gpt4, .gpt3_5Turbo)
                // Using .gpt4_o based on latest model names.
                let modelToUse: ModelID = .gpt4o // Or .gpt3_5Turbo for faster/cheaper, or specific versions like .gpt4_1106_preview
                
                print("AICoachingViewModel: Sending chat completion request to model: \(modelToUse.id)")
                
                let chatParameters = ChatParameters(
                    model: modelToUse,
                    messages: messages,
                    temperature: 0.5, // Adjust for creativity vs. determinism
                    maxTokens: 200    // Max length of the response
                )
                
                let chatCompletion = try await openAIService.openAIClient.sendChatCompletion(parameters: chatParameters)
                
                if let firstChoiceContent = chatCompletion.choices.first?.message.content {
                    DispatchQueue.main.async {
                        self.coachingResponse = firstChoiceContent
                        self.isLoading = false
                        print("AICoachingViewModel: Received coaching response.")
                    }
                } else {
                    DispatchQueue.main.async {
                        self.error = "No response content received from AI."
                        self.isLoading = false
                        print("AICoachingViewModel: No content in AI response. Choices: \(chatCompletion.choices.count)")
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self.error = "Error getting coaching advice: \(error.localizedDescription)"
                    self.isLoading = false
                    print("AICoachingViewModel: Error sending chat completion - \(error.localizedDescription)")
                }
            }
        }
    }
}
