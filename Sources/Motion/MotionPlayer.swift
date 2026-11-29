#if os(iOS)
import Foundation
import QuartzCore
import SwiftUI
import UIKit

/// Plays a timeline against UIKit views and mounted SwiftUI targets using the same clock.
@MainActor
public class MotionPlayer<ID: Hashable>: ObservableObject {
    public enum BindingError: Error, Equatable {
        case idAlreadyBound
        case viewAlreadyBound
    }

    private let session: MotionPlaybackSession<ID>
    private var registrations: [ID: [Registration]] = [:]
    private var activeTargets: RunTargets?

    public convenience init() {
        self.init(clock: MotionDisplayLinkClock())
    }

    init(clock: any MotionClock) {
        session = MotionPlaybackSession(clock: clock)
    }

    public var isRunning: Bool { session.isRunning }
    var isPrepared: Bool { session.isPrepared }
    var currentTime: Double { session.currentTime }

    /// Registers a UIKit view weakly. All targets share the same ID namespace at playback.
    public func bind(_ view: UIView, to id: ID) throws {
        var mounted = liveRegistrations(for: id)
        guard !mounted.contains(where: { $0.uiKit != nil }) else { throw BindingError.idAlreadyBound }
        guard !registrations.values.joined().contains(where: { $0.uiKit?.view === view }) else {
            throw BindingError.viewAlreadyBound
        }
        mounted.append(Registration(view: view))
        registrations[id] = mounted
        checkBinding(for: id)
    }

    /// Removes the UIKit registration. SwiftUI views manage their own registration.
    public func unbind(_ id: ID) {
        let remaining = liveRegistrations(for: id).filter { $0.uiKit == nil }
        registrations[id] = remaining.isEmpty ? nil : remaining
        checkBinding(for: id)
    }

    /// Starts playback once each animated ID has exactly one live target.
    /// Missing and ambiguous IDs throw `MotionError.missingTarget`.
    public func play(
        _ timeline: Timeline<ID>,
        repeating: MotionRepeat = .once,
        completion: (@MainActor (MotionOutcome) -> Void)? = nil
    ) throws {
        try configure(timeline, repeating: repeating, prepareOnly: false, completion: completion)
    }

    func prepare(_ timeline: Timeline<ID>, completion: @escaping @MainActor (MotionOutcome) -> Void) throws {
        try configure(timeline, repeating: .once, prepareOnly: true, completion: completion)
    }

    func resume(_ direction: MotionDirection) throws { try session.resume(direction) }
    func pause() { session.pause() }
    func seek(_ seconds: Double) throws { try session.seek(seconds) }

    func bindIfNeeded(_ view: UIView, to id: ID) throws {
        if liveRegistrations(for: id).contains(where: { $0.uiKit?.view === view }) { return }
        try bind(view, to: id)
    }

    private func configure(
        _ timeline: Timeline<ID>,
        repeating: MotionRepeat,
        prepareOnly: Bool,
        completion: (@MainActor (MotionOutcome) -> Void)?
    ) throws {
        let targets = RunTargets()
        try session.play(
            timeline,
            repeating: repeating,
            prepareOnly: prepareOnly,
            captureBaseline: { id, channels in
                guard let registration = uniqueRegistration(for: id), let target = registration.resolve() else {
                    return nil
                }
                let pose: MotionPose
                switch target {
                case .uiKit(let binding, let view):
                    pose = try binding.baseline(for: view, id: String(describing: id), channels: channels)
                case .swiftUI(let target):
                    pose = target.pose
                }
                targets.bindings[id] = registration
                return pose
            },
            isTargetAvailable: { [weak self] id in
                self?.resolve(id, in: targets) != nil
            },
            applyFrame: { [weak self] frames in
                self?.apply(frames, to: targets)
            },
            completion: { [weak self] outcome in
                if self?.activeTargets === targets, !prepareOnly || outcome != .finished {
                    self?.activeTargets = nil
                }
                completion?(outcome)
            }
        )
    }

    /// Stops playback and leaves the last sampled pose in place.
    public func cancel() {
        session.cancel()
        if !session.isPrepared { activeTargets = nil }
    }

