#if os(iOS)
import Foundation
import SwiftUI

/// Plays Motion timelines against mounted SwiftUI views registered with `motionTarget`.
@MainActor
public final class SwiftUIMotionPlayer<ID: Hashable>: ObservableObject {
    private struct Registration {
        let token: UUID
        weak var target: SwiftUIMotionTargetState<ID>?
    }

    private let session: MotionPlaybackSession<ID>
    private var registrations: [ID: [Registration]] = [:]
    private var activeBindings: [ID: UUID] = [:]

    public convenience init() {
        self.init(clock: MotionDisplayLinkClock())
    }

    init(clock: any MotionClock) {
        session = MotionPlaybackSession(clock: clock)
    }

    /// Starts playback. Every effect-bearing ID must have exactly one mounted target.
    /// Missing or duplicate targets throw `MotionError.missingTarget`.
    public func play(
        _ timeline: MotionTimeline<ID>,
        repeating: MotionRepeat = .once,
        completion: (@MainActor (MotionOutcome) -> Void)? = nil
    ) throws {
        var bindings: [ID: UUID] = [:]
        try session.play(
            timeline,
            repeating: repeating,
            captureBaseline: { id, _ in
                guard let registration = uniqueRegistration(for: id), let target = registration.target else {
                    return nil
                }
                bindings[id] = registration.token
                return target.pose
            },
            isTargetAvailable: { [weak self] id in
                guard let token = bindings[id] else { return false }
                return self?.uniqueRegistration(for: id)?.token == token
            },
            applyFrame: { [weak self] frame in
                self?.apply(frame, bindings: bindings)
            },
            completion: { [weak self] outcome in
                self?.activeBindings.removeAll()
                completion?(outcome)
            }
        )
    }

    /// Cancels the current run and leaves the last sampled pose on each mounted target.
    public func cancel() {
        session.cancel()
    }

    fileprivate func register(_ target: SwiftUIMotionTargetState<ID>, for id: ID, token: UUID) {
        var mounted = liveRegistrations(for: id)
        mounted.append(Registration(token: token, target: target))
        registrations[id] = mounted
    }

    fileprivate func unregister(_ id: ID, token: UUID) {
        let remaining = liveRegistrations(for: id).filter { $0.token != token }
        registrations[id] = remaining.isEmpty ? nil : remaining
    }

    fileprivate func checkBinding(for id: ID) {
        if let token = activeBindings[id], uniqueRegistration(for: id)?.token != token {
            session.targetLost()
        }
    }

    private func liveRegistrations(for id: ID) -> [Registration] {
        guard let mounted = registrations[id] else { return [] }
        if mounted.allSatisfy({ $0.target != nil }) { return mounted }
        let live = mounted.filter { $0.target != nil }
        registrations[id] = live.isEmpty ? nil : live
        return live
    }

    private func uniqueRegistration(for id: ID) -> Registration? {
        let mounted = liveRegistrations(for: id)
        return mounted.count == 1 ? mounted.first : nil
    }

    private func apply(_ frame: [ID: MotionFrame], bindings: [ID: UUID]) {
        var targets: [(SwiftUIMotionTargetState<ID>, MotionFrame)] = []
        targets.reserveCapacity(frame.count)
        for (id, sample) in frame {
            guard let token = bindings[id], let registration = uniqueRegistration(for: id),
                  registration.token == token, let target = registration.target else {
                session.targetLost()
                return
            }
            targets.append((target, sample))
        }

        activeBindings = bindings
        withMotionSampleTransaction {
            for (target, sample) in targets {
                target.apply(sample)
            }
        }
    }
}

public extension View {
    /// Registers this view as a target while it is mounted.
    @MainActor
    func motionTarget<ID: Hashable>(_ id: ID, player: SwiftUIMotionPlayer<ID>) -> some View {
        modifier(SwiftUIMotionTargetModifier(id: id, player: player))
    }
}

@MainActor
final class SwiftUIMotionTargetState<ID: Hashable>: ObservableObject {
    @Published private(set) var pose = MotionPose()

    private weak var player: SwiftUIMotionPlayer<ID>?
    private var binding: (id: ID, token: UUID)?

    func appear(id: ID, player: SwiftUIMotionPlayer<ID>) {
        if binding == nil, pose != MotionPose() {
            withMotionSampleTransaction { pose = MotionPose() }
        }
        bind(id: id, player: player)
    }

    func update(id: ID, player: SwiftUIMotionPlayer<ID>) {
        guard binding != nil else { return }
        bind(id: id, player: player)
    }

    func disappear() {
        guard let binding else { return }
        let player = self.player
        self.binding = nil
        self.player = nil
        player?.unregister(binding.id, token: binding.token)
        player?.checkBinding(for: binding.id)
    }

    fileprivate func apply(_ frame: MotionFrame) {
        var sampled = pose
        sampled.apply(frame)
        if sampled != pose { pose = sampled }
    }

    private func bind(id: ID, player: SwiftUIMotionPlayer<ID>) {
        if self.player === player, binding?.id == id { return }

        let previousBinding = binding
        let previousPlayer = self.player
        let token = UUID()
        binding = (id, token)
        self.player = player

        if let previousBinding {
            previousPlayer?.unregister(previousBinding.id, token: previousBinding.token)
        }
        player.register(self, for: id, token: token)

        // Publish target loss after both registries reflect the move. Completion can play again.
        if let previousBinding { previousPlayer?.checkBinding(for: previousBinding.id) }
        player.checkBinding(for: id)
    }
}

@MainActor
private func withMotionSampleTransaction(_ update: () -> Void) {
    var transaction = Transaction(animation: nil)
    transaction.disablesAnimations = true
    withTransaction(transaction, update)
}

@MainActor
private struct SwiftUIMotionTargetModifier<ID: Hashable>: ViewModifier {
    private struct TargetKey: Equatable {
        let id: ID
        let player: ObjectIdentifier
    }

    let id: ID
    let player: SwiftUIMotionPlayer<ID>
    @StateObject private var target: SwiftUIMotionTargetState<ID>

    init(id: ID, player: SwiftUIMotionPlayer<ID>) {
        self.id = id
        self.player = player
        _target = StateObject(wrappedValue: SwiftUIMotionTargetState<ID>())
    }

    func body(content: Content) -> some View {
        let pose = target.pose
        let effect = SwiftUIMotionGeometryEffect(pose: pose)
        return content
            .background(Color(cgColor: pose.backgroundColor.cgColor))
            .compositingGroup()
            .mask {
                GeometryReader { geometry in
                    Color.white.opacity(effect.projection(for: geometry.size).isVisible ? 1 : 0)
                }
            }
            .modifier(effect)
            .opacity(pose.opacity)
            .onAppear { target.appear(id: id, player: player) }
            .onChange(of: TargetKey(id: id, player: ObjectIdentifier(player))) { _ in
                target.update(id: id, player: player)
            }
            .onDisappear { target.disappear() }
    }
}

struct SwiftUIMotionGeometryEffect: GeometryEffect {
    let pose: MotionPose

    nonisolated func projection(for size: CGSize) -> MotionProjection {
        MotionGeometry.projection(
            for: pose, width: Double(size.width), height: Double(size.height), pivotX: 0, pivotY: 0
        )
    }

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        let projection = projection(for: size)
        return projection.isVisible ? ProjectionTransform(projection.matrix.caTransform3D) : ProjectionTransform()
    }
}
#endif
