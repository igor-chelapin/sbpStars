import AVFoundation
import Speech
import SwiftUI

/// Push-to-talk recognition in Russian and speech output for Yuki.
@MainActor
final class YukiVoice: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published var listening = false
    @Published var speaking = false
    @Published var partial = ""
    @Published var problem = ""
    var onText: ((String) -> Void)?

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ru-RU"))
    private let engine = AVAudioEngine()
    private let synth = AVSpeechSynthesizer()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var silence: Task<Void, Never>?
    private var generation = 0

    override init() {
        super.init()
        synth.delegate = self
    }

    private func session() throws {
        let s = AVAudioSession.sharedInstance()
        try s.setCategory(.playAndRecord, mode: .default, options: [.allowBluetoothA2DP, .defaultToSpeaker])
        try s.setActive(true)
    }

    func start() {
        stopSpeaking()
        SFSpeechRecognizer.requestAuthorization { auth in
            AVAudioApplication.requestRecordPermission { mic in
                Task { @MainActor in
                    guard auth == .authorized, mic else { self.problem = "Разреши микрофон и распознавание в Настройках"; return }
                    self.run()
                }
            }
        }
    }

    private func run() {
        guard !listening, let recognizer, recognizer.isAvailable else { problem = "Распознавание сейчас недоступно"; return }
        do {
            try session()
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0 else { problem = "Микрофон недоступен"; return }
            let r = SFSpeechAudioBufferRecognitionRequest()
            r.shouldReportPartialResults = true
            r.addsPunctuation = true
            request = r
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 2048, format: format) { buffer, _ in r.append(buffer) }
            engine.prepare()
            try engine.start()
            listening = true
            partial = ""
            problem = ""
            generation += 1
            let current = generation
            task = recognizer.recognitionTask(with: r) { result, error in
                let text = result?.bestTranscription.formattedString
                let end = (result?.isFinal ?? false) || error != nil
                Task { @MainActor in
                    guard current == self.generation, self.listening else { return }
                    if let text, !text.isEmpty, text != self.partial { self.partial = text; self.waitForPause() }
                    if end { self.finish() }
                }
            }
        } catch {
            problem = "Микрофон: \(error.localizedDescription)"
        }
    }

    private func waitForPause() {
        silence?.cancel()
        silence = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1600))
            if !Task.isCancelled { self.finish() }
        }
    }

    /// Stops recording and hands over what was heard.
    func finish() {
        guard listening else { return }
        let text = partial.trimmingCharacters(in: .whitespacesAndNewlines)
        cancel()
        if !text.isEmpty { onText?(text) }
    }

    func cancel() {
        silence?.cancel()
        generation += 1
        listening = false
        partial = ""
        task?.cancel(); task = nil
        request?.endAudio(); request = nil
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
    }

    private func voice(_ language: String, _ names: [String]) -> AVSpeechSynthesisVoice? {
        let all = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix(language) }
        let named = all.filter { v in names.contains { v.name.lowercased() == $0 || v.name.lowercased().hasPrefix($0 + " ") } }
        return named.max { $0.quality.rawValue < $1.quality.rawValue }
            ?? AVSpeechSynthesisVoice(language: language == "ru" ? "ru-RU" : "en-US")
    }

    func say(_ russian: String, english: [String] = []) {
        try? session()
        let u = AVSpeechUtterance(string: russian)
        u.voice = voice("ru", ["milena", "милена"])
        u.pitchMultiplier = 1.15
        u.rate = 0.53
        speaking = true
        synth.speak(u)
        for phrase in english {
            let e = AVSpeechUtterance(string: phrase)
            e.voice = voice("en", ["lee", "ли"])
            e.rate = 0.42
            synth.speak(e)
        }
    }

    func stopSpeaking() {
        synth.stopSpeaking(at: .immediate)
        speaking = false
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        Task { @MainActor in self.speaking = self.synth.isSpeaking }
    }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) {
        Task { @MainActor in self.speaking = self.synth.isSpeaking }
    }
}
