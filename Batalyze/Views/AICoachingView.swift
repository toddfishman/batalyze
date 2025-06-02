import SwiftUI

struct AICoachingView: View {
    @StateObject var viewModel = AICoachingViewModel()
    let swingMetrics: [String: Any] // Passed in when the view is presented

    @Environment(\.dismiss) var dismiss // For dismissing the sheet

    var body: some View {
        NavigationView { // Or Group if not needing a separate nav bar for this sheet
            VStack(alignment: .leading, spacing: 15) {
                // Header removed to use navigationTitle
                // Text("AI Swing Coach")
                //     .font(.largeTitle)
                //     .padding(.bottom)

                Button(action: {
                    viewModel.getCoachingAdvice(swingMetrics: swingMetrics)
                }) {
                    Label("Get Coaching Advice", systemImage: "sparkles.brain.head.fill")
                        .font(.headline)
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(viewModel.isLoading ? Color.gray.opacity(0.5) : Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(10)
                }
                .disabled(viewModel.isLoading)
                .padding(.bottom)

                if viewModel.isLoading {
                    HStack {
                        Spacer()
                        ProgressView("Getting advice from Coach B...")
                        Spacer()
                    }
                    .padding()
                }

                if let errorMsg = viewModel.error {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.red)
                        Text("Error: \(errorMsg)")
                            .foregroundColor(.red)
                    }
                    .padding()
                }

                if let response = viewModel.coachingResponse {
                    ScrollView {
                        VStack(alignment: .leading) {
                            Text("Coach B's Advice:")
                                .font(.title2.weight(.semibold))
                                .padding(.bottom, 5)
                            Text(response)
                                .multilineTextAlignment(.leading)
                                .padding()
                                .frame(maxWidth: .infinity, alignment: .leading) // Ensure text frame expands
                                .background(Color(UIColor.secondarySystemBackground)) // Use system background color
                                .cornerRadius(8)
                        }
                    }
                }
                Spacer() // Pushes content to the top
            }
            .padding()
            .navigationTitle("AI Coach") 
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) { // Or .confirmationAction if modal
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            // Request advice when the view appears if metrics are already present
            .onAppear {
                if !swingMetrics.isEmpty && viewModel.coachingResponse == nil && !viewModel.isLoading {
                    viewModel.getCoachingAdvice(swingMetrics: swingMetrics)
                }
            }
        }
    }
}

struct AICoachingView_Previews: PreviewProvider {
    static var previews: some View {
        AICoachingView(swingMetrics: [
            "batSpeed_mph": 75.2,
            "attackAngle_degrees": 8.5,
            "handSpeed_mph": 22.1,
            "power_kw": 1.8,
            "timeToImpact_ms": 150,
            "notes": "Good contact, slightly under the ball."
        ])
    }
}
