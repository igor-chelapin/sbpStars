import SwiftUI

struct GamesView: View {
    var body: some View {
        Page(title: "Игры с Юки") {
            link("Крестики-нолики", "number") { TicTacView() }
            link("Найди пары", "square.grid.3x3.fill") { PairsView() }
            link("Устный счёт", "plus.forwardslash.minus") { MathView() }
            link("Угадай число", "questionmark.circle") { GuessView() }
            Text("За победы растёт привязанность Юки.").font(.caption).foregroundStyle(.secondary)
        }
    }
    private func link<V: View>(_ title: String, _ icon: String, @ViewBuilder to: @escaping () -> V) -> some View {
        NavigationLink { to() } label: {
            HStack {
                Image(systemName: icon).frame(width: 30).foregroundStyle(Color.neonCyan)
                Text(title).font(.headline).foregroundStyle(.white)
                Spacer()
            }
            .card(20)
        }
    }
}

extension Store {
    func reward(_ love: Int) {
        var p = pet.now()
        p.love += love
        p.joy = min(p.joy + 10, 100)
        pet = p
        touch()
    }
}

struct TicTacView: View {
    @EnvironmentObject var store: Store
    @State private var cells = Array(repeating: "", count: 9)
    @State private var status = "Ты ходишь крестиками"
    @State private var mood = ""
    @State private var busy = false
    private let lines = [[0,1,2],[3,4,5],[6,7,8],[0,3,6],[1,4,7],[2,5,8],[0,4,8],[2,4,6]]

    var body: some View {
        Page(title: "Крестики-нолики") {
            Heroine(lines: [], height: 180, mood: mood)
            Text(status).font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(90)), count: 3), spacing: 8) {
                ForEach(0..<9, id: \.self) { i in
                    Button { tap(i) } label: {
                        Text(cells[i]).font(.system(size: 44, weight: .heavy)).foregroundStyle(cells[i] == "✕" ? Color.neonCyan : Color.neonPink)
                            .frame(width: 90, height: 90).background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
                    }
                }
            }
            Button("Заново") { cells = Array(repeating: "", count: 9); status = "Ты ходишь крестиками"; mood = ""; busy = false }.buttonStyle(.glass)
        }
    }
    private func won(_ mark: String) -> Bool { lines.contains { $0.allSatisfy { cells[$0] == mark } } }
    /// The free cell that completes a line of two.
    private func finishing(_ mark: String) -> Int? {
        for line in lines where line.filter({ cells[$0] == mark }).count == 2 {
            if let free = line.first(where: { cells[$0].isEmpty }) { return free }
        }
        return nil
    }
    private func end() -> Bool {
        if won("✕") { status = "Ты победил!"; mood = "sad"; store.reward(5); Sound.play("hmpf", "baka") }
        else if won("◯") { status = "Юки выиграла!"; mood = "happy"; Sound.play("yay", "hehe") }
        else if !cells.contains("") { status = "Ничья"; mood = "wow"; Sound.play("uguu") }
        else { return false }
        busy = true
        return true
    }
    private func tap(_ i: Int) {
        guard !busy, cells[i].isEmpty else { return }
        cells[i] = "✕"
        if end() { return }
        busy = true
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard busy else { return }
            let free = cells.indices.filter { cells[$0].isEmpty }
            // She sometimes misses a move, so she can be beaten.
            let smart = Int.random(in: 0..<5) > 0 ? (finishing("◯") ?? finishing("✕") ?? (cells[4].isEmpty ? 4 : nil)) : nil
            if let move = smart ?? free.randomElement() { cells[move] = "◯" }
            busy = false
            _ = end()
        }
    }
}

struct PairsView: View {
    @EnvironmentObject var store: Store
    @State private var cards: [String] = []
    @State private var open: [Int] = []
    @State private var found: Set<Int> = []
    @State private var moves = 0

