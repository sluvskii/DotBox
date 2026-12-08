import Foundation
import simd

/// Builds the board as a single smooth procedural mesh: a squircle top plate
/// with a recessed play area, 55 hemispherical wells with smoothstep bevels,
/// rolled-over edges, tapered side walls and a closed bottom.
enum BoardMeshBuilder {

    // Tessellation: the play area gets well over the required 16×16 segments
    // per cell (121 × 221 samples ≈ 21 segments per cell in both directions).
    static let samplesU = 161
    static let samplesV = 295

    static let cornerRadius: Float = 1.15 * BoardGeometry.cellSize
    /// Width of the rolled-over outer edge, measured inwards from the silhouette.
    static let edgeRoll: Float = 0.42 * BoardGeometry.cellSize
    /// How far the rolled edge drops before the side wall starts.
    static let edgeDrop: Float = 0.26 * BoardGeometry.cellSize
    /// Depth of the recessed play area relative to the frame.
    static let recessDepth: Float = 0.05 * BoardGeometry.cellSize

    // MARK: - Height field

    /// Surface height (metres) of the top plate at a scene-space point.
    static func height(x: Float, z: Float) -> Float {
        var y: Float = 0

        // 1. Recessed play area with a soft bevel into the frame.
        let playSDF = MeshMath.roundedRectSDF(
            x, z,
            halfWidth: BoardGeometry.playHalfWidth + 0.16 * BoardGeometry.cellSize,
            halfDepth: BoardGeometry.playHalfDepth + 0.16 * BoardGeometry.cellSize,
            radius: 0.55 * BoardGeometry.cellSize
        )
        let insideRecess = 1 - MeshMath.smoothstep(-0.26 * BoardGeometry.cellSize, 0.04 * BoardGeometry.cellSize, playSDF)
        y -= recessDepth * insideRecess

        // 2. Hemispherical well with a smoothstep bevel at its rim.
        let coords = BoardGeometry.boardCoordinates(of: SIMD3<Float>(x, 0, z))
        let column = Int(coords.x.rounded())
        let row = Int(coords.y.rounded())
        if column >= 0, column < BoardGeometry.columns, row >= 0, row < BoardGeometry.rows {
            let centre = BoardGeometry.position(of: GridCell(x: column, y: row))
            let dx = x - centre.x
            let dz = z - centre.z
            let distance = sqrt(dx * dx + dz * dz)
            let radius = BoardGeometry.wellRadius
            if distance < radius * 1.14 {
                let normalized = MeshMath.clamp(distance / radius)
                let hemisphere = sqrt(max(0, 1 - normalized * normalized))
                // Fades the hemisphere out across the rim so the lip is a
                // smooth fillet instead of a sharp crease.
                let bevel = MeshMath.smoothstep(radius * 1.12, radius * 0.84, distance)
                y -= BoardGeometry.wellDepth * hemisphere * bevel
            }
        }

        // 3. Rolled-over outer edge of the case.
        let caseSDF = MeshMath.roundedRectSDF(
            x, z,
            halfWidth: BoardGeometry.caseHalfWidth,
            halfDepth: BoardGeometry.caseHalfDepth,
            radius: cornerRadius
        )
        if caseSDF > -edgeRoll {
            let t = MeshMath.clamp((caseSDF + edgeRoll) / edgeRoll)
            y -= edgeDrop * (1 - sqrt(max(0, 1 - t * t)))
        }

        return y
    }

    private static func normal(x: Float, z: Float) -> SIMD3<Float> {
        let eps: Float = 0.00018
        let dx = height(x: x + eps, z: z) - height(x: x - eps, z: z)
        let dz = height(x: x, z: z + eps) - height(x: x, z: z - eps)
        return simd_normalize(SIMD3<Float>(-dx, 2 * eps, -dz))
    }

    // MARK: - Plan mapping

