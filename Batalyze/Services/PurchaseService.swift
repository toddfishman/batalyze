import Foundation
import RevenueCat // RevenueCat SDK (module name is `RevenueCat`, package `purchases-ios`)
import Combine // For ObservableObject

/// Manages RevenueCat configuration and entitlement state, and mirrors subscription
/// status into the user's Supabase profile.
///
/// Every call into the RevenueCat SDK is guarded by `Purchases.isConfigured` so the
/// app behaves safely when `RevenueCatConfig.plist` still holds a placeholder key
/// (the SDK traps if you touch `Purchases.shared` before `configure` is called).
class PurchaseService: NSObject, ObservableObject {
    static let shared = PurchaseService()

    @Published var activeEntitlementIDs: Set<String> = []

    private override init() {
        super.init()
        // initializePurchasesSDK() is called once from BatalyzeApp.init().
    }

    func initializePurchasesSDK() {
        guard let plistPath = Bundle.main.path(forResource: "RevenueCatConfig", ofType: "plist"),
              let plist = NSDictionary(contentsOfFile: plistPath) else {
            print("⚠️ PurchaseService: RevenueCatConfig.plist not found. Subscriptions disabled.")
            return
        }

        guard let apiKey = plist["REVENUECAT_API_KEY"] as? String else {
            print("⚠️ PurchaseService: REVENUECAT_API_KEY not found in RevenueCatConfig.plist. Subscriptions disabled.")
            return
        }

        if apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || apiKey.uppercased().contains("YOUR_REVENUECAT_API_KEY_HERE") {
            print("⚠️ PurchaseService: RevenueCatConfig.plist still contains a placeholder key. Subscriptions disabled.")
            return
        }

        Purchases.logLevel = .debug
        Purchases.configure(withAPIKey: apiKey)
        print("RevenueCat SDK configured successfully.")

        updateActiveEntitlements()
    }

    func updateActiveEntitlements(completion: ((Set<String>) -> Void)? = nil) {
        guard Purchases.isConfigured else {
            completion?([])
            return
        }
        Purchases.shared.getCustomerInfo { [weak self] customerInfo, error in
            guard let self = self else { return }
            DispatchQueue.main.async {
                if let error = error {
                    print("RevenueCat: Error fetching customer info: \(error.localizedDescription)")
                    self.activeEntitlementIDs = []
                    completion?([])
                    return
                }

                var entitlements: Set<String> = []
                if let activeKeys = customerInfo?.entitlements.active.keys {
                    entitlements = Set(activeKeys)
                }
                self.activeEntitlementIDs = entitlements
                print("RevenueCat: Updated active entitlements: \(entitlements)")

                // Mirror to Supabase (best effort) once we know the signed-in user.
                Task { await self.syncSubscriptionStatusToSupabaseForCurrentUser(entitlements: entitlements) }

                completion?(entitlements)
            }
        }
    }

    private func syncSubscriptionStatusToSupabaseForCurrentUser(entitlements: Set<String>) async {
        guard SupabaseService.shared.isConfigured else { return }
        guard let session = try? await SupabaseService.shared.client.auth.session else {
            print("PurchaseService: No Supabase session; skipping subscription sync.")
            return
        }
        await syncSubscriptionStatusToSupabase(userId: session.user.id.uuidString, entitlements: entitlements)
    }

    private func syncSubscriptionStatusToSupabase(userId: String, entitlements: Set<String>) async {
        guard !userId.isEmpty else { return }

        let isSubscribed = !entitlements.isEmpty
        let activeEntitlementsArray = Array(entitlements)

        print("PurchaseService: Syncing to Supabase for user \(userId): is_subscribed = \(isSubscribed), active_entitlements = \(activeEntitlementsArray)")

        struct ProfileUpdate: Encodable {
            let is_subscribed: Bool
            let active_entitlements: [String]
        }

        let updateData = ProfileUpdate(is_subscribed: isSubscribed, active_entitlements: activeEntitlementsArray)

        do {
            try await SupabaseService.shared.client
                .from("user_profiles")
                .update(updateData)
                .eq("id", value: userId)
                .execute()
            print("PurchaseService: Successfully synced subscription status to Supabase for user \(userId).")
        } catch {
            print("PurchaseService: Error syncing subscription status to Supabase for user \(userId): \(error.localizedDescription)")
        }
    }

    func hasActiveEntitlement(_ entitlementID: String) -> Bool {
        return activeEntitlementIDs.contains(entitlementID)
    }

    func identifyUser(supabaseUserID: String) {
        guard Purchases.isConfigured else { return }
        guard !supabaseUserID.isEmpty else {
            print("RevenueCat: Error - Supabase User ID is empty. Cannot identify user.")
            return
        }
        print("RevenueCat: Identifying user with App User ID - \(supabaseUserID)")
        Purchases.shared.logIn(supabaseUserID) { [weak self] customerInfo, created, error in
            guard let self = self else { return }
            if let error = error {
                print("RevenueCat: Error logging in user \(supabaseUserID): \(error.localizedDescription)")
            } else {
                let activeEntitlements = customerInfo?.entitlements.active.keys.joined(separator: ", ") ?? "None"
                print("RevenueCat: User \(supabaseUserID) logged in. Created: \(created). Active: [\(activeEntitlements)]")
                self.updateActiveEntitlements()
            }
        }
    }

    func logoutUser() {
        guard Purchases.isConfigured else { return }
        print("RevenueCat: Logging out user (resetting App User ID).")
        Purchases.shared.logOut { [weak self] customerInfo, error in
            if let error = error {
                print("RevenueCat: Error logging out user: \(error.localizedDescription)")
            } else {
                let activeEntitlements = customerInfo?.entitlements.active.keys.joined(separator: ", ") ?? "None"
                print("RevenueCat: User logged out. Anonymous entitlements: [\(activeEntitlements)]")
            }
            DispatchQueue.main.async { self?.activeEntitlementIDs = [] }
        }
    }
}
