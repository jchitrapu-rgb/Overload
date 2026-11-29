import Foundation

// MARK: - Time + ids

enum DayClock {
    static var nowMs: Double { Date().timeIntervalSince1970 * 1000 }

    static func dayString(_ ms: Double) -> String {
        let d = Date(timeIntervalSince1970: ms / 1000)
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static var today: String { dayString(nowMs) }

    static func date(from s: String) -> Date? {
        let p = s.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    static func nice(_ s: String?) -> String {
        guard let s, let d = date(from: s) else { return "Before app" }
        let f = DateFormatter()
        let sameYear = Calendar.current.component(.year, from: d) == Calendar.current.component(.year, from: Date())
        f.setLocalizedDateFormatFromTemplate(sameYear ? "MMMd" : "MMMdyyyy")
        return f.string(from: d)
    }

    static func shift(_ s: String, days: Int) -> String {
        guard let d = date(from: s), let n = Calendar.current.date(byAdding: .day, value: days, to: d) else { return s }
        return dayString(n.timeIntervalSince1970 * 1000)
    }
}

enum Ids {
    static func make(_ prefix: String) -> String {
        prefix + String(Int64(DayClock.nowMs), radix: 36) + String(Int.random(in: 0..<46656), radix: 36)
    }
}

enum Fmt {
    static func n(_ v: Double) -> String {
        let r = (v * 100).rounded() / 100
        if r == r.rounded() { return String(Int(r)) }
        var s = String(format: "%.2f", r)
        while s.hasSuffix("0") { s.removeLast() }
        return s
    }
}

// MARK: - Stored data (same JSON shape as the web app's backup)

struct HistEntry: Codable, Identifiable, Equatable, Hashable {
    var id: String
    var w: Double
    var r: Double
    var gym: String
    var date: String?
    var legacy: Bool?
    var note: String?
    var baseline: Bool?
}

struct SetLog: Codable, Equatable, Hashable {
    var w: Double
    var r: Double
    var gym: String
    var t: Double
    var entryId: String?
}

struct Session: Codable, Equatable {
    var date: String
    var day: String
    var sets: [String: [SetLog]] = [:]
    var celebrated: Bool? = false
    var start: Double? = nil
    var startedAt: Double? = nil
}

extension Session {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = try c.decode(String.self, forKey: .date)
        day = try c.decode(String.self, forKey: .day)
        sets = (try? c.decodeIfPresent([String: [SetLog]].self, forKey: .sets)) ?? [:]
        celebrated = (try? c.decodeIfPresent(Bool.self, forKey: .celebrated)) ?? false
        start = (try? c.decodeIfPresent(Double.self, forKey: .start)) ?? nil
        startedAt = (try? c.decodeIfPresent(Double.self, forKey: .startedAt)) ?? nil
    }
}

struct WorkoutLog: Codable, Identifiable, Equatable {
    var id: String
    var date: String
    var day: String
    var complete: Bool?
    var minutes: Int?
    var sets: [String: Int]
    var entries: [String: [String]]?
}

extension WorkoutLog {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? Ids.make("W")
        date = try c.decode(String.self, forKey: .date)
        day = try c.decode(String.self, forKey: .day)
        complete = (try? c.decodeIfPresent(Bool.self, forKey: .complete)) ?? nil
        if let m = try? c.decodeIfPresent(Double.self, forKey: .minutes) { minutes = Int(m) } else { minutes = nil }
        sets = (try? c.decodeIfPresent([String: Int].self, forKey: .sets)) ?? [:]
        entries = (try? c.decodeIfPresent([String: [String]].self, forKey: .entries)) ?? nil
    }
}

struct BodyWeight: Codable, Identifiable, Equatable {
    var date: String
    var w: Double
    var id: String { date }

    enum CodingKeys: String, CodingKey { case date, w }
}

struct CustomEx: Codable, Equatable {
    var name: String
    var group: String
    var free: Bool
    var perSide: Bool
    var time: Bool
}

private extension KeyedDecodingContainer {
    func flexBool(_ key: Key) -> Bool {
        if let b = try? decodeIfPresent(Bool.self, forKey: key) { return b }
        if let n = try? decodeIfPresent(Double.self, forKey: key) { return n != 0 }
        return false
    }
}

extension CustomEx {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        group = try c.decode(String.self, forKey: .group)
        free = c.flexBool(.free)
        perSide = c.flexBool(.perSide)
        time = c.flexBool(.time)
    }
}

struct Custom: Codable, Equatable {
    var ex: [String: CustomEx] = [:]
    var days: [String: [String: [String]]] = [:]
    var opt: [String: [String]] = [:]
}

extension Custom {
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ex = (try? c.decodeIfPresent([String: CustomEx].self, forKey: .ex)) ?? [:]
        days = (try? c.decodeIfPresent([String: [String: [String]]].self, forKey: .days)) ?? [:]
        opt = (try? c.decodeIfPresent([String: [String]].self, forKey: .opt)) ?? [:]
    }
}

struct AppState: Codable, Equatable {
    var v: Int = 1
    var updatedAt: Double = 0
    var history: [String: [HistEntry]] = [:]
    var gyms: [String: [String]] = [:]
    var bodyweight: [BodyWeight] = []
    var session: Session? = nil
    var sessionLog: [WorkoutLog] = []
    var custom: Custom = Custom()
    var appliedOps: [String] = []
}

extension AppState {
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        v = (try? c.decodeIfPresent(Int.self, forKey: .v)) ?? 1
        updatedAt = (try? c.decodeIfPresent(Double.self, forKey: .updatedAt)) ?? 0
        history = (try? c.decodeIfPresent([String: [HistEntry]].self, forKey: .history)) ?? [:]
        gyms = (try? c.decodeIfPresent([String: [String]].self, forKey: .gyms)) ?? [:]
        bodyweight = (try? c.decodeIfPresent([BodyWeight].self, forKey: .bodyweight)) ?? []
        session = (try? c.decodeIfPresent(Session.self, forKey: .session)) ?? nil
        sessionLog = (try? c.decodeIfPresent([WorkoutLog].self, forKey: .sessionLog)) ?? []
        custom = (try? c.decodeIfPresent(Custom.self, forKey: .custom)) ?? Custom()
        appliedOps = (try? c.decodeIfPresent([String].self, forKey: .appliedOps)) ?? []
    }
}

// MARK: - Watch -> phone operations

struct WatchOp: Codable, Equatable {
    enum Kind: String, Codable { case openDay, startClock, logSet, deleteSet, endKeep, endDiscard }
    var id: String = Ids.make("O")
    var kind: Kind
    var t: Double = DayClock.nowMs
    var day: String? = nil
    var ex: String? = nil
    var w: Double? = nil
    var r: Double? = nil
    var gym: String? = nil
    var revamp: Bool? = nil
    var entryID: String? = nil
    var setT: Double? = nil
}
