import SwiftUI

@main
struct PerevodApp: App {
    @StateObject private var store = Store()
    var body: some Scene {
        WindowGroup {
            TabView {
                Tab("Юки", systemImage: "sparkles") { YukiView() }
                Tab("Смены", systemImage: "calendar") { ShiftsView() }
                Tab("Деньги", systemImage: "rublesign.circle") { MoneyView() }
                Tab("Перевод", systemImage: "waveform.badge.mic") { ContentView() }
            }
            .environmentObject(store)
            .tint(.neonCyan)
            .preferredColorScheme(.dark)
        }
    }
}
