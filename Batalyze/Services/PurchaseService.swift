import Foundation
import Purchases // RevenueCat SDK
import Combine // For ObservableObject

// Comment for potential cross-ViewModel communication:
// If other ViewModels or services need to react to entitlement changes without directly
// depending on SwiftUI's EnvironmentObject, PurchaseService could expose a
// PassthroughSubject<Set<String>, Never> for activeEntitlementsIDs.
// For example:
// `let activeEntitlementsPublisher = PassthroughSubject<Set<String>, Never>()`
// Then, in `updateActiveEntitlements`, after updating `activeEntitlementIDs`, call:
// `activeEntitlementsPublisher.send(self.activeEntitlementIDs)`
//
// TODO: (Related to AuthenticationViewModel) Consider a mechanism for AuthenticationViewModel
// to refresh its UserProfile data from Supabase if it holds a local copy,
// after PurchaseService syncs subscription status, to ensure UI consistency
// for profile-related views. This could be done via a Combine publisher here
// or a delegate pattern, or by having AuthenticationViewModel re-fetch its profile
// when a significant event like `activeEntitlementsIDs` changes.

class PurchaseService: NSObject, ObservableObject { // Inherit from NSObject and make ObservableObject
    static let shared = PurchaseService()

    @Published var activeEntitlementIDs: Set<String> = []

    private override init() { // Make init private for singleton
        super.init()
        // Note: initializePurchasesSDK is called from BatalyzeApp.swift's init
        // updateActiveEntitlements will be called after SDK init & after login.
    }

    func initializePurchasesSDK() {
        guard let plistPath = Bundle.main.path(forResource: "RevenueCatConfig", ofType: "plist"),
              let plist = NSDictionary(contentsOfFile: plistPath) else {
            print("ERROR: RevenueCatConfig.plist not found. Ensure it's added to the project and target.")
            return
        }

        guard let apiKey = plist["REVENUECAT_API_KEY"] as? String else {
            print("ERROR: REVENUECAT_API_KEY not found as string in RevenueCatConfig.plist.")
            return
        }

        if apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || apiKey.uppercased().contains("YOUR_REVENUECAT_API_KEY_HERE") {
            print("ERROR: Please replace placeholder value in RevenueCatConfig.plist with your actual RevenueCat Public API Key.")
            // Depending on strictness, you might choose not to configure Purchases or to use a sandbox key.
            // For now, we'll just print the error and not configure.
            return
        }

        Purchases.logLevel = .debug // Enable debug logs for development; set to .info or .warn for production
        Purchases.configure(withAPIKey: apiKey)
        print("RevenueCat SDK initialized successfully with API Key: \(apiKey.prefix(5))...\(apiKey.suffix(5))")
        
        // Optional: Set up Purchases Delegate
        // Purchases.shared.delegate = self // If you want to conform to PurchasesDelegate (see commented out extension)
        
        // Fetch initial entitlements for anonymous or cached user
        updateActiveEntitlements()
    }
    
    func updateActiveEntitlements(completion: ((Set<String>) -> Void)? = nil) {
        Purchases.shared.getCustomerInfo { [weak self] customerInfo, error in
            guard let self = self else { return }
            DispatchQueue.main.async {
                if let error = error {
                    print("RevenueCat: Error fetching customer info: \(error.localizedDescription)")
                    self.activeEntitlementIDs = [] // Clear on error or ensure it reflects unknown state
                    completion?([])
                    return
                }
                if let customerInfo = customerInfo {
                    self.activeEntitlementIDs = Set(customerInfo.entitlements.active.keys)
                    print("RevenueCat: Updated active entitlements: \(self.activeEntitlementIDs)")
                    
                    // Sync to Supabase after updating local entitlements
                    // Attempt to get current Supabase user ID
                    // This is a simplified approach. Robust solutions might involve ensuring auth state.
                    let currentSupabaseUserID = SupabaseService.shared.client.auth.currentUser?.id.uuidString
                    
                    if let supabaseId = currentSupabaseUserID, !supabaseId.isEmpty {
                        let newEntitlements = self.activeEntitlementIDs // Capture current value for async task
                        Task { // Launch a new Task for the async network call
                            await self.syncSubscriptionStatusToSupabase(userId: supabaseId, entitlements: newEntitlements)
                        }
                    } else {
                        print("PurchaseService: Could not get Supabase User ID from Supabase client to sync subscription status (user might be anonymous or logged out).")
                    }
                    
                    completion?(self.activeEntitlementsIDs)
                } else {
                    // This case might not be hit if error is nil, but as a safeguard
                    print("RevenueCat: No customer info found, clearing active entitlements.")
                    self.activeEntitlementIDs = []
                    // Also attempt to sync this empty state if a user is logged in
                     let currentSupabaseUserID = SupabaseService.shared.client.auth.currentUser?.id.uuidString
                     if let supabaseId = currentSupabaseUserID, !supabaseId.isEmpty {
                         Task { await self.syncSubscriptionStatusToSupabase(userId: supabaseId, entitlements: []) }
                     }
                    completion?([])
                }
            }
        }
    }

