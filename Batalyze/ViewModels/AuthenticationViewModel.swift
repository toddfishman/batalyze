import Foundation
import Supabase
import Combine // For @Published and Task

class AuthenticationViewModel: ObservableObject {
    @Published var isAuthenticated: Bool = false
    @Published var user: User?
    @Published var authError: String? // Simplified error reporting for UI
    // @Published var userProfile: UserProfile? // Optional: if you want to publish the fetched profile

    private var authSubscription: AnyCancellable?
    private let supabaseClient = SupabaseService.shared.client
    private let USER_PROFILES_TABLE = "user_profiles"


    init() {
        checkAuthState()

        // Listen for auth state changes
        authSubscription = supabaseClient.auth.authStateChanges
            .receive(on: DispatchQueue.main)
            .sink { [weak self] event, session in
                print("Auth event: \(event), session: \(String(describing: session))")
                self?.user = session?.user
                self?.isAuthenticated = session?.user != nil
                
                if event == .signedIn, let user = session?.user {
                    // Ensure this doesn't run excessively if already handled by initial check
                    // Or if user object already contains profile data from a custom JWT claim.
                    // For now, simple upsert on SIGNED_IN.
                    print("authStateChanges: .signedIn event detected, user ID: \(user.id)")
                    Task { [weak self] in // Launch a new Task for the async upsert
                        await self?.upsertUserProfile(for: user)
                        // After upserting profile, identify user with RevenueCat
                        PurchaseService.shared.identifyUser(supabaseUserID: user.id.uuidString)
                    }
                }
                
                if event == .signedOut {
                    // Ensure user is nil on explicit sign out
                    print("authStateChanges: .signedOut event detected.")
                    self?.user = nil
                    self.isAuthenticated = false
                    // self?.userProfile = nil // Clear profile on sign out
                }
            }
    }
    
    private func upsertUserProfile(for user: User) async {
        print("Attempting to upsert user profile for user ID: \(user.id)")
        // Prepare the profile data for upsert
        // We only set fields that are directly available or have sensible defaults.
        // 'id' is crucial and must match the authenticated user's ID.
        // 'email' can be taken from the user object.
        // Other fields like 'full_name' could be collected later.
        // 'is_subscribed' might default to false.
        let profileData = UserProfile(
            id: user.id,
            email: user.email,
            fullName: nil, // Or a default if desired, e.g., user.email?.components(separatedBy: "@").first
            isSubscribed: false,
            createdAt: nil, // Supabase handles this with default now() on insert
            updatedAt: nil  // Supabase handles this with default now() on update
        )

        do {
            // Perform an upsert operation.
            // This will insert a new row if no row matches the 'id',
            // or update the existing row if it does.
            // The `returning: .representation` option is not strictly needed here
            // unless we want to immediately use the (potentially updated) profile.
            try await supabaseClient.database
                .from(USER_PROFILES_TABLE) // Ensure this table name matches your Supabase setup
                .upsert(profileData) // `profileData` must conform to Encodable
                .execute() // `execute(count: .exact(1))` could be used if you expect exactly one row to be affected or want an error otherwise
            
            print("User profile upsert successful for user ID: \(user.id).")
            // Optionally, fetch and store the profile in the ViewModel if needed immediately
            // await fetchUserProfile(for: user) // You would need to implement fetchUserProfile
        } catch {
            let errorMsg = "Error upserting user profile for \(user.id): \(error.localizedDescription)"
            print(errorMsg)
            // Update authError on the main thread if it's used by UI that observes it
            // DispatchQueue.main.async { self.authError = errorMsg }
            // Be cautious about overwriting other auth errors if this runs in background
        }
    }


    func checkAuthState() {
        Task { @MainActor in // Ensure UI updates on main thread
            do {
                // Check if there's an active session. This might involve a network request.
                // Supabase client often tries to restore session from storage.
                let session = try await supabaseClient.auth.session
                self.user = session.user
                self.isAuthenticated = session.user != nil
                print("Initial auth check: User is \(self.isAuthenticated ? "authenticated" : "not authenticated"). Email: \(session.user.email ?? "N/A")")
                
                if let user = session.user, self.isAuthenticated {
                    // Call upsert for the initially authenticated user
                    print("checkAuthState: User is authenticated, proceeding to upsert profile.")
                    await self.upsertUserProfile(for: user)
                    // After upserting profile, identify user with RevenueCat
                    PurchaseService.shared.identifyUser(supabaseUserID: user.id.uuidString)
                }

            } catch {
                // This catch block will be hit if there's no active session or an error occurs.
                // It's normal for this to error if the user is not logged in (e.g., "Auth session not found").
                self.user = nil
                self.isAuthenticated = false
                // Avoid setting authError for "no session" type errors, as it's an expected state.
                // Only set for unexpected errors.
                if !(error is AuthError && (String(describing: error).contains("Auth session not found") || String(describing: error).contains("missing_required_parameter"))) {
                     self.authError = "Error checking auth state: \(error.localizedDescription)"
                }
                print("Error checking initial auth state (or no session found): \(error)")
            }
        }
    }

    func signInWithApple(idToken: String, nonce: String) {
        Task { @MainActor in
            self.authError = nil
            print("Attempting Apple Sign-In with token: \(idToken.prefix(10))... nonce: \(nonce)")
            // TODO: Actual Apple ID token and nonce must be obtained from ASAuthorizationAppleIDCredential
            if idToken.contains("PLACEHOLDER") {
                self.authError = "Error: Placeholder Apple ID Token used. Real token required."
                print(self.authError!)
                return
            }
            do {
                try await supabaseClient.auth.signInWithIdToken(provider: .apple, idToken: idToken, nonce: nonce)
                print("Apple Sign-In successful (Supabase call). Auth state will update via listener.")
            } catch {
                self.authError = "Apple Sign-In Error: \(error.localizedDescription)"
                print("Supabase Apple Sign-In error: \(error)")
            }
        }
    }

    func signInWithGoogle(idToken: String) {
        Task { @MainActor in
            self.authError = nil
            print("Attempting Google Sign-In with token: \(idToken.prefix(10))...")
            // TODO: Actual Google ID token must be obtained from GoogleSignInSDK (GIDSignInResult)
            if idToken.contains("PLACEHOLDER") {
                self.authError = "Error: Placeholder Google ID Token used. Real token required."
                print(self.authError!)
                return
            }
            do {
                try await supabaseClient.auth.signInWithIdToken(provider: .google, idToken: idToken)
                print("Google Sign-In successful (Supabase call). Auth state will update via listener.")
            } catch {
                self.authError = "Google Sign-In Error: \(error.localizedDescription)"
                print("Supabase Google Sign-In error: \(error)")
            }
        }
    }

    func signOut() {
        Task { @MainActor in
            self.authError = nil
            print("Attempting Sign Out...")
            do {
                try await supabaseClient.auth.signOut()
                print("Sign Out successful. Auth state will update via listener.")
                // Logout from RevenueCat after successful Supabase sign out
                PurchaseService.shared.logoutUser()
            } catch {
                self.authError = "Sign Out Error: \(error.localizedDescription)"
                print("Supabase Sign Out error: \(error)")
                // Consider if RC logout should still be attempted if Supabase signout fails
            }
        }
    }
    
    deinit {
        authSubscription?.cancel()
        print("AuthenticationViewModel deinitialized.")
    }
}
