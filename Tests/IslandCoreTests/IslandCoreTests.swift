import Foundation
import GestureEngine
import Testing
@testable import IslandCore

private let music = Activity(id: ActivityID("music"), priority: .media, title: "Music", symbolName: "music.note")
private let meeting = Activity(id: ActivityID("meeting"), priority: .calendar, title: "Meeting", symbolName: "calendar")
private let volume = TransientEvent(key: "volume", rank: .hud, title: "50%", symbolName: "speaker.wave.2")
private let charging = TransientEvent(key: "power", rank: .notification, title: "Charging", symbolName: "bolt")
private let headphones = TransientEvent(key: "audio", rank: .notification, title: "Connected", symbolName: "headphones")

private extension IslandMachine {
    @discardableResult mutating func send(_ events: IslandEvent...) -> [IslandEffect] {
        events.flatMap { handle($0) }
    }

    mutating func fire(_ kind: TimerKind) {
        if let token = activeTimers.first(where: { $0.kind == kind }) { send(.timerFired(token)) }
    }

    /// Lets every running timer finish. Returns false if they never stop.
    mutating func runTimers() -> Bool {
        for _ in 0..<50 {
            guard let token = activeTimers.min(by: { $0.generation < $1.generation }) else { return true }
            send(.timerFired(token))
        }
        return false
    }
}

@Suite struct ActivityTests {
    @Test func startsAndEnds() {
        var m = IslandMachine()
        #expect(m.presentation == .idle)
        m.send(.activityStarted(music))
        #expect(m.presentation == .compact)
        m.send(.activityEnded(music.id))
        #expect(m.presentation == .idle)
    }

    @Test func higherPriorityComesFirst() {
        var m = IslandMachine()
        m.send(.activityStarted(meeting), .activityStarted(music))
        #expect(m.activities.map(\.id) == [music.id, meeting.id])
        #expect(m.selected == music)
    }

    @Test func userChoiceSurvivesNewActivities() {
        var m = IslandMachine()
        m.send(.activityStarted(music), .activityStarted(meeting), .middleClicked)
        #expect(m.selected == meeting)
        m.send(.activityStarted(Activity(id: ActivityID("x"), priority: .pinned, title: "X", symbolName: "pin")))
        #expect(m.selected == meeting)
        m.send(.activityEnded(meeting.id))
        #expect(m.selected?.id == ActivityID("x"))
    }

    @Test func companionIsTheNextOtherActivity() {
        var m = IslandMachine()
        #expect(m.companion == nil)
        m.send(.activityStarted(music))
        #expect(m.companion == nil)
        m.send(.activityStarted(meeting))
        #expect(m.companion == meeting)
        m.send(.middleClicked)
        #expect(m.selected == meeting && m.companion == music)
    }

    @Test func updateChangesContentInPlace() {
        var m = IslandMachine()
        var changed = music
        changed.title = "Next track"
        m.send(.activityStarted(music), .activityUpdated(changed))
        #expect(m.activities == [changed])
    }

    @Test func updateDoesNotBringBackADismissedActivity() {
        var m = IslandMachine()
        m.send(.activityStarted(music), .swiped(.up), .activityUpdated(music))
        #expect(m.presentation == .idle)
        m.send(.restoreDismissed)
        #expect(m.selected == music)
    }

    @Test func startingAgainBringsBackADismissedActivity() {
        var m = IslandMachine()
        m.send(.activityStarted(music), .swiped(.up), .activityStarted(music))
        #expect(m.presentation == .compact)
        #expect(m.dismissed.isEmpty)
    }

    @Test func endedActivityCannotBeRestored() {
        var m = IslandMachine()
        m.send(.activityStarted(music), .swiped(.up), .activityEnded(music.id), .restoreDismissed)
        #expect(m.presentation == .idle)
    }
}

@Suite struct AmbientTests {
    private let month = Activity(id: ActivityID("month"), priority: .ambient, title: "Calendar", symbolName: "calendar", panel: .calendar)

