import XCTest

/// Rotation (0...3) × mirror produces exactly the expected unique orientations.
final class PieceOrientationTests: XCTestCase {

    func testUniqueOrientationCounts() {
        let expected: [PieceID: Int] = [
            .v3: 4, .i4: 2, .o4: 1, .l4: 8,
            .l5: 8, .p5: 8, .n5: 8, .u5: 4,
            .v5: 4, .w5: 4, .y5: 8, .x5: 1,
        ]
        for definition in PieceCatalog.all {
            let count = PieceOrientation.uniqueOrientations(for: definition).count
            XCTAssertEqual(count, expected[definition.id], "\(definition.id.displayName) unique orientations")
        }
    }

    func testAllEightTransformsKeepCellCountAndNormalization() {
        for definition in PieceCatalog.all {
            for flipped in [false, true] {
                for rotation in 0..<4 {
                    let cells = PieceOrientation.orientedCells(for: definition, rotation: rotation, isFlipped: flipped)
                    XCTAssertEqual(cells.count, definition.cellCount)
                    XCTAssertEqual(Set(cells).count, cells.count)
                    XCTAssertEqual(cells.map(\.x).min(), 0, "\(definition.id.displayName) must be normalized in x")
                    XCTAssertEqual(cells.map(\.y).min(), 0, "\(definition.id.displayName) must be normalized in y")
                    XCTAssertTrue(PieceCatalogTests.isConnected(Set(cells)), "Transform must preserve connectivity")
                }
            }
        }
    }

    func testRotationIsCyclicAndFlipIsInvolutive() {
        for definition in PieceCatalog.all {
            let base = PieceOrientation.orientedCells(for: definition, rotation: 0, isFlipped: false)
            XCTAssertEqual(PieceOrientation.orientedCells(for: definition, rotation: 4, isFlipped: false), base)
            XCTAssertEqual(PieceOrientation.orientedCells(for: definition, rotation: -4, isFlipped: false), base)

            let flippedTwice = PieceOrientation.orientedCells(
                for: PieceDefinition(
                    id: definition.id,
                    baseCells: PieceOrientation.orientedCells(for: definition, rotation: 0, isFlipped: true),
                    colorHex: definition.colorHex
                ),
                rotation: 0,
                isFlipped: true
            )
            XCTAssertEqual(flippedTwice, base, "Mirroring twice returns the original shape")
        }
    }

    func testRotationBySingleStepMatchesManualMath() {
        // L4 = [(0,0),(1,0),(2,0),(0,1)], one CCW step maps (x, y) -> (-y, x).
        let l4 = PieceCatalog.definition(for: .l4)
        let rotated = PieceOrientation.orientedCells(for: l4, rotation: 1, isFlipped: false)
        let manual = PieceOrientation.normalize(l4.baseCells.map { GridCell(x: -$0.y, y: $0.x) })
        XCTAssertEqual(rotated, manual)
    }

    func testBoundingBoxSizesAreConsistent() {
        for definition in PieceCatalog.all {
            for shape in PieceOrientation.uniqueOrientations(for: definition) {
                let size = PieceOrientation.boundingBoxSize(cells: shape.cells)
                XCTAssertEqual(size.width, shape.width)
                XCTAssertEqual(size.height, shape.height)
                XCTAssertGreaterThan(shape.width, 0)
                XCTAssertGreaterThan(shape.height, 0)
            }
        }
    }

    func testSymmetricPiecesCollapseToOneOrientation() {
        for id in [PieceID.o4, PieceID.x5] {
            let shapes = PieceOrientation.uniqueOrientations(for: PieceCatalog.definition(for: id))
            XCTAssertEqual(shapes.count, 1)
            XCTAssertEqual(shapes[0].rotation, 0)
            XCTAssertFalse(shapes[0].isFlipped)
        }
    }

    func testPlacementTranslatesCellsToBoardCoordinates() {
        let placement = PiecePlacement(pieceID: .i4, origin: GridCell(x: 1, y: 2), rotation: 0, isFlipped: false)
        XCTAssertEqual(
            Set(placement.cells),
            Set([GridCell(x: 1, y: 2), GridCell(x: 2, y: 2), GridCell(x: 3, y: 2), GridCell(x: 4, y: 2)])
        )
        XCTAssertEqual(placement.width, 4)
        XCTAssertEqual(placement.height, 1)

        let vertical = PiecePlacement(pieceID: .i4, origin: GridCell(x: 0, y: 0), rotation: 1, isFlipped: false)
        XCTAssertEqual(vertical.width, 1)
        XCTAssertEqual(vertical.height, 4)
    }

    func testPlacementNormalizesNegativeRotation() {
        let a = PiecePlacement(pieceID: .l5, origin: GridCell(x: 0, y: 0), rotation: -1, isFlipped: false)
        let b = PiecePlacement(pieceID: .l5, origin: GridCell(x: 0, y: 0), rotation: 3, isFlipped: false)
        XCTAssertEqual(a.rotation, 3)
        XCTAssertEqual(Set(a.cells), Set(b.cells))
    }
}
