//
//  ContentView.swift
//  Batalyze
//
//  Created by AI on 2024-07-25.
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject var authViewModel: AuthenticationViewModel
    // CameraViewModel is now initialized in BatalyzeApp and can be passed if CameraView is a direct child here.
    // Or, if CameraView is complex and always needs its own ViewModel, it can initialize it itself or receive it.
    // For the current structure, let's assume CameraView will get it from environment or initialize its own if needed.
    // If CameraView is a direct part of this ContentView when authenticated, we might need it here.
    
    // Let's create/pass CameraViewModel here for clarity if CameraView is a direct child of ContentView's "authenticated" branch.
    @StateObject var cameraViewModel = CameraViewModel()
    @EnvironmentObject var purchaseService: PurchaseService // Access PurchaseService
    @State private var showingPaywall = false


    var body: some View {
        Group {
            if authViewModel.isAuthenticated {
                // When authenticated, show the main app view (CameraView in this case)
                VStack {
                    // Optional: Display user info or welcome message
                    Text("User: \(authViewModel.user?.email ?? "N/A")")
                         .font(.caption)
                         .padding(.top)

                    // Display Entitlement Status
                    if purchaseService.hasActiveEntitlement("pro_access") { // Replace "pro_access" with your actual entitlement ID
                        Text("Pro Access: Active!")
                            .padding(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
                            .background(Color.green.opacity(0.8))
                            .foregroundColor(.white)
                            .cornerRadius(8)
                            .font(.caption.weight(.bold))
                    } else {
                        Text("Pro Access: Locked")
                            .padding(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
                            .background(Color.red.opacity(0.8))
                            .foregroundColor(.white)
                            .cornerRadius(8)
                            .font(.caption.weight(.bold))
                    }
                    Spacer()

                    CameraView()
                        .environmentObject(cameraViewModel) // Pass the CameraViewModel
                    
                    Spacer()

                    // Button to show Paywall
                    if !purchaseService.hasActiveEntitlement("pro_access") { // Show only if not pro
                        Button("Upgrade to Pro") {
                            showingPaywall = true
                        }
                        .padding()
                        .buttonStyle(.borderedProminent)
                    }

                    // Button to Sign Out (useful for testing auth flow)
                    Button("Sign Out") {
                       authViewModel.signOut()
                    }
                    .padding()
                    .buttonStyle(.bordered)
                    .tint(.pink)
                }
                .sheet(isPresented: $showingPaywall) {
                    PaywallView()
                        // Pass purchaseService if PaywallView needs to trigger updates on it
                        // or if PaywallViewModel needs it. Not strictly needed if PaywallViewModel
                        // calls PurchaseService.shared directly.
                        // .environmentObject(purchaseService)
                }
            } else {
                // If not authenticated, show the LoginView
                LoginView()
            }
        }
        .animation(.easeInOut, value: authViewModel.isAuthenticated) // Animate view changes
        .onAppear {
            // This is a good place to check auth state if not done in ViewModel's init,
            // but AuthenticationViewModel already does this.
            // authViewModel.checkAuthState()
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
            .environmentObject(AuthenticationViewModel()) // Provide dummy for ContentView preview
            // .environmentObject(CameraViewModel()) // Optionally provide dummy for CameraViewModel
    }
}
