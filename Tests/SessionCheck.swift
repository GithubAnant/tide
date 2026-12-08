import Foundation

@main
enum SessionCheck {
    static func main() {
        let origin = Date(timeIntervalSince1970: 10_000)
        var now = origin
        var session = Session(plan: .pomodoro(focus: 25 * 60, short: 300, long: 900, longEvery: 4))
        for round in 1...4 {
            session.start(now: now)
            assert(session.clock.segment == .focus)
            assert(session.advance(now: now.addingTimeInterval(1499)) == nil)
            now = now.addingTimeInterval(1501)
            assert(session.advance(now: now) == .focus)
            assert(session.completedFocus == round)

            let rest: Segment = round == 4 ? .longBreak : .shortBreak
            assert(session.clock == .idle(next: rest))
            session.start(now: now)
            now = now.addingTimeInterval(round == 4 ? 900 : 300)
            assert(session.advance(now: now) == rest)
            assert(session.clock == .idle(next: .focus))
        }
        session.start(now: now)
        session.pause(now: now.addingTimeInterval(100))
        assert(session.remaining(now: now.addingTimeInterval(500)) == 1400)
        session.resume(now: now.addingTimeInterval(500))
        assert(session.clock.endsAt == now.addingTimeInterval(1900))
        assert(session.remaining(now: now.addingTimeInterval(510)) == 1390)
        session.extend(by: 120)
        assert(session.remaining(now: now.addingTimeInterval(510)) == 1510)
        session.skip(now: now.addingTimeInterval(510))
        assert(session.clock == .idle(next: .shortBreak) && session.completedFocus == 4)
        session.reset()
        assert(session.clock == .idle(next: .focus) && session.completedFocus == 0)

        var timer = Session(plan: .timer(60))
        timer.start(now: origin)
        assert(timer.advance(now: origin.addingTimeInterval(61)) == .block)
        assert(timer.clock == .idle(next: .block) && timer.remaining(now: origin) == 60)
        assert(timer.advance(now: origin.addingTimeInterval(62)) == nil)
        print("Session self-check passed (four rounds, pause/resume, overdue advance, skip/reset, single timer).")
    }
}
