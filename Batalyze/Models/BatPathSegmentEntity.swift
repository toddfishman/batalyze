//
//  BatPathSegmentEntity.swift
//  Batalyze
//
//  Created by AI on 2024-07-25.
//

import RealityKit
import UIKit // For UIColor

class BatPathSegmentEntity {

    /// Creates a sphere entity at a given world coordinate.
    /// - Parameters:
    ///   - position: The SIMD3<Float> world coordinate where the sphere should be placed.
    ///   - diameter: The diameter of the sphere.
    ///   - color: The color of the sphere.
    /// - Returns: A ModelEntity representing the sphere, or nil if creation fails.
    static func createPointMarker(at position: SIMD3<Float>, diameter: Float = 0.02, color: UIColor = .orange) -> Entity {
        let mesh = MeshResource.generateSphere(radius: diameter / 2)
        let material = SimpleMaterial(color: color, isMetallic: false)
        
        let modelEntity = ModelEntity(mesh: mesh, materials: [material])
        modelEntity.position = position
        
        return modelEntity
    }
    
    // TODO: Implement createSegment if needed later for drawing lines/cylinders.
    // This would involve more complex calculations for length, orientation, and positioning.
    /*
    static func createSegment(from start: SIMD3<Float>, to end: SIMD3<Float>, diameter: Float = 0.01, color: UIColor = .orange) -> Entity? {
        let length = distance(start, end)
        guard length > 0.001 else { return nil } // Avoid zero-length segments

        let mesh = MeshResource.generateCylinder(height: length, radius: diameter / 2)
        let material = SimpleMaterial(color: color, isMetallic: false)
        let modelEntity = ModelEntity(mesh: mesh, materials: [material])

        // Calculate midpoint
        let midpoint = (start + end) / 2
        modelEntity.position = midpoint

        // Calculate orientation
        // The cylinder's default orientation is along its Y-axis.
        // We need to rotate it to align with the vector from start to end.
        let direction = normalize(end - start)
        
        // A robust way to get rotation:
        // 1. Create a target transform looking from start to end.
        // modelEntity.look(at: end, from: start, upRelative: true) - this might work if cylinder axis is Z
        // Or, more manually:
        // Default cylinder orientation is along Y. If direction is Y-axis, no rotation.
        // If direction is -Y axis, 180 deg rotation around X or Z.
        // Otherwise, calculate quaternion:
        let yAxis = SIMD3<Float>(0, 1, 0) // Default cylinder alignment
        let dotProduct = dot(yAxis, direction)
        
        if abs(dotProduct) > 0.999 { // Aligned or anti-aligned with Y
            if dotProduct < 0 { // Anti-aligned
                modelEntity.orientation = simd_quatf(angle: .pi, axis: SIMD3<Float>(1,0,0)) // Rotate 180 deg
            }
            // else: aligned, no rotation needed
        } else {
            let crossProduct = cross(yAxis, direction)
            let angle = acos(dotProduct)
            modelEntity.orientation = simd_quatf(angle: angle, axis: normalize(crossProduct))
        }
        
        return modelEntity
    }
    */
}
