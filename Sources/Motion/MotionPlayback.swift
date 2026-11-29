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

enum MotionDirection: Equatable {
    case forward
    case backward
}

@MainActor
final class MotionPlaybackSession<ID: Hashable> {
    private let clock: any MotionClock
    private var run: Run?
    private var isPreparing = false
    private var isStopping = false

    var isRunning: Bool { run?.flight != nil }
    var isPrepared: Bool { run != nil }
    var currentTime: Double { run?.position ?? 0 }

    init(clock: any MotionClock) {
        self.clock = clock
    }

    /// Prepares the targets and their baselines. Direct playback can schedule its first frame later.
    func play(
        _ timeline: Timeline<ID>,
        repeating: MotionRepeat = .once,
        prepareOnly: Bool = false,
        captureBaseline: @MainActor (ID, Set<MotionChannel>) throws -> MotionPose?,
        isTargetAvailable: @escaping @MainActor (ID) -> Bool,
        applyFrame: @escaping @MainActor ([ID: MotionFrame]) -> Void,
        completion: @escaping @MainActor (MotionOutcome) -> Void
    ) throws {
        guard run == nil, !isPreparing, !isStopping else { throw MotionError.busy }

        let nextRun: Run?
        let time: Double?
        do {
            isPreparing = true
            defer { isPreparing = false }

            let schedule = try MotionSchedule(timeline)
            let totalDuration = try repeating.totalDuration(for: schedule.duration)
            if schedule.targetIDs.isEmpty {
                nextRun = nil
                time = nil
            } else {
                let sampler = try schedule.resolve { try captureBaseline($0, $1) }
                if let unavailable = schedule.targetIDs.first(where: { !isTargetAvailable($0) }) {
                    throw MotionError.missingTarget(id: String(describing: unavailable))
                }
                time = try prepareOnly ? nil : clockTime()
                nextRun = Run(
                    duration: schedule.duration,
                    totalDuration: totalDuration,
                    retainsPosition: prepareOnly,
                    targetIDs: schedule.targetIDs,
                    sampler: sampler,
                    isTargetAvailable: isTargetAvailable,
                    applyFrame: applyFrame,
                    completion: completion
                )
            }
        }

        guard let nextRun else {
            if !prepareOnly { completion(.finished) }
            return
        }

        run = nextRun
        if let time { begin(nextRun, direction: .forward, time: time) }
    }

    func resume(_ direction: MotionDirection) throws {
        guard !isPreparing, !isStopping else { throw MotionError.busy }
        guard let run, run.retainsPosition, run.flight?.direction != direction else { return }
        let flight = run.flight
        let time = try clockTime()
        guard self.run === run, run.flight === flight else { return }

        switch direction {
        case .forward:
            if run.position == run.duration { run.position = 0 }
        case .backward:
            if run.position == 0 { run.position = run.duration }
        }
        begin(run, direction: direction, time: time)
    }

    /// Freezes the last applied frame and keeps the run's captured baselines.
    func pause() {
        if let run, run.retainsPosition { stopClock(for: run) }
    }

    func seek(_ seconds: Double) throws {
        guard seconds.isFinite else { throw MotionError.invalidSeekTime }
        guard !isPreparing, !isStopping else { throw MotionError.busy }
        guard let run, run.retainsPosition else { return }
        let position = min(run.duration, max(0, seconds))
        if let flight = run.flight {
            let time = try clockTime()
            guard self.run === run, run.flight === flight else { return }
            run.position = position
            begin(run, direction: flight.direction, time: time)
        } else if targetsAreAvailable(for: run) {
            run.position = position
            run.applyFrame(run.sampler.frame(at: position))
        }
    }

    func cancel() {
        if let run { finish(run, outcome: .cancelled) }
    }

    func targetLost() {
        if let run { finish(run, outcome: .targetLost) }
    }

    private func clockTime() throws -> Double {
        let time = clock.now
        guard time.isFinite else { throw MotionError.invalidClockTime }
        return time
    }

