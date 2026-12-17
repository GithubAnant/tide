import AppKit
import SwiftUI
import UserNotifications

/// Which displays the notch home appears on.
enum NotchScreens: String, CaseIterable {
    case all, pointer, builtIn
    var title: String {
        switch self {
        case .all: "All displays"
        case .pointer: "Display with the pointer"
        case .builtIn: "Built-in display only"
        }
    }
}

enum Home: String, CaseIterable {
    case edge, notch, menuBar
    var others: [Home] { Self.allCases.filter { $0 != self } }
    var title: String {
        switch self {
        case .edge: "Screen edge"
        case .notch: "Notch"
        case .menuBar: "Menu bar"
        }
    }
    var moveTitle: String {
        switch self {
        case .edge: "Move to Screen Edge"
        case .notch: "Move to Notch"
        case .menuBar: "Move to Menu Bar"
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    enum Duration: String, CaseIterable, Identifiable {
        case focus, shortBreak, longBreak, relax, sleep, meditate
        var id: Self { self }

        var title: String {
            switch self {
            case .focus: "Focus"
            case .shortBreak: "Short break"
            case .longBreak: "Long break"
            case .relax: "Relax"
            case .sleep: "Sleep"
            case .meditate: "Meditate"
            }
        }

        var defaultMinutes: Int {
            let plan: Plan
            let segment: Segment
            switch self {
            case .focus: (plan, segment) = (Mode.focus.plan, .focus)
            case .shortBreak: (plan, segment) = (Mode.focus.plan, .shortBreak)
            case .longBreak: (plan, segment) = (Mode.focus.plan, .longBreak)
            case .relax: (plan, segment) = (Mode.relax.plan, .block)
            case .sleep: (plan, segment) = (Mode.sleep.plan, .block)
            case .meditate: (plan, segment) = (Mode.meditate.plan, .block)
            }
            return Int(plan.duration(for: segment) / 60)
        }
    }

    @AppStorage("autoStart") private var storedAutoStart = false
    // Off by default: the timer never touches your music unless you opt in.
    @AppStorage("musicFollowsTimer") private var storedMusicFollowsTimer = false
    @AppStorage("home") private var storedHome = Home.notch
    @AppStorage("longEvery") private var storedLongEvery = 4
    @AppStorage("notchScreens") private var storedNotchScreens = NotchScreens.all

    @Published private(set) var session = Session(plan: Mode.focus.plan)
    /// The mode of the session on the clock.
    @Published private(set) var mode: Mode = .focus
    /// A mode picked while a session was running; it takes over once that
    /// session is done or reset, so switching never throws away a timer.
    @Published private(set) var pendingMode: Mode?
    @Published private(set) var activity = Mode.focus.activities[0]
    @Published private(set) var now = Date()
    /// Bumps each time a segment runs out, for the surface to celebrate.
    @Published private(set) var completions = 0
    /// Where Tide lives. One surface, two homes.
    @Published var home = Home.notch {
        didSet { if !preview { storedHome = home } }
    }
    @Published var notchScreens = NotchScreens.all {
        didSet { if !preview { storedNotchScreens = notchScreens } }
    }
    var openSettings: () -> Void = {}
    var showWelcome: () -> Void = {}
    var checkForUpdates: () -> Void = {}

    let spotify: Spotify
    private let preview: Bool
    private var deadline: Timer?
    private var ticker: Task<Void, Never>?
    private var wakeObserver: NSObjectProtocol?
    private var notificationAuthorization: Task<Bool, Never>?

    init(preview: Bool) {
        self.preview = preview
        spotify = Spotify()
        home = storedHome
        notchScreens = storedNotchScreens
        session = Session(plan: plan(for: .focus))
        if preview {
            session = Session(plan: Mode.focus.plan)
            session.completedFocus = 1
            // `--ends-in N` lets a screenshot catch the end of a segment.
            let args = ProcessInfo.processInfo.arguments
            let endsIn = args.firstIndex(of: "--ends-in").flatMap { Double(args[safe: $0 + 1] ?? "") }
            session.start(now: now.addingTimeInterval(endsIn.map { $0 - 1500 } ?? -8 * 60 - 14))
            schedule()
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if !self.advanceIfNeeded(at: Date()) { self.schedule() }
                self.spotify.refresh()
            }
        }
    }

    var autoStart: Bool {
        get { storedAutoStart }
        set { objectWillChange.send(); storedAutoStart = newValue }
    }

    var musicFollowsTimer: Bool {
        get { storedMusicFollowsTimer }
        set {
            objectWillChange.send()
            storedMusicFollowsTimer = newValue
            if !newValue { spotify.cancelFade() }
        }
    }

    var longEvery: Int {
        get { min(max(2, storedLongEvery), 8) }
        set { storedLongEvery = newValue; updateIdlePlan() }
    }

    func minutes(for duration: Duration) -> Int {
        let storage = AppStorage(wrappedValue: duration.defaultMinutes, "minutes.\(duration.rawValue)")
        return min(max(1, storage.wrappedValue), 120)
    }

    func setMinutes(_ value: Int, for duration: Duration) {
        let storage = AppStorage(wrappedValue: duration.defaultMinutes, "minutes.\(duration.rawValue)")
        storage.wrappedValue = value
        updateIdlePlan()
    }

    func override(for activity: Activity) -> String {
        AppStorage(wrappedValue: "", "playlist.\(activity.id)").wrappedValue
    }

    @discardableResult
    func setPlaylist(_ value: String, for activity: Activity) -> Bool {
        let storage = AppStorage(wrappedValue: "", "playlist.\(activity.id)")
        if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            storage.wrappedValue = ""
        } else if let uri = Spotify.playlistURI(value) {
            storage.wrappedValue = uri
        } else {
            return false
        }
        objectWillChange.send()
        return true
    }

