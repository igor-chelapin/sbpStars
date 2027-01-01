import SwiftUI

@main
struct GhoulApp: App {
    var body: some Scene {
        WindowGroup { RootView().preferredColorScheme(.dark).statusBarHidden() }
    }
}
