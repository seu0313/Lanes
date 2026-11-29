import XCTest
@testable import Motion

final class MotionPlaybackTests: XCTestCase {
    @MainActor
    func testRepeatsUseOneBaselineAndAbsoluteTime() async throws {
        let clock = TestClock(time: 100)
        let session = MotionPlaybackSession<Int>(clock: clock)
        var captureCount = 0
        var targetChecks = 0
        var samples: [Double] = []
        var outcomes: [MotionOutcome] = []
        try session.play(
            move(to: 10),
            repeating: .count(2),
            captureBaseline: { _, _ in
                XCTAssertEqual(clock.readCount, 0)
                captureCount += 1
                return MotionPose(translateY: 2)
            },
            isTargetAvailable: { _ in
                targetChecks += 1
                return true
            },
            applyFrame: { if let frame = $0[1] { samples.append(frame.pose.translateY) } },
            completion: {
                XCTAssertFalse(session.isRunning)
                XCTAssertEqual(clock.stopCount, 1)
                outcomes.append($0)
            }
        )
        XCTAssertTrue(session.isRunning)
        XCTAssertEqual(samples, [2])
        XCTAssertEqual(clock.readCount, 1)
        XCTAssertEqual(clock.startCount, 1)
        XCTAssertEqual(targetChecks, 1)

        clock.fire(at: 99)
        clock.fire(at: 100.25)
        clock.fire(at: 101)
        clock.fire(at: 101.75)
        clock.fire(at: 105)
        XCTAssertEqual(samples, [2, 2, 4, 2, 8, 10])
        XCTAssertEqual(outcomes, [.finished])
        XCTAssertEqual(captureCount, 1)
        XCTAssertEqual(targetChecks, 6)
        session.cancel()
        XCTAssertEqual(outcomes, [.finished])
    }

    @MainActor
    func testRoundedRepeatBoundaryRestartsAtBaseline() async throws {
        let clock = TestClock()
        let session = MotionPlaybackSession<Int>(clock: clock)
        var samples: [Double] = []
        var outcomes: [MotionOutcome] = []
        let duration = 0.3
        try session.play(
            move(to: 10, duration: duration), repeating: .count(4),
            captureBaseline: { _, _ in MotionPose(translateY: 2) }, isTargetAvailable: { _ in true },
            applyFrame: { if let frame = $0[1] { samples.append(frame.pose.translateY) } },
            completion: { outcomes.append($0) }
        )
        clock.fire(at: (3 * duration).nextDown)
        XCTAssertEqual(try XCTUnwrap(samples.last), 10, accuracy: 1e-12)
        clock.fire(at: 3 * duration)
        XCTAssertEqual(samples.last, 2)
        clock.fire(at: 4 * duration)
        XCTAssertEqual(samples.last, 10)
        XCTAssertEqual(outcomes, [.finished])
    }

    @MainActor
    func testBusyCancelAndPerFrameTargetLossFreezeLastFrame() async throws {
        let clock = TestClock()
        let session = MotionPlaybackSession<Int>(clock: clock)
        let timeline = MotionTimeline<Int> {
            MotionNode.parallel {
                MotionNode.track(1) { MotionStep(duration: 1) { .translateY(to: 10) } }
                MotionNode.track(2) { MotionStep(duration: 1) { .translateY(to: 20) } }
            }
        }
        var available: Set = [1, 2]
        var applied: [[Int: MotionFrame]] = []
        var outcomes: [MotionOutcome] = []

        func start() throws {
            try session.play(
                timeline,
                repeating: .forever,
                captureBaseline: { id, _ in available.contains(id) ? MotionPose() : nil },
                isTargetAvailable: { available.contains($0) },
                applyFrame: { applied.append($0) },
                completion: { outcomes.append($0) }
            )
        }

        try start()
        clock.fire(at: 0.5)
        let beforeCancel = try XCTUnwrap(applied.last)
        let oldTick = try XCTUnwrap(clock.handler)
        XCTAssertThrowsError(try start()) { XCTAssertEqual($0 as? MotionError, .busy) }
        session.cancel()
        oldTick(0.75)
        XCTAssertEqual(applied.last, beforeCancel)
        XCTAssertEqual(outcomes, [.cancelled])
        XCTAssertEqual(clock.stopCount, 1)

        try start()
        oldTick(0.75)
        XCTAssertEqual(applied.last?[1]?.pose.translateY, 0)
        clock.fire(at: 4.75)
        let beforeLoss = try XCTUnwrap(applied.last)
        XCTAssertEqual(beforeLoss[2]?.pose.translateY, 15)
        available.remove(2)
        clock.fire(at: 4.9)
        XCTAssertEqual(applied.last, beforeLoss)
        XCTAssertFalse(session.isRunning)
        XCTAssertEqual(outcomes, [.cancelled, .targetLost])
        session.targetLost()
        XCTAssertEqual(outcomes, [.cancelled, .targetLost])
    }

