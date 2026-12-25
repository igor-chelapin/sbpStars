import SwiftUI

/// Yuki as a pet: she gets hungry and bored with time, care raises affection and opens outfits.
struct Pet: Codable {
    var food = 80.0
    var joy = 80.0
    var love = 0
    var updated = Date()
    var fed = Date.distantPast
    var petted = Date.distantPast
    var played = Date.distantPast

    func now(_ date: Date = Date()) -> Pet {
        var p = self
        let hours = max(date.timeIntervalSince(updated) / 3600, 0)
        p.food = max(food - hours * 4, 0)
        p.joy = max(joy - hours * 3, 0)
        p.updated = date
        return p
    }
    static let unlock: [(Outfit, Int)] = [(.kimono, 50), (.suit, 150)]
}

struct PetView: View {
    @EnvironmentObject var store: Store
    @AppStorage("yuki.outfit") private var outfit = Outfit.auto.rawValue
    @State private var mood = ""
    @State private var said = "Покормишь меня?"
    @AppStorage("yuki.sounds") private var sounds = true

    var body: some View {
        let pet = store.pet.now()
        Page(title: "Забота о Юки") {
            Heroine(lines: [], height: 300, mood: mood.isEmpty ? (pet.food < 30 || pet.joy < 30 ? "sad" : "") : mood)
            Text(said).font(.headline).multilineTextAlignment(.center)
            Toggle("Звуки Юки (долгое нажатие на неё: мурлыкает)", isOn: $sounds).font(.footnote).card(16)
            VStack(spacing: 8) {
                bar("Сытость", pet.food, .neonCyan)
                bar("Настроение", pet.joy, .neonPink)
                Text("Привязанность: \(pet.love)").font(.subheadline.bold())
            }
            .card()
            HStack {
                Button("🍙 Покормить") { feed() }
                Button("🤗 Погладить") { stroke() }
            }
            .buttonStyle(.glassProminent)
            NavigationLink { GamesView() } label: { Label("Ещё игры: для ума", systemImage: "brain").frame(maxWidth: .infinity) }.buttonStyle(.glass)
            VStack(spacing: 6) {
                Text("Камень, ножницы, бумага").font(.subheadline)
                HStack {
                    ForEach(["✊", "✌️", "✋"], id: \.self) { m in Button(m) { play(m) }.font(.largeTitle).buttonStyle(.glass) }
                }
            }
            .card()
            VStack(alignment: .leading, spacing: 8) {
                Text("Наряды за привязанность").font(.headline)
                ForEach(Pet.unlock, id: \.0) { item, need in
                    HStack {
                        Text(item.name)
                        Spacer()
                        if pet.love >= need { Button(outfit == item.rawValue ? "Надето" : "Надеть") { outfit = item.rawValue }.buttonStyle(.glass) }
                        else { Text("🔒 \(need)").foregroundStyle(.secondary) }
                    }
                }
                Button("Обычный выбор по погоде") { outfit = Outfit.auto.rawValue }.font(.footnote)
            }
            .card()
        }
    }

    private func bar(_ name: String, _ v: Double, _ color: Color) -> some View {
        HStack {
            Text(name).font(.caption).frame(width: 90, alignment: .leading)
            ProgressView(value: v, total: 100).tint(color)
        }
    }
    /// Affection grows at most once an hour for each kind of care.
    private func care(_ last: WritableKeyPath<Pet, Date>, love: Int, food: Double = 0, joy: Double = 0) {
        var p = store.pet.now()
        p.food = min(p.food + food, 100)
        p.joy = min(p.joy + joy, 100)
        if Date().timeIntervalSince(p[keyPath: last]) > 3600 { p.love += love; p[keyPath: last] = Date() }
        store.pet = p
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }
    private func show(_ face: String, _ text: String) {
        mood = face
        said = text
        Task { try? await Task.sleep(for: .seconds(2.5)); if said == text { mood = "" } }
    }
    private func feed() {
        if store.pet.now().food > 95 { Sound.play("hmpf"); show("wow", "Я больше не могу, лопну!"); return }
        care(\.fed, love: 5, food: 30)
        Sound.play("yum", "yay")
        show("happy", ["Вкуснятина!", "Спасибо, Игорёк!", "Ещё бы чаю…"].randomElement()!)
    }
    private func stroke() {
        care(\.petted, love: 3, joy: 20)
        Sound.play("purr")
        show("wink", ["Хи-хи, приятно.", "Ты сегодня добрый.", "Не растрепи причёску!"].randomElement()!)
    }
    private func play(_ mine: String) {
        let all = ["✊", "✌️", "✋"]
        let hers = Int.random(in: 0..<3)
        let result = (hers - all.firstIndex(of: mine)! + 3) % 3   // 1: you win, 0: draw
        care(\.played, love: 4, joy: 15)
        if result == 0 { Sound.play("uguu") } else if result == 1 { Sound.play("hmpf", "baka") } else { Sound.play("yay", "hehe") }
        if result == 0 { show("wow", "У меня \(all[hers]). Ничья!") }
        else if result == 1 { show("sad", "У меня \(all[hers]). Ты победил…") }
        else { show("happy", "У меня \(all[hers]). Я выиграла!") }
    }
}

