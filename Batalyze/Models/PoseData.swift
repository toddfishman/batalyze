//
//  PoseData.swift
//  Batalyze
//
//  Created by AI on 2024-07-25.
//

import Foundation
import CoreGraphics // For CGPoint

// Enum for body keypoints based on common models like COCO or BlazePose/MediaPipe Pose
// The raw values are illustrative and should match the specific TFLite model's output indices.
// For MediaPipe Pose Landmark Lite/Full (33 landmarks), the order is specific.
// For this example, using a simplified set that's common.
enum KeypointType: Int, CaseIterable {
    case nose = 0
    case leftEyeInner = 1
    case leftEye = 2
    case leftEyeOuter = 3
    case rightEyeInner = 4
    case rightEye = 5
    case rightEyeOuter = 6
    case leftEar = 7
    case rightEar = 8
    case mouthLeft = 9
    case mouthRight = 10
    case leftShoulder = 11
    case rightShoulder = 12
    case leftElbow = 13
    case rightElbow = 14
    case leftWrist = 15
    case rightWrist = 16
    case leftPinky = 17
    case rightPinky = 18
    case leftIndex = 19
    case rightIndex = 20
    case leftThumb = 21
    case rightThumb = 22
    case leftHip = 23
    case rightHip = 24
    // Models like MediaPipe Pose have more keypoints (e.g., knees, ankles, heels, etc.)
    // For simplicity, we'll stop at 25 for this example.
    // Ensure this enum matches the output of your specific TFLite pose model.
    // If the model outputs, for example, 17 keypoints (COCO), then this enum should reflect that.
}

struct PoseKeypoint: Identifiable {
    var id: Int { type.rawValue } // Use rawValue of KeypointType for Identifiable conformance
    var type: KeypointType
    var position: CGPoint // Position relative to the model's input image dimensions
    var score: Float     // Confidence score for the keypoint detection
    
    // Optional: 3D position if the model provides it
    // var position3D: SIMD3<Float>?
}

// Helper to convert TFLite output (flat array of floats) to [PoseKeypoint]
// This is a common structure for models like MoveNet or BlazePose where output is [y,x,score, y,x,score,...]
// or [y,x,z,visibility, y,x,z,visibility,...] for MediaPipe Pose.
// The exact structure depends on the model.
class PoseNetOutputParser {
    
    // Example for a model that outputs a flat array [y1,x1,s1, y2,x2,s2, ..., yN,xN,sN]
    // And coordinates are normalized to the input image size of the model.
    static func parseOutput(data: Data, modelInputSize: CGSize, keypointCount: Int = KeypointType.allCases.count, valuesPerKeypoint: Int = 3) -> [PoseKeypoint] {
        let expectedDataCount = keypointCount * valuesPerKeypoint
        let actualDataCount = data.count / MemoryLayout<Float32>.stride
        
        guard actualDataCount >= expectedDataCount else {
            print("PoseNetOutputParser Error: Data count (\(actualDataCount)) is less than expected (\(expectedDataCount)).")
            // Fallback: try to parse as many full keypoints as possible from available data.
            // This might happen if `keypointCount` in enum is more than model actually outputs.
            let adjustedKeypointCount = actualDataCount / valuesPerKeypoint
            if adjustedKeypointCount < 1 { return [] } // Not enough data for even one keypoint
             print("Adjusted keypoint count to parse: \(adjustedKeypointCount)")
             return parse(data: data, modelInputSize: modelInputSize, numKeypointsToParse: adjustedKeypointCount, valuesPerKeypoint: valuesPerKeypoint)
        }
        return parse(data: data, modelInputSize: modelInputSize, numKeypointsToParse: keypointCount, valuesPerKeypoint: valuesPerKeypoint)
    }

    private static func parse(data: Data, modelInputSize: CGSize, numKeypointsToParse: Int, valuesPerKeypoint: Int) -> [PoseKeypoint] {
        var keypoints: [PoseKeypoint] = []
        keypoints.reserveCapacity(numKeypointsToParse)

        // Convert Data to [Float32]
        // This assumes the data is Float32. If it's UInt8, conversion would differ.
        let floatData = data.toArray(type: Float32.self)

        for i in 0..<numKeypointsToParse {
            let baseIndex = i * valuesPerKeypoint
            
            guard baseIndex + valuesPerKeypoint - 1 < floatData.count else {
                print("PoseNetOutputParser Warning: Not enough data for keypoint index \(i). Base index: \(baseIndex), Values per keypoint: \(valuesPerKeypoint), Float data count: \(floatData.count)")
                break // Stop if we run out of data
            }

            let y = CGFloat(floatData[baseIndex])
            let x = CGFloat(floatData[baseIndex + 1])
            let score = Float(floatData[baseIndex + 2])

            // Scale normalized coordinates (0,1) to model input dimensions (e.g., 256x256)
            let point = CGPoint(x: x * modelInputSize.width, y: y * modelInputSize.height)
            
            if let keypointType = KeypointType(rawValue: i) {
                keypoints.append(PoseKeypoint(type: keypointType, position: point, score: score))
            } else {
                // This case should ideally not be hit if KeypointType.allCases.count matches model output.
                // print("Warning: No KeypointType defined for rawValue \(i)")
            }
        }
        return keypoints
    }
}

// Extension to convert Data to generic array type
extension Data {
    func toArray<T>(type: T.Type) -> [T] {
        return withUnsafeBytes { (body: UnsafeRawBufferPointer) -> [T] in
            guard let baseAddress = body.baseAddress else { return [] }
            let count = body.count / MemoryLayout<T>.stride
            return Array(UnsafeBufferPointer<T>(start: baseAddress.assumingMemoryBound(to: T.self), count: count))
        }
    }
}