    func register(_ target: SwiftUIMotionTargetState<ID>, for id: ID, token: UUID) {
        var mounted = liveRegistrations(for: id)
        mounted.append(Registration(target: target, token: token))
        registrations[id] = mounted
    }

    func unregister(_ id: ID, token: UUID) {
        let remaining = liveRegistrations(for: id).filter { $0.swiftUIToken != token }
        registrations[id] = remaining.isEmpty ? nil : remaining
    }

    func checkBinding(for id: ID) {
        if let captured = activeTargets?.bindings[id], uniqueRegistration(for: id) !== captured {
            session.targetLost()
            if !session.isPrepared { activeTargets = nil }
        }
    }

    private func liveRegistrations(for id: ID) -> [Registration] {
        guard let mounted = registrations[id] else { return [] }
        if mounted.allSatisfy(\.isLive) { return mounted }
        let live = mounted.filter(\.isLive)
        registrations[id] = live.isEmpty ? nil : live
        return live
    }

    private func uniqueRegistration(for id: ID) -> Registration? {
        let mounted = liveRegistrations(for: id)
        return mounted.count == 1 ? mounted.first : nil
    }

    private func resolve(_ id: ID, in targets: RunTargets) -> ResolvedTarget? {
        guard let captured = targets.bindings[id], uniqueRegistration(for: id) === captured else { return nil }
        return captured.resolve()
    }

    private func apply(_ frames: [ID: MotionFrame], to targets: RunTargets) {
        var resolved: [(ResolvedTarget, MotionFrame)] = []
        resolved.reserveCapacity(frames.count)
        for (id, frame) in frames {
            guard let target = resolve(id, in: targets) else {
                session.targetLost()
                return
            }
            resolved.append((target, frame))
        }

        activeTargets = targets
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        withMotionSampleTransaction {
            for (target, frame) in resolved {
                // Publishing a SwiftUI sample can synchronously cancel or replace this run.
                guard activeTargets === targets else { return }
                switch target {
                case .uiKit(let binding, let view): binding.apply(frame, to: view)
                case .swiftUI(let state): state.apply(frame)
                }
            }
        }
    }

    private enum ResolvedTarget {
        case uiKit(UIKitMotionTarget, UIView)
        case swiftUI(SwiftUIMotionTargetState<ID>)
    }

    @MainActor
    private final class RunTargets {
        var bindings: [ID: Registration] = [:]
    }

    @MainActor
    private final class Registration {
        let uiKit: UIKitMotionTarget?
        let swiftUIToken: UUID?
        weak var swiftUI: SwiftUIMotionTargetState<ID>?

        init(view: UIView) {
            uiKit = UIKitMotionTarget(view: view)
            swiftUIToken = nil
        }

        init(target: SwiftUIMotionTargetState<ID>, token: UUID) {
            uiKit = nil
            swiftUIToken = token
            swiftUI = target
        }

        var isLive: Bool { uiKit?.view != nil || swiftUI != nil }

        func resolve() -> ResolvedTarget? {
            if let uiKit, let view = uiKit.view { return .uiKit(uiKit, view) }
            if let swiftUI { return .swiftUI(swiftUI) }
            return nil
        }
    }
}

public extension MotionPlayer where ID == String {
    /// Plays a portable document using the system Reduce Motion setting unless overridden.
    func play(
        _ document: MotionDocument,
        reduceMotion: Bool? = nil,
        repeating: MotionRepeat = .once,
        completion: (@MainActor (MotionOutcome) -> Void)? = nil
    ) throws {
        try play(
            document.timeline(reduceMotion: reduceMotion ?? UIAccessibility.isReduceMotionEnabled),
            repeating: repeating,
            completion: completion
        )
    }
}

public extension Timeline {
    /// Plays this timeline on a player whose targets are already registered.
    @MainActor
    func play(
        on player: MotionPlayer<ID>,
        repeating: MotionRepeat = .once,
        completion: (@MainActor (MotionOutcome) -> Void)? = nil
    ) throws {
        try player.play(self, repeating: repeating, completion: completion)
    }
}
#endif
