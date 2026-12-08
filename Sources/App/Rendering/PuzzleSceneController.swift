import Combine
import Foundation
import RealityKit
import simd
import UIKit

/// Owns the RealityKit scene: procedural board, piece entities, studio light
/// rig, the physics of the piece in hand and all cosmetic animations.
@MainActor
final class PuzzleSceneController {

    // MARK: - Entity graph

    let root = Entity()
    private let boardEntity = ModelEntity()
    private let piecesRoot = Entity()
    private let ghostRoot = Entity()
    private let markersRoot = Entity()
    private let sparksRoot = Entity()
    private let cameraEntity = Entity()
    private let keyLight = Entity()
    private let fillLight = Entity()
    private let rimLight = Entity()

    private var pieceEntities: [PieceID: PieceVisual] = [:]
    private var ghostDiscs: [ModelEntity] = []
    private var markers: [ModelEntity] = []
    private var sparks: [Spark] = []
    private var updateSubscription: EventSubscription?

    // MARK: - Shared resources

    private var sphereMesh: MeshResource?
    private var bridgeMesh: MeshResource?
    private var markerMesh: MeshResource?
    private var discMesh: MeshResource?
    private var sparkMesh: MeshResource?

    // MARK: - State

    private(set) var theme: GameTheme = .graphiteStudio
    private(set) var isReady = false
    var rig = CameraRig()
    private var viewSize = SIMD2<Float>(390, 844)

    private var active: ActiveVisual?
    private var snap: SnapAnimation?
    private var shake: ShakeAnimation?
    private var victory: VictoryAnimation?
    private var hintPulse: Float = 0

    /// Called when a snap animation finishes, so audio/haptics can react.
    var onSnapLanded: ((PieceID) -> Void)?

    // MARK: - Types

    private final class PieceVisual {
        let root = Entity()
        var balls: [ModelEntity] = []
        var bridges: [ModelEntity] = []
        var isFloating = false
    }

    private struct ActiveVisual {
        var pieceID: PieceID
        var position: SIMD3<Float>
        var target: SIMD3<Float>
        var velocity: SIMD3<Float> = .zero
        var yaw: Float
        var yawTarget: Float
        var yawVelocity: Float = 0
        var flip: Float
        var flipTarget: Float
        var flipVelocity: Float = 0
        var hop: Float = 0
        var hopVelocity: Float = 0
        var tilt: SIMD2<Float> = .zero
        var tiltVelocity: SIMD2<Float> = .zero
    }

    private struct SnapAnimation {
        let pieceID: PieceID
        let from: SIMD3<Float>
        let to: SIMD3<Float>
        let fromOrientation: simd_quatf
        let toOrientation: simd_quatf
        var elapsed: Float = 0
        let duration: Float = 0.18
    }

    private struct ShakeAnimation {
        let pieceID: PieceID
        let base: SIMD3<Float>
        var elapsed: Float = 0
        let duration: Float = 0.42
        let amplitude: Float
    }

    private struct VictoryAnimation {
        var elapsed: Float = 0
        let duration: Float = 2.6
    }

    private struct Spark {
        let entity: ModelEntity
        var velocity: SIMD3<Float>
        var life: Float
        let maxLife: Float
    }

    // MARK: - Setup

    init() {
        root.addChild(piecesRoot)
        root.addChild(ghostRoot)
        root.addChild(markersRoot)
        root.addChild(sparksRoot)
        root.addChild(cameraEntity)
        root.addChild(keyLight)
        root.addChild(fillLight)
        root.addChild(rimLight)
        root.addChild(boardEntity)
    }

