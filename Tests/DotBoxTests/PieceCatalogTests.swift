import XCTest

/// Board/piece invariants: exactly 55 cells split across 12 connected pieces.
final class PieceCatalogTests: XCTestCase {

    func testBoardIsFiveByEleven() {
        XCTAssertEqual(PieceCatalog.boardWidth, 5)
        XCTAssertEqual(PieceCatalog.boardHeight, 11)
        XCTAssertEqual(PieceCatalog.boardWidth * PieceCatalog.boardHeight, 55)
        XCTAssertEqual(PieceCatalog.totalCells, 55)
    }

    func testTwelvePiecesSumToFiftyFiveCells() {
        XCTAssertEqual(PieceCatalog.all.count, 12)
        XCTAssertEqual(PieceID.allCases.count, 12)
        XCTAssertEqual(PieceCatalog.totalCellCount, 55)
    }

    func testCatalogOrderMatchesPieceIdentifiers() {
        for (index, definition) in PieceCatalog.all.enumerated() {
            XCTAssertEqual(definition.id.rawValue, index, "Catalog must stay ordered by PieceID")
            XCTAssertEqual(PieceCatalog.definition(for: definition.id).id, definition.id)
        }
    }

    func testExpectedCellCountsPerPiece() {
        let expected: [PieceID: Int] = [
            .v3: 3, .i4: 4, .o4: 4, .l4: 4,
            .l5: 5, .p5: 5, .n5: 5, .u5: 5,
            .v5: 5, .w5: 5, .y5: 5, .x5: 5,
        ]
        for definition in PieceCatalog.all {
            XCTAssertEqual(definition.cellCount, expected[definition.id], "\(definition.id.displayName) cell count")
        }
    }

    func testPieceCellsAreUniqueNonNegativeAndConnected() {
        for definition in PieceCatalog.all {
            let unique = Set(definition.baseCells)
            XCTAssertEqual(unique.count, definition.baseCells.count, "\(definition.id.displayName) has duplicate cells")
            for cell in definition.baseCells {
                XCTAssertGreaterThanOrEqual(cell.x, 0)
                XCTAssertGreaterThanOrEqual(cell.y, 0)
            }
            XCTAssertTrue(Self.isConnected(unique), "\(definition.id.displayName) must be orthogonally connected")
        }
    }

    func testPieceFitsInsideBoardInSomeOrientation() {
        for definition in PieceCatalog.all {
            let fits = PieceOrientation.uniqueOrientations(for: definition).contains {
                $0.width <= PieceCatalog.boardWidth && $0.height <= PieceCatalog.boardHeight
            }
            XCTAssertTrue(fits, "\(definition.id.displayName) must fit the 5×11 board")
        }
    }

    func testColorsAreParsedFromHex() {
        let i4 = PieceCatalog.definition(for: .i4)
        XCTAssertEqual(i4.colorHex, "#7C4DFF")
        XCTAssertEqual(i4.red, Double(0x7C) / 255.0, accuracy: 0.0001)
        XCTAssertEqual(i4.green, Double(0x4D) / 255.0, accuracy: 0.0001)
        XCTAssertEqual(i4.blue, Double(0xFF) / 255.0, accuracy: 0.0001)

        for definition in PieceCatalog.all {
            XCTAssertEqual(definition.colorHex.count, 7, "\(definition.id.displayName) colour must be #RRGGBB")
            XCTAssertTrue((0...1).contains(definition.red))
            XCTAssertTrue((0...1).contains(definition.green))
            XCTAssertTrue((0...1).contains(definition.blue))
        }
        let hexes = Set(PieceCatalog.all.map(\.colorHex))
        XCTAssertEqual(hexes.count, 12, "Every piece needs a distinct colour")
    }

    // MARK: - Helpers

    static func isConnected(_ cells: Set<GridCell>) -> Bool {
        guard let start = cells.first else { return false }
        var visited: Set<GridCell> = [start]
        var stack: [GridCell] = [start]
        while let cell = stack.popLast() {
            let neighbours = [
                GridCell(x: cell.x + 1, y: cell.y),
                GridCell(x: cell.x - 1, y: cell.y),
                GridCell(x: cell.x, y: cell.y + 1),
                GridCell(x: cell.x, y: cell.y - 1),
            ]
            for neighbour in neighbours where cells.contains(neighbour) && !visited.contains(neighbour) {
                visited.insert(neighbour)
                stack.append(neighbour)
            }
        }
        return visited.count == cells.count
    }
}
