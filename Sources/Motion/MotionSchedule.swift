public extension MotionTimeline {
    /// Validates the timeline and returns the duration of one iteration, in seconds.
    func duration() throws -> Double {
        try MotionSchedule(self).duration
    }
}

struct MotionSchedule<ID: Hashable> {
    let duration: Double
    let targetIDs: [ID]
    private let segments: [ID: [MotionChannel: [Segment]]]

    init(_ timeline: MotionTimeline<ID>) throws {
        var builder = Builder()
        duration = try builder.appendSerial(timeline.nodes, start: 0)
        targetIDs = builder.targetIDs
        segments = try builder.sortedSegments()
    }

    func resolve(captureBaseline: (ID, Set<MotionChannel>) throws -> MotionPose?) throws -> MotionSampler<ID> {
        var targets: [MotionSampler<ID>.Target] = []
        for id in targetIDs {
            let targetSegments = segments[id, default: [:]]
            guard let baseline = try captureBaseline(id, Set(targetSegments.keys)) else {
                throw MotionError.missingTarget(id: String(describing: id))
            }
            let tracks = try MotionChannel.allCases.compactMap { channel -> MotionSampler<ID>.Track? in
                guard let segments = targetSegments[channel] else { return nil }
                var previous = baseline[channel]
                guard previous.isValid(for: channel) else {
                    throw MotionError.invalidBaseline(id: String(describing: id), channel: channel.rawValue)
                }
                let spans = segments.map { segment in
                    let span = MotionSampler<ID>.Span(
                        start: segment.start,
                        end: segment.end,
                        duration: segment.duration,
                        easing: segment.easing,
                        from: segment.from ?? previous,
                        to: segment.to
                    )
                    previous = segment.to
                    return span
                }
                return MotionSampler<ID>.Track(channel: channel, baseline: baseline[channel], spans: spans)
            }
            targets.append(MotionSampler<ID>.Target(id: id, baseline: baseline, tracks: tracks))
        }
        return MotionSampler(targets: targets)
    }

    private struct Segment {
        let start: Double
        let end: Double
        let duration: Double
        let easing: MotionEasing
        let from: MotionValue?
        let to: MotionValue
    }

    private struct Builder {
        var targetIDs: [ID] = []
        var segments: [ID: [MotionChannel: [Segment]]] = [:]

        mutating func appendSerial(_ nodes: [MotionNode<ID>], start: Double) throws -> Double {
            var end = start
            for node in nodes {
                end = try append(node, start: end)
            }
            return end
        }

        mutating func append(_ node: MotionNode<ID>, start: Double) throws -> Double {
            switch node.content {
            case .track(let id, let steps):
                var end = start
                for step in steps {
                    end = try append(step, id: id, start: end)
                }
                return end
            case .serial(let children):
                return try appendSerial(children, start: start)
            case .parallel(let children):
                return try appendStagger(children, start: start, delay: 0)
            case .stagger(let delay, let children):
                guard delay.isFinite, delay >= 0 else { throw MotionError.invalidStaggerDelay(delay) }
                return try appendStagger(children, start: start, delay: delay)
            }
        }

        mutating func appendStagger(_ nodes: [MotionNode<ID>], start: Double, delay: Double) throws -> Double {
            var end = start
            var precedingChildStart = start
            for (index, node) in nodes.enumerated() {
                let offset = Double(index) * delay
                let childStart = start + offset
                guard childStart.isFinite, offset == 0 || childStart > precedingChildStart else {
                    throw MotionError.timingOverflow
                }
                end = max(end, try append(node, start: childStart))
                precedingChildStart = childStart
            }
            return end
        }

        mutating func append(_ step: MotionStep, id: ID, start: Double) throws -> Double {
            guard step.duration.isFinite, step.duration > 0 else {
                throw MotionError.invalidStepDuration(id: String(describing: id), duration: step.duration)
            }
            let end = start + step.duration
            guard end.isFinite, end > start else { throw MotionError.timingOverflow }
            guard step.easing.isValid(duration: step.duration) else {
                throw MotionError.invalidEasing(id: String(describing: id), easing: step.easing)
            }

            if !step.effects.isEmpty && segments[id] == nil { targetIDs.append(id) }
            for effect in step.effects {
                let segment = Segment(start: start, end: end, duration: step.duration, easing: step.easing, from: effect.from, to: effect.to)
                for channel in effect.channels {
                    if effect.from?.isValid(for: channel) == false {
                        throw MotionError.invalidEffectValue(id: String(describing: id), channel: channel.rawValue, endpoint: "from")
                    }
                    guard effect.to.isValid(for: channel) else {
                        throw MotionError.invalidEffectValue(id: String(describing: id), channel: channel.rawValue, endpoint: "to")
                    }
                    segments[id, default: [:]][channel, default: []].append(segment)
                }
            }
            return end
        }

        func sortedSegments() throws -> [ID: [MotionChannel: [Segment]]] {
            var sorted: [ID: [MotionChannel: [Segment]]] = [:]
            for id in targetIDs {
                for channel in MotionChannel.allCases {
                    guard let spans = segments[id]?[channel] else { continue }
                    let spansByTime = spans.sorted { $0.start < $1.start }
                    for (previous, next) in zip(spansByTime, spansByTime.dropFirst()) where previous.end > next.start {
                        throw MotionError.overlap(id: String(describing: id), channel: channel.rawValue, previousEnd: previous.end, nextStart: next.start)
                    }
                    sorted[id, default: [:]][channel] = spansByTime
                }
            }
            return sorted
        }
    }
}

struct MotionSampler<ID: Hashable> {
    let targets: [Target]

    func frame(at time: Double) -> [ID: MotionFrame] {
        Dictionary(uniqueKeysWithValues: targets.map { ($0.id, $0.frame(at: time)) })
    }

    struct Target {
        let id: ID
        let baseline: MotionPose
        let tracks: [Track]
        let channels: Set<MotionChannel>

        init(id: ID, baseline: MotionPose, tracks: [Track]) {
            self.id = id
            self.baseline = baseline
            self.tracks = tracks
            channels = Set(tracks.map(\.channel))
        }

        func frame(at time: Double) -> MotionFrame {
            var pose = baseline
            for track in tracks {
                pose[track.channel] = track.value(at: time)
            }
            return MotionFrame(pose: pose, channels: channels)
        }
    }

    struct Track {
        let channel: MotionChannel
        let baseline: MotionValue
        let spans: [Span]

        func value(at time: Double) -> MotionValue {
            var lower = 0
            var upper = spans.count
            while lower < upper {
                let middle = lower + (upper - lower) / 2
                if spans[middle].start <= time {
                    lower = middle + 1
                } else {
                    upper = middle
                }
            }

            guard lower > 0 else { return baseline }
            let span = spans[lower - 1]
            if time >= span.end { return span.to }
            let progress = (time - span.start) / (span.end - span.start)
            let eased = span.easing.value(at: progress, duration: span.duration)
            return span.from.interpolated(to: span.to, progress: eased, channel: channel)
        }
    }

    struct Span {
        let start: Double
        let end: Double
        let duration: Double
        let easing: MotionEasing
        let from: MotionValue
        let to: MotionValue
    }
}
