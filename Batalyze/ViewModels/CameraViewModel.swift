//
//  CameraViewModel.swift
//  Batalyze
//
//  Created by AI on 2024-07-25.
//

import AVFoundation
import VideoToolbox // For CGImage conversion if needed, and pixel format info
import SwiftUI // For ObservableObject, @Published
import Vision // For potential initial frame processing
import CoreMedia // For CMSampleBuffer
import CoreGraphics // For CGPoint
#if canImport(TensorFlowLiteSwift)
import TensorFlowLiteSwift // For TFLite model inference (Tier B — add the SwiftPM/CocoaPods dependency to enable)
#endif
import ARKit // For SIMD3<Float> and potentially other AR data types
import UIKit // For UIScreen

class CameraViewModel: ObservableObject {
    let session = AVCaptureSession()
    private var videoFileOutput: AVCaptureMovieFileOutput? // For saving video
    private var videoDataOutput: AVCaptureVideoDataOutput? // For processing frames
    private var deviceInput: AVCaptureDeviceInput?

    // Metric Engine Properties
    var calibrationData: CalibrationData?
    var batMassKg: Double? = 0.85 // Default placeholder (e.g., 850g)
    private var batTipHistory: [(position: CGPoint, timestamp: CMTime)] = []
    @Published var peakVelocityMps: Double = 0.0
    // TODO: Add @Published properties for other metrics if they need to update UI directly from here

    // TFLite Interpreters (only present when the TensorFlowLite dependency is linked)
    #if canImport(TensorFlowLiteSwift)
    private var poseInterpreter: Interpreter?
    private var batInterpreter: Interpreter?
    #endif

    // AR Data
    @Published var batPathWorldCoordinates: [SIMD3<Float>] = []
    @Published var currentCameraPosition: AVCaptureDevice.Position = .back

    // Pose Data
    @Published var detectedPoseKeypoints: [PoseKeypoint] = []
    private let poseModelInputSize = CGSize(width: 256, height: 256) // For Pose model

    // Object Detection Data
    @Published var detectedObjects: [DetectedObject] = []
    private let batModelInputSize = CGSize(width: 320, height: 320) // Example for EfficientDet-Lite
    // Placeholder class ID for "bat" - this needs to match your model's output.
    // For COCO, a baseball bat might be class ID 34. If your model is specific to bats, it might be 0.
    private let placeholderBatClassId = COCOClassLabels.placeholderBatClassId // Using the one from ObjectDetectionData.swift

    @Published var isRecording = false
    @Published var showAlert = false
    @Published var alertMessage = ""

    private let videoDataOutputQueue = DispatchQueue(label: "videoDataOutputQueue", qos: .userInteractive)

    init() {
        // Initialize calibration data for testing
        self.calibrationData = CalibrationData(pixelsPerMeter: 1000.0) // Placeholder for actual calibration
        // Initial camera setup will be called by checkCameraAuthorization if permission granted
        checkCameraAuthorization() // This will call setupCamera(position: .back)
        #if canImport(TensorFlowLiteSwift)
        loadTFLiteModels() // Load models during initialization
        #endif
    }

    func switchCamera() {
        currentCameraPosition = (currentCameraPosition == .back) ? .front : .back
        // Stop existing session activity before reconfiguring
        if session.isRunning {
            session.stopRunning()
        }
        // Re-setup camera for the new position
        // This might need to be async or ensure UI updates accordingly if setup takes time
        setupCamera(position: currentCameraPosition)
    }

    #if canImport(TensorFlowLiteSwift)
    private func loadTFLiteModels() {
        // 1. Load Pose Estimation Model (e.g., pose_landmark_lite.tflite)
        do {
            // Get path to the pose model file from the app bundle.
            guard let poseModelPath = Bundle.main.path(forResource: "pose_landmark_lite", ofType: "tflite") else {
                print("Error: Failed to find pose_landmark_lite.tflite in bundle.")
                return // Or handle error appropriately
            }
            // Initialize poseInterpreter
            poseInterpreter = try Interpreter(modelPath: poseModelPath)
            // Allocate tensors for poseInterpreter
            try poseInterpreter?.allocateTensors()
            print("Pose estimation model (pose_landmark_lite.tflite) loaded successfully.")
        } catch {
            print("Error initializing pose interpreter or allocating tensors: \(error)")
            poseInterpreter = nil // Ensure it's nil if loading failed
        }

        // 2. Load Bat Detection Model (e.g., efficientdet_lite0_bat.tflite)
        do {
            // Get path to the bat detection model file.
            guard let batModelPath = Bundle.main.path(forResource: "efficientdet_lite0_bat", ofType: "tflite") else {
                print("Error: Failed to find efficientdet_lite0_bat.tflite in bundle.")
                return // Or handle error appropriately
            }
            // Initialize batInterpreter
            batInterpreter = try Interpreter(modelPath: batModelPath)
            // Allocate tensors for batInterpreter
            try batInterpreter?.allocateTensors()
            print("Bat detection model (efficientdet_lite0_bat.tflite) loaded successfully.")
        } catch {
            print("Error initializing bat interpreter or allocating tensors: \(error)")
            batInterpreter = nil // Ensure it's nil if loading failed
        }
    }
    #endif // canImport(TensorFlowLiteSwift)

