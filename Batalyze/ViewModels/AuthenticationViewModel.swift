import Foundation
import Supabase
import Combine // For ObservableObject / @Published

@MainActor
class AuthenticationViewModel: ObservableObject {
    @Published var isAuthenticated: Bool = false
    @Published var user: User?
    @Published var authError: String? // Simplified error reporting for UI

    private var authStateTask: Task<Void, Never>?
    private let supabaseClient = SupabaseService.shared.client
    private let USER_PROFILES_TABLE = "user_profiles"

    init() {
        checkAuthState()

        // Observe auth state changes. In supabase-swift 2.x `authStateChanges` is an
        // AsyncStream, so we consume it from a long-lived Task (cancelled in deinit).
        authStateTask = Task { [weak self] in
            guard let stream = self?.supabaseClient.auth.authStateChanges else { return }
            for await (event, session) in stream {
                await self?.handleAuthChange(event: event, session: session)
            }
        }
    }

    private func handleAuthChange(event: AuthChangeEvent, session: Session?) async {
        print("Auth event: \(event), session present: \(session != nil)")
        self.user = session?.user
        self.isAuthenticated = session?.user != nil

        if event == .signedIn, let user = session?.user {
            print("authStateChanges: .signedIn event detected, user ID: \(user.id)")
            await upsertUserProfile(for: user)
            PurchaseService.shared.identifyUser(supabaseUserID: user.id.uuidString)
        }

        if event == .signedOut {
            print("authStateChanges: .signedOut event detected.")
            self.user = nil
            self.isAuthenticated = false
        }
    }

    private func upsertUserProfile(for user: User) async {
        print("Attempting to upsert user profile for user ID: \(user.id)")
        let profileData = UserProfile(
            id: user.id,
            email: user.email,
            fullName: nil,
            isSubscribed: false,
            createdAt: nil, // Supabase fills these via column defaults / triggers
            updatedAt: nil
        )

        do {
            try await supabaseClient
                .from(USER_PROFILES_TABLE)
                .upsert(profileData)
                .execute()
            print("User profile upsert successful for user ID: \(user.id).")
        } catch {
            print("Error upserting user profile for \(user.id): \(error.localizedDescription)")
        }
    }

    func checkAuthState() {
        Task { @MainActor in
            do {
                let session = try await supabaseClient.auth.session
                self.user = session.user
                self.isAuthenticated = true
                print("Initial auth check: authenticated. Email: \(session.user.email ?? "N/A")")

                await self.upsertUserProfile(for: session.user)
                PurchaseService.shared.identifyUser(supabaseUserID: session.user.id.uuidString)
            } catch {
                // Expected when there is no stored session (user not logged in).
                self.user = nil
                self.isAuthenticated = false
                print("Initial auth check: no active session (\(error.localizedDescription)).")
            }
        }
    }

    func signInWithApple(idToken: String, nonce: String) {
        Task { @MainActor in
            self.authError = nil
            // TODO: Obtain a real idToken/nonce from ASAuthorizationAppleIDCredential.
            if idToken.contains("PLACEHOLDER") {
                self.authError = "Apple Sign-In is not wired up yet. A real ID token from AuthenticationServices is required."
                print(self.authError!)
                return
            }
            do {
                try await supabaseClient.auth.signInWithIdToken(
                    credentials: .init(provider: .apple, idToken: idToken, nonce: nonce)
                )
                print("Apple Sign-In successful. Auth state will update via listener.")
            } catch {
                self.authError = "Apple Sign-In Error: \(error.localizedDescription)"
                print("Supabase Apple Sign-In error: \(error)")
            }
        }
    }

    func signInWithGoogle(idToken: String) {
        Task { @MainActor in
            self.authError = nil
            // TODO: Obtain a real idToken from the GoogleSignIn SDK.
            if idToken.contains("PLACEHOLDER") {
                self.authError = "Google Sign-In is not wired up yet. A real ID token from the GoogleSignIn SDK is required."
                print(self.authError!)
                return
            }
            do {
                try await supabaseClient.auth.signInWithIdToken(
                    credentials: .init(provider: .google, idToken: idToken)
                )
                print("Google Sign-In successful. Auth state will update via listener.")
            } catch {
                self.authError = "Google Sign-In Error: \(error.localizedDescription)"
                print("Supabase Google Sign-In error: \(error)")
            }
        }
    }

    func signOut() {
        Task { @MainActor in
            self.authError = nil
            do {
                try await supabaseClient.auth.signOut()
                print("Sign Out successful. Auth state will update via listener.")
                PurchaseService.shared.logoutUser()
            } catch {
                self.authError = "Sign Out Error: \(error.localizedDescription)"
                print("Supabase Sign Out error: \(error)")
            }
        }
    }

    deinit {
        authStateTask?.cancel()
        print("AuthenticationViewModel deinitialized.")
    }
}