    /// Builds every mesh, material and light. Heavy geometry is generated off
    /// the main actor; only resource creation happens here.
    func prepare(theme: GameTheme) async {
        guard !isReady else { return }
        self.theme = theme

        let boardData = await Task.detached(priority: .userInitiated) { BoardMeshBuilder.build() }.value
        let sphereData = await Task.detached(priority: .userInitiated) {
            PieceMeshBuilder.sphere(radius: BoardGeometry.ballRadius)
        }.value
        let bridgeData = await Task.detached(priority: .userInitiated) {
            PieceMeshBuilder.bridge(radius: BoardGeometry.bridgeRadius, length: BoardGeometry.cellSize)
        }.value
        let markerData = await Task.detached(priority: .userInitiated) {
            PieceMeshBuilder.torus(
                meanRadius: BoardGeometry.cellSize * 0.50,
                tubeRadius: BoardGeometry.cellSize * 0.022
            )
        }.value
        let discData = await Task.detached(priority: .userInitiated) {
            PieceMeshBuilder.disc(radius: BoardGeometry.cellSize * 0.40)
        }.value
        let sparkData = await Task.detached(priority: .userInitiated) {
            PieceMeshBuilder.sphere(radius: BoardGeometry.cellSize * 0.055, latitudes: 10, longitudes: 14)
        }.value

        sphereMesh = try? sphereData.makeResource(name: "ball")
        bridgeMesh = try? bridgeData.makeResource(name: "bridge")
        markerMesh = try? markerData.makeResource(name: "marker")
        discMesh = try? discData.makeResource(name: "ghost")
        sparkMesh = try? sparkData.makeResource(name: "spark")

        if let boardMesh = try? boardData.makeResource(name: "board") {
            boardEntity.model = ModelComponent(mesh: boardMesh, materials: [MaterialFactory.caseMaterial(theme: theme)])
        }

        buildPieceEntities()
        buildGhostPool()
        configureCamera()
        configureLights()
        applyEnvironment()
        isReady = true
    }

    /// Hooks the per-frame update of the hand physics and animations.
    func attach(to content: inout RealityViewCameraContent) {
        content.camera = .virtual
        content.add(root)
        if updateSubscription == nil {
            updateSubscription = content.subscribe(to: SceneEvents.Update.self) { [weak self] event in
                MainActor.assumeIsolated {
                    self?.update(deltaTime: Float(event.deltaTime))
                }
            }
        }
    }

    private func buildPieceEntities() {
        guard let sphereMesh, let bridgeMesh else { return }
        for definition in PieceCatalog.all {
            let visual = PieceVisual()
            let material = MaterialFactory.acrylic(color: MaterialFactory.pieceColor(for: definition.id))
            let layout = PieceMeshBuilder.layout(for: definition.id)

            for offset in layout.ballOffsets {
                let ball = ModelEntity(mesh: sphereMesh, materials: [material])
                ball.position = offset
                visual.root.addChild(ball)
                visual.balls.append(ball)
            }
            for bridge in layout.bridges {
                let entity = ModelEntity(mesh: bridgeMesh, materials: [material])
                entity.position = bridge.position
                if !bridge.alongX {
                    entity.orientation = simd_quatf(angle: .pi / 2, axis: SIMD3<Float>(0, 1, 0))
                }
                visual.root.addChild(entity)
                visual.bridges.append(entity)
            }
            visual.root.isEnabled = false
            piecesRoot.addChild(visual.root)
            pieceEntities[definition.id] = visual
        }
    }

    private func buildGhostPool() {
        guard let discMesh else { return }
        for _ in 0..<5 {
            let disc = ModelEntity(mesh: discMesh, materials: [MaterialFactory.ghostGlow(color: .white, opacity: 0)])
            disc.isEnabled = false
            ghostRoot.addChild(disc)
            ghostDiscs.append(disc)
        }
    }

    private func configureCamera() {
        var camera = PerspectiveCameraComponent()
        camera.fieldOfViewInDegrees = rig.fieldOfView
        camera.fieldOfViewOrientation = .vertical
        camera.near = 0.02
        camera.far = 12
        cameraEntity.components.set(camera)
        applyCameraTransform()
    }

