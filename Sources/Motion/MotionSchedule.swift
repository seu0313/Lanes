public extension Timeline {
    /// Validates the timeline and returns the duration of one iteration, in seconds.
    func duration() throws -> Double {
        try MotionSchedule(self).duration
    }
}

struct MotionSchedule<ID: Hashable> {
    let duration: Double
    let targetIDs: [ID]
    private let segments: [ID: [MotionChannel: [Segment]]]

    init(_ timeline: Timeline<ID>) throws {
        var builder = Builder()
        duration = try builder.append(timeline, start: 0)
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
                let spans = segments.map { $0.resolve(from: &previous, channel: channel) }
                return MotionSampler<ID>.Track(channel: channel, baseline: baseline[channel], spans: spans)
            }
            targets.append(MotionSampler<ID>.Target(id: id, baseline: baseline, tracks: tracks))
        }
        return MotionSampler(targets: targets)
    }

    private struct Segment {
        let start: Double
        let end: Double
        let content: Content

        enum Content {
            case effect(duration: Double, easing: MotionEasing, from: MotionValue?, to: MotionValue?)
            case repeated(duration: Double, segments: [Segment])
        }

        func resolve(from previous: inout MotionValue, channel: MotionChannel) -> MotionSampler<ID>.Span {
            let content: MotionSampler<ID>.Span.Content
            switch self.content {
            case .effect(let duration, let easing, let from, let to):
                content = .effect(duration: duration, easing: easing, from: from ?? previous)
                previous = to ?? previous
            case .repeated(let duration, let segments):
                let baseline = previous
                let spans = segments.map { $0.resolve(from: &previous, channel: channel) }
                let track = MotionSampler<ID>.Track(channel: channel, baseline: baseline, spans: spans)
                content = .repeated(duration: duration, track: track)
            }
            return MotionSampler<ID>.Span(start: start, end: end, to: previous, content: content)
        }
    }

    private struct Builder {
        var targetIDs: [ID] = []
        var segments: [ID: [MotionChannel: [Segment]]] = [:]

        mutating func appendSerial(_ nodes: [Timeline<ID>], start: Double) throws -> Double {
            var end = start
            for node in nodes {
                end = try append(node, start: end)
            }
            return end
        }

        mutating func append(_ node: Timeline<ID>, start: Double) throws -> Double {
            switch node.content {
            case .track(let track):
                return try append(track, start: start)
            case .group(let playback, let children):
                switch playback {
                case .serial:
                    return try appendSerial(children, start: start)
                case .parallel:
                    return try appendStagger(children, start: start, delay: 0)
                case .stagger(let delay):
                    guard delay.isFinite, delay >= 0 else { throw MotionError.invalidStaggerDelay(delay) }
                    return try appendStagger(children, start: start, delay: delay)
                }
            }
        }

        mutating func append(_ track: Track<ID>, start: Double) throws -> Double {
            guard track.playCount > 0 else { throw MotionError.invalidRepeatCount(track.playCount) }
            if track.playCount == 1 { return try appendMotions(track, start: start) }

            // Keep a single local cycle, so a long track repeat takes no additional storage.
            var cycle = Builder()
            let duration = try cycle.appendMotions(track, start: 0)
            if duration == 0 { return start }
            let end = start + duration * Double(track.playCount)
            let lastStart = start + duration * Double(track.playCount - 1)
            guard end.isFinite, start + duration > start, lastStart < end else { throw MotionError.timingOverflow }

            if let channels = try cycle.sortedSegments()[track.target] {
                if segments[track.target] == nil { targetIDs.append(track.target) }
                for (channel, spans) in channels {
                    let segment = Segment(start: start, end: end, content: .repeated(duration: duration, segments: spans))
                    segments[track.target, default: [:]][channel, default: []].append(segment)
                }
            }
            return end
        }

        mutating func appendMotions(_ track: Track<ID>, start: Double) throws -> Double {
            var end = start
            for motion in track.motions {
                end = try append(motion, id: track.target, start: end)
            }
            return end
        }

        mutating func appendStagger(_ nodes: [Timeline<ID>], start: Double, delay: Double) throws -> Double {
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

        mutating func append(_ step: Motion, id: ID, start: Double) throws -> Double {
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
                let segment = Segment(
                    start: start, end: end,
                    content: .effect(duration: step.duration, easing: step.easing, from: effect.from, to: effect.to)
                )
                for channel in effect.channels {
                    if effect.from?.isValid(for: channel) == false {
                        throw MotionError.invalidEffectValue(id: String(describing: id), channel: channel.rawValue, endpoint: "from")
                    }
                    guard effect.to?.isValid(for: channel) != false else {
                        throw MotionError.invalidEffectValue(id: String(describing: id), channel: channel.rawValue, endpoint: "to")
                    }
                    guard effect.from != nil || effect.to != nil else {
                        throw MotionError.invalidEffectValue(id: String(describing: id), channel: channel.rawValue, endpoint: "from/to")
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
            return spans[lower - 1].value(at: time, channel: channel)
        }
    }

    struct Span {
        let start: Double
        let end: Double
        let to: MotionValue
        let content: Content

        enum Content {
            case effect(duration: Double, easing: MotionEasing, from: MotionValue)
            case repeated(duration: Double, track: Track)
        }

        func value(at time: Double, channel: MotionChannel) -> MotionValue {
            if time >= end { return to }
            switch content {
            case .effect(let duration, let easing, let from):
                let progress = (time - start) / (end - start)
                return from.interpolated(to: to, progress: easing.value(at: progress, duration: duration), channel: channel)
            case .repeated(let duration, let track):
                return track.value(at: motionTimeWithinIteration(time, start: start, duration: duration))
            }
        }
    }
}
