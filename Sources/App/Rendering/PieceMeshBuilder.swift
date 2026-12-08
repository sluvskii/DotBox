import Foundation
import simd

/// Procedural primitives for the pieces: high-resolution smooth spheres, the
/// capsule bridges that fuse neighbouring balls into one cast-acrylic part,
/// the matte ring that marks a locked well and the glow disc of the ghost
/// preview.
enum PieceMeshBuilder {

    /// Smooth UV sphere (28 × 44 segments ⇒ silky highlights).
    static func sphere(radius: Float, latitudes: Int = 28, longitudes: Int = 44) -> MeshData {
        var mesh = MeshData()
        mesh.positions.reserveCapacity((latitudes + 1) * (longitudes + 1))
        mesh.normals.reserveCapacity((latitudes + 1) * (longitudes + 1))

        var grid: [[UInt32]] = []
        grid.reserveCapacity(latitudes + 1)
        for lat in 0...latitudes {
            let theta = Float(lat) / Float(latitudes) * .pi
            let sinTheta = sin(theta)
            let cosTheta = cos(theta)
            var row: [UInt32] = []
            row.reserveCapacity(longitudes + 1)
            for lon in 0...longitudes {
                let phi = Float(lon) / Float(longitudes) * 2 * .pi
                let normal = SIMD3<Float>(sinTheta * cos(phi), cosTheta, sinTheta * sin(phi))
                row.append(mesh.addVertex(normal * radius, normal: normal))
            }
            grid.append(row)
        }

        for lat in 0..<latitudes {
            for lon in 0..<longitudes {
                let a = grid[lat][lon]
                let b = grid[lat][lon + 1]
                let c = grid[lat + 1][lon]
                let d = grid[lat + 1][lon + 1]
                mesh.addTriangle(a, c, b)
                mesh.addTriangle(b, c, d)
            }
        }
        return mesh
    }

    /// Open cylinder along the +X axis — used as a bridge between two balls.
    static func bridge(radius: Float, length: Float, segments: Int = 36) -> MeshData {
        var mesh = MeshData()
        let halfLength = length * 0.5
        var left: [UInt32] = []
        var right: [UInt32] = []
        left.reserveCapacity(segments + 1)
        right.reserveCapacity(segments + 1)

        for index in 0...segments {
            let angle = Float(index) / Float(segments) * 2 * .pi
            let normal = SIMD3<Float>(0, cos(angle), sin(angle))
            left.append(mesh.addVertex(SIMD3<Float>(-halfLength, normal.y * radius, normal.z * radius), normal: normal))
            right.append(mesh.addVertex(SIMD3<Float>(halfLength, normal.y * radius, normal.z * radius), normal: normal))
        }
        for index in 0..<segments {
            mesh.addTriangle(left[index], right[index], left[index + 1])
            mesh.addTriangle(left[index + 1], right[index], right[index + 1])
        }
        return mesh
    }

    /// Matte metal ring marking a locked well.
    static func torus(meanRadius: Float, tubeRadius: Float, majorSegments: Int = 56, minorSegments: Int = 18) -> MeshData {
        var mesh = MeshData()
        var grid: [[UInt32]] = []
        grid.reserveCapacity(majorSegments + 1)
        for major in 0...majorSegments {
            let u = Float(major) / Float(majorSegments) * 2 * .pi
            let centre = SIMD3<Float>(cos(u) * meanRadius, 0, sin(u) * meanRadius)
            let radial = SIMD3<Float>(cos(u), 0, sin(u))
            var row: [UInt32] = []
            row.reserveCapacity(minorSegments + 1)
            for minor in 0...minorSegments {
                let v = Float(minor) / Float(minorSegments) * 2 * .pi
                let normal = simd_normalize(radial * cos(v) + SIMD3<Float>(0, 1, 0) * sin(v))
                row.append(mesh.addVertex(centre + normal * tubeRadius, normal: normal))
            }
            grid.append(row)
        }
        for major in 0..<majorSegments {
            for minor in 0..<minorSegments {
                let a = grid[major][minor]
                let b = grid[major][minor + 1]
                let c = grid[major + 1][minor]
                let d = grid[major + 1][minor + 1]
                mesh.addTriangle(a, b, c)
                mesh.addTriangle(b, d, c)
            }
        }
        return mesh
    }

    /// Flat disc facing +Y — the glow inside a target well.
    static func disc(radius: Float, segments: Int = 48) -> MeshData {
        var mesh = MeshData()
        let centre = mesh.addVertex(.zero, normal: SIMD3<Float>(0, 1, 0))
        var rim: [UInt32] = []
        rim.reserveCapacity(segments + 1)
        for index in 0...segments {
            let angle = Float(index) / Float(segments) * 2 * .pi
            let position = SIMD3<Float>(cos(angle) * radius, 0, sin(angle) * radius)
            rim.append(mesh.addVertex(position, normal: SIMD3<Float>(0, 1, 0)))
        }
        for index in 0..<segments {
            mesh.addTriangle(centre, rim[index + 1], rim[index])
        }
        return mesh
    }

    /// Local ball positions and bridge transforms for one oriented piece.
    struct PieceLayout {
        struct Bridge {
            let position: SIMD3<Float>
            /// `true` when the bridge runs along the board's x axis.
            let alongX: Bool
        }

        let ballOffsets: [SIMD3<Float>]
        let bridges: [Bridge]
        let cells: [GridCell]
    }

    /// Builds the local layout of a piece in its unrotated orientation; the
    /// pivot is the geometric centre of the bounding box.
    static func layout(for pieceID: PieceID) -> PieceLayout {
        let definition = PieceCatalog.definition(for: pieceID)
        let cells = PieceOrientation.orientedCells(for: definition, rotation: 0, isFlipped: false)
        let offsets = BoardGeometry.ballOffsets(for: cells)

        var bridges: [PieceLayout.Bridge] = []
        let cellSet = Set(cells)
        let centre = BoardGeometry.boundingBoxCentre(of: cells)
        for cell in cells {
            let right = GridCell(x: cell.x + 1, y: cell.y)
            if cellSet.contains(right) {
                let position = SIMD3<Float>(
                    (Float(cell.x) + 0.5 - centre.x) * BoardGeometry.cellSize,
                    0,
                    -(Float(cell.y) - centre.y) * BoardGeometry.cellSize
                )
                bridges.append(PieceLayout.Bridge(position: position, alongX: true))
            }
            let up = GridCell(x: cell.x, y: cell.y + 1)
            if cellSet.contains(up) {
                let position = SIMD3<Float>(
                    (Float(cell.x) - centre.x) * BoardGeometry.cellSize,
                    0,
                    -(Float(cell.y) + 0.5 - centre.y) * BoardGeometry.cellSize
                )
                bridges.append(PieceLayout.Bridge(position: position, alongX: false))
            }
        }
        return PieceLayout(ballOffsets: offsets, bridges: bridges, cells: cells)
    }
}
