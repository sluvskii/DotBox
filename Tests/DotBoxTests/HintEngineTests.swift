import XCTest

/// Hints: solvability checks, exact placements and conflict detection.
final class HintEngineTests: XCTestCase {

    func testHintSuggestsAValidPlacementForATrayPiece() {
        let level = LevelGenerator().generate(difficulty: .medium, seed: 8_191)
        let board = level.makeInitialBoard()
        let hint = HintEngine().hint(board: board, trayPieces: level.trayPieces)

        guard case let .place(placement) = hint else {
            return XCTFail("Expected a placement hint, got \(hint)")
        }
        XCTAssertTrue(level.trayPieces.contains(placement.pieceID))
        XCTAssertTrue(board.canPlace(placement), "A hint must be immediately playable")
    }

    func testFollowingHintsSolvesTheWholeLevel() {
        let engine = HintEngine()
        for difficulty in Difficulty.allCases {
            let level = LevelGenerator().generate(difficulty: difficulty, seed: 4_096 + UInt64(difficulty.rawValue))
            var game = PuzzleGame(level: level)
            var steps = 0
            while !game.isSolved && steps < 16 {
                steps += 1
                let hint = engine.hint(board: game.board, trayPieces: game.tray)
                guard case let .place(placement) = hint else {
                    return XCTFail("\(difficulty.title): expected placement hint, got \(hint)")
                }
                guard case .placed = game.place(placement) else {
                    return XCTFail("\(difficulty.title): hinted placement was rejected")
                }
            }
            XCTAssertTrue(game.isSolved, "\(difficulty.title): hints must lead to a solved board")
            XCTAssertTrue(game.tray.isEmpty)
        }
    }

    func testSolvedBoardReportsSolved() {
        let level = LevelGenerator().generate(difficulty: .easy, seed: 12_345)
        var board = level.makeInitialBoard()
        for pieceID in level.trayPieces {
            XCTAssertTrue(board.place(level.solutionPlacement(for: pieceID)!))
        }
        XCTAssertEqual(HintEngine().hint(board: board, trayPieces: []), .solved)
    }

    func testDeadEndHighlightsTheConflictingPlayerPiece() {
        // A level with nothing locked, so every piece is the player's.
        var rng = SeededGenerator(seed: 2_718)
        let solution = ExactCoverSolver().solveEmptyBoard(randomized: true, rng: &rng)!
        let level = GeneratedLevel(
            difficulty: .expert,
            seed: 2_718,
            solution: solution,
            lockedPlacements: [],
            trayPieces: PieceID.allCases
        )
        var game = PuzzleGame(level: level)

        // V3 rotated 180° in the corner strands cell (0,0): unsolvable.
        let blocker = PiecePlacement(pieceID: .v3, origin: GridCell(x: 0, y: 0), rotation: 2, isFlipped: false)
        guard case .placed = game.place(blocker) else { return XCTFail("Blocker should be placeable") }
        XCTAssertFalse(game.isSolvable())

        let hint = game.hint()
        guard case let .removeConflicting(ids) = hint else {
            return XCTFail("Expected a conflict hint, got \(hint)")
        }
        XCTAssertEqual(ids, [.v3])

        // Taking the piece back restores a solvable position.
        XCTAssertTrue(game.returnToTray(.v3))
        XCTAssertTrue(game.isSolvable())
    }

    func testLockedPiecesAreNeverReportedAsConflicts() {
        let level = LevelGenerator().generate(difficulty: .easy, seed: 909)
        var game = PuzzleGame(level: level)

        // Put a tray piece in the first spot that is legal but not the solution.
        var placed = false
        outer: for pieceID in game.tray {
            let definition = PieceCatalog.definition(for: pieceID)
            for shape in PieceOrientation.uniqueOrientations(for: definition) {
                guard shape.width <= BoardState.width, shape.height <= BoardState.height else { continue }
                for x in 0...(BoardState.width - shape.width) {
                    for y in 0...(BoardState.height - shape.height) {
                        let candidate = PiecePlacement(
                            pieceID: pieceID,
                            origin: GridCell(x: x, y: y),
                            rotation: shape.rotation,
                            isFlipped: shape.isFlipped
                        )
                        guard candidate != level.solutionPlacement(for: pieceID),
                              game.board.canPlace(candidate) else { continue }
                        if case .placed = game.place(candidate) {
                            placed = true
                            break outer
                        }
                    }
                }
            }
        }
        XCTAssertTrue(placed, "A non-solution placement should exist on an easy level")

        if case let .removeConflicting(ids) = game.hint() {
            for id in ids {
                XCTAssertFalse(game.board.isLocked(id), "Locked pieces must never be blamed")
            }
        }
    }

    func testSolutionExtendsTheCurrentBoard() {
        let level = LevelGenerator().generate(difficulty: .hard, seed: 606)
        let board = level.makeInitialBoard()
        guard let solution = HintEngine().solution(board: board, trayPieces: level.trayPieces) else {
            return XCTFail("Level must be solvable")
        }
        XCTAssertEqual(solution.count, 12)
        var covered: Set<GridCell> = []
        for placement in solution {
            for cell in placement.cells {
                XCTAssertTrue(covered.insert(cell).inserted)
            }
        }
        XCTAssertEqual(covered.count, 55)
        for locked in level.lockedPlacements {
            XCTAssertTrue(solution.contains(locked))
        }
    }
}
