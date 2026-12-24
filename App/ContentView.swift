import SwiftUI
import Translation

struct ContentView: View {
    @StateObject private var model = Interpreter()
    @State private var config: TranslationSession.Configuration?

    var body: some View {
        VStack(spacing: 12) {
            Text("Перевод: English → Русский").font(.headline).padding(.top, 8)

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
                                Text(line.en).font(.subheadline).foregroundStyle(.secondary)
                                Text(line.ru).font(.title3)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .onTapGesture { model.speak(line.ru, female: line.female) }
                            .id(line.id)
                        }
                        Text(model.partial).italic().foregroundStyle(.secondary).id("partial")
                    }
                }
                .onChange(of: model.lines.count) { proxy.scrollTo("partial", anchor: .bottom) }
            }

            Text(model.status).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)

            HStack {
                Button("Проверить голос") { model.testVoice() }.buttonStyle(.bordered)
                Button("Очистить") { model.lines.removeAll() }.buttonStyle(.bordered)
            }

            Button {
                model.listening ? model.stop() : model.start()
            } label: {
                Text(model.listening ? "Стоп" : "Слушать")
                    .font(.title2.bold()).frame(maxWidth: .infinity).padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(model.listening ? .red : .blue)
        }
        .padding()
        .onAppear {
            if config == nil {
                config = TranslationSession.Configuration(
                    source: Locale.Language(identifier: "en"),
                    target: Locale.Language(identifier: "ru"))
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
    }
}
