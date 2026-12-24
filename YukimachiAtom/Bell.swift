import AVFoundation

/// 小さな音。その場で合成する。音声ファイルは使わない
final class Bell {
    enum Sound: Hashable { case tick, bond, chime, pop, grab }
    private static let queue = DispatchQueue(label: "sound.bell", qos: .userInitiated)
    static let shared = Bell()
    static let mutedKey = "muted"

    private let engine = AVAudioEngine(), players = (0..<5).map { _ in AVAudioPlayerNode() }
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var buffers: [String: AVAudioPCMBuffer] = [:], prepared = false, turn = 0, count = 0, last: [Sound: Double] = [:]

    /// pitch は、五音音階の何番目か
    func play(_ s: Sound, pitch: Int = 0) {
        guard !UserDefaults.standard.bool(forKey: Self.mutedKey) else { return }
        Self.queue.async { self.ring(s, pitch) }
    }
    private func ring(_ s: Sound, _ pitch: Int) {
        // いちどにたくさん鳴って、うるさくならないように
        let now = CACurrentMediaTime()
        if now - (last[s] ?? 0) < (s == .chime ? 0.35 : 0.07) { return }
        last[s] = now
        if !prepared {
            prepared = true
            for p in players { engine.attach(p); engine.connect(p, to: engine.mainMixerNode, format: format) }
            engine.mainMixerNode.outputVolume = 0.16
        }
        if !engine.isRunning { do { try engine.start() } catch { NSLog("YukimachiAtom: sound failed: \(error)"); return } }
        let key = "\(s)\(pitch % 10)"
        let b = buffers[key] ?? { let b = buffer(Self.synthesize(s, pitch % 10, format.sampleRate)); buffers[key] = b; return b }()
        turn = (turn + 1) % players.count; count += 1
        let mine = count
        players[turn].scheduleBuffer(b, at: nil, options: .interrupts, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            // 鳴り終わったら、音の仕組みを休ませる
            Self.queue.async { if let self, self.count == mine { self.engine.pause() } }
        }
        players[turn].play()
    }

    private static func synthesize(_ s: Sound, _ pitch: Int, _ sr: Double) -> [Float] {
        let scale = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21], up = pow(2, Double(scale[pitch]) / 12)
        let (f0, time, gain, partials, strikes): (Double, Double, Double, [(Double, Double, Double)], [(Double, Double)]) = switch s {
        case .grab: (880, 0.18, 0.18, [(1, 1, 30), (2.7, 0.2, 60)], [(0, 1)])
        case .tick: (1046.5 * up, 0.7, 0.42, [(1, 1, 9), (2.76, 0.25, 18)], [(0, 1)])
        case .bond: (392 * up, 1.4, 0.65, [(1, 1, 4), (2, 0.35, 6), (3.01, 0.18, 9), (5.4, 0.05, 20)], [(0, 0.6), (0.07, 1)])
        case .chime: (1046.5 * up, 2.4, 0.7, [(1, 1, 2.2), (1.003, 0.5, 2.4), (2.41, 0.32, 4.5), (3.9, 0.14, 8), (5.8, 0.06, 14)], [(0, 0.45), (0.11, 1)])
        case .pop: (196, 0.6, 0.5, [(1, 1, 11), (1.5, 0.4, 14), (2.9, 0.15, 30)], [(0, 1)])
        }
        let n = Int(sr * time); var out = [Double](repeating: 0, count: n)
        for (delay, g) in strikes { let d = Int(sr * delay); for p in partials { let w = 2 * Double.pi * f0 * p.0 / sr
            for i in d..<n { let t = Double(i - d) / sr; out[i] += g * sin(w * Double(i - d)) * (1 - exp(-t * 500)) * exp(-t * p.2) * p.1 } } }
        let peak = out.map { abs($0) }.max() ?? 1
        return out.enumerated().map { i, v in Float(v / peak * gain * min(1, Double(n - i) / (sr * time * 0.2))) }
    }
    private func buffer(_ s: [Float]) -> AVAudioPCMBuffer {
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(s.count))!
        b.frameLength = AVAudioFrameCount(s.count)
        s.withUnsafeBufferPointer { b.floatChannelData![0].update(from: $0.baseAddress!, count: s.count) }
        return b
    }
}