    private func configureLights() {
        // Key: warm, high, slightly to the left, casts the main soft shadow.
        var key = DirectionalLightComponent(color: theme.keyLightColor, intensity: theme.keyLightIntensity)
        key.isRealWorldProxy = false
        keyLight.components.set(key)
        keyLight.components.set(DirectionalLightComponent.Shadow(
            maximumDistance: 1.4,
            depthBias: 2.4
        ))
        keyLight.look(
            at: .zero,
            from: SIMD3<Float>(-0.32, 0.78, 0.46),
            relativeTo: nil
        )

        let fill = DirectionalLightComponent(color: theme.fillLightColor, intensity: theme.fillLightIntensity)
        fillLight.components.set(fill)
        fillLight.look(at: .zero, from: SIMD3<Float>(0.62, 0.42, 0.55), relativeTo: nil)

        let rim = DirectionalLightComponent(color: theme.rimLightColor, intensity: theme.rimLightIntensity)
        rimLight.components.set(rim)
        rimLight.look(at: .zero, from: SIMD3<Float>(0.08, 0.30, -0.86), relativeTo: nil)
    }

    private func applyEnvironment() {
        guard let resource = EnvironmentMapBuilder.environment(for: theme) else { return }
        var ibl = ImageBasedLightComponent(source: .single(resource), intensityExponent: theme.iblIntensityExponent)
        ibl.inheritsRotation = false
        root.components.set(ibl)
        root.components.set(ImageBasedLightReceiverComponent(imageBasedLight: root))
    }

    // MARK: - Theme & viewport

    func apply(theme: GameTheme) {
        guard theme != self.theme else { return }
        self.theme = theme
        if var model = boardEntity.model {
            model.materials = [MaterialFactory.caseMaterial(theme: theme)]
            boardEntity.model = model
        }
        let markerMaterial = MaterialFactory.lockedMarker(theme: theme)
        for marker in markers {
            if var model = marker.model {
                model.materials = [markerMaterial]
                marker.model = model
            }
        }
        configureLights()
        applyEnvironment()
    }

    func updateViewport(size: CGSize) {
        let newSize = SIMD2<Float>(Float(max(size.width, 1)), Float(max(size.height, 1)))
        guard newSize != viewSize || !isReady else { return }
        viewSize = newSize
        let fitted = CameraRig.fitted(viewSize: newSize)
        rig.aspect = fitted.aspect
        rig.distance = fitted.distance
        rig.target = fitted.target
        applyCameraTransform()
    }

    private func applyCameraTransform() {
        cameraEntity.look(at: rig.target, from: rig.position, relativeTo: nil)
    }

    func setParallax(pitch: Float, yaw: Float) {
        rig.parallaxPitch = pitch
        rig.parallaxYaw = yaw
        applyCameraTransform()
    }

    // MARK: - Picking

    /// Scene-space point where a touch hits a horizontal plane.
    func worldPoint(at location: CGPoint, planeHeight: Float) -> SIMD3<Float>? {
        rig.intersection(
            of: SIMD2<Float>(Float(location.x), Float(location.y)),
            viewSize: viewSize,
            planeHeight: planeHeight
        )
    }

    /// Board cell under a touch (may be outside the board).
    func cell(at location: CGPoint) -> GridCell? {
        guard let point = worldPoint(at: location, planeHeight: 0) else { return nil }
        return BoardGeometry.nearestCell(to: point)
    }

    /// Screen position of a piece that is currently on the board.
    func screenPosition(ofPiece pieceID: PieceID) -> CGPoint? {
        guard let visual = pieceEntities[pieceID], visual.root.isEnabled else { return nil }
        guard let projected = rig.project(visual.root.position, viewSize: viewSize) else { return nil }
        return CGPoint(x: CGFloat(projected.x), y: CGFloat(projected.y))
    }

    var activePieceID: PieceID? { active?.pieceID }

    /// Where the hand is steering the piece (target, not the smoothed pose).
    var activePieceWorldPosition: SIMD3<Float>? { active?.target }

