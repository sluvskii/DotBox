import XCTest

/// Algorithm X (MRV) correctness and speed.
final class ExactCoverSolverTests: XCTestCase {

    func testPlacementTableMatchesExpectedCounts() {
        var byPiece: [PieceID: Set<[GridCell]>] = [:]
        for cell in 0..<ExactCoverSolver.cellCount {
            for option in ExactCoverSolver.placementsByCell[cell] {
                byPiece[option.pieceID, default: []].insert(option.cells.sorted { ($0.y, $0.x) < ($1.y, $1.x) })
            }
        }
        let expected: [PieceID: Int] = [
            .v3: 160, .i4: 62, .o4: 40, .l4: 264,
            .l5: 208, .p5: 264, .n5: 208, .u5: 132,
            .v5: 108, .w5: 108, .y5: 208, .x5: 27,
        ]
        for (id, count) in expected {
            XCTAssertEqual(byPiece[id]?.count, count, "\(id.displayName) legal placements")
        }
        XCTAssertEqual(byPiece.values.reduce(0) { $0 + $1.count }, 1789)
    }

    func testEveryPlacementStaysInsideTheBoard() {
        for cell in 0..<ExactCoverSolver.cellCount {
            for option in ExactCoverSolver.placementsByCell[cell] {
                for boardCell in option.cells {
                    XCTAssertTrue(BoardState.isInside(boardCell))
                }
                XCTAssertEqual(option.cellsMask.nonzeroBitCount, option.cells.count)
            }
        }
    }

    func testSolvesTheEmptyBoardCompletely() {
        var rng = SeededGenerator(seed: 2024)
        let solver = ExactCoverSolver()
        let solution = solver.solveEmptyBoard(randomized: true, rng: &rng)
        XCTAssertNotNil(solution)
        guard let solution else { return }
        assertFullTiling(solution)
    }

    func testRandomizedSolutionsVaryBySeed() {
        let solver = ExactCoverSolver()
        var signatures: Set<String> = []
        for seed in UInt64(1)...UInt64(12) {
            var rng = SeededGenerator(seed: seed &* 7919)
            guard let solution = solver.solveEmptyBoard(randomized: true, rng: &rng) else {
                return XCTFail("Seed \(seed) produced no tiling")
            }
            assertFullTiling(solution)
            signatures.insert(signature(of: solution))
        }
        XCTAssertGreaterThan(signatures.count, 6, "Randomised search must produce varied layouts")
    }

    func testDeterministicForTheSameSeed() {
        let solver = ExactCoverSolver()
        var first = SeededGenerator(seed: 99)
        var second = SeededGenerator(seed: 99)
        let a = solver.solveEmptyBoard(randomized: true, rng: &first)
        let b = solver.solveEmptyBoard(randomized: true, rng: &second)
        XCTAssertEqual(a.map(signature(of:)), b.map(signature(of:)))
    }

    func testSolvesFromPartialState() {
        let solver = ExactCoverSolver()
        var rng = SeededGenerator(seed: 4242)
        guard let full = solver.solveEmptyBoard(randomized: true, rng: &rng) else {
            return XCTFail("No base tiling")
        }
        let fixed = Array(full.prefix(7))
        let remaining = full.dropFirst(7).map(\.pieceID)
        var solveRNG = SeededGenerator(seed: 7)
        let completed = solver.solveFromState(fixed: fixed, remainingPieces: Array(remaining), randomized: false, rng: &solveRNG)
        XCTAssertNotNil(completed)
        guard let completed else { return }
        assertFullTiling(completed)
        for placement in fixed {
            XCTAssertTrue(completed.contains(placement), "Fixed placements must be preserved")
        }
    }

    func testDetectsUnsolvableState() {
        // V3 rotated 180° at the origin covers (0,1), (1,0) and (1,1),
        // stranding the single corner cell (0,0).
        let blocker = PiecePlacement(pieceID: .v3, origin: GridCell(x: 0, y: 0), rotation: 2, isFlipped: false)
        XCTAssertEqual(blocker.occupiedCells, Set([GridCell(x: 0, y: 1), GridCell(x: 1, y: 0), GridCell(x: 1, y: 1)]))

        let remaining = PieceID.allCases.filter { $0 != .v3 }
        var rng = SeededGenerator(seed: 1)
        let solver = ExactCoverSolver()
        XCTAssertNil(solver.solveFromState(fixed: [blocker], remainingPieces: remaining, randomized: false, rng: &rng))
    }

    func testRejectsOverlappingFixedPlacements() {
        let a = PiecePlacement(pieceID: .i4, origin: GridCell(x: 0, y: 0), rotation: 0, isFlipped: false)
        let b = PiecePlacement(pieceID: .l4, origin: GridCell(x: 0, y: 0), rotation: 0, isFlipped: false)
        var rng = SeededGenerator(seed: 5)
        let solver = ExactCoverSolver()
        let remaining = PieceID.allCases.filter { $0 != .i4 && $0 != .l4 }
        XCTAssertNil(solver.solveFromState(fixed: [a, b], remainingPieces: remaining, randomized: false, rng: &rng))
    }

    /// The generator budget from the spec: a full random tiling in under 15 ms.
    func testSolveSpeedIsUnderFifteenMilliseconds() {
        let solver = ExactCoverSolver()
        var warmup = SeededGenerator(seed: 1)
        _ = solver.solveEmptyBoard(randomized: true, rng: &warmup)

        var samples: [TimeInterval] = []
        for seed in UInt64(1)...UInt64(9) {
            var rng = SeededGenerator(seed: seed &* 104_729)
            let start = Date()
            let solution = solver.solveEmptyBoard(randomized: true, rng: &rng)
            samples.append(Date().timeIntervalSince(start))
            XCTAssertNotNil(solution)
        }
        samples.sort()
        let median = samples[samples.count / 2]
        print("Median solve time: \(String(format: "%.2f", median * 1000)) ms (worst \(String(format: "%.2f", samples.last! * 1000)) ms)")
        XCTAssertLessThan(median, 0.015, "Median full-board solve must stay under 15 ms")
    }

    // MARK: - Helpers

    private func assertFullTiling(_ solution: [PiecePlacement], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(solution.count, 12, file: file, line: line)
        XCTAssertEqual(Set(solution.map(\.pieceID)).count, 12, file: file, line: line)
        var covered: Set<GridCell> = []
        for placement in solution {
            for cell in placement.cells {
                XCTAssertTrue(BoardState.isInside(cell), "Cell \(cell) outside board", file: file, line: line)
                XCTAssertTrue(covered.insert(cell).inserted, "Cell \(cell) covered twice", file: file, line: line)
            }
        }
        XCTAssertEqual(covered.count, 55, file: file, line: line)
    }

    private func signature(of solution: [PiecePlacement]) -> String {
        solution
            .sorted { $0.pieceID.rawValue < $1.pieceID.rawValue }
            .map { "\($0.pieceID.displayName)@\($0.origin.x),\($0.origin.y)r\($0.rotation)\($0.isFlipped ? "F" : "")" }
            .joined(separator: "|")
    }
}
