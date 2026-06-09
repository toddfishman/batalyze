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
        // Configure RevenueCat once, up front. This is safe even without a real key:
        // initializePurchasesSDK() no-ops (and logs) when the config is still a placeholder.
        PurchaseService.shared.initializePurchasesSDK()
        print("BatalyzeApp initialized.")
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