    var activePieceScreenPosition: CGPoint? {
        guard let active else { return nil }
        guard let projected = rig.project(active.position, viewSize: viewSize) else { return nil }
        return CGPoint(x: CGFloat(projected.x), y: CGFloat(projected.y))
    }

    // MARK: - Board synchronisation

    /// Mirrors the engine state into the scene (placed pieces, locked rings).
    func sync(board: BoardState) {
        for definition in PieceCatalog.all {
            let id = definition.id
            guard let visual = pieceEntities[id] else { continue }
            if active?.pieceID == id { continue }

            if let placement = board.placement(for: id) {
                let position = BoardGeometry.pivotPosition(for: placement, height: BoardGeometry.seatHeight)
                visual.root.isEnabled = true
                visual.root.position = position
                visual.root.orientation = BoardGeometry.orientation(rotation: placement.rotation, isFlipped: placement.isFlipped)
                visual.root.scale = .one
                visual.isFloating = false
            } else {
                visual.root.isEnabled = false
                visual.isFloating = false
            }
        }
        rebuildMarkers(board: board)
    }

    private func rebuildMarkers(board: BoardState) {
        for marker in markers { marker.removeFromParent() }
        markers.removeAll()
        guard let markerMesh else { return }
        let material = MaterialFactory.lockedMarker(theme: theme)
        for id in board.lockedPieceIDs.sorted(by: { $0.rawValue < $1.rawValue }) {
            guard let placement = board.placement(for: id) else { continue }
            for cell in placement.cells {
                let ring = ModelEntity(mesh: markerMesh, materials: [material])
                ring.position = BoardGeometry.position(of: cell, height: -BoardGeometry.wellDepth * 0.18)
                markersRoot.addChild(ring)
                markers.append(ring)
            }
        }
    }

    // MARK: - Active piece

    func beginActive(pieceID: PieceID, rotation: Int, isFlipped: Bool, at worldPosition: SIMD3<Float>, from startPosition: SIMD3<Float>? = nil) {
        guard let visual = pieceEntities[pieceID] else { return }
        visual.root.isEnabled = true
        visual.isFloating = true
        visual.root.scale = .one
        let begin = startPosition ?? worldPosition
        active = ActiveVisual(
            pieceID: pieceID,
            position: begin,
            target: worldPosition,
            yaw: Float(rotation) * .pi / 2,
            yawTarget: Float(rotation) * .pi / 2,
            flip: isFlipped ? .pi : 0,
            flipTarget: isFlipped ? .pi : 0
        )
        visual.root.position = begin
        applyActiveTransform()
    }

    func moveActive(to worldPosition: SIMD3<Float>) {
        active?.target = worldPosition
    }

    func rotateActive(to rotation: Int, direction: Float = 1) {
        guard var state = active else { return }
        // Keep the continuous angle close to the current one, so the piece
        // always turns the short way around and never unwinds.
        let targetAngle = Float(rotation) * .pi / 2
        var candidate = targetAngle
        while candidate < state.yaw - .pi { candidate += 2 * .pi }
        while candidate > state.yaw + .pi { candidate -= 2 * .pi }
        if abs(candidate - state.yaw) < 0.01 { candidate += direction * .pi / 2 }
        state.yawTarget = candidate
        state.hopVelocity += 0.55 * BoardGeometry.cellSize
        active = state
    }

    func flipActive(to isFlipped: Bool) {
        guard var state = active else { return }
        let targetAngle: Float = isFlipped ? .pi : 0
        var candidate = targetAngle
        while candidate < state.flip - .pi { candidate += 2 * .pi }
        while candidate > state.flip + .pi { candidate -= 2 * .pi }
        if abs(candidate - state.flip) < 0.01 { candidate += .pi }
        state.flipTarget = candidate
        state.hopVelocity += 1.25 * BoardGeometry.cellSize
        active = state
    }

