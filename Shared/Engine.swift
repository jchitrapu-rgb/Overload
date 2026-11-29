import Foundation

enum LogResult: Equatable {
    case logged(first: Bool)
    case celebrate
}

struct GroupStatus {
    let optional: Bool
    let done: Bool
    let reqs: [Req]
}

struct Suggestion {
    let w: Double
    let r: Double
    let jump: Double
}

private func median(_ a: [Double]) -> Double? {
    guard !a.isEmpty else { return nil }
    let b = a.sorted()
    let m = b.count / 2
    return b.count % 2 == 1 ? b[m] : (b[m - 1] + b[m]) / 2
}

extension AppState {

    // MARK: Catalog (base + exercises you created)

    func def(_ id: String) -> ExDef? {
        if let b = Catalog.baseByID[id] { return b }
        if let c = custom.ex[id] {
            return ExDef(id: id, name: c.name, free: c.free || c.time, perSide: c.perSide, time: c.time)
        }
        return nil
    }

    func name(_ id: String) -> String { def(id)?.name ?? id }

    func groupOf(_ id: String) -> String? {
        if let c = custom.ex[id] { return c.group }
        return Catalog.groups.first { g in g.ex.contains(id) }?.id
    }

    func groupExercises(_ g: String) -> [String] {
        let base = Catalog.groupByID[g]?.ex ?? []
        let mine = custom.ex.filter { kv in kv.value.group == g }.map { kv in kv.key }.sorted()
        return base + mine
    }

    // MARK: Per-day configuration

    func defaultDayCfg(_ day: String) -> [String: [String]] {
        var d: [String: [String]] = [:]
        for g in Catalog.day(day).groups0 { d[g] = Catalog.groupByID[g]?.ex ?? [] }
        return d
    }

    func dayCfg(_ day: String) -> [String: [String]] { custom.days[day] ?? defaultDayCfg(day) }

    func dayEx(_ day: String, _ g: String) -> [String] {
        (dayCfg(day)[g] ?? []).filter { id in def(id) != nil }
    }

    func dayGroups(_ day: String) -> [String] {
        let g0 = Catalog.day(day).groups0
        let ids = Catalog.groupOrder.filter { g in !dayEx(day, g).isEmpty }
        return ids.sorted { a, b in
            let ia = g0.firstIndex(of: a) ?? 99, ib = g0.firstIndex(of: b) ?? 99
            if ia != ib { return ia < ib }
            return (Catalog.groupOrder.firstIndex(of: a) ?? 0) < (Catalog.groupOrder.firstIndex(of: b) ?? 0)
        }
    }

    func isOptional(_ day: String, _ ex: String) -> Bool { (custom.opt[day] ?? []).contains(ex) }

    func dayReqs(_ day: String) -> [Req] {
        var out: [Req] = []
        for r in Catalog.day(day).req0 {
            let here = dayEx(day, r.g).filter { e in !isOptional(day, e) }
            var any = r.any.filter { e in here.contains(e) }
            if r.any.count > 1 {
                let base = Catalog.groupByID[r.g]?.ex ?? []
                for e in here where !base.contains(e) && !any.contains(e) { any.append(e) }
            }
            if any.isEmpty { continue }
            var nr = r
            nr.any = any
            nr.n = min(r.n, any.count)
            out.append(nr)
        }
        return out
    }

    func isRequired(_ day: String, _ ex: String) -> Bool { dayReqs(day).contains { r in r.any.contains(ex) } }

    // MARK: Session + goals

    func todaySession(_ now: Double = DayClock.nowMs) -> Session? {
        guard let s = session, s.date == DayClock.dayString(now) else { return nil }
        return s
    }

    func setsDone(_ ex: String, _ s: Session?) -> Int { s?.sets[ex]?.count ?? 0 }

    func reqMet(_ r: Req, _ s: Session?) -> Bool {
        r.any.filter { e in setsDone(e, s) >= Catalog.setsToCount }.count >= r.n
    }

    func groupStatus(_ day: String, _ g: String, _ s: Session?) -> GroupStatus {
        let reqs = dayReqs(day).filter { r in r.g == g }
        if reqs.isEmpty { return GroupStatus(optional: true, done: false, reqs: []) }
        return GroupStatus(optional: false, done: reqs.allSatisfy { r in reqMet(r, s) }, reqs: reqs)
    }

    func dayDone(_ day: String, _ s: Session?) -> Bool { dayReqs(day).allSatisfy { r in reqMet(r, s) } }

    func sessTimes(_ s: Session) -> (first: Double, last: Double)? {
        let t = s.sets.values.flatMap { $0 }.map { $0.t }
        guard let a = t.min(), let b = t.max() else { return nil }
        return (a, b)
    }

