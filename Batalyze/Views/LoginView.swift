import SwiftUI

struct LoginView: View {
    @EnvironmentObject var authViewModel: AuthenticationViewModel

    // Nonce for Apple Sign In - should be regenerated for each sign-in attempt in a real app
    // For this placeholder, it's static. In a real app, generate this dynamically and securely.
    private let currentNonce = "EXAMPLE_NONCE_MORE_COMPLEX_NEEDED" 

    var body: some View {
        VStack(spacing: 20) {
            Text("Batalyze")
                .font(.largeTitle.weight(.bold))
                .padding(.bottom, 40)

            // Placeholder for app logo or relevant image
            Image(systemName: "figure.baseball") // Example icon
                .resizable()
                .scaledToFit()
                .frame(width: 100, height: 100)
                .padding(.bottom, 40)


            Button {
                // TODO: Implement actual Apple Sign-In to get real idToken and nonce
                // This requires using AuthenticationServices framework and ASAuthorizationAppleIDButton
                print("Apple Sign-In button tapped. Using placeholder token for Supabase call.")
                authViewModel.signInWithApple(
                    idToken: "PLACEHOLDER_APPLE_ID_TOKEN_REPLACE_ME", // This MUST be replaced with a real token
                    nonce: currentNonce // Nonce should be dynamically generated and verified by Supabase
                )
            } label: {
                HStack {
                    Image(systemName: "applelogo")
                    Text("Sign in with Apple")
                }
            }
            .padding()
            .frame(maxWidth: .infinity)
            .background(Color.black) // Apple's typical button color
            .foregroundColor(.white)
            .cornerRadius(10)
            .shadow(radius: 3)
            

            Button {
                // TODO: Implement actual Google Sign-In to get real idToken
                // This requires using GoogleSignIn SDK
                print("Google Sign-In button tapped. Using placeholder token for Supabase call.")
                authViewModel.signInWithGoogle(idToken: "PLACEHOLDER_GOOGLE_ID_TOKEN_REPLACE_ME") // This MUST be replaced
            } label: {
                HStack {
                    // You might need to add a Google logo asset for a proper button
                    Image(systemName: "g.circle.fill") // Placeholder
                    Text("Sign in with Google")
                }
            }
            .padding()
            .frame(maxWidth: .infinity)
            .background(Color.white) // Google's typical button color
            .foregroundColor(.gray) // Google's typical text color
            .cornerRadius(10)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Color.gray, lineWidth: 1) // Google often has a border
            )
            .shadow(radius: 3)

            if let errorMsg = authViewModel.authError {
                Text(errorMsg)
                    .foregroundColor(.red)
                    .padding()
                    .multilineTextAlignment(.center)
            }
            
            Spacer()
            
            Text("By signing in, you agree to our Terms of Service and Privacy Policy.")
                .font(.caption)
                .multilineTextAlignment(.center)
                .padding(.bottom)
        }
        .padding()
        // Add a background color or image if desired
        // .background(LinearGradient(colors: [.blue.opacity(0.1), .purple.opacity(0.1)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }
}

struct LoginView_Previews: PreviewProvider {
    static var previews: some View {
        LoginView()
            .environmentObject(AuthenticationViewModel()) // Provide a dummy for preview
    }
}
