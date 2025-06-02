//
//  MetricService.swift
//  Batalyze
//
//  Created by AI on 2024-07-25.
//

import Foundation
import CoreGraphics // For CGPoint

class MetricService {

    /// Calculates the velocity between two points given a time difference and pixel-to-meter conversion.
    /// - Parameters:
    ///   - previousPosition: The starting point (e.g., of the bat tip).
    ///   - currentPosition: The ending point (e.g., of the bat tip).
    ///   - timeDifferenceSeconds: The time elapsed between the two positions in seconds.
    ///   - pixelsPerMeter: The calibration factor indicating how many pixels correspond to one meter.
    /// - Returns: The calculated velocity in meters per second. Returns 0 if timeDifferenceSeconds is zero or negative.
    static func calculateVelocity(from previousPosition: CGPoint, to currentPosition: CGPoint, timeDifferenceSeconds: Double, pixelsPerMeter: Double) -> Double {
        guard timeDifferenceSeconds > 0 else {
            print("Error: timeDifferenceSeconds must be positive to calculate velocity.")
            return 0.0
        }
        guard pixelsPerMeter > 0 else {
            print("Error: pixelsPerMeter must be positive to calculate velocity.")
            return 0.0
        }

        let deltaX = currentPosition.x - previousPosition.x
        let deltaY = currentPosition.y - previousPosition.y
        
        let pixelDisplacement = sqrt(pow(deltaX, 2) + pow(deltaY, 2))
        
        let displacementMeters = pixelDisplacement / pixelsPerMeter
        
        let velocity = displacementMeters / timeDifferenceSeconds
        
        return velocity
    }

    /// Calculates the kinetic energy of an object.
    /// - Parameters:
    ///   - batSpeedMetersPerSecond: The speed of the bat in meters per second.
    ///   - batMassKg: The mass of the bat in kilograms.
    /// - Returns: The calculated kinetic energy in Joules.
    static func calculateKineticEnergy(batSpeedMetersPerSecond: Double, batMassKg: Double) -> Double {
        guard batMassKg > 0 else {
            // Mass should be positive, though technically KE would be 0 if mass is 0.
            // Depending on requirements, this could be an error or just return 0.
            print("Warning: batMassKg is zero or negative. Kinetic energy will be 0 or potentially incorrect.")
            if batMassKg <= 0 { return 0.0 }
        }
        // Kinetic Energy = 0.5 * mass * velocity^2
        let kineticEnergy = 0.5 * batMassKg * pow(batSpeedMetersPerSecond, 2)
        return kineticEnergy
    }

    /// Calculates a placeholder eye-contact score based on face observations.
    /// - Parameters:
    ///   - faceObservations: An array of `VNFaceObservation` from Vision framework.
    /// - Returns: A dummy score (0.0 to 1.0). Returns 0.0 if no observations.
    static func calculateEyeContactScore(faceObservations: [Any]?) -> Double { // Using [Any]? to match VNFaceObservation
        guard let observations = faceObservations, !observations.isEmpty else { return 0.0 }
        
        // Ensure observations are actually VNFaceObservation before trying to use specific properties
        // For now, just counting them is fine for a placeholder.
        print("Calculating eye contact score (placeholder). Detected \(observations.count) faces.")
        
        // TODO: Implement logic for gaze estimation or head pose vs. ball contact point.
        // This would involve:
        // 1. Accessing landmarks (e.g., pupils, nose, face contour) from VNFaceObservation.
        // 2. Estimating gaze direction (requires more advanced algorithms or dedicated models).
        // 3. Alternatively, using head pose (roll, pitch, yaw from VNFaceObservation) to infer general attention.
        // 4. Correlating this with the timing and 3D position of the bat-ball contact (if available).
        
        return 0.75 // Dummy score
    }
}
