import AVFoundation
import Foundation

/// Six procedurally synthesised sounds — no audio files ship with the app.
/// Everything is rendered into PCM buffers once and played through a small
/// pool of player nodes.
@MainActor
final class SoundEngine {

    enum Cue {
        case hoverTick
        case rotate
        case flip
        case snap(comboIndex: Int)
        case invalid
        case win
    }

    var isEnabled: Bool = true

    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
    private var players: [AVAudioPlayerNode] = []
    private var nextPlayer = 0
    private var buffers: [String: AVAudioPCMBuffer] = [:]
    private var isConfigured = false

    // MARK: - Lifecycle

    func prepare() {
        guard !isConfigured else { return }
        isConfigured = true

        buffers["hover"] = renderHoverTick()
        buffers["rotate"] = renderRotate()
        buffers["flip"] = renderFlip()
        buffers["invalid"] = renderInvalid()
        buffers["win"] = renderWin()
        for combo in 0..<12 {
            buffers["snap-\(combo)"] = renderSnap(comboIndex: combo)
        }

        for _ in 0..<8 {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            players.append(player)
        }
        engine.mainMixerNode.outputVolume = 0.9

        configureSession()
        startEngine()
    }

    private func configureSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true, options: [])
    }

    private func startEngine() {
        guard !engine.isRunning else { return }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            // Audio is a nicety: never let it break the game.
        }
    }

    func stop() {
        for player in players where player.isPlaying { player.stop() }
        engine.stop()
    }

    // MARK: - Playback

    func play(_ cue: Cue) {
        guard isEnabled else { return }
        prepare()
        startEngine()
        guard engine.isRunning else { return }

        let key: String
        switch cue {
        case .hoverTick: key = "hover"
        case .rotate: key = "rotate"
        case .flip: key = "flip"
        case .invalid: key = "invalid"
        case .win: key = "win"
        case let .snap(comboIndex): key = "snap-\(max(0, min(11, comboIndex)))"
        }
        guard let buffer = buffers[key], !players.isEmpty else { return }

        let player = players[nextPlayer % players.count]
        nextPlayer += 1
        if player.isPlaying { player.stop() }
        player.scheduleBuffer(buffer, at: nil, options: [.interrupts], completionHandler: nil)
        player.play()
    }

    // MARK: - Synthesis helpers

    private func makeBuffer(duration: Double, _ generator: (Double) -> Float) -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let frames = AVAudioFrameCount(duration * sampleRate)
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buffer.frameLength = frames
        guard let channels = buffer.floatChannelData else { return nil }
        for frame in 0..<Int(frames) {
            let time = Double(frame) / sampleRate
            let value = max(-1, min(1, generator(time)))
            for channel in 0..<Int(format.channelCount) {
                channels[channel][frame] = value
            }
        }
        return buffer
    }

    private func envelope(_ time: Double, attack: Double, decay: Double) -> Float {
        if time < attack {
            return Float(time / max(attack, 0.0001))
        }
        return Float(exp(-(time - attack) / max(decay, 0.0001)))
    }

    private func sine(_ time: Double, _ frequency: Double, phase: Double = 0) -> Float {
        Float(sin(2 * Double.pi * frequency * time + phase))
    }

    private func noise() -> Float {
        Float.random(in: -1...1)
    }

    // MARK: - Cues

    /// Barely audible click when the ghost preview moves to another cell.
    private func renderHoverTick() -> AVAudioPCMBuffer? {
        makeBuffer(duration: 0.06) { time in
            let env = self.envelope(time, attack: 0.001, decay: 0.012)
            let tone = self.sine(time, 2_150) * 0.6 + self.sine(time, 3_280) * 0.25
            return tone * env * 0.08
        }
    }

    /// Short airy swish for a 90° turn.
    private func renderRotate() -> AVAudioPCMBuffer? {
        makeBuffer(duration: 0.20) { time in
            let env = self.envelope(time, attack: 0.004, decay: 0.045)
            let sweep = 620 + 980 * time / 0.2
            let body = self.sine(time, sweep) * 0.5
            let air = self.noise() * 0.18 * Float(exp(-time / 0.035))
            return (body + air) * env * 0.16
        }
    }

    /// Deeper double swish for the 3D flip.
    private func renderFlip() -> AVAudioPCMBuffer? {
        makeBuffer(duration: 0.34) { time in
            let first = self.envelope(time, attack: 0.005, decay: 0.06)
            let secondTime = max(0, time - 0.13)
            let second = time < 0.13 ? 0 : self.envelope(secondTime, attack: 0.004, decay: 0.07)
            let down = self.sine(time, 520 - 240 * time / 0.34) * 0.5
            let up = self.sine(secondTime, 380 + 520 * secondTime / 0.2) * 0.45
            let air = self.noise() * 0.12 * Float(exp(-time / 0.08))
            return (down * first + up * second + air) * 0.17
        }
    }

    /// Juicy acrylic click; the pitch rises with every piece placed.
    private func renderSnap(comboIndex: Int) -> AVAudioPCMBuffer? {
        let ratio = pow(2.0, Double(comboIndex) / 19.0)
        return makeBuffer(duration: 0.18) { time in
            let click = self.envelope(time, attack: 0.0008, decay: 0.010)
            let body = self.envelope(time, attack: 0.002, decay: 0.055)
            let high = self.sine(time, 1_480 * ratio) * 0.5 + self.sine(time, 2_320 * ratio) * 0.2
            let low = self.sine(time, 236 * ratio) * 0.75 + self.sine(time, 352 * ratio) * 0.3
            let thump = self.noise() * 0.22 * Float(exp(-time / 0.006))
            return (high * click + low * body + thump) * 0.22
        }
    }

    /// Dull double plastic knock for an illegal drop.
    private func renderInvalid() -> AVAudioPCMBuffer? {
        makeBuffer(duration: 0.30) { time in
            let firstEnv = self.envelope(time, attack: 0.002, decay: 0.030)
            let secondTime = max(0, time - 0.085)
            let secondEnv = time < 0.085 ? 0 : self.envelope(secondTime, attack: 0.002, decay: 0.034)
            let first = (self.sine(time, 148) * 0.8 + self.sine(time, 96) * 0.4) * firstEnv
            let second = (self.sine(secondTime, 132) * 0.7 + self.sine(secondTime, 88) * 0.35) * secondEnv
            let knock = self.noise() * 0.18 * Float(exp(-time / 0.004))
            return (first + second + knock) * 0.20
        }
    }

    /// Warm major arpeggio with a marimba-like timbre.
    private func renderWin() -> AVAudioPCMBuffer? {
        let notes: [(frequency: Double, start: Double)] = [
            (523.25, 0.00),   // C5
            (659.25, 0.11),   // E5
            (783.99, 0.22),   // G5
            (1046.50, 0.33),  // C6
            (1318.51, 0.52),  // E6
        ]
        return makeBuffer(duration: 1.9) { time in
            var value: Float = 0
            for note in notes where time >= note.start {
                let local = time - note.start
                let env = self.envelope(local, attack: 0.006, decay: 0.42)
                let partials = self.sine(local, note.frequency) * 0.6
                    + self.sine(local, note.frequency * 2) * 0.18
                    + self.sine(local, note.frequency * 3.01) * 0.07
                let shimmer = self.sine(local, note.frequency * 4.02) * 0.04 * Float(exp(-local / 0.12))
                value += (partials + shimmer) * env
            }
            let pad = (self.sine(time, 261.63) * 0.12 + self.sine(time, 392.00) * 0.08)
                * self.envelope(time, attack: 0.05, decay: 0.9)
            return (value * 0.26 + pad * 0.3)
        }
    }
}
