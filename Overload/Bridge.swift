import SwiftUI
import Combine
import UIKit
import WebKit
import PhotosUI
import WatchConnectivity
import UserNotifications

/// Runs the Overload app (the exact same screens, animations and photos as before)
/// and connects it to the iPhone: on-device storage, haptics, lock-screen rest alerts,
/// photo picker, file export, and the Apple Watch.
@MainActor
final class Bridge: NSObject, ObservableObject {
    private(set) var webView: WKWebView?
    private var pageReady = false

    /// The app's saved data, exactly as the page stores it (kept as raw JSON so nothing is ever dropped).
    private var raw: [String: Any] = [:]
    /// Recent watch actions, re-applied if the page ever saves an older copy.
    private var recentOps: [WatchOp] = []

    private let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private var stateURL: URL { docs.appendingPathComponent("overload-state.json") }
    private var opsURL: URL { docs.appendingPathComponent("overload-watch-ops.json") }
    private var blobDir: URL { docs.appendingPathComponent("blobs", isDirectory: true) }

    override init() {
        super.init()
        try? FileManager.default.createDirectory(at: blobDir, withIntermediateDirectories: true)
        if let d = try? Data(contentsOf: stateURL),
           let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] { raw = obj }
        if let d = try? Data(contentsOf: opsURL), let ops = try? JSONDecoder().decode([WatchOp].self, from: d) { recentOps = ops }
        UNUserNotificationCenter.current().delegate = self
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
        updateIdleTimer()
    }

    // MARK: - Web view

    func makeWebView() -> WKWebView {
        if let webView { return webView }
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(self, forURLScheme: "overload")
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsInlineMediaPlayback = true
        let ucc = WKUserContentController()
        ucc.add(WeakHandler(self), name: "overload")
        ucc.addUserScript(WKUserScript(source: shimScript(), injectionTime: .atDocumentStart, forMainFrameOnly: true))
        config.userContentController = ucc

        let wv = WKWebView(frame: .zero, configuration: config)
        wv.isOpaque = false
        wv.backgroundColor = UIColor(red: 6 / 255, green: 8 / 255, blue: 11 / 255, alpha: 1)
        wv.scrollView.backgroundColor = wv.backgroundColor
        wv.scrollView.contentInsetAdjustmentBehavior = .never
        wv.scrollView.bounces = false
        wv.allowsBackForwardNavigationGestures = false
        wv.allowsLinkPreview = false
        wv.navigationDelegate = self
        if #available(iOS 16.4, *) { wv.isInspectable = true }
        webView = wv
        wv.load(URLRequest(url: URL(string: "overload://app/index.html")!))
        return wv
    }

    private func shimScript() -> String {
        let initial: String
        if !raw.isEmpty, let d = try? JSONSerialization.data(withJSONObject: raw), let s = String(data: d, encoding: .utf8) {
            initial = s
        } else {
            // First launch: start empty. Restore your history from More → Restore.
            initial = #"{"v":1,"updatedAt":0,"history":{},"gyms":{},"bodyweight":[],"session":null,"sessionLog":[],"photos":[]}"#
        }
        return """
        (function(){
          window.__nat=function(m){try{window.webkit.messageHandlers.overload.postMessage(m)}catch(e){}};
          window.__overloadInitial=\(initial);
          window.__overloadUploadDone=function(id,o){var c=window.__upl&&window.__upl[id];if(!c)return;delete window.__upl[id];if(o)c.res(o);else c.rej(new Error("upload failed"))};
          navigator.vibrate=function(p){window.__nat({type:"haptic",p:p});return true};
          window.claude={use:async function(n){
            if(n==="db")return{doc:function(){return{
              get:async function(){var d=window.__overloadInitial;return{exists:!!d,data:function(){return d}}},
              set:async function(d){window.__overloadInitial=d;window.__nat({type:"save",data:JSON.stringify(d)})}
            }}};
            if(n==="user")return{id:async function(){return "iphone"}};
            if(n==="downloads")return{save:async function(o){window.__nat({type:"export",filename:o.filename,data:String(o.data)})}};
            if(n==="assets")return{
              upload:function(blob){return new Promise(function(res,rej){
                var r=new FileReader();
                r.onload=function(){
                  var id="u"+Date.now()+Math.random().toString(36).slice(2);
                  window.__upl=window.__upl||{};window.__upl[id]={res:res,rej:rej};
                  window.__nat({type:"upload",cb:id,b64:String(r.result).split(",")[1],ct:blob.type||"image/jpeg"});
                };
                r.onerror=rej;r.readAsDataURL(blob);
              })},
              list:async function(){return{assets:[],usage:{}}},
              delete:async function(){}
            };
            return null;
          }};
        })();
        """
    }

    private func js(_ code: String) {
        guard pageReady, let webView else { return }
        webView.evaluateJavaScript(code, completionHandler: nil)
    }

    private func stateJSON() -> String? {
        guard let d = try? JSONSerialization.data(withJSONObject: raw) else { return nil }
        return String(data: d, encoding: .utf8)
    }

    /// Hands the latest data to the page (after the watch logged something, or on returning to the app).
    func refreshPage() {
        guard let s = stateJSON() else { return }
        js("window.__overloadReplaceState&&window.__overloadReplaceState(\(s))")
    }

    // MARK: - Saving

    private func writeState() {
        if let d = try? JSONSerialization.data(withJSONObject: raw) { try? d.write(to: stateURL, options: .atomic) }
        if let d = try? JSONEncoder().encode(recentOps) { try? d.write(to: opsURL, options: .atomic) }
        pushToWatch()
        updateIdleTimer()
    }

    private func decodedState() -> AppState? {
        guard let d = try? JSONSerialization.data(withJSONObject: raw) else { return nil }
        return try? JSONDecoder().decode(AppState.self, from: d)
    }

    /// Writes the known fields back into the raw JSON, keeping anything else the page stores (like photos).
    private func merge(_ s: AppState) {
        guard let d = try? JSONEncoder().encode(s),
              let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return }
        for (k, v) in obj { raw[k] = v }
    }

    /// The page saved. If it was missing any watch sets (an older copy), add them back.
    private func pageSaved(_ json: String) {
        guard let d = json.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return }
        raw = obj
        if var s = decodedState() {
            let have = Set(s.appliedOps)
            let missing = recentOps.filter { !have.contains($0.id) }
            if !missing.isEmpty {
                for op in missing { s.apply(op) }
                merge(s)
                raw["updatedAt"] = DayClock.nowMs
                writeState()
                refreshPage()
                return
            }
        }
        writeState()
    }

    private func updateIdleTimer() {
        // Keep the screen awake while a workout is running today.
        let s = raw["session"] as? [String: Any]
        UIApplication.shared.isIdleTimerDisabled = (s?["date"] as? String) == DayClock.today
    }

    // MARK: - Watch

    fileprivate func receiveWatchOp(_ d: Data) {
        guard let op = try? JSONDecoder().decode(WatchOp.self, from: d) else { return }
        var s = decodedState() ?? AppState()
        if s.appliedOps.contains(op.id) { pushToWatch(); return }
        let res = s.apply(op)
        merge(s)
        raw["updatedAt"] = DayClock.nowMs
        recentOps.append(op)
        if recentOps.count > 300 { recentOps.removeFirst(recentOps.count - 300) }
        writeState()
        refreshPage()
        if res == .celebrate, let day = s.todaySession()?.day {
            js("window.__overloadCelebrate&&window.__overloadCelebrate('\(day)')")
        }
        if op.kind == .logSet {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    func pushToWatch() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled,
              let s = decodedState(), let d = try? JSONEncoder().encode(s.watchSnapshot()) else { return }
        try? session.updateApplicationContext(["s": d])
    }

    // MARK: - Messages from the page

    fileprivate func handle(_ body: Any) {
        guard let m = body as? [String: Any], let type = m["type"] as? String else { return }
        switch type {
        case "save":
            if let json = m["data"] as? String { pageSaved(json) }
        case "haptic":
            haptic(m["p"])
        case "rest":
            if let end = m["end"] as? Double { scheduleRest(endMs: end) }
        case "restSkip":
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["rest"])
        case "export":
            if let name = m["filename"] as? String, let data = m["data"] as? String { export(name: name, text: data) }
        case "pickPhoto":
            pickPhoto()
        case "upload":
            if let cb = m["cb"] as? String { upload(cb: cb, b64: m["b64"] as? String, ct: m["ct"] as? String) }
        default:
            break
        }
    }

    private func upload(cb: String, b64: String?, ct: String?) {
        guard let b64, let data = Data(base64Encoded: b64) else {
            js("window.__overloadUploadDone('\(cb)',null)")
            return
        }
        let id = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        try? data.write(to: blobDir.appendingPathComponent(id), options: .atomic)
        js("window.__overloadUploadDone('\(cb)',{id:'\(id)',url:'/_blob/\(id)',sizeBytes:\(data.count),contentType:'\(ct ?? "image/jpeg")'})")
    }

    private func haptic(_ p: Any?) {
        var total = 15.0
        if let n = p as? Double { total = n }
        else if let arr = p as? [Double] { total = arr.enumerated().filter { $0.offset % 2 == 0 }.map { $0.element }.reduce(0, +) }
        if total >= 250 { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        else if total >= 40 { UIImpactFeedbackGenerator(style: .heavy).impactOccurred() }
        else if total >= 20 { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
        else { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    }

    private func scheduleRest(endMs: Double) {
        let secs = endMs / 1000 - Date().timeIntervalSince1970
        guard secs > 1 else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let c = UNMutableNotificationContent()
            c.title = "Rest over"
            c.body = "Next set. Go."
            c.sound = .default
            center.removePendingNotificationRequests(withIdentifiers: ["rest"])
            center.add(UNNotificationRequest(identifier: "rest", content: c,
                                             trigger: UNTimeIntervalNotificationTrigger(timeInterval: secs, repeats: false)))
        }
    }

    private func topController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var vc = scene?.windows.first { $0.isKeyWindow }?.rootViewController ?? scene?.windows.first?.rootViewController
        while let p = vc?.presentedViewController { vc = p }
        return vc
    }

    private func export(name: String, text: String) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try? text.data(using: .utf8)?.write(to: url, options: .atomic)
        let av = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        av.popoverPresentationController?.sourceView = webView
        topController()?.present(av, animated: true)
    }

    private func pickPhoto() {
        var cfg = PHPickerConfiguration()
        cfg.filter = .images
        cfg.selectionLimit = 1
        let picker = PHPickerViewController(configuration: cfg)
        picker.delegate = self
        topController()?.present(picker, animated: true)
    }

    fileprivate func deliverPhoto(_ image: UIImage) {
        guard let d = image.jpegData(compressionQuality: 0.9) else { return }
        js("window.__overloadPhoto&&window.__overloadPhoto('data:image/jpeg;base64,\(d.base64EncodedString())')")
    }

    // MARK: - Serving the app's files

    fileprivate func file(for url: URL) -> (Data, String)? {
        let path = url.path
        if path == "/" || path == "/index.html" {
            guard let u = Bundle.main.url(forResource: "overload-web", withExtension: "html"),
                  let d = try? Data(contentsOf: u) else { return nil }
            return (d, "text/html")
        }
        if path.hasPrefix("/_blob/") {
            let id = String(path.dropFirst("/_blob/".count))
            guard let d = try? Data(contentsOf: blobDir.appendingPathComponent(id)) else { return nil }
            return (d, "image/jpeg")
        }
        let name = (path as NSString).lastPathComponent
        let ext = (name as NSString).pathExtension
        guard let u = Bundle.main.url(forResource: (name as NSString).deletingPathExtension, withExtension: ext),
              let d = try? Data(contentsOf: u) else { return nil }
        let types = ["jpg": "image/jpeg", "jpeg": "image/jpeg", "png": "image/png", "json": "application/json"]
        return (d, types[ext.lowercased()] ?? "application/octet-stream")
    }
}