    func startOf(_ s: Session) -> Double? {
        let t = sessTimes(s)
        if let st = s.startedAt { return t.map { min(st, $0.first) } ?? st }
        return t?.first
    }

    func workoutMs(_ s: Session, now: Double = DayClock.nowMs) -> Double {
        guard let st = startOf(s) else { return 0 }
        let end = s.date == DayClock.dayString(now) ? now : (sessTimes(s)?.last ?? st)
        return max(0, end - st)
    }

    func setCount(_ s: Session) -> Int { s.sets.values.reduce(0) { $0 + $1.count } }

    // MARK: Gyms + history

    func gymsOf(_ ex: String) -> [String] {
        if def(ex)?.free == true { return [Catalog.freeWeights] }
        let g = gyms[ex] ?? []
        return g.isEmpty ? ["Rec Cen"] : g
    }

    mutating func addGym(_ ex: String, _ name: String) {
        var g = gymsOf(ex)
        if !g.contains(name) { g.append(name) }
        gyms[ex] = g
    }

    func lastEntry(_ ex: String, gym: String? = nil) -> HistEntry? {
        (history[ex] ?? []).last { e in gym == nil || e.gym == gym }
    }

    func suggest(_ ex: String, gym: String, from w: Double) -> Suggestion {
        var es = (history[ex] ?? []).filter { e in e.gym == gym }
        if es.count < 3 { es = history[ex] ?? [] }
        var jumps: [Double] = [], after: [Double] = []
        if es.count > 1 {
            for i in 1..<es.count where es[i].w > es[i - 1].w && es[i].baseline != true {
                jumps.append(es[i].w - es[i - 1].w)
                after.append(es[i].r)
            }
        }
        var j = median(jumps) ?? (def(ex)?.perSide == true ? 10 : 5)
        j = (j * 2).rounded() / 2
        var r = median(after) ?? 5.5
        r = (r * 2).rounded() / 2
        return Suggestion(w: ((w + j) * 100).rounded() / 100, r: r, jump: j)
    }

    // MARK: Mutations

    mutating func startDay(_ day: String, now: Double) {
        let t = DayClock.dayString(now)
        if let s = session, s.date == t, s.day == day { return }
        archiveSession(now: now)
        session = Session(date: t, day: day, sets: [:], celebrated: false, start: now, startedAt: nil)
    }

    mutating func startClock(now: Double) {
        if session != nil && session?.startedAt == nil { session?.startedAt = now }
    }

    @discardableResult
    mutating func archiveSession(now: Double) -> Bool {
        guard let s = session else { return false }
        let n = setCount(s)
        if n > 0 {
            sessionLog.append(WorkoutLog(
                id: Ids.make("W"), date: s.date, day: s.day,
                complete: dayDone(s.day, s),
                minutes: Int(workoutMs(s, now: now) / 60000),
                sets: s.sets.mapValues { $0.count },
                entries: s.sets.mapValues { arr in arr.compactMap { $0.entryId } }))
        }
        session = nil
        return n > 0
    }

    mutating func discardCurrentSession() {
        guard let s = session else { return }
        for (ex, arr) in s.sets {
            for st in arr { if let id = st.entryId { history[ex]?.removeAll { e in e.id == id } } }
        }
        session = nil
    }

    mutating func discardLog(_ id: String) {
        guard let i = sessionLog.firstIndex(where: { $0.id == id }) else { return }
        let l = sessionLog[i]
        for ex in l.sets.keys {
            if let ids = l.entries?[ex] {
                for eid in ids { history[ex]?.removeAll { e in e.id == eid } }
            } else if let k = history[ex]?.firstIndex(where: { e in e.legacy != true && e.date == l.date }) {
                history[ex]?.remove(at: k)
            }
        }
        sessionLog.remove(at: i)
    }

    @discardableResult
    mutating func logSet(day: String, ex: String, w: Double, r: Double, gym: String, revamp: Bool,
                         now: Double, entryID: String? = nil) -> LogResult {
        if todaySession(now) == nil { startDay(day, now: now) }
        guard var s = session else { return .logged(first: false) }
        let d = def(ex)
        var arr = s.sets[ex] ?? []
        var set = SetLog(w: d?.time == true ? 0 : w, r: r,
                         gym: d?.free == true ? Catalog.freeWeights : gym, t: now, entryId: nil)
        let first = arr.isEmpty
        if first {
            let eid = entryID ?? Ids.make("N")
            history[ex, default: []].append(HistEntry(id: eid, w: set.w, r: set.r, gym: set.gym,
                                                      date: s.date, baseline: revamp ? true : nil))
            set.entryId = eid
        }
        arr.append(set)
        s.sets[ex] = arr
        let was = s.celebrated ?? false
        session = s
        if !was && dayDone(s.day, s) {
            session?.celebrated = true
            return .celebrate
        }
        return .logged(first: first)
    }