    /// Drops the active piece into its wells with a springy landing.
    func snapActive(to placement: PiecePlacement) {
        guard let state = active, let visual = pieceEntities[state.pieceID] else { return }
        let destination = BoardGeometry.pivotPosition(for: placement, height: BoardGeometry.seatHeight)
        snap = SnapAnimation(
            pieceID: state.pieceID,
            from: visual.root.position,
            to: destination,
            fromOrientation: visual.root.orientation,
            toOrientation: BoardGeometry.orientation(rotation: placement.rotation, isFlipped: placement.isFlipped)
        )
        active = nil
        visual.isFloating = false
        hideGhost()
    }

    /// Bounces the piece back after an illegal drop.
    func rejectActive(returnTo placement: PiecePlacement?) {
        guard let state = active, let visual = pieceEntities[state.pieceID] else { return }
        if let placement {
            let destination = BoardGeometry.pivotPosition(for: placement, height: BoardGeometry.seatHeight)
            snap = SnapAnimation(
                pieceID: state.pieceID,
                from: visual.root.position,
                to: destination,
                fromOrientation: visual.root.orientation,
                toOrientation: BoardGeometry.orientation(rotation: placement.rotation, isFlipped: placement.isFlipped)
            )
        } else {
            visual.root.isEnabled = false
        }
        shake = ShakeAnimation(
            pieceID: state.pieceID,
            base: visual.root.position,
            amplitude: BoardGeometry.cellSize * 0.10
        )
        active = nil
        visual.isFloating = false
        hideGhost()
    }

    func dismissActive() {
        guard let state = active, let visual = pieceEntities[state.pieceID] else { return }
        visual.root.isEnabled = false
        visual.isFloating = false
        active = nil
        hideGhost()
    }

    // MARK: - Ghost preview

    func showGhost(cells: [GridCell], valid: Bool) {
        let colour: UIColor = valid
            ? UIColor(red: 0.78, green: 1.0, blue: 0.92, alpha: 1)
            : UIColor(red: 1.0, green: 0.45, blue: 0.42, alpha: 1)
        let material = MaterialFactory.ghostGlow(color: colour, opacity: valid ? 0.75 : 0.60)
        for (index, disc) in ghostDiscs.enumerated() {
            if index < cells.count {
                let cell = cells[index]
                guard BoardState.isInside(cell) else {
                    disc.isEnabled = false
                    continue
                }
                disc.isEnabled = true
                disc.position = BoardGeometry.position(
                    of: cell,
                    height: -BoardGeometry.wellDepth * 0.82
                )
                if var model = disc.model {
                    model.materials = [material]
                    disc.model = model
                }
            } else {
                disc.isEnabled = false
            }
        }
    }

    func hideGhost() {
        for disc in ghostDiscs { disc.isEnabled = false }
    }

    // MARK: - Hint & victory

    /// Pulses the wells of a hinted placement.
    func highlightHint(placement: PiecePlacement) {
        showGhost(cells: placement.cells, valid: true)
        hintPulse = 2.2
    }

    /// Nudges a conflicting piece so the player notices it.
    func shakePiece(_ pieceID: PieceID) {
        guard let visual = pieceEntities[pieceID] else { return }
        shake = ShakeAnimation(
            pieceID: pieceID,
            base: visual.root.position,
            amplitude: BoardGeometry.cellSize * 0.13
        )
    }

    func playVictory() {
        victory = VictoryAnimation()
        spawnSparks()
    }

    private func spawnSparks() {
        guard let sparkMesh else { return }
        for spark in sparks { spark.entity.removeFromParent() }
        sparks.removeAll()

        let palette = PieceCatalog.all.map { MaterialFactory.pieceColor(for: $0.id) }
        for index in 0..<56 {
            let colour = palette[index % palette.count]
            let entity = ModelEntity(mesh: sparkMesh, materials: [MaterialFactory.spark(color: colour)])
            let angle = Float.random(in: 0...(2 * .pi))
            let radius = Float.random(in: 0...(BoardGeometry.playHalfWidth * 1.1))
            entity.position = SIMD3<Float>(
                cos(angle) * radius,
                BoardGeometry.cellSize * Float.random(in: 0.2...0.6),
                sin(angle) * radius * (BoardGeometry.playHalfDepth / BoardGeometry.playHalfWidth)
            )
            sparksRoot.addChild(entity)
            let velocity = SIMD3<Float>(
                Float.random(in: -0.10...0.10),
                Float.random(in: 0.22...0.46),
                Float.random(in: -0.10...0.10)
            )
            sparks.append(Spark(entity: entity, velocity: velocity, life: 0, maxLife: Float.random(in: 1.1...1.9)))
        }
    }

