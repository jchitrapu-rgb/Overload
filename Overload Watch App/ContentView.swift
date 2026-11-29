import SwiftUI
import WatchKit

// Lean by design: pick a day, pick an exercise, log weight × reps.
// Only three animations run, and only briefly: the startup barbell,
// the Start Workout countdown, and the workout-complete screen.

enum WRoute: Hashable {
    case day(String)
    case exercise(String, String)
}

struct ContentView: View {
    @EnvironmentObject var store: WatchStore
    @State private var path: [WRoute] = []

    init() {}

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 8) {
                    HStack(spacing: 6) {
                        WLogo().frame(width: 18, height: 18)
                        Text("OVERLOAD").font(.marker(18)).brush()
                        Spacer()
                    }
                    if let s = store.state.todaySession() {
                        let D = Catalog.day(s.day)
                        Button { path = [.day(s.day)] } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 0) {
                                    Text("CONTINUE").font(.chakra(10)).tracking(2).foregroundStyle(D.color)
                                    Text(D.name.uppercased()).font(.marker(22)).brush()
                                }
                                Spacer()
                                Text("›").font(.chakra(22)).foregroundStyle(D.color)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(D.color.opacity(0.22), in: Octagon(cut: 8))
                        }
                        .buttonStyle(WPress())
                    }
                    ForEach(Catalog.dayOrder, id: \.self) { d in
                        DayButton(day: d) { path = [.day(d)] }
                    }
                    Text(store.syncLabel.uppercased())
                        .font(.chakraSemi(9)).tracking(1)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 4)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationDestination(for: WRoute.self) { r in
                switch r {
                case .day(let d): WDayView(day: d, path: $path)
                case .exercise(let d, let e): WExerciseView(day: d, ex: e)
                }
            }
        }
        .fullScreenCover(isPresented: Binding(get: { store.celebrateDay != nil },
                                              set: { if !$0 { store.celebrationClosed() } })) {
            WCompleteView(day: store.celebrateDay ?? "push")
        }
    }
}

struct DayButton: View {
    let day: String
    let action: () -> Void
    var body: some View {
        let D = Catalog.day(day)
        Button(action: action) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(D.name.uppercased()).font(.marker(28)).foregroundStyle(.white).brush()
                    Text(D.sub.uppercased()).font(.chakraSemi(8)).tracking(1).foregroundStyle(.white.opacity(0.75))
                }
                Spacer()
                Rectangle().fill(D.color).frame(width: 6, height: 30).rotationEffect(.degrees(14))
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(
                LinearGradient(colors: [D.color.opacity(0.35), Theme.bg2], startPoint: .topTrailing, endPoint: .bottomLeading),
                in: Octagon(cut: 12))
            .overlay(Octagon(cut: 12).stroke(D.color, lineWidth: 1.5))
        }
        .buttonStyle(WPress())
    }
}

// MARK: - Day: exercises grouped by muscle

struct WDayView: View {
    @EnvironmentObject var store: WatchStore
    let day: String
    @Binding var path: [WRoute]
    @State private var counting = false

    var body: some View {
        let D = Catalog.day(day)
        let st = store.state
        let s = st.todaySession()
        let reqs = st.dayReqs(day)
        let met = reqs.filter { st.reqMet($0, s) }.count
        let started = s.flatMap { st.startOf($0) } != nil

        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(D.name.uppercased()) DAY").font(.marker(24)).foregroundStyle(D.color).brush()
                Text("\(met) OF \(reqs.count) GOALS").font(.chakra(10)).tracking(2).foregroundStyle(Theme.muted)
                HStack(spacing: 3) {
                    ForEach(Array(reqs.enumerated()), id: \.offset) { _, r in
                        Rectangle().fill(st.reqMet(r, s) ? D.color : Theme.surface2).frame(height: 5)
                    }
                }
                .padding(.bottom, 4)

                if !started {
                    Button { counting = true } label: {
                        VStack(spacing: 0) {
                            Text("START WORKOUT").font(.marker(18)).foregroundStyle(.white).brush()
                            Text("3 · 2 · 1 · GO").font(.chakra(8)).tracking(3).foregroundStyle(.white.opacity(0.85))
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                        .background(D.color, in: Octagon(cut: 10))
                    }
                    .buttonStyle(WPress())
                    .padding(.bottom, 4)
                }

                ForEach(st.dayGroups(day), id: \.self) { g in
                    let status = st.groupStatus(day, g, s)
                    HStack(spacing: 4) {
                        Rectangle().fill(Theme.red).frame(width: 3, height: 10).rotationEffect(.degrees(20))
                        Text(Catalog.groupName(g).uppercased()).font(.chakra(10)).tracking(2)
                            .foregroundStyle(status.done ? D.color : Theme.ink)
                        if status.done { Text("✓").font(.chakra(10)).foregroundStyle(D.color) }
                    }
                    .padding(.top, 6)
                    ForEach(st.dayEx(day, g), id: \.self) { ex in
                        ExerciseButton(day: day, ex: ex, color: D.color) { path.append(.exercise(day, ex)) }
                    }
                }
            }
            .padding(.horizontal, 4)
        }
        .background(Theme.bg.ignoresSafeArea())
        .onAppear { store.openDay(day) }
        .fullScreenCover(isPresented: $counting) {
            WCountdownView(day: day) {
                store.startClock(day)
                counting = false
            }
        }
    }
}

