//
//  ObjectDetectionData.swift
//  Batalyze
//
//  Created by AI on 2024-07-25.
//

import Foundation
import CoreGraphics // For CGRect

struct DetectedObject: Identifiable {
    let id = UUID()
    var label: String      // Class label of the detected object (e.g., "bat", "ball")
    var score: Float       // Confidence score of the detection [0, 1]
    var boundingBox: CGRect // Bounding box of the object, scaled to model input dimensions
    
    // Optional: Normalized bounding box if needed elsewhere
    // var normalizedBoundingBox: CGRect
}

// It can be useful to have a class ID mapping if the model outputs integer class IDs
// Example for COCO dataset (which EfficientDet-Lite models are often trained on):
// This is just a small subset for illustration.
enum COCOClassLabels: Int {
    case person = 0
    // ... many other classes
    case sportsBall = 32 // Often "sports ball"
    case baseballBat = 34 // Or "sports bat" - check your model's specific labels.txt
    case tennisRacket = 38
    // ...
    
    var stringValue: String {
        switch self {
            case .person: return "person"
            case .sportsBall: return "sports ball"
            case .baseballBat: return "baseball bat"
            case .tennisRacket: return "tennis racket"
            default: return "unknown"
        }
    }
    
    // Placeholder for a model that might only detect one class, e.g., a custom "bat" detector
    static let singleClassBatLabel = "bat"
    // Placeholder class ID for such a single-class model, or if we decide to treat any detection as a bat initially.
    static let placeholderBatClassId = 0 
}
