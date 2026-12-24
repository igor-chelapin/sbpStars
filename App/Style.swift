import SwiftUI

extension Color {
    static let neonCyan = Color(red: 0.18, green: 0.95, blue: 1.0)
    static let neonPink = Color(red: 1.0, green: 0.25, blue: 0.71)
    static let neonViolet = Color(red: 0.55, green: 0.32, blue: 1.0)
}

/// Drifting neon blobs, so the glass has something to refract.
struct NeonBackground: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            Canvas { g, size in
                g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.04, green: 0.02, blue: 0.11)))
                let blobs: [(Color, Double, Double, Double)] = [
                    (.neonViolet, 0.2, 0.15, 0.21), (.neonPink, 0.85, 0.45, 0.16),
                    (.neonCyan, 0.15, 0.75, 0.13), (.neonViolet, 0.8, 0.9, 0.19)]
                for (i, b) in blobs.enumerated() {
                    let x = size.width * b.1 + CGFloat(sin(t * b.3 + Double(i))) * 70
                    let y = size.height * b.2 + CGFloat(cos(t * b.3 * 1.3 + Double(i) * 2)) * 90
                    let r = size.width * 0.55
                    g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                           with: .radialGradient(Gradient(colors: [b.0.opacity(0.42), .clear]), center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
                }
                for i in 0..<28 {
                    let s = Double(i)
                    let x = (s * 97.3).truncatingRemainder(dividingBy: 1000) / 1000 * size.width
                    let speed = 8 + (s * 3).truncatingRemainder(dividingBy: 17)
                    let y = size.height - CGFloat((t * speed + s * 61).truncatingRemainder(dividingBy: Double(size.height + 1)))
                    let d = CGFloat(1.5 + (s * 0.7).truncatingRemainder(dividingBy: 2.5))
                    let c: Color = i % 2 == 0 ? .neonCyan : .neonPink
                    g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)), with: .color(c.opacity(0.7)))
                }
            }
        }
        .ignoresSafeArea()
    }
}

extension View {
    func card(_ radius: CGFloat = 24) -> some View {
        self.padding(14).glassEffect(.regular, in: RoundedRectangle(cornerRadius: radius))
    }
}

/// Neon heroine: breathes, sways, blinks and reacts to taps.
struct Heroine: View {
    let lines: [String]
    var height: CGFloat = 150
    var talking = false
    @State private var blink = false
    @State private var happy = false
    @State private var index = 0
    @State private var hop = false

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            TimelineView(.animation) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                ZStack {
                    Image("n_back").resizable().scaledToFit()
                        .rotationEffect(.degrees(sin(t * 1.4) * 1.6), anchor: .top)
                    Group {
                        Image(happy || (talking && Int(t * 7) % 2 == 0) ? "n_happy" : "n_base").resizable().scaledToFit()
                        Image(happy || blink ? "n_closed" : "n_eyes").resizable().scaledToFit()
                        Image("n_front").resizable().scaledToFit()
                            .rotationEffect(.degrees(sin(t * 1.4 + 0.7) * 0.7), anchor: .top)
                    }
                    .offset(y: CGFloat(sin(t * 2.1)) * 2)
                }
                .scaleEffect(x: 1, y: 1 + CGFloat(sin(t * 2.1)) * 0.008, anchor: .bottom)
            }
            .frame(width: height * 0.94, height: height)
            .shadow(color: .neonViolet.opacity(0.8), radius: 16)
            .offset(y: hop ? -12 : 0)
            .onTapGesture { react() }

            if !lines.isEmpty {
                Text(lines[index % lines.count])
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

    private func react() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.spring(response: 0.25, dampingFraction: 0.4)) { hop = true; happy = true; index += 1 }
        Task {
            try? await Task.sleep(for: .milliseconds(180))
            withAnimation(.spring) { hop = false }
            try? await Task.sleep(for: .seconds(1.2))
            happy = false
        }
    }
}
