import SwiftUI
import WebKit

struct ContentView: View {
    @EnvironmentObject var bridge: Bridge

    init() {}

    var body: some View {
        WebShell(bridge: bridge)
            .ignoresSafeArea()
            .background(Color(red: 6 / 255, green: 8 / 255, blue: 11 / 255).ignoresSafeArea())
            .statusBarHidden(false)
    }
}

struct WebShell: UIViewRepresentable {
    let bridge: Bridge
    func makeUIView(context: Context) -> WKWebView { bridge.makeWebView() }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