    func clearVictory() {
        victory = nil
        for spark in sparks { spark.entity.removeFromParent() }
        sparks.removeAll()
        for visual in pieceEntities.values {
            for ball in visual.balls {
                var position = ball.position
                position.y = 0
                ball.position = position
            }
        }
    }

    // MARK: - Per-frame update

    private func update(deltaTime rawDelta: Float) {
        let delta = min(max(rawDelta, 1.0 / 240.0), 1.0 / 30.0)
        updateActive(delta: delta)
        updateSnap(delta: delta)
        updateShake(delta: delta)
        updateVictory(delta: delta)
        updateSparks(delta: delta)
        updateHintPulse(delta: delta)
    }

    private func updateActive(delta: Float) {
        guard var state = active, let visual = pieceEntities[state.pieceID] else { return }

        // Critically damped spring towards the finger.
        let stiffness: Float = 460
        let damping: Float = 2 * sqrt(stiffness)
        let acceleration = (state.target - state.position) * stiffness - state.velocity * damping
        state.velocity += acceleration * delta
        state.position += state.velocity * delta

        // Rotation springs.
        let rotationStiffness: Float = 420
        let rotationDamping: Float = 2 * sqrt(rotationStiffness) * 0.86
        let yawAcceleration = (state.yawTarget - state.yaw) * rotationStiffness - state.yawVelocity * rotationDamping
        state.yawVelocity += yawAcceleration * delta
        state.yaw += state.yawVelocity * delta

        let flipStiffness: Float = 230
        let flipDamping: Float = 2 * sqrt(flipStiffness) * 0.92
        let flipAcceleration = (state.flipTarget - state.flip) * flipStiffness - state.flipVelocity * flipDamping
        state.flipVelocity += flipAcceleration * delta
        state.flip += state.flipVelocity * delta

        // Little hop used by rotate / flip.
        let hopStiffness: Float = 320
        let hopDamping: Float = 2 * sqrt(hopStiffness) * 0.55
        let hopAcceleration = -state.hop * hopStiffness - state.hopVelocity * hopDamping
        state.hopVelocity += hopAcceleration * delta
        state.hop += state.hopVelocity * delta

        // Inertial tilt (max ±18°) driven by the horizontal speed.
        let maxTilt: Float = 18 * .pi / 180
        let tiltTarget = SIMD2<Float>(
            max(-maxTilt, min(maxTilt, state.velocity.z * 0.55)),
            max(-maxTilt, min(maxTilt, -state.velocity.x * 0.55))
        )
        let tiltStiffness: Float = 240
        let tiltDamping: Float = 2 * sqrt(tiltStiffness) * 0.9
        let tiltAcceleration = (tiltTarget - state.tilt) * tiltStiffness - state.tiltVelocity * tiltDamping
        state.tiltVelocity += tiltAcceleration * delta
        state.tilt += state.tiltVelocity * delta

        active = state
        visual.root.position = SIMD3<Float>(state.position.x, state.position.y + max(0, state.hop), state.position.z)
        applyActiveTransform()
    }

    private func applyActiveTransform() {
        guard let state = active, let visual = pieceEntities[state.pieceID] else { return }
        let yaw = simd_quatf(angle: state.yaw, axis: SIMD3<Float>(0, 1, 0))
        let flip = simd_quatf(angle: state.flip, axis: SIMD3<Float>(0, 0, 1))
        let tiltX = simd_quatf(angle: state.tilt.x, axis: SIMD3<Float>(1, 0, 0))
        let tiltZ = simd_quatf(angle: state.tilt.y, axis: SIMD3<Float>(0, 0, 1))
        visual.root.orientation = tiltX * tiltZ * yaw * flip
    }