    var remaining: String { clockText(session.remaining(now: now)) }
    var progress: Double { session.progress(now: now) }
    var running: Bool { session.clock.endsAt != nil }

    var idle: Bool { session.clock.isIdle }

    var actionTitle: String {
        switch session.clock {
        case .idle: "Start"
        case .paused: "Resume"
        case .running: "Pause"
        }
    }

    var segmentTitle: String {
        session.clock.segment == .block ? mode.title : session.clock.segment.title
    }

    var cycleLength: Int {
        if case let .pomodoro(_, _, _, count) = session.plan { return count }
        return 0
    }

    var cycleCompleted: Int {
        guard cycleLength > 0 else { return 0 }
        if session.clock.segment == .longBreak { return cycleLength }
        return session.completedFocus % cycleLength
    }

    var phaseCaption: String {
        guard cycleLength > 0 else { return segmentTitle }
        let round = session.clock.segment == .focus ? cycleCompleted + 1 : max(1, cycleCompleted)
        return "\(segmentTitle) · \(round) of \(cycleLength)"
    }

    func select(_ mode: Mode) {
        guard idle else {
            pendingMode = mode == self.mode ? nil : mode
            return
        }
        pendingMode = nil
        guard self.mode != mode else { return }
        self.mode = mode
        activity = mode.activities[0]
        session = Session(plan: plan(for: mode))
        schedule()
    }

    /// Switch to the mode picked mid-session, now that the clock is idle.
    private func applyPendingMode() {
        guard idle, let pending = pendingMode else { return }
        select(pending)
    }

    func select(_ activity: Activity) {
        guard activity.mode == mode, self.activity != activity else { return }
        self.activity = activity
        if running, !session.clock.segment.isBreak { startMusicForCurrentSegment() }
    }

    func toggleTimer() {
        let date = Date()
        if advanceIfNeeded(at: date) { return }
        switch session.clock {
        case .idle:
            session.start(now: date)
            requestNotifications()
            startMusicForCurrentSegment()
        case .paused:
            session.resume(now: date)
            startMusicForCurrentSegment()
        case .running:
            session.pause(now: date)
            if musicFollowsTimer, !session.clock.segment.isBreak { spotify.pause() }
        }
        schedule()
    }

    func extend(minutes: Int) {
        guard !advanceIfNeeded(at: Date()) else { return }
        session.extend(by: TimeInterval(minutes * 60))
        schedule()
    }

    func skip() {
        let date = Date()
        if advanceIfNeeded(at: date) { return }
        if musicFollowsTimer, !idle { spotify.pause() }
        session.skip(now: date)
        updateIdlePlan()
        schedule()
        applyPendingMode()
    }

