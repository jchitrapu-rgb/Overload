import SwiftUI

@main
struct OverloadApp: App {
    @StateObject private var bridge = Bridge()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(bridge)
                .preferredColorScheme(.dark)
        }
        .onChange(of: phase) { _, p in
            // Pick up anything the watch logged while the phone was in your pocket.
            if p == .active { bridge.refreshPage() }
        }
    }
}
