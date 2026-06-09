import SwiftUI
import RevenueCat // For Package / StoreProduct types

struct PaywallView: View {
    @StateObject var viewModel = PaywallViewModel()
    @Environment(\.dismiss) var dismiss 

    var body: some View {
        // Using NavigationView to provide a title bar and close button
        NavigationView {
            VStack(spacing: 0) { // Ensure VStack takes full height
                if viewModel.isLoading {
                    ProgressView("Loading Subscriptions...")
                        .padding()
                        .frame(maxHeight: .infinity) // Center progress view
                } else if let errorMsg = viewModel.error {
                    VStack {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.largeTitle)
                            .foregroundColor(.red)
                            .padding(.bottom)
                        Text("Error: \(errorMsg)")
                            .foregroundColor(.red)
                            .multilineTextAlignment(.center)
                            .padding()
                    }
                    .frame(maxHeight: .infinity) // Center error message
                } else {
                    if viewModel.proMonthlyPackage == nil && viewModel.proAnnualPackage == nil && viewModel.eliteMonthlyPackage == nil {
                        VStack {
                             Image(systemName: "cart.fill.badge.questionmark")
                                .font(.largeTitle)
                                .foregroundColor(.orange)
                                .padding(.bottom)
                             Text("No subscription products found at the moment. Please check your RevenueCat setup or try again later.")
                                .multilineTextAlignment(.center)
                                .padding()
                        }
                        .frame(maxHeight: .infinity) // Center message
                    } else {
                        List {
                            Section(
                                header: Text("Unlock Pro Features").font(.title2).padding(.vertical),
                                footer: Text("Payments will be charged to your App Store account. Subscriptions automatically renew unless auto-renew is turned off at least 24-hours before the end of the current period.")
                                    .font(.caption)
                                    .padding(.vertical)
                            ) {
                                if let package = viewModel.proMonthlyPackage {
                                    PackageRow(package: package, action: { purchase(package) })
                                }
                                if let package = viewModel.proAnnualPackage {
                                    PackageRow(package: package, action: { purchase(package) })
                                }
                                // Example for a different tier or offering structure
                                if let package = viewModel.eliteMonthlyPackage {
                                     PackageRow(package: package, action: { purchase(package) })
                                }
                            }
                        }
                        .listStyle(InsetGroupedListStyle()) // Common style for paywalls
                    }
                }
            }
            .navigationTitle("Upgrade to Pro")
            .navigationBarTitleDisplayMode(.large) // Or .inline
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) { 
                    Button("Close") {
                        dismiss()
                    }
                }
            }
            // .onAppear { ... } // ViewModel fetches in init.
            // Add an overlay for loading state during purchase, anchored to the NavigationView
            // to cover the whole sheet content.
            .overlay(
                Group {
                    if viewModel.purchasingState == .purchasing {
                        Color.black.opacity(0.4).ignoresSafeArea() // Dimming overlay
                        VStack {
                            ProgressView("Processing Purchase...")
                                .padding()
                                .background(Color(UIColor.systemBackground)) // Use system background for adaptability
                                .cornerRadius(10)
                                .shadow(radius: 10)
                        }
                    }
                }
            )
            .onChange(of: viewModel.purchasingState) { newState in
                if newState == .succeeded {
                    // Optionally dismiss after a short delay or show a success message first
                    print("PaywallView: Purchase succeeded, dismissing paywall.")
                    // You might want to show a success message before dismissing.
                    // For example, set another @State var to show a success alert/view,
                    // then dismiss after a delay.
                    dismiss()
                }
                // Error state is already handled by the `viewModel.error` text display.
                // If specific UI for failed state (other than text) is needed, it can be added here.
            }
        }
    }

    func purchase(_ package: Package) {
        print("PaywallView: Purchase button tapped for package: \(package.storeProduct.productIdentifier)")
        viewModel.purchasePackage(package)
    }
}

struct PackageRow: View {
    let package: Package
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(package.storeProduct.localizedTitle)
                .font(.headline)
            
            // Ensure description is set in App Store Connect for products
            if !package.storeProduct.localizedDescription.isEmpty {
                Text(package.storeProduct.localizedDescription)
                    .font(.subheadline)
                    .foregroundColor(.gray)
            }
            
            HStack {
                Text(package.localizedPriceString)
                    .font(.title3.weight(.semibold))
                
                if let period = package.storeProduct.subscriptionPeriod {
                    let unitDescription: String
                    switch period.unit {
                    case .day: unitDescription = period.value == 1 ? "day" : "\(period.value) days"
                    case .week: unitDescription = period.value == 1 ? "week" : "\(period.value) weeks"
                    case .month: unitDescription = period.value == 1 ? "month" : "\(period.value) months"
                    case .year: unitDescription = period.value == 1 ? "year" : "\(period.value) years"
                    @unknown default:
                        unitDescription = "period"
                    }
                    Text("/ \(unitDescription)")
                        .font(.caption)
                }
                Spacer()
            }
            .padding(.vertical, 4)

            Button(action: action) {
                Text("Subscribe to \(package.storeProduct.localizedTitle)")
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(Color.blue) // Standard CTA color
                    .foregroundColor(.white)
                    .cornerRadius(8)
                    .font(.headline)
            }
        }
        .padding(.vertical, 8) // Add some padding around each package row
    }
}

struct PaywallView_Previews: PreviewProvider {
    static var previews: some View {
        // Mock ViewModel for preview
        let mockViewModel = PaywallViewModel()
        // You could manually create mock Package objects here if needed for design
        // For example:
        // let product = MockStoreProduct(localizedTitle: "Pro Monthly", localizedDescription: "Unlock all pro features.", localizedPriceString: "$9.99", subscriptionPeriod: .init(value: 1, unit: .month))
        // mockViewModel.proMonthlyPackage = Package(identifier: "monthly_pro", packageType: .monthly, storeProduct: product, offeringIdentifier: "current")
        
        return PaywallView(viewModel: mockViewModel)
    }
}

// Minimal Mock for StoreProduct to enable previews if needed
// #if DEBUG
// import StoreKit
// class MockStoreProduct: StoreProduct {
//     override var productIdentifier: String { _productIdentifier }
//     var _productIdentifier: String
//     override var localizedTitle: String { _localizedTitle }
//     var _localizedTitle: String
//     override var localizedDescription: String { _localizedDescription }
//     var _localizedDescription: String
//     override var price: Decimal { _price }
//     var _price: Decimal
//     override var localizedPriceString: String { _localizedPriceString }
//     var _localizedPriceString: String
//     override var subscriptionPeriod: SubscriptionPeriod? { _subscriptionPeriod }
//     var _subscriptionPeriod: SubscriptionPeriod?
//     // Add other properties as needed by your view
//
//     init(productIdentifier: String = "mock_prod",
//          localizedTitle: String,
//          localizedDescription: String,
//          price: Decimal = 9.99,
//          localizedPriceString: String,
//          subscriptionPeriod: SubscriptionPeriod?) {
//        self._productIdentifier = productIdentifier
//        self._localizedTitle = localizedTitle
//        self._localizedDescription = localizedDescription
//        self._price = price
//        self._localizedPriceString = localizedPriceString
//        self._subscriptionPeriod = subscriptionPeriod
//        super.init(sk1Product: SKProduct()) // This is problematic for previews without actual StoreKit products.
//                                         // Actual StoreProduct is hard to mock due to internal SK1/SK2 product.
//     }
// }
// #endif