struct ExerciseButton: View {
    @EnvironmentObject var store: WatchStore
    let day: String
    let ex: String
    let color: Color
    let action: () -> Void

    var body: some View {
        let st = store.state
        let n = st.setsDone(ex, st.todaySession())
        Button(action: action) {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(st.name(ex)).font(.chakra(13)).foregroundStyle(Theme.ink).lineLimit(2).multilineTextAlignment(.leading)
                    HStack(spacing: 3) {
                        ForEach(0..<max(Catalog.setsToCount, n), id: \.self) { i in
                            Rectangle().fill(i < n ? color : Theme.surface2).frame(width: 12, height: 4)
                        }
                        if st.isOptional(day, ex) {
                            Text("OPT").font(.chakra(8)).foregroundStyle(Theme.muted)
                        }
                    }
                }
                Spacer(minLength: 0)
                Text("›").font(.chakra(16)).foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(Theme.surface, in: Octagon(cut: 8))
        }
        .buttonStyle(WPress())
    }
}

// MARK: - Logging: Digital Crown for weight and reps

struct WExerciseView: View {
    @EnvironmentObject var store: WatchStore
    let day: String
    let ex: String

    enum Field: Hashable { case w, r }
    @State private var w: Double = 0
    @State private var r: Double = 6
    @State private var gym = ""
    @State private var ready = false
    @FocusState private var focus: Field?