    @MainActor
    func testPreflightErrorsAndEmptyTimelinesNeverTouchClock() async throws {
        let clock = TestClock()
        let session = MotionPlaybackSession<Int>(clock: clock)
        let timeline = move(to: 9)
        let unexpectedFrame: @MainActor ([Int: MotionFrame]) -> Void = { _ in XCTFail("Unexpected frame") }
        let unexpectedOutcome: @MainActor (MotionOutcome) -> Void = { _ in XCTFail("Unexpected completion") }

        XCTAssertThrowsError(try session.play(
            timeline, captureBaseline: { _, _ in nil }, isTargetAvailable: { _ in true },
            applyFrame: unexpectedFrame, completion: unexpectedOutcome
        )) { XCTAssertEqual($0 as? MotionError, .missingTarget(id: "1")) }

        XCTAssertThrowsError(try session.play(
            timeline, captureBaseline: { _, _ in MotionPose() }, isTargetAvailable: { _ in false },
            applyFrame: unexpectedFrame, completion: unexpectedOutcome
        )) { XCTAssertEqual($0 as? MotionError, .missingTarget(id: "1")) }

        XCTAssertThrowsError(try session.play(
            timeline, repeating: .count(0), captureBaseline: { _, _ in MotionPose() }, isTargetAvailable: { _ in true },
            applyFrame: unexpectedFrame, completion: unexpectedOutcome
        )) { XCTAssertEqual($0 as? MotionError, .invalidRepeatCount(0)) }

        XCTAssertThrowsError(try session.play(
            move(to: 0, duration: .greatestFiniteMagnitude), repeating: .count(2),
            captureBaseline: { _, _ in MotionPose() }, isTargetAvailable: { _ in true },
            applyFrame: unexpectedFrame, completion: unexpectedOutcome
        )) { XCTAssertEqual($0 as? MotionError, .timingOverflow) }

        let emptyTimelines: [MotionTimeline<Int>] = [
            MotionTimeline {},
            MotionTimeline { .track(3) { MotionStep(duration: 5) {} } },
        ]
        for timeline in emptyTimelines {
            var outcomes: [MotionOutcome] = []
            try session.play(
                timeline, repeating: .forever,
                captureBaseline: { _, _ in XCTFail("Unexpected baseline capture"); return nil },
                isTargetAvailable: { _ in XCTFail("Unexpected target check"); return false },
                applyFrame: unexpectedFrame,
                completion: { outcomes.append($0) }
            )
            XCTAssertEqual(outcomes, [.finished])
        }

        XCTAssertFalse(session.isRunning)
        XCTAssertEqual(clock.readCount, 0)
        XCTAssertEqual(clock.startCount, 0)
        XCTAssertEqual(clock.stopCount, 0)
    }

    @MainActor
    func testCompletionCanPlayAgainAndStaleTicksCannotReachNewRun() async throws {
        let clock = TestClock()
        let session = MotionPlaybackSession<Int>(clock: clock)
        var samples: [Double] = []
        var outcomes: [MotionOutcome] = []
        let applyFrame: @MainActor ([Int: MotionFrame]) -> Void = { if let frame = $0[1] { samples.append(frame.pose.translateY) } }
        let next = move(to: 30)
        try session.play(
            move(to: 10), captureBaseline: { _, _ in MotionPose() }, isTargetAvailable: { _ in true },
            applyFrame: applyFrame,
            completion: { outcome in
                outcomes.append(outcome)
                XCTAssertFalse(session.isRunning)
                XCTAssertNil(clock.handler)
                do {
                    try session.play(
                        next, captureBaseline: { _, _ in MotionPose(translateY: 10) }, isTargetAvailable: { _ in true },
                        applyFrame: applyFrame, completion: { outcomes.append($0) }
                    )
                } catch {
                    XCTFail("Reentrant play failed: \(error)")
                }
            }
        )

        let stale = try XCTUnwrap(clock.handler)
        clock.time = 1
        clock.fire(at: 1)
        XCTAssertTrue(session.isRunning)
        stale(3)
        XCTAssertEqual(samples, [0, 10, 10])
        clock.fire(at: 1.5)
        XCTAssertEqual(samples, [0, 10, 10, 20])
        session.cancel()
        XCTAssertEqual(outcomes, [.finished, .cancelled])
        XCTAssertEqual(clock.stopCount, 2)
    }

