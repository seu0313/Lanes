#if os(iOS)
import Foundation
import SwiftUI

/// The SwiftUI player name retained for source compatibility.
@MainActor
public final class SwiftUIMotionPlayer<ID: Hashable>: MotionPlayer<ID> {}

public extension View {
    /// Registers this view with the legacy SwiftUI player while it is mounted.
    @MainActor
    func motionTarget<ID: Hashable>(_ id: ID, player: SwiftUIMotionPlayer<ID>) -> some View {
        motionTarget(id, player: player as MotionPlayer<ID>)
    }

    /// Registers this view as a target while it is mounted.
    @MainActor
    func motionTarget<ID: Hashable>(_ id: ID, player: MotionPlayer<ID>) -> some View {
        modifier(SwiftUIMotionTargetModifier(id: id, player: player))
    }
}

@MainActor
final class SwiftUIMotionTargetState<ID: Hashable>: ObservableObject {
    @Published private(set) var pose = MotionPose()

    private weak var player: MotionPlayer<ID>?
    private var binding: (id: ID, token: UUID)?

    func appear(id: ID, player: MotionPlayer<ID>) {
        if binding == nil, pose != MotionPose() {
            withMotionSampleTransaction { pose = MotionPose() }
        }
        bind(id: id, player: player)
    }

    func update(id: ID, player: MotionPlayer<ID>) {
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

    func apply(_ frame: MotionFrame) {
        var sampled = pose
        sampled.apply(frame)
        if sampled != pose { pose = sampled }
    }

    private func bind(id: ID, player: MotionPlayer<ID>) {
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
func withMotionSampleTransaction(_ update: () -> Void) {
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
    let player: MotionPlayer<ID>
    @StateObject private var target: SwiftUIMotionTargetState<ID>

    init(id: ID, player: MotionPlayer<ID>) {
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
