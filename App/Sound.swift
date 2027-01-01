import AVFoundation

/// Весь звук синтезируется на ходу, файлов нет.
final class Sound {
    private let engine = AVAudioEngine()
    var danger: Float = 0      // 0...1, ускоряет сердце
    private var step: Float = 0
    private var scream: Float = 0
    private var hit: Float = 0

    func start() {
        guard !engine.isRunning else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        let sr: Float = 44100
        var t: Float = 0, beat: Float = 0, low: Float = 0, p1: Float = 0, p2: Float = 0, sp: Float = 0
        let node = AVAudioSourceNode(format: AVAudioFormat(standardFormatWithSampleRate: Double(sr), channels: 1)!) { [weak self] _, _, frames, list in
            guard let self else { return noErr }
            let out = UnsafeMutableAudioBufferListPointer(list)[0].mData!.assumingMemoryBound(to: Float.self)
            for i in 0..<Int(frames) {
                let noise = Float.random(in: -1...1)
                t += 1 / sr
                if t > 1000 { t = 0 }
                low += (noise - low) * 0.004
                p1 += 41 / sr; p2 += 43.5 / sr
                p1 -= floor(p1); p2 -= floor(p2)
                var v = (sin(p1 * 2 * .pi) + sin(p2 * 2 * .pi)) * 0.07 + low * 0.9
                beat += (1.0 + self.danger * 1.6) / sr
                if beat >= 1 { beat -= 1 }
                for start: Float in [0, 0.22] {
                    let x = beat - start
                    if x >= 0 && x < 0.12 { v += sin(x * 2 * .pi * 55) * exp(-x * 30) * (0.15 + self.danger * 0.6) }
                }
                v += low * self.step * 6
                self.step *= 0.9992
                sp += (500 + 900 * self.scream + noise * 400) / sr
                sp -= floor(sp)
                v += (sp * 2 - 1) * self.scream * 0.45
                self.scream *= 0.99995
                v += noise * self.hit * 0.5
                self.hit *= 0.9995
                out[i] = max(-1, min(1, v))
            }
            return noErr
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: node.outputFormat(forBus: 0))
        try? engine.start()
    }

    func footstep() { step = 0.5 }
    func shriek() { scream = 1 }
    func thud() { hit = 1 }
}
