#if os(iOS)
import SwiftUI
import UIKit

public extension Timeline {
    /// A view of the same playback position that plays toward the start.
    var backward: Self {
        var timeline = self
        timeline.direction = .backward
        return timeline
    }

    /// A view of the same playback position that plays toward the end.
    var forward: Self {
        var timeline = self
        timeline.direction = .forward
        return timeline
    }

    @MainActor var isPlaying: Bool { playbackState.player.isRunning }
    @MainActor var currentTime: Double { playbackState.player.currentTime }

    /// Connects a UIKit view to a track's ID.
    @MainActor @discardableResult
    func bind(_ view: UIView, to id: ID) throws -> Self {
        try playbackState.player.bind(view, to: id)
        return self
    }

    @MainActor
    func unbind(_ id: ID) {
        playbackState.player.unbind(id)
    }

    /// Starts or resumes playback in this value's direction.
    @MainActor
    func play(completion: (@MainActor (MotionOutcome) -> Void)? = nil) throws {
        try playbackState.play(self, direction: direction, completion: completion)
    }

    @MainActor
    func pause() { playbackState.pause() }

    /// Applies the frame at `seconds`, clamped to the timeline's duration.
    @MainActor
    func seek(_ seconds: Double) throws { try playbackState.seek(seconds, in: self) }

    @MainActor
    func cancel() { playbackState.player.cancel() }

    @MainActor
    fileprivate func bindNativeTargets(to player: MotionPlayer<ID>) throws {
        switch content {
        case .track(let track):
            if let view = track.nativeTarget?.view { try player.bindIfNeeded(view, to: track.target) }
        case .group(_, let children):
            for child in children { try child.bindNativeTargets(to: player) }
        }
    }
}

public extension Track {
    var backward: Self {
        var track = self
        track.direction = .backward
        return track
    }

    var forward: Self {
        var track = self
        track.direction = .forward
        return track
    }

    @MainActor var isPlaying: Bool { playbackState.player.isRunning }
    @MainActor var currentTime: Double { playbackState.player.currentTime }

    @MainActor @discardableResult
    func bind(_ view: UIView) throws -> Self {
        try playbackState.player.bind(view, to: target)
        return self
    }

    @MainActor
    func unbind() { playbackState.player.unbind(target) }

    @MainActor
    func play(completion: (@MainActor (MotionOutcome) -> Void)? = nil) throws {
        try playbackState.play(Timeline(content: .track(self)), direction: direction, completion: completion)
    }

    @MainActor
    func pause() { playbackState.pause() }

    @MainActor
    func seek(_ seconds: Double) throws { try playbackState.seek(seconds, in: Timeline(content: .track(self))) }

    @MainActor
    func cancel() { playbackState.player.cancel() }
}

public extension Track where ID == ObjectIdentifier {
    /// Targets a UIKit view directly. The view is held weakly and can be used in a parent timeline.
    @MainActor
    init(view: UIView, playCount: Int = 1, @MotionBuilder _ content: () -> [Motion]) {
        self.init(target: ObjectIdentifier(view), playCount: playCount, content)
        nativeTarget = WeakMotionView(view)
    }
}

public extension View {
    /// Registers a SwiftUI target with a timeline while the view is mounted.
    @MainActor
    func motionTarget<ID: Hashable>(_ id: ID, timeline: Timeline<ID>) -> some View {
        motionTarget(id, player: timeline.playbackState.player)
    }

    /// Registers a SwiftUI view as a standalone track's target.
    @MainActor
    func motionTarget<ID: Hashable>(_ track: Track<ID>) -> some View {
        motionTarget(track.target, player: track.playbackState.player)
    }
}

@MainActor
final class WeakMotionView {
    weak var view: UIView?

    init(_ view: UIView) { self.view = view }
}

@MainActor
final class TimelinePlaybackState<ID: Hashable> {
    private var cachedPlayer: MotionPlayer<ID>?
    private var clock: (any MotionClock)?
    private var retainedWhilePlaying: TimelinePlaybackState?
    private var onComplete: (@MainActor (MotionOutcome) -> Void)?

    nonisolated init() {}
    init(clock: any MotionClock) { self.clock = clock }

    var player: MotionPlayer<ID> {
        if let cachedPlayer { return cachedPlayer }
        let player: MotionPlayer<ID>
        if let clock {
            player = MotionPlayer(clock: clock)
        } else {
            player = MotionPlayer()
        }
        cachedPlayer = player
        return player
    }

    func play(
        _ timeline: Timeline<ID>, direction: MotionDirection, completion: (@MainActor (MotionOutcome) -> Void)?
    ) throws {
        try prepare(timeline)
        guard player.isPrepared else {
            completion?(.finished)
            return
        }
        if let completion { onComplete = completion }
        // Keep a one-shot value such as Track(view: ...).play() alive until it stops.
        retainedWhilePlaying = self
        do {
            try player.resume(direction)
        } catch {
            if !player.isRunning {
                retainedWhilePlaying = nil
                onComplete = nil
            }
            throw error
        }
    }

    func pause() {
        player.pause()
        retainedWhilePlaying = nil
    }

    func seek(_ seconds: Double, in timeline: Timeline<ID>) throws {
        guard seconds.isFinite else { throw MotionError.invalidSeekTime }
        try prepare(timeline)
        try player.seek(seconds)
    }

    private func prepare(_ timeline: Timeline<ID>) throws {
        guard !player.isPrepared else { return }
        try timeline.bindNativeTargets(to: player)
        try player.prepare(timeline) { [weak self] outcome in
            guard let self else { return }
            let completion = onComplete
            onComplete = nil
            retainedWhilePlaying = nil
            completion?(outcome)
        }
    }
}
#endif
