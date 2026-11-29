import SwiftUI

struct ExDef: Hashable {
    let id: String
    var name: String
    var free: Bool = false
    var perSide: Bool = false
    var time: Bool = false
    var unit: String? = nil
}

struct GroupDef {
    let id: String
    let name: String
    let ex: [String]
}

struct Req {
    let g: String
    var any: [String]
    var n: Int
    let label: String
}

struct DayDef {
    let id: String
    let name: String
    let sub: String
    let color: Color
    let image: String
    let groups0: [String]
    let req0: [Req]
}

enum Catalog {
    static let freeWeights = "Free weights"
    static let restSeconds: Double = 180
    static let setsToCount = 2
    static let minWorkoutMs: Double = 20 * 60_000
    static let gymChoices = ["Rec Cen", "Far Gym", "Left Gym", "Right Gym"]

    static let baseExercises: [ExDef] = [
        ExDef(id: "incMachine", name: "Incline Machine Press"),
        ExDef(id: "incDB", name: "Incline Dumbbell Press", free: true),
        ExDef(id: "pecDec", name: "Pec Dec"),
        ExDef(id: "machSP", name: "Machine Shoulder Press"),
        ExDef(id: "dbSP", name: "Dumbbell Shoulder Press", free: true),
        ExDef(id: "latRaise", name: "Cable Lateral Raise"),
        ExDef(id: "dips", name: "Tricep Dips", perSide: true),
        ExDef(id: "saPush", name: "Single-Arm Tricep Pushdown"),
        ExDef(id: "pulleyPush", name: "Pulley Tricep Pushdown"),
        ExDef(id: "katana", name: "Overhead Tricep Extension (Katana)"),
        ExDef(id: "latPD", name: "Wide Grip Lat Pulldown"),
        ExDef(id: "insaneRow", name: "Insane Row", perSide: true),
        ExDef(id: "pullups", name: "Weighted Pullups", free: true, unit: "lb added"),
        ExDef(id: "tbar", name: "T-Bar Row"),
        ExDef(id: "ubRow", name: "Upper Back Rows"),
        ExDef(id: "rearDelt", name: "Rear Delt Fly"),
        ExDef(id: "preacher", name: "Preacher Curl Machine"),
        ExDef(id: "ezCurl", name: "EZ Bar Curl", free: true),
        ExDef(id: "revCurl", name: "Reverse Curl"),
        ExDef(id: "hamCurl", name: "Hamstring Curl"),
        ExDef(id: "rdl", name: "RDL", free: true, perSide: true),
        ExDef(id: "legPress", name: "Leg Press", perSide: true),
        ExDef(id: "legExt", name: "Leg Extension"),
        ExDef(id: "hipAdd", name: "Hip Adduction"),
        ExDef(id: "calfRaise", name: "Calf Raise"),
        ExDef(id: "toePress", name: "Toe Press"),
        ExDef(id: "ropeCrunch", name: "Rope Ab Crunch"),
        ExDef(id: "abMachine", name: "Ab Crunch Machine"),
        ExDef(id: "lowerCrunch", name: "Lower Ab Crunch"),
        ExDef(id: "woodchop", name: "Cable Woodchopper"),
        ExDef(id: "obliqueMachine", name: "Oblique Machine"),
        ExDef(id: "plank", name: "Forearm Plank", free: true, time: true),
    ]
    static let baseByID: [String: ExDef] = Dictionary(uniqueKeysWithValues: baseExercises.map { ($0.id, $0) })

    static let groups: [GroupDef] = [
        GroupDef(id: "upperChest", name: "Upper chest", ex: ["incMachine", "incDB"]),
        GroupDef(id: "midChest", name: "Mid chest", ex: ["pecDec"]),
        GroupDef(id: "shoulders", name: "Shoulders", ex: ["machSP", "dbSP", "latRaise"]),
        GroupDef(id: "triceps", name: "Triceps", ex: ["dips", "saPush", "pulleyPush", "katana"]),
        GroupDef(id: "lats", name: "Lats", ex: ["latPD", "insaneRow", "pullups"]),
        GroupDef(id: "upperBack", name: "Upper back", ex: ["tbar", "ubRow"]),
        GroupDef(id: "rearDelts", name: "Rear delts", ex: ["rearDelt"]),
        GroupDef(id: "biceps", name: "Biceps", ex: ["preacher", "ezCurl", "revCurl"]),
        GroupDef(id: "hamstrings", name: "Hamstrings", ex: ["hamCurl", "rdl"]),
        GroupDef(id: "quads", name: "Quads", ex: ["legPress", "legExt"]),
        GroupDef(id: "adductors", name: "Adductors", ex: ["hipAdd"]),
        GroupDef(id: "calves", name: "Calves", ex: ["calfRaise", "toePress"]),
        GroupDef(id: "upperAbs", name: "Upper abs", ex: ["ropeCrunch", "abMachine"]),
        GroupDef(id: "lowerAbs", name: "Lower abs", ex: ["lowerCrunch"]),
        GroupDef(id: "obliques", name: "Obliques", ex: ["woodchop", "obliqueMachine"]),
        GroupDef(id: "core", name: "Deep core", ex: ["plank"]),
    ]
    static let groupByID: [String: GroupDef] = Dictionary(uniqueKeysWithValues: groups.map { ($0.id, $0) })
    static let groupOrder: [String] = groups.map { $0.id }
    static func groupName(_ g: String) -> String { groupByID[g]?.name ?? g }

