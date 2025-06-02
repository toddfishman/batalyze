import Foundation

struct UserProfile: Codable, Equatable, Identifiable { // Made Identifiable for potential SwiftUI List usage
    let id: UUID // Should match the auth.users.id
    var email: String?
    var fullName: String?
    var isSubscribed: Bool?
    var activeEntitlements: [String]? // New property
    var createdAt: Date?
    var updatedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case email
        case fullName = "full_name"
        case isSubscribed = "is_subscribed"
        case activeEntitlements = "active_entitlements" // New CodingKey
        case createdAt = "created_at" // Supabase typically uses "created_at"
        case updatedAt = "updated_at" // Supabase typically uses "updated_at" or handles via trigger
    }
    
    // Default initializer for when creating a new profile before upserting
    // Supabase will fill `created_at` and `updated_at` on its own if they are not provided
    // and have default values (e.g., now()) in the database schema.
    init(id: UUID, 
         email: String?, 
         fullName: String? = nil, 
         isSubscribed: Bool? = false, 
         activeEntitlements: [String]? = nil, // Added to init
         createdAt: Date? = nil, 
         updatedAt: Date? = nil) {
        self.id = id
        self.email = email
        self.fullName = fullName
        self.isSubscribed = isSubscribed
        self.activeEntitlements = activeEntitlements // Initialize new property
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