    func reset() {
        if musicFollowsTimer, !idle { spotify.pause() }
        session = Session(plan: plan(for: mode))
        schedule()
        applyPendingMode()
    }

    private func plan(for mode: Mode, keepingCycle: Bool = false) -> Plan {
        func seconds(_ duration: Duration) -> TimeInterval { TimeInterval(minutes(for: duration) * 60) }
        switch mode {
        case .focus:
            return .pomodoro(focus: seconds(.focus), short: seconds(.shortBreak),
                             long: seconds(.longBreak), longEvery: keepingCycle ? cycleLength : longEvery)
        case .relax: return .timer(seconds(.relax))
        case .sleep: return .timer(seconds(.sleep))
        case .meditate: return .timer(seconds(.meditate))
        }
    }

    private func updateIdlePlan() {
        objectWillChange.send()
        guard idle else { return }
        if session.clock.segment == .focus, cycleCompleted == 0, cycleLength != longEvery {
            session = Session(plan: plan(for: mode))
        } else {
            session.plan = plan(for: mode, keepingCycle: cycleLength > 0 && session.completedFocus > 0)
        }
    }

    /// Plays the current activity's playlist now, timer or not.
    func playMix() {
        let value = override(for: activity)
        spotify.play(value.isEmpty ? activity.defaultPlaylist : value, activityID: activity.id)
    }

    private func startMusicForCurrentSegment() {
        guard musicFollowsTimer else { return }
        if session.clock.segment.isBreak {
            spotify.pause()
        } else {
            let value = override(for: activity)
            spotify.play(value.isEmpty ? activity.defaultPlaylist : value, activityID: activity.id)
        }
    }

    private func schedule() {
        deadline?.invalidate()
        deadline = nil
        ticker?.cancel()
        ticker = nil
        now = Date()
        guard let endsAt = session.clock.endsAt else { return }
        let timer = Timer(fire: endsAt, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.session.clock.endsAt == endsAt else { return }
                if !self.advanceIfNeeded(at: Date()) { self.schedule() }
            }
        }
        deadline = timer
        RunLoop.main.add(timer, forMode: .common)

        ticker = Task { [weak self] in
            while !Task.isCancelled {
                let remaining = endsAt.timeIntervalSinceNow
                guard remaining > 0 else { break }
                let nextSecond = remaining - (remaining.rounded(.up) - 1)
                try? await Task.sleep(for: .seconds(max(0.02, nextSecond)))
                guard let self, !Task.isCancelled, Date() < endsAt else { break }
                self.now = Date()
            }
        }
    }

    @discardableResult
    private func advanceIfNeeded(at date: Date) -> Bool {
        guard let endsAt = session.clock.endsAt, date >= endsAt,
              let finished = session.advance(now: date) else { return false }
        let finishedTitle = finished == .block ? mode.title : finished.title
        completions += 1
        updateIdlePlan()

        var startedNext = false
        if pendingMode != nil {
            applyPendingMode()
        } else if autoStart, finished != .block, !preview {
            session.start(now: date)
            startedNext = true
            startMusicForCurrentSegment()
        } else if musicFollowsTimer, !finished.isBreak {
            if mode == .sleep, finished == .block {
                spotify.fadeOutAndPause(seconds: 10)
            } else {
                spotify.pause()
            }
        }
        // After any mode switch, so the banner names what really comes next.
        notify(ended: finishedTitle, wasBreak: finished.isBreak, startsNext: startedNext)
        schedule()
        return true
    }

    private func requestNotifications() {
        guard !preview, notificationAuthorization == nil else { return }
        notificationAuthorization = Task {
            (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])) ?? false
        }
    }

    private func notify(ended: String, wasBreak: Bool, startsNext: Bool) {
        guard !preview else { return }
        // A faint chime: bright when work ends and rest begins, warm when rest
        // ends and it's back to work.
        if let chime = NSSound(named: wasBreak ? "Hero" : "Glass") {
            chime.volume = 0.18
            chime.play()
        }
        requestNotifications()
        let next = segmentTitle
        let authorization = notificationAuthorization
        Task {
            guard await authorization?.value == true else { return }
            let content = UNMutableNotificationContent()
            content.title = "\(ended) complete"
            content.body = startsNext ? "\(next) is starting." : "Next: \(next)"
            try? await UNUserNotificationCenter.current().add(
                UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            )
        }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
