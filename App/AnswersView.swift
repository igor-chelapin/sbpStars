import SwiftUI
import UniformTypeIdentifiers

/// Questions come from a file imported on the phone (or added to the IPA), never from the repository.
@MainActor
final class Quiz: ObservableObject {
    @Published var questions: [Question] = []
    @Published var problem = ""
    private var stems: [Int: Set<String>] = [:]

    private var saved: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("questions.json")
    }

    init() {
        for url in [saved, Bundle.main.url(forResource: "questions", withExtension: "json")].compactMap({ $0 }) {
            if let d = try? Data(contentsOf: url), let q = try? JSONDecoder().decode([Question].self, from: d), !q.isEmpty {
                set(q)
                break
            }
        }
    }

    private func set(_ q: [Question]) {
        questions = q
        stems = Dictionary(q.map { ($0.number, Quiz.words($0.text + " " + $0.options.joined(separator: " "))) }, uniquingKeysWith: { a, _ in a })
    }

    func load(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        do {
            let q = try Docx.questions(from: Data(contentsOf: url))
            set(q)
            try? JSONEncoder().encode(q).write(to: saved, options: .atomic)
            problem = ""
        } catch {
            problem = error.localizedDescription
        }
    }

    static func words(_ s: String) -> Set<String> {
        let parts = s.lowercased().replacingOccurrences(of: "ё", with: "е").split { !$0.isLetter && !$0.isNumber }
        return Set(parts.filter { $0.count > 2 || $0.first?.isNumber == true }.map { String($0.prefix(5)) })
    }

    /// Rare words weigh more; words from the question itself weigh more than words from the options.
    func find(_ query: String) -> [Question] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if let n = Int(trimmed) { return questions.filter { $0.number == n } }
        let asked = Quiz.words(trimmed)
        if asked.isEmpty { return [] }
        var weight: [String: Double] = [:]
        for w in asked {
            let count = stems.values.filter { $0.contains(w) }.count
            if count > 0 { weight[w] = log(1 + Double(questions.count) / Double(count)) }
        }
        let scored: [(Question, Double)] = questions.compactMap { q in
            let title = Quiz.words(q.text)
            let all = stems[q.number] ?? []
            var score = 0.0
            for (w, v) in weight {
                if title.contains(w) { score += v * 3 } else if all.contains(w) { score += v }
            }
            return score > 0 ? (q, score / (1 + Double(title.count) * 0.03)) : nil
        }
        return Array(scored.sorted { $0.1 > $1.1 }.prefix(5).map(\.0))
    }
}

struct AnswersView: View {
    @StateObject private var quiz = Quiz()
    @State private var query = ""
    @State private var picking = false
    @FocusState private var typing: Bool

    var body: some View {
        ZStack {
            NeonBackground()
            VStack(spacing: 10) {
                HStack {
                    Text("Ответы").font(.title2.bold())
                    Spacer()
                    Button { picking = true } label: { Label("Документ", systemImage: "doc.badge.plus") }.buttonStyle(.glass)
                }
                HStack {
                    TextField("Текст или номер вопроса", text: $query, axis: .vertical)
                        .lineLimit(1...4)
                        .focused($typing)
                    if !query.isEmpty {
                        Button { query = ""; typing = true } label: { Image(systemName: "xmark.circle.fill") }
                    }
                }
                .padding(14)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22))
                if !quiz.problem.isEmpty { Text(quiz.problem).font(.footnote).foregroundStyle(Color.neonPink) }
                ScrollView {
                    VStack(spacing: 10) {
                        let found = quiz.find(query)
                        if query.isEmpty {
                            Text(quiz.questions.isEmpty ? "Нажми «Документ» и выбери файл .docx с вопросами." : "Вопросов в базе: \(quiz.questions.count)")
                                .font(.callout).card(18)
                        } else if found.isEmpty {
                            Text("Ничего не нашлось. Напиши другие слова из вопроса.").font(.callout).card(18)
                        }
                        ForEach(Array(found.enumerated()), id: \.element.id) { i, q in
                            VStack(alignment: .leading, spacing: 8) {
                                Text("\(q.number)) \(q.text)").font(.subheadline).foregroundStyle(.secondary)
                                ForEach(q.answers, id: \.self) { a in
                                    Text(a)
                                        .font(i == 0 ? .title3.bold() : .body.bold())
                                        .foregroundStyle(.black)
                                        .padding(10)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(Color.yellow, in: RoundedRectangle(cornerRadius: 12))
                                }
                                if q.answers.isEmpty { Text("В документе ответ не выделен").font(.footnote) }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .card()
                        }
                    }
                }
                .scrollDismissesKeyboard(.immediately)
            }
            .padding(14)
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [UTType(filenameExtension: "docx") ?? .data]) { result in
            if case .success(let url) = result { quiz.load(url) }
        }
    }
}