    @MainActor
    func testTargetLossDuringInitialApplyNeverStartsClock() async throws {
        let clock = TestClock()
        let session = MotionPlaybackSession<Int>(clock: clock)
        var outcomes: [MotionOutcome] = []
        try session.play(
            move(to: 1), captureBaseline: { _, _ in MotionPose() }, isTargetAvailable: { _ in true },
            applyFrame: { _ in session.targetLost() },
            completion: { outcomes.append($0) }
        )
        XCTAssertEqual(outcomes, [.targetLost])
        XCTAssertFalse(session.isRunning)
        XCTAssertEqual(clock.startCount, 0)
        XCTAssertEqual(clock.stopCount, 0)
    }

    @MainActor
    func testReentrantTickAndCancelDuringFinalApplyYieldOneOutcome() async throws {
        let clock = TestClock()
        let session = MotionPlaybackSession<Int>(clock: clock)
        var samples: [Double] = []
        var outcomes: [MotionOutcome] = []
        try session.play(
            move(to: 1), captureBaseline: { _, _ in MotionPose() }, isTargetAvailable: { _ in true },
            applyFrame: {
                guard let value = $0[1]?.pose.translateY else { return }
                samples.append(value)
                if value > 0 { clock.fire(at: 2) }
                if value == 1 { session.cancel() }
            },
            completion: { outcomes.append($0) }
        )

        clock.fire(at: 0.25)
        clock.fire(at: 1)
        XCTAssertEqual(samples, [0, 0.25, 1])
        XCTAssertEqual(outcomes, [.cancelled])
        XCTAssertEqual(clock.stopCount, 1)
    }

    @MainActor
    func testDirectPauseResumeAndReverseReuseOneBaseline() async throws {
        let clock = TestClock(time: 100)
        let session = MotionPlaybackSession<Int>(clock: clock)
        var captureCount = 0
        var samples: [Double] = []
        var outcomes: [MotionOutcome] = []
        try session.play(
            move(to: 10), prepareOnly: true,
            captureBaseline: { _, _ in
                captureCount += 1
                return MotionPose(translateY: 2)
            },
            isTargetAvailable: { _ in true },
            applyFrame: { if let frame = $0[1] { samples.append(frame.pose.translateY) } },
            completion: { outcomes.append($0) }
        )
        XCTAssertEqual(clock.readCount, 0)
        try session.seek(0.25)
        XCTAssertEqual(samples, [4])
        XCTAssertFalse(session.isRunning)

        try session.resume(.forward)
        clock.fire(at: 100.25)
        XCTAssertEqual(samples.last, 6)
        let stale = try XCTUnwrap(clock.handler)
        session.pause()
        XCTAssertFalse(session.isRunning)
        XCTAssertEqual(session.currentTime, 0.5)
        XCTAssertEqual(outcomes, [])

        clock.time = 200
        try session.resume(.backward)
        stale(100.75)
        XCTAssertEqual(samples.last, 6)
        clock.fire(at: 200.25)
        XCTAssertEqual(samples.last, 4)
        let staleReverse = try XCTUnwrap(clock.handler)
        clock.time = 201
        try session.resume(.forward)
        staleReverse(200.75)
        XCTAssertEqual(samples.last, 4)
        clock.fire(at: 201.25)
        XCTAssertEqual(samples.last, 6)
        clock.time = 202
        try session.resume(.backward)
        clock.fire(at: 202.5)
        XCTAssertEqual(samples.last, 2)
        XCTAssertEqual(session.currentTime, 0)
        XCTAssertEqual(outcomes, [.finished])
        XCTAssertEqual(captureCount, 1)

        clock.time = 300
        try session.resume(.backward)
        XCTAssertEqual(samples.last, 10)
        clock.fire(at: 301)
        XCTAssertEqual(samples.last, 2)
        XCTAssertEqual(outcomes, [.finished, .finished])
        XCTAssertEqual(captureCount, 1)
    }

