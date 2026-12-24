import AVFoundation
import Speech
import SwiftUI
import UIKit

enum VoiceMode { case auto, male, female }

struct Phrase { let text: String; let female: Bool }
struct Line: Identifiable { let id = UUID(); let en: String; let ru: String; let female: Bool; var mine = false }

/// Feeds microphone buffers to the current recognition request and collects voice pitch.
final class Feed: @unchecked Sendable {
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var pitches: [Float] = []
    var muted = false

    func set(_ r: SFSpeechAudioBufferRecognitionRequest?) {
        lock.lock(); request = r; pitches = []; lock.unlock()
    }

    func push(_ buffer: AVAudioPCMBuffer) {
        lock.lock(); defer { lock.unlock() }
        if muted { return }
        request?.append(buffer)
        if let p = Feed.pitch(buffer), pitches.count < 600 { pitches.append(p) }
    }

    func medianPitch() -> Float? {
        lock.lock(); defer { lock.unlock() }
        guard pitches.count >= 4 else { return nil }
        return pitches.sorted()[pitches.count / 2]
    }

    private static func pitch(_ buffer: AVAudioPCMBuffer) -> Float? {
        guard let data = buffer.floatChannelData?[0] else { return nil }
        let rate = Float(buffer.format.sampleRate)
        let n = min(Int(buffer.frameLength), 2048)
        let minLag = Int(rate / 350), maxLag = Int(rate / 75)
        guard n > maxLag + 256 else { return nil }
        var energy: Float = 0
        for i in 0..<(n - maxLag) { energy += data[i] * data[i] }
        if (energy / Float(n - maxLag)).squareRoot() < 0.01 { return nil }
        var scores = [Float](repeating: 0, count: maxLag + 1)
        var best: Float = 0
        for lag in minLag...maxLag {
            var c: Float = 0, e: Float = 0
            for i in 0..<(n - maxLag) { c += data[i] * data[i + lag]; e += data[i + lag] * data[i + lag] }
            scores[lag] = c / (energy * e + 1e-12).squareRoot()
            best = max(best, scores[lag])
        }
        if best < 0.6 { return nil }
        // first strong peak, to avoid octave errors
        for lag in minLag...maxLag where scores[lag] > 0.85 * best {
            var l = lag
            while l < maxLag && scores[l + 1] > scores[l] { l += 1 }
            return rate / Float(l)
        }
        return nil
    }
}

