import SwiftUI

@main
struct OverloadWatchApp: App {
    @StateObject private var store = WatchStore()
    @State private var splash = true

    init() { WFonts.register() }

    var body: some Scene {
        WindowGroup {
            ZStack {
                ContentView().environmentObject(store)
                if splash {
                    WSplashView { splash = false }
                        .transition(.opacity)
                }
            }
        }
    }
}