    var body: some View {
        let st = store.state
        let def = st.def(ex) ?? ExDef(id: ex, name: ex)
        let color = Catalog.day(st.todaySession()?.day ?? day).color
        let sets = st.todaySession()?.sets[ex] ?? []
        let gyms = st.gymsOf(ex)
        let last = st.lastEntry(ex, gym: def.free ? nil : gym)

        ScrollView {
            VStack(spacing: 6) {
                Text(def.name.uppercased()).font(.marker(15)).foregroundStyle(color).brush()
                    .lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.7)

                if !def.free && gyms.count > 1 {
                    Button {
                        let i = (gyms.firstIndex(of: gym) ?? -1) + 1
                        pickGym(gyms[i % gyms.count])
                    } label: {
                        Text("📍 \(gym.uppercased())").font(.chakra(10)).tracking(1).lineLimit(1)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(Theme.surface2, in: Octagon(cut: 5))
                    }
                    .buttonStyle(WPress())
                }

                HStack(spacing: 6) {
                    if !def.time {
                        valueBox(label: def.perSide ? "LB / SIDE" : (def.unit?.uppercased() ?? "LB"), value: w, field: .w, color: color)
                            .digitalCrownRotation($w, from: 0, through: 1000, by: def.perSide ? 5 : 2.5,
                                                  sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
                    }
                    valueBox(label: def.time ? "SEC" : "REPS", value: r, field: .r, color: color)
                        .digitalCrownRotation($r, from: 0, through: def.time ? 600 : 40, by: def.time ? 5 : 0.5,
                                              sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
                }

                if let last {
                    Text("LAST: " + (def.time ? "\(Fmt.n(last.r)) SEC" : "\(Fmt.n(last.w)) × \(Fmt.n(last.r))"))
                        .font(.chakraSemi(10)).tracking(1).foregroundStyle(Theme.muted)
                }

                Button { log(gym: def.free ? Catalog.freeWeights : gym) } label: {
                    Text("LOG SET \(sets.count + 1)").font(.chakraItalic(18)).tracking(1)
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(color, in: Octagon(cut: 10))
                }
                .buttonStyle(WPress())

                if !sets.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(sets.enumerated()), id: \.offset) { i, sl in
                            HStack(spacing: 8) {
                                Text("\(i + 1)").font(.chakra(11)).frame(width: 18, height: 18).background(Theme.surface2)
                                Text(def.time ? "\(Fmt.n(sl.r)) SEC" : "\(Fmt.n(sl.w)) × \(Fmt.n(sl.r))")
                                    .font(.chakra(15)).monospacedDigit()
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 2)
                    Button { store.undoLastSet(ex) } label: {
                        Text("UNDO LAST SET").font(.chakraSemi(10)).tracking(2).foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity).padding(.vertical, 6)
                            .overlay(Octagon(cut: 6).stroke(Theme.line))
                    }
                    .buttonStyle(WPress())
                }
            }
            .padding(.horizontal, 4)
        }
        .background(Theme.bg.ignoresSafeArea())
        .onAppear(perform: setup)
    }

    private func valueBox(label: String, value: Double, field: Field, color: Color) -> some View {
        VStack(spacing: 0) {
            Text(Fmt.n(value)).font(.chakra(30)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
            Text(label).font(.chakraSemi(8)).tracking(1).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 6)
        .background(Theme.surface, in: Octagon(cut: 8))
        .overlay(Octagon(cut: 8).stroke(focus == field ? color : Theme.line, lineWidth: focus == field ? 2.5 : 1))
        .focusable(true)
        .focused($focus, equals: field)
        .onTapGesture { focus = field }
    }

    private func setup() {
        guard !ready else { return }
        ready = true
        let st = store.state
        let gyms = st.gymsOf(ex)
        let sets = st.todaySession()?.sets[ex] ?? []
        let lastGym = sets.last?.gym ?? st.lastEntry(ex)?.gym
        if let lg = lastGym, gyms.contains(lg) { gym = lg } else { gym = gyms[0] }
        if let s = sets.last { w = s.w; r = s.r }
        else if let le = st.lastEntry(ex, gym: st.def(ex)?.free == true ? nil : gym) { w = le.w; r = le.r }
        else { w = 0; r = st.def(ex)?.time == true ? 30 : 6 }
        focus = st.def(ex)?.time == true ? .r : .w
    }

    private func pickGym(_ g: String) {
        gym = g
        WKInterfaceDevice.current().play(.click)
        let hasSets = !(store.state.todaySession()?.sets[ex] ?? []).isEmpty
        if !hasSets, let le = store.state.lastEntry(ex, gym: g) { w = le.w; r = le.r }
    }

    private func log(gym g: String) {
        guard r > 0 else { WKInterfaceDevice.current().play(.failure); return }
        store.logSet(day: day, ex: ex, w: w, r: r, gym: g, revamp: false)
    }
}

// MARK: - Animation 1: startup (plates load onto the bar)

struct WSplashView: View {
    let onDone: () -> Void
    @State private var plates = 0
    @State private var word = false
    private let colors: [Color] = [Theme.red, Theme.blue, Theme.yellow, Theme.green]