    mutating func deleteSet(ex: String, at i: Int) {
        guard var s = session, var arr = s.sets[ex], arr.indices.contains(i) else { return }
        let st = arr[i]
        if let eid = st.entryId {
            history[ex]?.removeAll { e in e.id == eid }
            if arr.count > 1 && i == 0 {
                let nx = arr[1]
                let nid = Ids.make("N")
                history[ex, default: []].append(HistEntry(id: nid, w: nx.w, r: nx.r, gym: nx.gym, date: s.date))
                arr[1].entryId = nid
            }
        }
        arr.remove(at: i)
        s.sets[ex] = arr.isEmpty ? nil : arr
        if (s.celebrated ?? false) && !dayDone(s.day, s) { s.celebrated = false }
        session = s
    }

    mutating func logBodyWeight(_ w: Double, now: Double) {
        let t = DayClock.dayString(now)
        if let i = bodyweight.firstIndex(where: { $0.date == t }) { bodyweight[i].w = w }
        else { bodyweight.append(BodyWeight(date: t, w: w)) }
    }

    // MARK: Editing a day

    mutating func mutateDayCfg(_ day: String, _ f: (inout [String: [String]]) -> Void) {
        var cfg = dayCfg(day)
        f(&cfg)
        custom.days[day] = cfg
    }

    mutating func removeFromDay(_ day: String, group g: String, ex: String) {
        mutateDayCfg(day) { cfg in cfg[g] = (cfg[g] ?? []).filter { $0 != ex } }
    }

    mutating func addToDay(_ day: String, group g: String, ex: String) {
        mutateDayCfg(day) { cfg in
            var list = cfg[g] ?? []
            if !list.contains(ex) { list.append(ex) }
            cfg[g] = list
        }
    }

    mutating func setOptional(_ day: String, ex: String, _ on: Bool) {
        var o = custom.opt[day] ?? []
        if on { if !o.contains(ex) { o.append(ex) } } else { o.removeAll { $0 == ex } }
        custom.opt[day] = o
    }

    mutating func createExercise(name: String, group: String, free: Bool, perSide: Bool, time: Bool) -> String {
        let id = Ids.make("c")
        custom.ex[id] = CustomEx(name: name, group: group, free: free || time, perSide: perSide, time: time)
        return id
    }

    mutating func resetDay(_ day: String) {
        custom.days[day] = nil
        custom.opt[day] = nil
    }

    /// Re-check the completion flag after goals change (e.g. something became optional).
    /// Returns true when the day just became complete.
    mutating func refreshCelebration() -> Bool {
        guard let s = todaySession() else { return false }
        let done = dayDone(s.day, s)
        if (s.celebrated ?? false) && !done { session?.celebrated = false; return false }
        if !(s.celebrated ?? false) && done && setCount(s) > 0 { session?.celebrated = true; return true }
        return false
    }

    // MARK: Watch sync

    /// Applies an operation sent by the watch. Safe to call twice with the same op.
    @discardableResult
    mutating func apply(_ op: WatchOp) -> LogResult? {
        if appliedOps.contains(op.id) { return nil }
        appliedOps.append(op.id)
        if appliedOps.count > 400 { appliedOps.removeFirst(appliedOps.count - 400) }
        switch op.kind {
        case .openDay:
            if let d = op.day { startDay(d, now: op.t) }
        case .startClock:
            if let d = op.day, todaySession(op.t) == nil { startDay(d, now: op.t) }
            startClock(now: op.t)
        case .logSet:
            guard let d = op.day, let ex = op.ex else { return nil }
            return logSet(day: d, ex: ex, w: op.w ?? 0, r: op.r ?? 0, gym: op.gym ?? "Rec Cen",
                          revamp: op.revamp ?? false, now: op.t, entryID: op.entryID)
        case .deleteSet:
            if let ex = op.ex, let t = op.setT, let i = session?.sets[ex]?.firstIndex(where: { $0.t == t }) {
                deleteSet(ex: ex, at: i)
            }
        case .endKeep:
            archiveSession(now: op.t)
        case .endDiscard:
            discardCurrentSession()
        }
        return nil
    }

    /// A smaller copy of the data for the watch.
    func watchSnapshot() -> AppState {
        var s = self
        s.history = history.mapValues { Array($0.suffix(30)) }
        s.bodyweight = Array(bodyweight.suffix(1))
        s.sessionLog = []
        return s
    }
}
