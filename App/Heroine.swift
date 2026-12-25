import SwiftUI

enum Outfit: String, CaseIterable {
    case auto, base, hoodie, sweater, newyear, kimono, suit
    var name: String {
        switch self { case .auto: "По погоде и дню"; case .base: "Техно-куртка"; case .hoodie: "Худи"; case .sweater: "Свитер"; case .newyear: "Новогодний"; case .kimono: "Кимоно"; case .suit: "Деловой костюм" }
    }
    /// "auto": New Year from 15 December to 14 January, a sweater in frost, a hoodie on days off.
    func image(cold: Bool) -> String {
        if self != .auto { return "y_" + rawValue }
        let c = Schedule.calendar.dateComponents([.month, .day], from: Date())
        if (c.month == 12 && c.day! >= 15) || (c.month == 1 && c.day! <= 14) { return "y_newyear" }
        if cold { return "y_sweater" }
        return Schedule.shift(Date()) == .off ? "y_hoodie" : "y_base"
    }
}

/// Yuki: breathes, blinks, talks, changes mood and reacts to taps.
struct Heroine: View {
    let lines: [String]
    var height: CGFloat = 150
    var talking = false
    var mood = ""
    @EnvironmentObject var weather: Weather
    @AppStorage("yuki.outfit") private var outfit = Outfit.auto.rawValue
    @State private var blink = false
    @State private var tapped = ""
    @State private var index = 0
    @State private var taps = 0
    @State private var hop = false

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                ZStack {
                    Image((Outfit(rawValue: outfit) ?? .auto).image(cold: (weather.now?.feels ?? 0) < -5)).resizable().scaledToFit()
                    if let face = face(t) { Image("y_" + face).resizable().scaledToFit() }
                }
                .scaleEffect(x: 1, y: 1 + CGFloat(sin(t * 2.1)) * 0.008, anchor: .bottom)
                .rotationEffect(.degrees(sin(t * 0.9) * 0.6), anchor: .bottom)
            }
            .frame(width: height * 0.75, height: height)
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.86), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            .shadow(color: .neonViolet.opacity(0.8), radius: 14)
            .offset(y: hop ? -12 : 0)
            .onTapGesture { react() }
            .onLongPressGesture(minimumDuration: 0.4) { purr() }

            if !lines.isEmpty {
                Text(taps >= 7 ? "Ну всё, всё! Щекотно же!" : lines[index % lines.count])
                    .font(.callout.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card(20)
                    .contentTransition(.opacity)
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Double.random(in: 2.5...5)))
                blink = true
                try? await Task.sleep(for: .milliseconds(130))
                blink = false
            }
        }
    }

    private func face(_ t: Double) -> String? {
        if !tapped.isEmpty { return tapped }
        if talking { return Int(t * 7) % 2 == 0 ? "talk" : nil }
        if ["happy", "sad", "wow", "wink"].contains(mood) { return mood }
        return blink ? "blink" : nil
    }

    private func purr() {
        Sound.play("purr")
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        taps = 0
        tapped = "happy"
        Task { try? await Task.sleep(for: .seconds(2.6)); tapped = "" }
    }

    private func react() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        taps += 1
        let mine = taps
        withAnimation(.spring(response: 0.25, dampingFraction: 0.4)) {
            hop = true; index += 1
            tapped = taps >= 7 ? "wow" : ["happy", "wink", "happy", "wow"].randomElement()!
        }
        if taps >= 7 { Sound.play("kya", "baka") }
        else if tapped == "happy" { Sound.play("giggle", "nya", "nyan", "ohayo") }
        else if tapped == "wink" { Sound.play("hehe", "mrr", "nya") }
        else { Sound.play("oi", "uwaa") }
        Task {
            try? await Task.sleep(for: .milliseconds(180))
            withAnimation(.spring) { hop = false }
            try? await Task.sleep(for: .seconds(1.4))
            if mine == taps { tapped = ""; taps = 0 }
        }
    }
}
