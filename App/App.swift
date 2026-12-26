import SwiftUI

@main
struct PerevodApp: App {
    @StateObject private var store = Store()
    @StateObject private var quiz = Quiz()
    @StateObject private var weather = Weather()
    @StateObject private var bridge = ChatBridge()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            TabView(selection: $bridge.tab) {
                Tab("Юки", systemImage: "sparkles", value: 0) { YukiView() }
                Tab("Смены", systemImage: "calendar", value: 1) { ShiftsView() }
                Tab("Деньги", systemImage: "rublesign.circle", value: 2) { MoneyView() }
                Tab("Дом", systemImage: "house", value: 5) { HomeView() }
                Tab("Аниме", systemImage: "play.rectangle", value: 3) { AnimeView() }
                Tab("Ещё", systemImage: "square.grid.2x2", value: 4) { MoreView() }
            }
            .environmentObject(bridge)
            .environmentObject(store)
            .environmentObject(quiz)
            .environmentObject(weather)
            .onAppear { Notifier.start(); store.replan(); weather.refresh() }
            .onChange(of: phase) { if phase == .active { store.replan(); weather.refresh() } }
            .tint(.neonCyan)
            .preferredColorScheme(.dark)
        }
    }
}