// MARK: - WebKit plumbing

extension Bridge: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        pageReady = true
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        pageReady = false
        webView.reload()
    }
}

extension Bridge: WKURLSchemeHandler {
    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url, let found = file(for: url) else {
            urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let data = found.0, mime = found.1
        let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                   headerFields: ["Content-Type": mime, "Content-Length": String(data.count)])!
        urlSchemeTask.didReceive(resp)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}
}

/// Avoids a retain cycle between the web view and the bridge.
@MainActor
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var bridge: Bridge?
    init(_ b: Bridge) { bridge = b }
    func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
        bridge?.handle(message.body)
    }
}

extension Bridge: PHPickerViewControllerDelegate {
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider, provider.canLoadObject(ofClass: UIImage.self) else { return }
        provider.loadObject(ofClass: UIImage.self) { obj, _ in
            guard let img = obj as? UIImage else { return }
            Task { @MainActor in self.deliverPhoto(img) }
        }
    }
}

extension Bridge: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in self.pushToWatch() }
    }
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.pushToWatch() }
    }
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        guard let d = userInfo["op"] as? Data else { return }
        Task { @MainActor in self.receiveWatchOp(d) }
    }
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any],
                             replyHandler: @escaping ([String: Any]) -> Void) {
        let d = message["op"] as? Data
        replyHandler(["ok": true])
        if let d { Task { @MainActor in self.receiveWatchOp(d) } }
    }
}

extension Bridge: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
