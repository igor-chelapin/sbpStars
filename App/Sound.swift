import AVFoundation

/// Short anime-style sounds made in advance (Sounds folder).
@MainActor
enum Sound {
    private static var player: AVAudioPlayer?
    static var on: Bool { UserDefaults.standard.object(forKey: "yuki.sounds") as? Bool ?? true }

    static func play(_ names: String...) {
        guard on, let name = names.randomElement(),
              let url = Bundle.main.url(forResource: "snd_" + name, withExtension: "m4a") else { return }
        // "ambient" goes to the headphones when they are connected and mixes with music;
        // while the microphone is in use the session is left as it is (it also follows the headphones)
        let session = AVAudioSession.sharedInstance()
        if session.category == .soloAmbient { try? session.setCategory(.ambient) }
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
    }
}