struct Sector: Shape {
    let start: Double, end: Double
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.midY))
        p.addArc(center: CGPoint(x: r.midX, y: r.midY), radius: r.width / 2, startAngle: .degrees(start), endAngle: .degrees(end), clockwise: false)
        p.closeSubpath()
        return p
    }
}

struct WheelView: View {
    static let ready = [
        ("Поесть", "Пельмени, Паста, Плов, Шаурма, Суп, Яичница, Пицца, Роллы"),
        ("Заняться", "Аниме, Прогулка, Игра, Уборка, Спорт, Поспать, Позвонить родным, Учить вопросы"),
    ]
    @AppStorage("wheel.text") private var text = WheelView.ready[0].1
    @State private var angle = 0.0
    @State private var result = ""
    @State private var spinning = false

    private var options: [String] {
        text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    var body: some View {
        let list = options
        let step = 360.0 / Double(max(list.count, 1))
        let colors: [Color] = [.neonPink, .neonViolet, .neonCyan, .indigo]
        Page(title: "Колесо") {
            ZStack(alignment: .top) {
                ZStack {
                    ForEach(Array(list.enumerated()), id: \.offset) { i, name in
                        let from = -90 + Double(i) * step
                        Sector(start: from, end: from + step).fill(colors[(i + (list.count % 4 == 1 && i == list.count - 1 ? 1 : 0)) % 4].opacity(0.85))
                        Text(name).font(.caption2.bold()).lineLimit(1).frame(width: 90)
                            .offset(x: 85).rotationEffect(.degrees(from + step / 2))
                    }
                }
                .frame(width: 280, height: 280)
                .rotationEffect(.degrees(angle))
                Image(systemName: "arrowtriangle.down.fill").font(.title).offset(y: -12)
            }
            Text(result.isEmpty ? " " : result).font(.title.bold())
            Button("Крутить") { spin(list, step) }.buttonStyle(.glassProminent).disabled(spinning || list.count < 2)
            HStack {
                ForEach(WheelView.ready, id: \.0) { name, value in Button(name) { text = value; result = "" }.buttonStyle(.glass) }
            }
            TextField("Свои варианты через запятую", text: $text, axis: .vertical).lineLimit(2...5).card(18)
        }
    }

    private func spin(_ list: [String], _ step: Double) {
        spinning = true
        result = ""
        let win = Int.random(in: 0..<list.count)
        // The pointer is at the top, where sector 0 starts.
        let target = 360 - (Double(win) + Double.random(in: 0.2...0.8)) * step
        withAnimation(.timingCurve(0.15, 0.7, 0.2, 1, duration: 3.5)) {
            angle += 360 * 5 + (target - angle.truncatingRemainder(dividingBy: 360))
        }
        Task {
            try? await Task.sleep(for: .seconds(3.6))
            result = list[win]
            spinning = false
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }
}

struct WeekendView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var weather: Weather
    @State private var seed = 0

    private var offDay: Date {
        let cal = Schedule.calendar
        for i in 0..<10 {
            let d = cal.date(byAdding: .day, value: i, to: Date())!
            if Schedule.shift(d) == .off { return d }
        }
        return Date()
    }

    var body: some View {
        let day = offDay
        let forecast = weather.now?.days.first { $0.id == Schedule.key(day) }
        let bad = forecast.map { $0.rain >= 60 || $0.max < -10 } ?? false
        let ideas = bad
            ? ["Марафон аниме с чаем", "Приготовить что-то новое", "Разобрать шкаф", "Поиграть на компьютере", "Выспаться", "Поучить английский", "Позвонить родным"]
            : ["Прогулка в парке", "Съездить в гости", "Сходить в кино", "Пробежка или зарядка", "Фото города на телефон", "Встретиться с друзьями", "Пройтись по рынку"]
        Page(title: "Выходной") {
            VStack(alignment: .leading, spacing: 6) {
                Text(title(day)).font(.title3.bold())
                if let f = forecast {
                    Text("\(Weather.word(f.code).1) \(Weather.word(f.code).0), от \(Weather.degrees(f.min)) до \(Weather.degrees(f.max)), осадки \(f.rain)%")
                } else { Text("Прогноза на этот день пока нет.").font(.footnote) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            block("Идеи от Юки", Array(ideas.shuffled().prefix(3)))
            Button("Другие идеи") { seed += 1 }.buttonStyle(.glass).id(seed)
            block("Твои цели", store.goals.filter { !$0.done }.prefix(3).map(\.title))
            block("Купить", store.shopping.filter { !$0.done }.map(\.text))
            block("Оплатить", store.payments.filter { $0.daysLeft <= 7 }.map { "\($0.name): \(rub($0.amount))" })
        }
        .onAppear { weather.refresh() }
    }

    @ViewBuilder private func block(_ name: String, _ lines: [String]) -> some View {
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(.headline)
                ForEach(lines, id: \.self) { Text("• " + $0) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }
    private func title(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Schedule.calendar.locale; f.dateFormat = "EEEE, d MMMM"
        return "Выходной: " + f.string(from: d)
    }
}
