import SwiftUI

@main
struct PerevodApp: App {
    @StateObject private var store = Store()
    @StateObject private var quiz = Quiz()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            TabView {
                Tab("Юки", systemImage: "sparkles") { YukiView() }
                Tab("Смены", systemImage: "calendar") { ShiftsView() }
                Tab("Деньги", systemImage: "rublesign.circle") { MoneyView() }
                Tab("Аниме", systemImage: "play.rectangle") { AnimeView() }
                Tab("Ещё", systemImage: "square.grid.2x2") { MoreView() }
            }
            .environmentObject(store)
            .environmentObject(quiz)
            .onAppear { Notifier.start(); store.replan() }
            .onChange(of: phase) { if phase == .active { store.replan() } }
            .tint(.neonCyan)
            .preferredColorScheme(.dark)
        }
    }
}
