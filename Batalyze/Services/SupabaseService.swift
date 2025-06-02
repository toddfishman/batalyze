import Foundation
import Supabase

class SupabaseService {
    static let shared = SupabaseService()

    let client: SupabaseClient

    private init() {
        // Ensure the plist is located in the Resources directory if that's where it was placed.
        // Bundle.main.path will search the main bundle's resources.
        guard let plistPath = Bundle.main.path(forResource: "SupabaseConfig", ofType: "plist") else {
            fatalError("SupabaseConfig.plist not found. Ensure it's added to the project and target, and is in a discoverable location like 'Resources'.")
        }
        
        guard let plist = NSDictionary(contentsOfFile: plistPath) else {
            fatalError("Could not read SupabaseConfig.plist. Check its format and integrity.")
        }

        guard let supabaseURLString = plist["SUPABASE_URL"] as? String,
              let supabaseAnonKey = plist["SUPABASE_ANON_KEY"] as? String else {
            fatalError("SUPABASE_URL or SUPABASE_ANON_KEY not found or not strings in SupabaseConfig.plist.")
        }

        guard !supabaseURLString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !supabaseURLString.uppercased().contains("YOUR_SUPABASE_URL_HERE") else {
            fatalError("Please replace placeholder value for SUPABASE_URL in SupabaseConfig.plist with your actual Supabase URL.")
        }
        
        guard !supabaseAnonKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !supabaseAnonKey.uppercased().contains("YOUR_SUPABASE_ANON_KEY_HERE") else {
            fatalError("Please replace placeholder value for SUPABASE_ANON_KEY in SupabaseConfig.plist with your actual Supabase Anon Key.")
        }
        
        guard let url = URL(string: supabaseURLString) else {
            fatalError("Invalid SUPABASE_URL in SupabaseConfig.plist: '\(supabaseURLString)'")
        }

        // Initialize the Supabase client
        // Options can be configured here if needed, e.g., custom schema, headers, etc.
        // let clientOptions = SupabaseClientOptions(schema: "public")
        // self.client = SupabaseClient(supabaseURL: url, supabaseKey: supabaseAnonKey, options: clientOptions)
        self.client = SupabaseClient(supabaseURL: url, supabaseKey: supabaseAnonKey)
        
        print("Supabase client initialized successfully with URL: \(url.absoluteString)")
        // You can add a small test query here if you want to verify connection immediately,
        // but be mindful of doing network operations in a synchronous init.
        // For example (async):
        // Task {
        //     do {
        //         let result = try await client.database.from("some_table").select().limit(1).execute()
        //         print("Supabase test query successful: \(result.status)")
        //     } catch {
        //         print("Supabase test query failed: \(error)")
        //     }
        // }
    }
}