    static let days: [DayDef] = [
        DayDef(id: "push", name: "Push", sub: "Chest + delts + triceps", color: Theme.red, image: "day_push.jpg",
               groups0: ["upperChest", "midChest", "shoulders", "triceps"],
               req0: [
                Req(g: "upperChest", any: ["incMachine", "incDB"], n: 1, label: "1 incline press"),
                Req(g: "midChest", any: ["pecDec"], n: 1, label: "1 mid chest movement"),
                Req(g: "shoulders", any: ["machSP", "dbSP", "latRaise"], n: 2, label: "2 shoulder exercises"),
                Req(g: "triceps", any: ["dips", "saPush", "pulleyPush", "katana"], n: 2, label: "2 tricep exercises"),
               ]),
        DayDef(id: "pull", name: "Pull", sub: "Back + biceps", color: Theme.blue, image: "day_pull.jpg",
               groups0: ["lats", "upperBack", "rearDelts", "biceps"],
               req0: [
                Req(g: "lats", any: ["latPD"], n: 1, label: "Wide grip lat pulldown"),
                Req(g: "lats", any: ["insaneRow"], n: 1, label: "Insane row"),
                Req(g: "lats", any: ["pullups"], n: 1, label: "Weighted pullups"),
                Req(g: "upperBack", any: ["tbar", "ubRow"], n: 1, label: "T-bar or upper back row"),
                Req(g: "biceps", any: ["preacher", "ezCurl", "revCurl"], n: 2, label: "2 bicep exercises"),
               ]),
        DayDef(id: "lower", name: "Legs", sub: "Legs + abs + rear delts", color: Theme.yellow, image: "day_legs.jpg",
               groups0: ["hamstrings", "quads", "adductors", "calves", "rearDelts", "upperAbs", "lowerAbs", "obliques", "core"],
               req0: [
                Req(g: "hamstrings", any: ["hamCurl"], n: 1, label: "Hamstring curl"),
                Req(g: "hamstrings", any: ["rdl"], n: 1, label: "RDL"),
                Req(g: "quads", any: ["legPress"], n: 1, label: "Leg press"),
                Req(g: "quads", any: ["legExt"], n: 1, label: "Leg extension"),
                Req(g: "adductors", any: ["hipAdd"], n: 1, label: "Hip adduction"),
                Req(g: "calves", any: ["calfRaise", "toePress"], n: 1, label: "Calf raise or toe press"),
                Req(g: "upperAbs", any: ["ropeCrunch", "abMachine"], n: 1, label: "Upper abs"),
                Req(g: "lowerAbs", any: ["lowerCrunch"], n: 1, label: "Lower abs"),
                Req(g: "obliques", any: ["woodchop", "obliqueMachine"], n: 1, label: "Obliques"),
                Req(g: "rearDelts", any: ["rearDelt"], n: 1, label: "Rear delt fly"),
               ]),
        DayDef(id: "upper", name: "Upper", sub: "Full upper body", color: Theme.green, image: "day_upper.jpg",
               groups0: ["upperChest", "midChest", "shoulders", "triceps", "lats", "upperBack", "rearDelts", "biceps"],
               req0: [
                Req(g: "upperChest", any: ["incMachine", "incDB"], n: 1, label: "1 incline press"),
                Req(g: "midChest", any: ["pecDec"], n: 1, label: "1 mid chest movement"),
                Req(g: "shoulders", any: ["machSP", "dbSP", "latRaise"], n: 1, label: "1 shoulder exercise"),
                Req(g: "triceps", any: ["dips", "saPush", "pulleyPush", "katana"], n: 1, label: "1 tricep exercise"),
                Req(g: "lats", any: ["latPD"], n: 1, label: "Wide grip lat pulldown"),
                Req(g: "lats", any: ["insaneRow"], n: 1, label: "Insane row"),
                Req(g: "upperBack", any: ["tbar", "ubRow"], n: 1, label: "T-bar or upper back row"),
                Req(g: "biceps", any: ["preacher", "ezCurl", "revCurl"], n: 2, label: "2 bicep exercises"),
                Req(g: "rearDelts", any: ["rearDelt"], n: 1, label: "Rear delt fly"),
               ]),
    ]
    static let dayOrder = ["push", "pull", "lower", "upper"]
    static func day(_ id: String) -> DayDef { days.first { $0.id == id } ?? days[0] }
}

// MARK: - Theme (shared by phone + watch)

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

enum Theme {
    static let bg = Color(hex: 0x06080B)
    static let bg2 = Color(hex: 0x0B0E13)
    static let surface = Color(hex: 0x10141A)
    static let surface2 = Color(hex: 0x161B23)
    static let line = Color(hex: 0x252C37)
    static let steel = Color(hex: 0x4A5361)
    static let ink = Color(hex: 0xF1F3F5)
    static let muted = Color(hex: 0x8B95A4)
    static let red = Color(hex: 0xFF2E2E)
    static let blue = Color(hex: 0x2F7DFF)
    static let yellow = Color(hex: 0xFFC619)
    static let green = Color(hex: 0x1BE58C)
}

extension Font {
    /// Heavy, compressed italic display type.
    static func punch(_ size: CGFloat) -> Font { .system(size: size, weight: .black).width(.compressed).italic() }
    /// Wide small label type.
    static func label(_ size: CGFloat = 12) -> Font { .system(size: size, weight: .semibold).width(.expanded) }
}

/// Octagon with cut corners, the app's signature shape.
struct Octagon: Shape {
    var cut: CGFloat = 14
    func path(in r: CGRect) -> Path {
        let c = min(cut, r.width / 2, r.height / 2)
        var p = Path()
        p.move(to: CGPoint(x: r.minX + c, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - c, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + c))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - c))
        p.addLine(to: CGPoint(x: r.maxX - c, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + c, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - c))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + c))
        p.closeSubpath()
        return p
    }
}