    private func updateSnap(delta: Float) {
        guard var animation = snap, let visual = pieceEntities[animation.pieceID] else { return }
        animation.elapsed += delta
        let t = min(1, animation.elapsed / animation.duration)
        // Ease-out with a small overshoot, then the squash pulse.
        let eased = 1 - pow(1 - t, 3)
        visual.root.position = animation.from + (animation.to - animation.from) * eased
        visual.root.orientation = simd_slerp(animation.fromOrientation, animation.toOrientation, eased)

        let squash = 1 - 0.04 * sin(t * .pi)
        visual.root.scale = SIMD3<Float>(1 / squash, squash, 1 / squash)

        if t >= 1 {
            visual.root.position = animation.to
            visual.root.orientation = animation.toOrientation
            visual.root.scale = .one
            snap = nil
            onSnapLanded?(animation.pieceID)
        } else {
            snap = animation
        }
    }

    private func updateShake(delta: Float) {
        guard var animation = shake, let visual = pieceEntities[animation.pieceID] else { return }
        animation.elapsed += delta
        let t = min(1, animation.elapsed / animation.duration)
        let decay = (1 - t) * (1 - t)
        let offset = sin(t * 34) * animation.amplitude * decay
        if snap == nil {
            visual.root.position = SIMD3<Float>(
                animation.base.x + offset,
                visual.root.position.y,
                animation.base.z
            )
        }
        if t >= 1 {
            if snap == nil {
                visual.root.position = animation.base
            }
            shake = nil
        } else {
            shake = animation
        }
    }

    private func updateVictory(delta: Float) {
        guard var animation = victory else { return }
        animation.elapsed += delta
        victory = animation.elapsed < animation.duration ? animation : nil

        let time = animation.elapsed
        let waveSpeed: Float = 0.65                 // metres per second
        let bounce = BoardGeometry.cellSize * 0.42

        for visual in pieceEntities.values where visual.root.isEnabled && !visual.isFloating {
            for ball in visual.balls {
                let world = visual.root.position + ball.position
                let distance = sqrt(world.x * world.x + world.z * world.z)
                let localTime = time - distance / waveSpeed
                var offset: Float = 0
                if localTime > 0 && localTime < 0.5 {
                    offset = sin(localTime / 0.5 * .pi) * bounce
                }
                var position = ball.position
                position.y = offset
                ball.position = position
            }
        }

        if victory == nil {
            for visual in pieceEntities.values {
                for ball in visual.balls {
                    var position = ball.position
                    position.y = 0
                    ball.position = position
                }
            }
        }
    }

    private func updateSparks(delta: Float) {
        guard !sparks.isEmpty else { return }
        var survivors: [Spark] = []
        survivors.reserveCapacity(sparks.count)
        for var spark in sparks {
            spark.life += delta
            if spark.life >= spark.maxLife {
                spark.entity.removeFromParent()
                continue
            }
            spark.velocity.y -= 0.65 * delta
            spark.entity.position += spark.velocity * delta
            let fade = 1 - spark.life / spark.maxLife
            spark.entity.scale = SIMD3<Float>(repeating: max(0.05, fade))
            survivors.append(spark)
        }
        sparks = survivors
    }

    private func updateHintPulse(delta: Float) {
        guard hintPulse > 0 else { return }
        hintPulse -= delta
        let phase = max(0, hintPulse)
        let intensity = 0.45 + 0.35 * sin(phase * 7)
        for disc in ghostDiscs where disc.isEnabled {
            disc.scale = SIMD3<Float>(repeating: 0.85 + 0.25 * intensity)
        }
        if hintPulse <= 0 {
            for disc in ghostDiscs {
                disc.scale = .one
                if active == nil { disc.isEnabled = false }
            }
        }
    }
}