    init(onDone: @escaping () -> Void) { self.onDone = onDone }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 4) {
                WLogo().frame(width: 34, height: 34)
                    .scaleEffect(word ? 1 : 0.3).opacity(word ? 1 : 0)
                GeometryReader { g in
                    let w = g.size.width, mid = g.size.height / 2
                    ZStack {
                        Rectangle().fill(Color(hex: 0x8A939F)).frame(width: w, height: 4).position(x: w / 2, y: mid)
                        ForEach(0..<4, id: \.self) { i in
                            let h = CGFloat(44 - i * 6)
                            let dx = w * 0.2 + CGFloat(i) * 8
                            Group {
                                Rectangle().fill(colors[i]).frame(width: 6, height: h)
                                    .position(x: w / 2 - dx, y: mid).offset(x: i < plates ? 0 : -w)
                                Rectangle().fill(colors[i]).frame(width: 6, height: h)
                                    .position(x: w / 2 + dx, y: mid).offset(x: i < plates ? 0 : w)
                            }
                            .opacity(i < plates ? 1 : 0)
                        }
                    }
                }
                .frame(height: 50)
                Text("\(45 + plates * 90) LB").font(.chakra(12)).monospacedDigit().opacity(word ? 0 : 1)
                Text("OVERLOAD").font(.marker(30)).foregroundStyle(.white)
                    .shadow(color: Theme.red, radius: 0, x: 2, y: 2).brush()
                    .scaleEffect(word ? 1 : 1.8).opacity(word ? 1 : 0)
            }
            .padding(.horizontal, 10)
        }
        .onTapGesture { onDone() }
        .task {
            for i in 1...4 {
                try? await Task.sleep(for: .milliseconds(i == 1 ? 250 : 170))
                withAnimation(.spring(response: 0.22, dampingFraction: 0.65)) { plates = i }
                WKInterfaceDevice.current().play(.click)
            }
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { word = true }
            WKInterfaceDevice.current().play(.success)
            try? await Task.sleep(for: .milliseconds(900))
            withAnimation(.easeOut(duration: 0.3)) { onDone() }
        }
    }
}

// MARK: - Animation 2: Start Workout countdown

struct WCountdownView: View {
    let day: String
    let onGo: () -> Void
    @State private var step = 0
    @State private var scale: CGFloat = 2.6
    private let words = ["", "3", "2", "1", "GO"]
    private let subs = ["", "LOCK IN", "NO EXCUSES", "ALL OUT", ""]

    init(day: String, onGo: @escaping () -> Void) { self.day = day; self.onGo = onGo }

    var body: some View {
        let c = Catalog.day(day).color
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 2) {
                Text(words[step]).font(.marker(step == 4 ? 70 : 96))
                    .foregroundStyle(step == 4 ? c : .white)
                    .shadow(color: step == 4 ? .white : c, radius: 0, x: 4, y: 4)
                    .brush()
                    .scaleEffect(scale)
                Text(subs[step]).font(.chakra(10)).tracking(3)
            }
        }
        .task {
            for s in 1...4 {
                try? await Task.sleep(for: .milliseconds(s == 1 ? 200 : 900))
                if Task.isCancelled { return }
                step = s
                scale = 2.6
                withAnimation(.spring(response: 0.32, dampingFraction: 0.55)) { scale = 1 }
                WKInterfaceDevice.current().play(s == 4 ? .success : .start)
            }
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { onGo() }
        }
    }
}

// MARK: - Animation 3: workout complete

struct WCompleteView: View {
    @EnvironmentObject var store: WatchStore
    let day: String
    @State private var title = false
    @State private var stamp = false

    init(day: String) { self.day = day }

    var body: some View {
        let D = Catalog.day(day)
        let s = store.state.todaySession()
        ScrollView {
            VStack(spacing: 6) {
                Text("\(D.name.uppercased()) DAY").font(.chakra(10)).tracking(3).foregroundStyle(D.color)
                Text("DESTROYED.").font(.marker(30)).foregroundStyle(.white)
                    .shadow(color: D.color, radius: 0, x: 3, y: 3).brush()
                    .scaleEffect(title ? 1 : 2.6).opacity(title ? 1 : 0)
                Text("COMPLETE").font(.chakraItalic(14)).tracking(2).foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(D.color)
                    .overlay(Rectangle().stroke(.white, lineWidth: 2))
                    .rotationEffect(.degrees(-10))
                    .scaleEffect(stamp ? 1 : 3).opacity(stamp ? 1 : 0)
                    .padding(.vertical, 4)
                if let s {
                    Text("\(s.sets.count) EXERCISES · \(store.state.setCount(s)) SETS")
                        .font(.chakraSemi(10)).tracking(1).foregroundStyle(Theme.muted)
                }
                Button { store.celebrationClosed() } label: {
                    Text("LET'S GO").font(.chakra(13)).tracking(2).foregroundStyle(.black)
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                        .background(.white, in: Octagon(cut: 8))
                }
                .buttonStyle(WPress())
                .opacity(stamp ? 1 : 0)
            }
        }
        .background(Color.black.ignoresSafeArea())
        .task {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.5)) { title = true }
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) { stamp = true }
            WKInterfaceDevice.current().play(.success)
        }
    }
}
