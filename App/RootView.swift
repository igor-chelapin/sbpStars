import SwiftUI
import SceneKit

struct Scene3D: UIViewRepresentable {
    let view: SCNView
    func makeUIView(context: Context) -> SCNView { view }
    func updateUIView(_ uiView: SCNView, context: Context) {}
}

struct RootView: View {
    @StateObject private var game = Game()
    @State private var lastLook = CGSize.zero
    @State private var knob = CGSize.zero
    private let blood = Color(red: 0.75, green: 0.05, blue: 0.08)

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            Scene3D(view: game.view).ignoresSafeArea()
            Color.red.opacity(game.redness * 0.6).ignoresSafeArea().allowsHitTesting(false)
            switch game.phase {
            case .menu: menu
            case .story: story
            case .play: controls
            case .dead: dead
            case .choice: choice
            case .end: menu
            }
        }
    }

    private func button(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 17, weight: .semibold, design: .serif))
                .padding(.horizontal, 22).padding(.vertical, 12)
                .background(blood.opacity(0.75), in: Capsule())
                .foregroundStyle(.white)
        }
    }

    private var menu: some View {
        VStack(spacing: 18) {
            Text("ТАМБОВСКИЙ ГУЛЬ").font(.system(size: 42, weight: .black, design: .serif)).foregroundStyle(blood)
            Text("демо · играй в наушниках").foregroundStyle(.gray)
            button("Начать") { game.newGame() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
    }

    private var story: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 30) {
                Text(game.card).font(.system(size: 22, design: .serif)).multilineTextAlignment(.center).foregroundStyle(.white)
                Text("коснись, чтобы дальше").font(.caption).foregroundStyle(.gray)
            }.padding(40)
        }
        .contentShape(Rectangle())
        .onTapGesture { game.next() }
    }

    private var dead: some View {
        VStack(spacing: 20) {
            Text("ТЕБЯ СЪЕЛИ").font(.system(size: 38, weight: .black, design: .serif)).foregroundStyle(blood)
            button("Ещё раз") { game.retry() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.9).ignoresSafeArea())
    }

    private var choice: some View {
        VStack(spacing: 20) {
            Text("За соседской дверью кто-то не спит. Пахнет едой.").font(.system(size: 20, design: .serif))
            button("Пройти мимо и запереться") { game.choose(eat: false) }
            button("Постучать") { game.choose(eat: true) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.92).ignoresSafeArea())
    }

    private func bar(_ name: String, _ value: Float, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Text(name).font(.caption2).frame(width: 78, alignment: .leading)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.15)).frame(width: 100, height: 6)
                Capsule().fill(color).frame(width: CGFloat(max(0, value)), height: 6)
            }
        }.foregroundStyle(.white.opacity(0.8))
    }

    private var controls: some View {
        ZStack {
            // правая часть экрана крутит камеру
            HStack(spacing: 0) {
                Color.clear.allowsHitTesting(false)
                Color.clear.contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 1)
                        .onChanged { v in
                            game.look(v.translation.width - lastLook.width, v.translation.height - lastLook.height)
                            lastLook = v.translation
                        }
                        .onEnded { _ in lastLook = .zero })
            }.ignoresSafeArea()

            VStack {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        bar("Здоровье", game.health, blood)
                        bar("Силы", game.stamina, .gray)
                        if game.hunger > 0 {
                            bar("Голод", game.hunger, .orange)
                            bar("Человек", game.humanity, .cyan)
                        }
                    }
                    Spacer()
                    Text(game.goal).font(.footnote).foregroundStyle(.white.opacity(0.85))
                }
                Text(game.thought).font(.system(size: 17, design: .serif)).italic()
                    .multilineTextAlignment(.center).foregroundStyle(.white).padding(.top, 4)
                    .allowsHitTesting(false)
                Spacer()
                HStack(alignment: .bottom) {
                    joystick
                    Spacer()
                    VStack(alignment: .trailing, spacing: 10) {
                        if !game.prompt.isEmpty { button(game.prompt) { game.use() } }
                        if game.canStrike { button("КОГТИ") { game.strike() } }
                        if game.hunger > 0 {
                            hold("Я ЧЕЛОВЕК", game.holding) { game.holding = $0 }
                        }
                        HStack(spacing: 10) {
                            hold("БЕГ", game.running) { game.running = $0 }
                            Button { game.flash.toggle() } label: {
                                Image(systemName: game.flash ? "flashlight.on.fill" : "flashlight.off.fill")
                                    .frame(width: 54, height: 44).background(.white.opacity(0.15), in: Capsule()).foregroundStyle(.white)
                            }
                        }
                    }
                }
            }.padding(.horizontal, 20).padding(.vertical, 10)
        }
        .onDisappear { knob = .zero; lastLook = .zero }
    }

    private func hold(_ title: String, _ on: Bool, _ set: @escaping (Bool) -> Void) -> some View {
        Text(title).font(.system(size: 14, weight: .bold))
            .padding(.horizontal, 20).frame(height: 44)
            .background(.white.opacity(on ? 0.4 : 0.15), in: Capsule())
            .foregroundStyle(.white)
            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in set(true) }.onEnded { _ in set(false) })
    }

    private var joystick: some View {
        ZStack {
            Circle().fill(.white.opacity(0.08)).frame(width: 130, height: 130)
            Circle().fill(.white.opacity(0.3)).frame(width: 52, height: 52).offset(knob)
        }
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { v in
                var dx = v.location.x - 65, dy = v.location.y - 65
                let len = max(1, (dx * dx + dy * dy).squareRoot())
                if len > 45 { dx *= 45 / len; dy *= 45 / len }
                knob = CGSize(width: dx, height: dy)
                game.move = CGSize(width: dx / 45, height: dy / 45)
            }
            .onEnded { _ in knob = .zero; game.move = .zero })
    }
}
