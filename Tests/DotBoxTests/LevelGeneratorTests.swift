import XCTest

/// Random level generation for every difficulty.
final class LevelGeneratorTests: XCTestCase {

    func testEveryDifficultyProducesAConsistentLevel() {
        let generator = LevelGenerator()
        for difficulty in Difficulty.allCases {
            for seed in UInt64(1)...UInt64(6) {
                let level = generator.generate(difficulty: difficulty, seed: seed &* 31 &+ UInt64(difficulty.rawValue))

                XCTAssertEqual(level.solution.count, 12)
                XCTAssertTrue(
                    difficulty.removedPieceRange.contains(level.trayPieces.count),
                    "\(difficulty.title): tray holds \(level.trayPieces.count) pieces, expected \(difficulty.removedPieceRange)"
                )
                XCTAssertEqual(level.lockedPlacements.count + level.trayPieces.count, 12)
                XCTAssertTrue(Set(level.trayPieces).isDisjoint(with: level.lockedPieceIDs))

                let board = level.makeInitialBoard()
                let trayCells = level.trayPieces.reduce(0) { $0 + PieceCatalog.definition(for: $1).cellCount }
                XCTAssertEqual(board.filledCellCount, 55 - trayCells)
                XCTAssertFalse(board.isSolved)

                for id in level.lockedPieceIDs {
                    XCTAssertTrue(board.isLocked(id))
                    XCTAssertNotNil(board.placement(for: id))
                }
            }
        }
    }

    func testDifficultyRangesMatchSpecification() {
        XCTAssertEqual(Difficulty.easy.removedPieceRange, 3...4)
        XCTAssertEqual(Difficulty.medium.removedPieceRange, 5...6)
        XCTAssertEqual(Difficulty.hard.removedPieceRange, 7...8)
        XCTAssertEqual(Difficulty.expert.removedPieceRange, 9...10)
        XCTAssertEqual(Difficulty.allCases.map(\.title), ["Разминка", "Классика", "Мастер", "Гений"])
    }

    func testGeneratedLevelsAreAlwaysSolvable() {
        let generator = LevelGenerator()
        let hints = HintEngine()
        for difficulty in Difficulty.allCases {
            for seed in UInt64(100)...UInt64(105) {
                let level = generator.generate(difficulty: difficulty, seed: seed)
                XCTAssertTrue(
                    hints.isSolvable(board: level.makeInitialBoard(), trayPieces: level.trayPieces),
                    "\(difficulty.title) level with seed \(seed) must be solvable"
                )
            }
        }
    }

    func testSolutionCompletesTheStartingBoard() {
        let level = LevelGenerator().generate(difficulty: .expert, seed: 777)
        var board = level.makeInitialBoard()
        for pieceID in level.trayPieces {
            guard let placement = level.solutionPlacement(for: pieceID) else {
                return XCTFail("Solution must contain \(pieceID.displayName)")
            }
            XCTAssertTrue(board.place(placement), "\(pieceID.displayName) should fit its solution slot")
        }
        XCTAssertTrue(board.isSolved)
        XCTAssertEqual(board.filledCellCount, 55)
    }

    func testSameSeedProducesIdenticalLevel() {
        let generator = LevelGenerator()
        let a = generator.generate(difficulty: .hard, seed: 20_260_112)
        let b = generator.generate(difficulty: .hard, seed: 20_260_112)
        XCTAssertEqual(a, b)

        let c = generator.generate(difficulty: .hard, seed: 20_260_113)
        XCTAssertNotEqual(a.solution, c.solution)
    }

    func testTrayIsOrderedByDescendingSize() {
        let level = LevelGenerator().generate(difficulty: .expert, seed: 31337)
        let sizes = level.trayPieces.map { PieceCatalog.definition(for: $0).cellCount }
        XCTAssertEqual(sizes, sizes.sorted(by: >))
    }

    func testGenerationStaysUnderFifteenMilliseconds() {
        let generator = LevelGenerator()
        _ = generator.generate(difficulty: .medium, seed: 1) // warm the placement tables

        var samples: [TimeInterval] = []
        for seed in UInt64(1)...UInt64(9) {
            let start = Date()
            _ = generator.generate(difficulty: .expert, seed: seed &* 2_654_435_761)
            samples.append(Date().timeIntervalSince(start))
        }
        samples.sort()
        let median = samples[samples.count / 2]
        print("Median level generation: \(String(format: "%.2f", median * 1000)) ms")
        XCTAssertLessThan(median, 0.015, "Level generation must stay inside the 15 ms budget")
    }

    func testAsynchronousGenerationReturnsTheSameLevel() async {
        let generator = LevelGenerator()
        let direct = generator.generate(difficulty: .medium, seed: 555)
        let detached = await generator.generateAsync(difficulty: .medium, seed: 555)
        XCTAssertEqual(direct, detached)
    }
}