    var body: some View {
        Page(title: "Найди пары") {
            Text(found.count == cards.count && !cards.isEmpty ? "Все пары за \(moves) ходов!" : "Ходов: \(moves)").font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 8) {
                ForEach(cards.indices, id: \.self) { i in
                    let visible = open.contains(i) || found.contains(i)
                    Button { tap(i) } label: {
                        Text(visible ? cards[i] : "✨").font(.system(size: 34))
                            .frame(maxWidth: .infinity, minHeight: 80)
                            .background(visible ? Color.neonViolet.opacity(0.6) : .white.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
            Button("Заново") { reset() }.buttonStyle(.glass)
        }
        .onAppear { if cards.isEmpty { reset() } }
    }
    private func reset() {
        let all = ["🌸", "🐱", "🍙", "⭐️", "🎀", "🍓", "🦊", "🎧"]
        cards = (all + all).shuffled()
        open = []; found = []; moves = 0
    }
    private func tap(_ i: Int) {
        guard open.count < 2, !open.contains(i), !found.contains(i) else { return }
        open.append(i)
        guard open.count == 2 else { return }
        moves += 1
        if cards[open[0]] == cards[open[1]] {
            found.formUnion(open)
            open = []
            if found.count == cards.count { store.reward(6); Sound.play("sugoi", "yay") } else { Sound.play("nya") }
        } else {
            Task { try? await Task.sleep(for: .milliseconds(800)); open = [] }
        }
    }
}

struct MathView: View {
    @EnvironmentObject var store: Store
    @AppStorage("math.best") private var best = 0
    @State private var a = 0
    @State private var b = 0
    @State private var sign = "+"
    @State private var options: [Int] = []
    @State private var score = 0
    @State private var until: Date?

    var body: some View {
        Page(title: "Устный счёт") {
            Text("Рекорд: \(best)").font(.footnote)
            if let end = until {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text("Осталось \(max(Int(end.timeIntervalSince(ctx.date).rounded()), 0)) с, верно \(score)").font(.headline)
                }
                Text("\(a) \(sign) \(b) = ?").font(.system(size: 40, weight: .heavy, design: .rounded)).frame(maxWidth: .infinity).card()
                ForEach(options, id: \.self) { o in
                    Button { pick(o) } label: { Text("\(o)").font(.title2.bold()).frame(maxWidth: .infinity) }.buttonStyle(.glass)
                }
            } else {
                Text(score > 0 ? "Результат: \(score)" : "30 секунд, сколько успеешь").font(.title3.bold())
                Button("Старт") { start() }.buttonStyle(.glassProminent)
            }
        }
    }
    private var answer: Int { sign == "+" ? a + b : sign == "−" ? a - b : a * b }
    private func start() {
        score = 0
        let end = Date().addingTimeInterval(30)
        until = end
        next()
        Task {
            try? await Task.sleep(for: .seconds(30))
            guard until == end else { return }
            until = nil
            if score > best { best = score; Sound.play("sugoi") } else { Sound.play("yay") }
            if score >= 10 { store.reward(5) }
        }
    }
    private func next() {
        sign = ["+", "−", "×"].randomElement()!
        if sign == "×" { a = .random(in: 2...9); b = .random(in: 2...9) }
        else { a = .random(in: 20...99); b = .random(in: 2...(sign == "−" ? a : 60)) }
        var set: Set<Int> = [answer]
        while set.count < 4 { set.insert(answer + [-10, -2, -1, 1, 2, 10, 9, -9].randomElement()!) }
        options = set.shuffled()
    }
    private func pick(_ o: Int) {
        if o == answer { score += 1; UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        else { score = max(score - 1, 0); Sound.play("oi") }
        next()
    }
}

struct GuessView: View {
    @EnvironmentObject var store: Store
    @State private var secret = Int.random(in: 1...100)
    @State private var text = ""
    @State private var hint = "Я загадала число от 1 до 100"
    @State private var tries = 0
    @State private var done = false

    var body: some View {
        Page(title: "Угадай число") {
            Heroine(lines: [], height: 200, mood: done ? "happy" : "wink")
            Text(hint).font(.headline).multilineTextAlignment(.center)
            Text("Попыток: \(tries)").font(.footnote)
            if done {
                Button("Ещё раз") { secret = .random(in: 1...100); tries = 0; done = false; hint = "Загадала новое" }.buttonStyle(.glassProminent)
            } else {
                HStack {
                    TextField("Число", text: $text).keyboardType(.numberPad)
                    Button("Проверить") { check() }.buttonStyle(.glassProminent)
                }
                .card(18)
            }
        }
    }
    private func check() {
        guard let n = Int(text) else { return }
        tries += 1
        text = ""
        if n == secret { hint = "Угадал! Это \(n)"; done = true; store.reward(tries <= 7 ? 5 : 2); Sound.play("sugoi", "yay") }
        else { hint = n < secret ? "Больше, чем \(n)" : "Меньше, чем \(n)"; Sound.play("uguu", "hehe") }
    }
}