    func checkCameraAuthorization() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            setupCamera(position: self.currentCameraPosition) // Use current or default
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    if granted {
                        self.setupCamera(position: self.currentCameraPosition)
                    } else {
                        self.alertMessage = "Camera access was denied."
                        self.showAlert = true
                    }
                }
            }
        case .denied, .restricted:
            DispatchQueue.main.async {
                self.alertMessage = "Camera access is denied or restricted. Please enable it in Settings."
                self.showAlert = true
            }
        @unknown default:
            fatalError("Unknown camera authorization status")
        }
    }

    private func setupCamera(position: AVCaptureDevice.Position) {
        session.beginConfiguration()
        session.sessionPreset = .photo // Consider .high for general use, .photo for higher res stills.

        // Remove existing inputs
        if let currentInput = self.deviceInput {
            session.removeInput(currentInput)
            self.deviceInput = nil
        }
        // Remove existing outputs if they need to be reconfigured (videoDataOutput for frame processing, videoFileOutput for recording)
        // For simplicity here, we assume outputs can stay, but in a real app, they might need to be session-specific.
        // If videoDataOutput is already added, it will use the new input.

        let cameraDiscoverySession = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .builtInTrueDepthCamera, .builtInDualCamera],
                                                                      mediaType: .video, position: position)
        guard let videoDevice = cameraDiscoverySession.devices.first else {
            print("Failed to get video device for position: \(position)")
            session.commitConfiguration()
            DispatchQueue.main.async {
                self.alertMessage = "Could not find \(position) camera."
                self.showAlert = true
            }
            return
        }
        
        print("Using video device: \(videoDevice.localizedName) for position: \(position)")

        // TODO: Configure the camera for 240fps (if back camera and device supports)
        // This requires finding a format that supports 240fps and setting it on the device.
        // Example:
        // do {
        //     try videoDevice.lockForConfiguration()
        //     // Find and set a format that supports 240fps for the desired resolution
        //     // var bestFormat: AVCaptureDevice.Format?
        //     // var bestFrameRateRange: AVFrameRateRange?
        //     // for format in videoDevice.formats {
        //     //     for range in format.videoSupportedFrameRateRanges {
        //     //         if range.maxFrameRate >= 240 {
        //     //             bestFormat = format
        //     //             bestFrameRateRange = range
        //     //             break // Or continue to find the highest resolution at 240fps
        //     //         }
        //     //     }
        //     //     if bestFormat != nil { break }
        //     // }
        //     // if let format = bestFormat, let range = bestFrameRateRange {
        //     //     videoDevice.activeFormat = format
        //     //     videoDevice.activeVideoMinFrameDuration = range.minFrameDuration
        //     //     videoDevice.activeVideoMaxFrameDuration = range.minFrameDuration // Lock to specific rate
        //     //     print("Set active format to 240fps")
        //     // } else {
        //     //     print("Could not find a format supporting 240fps")
        //     // }
        //     videoDevice.unlockForConfiguration()
        // } catch {
        //     print("Could not lock device for configuration: \(error)")
        // }

        do {
            let newDeviceInput = try AVCaptureDeviceInput(device: videoDevice)
            if session.canAddInput(newDeviceInput) {
                session.addInput(newDeviceInput)
                self.deviceInput = newDeviceInput // Store the new input
            } else {
                print("Could not add video device input to the session for position \(position).")
                session.commitConfiguration()
                return
            }
        } catch {
            print("Could not create video device input for position \(position): \(error)")
            session.commitConfiguration()
            return
        }
        
        // Ensure outputs are configured (add them if they are not already part of the session)
        // Video File Output (for recording)
        if videoFileOutput == nil { // Add only if it doesn't exist
            videoFileOutput = AVCaptureMovieFileOutput()
            if let videoFileOutput = videoFileOutput, session.canAddOutput(videoFileOutput) {
                session.addOutput(videoFileOutput)
            } else {
                print("Could not add movie file output to the session.")
                videoFileOutput = nil // Clear if adding failed
            }
        }

        // Video Data Output (for frame processing like TFLite and Vision)
        if videoDataOutput == nil { // Add only if it doesn't exist
            videoDataOutput = AVCaptureVideoDataOutput()
            videoDataOutput?.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA)]
            videoDataOutput?.alwaysDiscardsLateVideoFrames = true
            if let videoDataOutput = videoDataOutput, session.canAddOutput(videoDataOutput) {
                videoDataOutput.setSampleBufferDelegate(self, queue: videoDataOutputQueue)
                session.addOutput(videoDataOutput)
            } else {
                print("Could not add video data output to the session.")
                videoDataOutput = nil // Clear if adding failed
            }
        }
        
        // Set desired orientation for the video output connection if needed
        if let connection = videoDataOutput?.connection(with: .video) {
            if connection.isVideoOrientationSupported {
                connection.videoOrientation = .portrait // Or landscape, match UI
            }
        }


        session.commitConfiguration()

        // Start the session if not already running (it was stopped before reconfiguration)
        if !session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async {
                self.session.startRunning()
                print("AVCaptureSession started for \(position) camera.")
            }
        }
    }

    func startRecording() {
        guard let videoFileOutput = self.videoFileOutput, !videoFileOutput.isRecording, session.isRunning else {
            print("Cannot start recording. Session not running or already recording.")
            return
        }
        
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let fileName = UUID().uuidString + ".mov"
        let fileURL = documentsPath.appendingPathComponent(fileName)
        
        videoFileOutput.startRecording(to: fileURL, recordingDelegate: self)
        DispatchQueue.main.async {
            self.isRecording = true
        }
    }

    func stopRecording() {
        guard let videoFileOutput = self.videoFileOutput, videoFileOutput.isRecording else { return }
        videoFileOutput.stopRecording()
        // isRecording will be set to false in the delegate method
    }
    
    func processFrame(sampleBuffer: CMSampleBuffer) {
        let frameTimestamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)

        // --- Eye-Contact Metric (Front Camera using Vision) ---
        if currentCameraPosition == .front {
            // AR is not used for front camera in this approach; Vision processes AVFoundation frames.
            // No TFLite processing for front camera in this step.
            
            // Create a VNImageRequestHandler
            let imageRequestHandler = VNImageRequestHandler(cmSampleBuffer: sampleBuffer, orientation: .up, options: [:]) // TODO: Get orientation dynamically

            // Create a VNDetectFaceLandmarksRequest
            let faceLandmarksRequest = VNDetectFaceLandmarksRequest { [weak self] (request, error) in
                if let error = error {
                    print("Face landmarks detection error: \(error.localizedDescription)")
                    return
                }
                guard let results = request.results as? [VNFaceObservation] else {
                    // print("No faces detected or results are not VNFaceObservation.")
                    // Call score with nil or empty to indicate no faces, allowing metrics to reset or show 0.
                    let score = MetricService.calculateEyeContactScore(faceObservations: nil)
                    // print("Eye Contact Score (no faces): \(score)")
                    // Potentially update a @Published property for UI here
                    return
                }

                if !results.isEmpty {
                    // print("Face detected. Left eye: \(results.first?.landmarks?.leftEye?.normalizedPoints.first), Right eye: \(results.first?.landmarks?.rightEye?.normalizedPoints.first)")
                }
                
                let score = MetricService.calculateEyeContactScore(faceObservations: results)
                print("Eye Contact Score (placeholder): \(score)")
                // TODO: Update UI with this score via a @Published property
            }

            // Perform the request
            do {
                try imageRequestHandler.perform([faceLandmarksRequest])
            } catch {
                print("Failed to perform face landmarks request: \(error.localizedDescription)")
            }
            
            // For front camera, we might not proceed to bat/pose detection or AR metrics
            // Or, if we did, the coordinate systems would be different.
            // For now, let's assume front camera is primarily for face metrics.
            // We still need to call updateMetrics if we want other metrics to be zeroed out or handled.
            // Using a default/zero CGPoint for position when on front camera if bat/pose not relevant.
            updateMetrics(with: .zero, timestamp: frameTimestamp) // Pass .zero or a specific indicator
            return // Early exit after front camera processing.
        }

        // --- Bat/Pose Metrics (Back Camera using TFLite) ---
        // This part only runs if currentCameraPosition == .back (due to the return above).
        // The ML inference is compiled in only when the TensorFlowLite dependency is linked
        // (Tier B). Without it, the camera/AR preview still runs; bat/pose detection is skipped.
        #if canImport(TensorFlowLiteSwift)
        guard let poseInterpreter = self.poseInterpreter, let batInterpreter = self.batInterpreter else {
            // print("Interpreters not loaded for back camera processing.")
            return
        }

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            print("Failed to get CVPixelBuffer from sample buffer.")
            return
        }

        // MARK: - Pose Model Inference
        do {
            // Assuming pose model (e.g., Pose Landmark Lite) expects 256x256 input
            // let poseTargetSize = CGSize(width: 256, height: 256) // Now using self.poseModelInputSize
            // Pose models like MediaPipe Pose typically expect normalization to [-1, 1]
            guard let poseInputData = CameraViewModel.preprocessImage(
                pixelBuffer: pixelBuffer,
                targetSize: self.poseModelInputSize, // Use the class property
                normalization: .minusOneToOne // Correct normalization for pose model
            ) else {
                print("Failed to preprocess image for pose model.")
                self.detectedPoseKeypoints = [] // Clear previous keypoints
                // Potentially skip to bat detection or return early depending on desired flow
                return 
            }
            
            // Verify input data size/type with model's expected input tensor details
            // let expectedPoseInputSize = 256 * 256 * 3 * 4 // Example for Float32
            // if poseInputData.count != expectedPoseInputSize {
            //    print("Pose input data size mismatch: \(poseInputData.count), expected \(expectedPoseInputSize)")
            //    return
            // }

            try poseInterpreter.copy(poseInputData, toInputAt: 0)
            try poseInterpreter.invoke()
            
            let poseOutputTensor = try poseInterpreter.output(at: 0)
            // TODO: Parse poseOutputTensor to get actual pose landmarks.
            // Example: MediaPipe Pose Landmark Lite often outputs a 1D Float32 array [1, 195]
            // representing 39 landmarks (x, y, z, visibility, presence) or similar.
            // For now, just log shape or a summary.
            let poseOutputShape = poseOutputTensor.shape.dimensions.map { String($0) }.joined(separator: "x")
            // print("Pose output shape: \(poseOutputShape), data count: \(poseOutputTensor.data.count)")
            // Example of accessing data (assuming Float32):
            // let poseOutputArray = poseOutputTensor.data.toArray(type: Float32.self)
            // Process poseOutputArray to find relevant landmarks for bat swing analysis (e.g., hands, shoulders, hips).
            // This is a complex step beyond placeholder.
            
            // Assuming poseOutputTensor.data contains the flat array of y,x,score values
            // The specific number of keypoints and values per keypoint depends on the model.
            // MediaPipe Pose Landmark Lite/Full outputs 33 landmarks, each with (x,y,z,visibility,presence_score) -> 5 values
            // Or sometimes just (x,y,score) or (y,x,score).
            // For this example, using the parser designed for [y,x,score] for `KeypointType.allCases.count` keypoints.
            // The `PoseNetOutputParser` currently assumes 3 values per keypoint (y,x,score).
            // If your model (e.g. MediaPipe Pose) provides more (like 5 values: x,y,z,vis,presence),
            // the KeypointType enum, PoseKeypoint struct, and PoseNetOutputParser would need adjustment.
            // For MediaPipe Pose Landmark (33 keypoints, 5 values [x,y,z,vis,pres]), total 165 floats.
            // If output is [1, 195] for 39 keypoints (5 values each) as sometimes seen in documentation, adjust accordingly.
            // The `pose_landmark_lite.tflite` from MediaPipe Solutions is often [1, 33*5=165] (x,y,z,vis, pres) or [1, 33*4=132] (x,y,z,vis)
            // Let's assume the simpler parsing structure [y,x,score] for now and the parser will try to match KeypointType.allCases
            
            // For MediaPipe Pose models, the output is often just a list of X, Y, Z, Visibility, Presence for 33 keypoints.
            // The shape might be [1, 165] or [1, 132]. It's NOT [y,x,score] directly.
            // The current PoseNetOutputParser is more for MoveNet like models.
            // For this step, I will stick to the provided task of parsing as if it were [y,x,score]
            // and acknowledge this might need significant changes for a real MediaPipe model.

            // Number of keypoints defined in KeypointType enum
            let definedKeypointsCount = KeypointType.allCases.count 
            // Values per keypoint expected by the current parser (y, x, score)
            let valuesPerDefinedKeypoint = 3 

            // TODO: Adjust `definedKeypointsCount` and `valuesPerDefinedKeypoint` based on the *actual* model output structure.
            // For MediaPipe Pose (33 landmarks), if we simplify to x,y,score for parsing:
            // The output tensor (e.g., shape 1x165 for 33 kpts * 5 values) would need a custom parser.
            // If we are forced to use current parser (y,x,score):
            // We would need to pick only 3 values per keypoint from the model output, or the parser will fail/misinterpret.
            // This is a placeholder step for output tensor parsing.
            
            // Using the existing parser:
            self.detectedPoseKeypoints = PoseNetOutputParser.parseOutput(
                data: poseOutputTensor.data,
                modelInputSize: poseModelInputSize, // Use the defined model input size
                keypointCount: definedKeypointsCount, // Max keypoints defined in enum
                valuesPerKeypoint: valuesPerDefinedKeypoint // y,x,score
            )

            // Log a few key keypoints if detected
            if let leftWrist = self.detectedPoseKeypoints.first(where: { $0.type == .leftWrist }), leftWrist.score > 0.1 { // Threshold score
                // TODO: The position here is relative to model input (e.g., 256x256).
                // Need to scale to screen or AR view coordinates for visualization.
                print("Left Wrist (model coords): \(leftWrist.position), Score: \(leftWrist.score)")
            }
            if let rightShoulder = self.detectedPoseKeypoints.first(where: { $0.type == .rightShoulder }), rightShoulder.score > 0.1 {
                print("Right Shoulder (model coords): \(rightShoulder.position), Score: \(rightShoulder.score)")
            }
            // print("Detected \(self.detectedPoseKeypoints.count) keypoints.")

        } catch {
            print("Error during pose model inference or parsing: \(error)")
            self.detectedPoseKeypoints = [] // Clear on error
        }

        // MARK: - Bat Detection Model Inference
        var currentFrameDetections: [DetectedObject] = []
        do {
            // Assuming bat detection model (e.g., EfficientDet-Lite) expects 320x320 input
            // let batTargetSize = CGSize(width: 320, height: 320) // Already using self.batModelInputSize
            // Object detection models like EfficientDet-Lite often expect normalization to [0, 1]
            guard let batInputData = CameraViewModel.preprocessImage(
                pixelBuffer: pixelBuffer,
                targetSize: self.batModelInputSize,
                normalization: .zeroToOne // Correct normalization for bat detection model
            ) else {
                print("Failed to preprocess image for bat detection model.")
                self.detectedObjects = [] // Clear previous detections
                updateMetrics(with: .zero, timestamp: frameTimestamp) // Signal no detection
                return // Skip bat detection if preprocessing fails
            }

            try batInterpreter.copy(batInputData, toInputAt: 0)
            try batInterpreter.invoke()

            // Assuming EfficientDet-Lite style outputs:
            // Output tensor 0: Bounding boxes (ymin, xmin, ymax, xmax) - Shape [1, N, 4]
            // Output tensor 1: Class IDs - Shape [1, N]
            // Output tensor 2: Scores - Shape [1, N]
            // Output tensor 3: Number of detections - Shape [1]
            
            let boundingBoxTensor = try batInterpreter.output(at: 0)
            let classIdTensor = try batInterpreter.output(at: 1)
            let scoreTensor = try batInterpreter.output(at: 2)
            let numDetectionsTensor = try batInterpreter.output(at: 3)

            let boundingBoxData = boundingBoxTensor.data.toArray(type: Float32.self)
            let classIdData = classIdTensor.data.toArray(type: Float32.self) // TF Lite might output class IDs as Floats
            let scoreData = scoreTensor.data.toArray(type: Float32.self)
            let numDetections = Int(numDetectionsTensor.data.toArray(type: Float32.self)[0])

            // print("Num Detections: \(numDetections), Scores: \(scoreData.prefix(numDetections)), Classes: \(classIdData.prefix(numDetections))")

            for i in 0..<numDetections {
                let score = scoreData[i]
                let classId = Int(classIdData[i])

                // Filter by score and class ID
                // TODO: Make score threshold configurable
                if score > 0.3 { // Lowered threshold for testing, usually 0.5 or higher
                    // For now, assuming any detected object passing score threshold is a "bat"
                    // Or, use a specific class ID: if classId == self.placeholderBatClassId
                    // Or, map classId to a label string from COCOClassLabels or similar enum
                    var objectLabel = COCOClassLabels.singleClassBatLabel
                    if let cocoLabel = COCOClassLabels(rawValue: classId) { // Attempt to map to known COCO label
                         objectLabel = cocoLabel.stringValue
                    } else {
                        // If classId is not in our COCO subset, but we want to see it for debugging:
                        // objectLabel = "unknown_id_\(classId)"
                        // For this task, if it's not a known COCO label from our enum, skip or treat as "unknown"
                        // To be strict for "bat" detection, filter here:
                        // if classId != COCOClassLabels.baseballBat.rawValue { continue }
                        // For now, let's be lenient and label it, but only consider "bat" for tip calculation later
                    }


                    let yMin = CGFloat(boundingBoxData[i*4 + 0])
                    let xMin = CGFloat(boundingBoxData[i*4 + 1])
                    let yMax = CGFloat(boundingBoxData[i*4 + 2])
                    let xMax = CGFloat(boundingBoxData[i*4 + 3])

                    // Coordinates are normalized [0,1]. Scale them by batModelInputSize.
                    let scaledBoundingBox = CGRect(
                        x: xMin * self.batModelInputSize.width,
                        y: yMin * self.batModelInputSize.height,
                        width: (xMax - xMin) * self.batModelInputSize.width,
                        height: (yMax - yMin) * self.batModelInputSize.height
                    )
                    
                    let detection = DetectedObject(label: objectLabel, score: score, boundingBox: scaledBoundingBox)
                    currentFrameDetections.append(detection)
                }
            }
            self.detectedObjects = currentFrameDetections
            
        } catch {
            print("Error during bat detection model inference or parsing: \(error)")
            self.detectedObjects = [] // Clear on error
        }
        #endif // canImport(TensorFlowLiteSwift)

        // Determine Bat Tip and Update Metrics
        // Filter for objects specifically labeled "bat" or the relevant COCO label for baseball bat
        let targetBatLabel = COCOClassLabels.baseballBat.stringValue // "baseball bat"
        let singleClassBatLabel = COCOClassLabels.singleClassBatLabel // "bat"

        let bestBat = self.detectedObjects.filter { $0.label == targetBatLabel || $0.label == singleClassBatLabel }
                                         .max(by: { $0.score < $1.score })

        if let bat = bestBat {
            // Calculate bat tip: center of the top edge of the bounding box.
            // This is a placeholder; more sophisticated tip detection might use pose or specific model features.
            let tipX = bat.boundingBox.midX
            let tipY = bat.boundingBox.minY // Top edge
            let calculatedBatTipPosition = CGPoint(x: tipX, y: tipY)
            
            print("Bat detected. Label: \(bat.label), Tip (model coords): \(calculatedBatTipPosition), Score: \(bat.score)")
            updateMetrics(with: calculatedBatTipPosition, timestamp: frameTimestamp)
        } else {
            // print("No bat detected with sufficient confidence this frame.")
            updateMetrics(with: .zero, timestamp: frameTimestamp) // Signal no bat tip
        }
    }

    private func updateMetrics(with currentPosition: CGPoint, timestamp: CMTime) {
        // If on front camera and currentPosition is .zero, handle appropriately
        // (e.g., don't try to calculate velocity from .zero, or clear bat path)
        if currentCameraPosition == .front && currentPosition == .zero {
            // Reset or hold bat path and related metrics when on front camera
            // For example, don't add .zero to batPathWorldCoordinates
            // Or, clear the path:
            // if !batPathWorldCoordinates.isEmpty { batPathWorldCoordinates.removeAll() }
            // print("Front camera active, bat metrics paused/reset.")
            // Peak velocity and other bat-related metrics should probably not update here.
            // Only eye-contact score is relevant.
            return // Skip bat-specific metric updates
        }


        // TODO: Convert 2D screen point (currentPosition) to 3D world coordinate.
        // TODO: Convert 2D screen point (currentPosition) to 3D world coordinate.
        // For now, using a placeholder conversion based on a fixed depth and assuming normalized screen coordinates.
        // This conversion is highly dependent on the AR setup and how hit-testing or raycasting is performed.
        // The current `currentPosition` is a raw pixel coordinate from the TFLite model (placeholder).
        // It would first need to be scaled to the view/screen dimensions if it's not already.
        // Then, an AR hit-test (e.g., raycast from the point on screen) would give a 3D world point.
        
        // Placeholder conversion:
        // Assuming currentPosition is in pixels of the camera feed, which might not be same as screen.
        // For a robust solution, this needs the ARView's unprojectPoint or similar.
        // Let's assume currentPosition is a placeholder for a point already somewhat normalized or scaled.
        let normalizedX = Float(currentPosition.x / UIScreen.main.bounds.width) * 2.0 - 1.0 // Crude normalization
        let normalizedY = Float(1.0 - (currentPosition.y / UIScreen.main.bounds.height)) * 2.0 - 1.0 // Crude normalization, Y inverted
        let placeholderWorldPoint = SIMD3<Float>(normalizedX * 0.3, normalizedY * 0.3, -0.5) // Scaled to a smaller region, fixed depth of -0.5m

        batPathWorldCoordinates.append(placeholderWorldPoint)
        if batPathWorldCoordinates.count > 50 { // Limit the path history
            batPathWorldCoordinates.removeFirst()
        }

        batTipHistory.append((position: currentPosition, timestamp: timestamp))

        // Keep history manageable, e.g., last 2-5 frames. For velocity, 2 is minimum.
        if batTipHistory.count > 2 { // Keep only the last 2 for simple velocity
            batTipHistory.removeFirst()
        }

        guard batTipHistory.count >= 2 else {
            // Need at least two points to calculate velocity
            return
        }

        let previousFrame = batTipHistory[batTipHistory.count - 2]
        let currentFrame = batTipHistory.last!

        let timeDifferenceSeconds = (currentFrame.timestamp - previousFrame.timestamp).seconds
        
        guard timeDifferenceSeconds > 0 else {
            return
        }

        let pixelsPerMeter = self.calibrationData?.pixelsPerMeter ?? 1000.0 // Default placeholder

        let velocity = MetricService.calculateVelocity(
            from: previousFrame.position,
            to: currentFrame.position,
            timeDifferenceSeconds: timeDifferenceSeconds,
            pixelsPerMeter: pixelsPerMeter
        )
        
        // print("Calculated bat speed: \(String(format: "%.2f", velocity)) m/s")

        if velocity > peakVelocityMps {
            DispatchQueue.main.async { // Ensure UI updates are on the main thread
                 self.peakVelocityMps = velocity
            }
            // print("New peak velocity: \(String(format: "%.2f", self.peakVelocityMps)) m/s")
        }

        if let mass = batMassKg, mass > 0 {
            let kineticEnergy = MetricService.calculateKineticEnergy(
                batSpeedMetersPerSecond: self.peakVelocityMps, // Or current velocity, depending on what's desired
                batMassKg: mass
            )
            // print("Calculated peak kinetic energy (based on peak velocity): \(String(format: "%.2f", kineticEnergy)) Joules")
        } else {
            // print("Bat mass not set or invalid, cannot calculate kinetic energy.")
        }
        
        // TODO: Update UI with these metrics (e.g., via @Published properties or a delegate)
        print("Metrics Updated - Current Speed: \(String(format: "%.2f", velocity)) m/s, Peak Speed: \(String(format: "%.2f", self.peakVelocityMps)) m/s")
    }

    // MARK: - Image Preprocessing Helper

