//
//  CameraView.swift
//  Batalyze
//
//  Created by AI on 2024-07-25.
//

import SwiftUI
import AVFoundation // Still needed for CameraViewModel's core session type, though ARView manages preview
import ARKit
import RealityKit

struct CameraView: View {
    @StateObject private var cameraViewModel = CameraViewModel()
    @State private var showingAICoachingView = false
    @State private var currentSwingMetricsForAI: [String: Any]?

    var body: some View {
        ZStack {
            ARSwiftUIView(viewModel: cameraViewModel)
                .edgesIgnoringSafeArea(.all)
                .alert(isPresented: $cameraViewModel.showAlert) { // Keep alert for non-AR camera issues
                    Alert(title: Text("Camera Setup Error"), message: Text(cameraViewModel.alertMessage), dismissButton: .default(Text("OK")))
                }

            VStack {
                // Example of displaying peak velocity from ViewModel
                Text("Peak Velocity: \(String(format: "%.2f", cameraViewModel.peakVelocityMps)) m/s")
                    .font(.headline)
                    .padding()
                    .background(Color.black.opacity(0.5))
                    .foregroundColor(.white)
                    .cornerRadius(10)
                    .padding(.top, 50)
                
                Button(action: {
                    viewModel.switchCamera()
                }) {
                    Image(systemName: viewModel.currentCameraPosition == .back ? "arrow.triangle.2.circlepath.camera.fill" : "arrow.triangle.2.circlepath.camera")
                        .font(.title)
                        .padding()
                        .background(Color.black.opacity(0.5))
                        .foregroundColor(.white)
                        .clipShape(Circle())
                }
                .padding(.top, 20)
                
                // Placeholder Button for AI Coach Feedback
                Button("Get AI Coach Feedback (Test)") {
                    self.currentSwingMetricsForAI = cameraViewModel.packageMetricsForAICoach()
                    self.showingAICoachingView = true
                }
                .padding()
                .buttonStyle(.bordered)
                .tint(.purple)


                Spacer() // Pushes button to the bottom

                Button(action: {
                    if viewModel.isRecording {
                        viewModel.stopRecording()
                    } else {
                        if viewModel.currentCameraPosition == .back { 
                           // Example: viewModel.batPathWorldCoordinates.removeAll()
                           // ARSwiftUIView.resetPathAnchor() 
                        }
                        viewModel.startRecording()
                    }
                }) {
                    Text(viewModel.isRecording ? "Stop Recording" : "Start Recording")
                        .font(.headline)
                        .padding()
                        .frame(minWidth: 0, maxWidth: .infinity)
                        .background(cameraViewModel.isRecording ? Color.red : Color.green)
                        .foregroundColor(.white)
                        .cornerRadius(10)
                        .padding(.horizontal)
                }
                .padding(.bottom, 30)
            }
        }
        .sheet(isPresented: $showingAICoachingView) {
            AICoachingView(swingMetrics: self.currentSwingMetricsForAI ?? [:])
        }
        // .onAppear and .onDisappear for CameraViewModel's session are still relevant
        // if non-AR parts of CameraViewModel are used (like file recording).
        // ARView has its own session lifecycle.
    }
}

struct ARSwiftUIView: UIViewRepresentable {
    @ObservedObject var viewModel: CameraViewModel
    
    // Anchor for bat path visualizations
    private static var batPathAnchor = AnchorEntity() // Shared anchor for all instances if not careful
    @State private var localBatPathAnchor = AnchorEntity() // Instance specific anchor
    
    // To keep track of rendered points to avoid re-rendering everything
    @State private var lastRenderedPointCount = 0
    