    private func begin(_ run: Run, direction: MotionDirection, time: Double) {
        stopClock(for: run)
        let flight = Flight(direction: direction, start: time, position: run.position)
        run.flight = flight
        run.hasStarted = true
        if run.retainsPosition && !targetsAreAvailable(for: run) { return }
        guard self.run === run, run.flight === flight else { return }
        run.applyFrame(run.sampler.frame(at: run.position))
        guard self.run === run, run.flight === flight else { return }

        flight.clockStarted = true
        clock.start { [weak self, weak run, weak flight] time in
            guard let run, let flight else { return }
            self?.tick(time, run: run, flight: flight)
        }
    }

    private func targetsAreAvailable(for run: Run) -> Bool {
        for id in run.targetIDs {
            let available = run.isTargetAvailable(id)
            guard self.run === run else { return false }
            if !available {
                finish(run, outcome: .targetLost)
                return false
            }
        }
        return true
    }

    private func tick(_ time: Double, run: Run, flight: Flight) {
        guard self.run === run, run.flight === flight, !flight.isTicking, time.isFinite else { return }
        flight.isTicking = true
        defer { flight.isTicking = false }
        guard targetsAreAvailable(for: run), run.flight === flight else { return }

        let elapsed = min(Double.greatestFiniteMagnitude, max(flight.lastElapsed, time - flight.start))
        flight.lastElapsed = elapsed
        let finished: Bool
        switch flight.direction {
        case .forward:
            let position = min(Double.greatestFiniteMagnitude, flight.position + elapsed)
            finished = run.totalDuration.map { position >= $0 } ?? false
            run.position = min(run.totalDuration ?? position, position)
        case .backward:
            run.position = max(0, flight.position - elapsed)
            finished = run.position == 0
        }
        let local = run.retainsPosition ? run.position
            : finished ? run.duration : motionTimeWithinIteration(run.position, duration: run.duration)
        run.applyFrame(run.sampler.frame(at: local))
        if finished, run.flight === flight { finish(run, outcome: .finished) }
    }

    private func stopClock(for run: Run) {
        let flight = run.flight
        run.flight = nil
        if flight?.clockStarted == true {
            isStopping = true
            clock.stop()
            isStopping = false
        }
    }

    private func finish(_ run: Run, outcome: MotionOutcome) {
        guard self.run === run else { return }
        if !run.retainsPosition || outcome != .finished { self.run = nil }
        stopClock(for: run)
        guard run.hasStarted else { return }
        run.hasStarted = false
        run.completion(outcome)
    }

    private final class Flight {
        let direction: MotionDirection
        let start: Double
        let position: Double
        var lastElapsed = 0.0
        var clockStarted = false
        var isTicking = false

        init(direction: MotionDirection, start: Double, position: Double) {
            self.direction = direction
            self.start = start
            self.position = position
        }
    }

    private final class Run {
        let duration: Double
        let totalDuration: Double?
        let retainsPosition: Bool
        let targetIDs: [ID]
        let sampler: MotionSampler<ID>
        let isTargetAvailable: @MainActor (ID) -> Bool
        let applyFrame: @MainActor ([ID: MotionFrame]) -> Void
        let completion: @MainActor (MotionOutcome) -> Void
        var position = 0.0
        var flight: Flight?
        var hasStarted = false

        init(
            duration: Double,
            totalDuration: Double?,
            retainsPosition: Bool,
            targetIDs: [ID],
            sampler: MotionSampler<ID>,
            isTargetAvailable: @escaping @MainActor (ID) -> Bool,
            applyFrame: @escaping @MainActor ([ID: MotionFrame]) -> Void,
            completion: @escaping @MainActor (MotionOutcome) -> Void
        ) {
            self.duration = duration
            self.totalDuration = totalDuration
            self.retainsPosition = retainsPosition
            self.targetIDs = targetIDs
            self.sampler = sampler
            self.isTargetAvailable = isTargetAvailable
            self.applyFrame = applyFrame
            self.completion = completion
        }
    }
}
