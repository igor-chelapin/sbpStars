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
                    let phase: Double = t * b.3
                    let dx: Double = sin(phase + Double(i)) * 70.0
                    let dy: Double = cos(phase * 1.3 + Double(i) * 2.0) * 90.0
                    let x: CGFloat = size.width * CGFloat(b.1) + CGFloat(dx)
                    let y: CGFloat = size.height * CGFloat(b.2) + CGFloat(dy)
                    let r: CGFloat = size.width * 0.55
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

