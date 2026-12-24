import SwiftUI
import Translation

struct ContentView: View {
    @StateObject private var model = Interpreter()
    @State private var config: TranslationSession.Configuration?
    @State private var replyConfig: TranslationSession.Configuration?

    var body: some View {
        ZStack {
        NeonBackground()
        VStack(spacing: 10) {
            Heroine(lines: [model.listening ? "Слушаю внимательно…" : "Нажми «Слушать», и я помогу!"], height: 96)

            Picker("Голос", selection: $model.voiceMode) {
                Text("Авто").tag(VoiceMode.auto)
                Text("Юрий").tag(VoiceMode.male)
                Text("Милена").tag(VoiceMode.female)
            }
            .pickerStyle(.segmented)

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(model.lines) { line in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(line.mine ? "Вы: " + line.ru : line.en)
                                    .font(.subheadline).foregroundStyle(.secondary)
                                Text(line.mine ? line.en : line.ru)
                                    .font(line.mine ? .title2.bold() : .title3)
                                    .foregroundStyle(line.mine ? Color.green : Color.primary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .onTapGesture {
                                if line.mine { model.sayEnglish(line.en) }
                                else { model.speak(line.ru, female: line.female) }
                            }
                            .id(line.id)
                        }
                        Text(model.partial).italic().foregroundStyle(.secondary).id("partial")
                    }
                }
                .onChange(of: model.lines.count) { proxy.scrollTo("partial", anchor: .bottom) }
            }

            Text(model.status).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)

            HStack {
                Button("Русский голос") { model.testVoice() }.buttonStyle(.glass)
                Button("Голос Ли") { model.testLee() }.buttonStyle(.glass)
                Button("Очистить") { model.lines.removeAll() }.buttonStyle(.glass)
            }

            Button {
                model.replying ? model.finishReply() : model.startReply()
            } label: {
                Text(model.replying ? "Готово" : "Ответить по-русски")
                    .font(.title2.bold()).frame(maxWidth: .infinity).padding(.vertical, 12)
            }
            .buttonStyle(.glassProminent)
            .tint(model.replying ? .orange : .green)

            Button {
                model.listening && !model.replying ? model.stop() : listen()
            } label: {
                Text(model.listening && !model.replying ? "Стоп" : "Слушать")
                    .font(.title2.bold()).frame(maxWidth: .infinity).padding(.vertical, 12)
            }
            .buttonStyle(.glassProminent)
            .tint(model.listening && !model.replying ? .red : .blue)
        }
        .padding()
        }
        .onDisappear { model.stop() }
        .onAppear {
            if config == nil {
                config = TranslationSession.Configuration(
                    source: Locale.Language(identifier: "en"),
                    target: Locale.Language(identifier: "ru"))
                replyConfig = TranslationSession.Configuration(
                    source: Locale.Language(identifier: "ru"),
                    target: Locale.Language(identifier: "en"))
            }
        }
        .translationTask(config) { session in
            do { try await session.prepareTranslation() }
            catch { model.status = "Скачайте языки для перевода: \(error.localizedDescription)" }
            for await phrase in model.phrases {
                do {
                    let result = try await session.translate(phrase.text)
                    model.add(en: phrase.text, ru: result.targetText, female: phrase.female)
                } catch {
                    model.status = "Ошибка перевода: \(error.localizedDescription)"
                }
            }
        }
        .background {
            Color.clear.translationTask(replyConfig) { session in
                for await text in model.replies {
                    do {
                        let result = try await session.translate(text)
                        model.addReply(ru: text, en: result.targetText)
                    } catch {
                        model.status = "Ошибка перевода: \(error.localizedDescription)"
                    }
                }
            }
        }
    }

    private func listen() {
        if model.replying { model.stop() }
        model.start()
    }
}