    @MainActor
    func testDirectSeekDuringPlaybackReanchorsAndClamps() async throws {
        let clock = TestClock()
        let session = MotionPlaybackSession<Int>(clock: clock)
        var samples: [Double] = []
        var outcomes: [MotionOutcome] = []
        try session.play(
            move(to: 8), prepareOnly: true,
            captureBaseline: { _, _ in MotionPose() }, isTargetAvailable: { _ in true },
            applyFrame: { if let frame = $0[1] { samples.append(frame.pose.translateY) } },
            completion: { outcomes.append($0) }
        )
        try session.resume(.forward)
        clock.fire(at: 0.25)
        let stale = try XCTUnwrap(clock.handler)
        XCTAssertThrowsError(try session.seek(.nan)) {
            XCTAssertEqual($0 as? MotionError, .invalidSeekTime)
        }
        clock.time = 10
        try session.seek(0.5)
        stale(1)
        XCTAssertTrue(session.isRunning)
        XCTAssertEqual(samples.last, 4)
        clock.fire(at: 10.25)
        XCTAssertEqual(samples.last, 6)
        clock.fire(at: 10.5)
        XCTAssertEqual(samples.last, 8)
        XCTAssertFalse(session.isRunning)
        XCTAssertEqual(outcomes, [.finished])

        try session.seek(-10)
        XCTAssertEqual(samples.last, 0)
        try session.seek(10)
        XCTAssertEqual(samples.last, 8)
        XCTAssertEqual(outcomes, [.finished])
    }

    @MainActor
    func testBackwardSamplesNestedTimelineAndEveryTrackIteration() async throws {
        let clock = TestClock()
        let session = MotionPlaybackSession<Int>(clock: clock)
        let timeline = Timeline(playback: .serial) {
            Track(target: 1, playCount: 2) {
                Motion(easing: .easeIn, duration: 1).translateY(from: 0, to: 10)
            }
            Timeline(playback: .stagger(delay: 0.25)) {
                Track(target: 1) { Motion(easing: .linear, duration: 1).opacity(to: 0.5) }
                Track(target: 2) { Motion(easing: .linear, duration: 0.5).translateX(to: 20) }
            }
        }
        let schedule = try MotionSchedule(timeline)
        let sampler = try schedule.resolve { _, _ in MotionPose() }
        var frame: [Int: MotionFrame] = [:]
        var outcomes: [MotionOutcome] = []
        try session.play(
            timeline, prepareOnly: true,
            captureBaseline: { _, _ in MotionPose() }, isTargetAvailable: { _ in true },
            applyFrame: { frame = $0 }, completion: { outcomes.append($0) }
        )
        try session.resume(.backward)
        XCTAssertEqual(frame, sampler.frame(at: 3))
        for time in [0.5, 0.75, 1.5, 2.0, 2.5, 3.0] {
            clock.fire(at: time)
            XCTAssertEqual(frame, sampler.frame(at: 3 - time))
        }
        XCTAssertEqual(outcomes, [.finished])
    }

    private func move(to end: Double, duration: Double = 1) -> MotionTimeline<Int> {
        MotionTimeline<Int> {
            MotionNode.track(1) { MotionStep(duration: duration) { .translateY(to: end) } }
        }
    }
}

@MainActor
private final class TestClock: MotionClock {
    var time: Double
    private(set) var readCount = 0
    private(set) var startCount = 0
    private(set) var stopCount = 0
    private(set) var handler: (@MainActor (Double) -> Void)?

    var now: Double {
        readCount += 1
        return time
    }

    init(time: Double = 0) {
        self.time = time
    }

    func start(_ tick: @escaping @MainActor (Double) -> Void) {
        startCount += 1
        handler = tick
    }

    func stop() {
        stopCount += 1
        handler = nil
    }

    func fire(at time: Double) {
        handler?(time)
    }
}