    @Test func neverWidensTheNotch() {
        var m = IslandMachine()
        m.send(.activityStarted(month))
        #expect(m.presentation == .idle && m.companion == nil)
        m.send(.swiped(.up), .middleClicked, .peek(month.id))
        #expect(m.presentation == .idle && m.activities == [month])
    }

    @Test func isWhatTheOpenIslandShowsWhenNothingElseIsOn() {
        var m = IslandMachine()
        m.send(.activityStarted(month), .pointerEntered, .clicked)
        #expect(m.presentation == .expanded && m.selected == month)
    }

    @Test func comesAfterEverythingElse() {
        var m = IslandMachine()
        m.send(.activityStarted(month), .activityStarted(music))
        #expect(m.selected == music && m.companion == nil)
        m.send(.pointerEntered, .clicked, .swiped(.down))
        #expect(m.selected == month)
        // Closing goes back to the music, and so does opening again.
        m.send(.swiped(.up))
        #expect(m.presentation == .compact && m.selected == music)
        m.send(.clicked)
        #expect(m.selected == music)
    }
}

@Suite struct CountdownTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    @Test func readsNaturally() {
        for (seconds, text) in [(0.0, "now"), (-50, "now"), (1, "1m"), (60, "1m"), (61, "2m"), (3540, "59m"), (3600, "1h"), (3900, "1h 5m"), (7200, "2h")] {
            #expect(Countdown.text(from: now, to: now + seconds) == text)
        }
    }

    @Test func changesExactlyWhenTheTextDoes() throws {
        let target = now + 754
        var date = now, texts = [Countdown.text(from: now, to: target)]
        while let next = Countdown.nextChange(after: date, to: target) {
            #expect(next > date)
            #expect(Countdown.text(from: next - 0.01, to: target) == texts.last)
            date = next
            texts.append(Countdown.text(from: next, to: target))
        }
        #expect(texts.first == "13m" && texts.last == "now" && Set(texts).count == texts.count)
        #expect(date == target)
    }
}

@Suite struct ExpansionTests {
    @Test func hoverExpandsAfterADelayAndCollapsesAfterLeaving() {
        var m = IslandMachine()
        m.send(.pointerEntered)
        #expect(m.presentation == .idle)
        m.fire(.hoverExpand)
        #expect(m.presentation == .expanded)
        m.send(.pointerExited)
        #expect(m.presentation == .expanded)
        m.fire(.hoverCollapse)
        #expect(m.presentation == .idle)
    }

    @Test func passingOverDoesNotExpand() {
        var m = IslandMachine()
        m.send(.pointerEntered, .pointerExited)
        #expect(m.activeTimers.isEmpty)
    }

    @Test func returningCancelsTheCollapse() {
        var m = IslandMachine()
        m.send(.pointerEntered, .clicked, .pointerExited, .pointerEntered)
        #expect(m.activeTimers.isEmpty)
        #expect(m.presentation == .expanded)
    }

    @Test func hoverCanBeTurnedOff() {
        var rules = IslandRules()
        rules.hoverExpands = false
        var m = IslandMachine(rules: rules)
        let effects = m.send(.pointerEntered)
        #expect(effects.isEmpty)
        m.send(.clicked)
        #expect(m.presentation == .expanded)
    }

    @Test func canStayShutWhileNothingIsGoingOn() {
        var m = IslandMachine()
        m.rules.expandsWhenIdle = false
        let month = Activity(id: ActivityID("month"), priority: .ambient, title: "", symbolName: "")
        m.send(.activityStarted(month), .pointerEntered, .clicked, .swiped(.down))
        #expect(m.presentation == .idle && m.activeTimers.isEmpty)
        m.send(.activityStarted(music), .clicked)
        #expect(m.presentation == .expanded)
    }

    @Test func swipeDownExpandsThenCycles() {
        var m = IslandMachine()
        m.send(.activityStarted(music), .activityStarted(meeting), .pointerEntered, .swiped(.down))
        #expect(m.presentation == .expanded)
        #expect(m.selected == music)
        m.send(.swiped(.down))
        #expect(m.selected == meeting)
        m.send(.swiped(.down))
        #expect(m.selected == music)
    }