    /// Maps the unit square onto the squircle outline so the plate has true rounded
    /// corners without wasting triangles outside the silhouette.
    private static func planPosition(u: Float, v: Float) -> SIMD2<Float> {
        let ring = max(abs(u), abs(v))
        if ring < 1e-5 { return .zero }
        let direction = SIMD2<Float>(u / ring, v / ring)
        let scale = boundaryScale(direction: direction)
        return direction * (scale * ring)
    }

    /// Distance from the centre to the rounded-rect outline along `direction`.
    private static func boundaryScale(direction: SIMD2<Float>) -> Float {
        var low: Float = 0
        var high = max(BoardGeometry.caseHalfWidth, BoardGeometry.caseHalfDepth) * 1.6
        for _ in 0..<18 {
            let mid = (low + high) * 0.5
            let point = direction * mid
            let sdf = MeshMath.roundedRectSDF(
                point.x, point.y,
                halfWidth: BoardGeometry.caseHalfWidth,
                halfDepth: BoardGeometry.caseHalfDepth,
                radius: cornerRadius
            )
            if sdf < 0 { low = mid } else { high = mid }
        }
        return (low + high) * 0.5
    }

    // MARK: - Mesh

    /// Top plate + side walls + bottom, ready to be uploaded on the main actor.
    static func build() -> MeshData {
        var mesh = MeshData()
        mesh.positions.reserveCapacity(samplesU * samplesV + samplesU * 8)
        mesh.normals.reserveCapacity(samplesU * samplesV + samplesU * 8)
        mesh.indices.reserveCapacity((samplesU - 1) * (samplesV - 1) * 6 + samplesU * 24)

        // --- Top surface -----------------------------------------------------
        var topIndices = [UInt32](repeating: 0, count: samplesU * samplesV)
        for j in 0..<samplesV {
            let v = Float(j) / Float(samplesV - 1) * 2 - 1
            for i in 0..<samplesU {
                let u = Float(i) / Float(samplesU - 1) * 2 - 1
                let plan = planPosition(u: u, v: v)
                let y = height(x: plan.x, z: plan.y)
                let n = normal(x: plan.x, z: plan.y)
                topIndices[j * samplesU + i] = mesh.addVertex(SIMD3<Float>(plan.x, y, plan.y), normal: n)
            }
        }
        for j in 0..<(samplesV - 1) {
            for i in 0..<(samplesU - 1) {
                let v00 = topIndices[j * samplesU + i]
                let v10 = topIndices[j * samplesU + i + 1]
                let v01 = topIndices[(j + 1) * samplesU + i]
                let v11 = topIndices[(j + 1) * samplesU + i + 1]
                mesh.addTriangle(v00, v01, v10)
                mesh.addTriangle(v10, v01, v11)
            }
        }

        // --- Side wall -------------------------------------------------------
        // The outline of the plate (ring = 1) swept downwards with a slight
        // draft angle, so the case reads as a milled block rather than a box.
        let outline = buildOutline()
        let wallRings: [(scale: Float, y: Float, normalTilt: Float)] = [
            (1.000, -edgeDrop, 0.55),
            (0.995, -edgeDrop - 0.10 * BoardGeometry.caseHeight, 0.18),
            (0.980, -BoardGeometry.caseHeight * 0.72, 0.02),
            (0.955, -BoardGeometry.caseHeight, -0.38),
        ]

        var ringIndices: [[UInt32]] = []
        for ring in wallRings {
            var indices: [UInt32] = []
            indices.reserveCapacity(outline.count)
            for point in outline {
                let position = SIMD3<Float>(point.position.x * ring.scale, ring.y, point.position.y * ring.scale)
                let outward = SIMD3<Float>(point.normal.x, ring.normalTilt, point.normal.y)
                indices.append(mesh.addVertex(position, normal: simd_normalize(outward)))
            }
            ringIndices.append(indices)
        }
        for r in 0..<(ringIndices.count - 1) {
            let upper = ringIndices[r]
            let lower = ringIndices[r + 1]
            for i in 0..<outline.count {
                let next = (i + 1) % outline.count
                mesh.addTriangle(upper[i], upper[next], lower[i])
                mesh.addTriangle(upper[next], lower[next], lower[i])
            }
        }

        // --- Bottom ----------------------------------------------------------
        let centre = mesh.addVertex(
            SIMD3<Float>(0, -BoardGeometry.caseHeight, 0),
            normal: SIMD3<Float>(0, -1, 0)
        )
        var bottomEdge: [UInt32] = []
        bottomEdge.reserveCapacity(outline.count)
        for point in outline {
            let position = SIMD3<Float>(
                point.position.x * wallRings[wallRings.count - 1].scale,
                -BoardGeometry.caseHeight,
                point.position.y * wallRings[wallRings.count - 1].scale
            )
            bottomEdge.append(mesh.addVertex(position, normal: SIMD3<Float>(0, -1, 0)))
        }
        for i in 0..<outline.count {
            let next = (i + 1) % outline.count
            mesh.addTriangle(centre, bottomEdge[i], bottomEdge[next])
        }

        return mesh
    }

