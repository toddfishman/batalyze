import Foundation
import RevenueCat // RevenueCat SDK (module `RevenueCat`, package `purchases-ios`)
import Combine

class PaywallViewModel: ObservableObject {
    @Published var offerings: Offerings?
    @Published var isLoading: Bool = false
    @Published var error: String?

    // Specific packages for easier access in the View
    // Ensure these identifiers match your RevenueCat setup
    @Published var proMonthlyPackage: Package?
    @Published var proAnnualPackage: Package?
    @Published var eliteMonthlyPackage: Package?

    @Published var purchasingState: PurchasingState = .idle
    
    // Identifiers used in RevenueCat dashboard
    // These should match exactly what you have set up in your RevenueCat Products & Offerings.
    // Common practice is to use product identifiers from App Store Connect / Google Play Console.
    private let proMonthlyIdentifier = "monthly_pro" // Example: com.yourapp.pro.monthly
    private let proAnnualIdentifier = "annual_pro"   // Example: com.yourapp.pro.annual
    private let eliteMonthlyIdentifier = "monthly_elite_seat" // Example: com.yourapp.elite.monthly

    init() {
        fetchOfferings()
    }

    func fetchOfferings() {
        DispatchQueue.main.async {
            self.isLoading = true
            self.error = nil
        }
        print("PaywallViewModel: Fetching offerings...")
        guard Purchases.isConfigured else {
            DispatchQueue.main.async {
                self.isLoading = false
                self.error = "Subscriptions are unavailable: RevenueCat is not configured. Add your key to RevenueCatConfig.plist."
            }
            return
        }
        Purchases.shared.getOfferings { [weak self] (offerings, error) in
            guard let self = self else { return }
            DispatchQueue.main.async {
                self.isLoading = false
                if let error = error {
                    self.error = "Error fetching offerings: \(error.localizedDescription)"
                    print("RevenueCat Error fetching offerings: \(error.localizedDescription)")
                } else if let offerings = offerings {
                    self.offerings = offerings
                    print("RevenueCat: Offerings fetched successfully. Number of offerings: \(offerings.all.count). Current offering ID: \(offerings.current?.identifier ?? "None")")
                    
                    if let currentOffering = offerings.current {
                        self.proMonthlyPackage = currentOffering.package(identifier: self.proMonthlyIdentifier)
                        self.proAnnualPackage = currentOffering.package(identifier: self.proAnnualIdentifier)
                        self.eliteMonthlyPackage = currentOffering.package(identifier: self.eliteMonthlyIdentifier)

                        if self.proMonthlyPackage == nil { 
                            print("Warning: Package for ID '\(self.proMonthlyIdentifier)' not found in current offering '\(currentOffering.identifier)'. Available packages: \(currentOffering.availablePackages.map { $0.identifier }.joined(separator: ", "))")
                        }
                        if self.proAnnualPackage == nil { 
                            print("Warning: Package for ID '\(self.proAnnualIdentifier)' not found in current offering '\(currentOffering.identifier)'. Available packages: \(currentOffering.availablePackages.map { $0.identifier }.joined(separator: ", "))")
                        }
                        if self.eliteMonthlyPackage == nil { 
                            print("Warning: Package for ID '\(self.eliteMonthlyIdentifier)' not found in current offering '\(currentOffering.identifier)'. Available packages: \(currentOffering.availablePackages.map { $0.identifier }.joined(separator: ", "))")
                        }
                    } else {
                        print("RevenueCat: No current offering found. Please ensure an offering is marked 'current' in your RevenueCat dashboard.")
                        self.error = "No current offering found from RevenueCat."
                    }
                } else {
                    self.error = "No offerings found and no error reported."
                    print("RevenueCat: No offerings found and no error reported.")
                }
            }
        }
    }

    func purchasePackage(_ package: Package) {
        DispatchQueue.main.async {
            self.purchasingState = .purchasing
            self.error = nil // Clear previous errors
        }
        print("PaywallViewModel: Attempting to purchase package - \(package.identifier) (\(package.storeProduct.localizedTitle))")

        guard Purchases.isConfigured else {
            DispatchQueue.main.async {
                self.purchasingState = .idle
                self.error = "Purchases are unavailable: RevenueCat is not configured."
            }
            return
        }

        Purchases.shared.purchase(package: package) { [weak self] (transaction, customerInfo, error, userCancelled) in
            guard let self = self else { return }
            DispatchQueue.main.async {
                if userCancelled {
                    self.purchasingState = .idle
                    print("Purchase cancelled by user.")
                    return
                }
                if let error = error {
                    self.purchasingState = .failed(error)
                    self.error = "Purchase error: \(error.localizedDescription)" // Set user-facing error
                    print("RevenueCat Purchase error: \(error.localizedDescription)")
                    return
                }
                if let customerInfo = customerInfo {
                    print("RevenueCat Purchase successful. Entitlements: \(customerInfo.entitlements.active.keys)")
                    // Check for specific entitlement (example)
                    if customerInfo.entitlements.active.keys.contains("pro_access") { // Replace "pro_access" with your actual entitlement ID
                        print("Pro access granted via entitlement 'pro_access'!")
                    }
                    self.purchasingState = .succeeded
                    
                    // Notify PurchaseService to update global state of active entitlements
                    // This is important so other parts of the app (like ContentView) can react.
                    PurchaseService.shared.updateActiveEntitlements()
                    
                    // Optionally dismiss paywall or navigate away after a short delay
                    // This often involves a delegate callback or binding to the View.
                    // For now, the View can observe `purchasingState` and dismiss itself on `.succeeded`.
                } else {
                    // This case should ideally not be reached if error is nil and not userCancelled,
                    // but as a fallback:
                    let unknownError = NSError(domain: "PurchaseError", code: 0, userInfo: [NSLocalizedDescriptionKey: "Unknown purchase error: No customer info and no error."])
                    self.purchasingState = .failed(unknownError)
                    self.error = unknownError.localizedDescription
                    print("RevenueCat Purchase: Unknown error - No customer info, no error, not cancelled.")
                }
            }
        }
    }
}

// Define PurchasingState enum
enum PurchasingState: Equatable {
    case idle
    case purchasing
    case failed(Error)
    case succeeded

    static func == (lhs: PurchasingState, rhs: PurchasingState) -> Bool {
        switch (lhs, rhs) {
        case (.idle, .idle): return true
        case (.purchasing, .purchasing): return true
        case (.failed(let lError), .failed(let rError)):
            // Equate errors based on localizedDescription for simplicity in this context
            return lError.localizedDescription == rError.localizedDescription
        case (.succeeded, .succeeded): return true
        default: return false
        }
    }
}
