import Foundation

enum Segment: Equatable {
    case focus, shortBreak, longBreak, block

    var title: String {
        switch self {
        case .focus: "Focus"
        case .shortBreak: "Short break"
        case .longBreak: "Long break"
        case .block: "Session"
        }
    }

    var isBreak: Bool { self == .shortBreak || self == .longBreak }
}

enum Plan: Equatable {
    case pomodoro(focus: TimeInterval, short: TimeInterval, long: TimeInterval, longEvery: Int)
    case timer(TimeInterval)

    var first: Segment {
        if case .timer = self { return .block }
        return .focus
    }

    func duration(for segment: Segment) -> TimeInterval {
        switch self {
        case let .timer(duration): return duration
        case let .pomodoro(focus, short, long, _):
            switch segment {
            case .shortBreak: return short
            case .longBreak: return long
            case .focus, .block: return focus
            }
        }
    }
}

enum Clock: Equatable {
    case idle(next: Segment)
    case running(Segment, endsAt: Date, duration: TimeInterval)
    case paused(Segment, remaining: TimeInterval, duration: TimeInterval)

    var segment: Segment {
        switch self {
        case let .idle(segment), let .running(segment, _, _), let .paused(segment, _, _):
            return segment
        }
    }

    var isIdle: Bool {
        if case .idle = self { return true }
        return false
    }

    var endsAt: Date? {
        if case let .running(_, endsAt, _) = self { return endsAt }
        return nil
    }
}

struct Session: Equatable {
    var plan: Plan
    var clock: Clock
    var completedFocus: Int

    init(plan: Plan) {
        self.plan = plan
        clock = .idle(next: plan.first)
        completedFocus = 0
    }

    mutating func start(now: Date) {
        guard case let .idle(next) = clock else { return }
        let duration = plan.duration(for: next)
        clock = .running(next, endsAt: now.addingTimeInterval(duration), duration: duration)
    }

    mutating func pause(now: Date) {
        guard case let .running(segment, endsAt, duration) = clock, endsAt > now else { return }
        clock = .paused(segment, remaining: min(duration, endsAt.timeIntervalSince(now)), duration: duration)
    }

    mutating func resume(now: Date) {
        guard case let .paused(segment, remaining, duration) = clock else { return }
        clock = .running(segment, endsAt: now.addingTimeInterval(remaining), duration: duration)
    }

    /// More time on the segment in progress; the length grows with it.
    mutating func extend(by seconds: TimeInterval) {
        switch clock {
        case .idle: return
        case let .running(segment, endsAt, duration):
            clock = .running(segment, endsAt: endsAt.addingTimeInterval(seconds), duration: duration + seconds)
        case let .paused(segment, remaining, duration):
            clock = .paused(segment, remaining: remaining + seconds, duration: duration + seconds)
        }
    }

    mutating func skip(now: Date) {
        if advance(now: now) != nil { return }
        // Skipping work does not earn a completed focus.
        clock = .idle(next: clock.segment == .focus ? .shortBreak : plan.first)
    }

    mutating func reset() {
        clock = .idle(next: plan.first)
        completedFocus = 0
    }

    @discardableResult
    mutating func advance(now: Date) -> Segment? {
        guard let endsAt = clock.endsAt, now >= endsAt else { return nil }
        let finished = clock.segment
        clock = .idle(next: next(after: finished))
        if finished == .focus { completedFocus += 1 }
        return finished
    }

    func next(after segment: Segment) -> Segment {
        guard case let .pomodoro(_, _, _, interval) = plan, segment == .focus else { return plan.first }
        return (completedFocus + 1).isMultiple(of: max(1, interval)) ? .longBreak : .shortBreak
    }

    func remaining(now: Date) -> TimeInterval {
        switch clock {
        case let .idle(next): return plan.duration(for: next)
        case let .paused(_, remaining, _): return remaining
        case let .running(_, endsAt, duration): return min(duration, max(0, endsAt.timeIntervalSince(now)))
        }
    }

    func progress(now: Date) -> Double {
        switch clock {
        case .idle: return 0
        case let .running(_, _, duration), let .paused(_, _, duration):
            guard duration > 0 else { return 0 }
            return 1 - remaining(now: now) / duration
        }
    }
}

func clockText(_ seconds: TimeInterval) -> String {
    let total = Int(max(0, seconds).rounded(.up))
    return String(format: "%02d:%02d", total / 60, total % 60)
}
