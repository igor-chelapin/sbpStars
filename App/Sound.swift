import AVFoundation

/// Short anime-style sounds made in advance (Sounds folder).
@MainActor
enum Sound {
    private static var player: AVAudioPlayer?
    static var on: Bool { UserDefaults.standard.object(forKey: "yuki.sounds") as? Bool ?? true }

    static func play(_ names: String...) {
        guard on, let name = names.randomElement(),
              let url = Bundle.main.url(forResource: "snd_" + name, withExtension: "m4a") else { return }
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
    }
}