enum ImageNormalizationRange {
    case zeroToOne     // Normalize pixel values to [0, 1]
    case minusOneToOne // Normalize pixel values to [-1, 1]
}

/// Prepares a CVPixelBuffer for inference by resizing, normalizing, and converting it to Data.
/// - Parameters:
///   - pixelBuffer: The input CVPixelBuffer from the camera.
///   - targetSize: The target CGSize required by the TFLite model.
///   - normalization: The normalization scheme to apply.
/// - Returns: Data containing the normalized Float32 pixel information (RGB) or nil if preprocessing fails.
private static func preprocessImage(pixelBuffer: CVPixelBuffer, targetSize: CGSize, normalization: ImageNormalizationRange) -> Data? {
    let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
    // Using a shared context can be more efficient if this function is called frequently.
    // let context = CIContext(options: [CIContextOption.priorityRequestLow: true]) // Example for background processing
    let context = CIContext(options: nil)

        let sourceWidth = CGFloat(CVPixelBufferGetWidth(pixelBuffer))
        let sourceHeight = CGFloat(CVPixelBufferGetHeight(pixelBuffer))

        // Calculate aspect ratios
        let sourceAspectRatio = sourceWidth / sourceHeight
        let targetAspectRatio = targetSize.width / targetSize.height

        // Determine crop rectangle to maintain aspect ratio (center crop)
        var cropRect: CGRect
        if sourceAspectRatio > targetAspectRatio { // Source is wider than target: crop width
            let scaledHeight = sourceHeight
            let scaledWidth = scaledHeight * targetAspectRatio
            let xOffset = (sourceWidth - scaledWidth) / 2.0
            cropRect = CGRect(x: xOffset, y: 0, width: scaledWidth, height: scaledHeight)
        } else { // Source is taller than target: crop height
            let scaledWidth = sourceWidth
            let scaledHeight = scaledWidth / targetAspectRatio
            let yOffset = (sourceHeight - scaledHeight) / 2.0
            cropRect = CGRect(x: 0, y: yOffset, width: scaledWidth, height: scaledHeight)
        }
        
        let croppedCIImage = ciImage.cropped(to: cropRect)

        // Resize
        let resizedCIImage = croppedCIImage.transformed(by: CGAffineTransform(
            scaleX: targetSize.width / croppedCIImage.extent.width,
            y: targetSize.height / croppedCIImage.extent.height
        ))

        guard let cgImage = context.createCGImage(resizedCIImage, from: resizedCIImage.extent) else {
            print("Failed to create CGImage from CIImage.")
            return nil
        }

        // Get pixel data from CGImage
        // This part can be complex depending on the required format (RGB, BGR, Float32, UInt8, normalization)
        // The following is a common way to get UInt8 RGB data.
        // For Float32 normalized data, further steps are needed.
        
        let width = cgImage.width
        let height = cgImage.height
        let bytesPerRow = cgImage.bytesPerRow
        let bitsPerComponent = cgImage.bitsPerComponent
        let bitsPerPixel = cgImage.bitsPerPixel
        
        guard let pixelData = cgImage.dataProvider?.data else {
            print("Failed to get data provider from CGImage.")
            return nil
        }
        guard let bytes = CFDataGetBytePtr(pixelData) else {
            print("Failed to get byte pointer from CFData.")
            return nil
        }

        // Assumption: The CGImage created from CIImage via CIContext.createCGImage
        // is typically in a 32-bit RGBA or BGRA format. For TFLite, we usually need RGB.
        // We will iterate through pixels and extract R, G, B components.
        // Channel Order Verification: The following loop assumes an RGBA-like sequence (R,G,B,A).
        // If the underlying data is BGRA, then bytes[offset], bytes[offset+1], bytes[offset+2]
        // would correspond to B, G, R respectively. Most TFLite models expect RGB.
        // CGImage's bitmapInfo (cgImage.bitmapInfo) can provide details like .byteOrder32Little
        // and CGBitmapInfo.alphaInfo (e.g., .premultipliedLast for RGBA, .premultipliedFirst for ARGB).
        // For simplicity, we are proceeding with the assumption that the first three components
        // are R, G, B or can be treated as such if the model is robust or if it's BGRA and model expects BGRA.
        // If strict RGB is needed from a BGRA source, byte order needs swapping.
        // However, many image processing libraries and direct buffer access might give RGBA.
        // Let's assume direct access to bytes in RGBA order for this example.

        var floatArray = [Float32]()
        floatArray.reserveCapacity(width * height * 3) // RGB channels

        // The `bytes` pointer from CFDataGetBytePtr points to the raw pixel data.
        // The number of bytes per pixel depends on cgImage.bitsPerPixel (e.g., 32 for RGBA, 24 for RGB).
        let Bpp = cgImage.bitsPerPixel / 8 // Bytes per pixel

        for y in 0..<height {
            for x in 0..<width {
                let offset = y * cgImage.bytesPerRow + x * Bpp
                
                // Assuming RGBA, extract R, G, B. Skip Alpha.
                // If it's RGB (24bpp), Bpp would be 3.
                let r_uint8 = bytes[offset]
                let g_uint8 = bytes[offset + 1]
                let b_uint8 = bytes[offset + 2]
                // Alpha would be bytes[offset + 3] if Bpp is 4.

                var r_float: Float32
                var g_float: Float32
                var b_float: Float32

                switch normalization {
                case .zeroToOne:
                    r_float = Float32(r_uint8) / 255.0
                    g_float = Float32(g_uint8) / 255.0
                    b_float = Float32(b_uint8) / 255.0
                case .minusOneToOne:
                    r_float = (Float32(r_uint8) / 127.5) - 1.0
                    g_float = (Float32(g_uint8) / 127.5) - 1.0
                    b_float = (Float32(b_uint8) / 127.5) - 1.0
                }
                
                floatArray.append(r_float)
                floatArray.append(g_float)
                floatArray.append(b_float)
            }
        }
        
        // Convert [Float32] array to Data
        let imageData = Data(buffer: UnsafeBufferPointer(start: floatArray, count: floatArray.count))
        
        // Expected size check: e.g., 256 * 256 * 3 channels * 4 bytes/Float32
        let expectedByteCount = targetSize.width * targetSize.height * 3 * 4 
        if imageData.count != Int(expectedByteCount) {
             print("Warning: Preprocessed image data size (\(imageData.count)) does not match expected size (\(Int(expectedByteCount))). Model may fail.")
        }

        return imageData
    }

    // MARK: - Metrics Packaging for AI Coach
    func packageMetricsForAICoach() -> [String: Any] {
        var metrics: [String: Any] = [:]

        // Bat Speed and Energy
        metrics["peakBatSpeed_mps"] = self.peakVelocityMps // Already a Double
        let kineticEnergy = 0.5 * (self.batMassKg ?? 0.85) * pow(self.peakVelocityMps, 2)
        metrics["estimatedKineticEnergy_joules"] = kineticEnergy
        metrics["assumedBatMass_kg"] = self.batMassKg ?? 0.85

        // Bat Path Data (Placeholder)
        metrics["batPathSummary_placeholder"] = "Vertical Bat Angle: ~10 deg, Horizontal Angle: ~0 deg (Placeholder - requires specific calculation from batPathWorldCoordinates)"

        // Pose Keypoints (Example: Wrist positions)
        // Pass CGPoint directly; string formatting will be handled by AICoachingViewModel
        if let leftWrist = self.detectedPoseKeypoints.first(where: { $0.type == .leftWrist }), leftWrist.score > 0.1 {
            metrics["leftWristPosition_modelCoords"] = leftWrist.position 
            metrics["leftWristScore"] = leftWrist.score
        }
        if let rightWrist = self.detectedPoseKeypoints.first(where: { $0.type == .rightWrist }), rightWrist.score > 0.1 {
            metrics["rightWristPosition_modelCoords"] = rightWrist.position
            metrics["rightWristScore"] = rightWrist.score
        }
        metrics["poseKeypointsCoordinateSystem_note"] = "Pose coordinates are relative to the pose model input dimensions (\(Int(poseModelInputSize.width))x\(Int(poseModelInputSize.height)))."

        // Eye-Contact Score (Placeholder)
        // Example: Assuming eyeContactScore is a @Published property updated by Vision processing
        // metrics["eyeContactScore_percentage"] = self.eyeContactScore (if available)
        metrics["eyeContactMetric_status"] = "Not yet fully implemented in this metrics package."

        // General Swing Notes (Placeholder)
        metrics["generalSwingNotes_placeholder"] = "Consider overall balance and timing. (Placeholder)"
        
        // Log the packaged metrics before returning for easier debugging.
        // The AICoachingViewModel will handle the final string formatting for the prompt.
        print("AICoach Metrics Package: \(metrics)")
        return metrics
    }

    deinit {
        if session.isRunning {
            session.stopRunning()
        }
    }
}

extension CameraViewModel: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        DispatchQueue.main.async {
            self.isRecording = false
        }
        if let error = error {
            print("Error recording video: \(error.localizedDescription)")
            // TODO: Handle error (e.g., show alert to user)
        } else {
            print("Video saved successfully to: \(outputFileURL.absoluteString)")
            // TODO: Implement video saving functionality to the app sandbox (e.g., move to a specific album or process further)
        }
    }
}

extension CameraViewModel: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        // Process frames only when not recording video to a file, or if performance allows.
        // For this placeholder, we'll call it regardless.
        // Consider adding a flag to enable/disable processing based on app state.
        if output == videoDataOutput {
             processFrame(sampleBuffer: sampleBuffer)
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didDrop sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        // print("Dropped frame") // For debugging, can be noisy
    }
}
