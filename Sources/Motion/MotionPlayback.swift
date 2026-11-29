public enum MotionRepeat: Equatable, Sendable {
    case once
    /// The total number of iterations, including the first.
    case count(Int)
    case forever

    fileprivate func totalDuration(for duration: Double) throws -> Double? {
        switch self {
        case .once:
            return duration
        case .count(let count):
            guard count > 0 else { throw MotionError.invalidRepeatCount(count) }
            let total = duration * Double(count)
            guard total.isFinite else { throw MotionError.timingOverflow }
            return total
        case .forever:
            return nil
        }
    }
}

public enum MotionOutcome: Equatable, Sendable {
    case finished
    case cancelled
    case targetLost
}

func motionTimeWithinIteration(_ time: Double, start: Double = 0, duration: Double) -> Double {
    let elapsed = time - start
    if time < start + duration { return elapsed }
    // Compare in timeline coordinates so a nonzero start does not shift an exact boundary.
    let nearest = (elapsed / duration).rounded()
    if nearest < 0x1p52, start + nearest * duration == time { return 0 }
    return elapsed.truncatingRemainder(dividingBy: duration)
}

/// The start time and ticks use the same monotonic source, in seconds.
@MainActor
protocol MotionClock: AnyObject {
    var now: Double { get }
    func start(_ tick: @escaping @MainActor (Double) -> Void)
    func stop()
}

@MainActor
final class MotionPlaybackSession<ID: Hashable> {
    private let clock: any MotionClock
    private var run: Run?
    private var isPreparing = false
    private var isStopping = false

    var isRunning: Bool { run != nil }

    init(clock: any MotionClock) {
        self.clock = clock
    }

    /// Captures each affected target's pose and supplies its animated channels before reading the clock.
    /// Preflight failures throw. Timelines with no affected channels finish without reading the clock.
    /// Frames are delivered as a batch. Report a loss discovered while applying via `targetLost()`.
    /// The initial frame and completion for a timeline with no effects are delivered synchronously.
    func play(
        _ timeline: Timeline<ID>,
        repeating: MotionRepeat = .once,
        captureBaseline: @MainActor (ID, Set<MotionChannel>) throws -> MotionPose?,
        isTargetAvailable: @escaping @MainActor (ID) -> Bool,
        applyFrame: @escaping @MainActor ([ID: MotionFrame]) -> Void,
        completion: @escaping @MainActor (MotionOutcome) -> Void
    ) throws {
        guard run == nil, !isPreparing, !isStopping else { throw MotionError.busy }

        let nextRun: Run?
        do {
            isPreparing = true
            defer { isPreparing = false }

            let schedule = try MotionSchedule(timeline)
            let totalDuration = try repeating.totalDuration(for: schedule.duration)
            if schedule.targetIDs.isEmpty {
                nextRun = nil
            } else {
                let sampler = try schedule.resolve { try captureBaseline($0, $1) }
                if let unavailable = schedule.targetIDs.first(where: { !isTargetAvailable($0) }) {
                    throw MotionError.missingTarget(id: String(describing: unavailable))
                }
                let start = clock.now
                guard start.isFinite else { throw MotionError.invalidClockTime }
                nextRun = Run(
                    start: start,
                    duration: schedule.duration,
                    totalDuration: totalDuration,
                    targetIDs: schedule.targetIDs,
                    sampler: sampler,
                    isTargetAvailable: isTargetAvailable,
                    applyFrame: applyFrame,
                    completion: completion
                )
            }
        }

        guard let nextRun else {
            completion(.finished)
            return
        }

        run = nextRun
        nextRun.applyFrame(nextRun.sampler.frame(at: 0))
        guard run === nextRun else { return }

        nextRun.clockStarted = true
        clock.start { [weak self, weak nextRun] time in
            guard let nextRun else { return }
            self?.tick(time, run: nextRun)
        }
    }

    func cancel() {
        if let run { finish(run, outcome: .cancelled) }
    }

    func targetLost() {
        if let run { finish(run, outcome: .targetLost) }
    }

    private func tick(_ time: Double, run: Run) {
        guard self.run === run, !run.isTicking, time.isFinite else { return }
        run.isTicking = true
        defer { run.isTicking = false }

        for id in run.targetIDs {
            let available = run.isTargetAvailable(id)
            guard self.run === run else { return }
            if !available {
                finish(run, outcome: .targetLost)
                return
            }
        }

        let elapsed = min(Double.greatestFiniteMagnitude, max(run.lastElapsed, time - run.start))
        run.lastElapsed = elapsed
        let finished = run.totalDuration.map { elapsed >= $0 } ?? false
        let local = finished ? run.duration : motionTimeWithinIteration(elapsed, duration: run.duration)
        run.applyFrame(run.sampler.frame(at: local))
        if finished { finish(run, outcome: .finished) }
    }

    private func finish(_ run: Run, outcome: MotionOutcome) {
        guard self.run === run else { return }
        self.run = nil
        if run.clockStarted {
            isStopping = true
            clock.stop()
            isStopping = false
        }
        run.completion(outcome)
    }

    private final class Run {
        let start: Double
        let duration: Double
        let totalDuration: Double?
        let targetIDs: [ID]
        let sampler: MotionSampler<ID>
        let isTargetAvailable: @MainActor (ID) -> Bool
        let applyFrame: @MainActor ([ID: MotionFrame]) -> Void
        let completion: @MainActor (MotionOutcome) -> Void
        var lastElapsed = 0.0
        var clockStarted = false
        var isTicking = false

        init(
            start: Double,
            duration: Double,
            totalDuration: Double?,
            targetIDs: [ID],
            sampler: MotionSampler<ID>,
            isTargetAvailable: @escaping @MainActor (ID) -> Bool,
            applyFrame: @escaping @MainActor ([ID: MotionFrame]) -> Void,
            completion: @escaping @MainActor (MotionOutcome) -> Void
        ) {
            self.start = start
            self.duration = duration
            self.totalDuration = totalDuration
            self.targetIDs = targetIDs
            self.sampler = sampler
            self.isTargetAvailable = isTargetAvailable
            self.applyFrame = applyFrame
            self.completion = completion
        }
    }
}
