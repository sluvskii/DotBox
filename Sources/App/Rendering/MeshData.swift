import Foundation
import RealityKit
import simd

/// Plain geometry buffers that can be built off the main actor and turned into
/// a `MeshResource` later.
struct MeshData: Sendable {
    var positions: [SIMD3<Float>] = []
    var normals: [SIMD3<Float>] = []
    var indices: [UInt32] = []

    var vertexCount: Int { positions.count }
    var triangleCount: Int { indices.count / 3 }

    mutating func addTriangle(_ a: UInt32, _ b: UInt32, _ c: UInt32) {
        indices.append(a)
        indices.append(b)
        indices.append(c)
    }

    mutating func addVertex(_ position: SIMD3<Float>, normal: SIMD3<Float>) -> UInt32 {
        let index = UInt32(positions.count)
        positions.append(position)
        normals.append(normal)
        return index
    }

    /// Appends another buffer, offsetting its indices.
    mutating func append(_ other: MeshData) {
        let offset = UInt32(positions.count)
        positions.append(contentsOf: other.positions)
        normals.append(contentsOf: other.normals)
        indices.append(contentsOf: other.indices.map { $0 + offset })
    }

    @MainActor
    func makeResource(name: String) throws -> MeshResource {
        var descriptor = MeshDescriptor(name: name)
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.normals = MeshBuffers.Normals(normals)
        descriptor.primitives = .triangles(indices)
        return try MeshResource.generate(from: [descriptor])
    }
}

enum MeshMath {
    @inline(__always)
    static func clamp(_ value: Float, _ low: Float = 0, _ high: Float = 1) -> Float {
        min(max(value, low), high)
    }

    /// Classic Hermite smoothstep; works for both increasing and decreasing edges.
    @inline(__always)
    static func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
        if edge0 == edge1 { return x < edge0 ? 0 : 1 }
        let t = clamp((x - edge0) / (edge1 - edge0))
        return t * t * (3 - 2 * t)
    }

    /// Signed distance to a rounded rectangle centred at the origin (XZ plane).
    @inline(__always)
    static func roundedRectSDF(_ x: Float, _ z: Float, halfWidth: Float, halfDepth: Float, radius: Float) -> Float {
        let dx = abs(x) - (halfWidth - radius)
        let dz = abs(z) - (halfDepth - radius)
        let outside = SIMD2<Float>(max(dx, 0), max(dz, 0))
        return simd_length(outside) + min(max(dx, dz), 0) - radius
    }
}