    private func syncSubscriptionStatusToSupabase(userId: String, entitlements: Set<String>) async {
        guard !userId.isEmpty else {
            print("PurchaseService: Supabase User ID is empty, cannot sync subscription status.")
            return
        }
        
        let isSubscribed = !entitlements.isEmpty // Or based on a specific primary entitlement (e.g., contains "pro_access")
        let activeEntitlementsArray = Array(entitlements)

        print("PurchaseService: Syncing to Supabase for user \(userId): is_subscribed = \(isSubscribed), active_entitlements = \(activeEntitlementsArray)")

        struct ProfileUpdate: Encodable { // Local struct for partial update
            let is_subscribed: Bool
            let active_entitlements: [String]
            // Using TIMESTAMPTZ with "now()" default in Supabase is often better for updated_at
            // let updated_at: String // Could be managed by Supabase trigger or set here: ISO8601DateFormatter().string(from: Date())
        }
        
        let updateData = ProfileUpdate(
            is_subscribed: isSubscribed,
            active_entitlements: activeEntitlementsArray
        )

        do {
            try await SupabaseService.shared.client.database
                .from("user_profiles") // Make sure this table name is correct (matches AuthenticationViewModel)
                .update(updateData) // `updateData` must conform to Encodable
                .eq("id", value: userId) // Ensure 'id' is the correct column name for the UUID
                .execute()
            print("PurchaseService: Successfully synced subscription status to Supabase for user \(userId).")
        } catch {
            print("PurchaseService: Error syncing subscription status to Supabase for user \(userId): \(error.localizedDescription)")
            // Consider how to handle transient errors, e.g., retry logic or flagging for later sync.
        }
    }
    
    func hasActiveEntitlement(_ entitlementID: String) -> Bool {
        return activeEntitlementIDs.contains(entitlementID)
    }

    func identifyUser(supabaseUserID: String) {
        guard !supabaseUserID.isEmpty else {
            print("RevenueCat: Error - Supabase User ID is empty. Cannot identify user.")
            return
        }
        print("RevenueCat: Identifying user with App User ID - \(supabaseUserID)")
        Purchases.shared.logIn(supabaseUserID) { [weak self] customerInfo, created, error in
            guard let self = self else { return }
            if let error = error {
                print("RevenueCat: Error logging in user \(supabaseUserID): \(error.localizedDescription)")
                // Potentially clear local entitlements if login fails, or leave as is (reflecting anonymous state)
                // self.activeEntitlementIDs = [] 
            } else {
                let activeEntitlements = customerInfo?.entitlements.active.keys.joined(separator: ", ") ?? "None"
                print("RevenueCat: User \(supabaseUserID) logged in. New RC user created: \(created). Entitlements initially active: [\(activeEntitlements)]")
                // After logging in, update active entitlements based on this user's info
                self.updateActiveEntitlements() 
            }
        }
    }

    func logoutUser() {
        print("RevenueCat: Logging out user (resetting App User ID).")
        Purchases.shared.logOut { customerInfo, error in
            if let error = error {
                print("RevenueCat: Error logging out user: \(error.localizedDescription)")
            } else {
                let activeEntitlements = customerInfo?.entitlements.active.keys.joined(separator: ", ") ?? "None"
                print("RevenueCat: User logged out successfully. Current (anonymous) user entitlements: [\(activeEntitlements)]")
            }
        }
    }
}

// Optional: If you want to handle delegate methods like updated customer info or promotional offers.
/*
extension PurchaseService: PurchasesDelegate {
    func purchases(_ purchases: Purchases, receivedUpdated customerInfo: CustomerInfo) {
        print("RevenueCat Delegate: Received updated CustomerInfo. Active Entitlements: \(customerInfo.entitlements.active.keys.joined(separator: ", "))")
        // TODO: Update app state based on new entitlements
        // e.g., post a notification, update a @Published property in a ViewModel
    }

    // Add other delegate methods if needed
    // func purchases(_ purchases: Purchases, shouldPurchasePromoProduct product: StoreProduct, defermentBlock makeDeferredPurchase: @escaping RCDeferredPromotionalPurchaseBlock) {
    //    ...
    // }
}
*/