    // Store the ARView instance to manage its session
    private var arViewInstance: ARView?

    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero)
        self.arViewInstance = arView // Store the instance

        // Add the local bat path anchor to the scene
        arView.scene.addAnchor(localBatPathAnchor)
        
        // Coaching Overlay
        let coachingOverlay = ARCoachingOverlayView()
        coachingOverlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        coachingOverlay.goal = .tracking
        arView.addSubview(coachingOverlay)
        context.coordinator.coachingOverlay = coachingOverlay
        
        // Configure session based on initial camera position
        configureARSession(for: arView, position: viewModel.currentCameraPosition, context: context)
        
        // Optional: Basic Lighting - Add only if using AR
        // let ambientLight = AmbientLight()
        // ambientLight.intensity = 1000
        // let lightAnchor = AnchorEntity(world: [0,1,0])
        // lightAnchor.addChild(ambientLight)
        // arView.scene.addAnchor(lightAnchor)

        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {
        // Check if camera position changed and reconfigure session
        // This is tricky because updateUIView is called for many reasons.
        // We need to ensure this doesn't thrash the session.
        // A more robust way would be to use a custom binding or Combine publisher to trigger session change.
        // For now, directly checking the view model's state.
        
        let currentARSessionConfig = uiView.session.configuration
        if viewModel.currentCameraPosition == .front {
            if !(currentARSessionConfig is ARFaceTrackingConfiguration) && currentARSessionConfig != nil {
                 print("ARSwiftUIView: Camera is front, but AR session is not FaceTracking or is nil. Pausing AR session.")
                 uiView.session.pause() // Pause world tracking if active
                 // Clear any world tracking visuals
                 localBatPathAnchor.children.removeAll()
                 lastRenderedPointCount = 0
            } else if currentARSessionConfig == nil {
                 // If no session, try to set one up (though makeUIView should handle initial)
                 // configureARSession(for: uiView, position: .front, context: context)
            }
        } else { // .back camera
            if !(currentARSessionConfig is ARWorldTrackingConfiguration) {
                print("ARSwiftUIView: Camera is back, reconfiguring for WorldTracking.")
                configureARSession(for: uiView, position: .back, context: context)
            }
        }


        // Only draw bat path if on back camera and AR session is running world tracking
        guard viewModel.currentCameraPosition == .back, uiView.session.configuration is ARWorldTrackingConfiguration else {
            // If not on back camera or not world tracking, ensure path is clear and do nothing else for path.
            if !localBatPathAnchor.children.isEmpty {
                localBatPathAnchor.children.removeAll()
                lastRenderedPointCount = 0
            }
            return
        }

        let currentPathPoints = viewModel.batPathWorldCoordinates
        let newPointsToRender = currentPathPoints.suffix(currentPathPoints.count - lastRenderedPointCount)

        for point in newPointsToRender {
            let sphereEntity = BatPathSegmentEntity.createPointMarker(at: point, diameter: 0.015, color: .cyan)
            localBatPathAnchor.addChild(sphereEntity)
        }
        lastRenderedPointCount = currentPathPoints.count

        // TODO: Manage segment updates efficiently.
        //       The current suffix logic helps, but for very long paths, removing old entities might be necessary.
        
        // TODO: Consider clearing old paths or providing a way to reset the path.
        
        // If you need to remove entities beyond a certain count:
        let maxPoints = 50 // Same as in ViewModel history
        if localBatPathAnchor.children.count > maxPoints {
            let excess = localBatPathAnchor.children.count - maxPoints
            for _ in 0..<excess {
                if let firstChild = localBatPathAnchor.children.first {
                     localBatPathAnchor.removeChild(firstChild)
                }
            }
        }
    }

    func configureARSession(for arView: ARView, position: AVCaptureDevice.Position, context: Context) {
        if position == .back {
            print("Configuring ARSession for World Tracking (Back Camera)")
            let config = ARWorldTrackingConfiguration()
            config.planeDetection = [.horizontal, .vertical]
            // Potentially add image/object tracking anchors if needed later
            arView.session.run(config, options: [.resetTracking, .removeExistingAnchors])
            context.coordinator.coachingOverlay?.session = arView.session // Re-assign session
            context.coordinator.coachingOverlay?.setActive(true, animated: true)
            localBatPathAnchor.isEnabled = true
        } else { // .front
            // Per strategy, we are not running ARFaceTrackingConfiguration for this subtask to simplify.
            // We will pause the session if it's running world tracking.
            // The actual front camera preview for Vision processing is handled by CameraViewModel's session.
            // ARView will show a blank or last-seen frame if its session is paused.
            print("ARSwiftUIView: Front camera selected. Pausing AR session if active.")
            if arView.session.configuration is ARWorldTrackingConfiguration {
                 arView.session.pause()
            }
            // Optionally, could try to run ARFaceTrackingConfiguration if requirements change:
            // if ARFaceTrackingConfiguration.isSupported {
            //     print("Configuring ARSession for Face Tracking (Front Camera)")
            //     let config = ARFaceTrackingConfiguration()
            //     arView.session.run(config, options: [.resetTracking, .removeExistingAnchors])
            // } else {
            //     print("Face Tracking not supported on this device. AR session will be paused.")
            //     arView.session.pause()
            // }
            context.coordinator.coachingOverlay?.setActive(false, animated: false)
            localBatPathAnchor.isEnabled = false // Hide any previous bat path
            localBatPathAnchor.children.removeAll() // Clear existing path markers
            lastRenderedPointCount = 0
        }
    }
    
    static func resetPathAnchor() { // Could be called from outside if needed
        // ARSwiftUIView.batPathAnchor.children.removeAll()
        // This static anchor approach is problematic with multiple views.
        // The localBatPathAnchor should be used.
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, ARSessionDelegate {
        var parent: ARSwiftUIView
        var coachingOverlay: ARCoachingOverlayView? // Store coaching overlay

        init(_ parent: ARSwiftUIView) {
            self.parent = parent
        }

        // TODO: If ARFaceTrackingConfiguration were used, this is where one would get ARFaceAnchors
        // func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
        //     for anchor in anchors {
        //         if let faceAnchor = anchor as? ARFaceAnchor {
        //             // Access faceAnchor.geometry, faceAnchor.transform etc.
        //             // This data could be passed to the ViewModel:
        //             // parent.viewModel.updateWithARFaceAnchor(faceAnchor)
        //             // print("ARCoordinator: Detected ARFaceAnchor - \(faceAnchor.identifier)")
        //         }
        //     }
        // }
        
        func session(_ session: ARSession, didFailWithError error: Error) {
            print("ARSession failed: \(error.localizedDescription)")
            // parent.viewModel.alertMessage = "AR Session Failed: \(error.localizedDescription)"
            // parent.viewModel.showAlert = true
        }

        func sessionWasInterrupted(_ session: ARSession) {
            print("ARSession was interrupted.")
        }

        func sessionInterruptionEnded(_ session: ARSession) {
            print("ARSession interruption ended. Attempting to re-run.")
            // parent.configureARSession(for: parent.arViewInstance ?? ARView() , position: parent.viewModel.currentCameraPosition, context: <#Context#>) // Need context here, tricky
        }
    }
}

// Preview
#Preview {
    CameraView()
}
