import Combine
import Foundation
import SwiftUI
import simd

/// Orchestrates the pure-Swift engine, the RealityKit scene, sound and haptics
/// and exposes exactly what the SwiftUI layer needs.
@MainActor
final class GameViewModel: ObservableObject {

    // MARK: - Published state

    @Published private(set) var game: PuzzleGame
    @Published private(set) var difficulty: Difficulty
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var isGenerating = false
    @Published private(set) var activePieceID: PieceID?
    @Published private(set) var activeRotation: Int = 0
    @Published private(set) var activeIsFlipped: Bool = false
    @Published private(set) var hintPieceID: PieceID?
    @Published private(set) var statusMessage: String?
    @Published var showVictory = false
    @Published var showSettings = false

    @Published var themeKind: GameTheme.Kind {
        didSet {
            UserDefaults.standard.set(themeKind.rawValue, forKey: Keys.theme)
            scene.apply(theme: theme)
        }
    }
    @Published var soundEnabled: Bool {
        didSet {
            UserDefaults.standard.set(soundEnabled, forKey: Keys.sound)
            sound.isEnabled = soundEnabled && !isUITesting
        }
    }
    @Published var hapticsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(hapticsEnabled, forKey: Keys.haptics)
            haptics.isEnabled = hapticsEnabled
        }
    }

    // MARK: - Collaborators

    let scene = PuzzleSceneController()
    private let sound = SoundEngine()
    private let haptics = HapticsEngine()
    private let motion = MotionParallax()
    private let generator = LevelGenerator()

    private var timer: AnyCancellable?
    private var statusTask: Task<Void, Never>?
    private var victoryTask: Task<Void, Never>?
    private var dragOrigin: DragOrigin?
    private var lastGhostOrigin: GridCell?
    private var lastGhostValid = false
    private var hasStarted = false

    private enum DragOrigin {
        case dock
        case board(previous: PiecePlacement)
    }

    private enum Keys {
        static let theme = "dotbox.theme"
        static let sound = "dotbox.sound"
        static let haptics = "dotbox.haptics"
        static let difficulty = "dotbox.difficulty"
    }

    let isUITesting = ProcessInfo.processInfo.arguments.contains("-UITestMode")

    // MARK: - Init

    init() {
        let defaults = UserDefaults.standard
        let storedDifficulty = Difficulty(rawValue: defaults.integer(forKey: Keys.difficulty)) ?? .medium
        difficulty = storedDifficulty
        themeKind = GameTheme.Kind(rawValue: defaults.string(forKey: Keys.theme) ?? "") ?? .graphiteStudio
        soundEnabled = defaults.object(forKey: Keys.sound) as? Bool ?? true
        hapticsEnabled = defaults.object(forKey: Keys.haptics) as? Bool ?? true

        let isUITest = ProcessInfo.processInfo.arguments.contains("-UITestMode")
        let seed: UInt64 = isUITest ? 20_261_208 : RandomSeed.make()
        game = PuzzleGame(level: LevelGenerator().generate(difficulty: storedDifficulty, seed: seed))

        sound.isEnabled = soundEnabled && !isUITest
        haptics.isEnabled = hapticsEnabled
        scene.onSnapLanded = { [weak self] _ in
            self?.refreshScene()
        }
    }

    // MARK: - Derived state

    var theme: GameTheme { GameTheme.theme(for: themeKind) }
    var tray: [PieceID] { game.tray }
    var canUndo: Bool { game.canUndo }
    var moveCount: Int { game.moveCount }
    var isSolved: Bool { game.isSolved }

    var elapsedText: String {
        let total = Int(elapsed)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    // MARK: - Lifecycle

    func start(viewSize: CGSize) {
        scene.updateViewport(size: viewSize)
        guard !hasStarted else { return }
        hasStarted = true

        Task { @MainActor in
            await scene.prepare(theme: theme)
            scene.updateViewport(size: viewSize)
            refreshScene()
        }

        if sound.isEnabled { sound.prepare() }
        if haptics.isEnabled { haptics.prepare() }
        startTimer()
        motion.start { [weak self] pitch, yaw in
            self?.scene.setParallax(pitch: pitch, yaw: yaw)
        }
    }

    func stop() {
        timer?.cancel()
        timer = nil
        motion.stop()
        sound.stop()
        haptics.stop()
    }

    private func startTimer() {
        timer?.cancel()
        timer = Timer.publish(every: 0.1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self, !self.isSolved else { return }
                self.elapsed += 0.1
            }
    }

    // MARK: - Level flow

    func newGame(difficulty: Difficulty? = nil) {
        let target = difficulty ?? self.difficulty
        self.difficulty = target
        UserDefaults.standard.set(target.rawValue, forKey: Keys.difficulty)

        isGenerating = true
        showVictory = false
        scene.clearVictory()
        scene.dismissActive()
        clearActiveState()

        let seed: UInt64 = isUITesting ? 20_261_208 &+ UInt64(target.rawValue) : RandomSeed.make()
        Task { @MainActor in
            let level = await generator.generateAsync(difficulty: target, seed: seed)
            game = PuzzleGame(level: level)
            elapsed = 0
            isGenerating = false
            refreshScene()
            announce("Новый уровень · \(target.title)")
        }
    }

    func restartLevel() {
        game.restart()
        elapsed = 0
        showVictory = false
        scene.clearVictory()
        clearActiveState()
        refreshScene()
    }

    func undo() {
        guard game.canUndo else { return }
        scene.dismissActive()
        clearActiveState()
        _ = game.undo()
        refreshScene()
        haptics.play(.rotate)
        sound.play(.rotate)
    }

    func requestHint() {
        switch game.hint() {
        case .solved:
            announce("Готово!")
        case let .place(placement):
            scene.highlightHint(placement: placement)
            hintPieceID = placement.pieceID
            haptics.play(.hover)
            sound.play(.hoverTick)
            announce("Подсказка: \(PieceCatalog.definition(for: placement.pieceID).displayName)")
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 2_400_000_000)
                if self.hintPieceID == placement.pieceID { self.hintPieceID = nil }
            }
        case let .removeConflicting(ids):
            for id in ids { scene.shakePiece(id) }
            haptics.play(.error)
            sound.play(.invalid)
            let names = ids.map { PieceCatalog.definition(for: $0).displayName }.joined(separator: ", ")
            announce("Мешает: \(names)")
        case .none:
            announce("Нет решения — начни заново")
        }
    }

    // MARK: - Dock interaction

    /// Tap on a dock card: the piece appears floating over the board centre.
    func spawnFromDock(_ pieceID: PieceID) {
        guard game.tray.contains(pieceID) else { return }
        scene.dismissActive()
        activePieceID = pieceID
        activeRotation = 0
        activeIsFlipped = false
        dragOrigin = .dock
        let centre = BoardGeometry.position(
            boardX: Float(BoardGeometry.columns - 1) * 0.5,
            boardY: Float(BoardGeometry.rows - 1) * 0.5,
            height: BoardGeometry.floatHeight
        )
        scene.beginActive(
            pieceID: pieceID,
            rotation: 0,
            isFlipped: false,
            at: centre,
            from: centre + SIMD3<Float>(0, BoardGeometry.cellSize * 1.4, BoardGeometry.cellSize * 2.2)
        )
        updateGhost(for: centre)
        haptics.play(.rotate)
        sound.play(.rotate)
    }

    /// Direct drag from a dock card onto the board.
    func dragFromDock(_ pieceID: PieceID, at location: CGPoint) {
        if activePieceID != pieceID {
            guard game.tray.contains(pieceID) else { return }
            scene.dismissActive()
            activePieceID = pieceID
            activeRotation = 0
            activeIsFlipped = false
            dragOrigin = .dock
            let target = handPosition(for: location)
            scene.beginActive(
                pieceID: pieceID,
                rotation: 0,
                isFlipped: false,
                at: target,
                from: target + SIMD3<Float>(0, -BoardGeometry.cellSize * 1.2, BoardGeometry.cellSize * 1.6)
            )
            haptics.play(.hover)
        }
        moveActive(to: location)
    }

    // MARK: - Board interaction

    /// Drag on the 3D board: either continues the active piece or lifts a
    /// placed one out of its wells.
    func boardDragChanged(at location: CGPoint, isFirstEvent: Bool) {
        if isFirstEvent, activePieceID == nil {
            liftPiece(at: location)
        }
        guard activePieceID != nil else { return }
        moveActive(to: location)
    }

    func boardDragEnded(at location: CGPoint) {
        guard activePieceID != nil else { return }
        moveActive(to: location)
        dropActive()
    }

    /// Single tap: rotate the floating piece, pick one up, or place it.
    func boardTapped(at location: CGPoint) {
        guard activePieceID != nil else {
            liftPiece(at: location)
            return
        }
        if isTapOnActivePiece(location) {
            rotateActive()
        } else {
            // Tapping an empty spot sends the piece there and seats it if it fits.
            moveActive(to: location)
            dropActive()
        }
    }

    /// Double tap flips the floating piece in 3D.
    func boardDoubleTapped(at location: CGPoint) {
        guard activePieceID != nil else { return }
        flipActive()
    }

    private func isTapOnActivePiece(_ location: CGPoint) -> Bool {
        guard let screen = scene.activePieceScreenPosition else { return false }
        let dx = Float(location.x - screen.x)
        let dy = Float(location.y - screen.y)
        // Roughly two cells on screen.
        return sqrt(dx * dx + dy * dy) < 110
    }

    private func liftPiece(at location: CGPoint) {
        guard let cell = scene.cell(at: location),
              BoardState.isInside(cell),
              let pieceID = game.board.pieceID(at: cell),
              !game.board.isLocked(pieceID),
              let placement = game.board.placement(for: pieceID) else { return }

        guard game.liftFromBoard(pieceID) != nil else { return }
        dragOrigin = .board(previous: placement)
        activePieceID = pieceID
        activeRotation = placement.rotation
        activeIsFlipped = placement.isFlipped

        let start = BoardGeometry.pivotPosition(for: placement, height: BoardGeometry.seatHeight)
        let target = handPosition(for: location)
        scene.beginActive(
            pieceID: pieceID,
            rotation: placement.rotation,
            isFlipped: placement.isFlipped,
            at: target,
            from: start
        )
        updateGhost(for: target)
        refreshScene(keepActive: true)
        haptics.play(.hover)
        sound.play(.hoverTick)
    }

    private func moveActive(to location: CGPoint) {
        guard activePieceID != nil else { return }
        let target = handPosition(for: location)
        scene.moveActive(to: target)
        updateGhost(for: target)
    }

    /// World position of the piece pivot for a touch point: on the hand plane
    /// and lifted 0.75 cells "above" the finger so nothing is hidden.
    private func handPosition(for location: CGPoint) -> SIMD3<Float> {
        let hit = scene.worldPoint(at: location, planeHeight: BoardGeometry.floatHeight)
            ?? SIMD3<Float>(0, BoardGeometry.floatHeight, 0)
        return SIMD3<Float>(
            hit.x,
            BoardGeometry.floatHeight,
            hit.z - BoardGeometry.fingerLift
        )
    }

    private func currentPlacement(for position: SIMD3<Float>) -> PiecePlacement? {
        guard let pieceID = activePieceID else { return nil }
        return BoardGeometry.placement(
            for: pieceID,
            rotation: activeRotation,
            isFlipped: activeIsFlipped,
            pivotAt: position
        )
    }

    private func updateGhost(for position: SIMD3<Float>) {
        guard let placement = currentPlacement(for: position) else { return }
        let cells = placement.cells
        let inside = cells.allSatisfy { BoardState.isInside($0) }
        let valid = inside && game.validity(for: placement) == nil
        scene.showGhost(cells: cells, valid: valid)

        if placement.origin != lastGhostOrigin || valid != lastGhostValid {
            if lastGhostOrigin != nil {
                haptics.play(.hover)
                sound.play(.hoverTick)
            }
            lastGhostOrigin = placement.origin
            lastGhostValid = valid
        }
    }

    // MARK: - Active piece actions

    func rotateActive() {
        guard activePieceID != nil else { return }
        activeRotation = (activeRotation + 1) % 4
        scene.rotateActive(to: activeRotation)
        refreshGhostForCurrentTarget()
        haptics.play(.rotate)
        sound.play(.rotate)
    }

    func flipActive() {
        guard activePieceID != nil else { return }
        activeIsFlipped.toggle()
        scene.flipActive(to: activeIsFlipped)
        refreshGhostForCurrentTarget()
        haptics.play(.flip)
        sound.play(.flip)
    }

    func returnActiveToTray() {
        guard activePieceID != nil else { return }
        scene.dismissActive()
        clearActiveState()
        refreshScene()
        haptics.play(.hover)
        sound.play(.hoverTick)
    }

    private func refreshGhostForCurrentTarget() {
        guard let position = scene.activePieceWorldPosition else { return }
        updateGhost(for: position)
    }

    /// Drops the floating piece: snap into the wells or bounce back.
    private func dropActive() {
        guard let pieceID = activePieceID,
              let position = scene.activePieceWorldPosition,
              let placement = currentPlacement(for: position) else { return }

        let inside = placement.cells.allSatisfy { BoardState.isInside($0) }
        if inside, game.validity(for: placement) == nil {
            let comboIndex = game.comboIndex
            switch game.place(placement) {
            case .placed:
                scene.snapActive(to: placement)
                sound.play(.snap(comboIndex: comboIndex))
                haptics.play(.snap)
                clearActiveState()
                refreshScene(keepActive: true)
                checkVictory()
                return
            default:
                break
            }
        }

        // Illegal drop: double thunk and return.
        switch dragOrigin {
        case let .board(previous):
            _ = game.undo()
            scene.rejectActive(returnTo: previous)
        default:
            scene.rejectActive(returnTo: nil)
        }
        sound.play(.invalid)
        haptics.play(.error)
        clearActiveState()
        refreshScene()
    }

    private func clearActiveState() {
        activePieceID = nil
        activeRotation = 0
        activeIsFlipped = false
        dragOrigin = nil
        lastGhostOrigin = nil
        lastGhostValid = false
        scene.hideGhost()
    }

    private func checkVictory() {
        guard game.isSolved else { return }
        scene.playVictory()
        sound.play(.win)
        haptics.play(.victory)
        victoryTask?.cancel()
        victoryTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                self.showVictory = true
            }
        }
    }

    private func refreshScene(keepActive: Bool = false) {
        scene.sync(board: game.board)
        if !keepActive, activePieceID == nil {
            scene.hideGhost()
        }
    }

    private func announce(_ message: String) {
        statusMessage = message
        statusTask?.cancel()
        statusTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            if self.statusMessage == message { self.statusMessage = nil }
        }
    }
}
