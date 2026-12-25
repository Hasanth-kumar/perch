import CoreGraphics
import Testing
@testable import GestureEngine

/// Runs a touch made of equal steps and returns every output.
private func touch(
    _ recognizer: inout SwipeRecognizer,
    steps: [(CGFloat, CGFloat)],
    interval: Double = 0.016,
    end: ScrollSample.Phase = .ended
) -> [SwipeOutput] {
    var time = 100.0
    var outputs = [recognizer.handle(ScrollSample(phase: .began, time: time))]
    for (dx, dy) in steps {
        time += interval
        outputs.append(recognizer.handle(ScrollSample(phase: .changed, dx: dx, dy: dy, time: time)))
    }
    outputs.append(recognizer.handle(ScrollSample(phase: end, time: time + interval)))
    return outputs
}

private func commits(_ outputs: [SwipeOutput]) -> [SwipeDirection] {
    outputs.compactMap { if case .committed(let d) = $0 { d } else { nil } }
}

@Suite struct SwipeRecognizerTests {
    @Test(arguments: zip(SwipeDirection.allCases, [(0, -10), (0, 10), (-10, 0), (10, 0)] as [(CGFloat, CGFloat)]))
    func recognisesEachDirection(direction: SwipeDirection, step: (CGFloat, CGFloat)) {
        var recognizer = SwipeRecognizer()
        #expect(commits(touch(&recognizer, steps: Array(repeating: step, count: 6))) == [direction])
    }

    @Test func oneTouchGivesOneSwipe() {
        var recognizer = SwipeRecognizer()
        #expect(commits(touch(&recognizer, steps: Array(repeating: (0, 10), count: 60))) == [.down])
        #expect(commits(touch(&recognizer, steps: Array(repeating: (0, 10), count: 60))) == [.down])
    }

    @Test func reversingBeforeTheThresholdCancels() {
        var recognizer = SwipeRecognizer()
        let outputs = touch(&recognizer, steps: [(0, 12), (0, 12), (0, -6), (0, -12)], interval: 0.05)
        #expect(commits(outputs).isEmpty)
        #expect(outputs.last == .cancelled)
        let progress = outputs.compactMap { if case .tracking(_, let p) = $0 { p } else { nil } }
        #expect(progress.max()! > progress.last!)
    }

    @Test func quickFlickNeedsLessTravel() {
        var recognizer = SwipeRecognizer()
        #expect(commits(touch(&recognizer, steps: [(0, 10), (0, 12)])) == [.down])
        #expect(commits(touch(&recognizer, steps: [(0, 10), (0, 12)], interval: 0.2)).isEmpty)
    }

    @Test func flickingBackDoesNotCommit() {
        var recognizer = SwipeRecognizer()
        #expect(commits(touch(&recognizer, steps: [(0, 30), (0, -12)])).isEmpty)
    }

    @Test func staysOnTheAxisItStartedOn() {
        var recognizer = SwipeRecognizer()
        #expect(commits(touch(&recognizer, steps: [(0, 8)] + Array(repeating: (30, 0), count: 5), interval: 0.2)).isEmpty)
    }

    @Test func mouseWheelNeverSwipes() {
        var recognizer = SwipeRecognizer()
        for i in 0..<50 {
            #expect(recognizer.handle(ScrollSample(phase: .none, dy: 40, time: Double(i))) == .ignored)
        }
    }

    @Test func momentumNeverSwipes() {
        var recognizer = SwipeRecognizer()
        _ = touch(&recognizer, steps: [(0, 5)], interval: 0.2)
        for i in 0..<50 {
            let sample = ScrollSample(phase: .none, isMomentum: true, dy: 40, time: 200 + Double(i))
            #expect(recognizer.handle(sample) == .ignored)
        }
    }

    @Test func cancelledTouchDoesNothing() {
        var recognizer = SwipeRecognizer()
        #expect(commits(touch(&recognizer, steps: [(0, 10), (0, 12)], end: .cancelled)).isEmpty)
    }

    @Test func changeWithoutABeginningIsIgnored() {
        var recognizer = SwipeRecognizer()
        #expect(recognizer.handle(ScrollSample(phase: .changed, dy: 100, time: 1)) == .ignored)
    }
}
