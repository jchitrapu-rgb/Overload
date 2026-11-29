import SwiftUI
import Combine
import WatchKit
import WatchConnectivity

@MainActor
final class WatchStore: NSObject, ObservableObject {
    @Published var state = AppState()
    @Published var pending: [WatchOp] = []
    @Published var celebrateDay: String?
    @Published var hasPhoneData = false

    private let stateURL: URL
    private let pendingURL: URL

    override init() {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        stateURL = dir.appendingPathComponent("watch-state.json")
        pendingURL = dir.appendingPathComponent("watch-pending.json")
        super.init()
        if let d = try? Data(contentsOf: stateURL), let s = try? JSONDecoder().decode(AppState.self, from: d) {
            state = s
            hasPhoneData = true
        }
        if let d = try? Data(contentsOf: pendingURL), let p = try? JSONDecoder().decode([WatchOp].self, from: d) {
            pending = p
        }
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    // MARK: Sending work to the phone

    /// Applies the change on the watch right away, then queues it for the phone.
    @discardableResult
    func send(_ op: WatchOp) -> LogResult? {
        let res = state.apply(op)
        pending.append(op)
        persist()
        transmit(op)
        return res
    }

    private func transmit(_ op: WatchOp, queue: Bool = true) {
        guard WCSession.isSupported(), let d = try? JSONEncoder().encode(op) else { return }
        let s = WCSession.default
        guard s.activationState == .activated else { return }
        // Live path: wakes the iPhone app in the background so the log updates immediately.
        if s.isReachable {
            s.sendMessage(["op": d], replyHandler: { _ in }, errorHandler: { _ in })
        }
        // Guaranteed path: queued by the system and delivered even if the phone is away.
        if queue { s.transferUserInfo(["op": d]) }
    }

    private func persist() {
        if let d = try? JSONEncoder().encode(state) { try? d.write(to: stateURL, options: .atomic) }
        if let d = try? JSONEncoder().encode(pending) { try? d.write(to: pendingURL, options: .atomic) }
    }

    fileprivate func receive(_ d: Data) {
        guard var s = try? JSONDecoder().decode(AppState.self, from: d) else { return }
        let applied = Set(s.appliedOps)
        pending.removeAll { applied.contains($0.id) }
        for op in pending { s.apply(op) }
        let localCelebrated = state.todaySession()?.celebrated ?? false
        if localCelebrated, s.todaySession()?.day == state.todaySession()?.day { s.session?.celebrated = true }
        state = s
        hasPhoneData = true
        persist()
    }

    /// Live re-send only; the system already keeps the queued copies.
    fileprivate func resendPending() { pending.forEach { transmit($0, queue: false) } }

    var syncLabel: String {
        if !hasPhoneData { return "Open Overload on your iPhone once to sync" }
        if pending.isEmpty { return "Synced with iPhone" }
        return "\(pending.count) change\(pending.count == 1 ? "" : "s") waiting for iPhone"
    }

    // MARK: Workout actions

    func openDay(_ day: String) {
        if state.todaySession()?.day == day { return }
        send(WatchOp(kind: .openDay, day: day))
    }

    func startClock(_ day: String) {
        send(WatchOp(kind: .startClock, day: day))
    }

    func logSet(day: String, ex: String, w: Double, r: Double, gym: String, revamp: Bool) {
        let res = send(WatchOp(kind: .logSet, day: day, ex: ex, w: w, r: r, gym: gym, revamp: revamp, entryID: Ids.make("N")))
        if res == .celebrate {
            WKInterfaceDevice.current().play(.success)
            celebrateDay = state.todaySession()?.day ?? day
        } else {
            WKInterfaceDevice.current().play(.click)
        }
    }

    func undoLastSet(_ ex: String) {
        guard let t = state.todaySession()?.sets[ex]?.last?.t else { return }
        send(WatchOp(kind: .deleteSet, ex: ex, setT: t))
        WKInterfaceDevice.current().play(.directionDown)
    }

    func celebrationClosed() { celebrateDay = nil }

}

extension WatchStore: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let ctx = session.receivedApplicationContext["s"] as? Data
        Task { @MainActor in
            if let ctx { self.receive(ctx) }
            self.resendPending()
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        let d = applicationContext["s"] as? Data
        Task { @MainActor in if let d { self.receive(d) } }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        Task { @MainActor in if reachable { self.resendPending() } }
    }
}
