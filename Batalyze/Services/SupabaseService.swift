import Foundation
import Supabase

/// Wraps the Supabase client.
///
/// The app is designed to launch even when `SupabaseConfig.plist` still contains
/// placeholder values (e.g. on a fresh checkout). In that case `isConfigured`
/// is `false`, the client is created against a harmless placeholder URL, and any
/// network calls simply fail gracefully — the user lands on the login screen
/// rather than the app crashing at startup.
final class SupabaseService {
    static let shared = SupabaseService()

    let client: SupabaseClient
    let isConfigured: Bool

    private init() {
        var url = URL(string: "https://placeholder.supabase.co")!
        var key = "placeholder-anon-key"
        var configured = false

        if let plistPath = Bundle.main.path(forResource: "SupabaseConfig", ofType: "plist"),
           let plist = NSDictionary(contentsOfFile: plistPath),
           let urlString = plist["SUPABASE_URL"] as? String,
           let anonKey = plist["SUPABASE_ANON_KEY"] as? String,
           !urlString.uppercased().contains("YOUR_SUPABASE_URL_HERE"),
           !anonKey.uppercased().contains("YOUR_SUPABASE_ANON_KEY_HERE"),
           !urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           !anonKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let parsedURL = URL(string: urlString) {
            url = parsedURL
            key = anonKey
            configured = true
        } else {
            print("⚠️ SupabaseService: SupabaseConfig.plist is missing or still contains placeholder values. " +
                  "Running in offline mode — authentication is disabled until real credentials are provided.")
        }

        self.client = SupabaseClient(supabaseURL: url, supabaseKey: key)
        self.isConfigured = configured

        if configured {
            print("Supabase client initialized successfully with URL: \(url.absoluteString)")
        }
    }
}