    @Test func swipeUpCollapsesWithoutDismissing() {
        var m = IslandMachine()
        m.send(.activityStarted(music), .pointerEntered, .clicked, .swiped(.up))
        #expect(m.presentation == .compact)
        #expect(m.activeTimers.isEmpty)
        m.send(.swiped(.up))
        #expect(m.presentation == .idle)
    }

    @Test func expandingWithoutThePointerClosesItself() {
        var m = IslandMachine()
        m.send(.clicked)
        #expect(m.presentation == .expanded)
        let finished = m.runTimers()
        #expect(finished)
        #expect(m.presentation == .idle)
    }

    @Test func staleTimerIsIgnored() {
        var m = IslandMachine()
        m.send(.pointerEntered)
        let old = m.activeTimers.first!
        m.send(.pointerExited, .pointerEntered, .timerFired(old))
        #expect(m.presentation == .idle)
    }
}

@Suite struct SkippingTests {
    private func skips(_ effects: [IslandEffect]) -> [Bool] {
        effects.compactMap { if case .skip(let forward) = $0 { forward } else { nil } }
    }

    @Test func sidewaysSwipesSkipTracks() {
        var m = IslandMachine()
        m.send(.activityStarted(music))
        let left = m.send(.swiped(.left)), right = m.send(.swiped(.right))
        #expect(skips(left) == [true] && skips(right) == [false])
        m.send(.pointerEntered, .clicked)
        let open = m.send(.swiped(.left))
        #expect(skips(open) == [true] && m.presentation == .expanded)
    }

    @Test func directionCanBeReversed() {
        var m = IslandMachine()
        m.rules.skipsNaturally = false
        m.send(.activityStarted(music))
        let left = m.send(.swiped(.left))
        #expect(skips(left) == [false])
    }

    @Test func onlySkipsWhenMediaIsShown() {
        var m = IslandMachine()
        var all = m.send(.swiped(.left), .activityStarted(meeting), .swiped(.left))
        m.send(.activityStarted(music))
        all += m.send(.middleClicked, .swiped(.left), .setHidden(true), .swiped(.left))
        m.send(.setHidden(false), .middleClicked)
        m.rules.swipesSkipTracks = false
        all += m.send(.swiped(.left))
        #expect(skips(all).isEmpty)
    }

    @Test func swipingAPeekAwayKeepsTheMusic() {
        var m = IslandMachine()
        m.send(.activityStarted(music), .peek(music.id))
        #expect(m.presentation == .peek)
        m.send(.swiped(.up))
        #expect(m.presentation == .compact && m.selected == music)
    }
}

@Suite struct TransientTests {
    @Test func returnsToTheActivityAfterwards() {
        var m = IslandMachine()
        m.send(.activityStarted(music), .transient(volume))
        #expect(m.presentation == .transient)
        m.fire(.transient)
        #expect(m.presentation == .compact)
    }

    @Test func sameKeyReplacesAndRestartsTheTimer() {
        var m = IslandMachine()
        m.send(.transient(volume))
        let first = m.activeTimers
        var louder = volume
        louder.title = "60%"
        m.send(.transient(louder))
        #expect(m.transient == louder)
        #expect(m.activeTimers != first && m.activeTimers.count == 1)
    }

    @Test func hudInterruptsANotificationWhichThenReturns() {
        var m = IslandMachine()
        m.send(.transient(charging), .transient(volume))
        #expect(m.transient == volume)
        m.fire(.transient)
        #expect(m.transient == charging)
        m.fire(.transient)
        #expect(m.presentation == .idle)
    }

    @Test func notificationsQueue() {
        var m = IslandMachine()
        m.send(.transient(charging), .transient(headphones))
        #expect(m.transient == charging)
        m.fire(.transient)
        #expect(m.transient == headphones)
    }

    @Test func arrivingWhileExpandedDoesNotCollapse() {
        var m = IslandMachine()
        m.send(.pointerEntered, .clicked, .transient(volume))
        #expect(m.presentation == .expanded)
        #expect(m.transient == volume)
    }

