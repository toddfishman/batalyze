//
//  BatalyzeApp.swift
//  Batalyze
//
//  Created by AI on 2024-07-25.
//

import SwiftUI

// Future requirements:
// 1. Enable iCloud for data synchronization.
// 2. Enable App Groups for data sharing with widgets or other extensions.

@main
struct BatalyzeApp: App {
    // Initialize AuthenticationViewModel first as it might be needed for user ID
    @StateObject var authViewModel = AuthenticationViewModel()
    @StateObject var purchaseService = PurchaseService.shared // Make PurchaseService available as an Env Object
    // CameraViewModel can be initialized here or later in ContentView/CameraView
    // For this example, we are initializing it in ContentView.

    init() {
        // Initialize PurchaseService (which configures RevenueCat) early in the app lifecycle.
        // This is now handled by the @StateObject initialization of purchaseService if initializePurchasesSDK
        // is called within PurchaseService's init(). Let's ensure it is, or call it here.
        // PurchaseService.shared.initializePurchasesSDK() // Called in PurchaseService init or here.
        // For this task, it's called in PurchaseService's init via BatalyzeApp init.
        // The StateObject wrapper will ensure PurchaseService is initialized.
        // We also call it explicitly in the previous step's PurchaseService.swift for clarity during SDK setup.
        // The property wrapper ` @StateObject var purchaseService = PurchaseService.shared` ensures init.
        // And PurchaseService's init() now calls initializePurchasesSDK()
        print("BatalyzeApp initialized. AuthenticationViewModel and PurchaseService are being initialized.")
        
        // Note: _authViewModel = StateObject(wrappedValue: AuthenticationViewModel())
        // is implicitly done by Swift for @StateObject. If you need to pass arguments
        // or have more complex init order, you might do it explicitly, but for simple
        // default initializers, the property wrapper handles it.
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(authViewModel)
                .environmentObject(purchaseService) // Pass PurchaseService to the environment
                // If CameraViewModel were initialized here, it would be passed like this:
                // .environmentObject(cameraViewModel) 
        }
    }
}