@MainActor
final class Interpreter: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published var lines: [Line] = []
    @Published var partial = ""
    @Published var status = "Наденьте наушники и нажмите «Слушать»"
    @Published var listening = false
    @Published var voiceMode: VoiceMode = .auto

    @Published var replying = false
    private var answer = ""

    let phrases: AsyncStream<Phrase>
    let replies: AsyncStream<String>
    private let replyOutput: AsyncStream<String>.Continuation
    private let output: AsyncStream<Phrase>.Continuation

    private let english = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let russian = SFSpeechRecognizer(locale: Locale(identifier: "ru-RU"))
    private var recognizer: SFSpeechRecognizer? { replying ? russian : english }
    private let engine = AVAudioEngine()
    private let synth = AVSpeechSynthesizer()
    private let feed = Feed()
    private var task: SFSpeechRecognitionTask?
    private var silence: Task<Void, Never>?
    private var generation = 0
    private var lastFemale = false

    override init() {
        var c: AsyncStream<Phrase>.Continuation!
        phrases = AsyncStream { c = $0 }
        output = c
        var r: AsyncStream<String>.Continuation!
        replies = AsyncStream { r = $0 }
        replyOutput = r
        super.init()
        synth.delegate = self
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.stop() }
        }
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.listening, !self.engine.isRunning else { return }
                let reply = self.replying
                self.stop(); self.replying = reply; self.start()
            }
        }
    }

    func start() {
        SFSpeechRecognizer.requestAuthorization { auth in
            AVAudioApplication.requestRecordPermission { mic in
                Task { @MainActor in
                    guard auth == .authorized, mic else {
                        self.status = "Разрешите микрофон и распознавание речи в Настройках"
                        return
                    }
                    self.run()
                }
            }
        }
    }

    private func setupSession() throws {
        let s = AVAudioSession.sharedInstance()
        // A2DP only: sound goes to the headphones, the microphone stays on the iPhone
        try s.setCategory(.playAndRecord, mode: .default, options: [.allowBluetoothA2DP, .defaultToSpeaker])
        try s.setActive(true)
        if let mic = s.availableInputs?.first(where: { $0.portType == .builtInMic }) {
            try s.setPreferredInput(mic)
        }
    }

    private func run() {
        guard !listening else { return }
        do {
            try setupSession()
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0 else { status = "Микрофон недоступен"; return }
            input.removeTap(onBus: 0)
            let feed = self.feed
            input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in feed.push(buffer) }
            engine.prepare()
            try engine.start()
            listening = true
            status = replying ? "Говорите по-русски, потом нажмите «Готово»" : "Слушаю английскую речь…"
            UIApplication.shared.isIdleTimerDisabled = true
            newRequest()
        } catch {
            status = "Не удалось включить микрофон: \(error.localizedDescription)"
        }
    }

    /// Records the user's answer in Russian.
    func startReply() {
        stop()
        synth.stopSpeaking(at: .immediate)
        feed.muted = false
        answer = ""
        replying = true
        start()
    }

    func finishReply() {
        collect()
        let text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        answer = ""
        stop()
        if text.isEmpty { status = "Ничего не услышал, нажмите «Ответить» ещё раз" }
        else { status = "Перевожу ваш ответ…"; replyOutput.yield(text) }
    }

    private func collect() {
        let t = partial.trimmingCharacters(in: .whitespacesAndNewlines)
        partial = ""
        if !t.isEmpty { answer += (answer.isEmpty ? "" : " ") + t }
    }

    func stop() {
        guard listening else { replying = false; return }
        if replying { partial = "" } else { flush() }
        replying = false
        listening = false
        generation += 1
        silence?.cancel()
        task?.cancel(); task = nil
        feed.set(nil)
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        UIApplication.shared.isIdleTimerDisabled = false
        status = "Остановлено"
    }

    private func newRequest() {
        guard listening, let recognizer, recognizer.isAvailable else {
            if listening { status = "Распознавание сейчас недоступно"; stop() }
            return
        }
        generation += 1
        let current = generation
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        task?.cancel()
        feed.set(request)
        task = recognizer.recognitionTask(with: request) { result, error in
            let text = result?.bestTranscription.formattedString
            let final = result?.isFinal ?? false
            let failed = error != nil
            Task { @MainActor in
                guard current == self.generation, self.listening else { return }
                if let text, !text.isEmpty, text != self.partial {
                    self.partial = text
                    if !self.replying { self.waitForPause() }
                }
                if final {
                    self.replying ? self.collect() : self.flush()
                    self.newRequest()
                } else if failed {
                    self.replying ? self.collect() : self.flush()
                    try? await Task.sleep(for: .milliseconds(500))
                    if current == self.generation { self.newRequest() }
                }
            }
        }
    }

    private func waitForPause() {
        silence?.cancel()
        let long = partial.count > 220
        silence = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(long ? 300 : 1100))
            if Task.isCancelled { return }
            self.flush(); self.newRequest()
        }
    }

    private func flush() {
        silence?.cancel()
        let text = partial.trimmingCharacters(in: .whitespacesAndNewlines)
        partial = ""
        guard !text.isEmpty else { return }
        if let p = feed.medianPitch() { lastFemale = p > 165 }
        let female = voiceMode == .auto ? lastFemale : voiceMode == .female
        output.yield(Phrase(text: text, female: female))
    }

    func add(en: String, ru: String, female: Bool) {
        lines.append(Line(en: en, ru: ru, female: female))
        if lines.count > 200 { lines.removeFirst() }
        speak(ru, female: female)
    }

    func addReply(ru: String, en: String) {
        lines.append(Line(en: en, ru: ru, female: false, mine: true))
        status = "Повторите вслух, потом нажмите «Слушать»"
        sayEnglish(en)
    }

    private func lee() -> AVSpeechSynthesisVoice? {
        let en = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") }
        let named = en.filter {
            let n = $0.name.lowercased()
            return n == "lee" || n == "ли" || n.hasPrefix("lee ") || n.hasPrefix("ли ") || $0.identifier.lowercased().hasSuffix(".lee")
        }
        return named.max { $0.quality.rawValue < $1.quality.rawValue }
            ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    func sayEnglish(_ text: String) {
        let u = AVSpeechUtterance(string: text)
        u.voice = lee()
        u.rate = 0.42
        play(u)
    }

    func testLee() {
        if !listening { try? setupSession() }
        status = "Английский голос: \(lee()?.name ?? "не найден")"
        sayEnglish("Hello! I will tell you what to say.")
    }

    private func voice(female: Bool) -> AVSpeechSynthesisVoice? {
        let ru = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("ru") }
        let names = female ? ["milena", "милена"] : ["yuri", "юрий"]
        let named = ru.filter { v in names.contains { v.name.lowercased().contains($0) || v.identifier.lowercased().contains($0) } }
        return named.max { $0.quality.rawValue < $1.quality.rawValue }
            ?? ru.first { $0.gender == (female ? .female : .male) }
            ?? AVSpeechSynthesisVoice(language: "ru-RU")
    }

    func speak(_ text: String, female: Bool) {
        let u = AVSpeechUtterance(string: text)
        u.voice = voice(female: female)
        u.rate = 0.52
        play(u)
    }

    private func play(_ u: AVSpeechUtterance) {
        // without headphones the phone would hear itself
        if AVAudioSession.sharedInstance().currentRoute.outputs.contains(where: { $0.portType == .builtInSpeaker }) {
            feed.muted = true
        }
        synth.speak(u)
    }

    func testVoice() {
        if !listening { try? setupSession() }
        let female = voiceMode == .female
        let name = voice(female: female)?.name ?? "голос не найден"
        status = "Выбран голос: \(name)"
        speak("Привет! Я буду переводить для вас.", female: female)
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        Task { @MainActor in if !self.synth.isSpeaking { self.feed.muted = false } }
    }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) {
        Task { @MainActor in self.feed.muted = false }
    }
}