    @Test func queueIsBounded() {
        var m = IslandMachine()
        for i in 0..<100 {
            m.send(.transient(TransientEvent(key: "\(i)", rank: .notification, title: "", symbolName: "")))
        }
        let finished = m.runTimers()
        #expect(finished)
        #expect(m.presentation == .idle)
    }
}

@Suite struct HiddenAndLockedTests {
    @Test func fullScreenKeepsActivities() {
        var m = IslandMachine()
        m.send(.activityStarted(music), .setHidden(true))
        #expect(m.presentation == .hidden)
        m.send(.activityStarted(meeting), .setHidden(false))
        #expect(m.presentation == .compact)
        #expect(m.activities.count == 2)
    }

    @Test func hoverDoesNothingInFullScreenButClickingWorks() {
        var m = IslandMachine()
        m.send(.setHidden(true), .pointerEntered)
        #expect(m.activeTimers.isEmpty)
        m.send(.clicked)
        #expect(m.presentation == .expanded)
        m.send(.pointerExited)
        m.fire(.hoverCollapse)
        #expect(m.presentation == .hidden)
    }

    @Test func cannotExpandInFullScreenWithoutARealNotch() {
        var rules = IslandRules()
        rules.canExpandWhileHidden = false
        var m = IslandMachine(rules: rules)
        m.send(.setHidden(true), .clicked, .swiped(.down))
        #expect(m.presentation == .hidden)
    }

    @Test func lockingCollapsesAndBlocksExpanding() {
        var m = IslandMachine()
        m.send(.activityStarted(music), .pointerEntered, .clicked, .setLocked(true))
        #expect(m.presentation == .compact)
        m.send(.clicked, .swiped(.down))
        #expect(m.presentation == .compact)
        m.send(.setLocked(false), .clicked)
        #expect(m.presentation == .expanded)
    }
}

/// Repeatable random numbers, so a failure can be reproduced from its seed.
private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

@Suite struct RandomSequenceTests {
    @Test func neverGetsStuck() {
        let events: [IslandEvent] = [
            .activityStarted(music), .activityStarted(meeting), .activityUpdated(music),
            .activityStarted(Activity(id: ActivityID("month"), priority: .ambient, title: "", symbolName: "")), .activityEnded(ActivityID("month")),
            .activityEnded(music.id), .activityEnded(meeting.id), .restoreDismissed,
            .peek(music.id), .peek(meeting.id),
            .transient(volume), .transient(charging), .transient(headphones),
            .pointerEntered, .pointerExited, .clicked, .middleClicked,
            .swiped(.up), .swiped(.down), .swiped(.left), .swiped(.right),
            .setHidden(true), .setHidden(false), .setLocked(true), .setLocked(false),
        ]
        for seed in 0..<1000 {
            var random = SeededGenerator(state: UInt64(seed))
            var m = IslandMachine()
            for _ in 0..<200 {
                if Int.random(in: 0..<4, using: &random) == 0,
                   let token = m.activeTimers.sorted(by: { $0.generation < $1.generation }).randomElement(using: &random) {
                    m.send(.timerFired(token))
                } else {
                    m.send(events.randomElement(using: &random)!)
                }
                #expect(!(m.isExpanded && m.isLocked), "seed \(seed): expanded while locked")
                #expect((m.selected == nil) == m.activities.isEmpty, "seed \(seed): selection lost")
                #expect(Set(m.activities.map(\.id)).isDisjoint(with: m.dismissed.map(\.id)), "seed \(seed): shown and dismissed")
                #expect(m.activities.map(\.priority) == m.activities.map(\.priority).sorted(by: >), "seed \(seed): order")
                if m.isExpanded, !m.isPointerInside {
                    #expect(m.activeTimers.contains { $0.kind == .hoverCollapse }, "seed \(seed): nothing will close it")
                }
            }
            m.send(.setHidden(false), .setLocked(false), .pointerExited)
            let finished = m.runTimers()
            #expect(finished, "seed \(seed): timers never stop")
            let isQuiet = m.activities.allSatisfy { $0.priority == .ambient }
            #expect(m.presentation == (isQuiet ? .idle : .compact), "seed \(seed): stuck in \(m.presentation)")
        }
    }
}