    private struct OutlinePoint {
        let position: SIMD2<Float>
        let normal: SIMD2<Float>
    }

    /// Samples the squircle outline evenly, matching the top-surface boundary.
    private static func buildOutline() -> [OutlinePoint] {
        var points: [OutlinePoint] = []
        let steps = 2 * (samplesU - 1) + 2 * (samplesV - 1)
        points.reserveCapacity(steps)
        // Walk the boundary of the (u, v) square so the ring lines up with the
        // outer row/column of the top surface grid.
        var squarePath: [SIMD2<Float>] = []
        squarePath.reserveCapacity(steps)
        for i in 0..<(samplesU - 1) {
            let u = Float(i) / Float(samplesU - 1) * 2 - 1
            squarePath.append(SIMD2<Float>(u, -1))
        }
        for j in 0..<(samplesV - 1) {
            let v = Float(j) / Float(samplesV - 1) * 2 - 1
            squarePath.append(SIMD2<Float>(1, v))
        }
        for i in stride(from: samplesU - 1, to: 0, by: -1) {
            let u = Float(i) / Float(samplesU - 1) * 2 - 1
            squarePath.append(SIMD2<Float>(u, 1))
        }
        for j in stride(from: samplesV - 1, to: 0, by: -1) {
            let v = Float(j) / Float(samplesV - 1) * 2 - 1
            squarePath.append(SIMD2<Float>(-1, v))
        }

        for point in squarePath {
            let plan = planPosition(u: point.x, v: point.y)
            // Outward normal from the rounded-rect gradient.
            let eps: Float = 0.0002
            let dx = MeshMath.roundedRectSDF(
                plan.x + eps, plan.y,
                halfWidth: BoardGeometry.caseHalfWidth,
                halfDepth: BoardGeometry.caseHalfDepth,
                radius: cornerRadius
            ) - MeshMath.roundedRectSDF(
                plan.x - eps, plan.y,
                halfWidth: BoardGeometry.caseHalfWidth,
                halfDepth: BoardGeometry.caseHalfDepth,
                radius: cornerRadius
            )
            let dz = MeshMath.roundedRectSDF(
                plan.x, plan.y + eps,
                halfWidth: BoardGeometry.caseHalfWidth,
                halfDepth: BoardGeometry.caseHalfDepth,
                radius: cornerRadius
            ) - MeshMath.roundedRectSDF(
                plan.x, plan.y - eps,
                halfWidth: BoardGeometry.caseHalfWidth,
                halfDepth: BoardGeometry.caseHalfDepth,
                radius: cornerRadius
            )
            let gradient = SIMD2<Float>(dx, dz)
            let normal = simd_length(gradient) > 1e-6 ? simd_normalize(gradient) : SIMD2<Float>(1, 0)
            points.append(OutlinePoint(position: plan, normal: normal))
        }
        return points
    }
}
