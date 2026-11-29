#if os(iOS)
import QuartzCore
import UIKit

/// Plays a Motion timeline on weakly registered UIKit views.
@MainActor
public final class UIKitMotionPlayer<ID: Hashable> {
    public enum BindingError: Error, Equatable {
        case idAlreadyBound
        case viewAlreadyBound
    }

    private let session: MotionPlaybackSession<ID>
    private var bindings: [ID: Binding] = [:]
    private var activeTargets: RunTargets?

    public convenience init() {
        self.init(clock: MotionDisplayLinkClock())
    }

    init(clock: any MotionClock) {
        session = MotionPlaybackSession(clock: clock)
    }

    /// Registers a view weakly. Unbind a live registration before reusing its ID or view.
    public func bind(_ view: UIView, to id: ID) throws {
        guard bindings[id]?.view == nil else { throw BindingError.idAlreadyBound }
        guard !bindings.values.contains(where: { $0.view === view }) else { throw BindingError.viewAlreadyBound }
        bindings[id] = Binding(view: view)
    }

    /// Removes the registration and ends playback if the current run uses it.
    public func unbind(_ id: ID) {
        if let binding = bindings.removeValue(forKey: id), activeTargets?.bindings[id] === binding {
            session.targetLost()
        }
    }

    public func play(
        _ timeline: MotionTimeline<ID>,
        repeating: MotionRepeat = .once,
        completion: (@MainActor (MotionOutcome) -> Void)? = nil
    ) throws {
        let targets = RunTargets()
        try session.play(
            timeline,
            repeating: repeating,
            captureBaseline: { id, channels in
                guard let binding = bindings[id], let view = binding.view else { return nil }
                let pose = try binding.baseline(for: view, id: id, channels: channels)
                targets.bindings[id] = binding
                return pose
            },
            isTargetAvailable: { [weak self] id in
                self?.resolve(id, in: targets) != nil
            },
            applyFrame: { [weak self] frames in
                self?.apply(frames, to: targets)
            },
            completion: { [weak self] outcome in
                if self?.activeTargets === targets { self?.activeTargets = nil }
                completion?(outcome)
            }
        )
    }

    /// Stops playback and leaves the most recently applied pose in place.
    public func cancel() {
        session.cancel()
    }

    private func resolve(_ id: ID, in targets: RunTargets) -> (view: UIView, binding: Binding)? {
        guard let binding = targets.bindings[id], bindings[id] === binding, let view = binding.view else { return nil }
        return (view, binding)
    }

    private func apply(_ frames: [ID: MotionFrame], to targets: RunTargets) {
        var resolved: [(view: UIView, binding: Binding, frame: MotionFrame)] = []
        resolved.reserveCapacity(frames.count)
        for (id, frame) in frames {
            guard let (view, binding) = resolve(id, in: targets) else {
                session.targetLost()
                return
            }
            resolved.append((view, binding, frame))
        }

        activeTargets = targets
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        for (view, binding, frame) in resolved {
            binding.apply(frame, to: view)
        }
    }

    @MainActor
    private final class RunTargets {
        var bindings: [ID: Binding] = [:]
    }

    @MainActor
    private final class Binding {
        private(set) weak var view: UIView?
        private var pose = MotionPose()
        private var originalTransform: CATransform3D?

        init(view: UIView) {
            self.view = view
        }

        func baseline(for view: UIView, id: ID, channels: Set<MotionChannel>) throws -> MotionPose {
            var baseline = pose
            if channels.contains(.opacity) {
                baseline.opacity = Double(view.layer.opacity)
            }
            if channels.contains(.backgroundColor) {
                baseline.backgroundColor = .clear
                if let modelColor = view.layer.backgroundColor {
                    guard let color = MotionColor(cgColor: modelColor) else {
                        throw MotionError.invalidBaseline(id: String(describing: id), channel: MotionChannel.backgroundColor.rawValue)
                    }
                    baseline.backgroundColor = color
                }
            }
            return baseline
        }

        func apply(_ frame: MotionFrame, to view: UIView) {
            pose.apply(frame)
            let layer = view.layer
            if frame.affectsTransform {
                let original = originalTransform ?? layer.transform
                originalTransform = original
                let projection = MotionGeometry.projection(
                    for: pose,
                    width: Double(layer.bounds.width),
                    height: Double(layer.bounds.height),
                    pivotX: Double(layer.anchorPoint.x),
                    pivotY: Double(layer.anchorPoint.y)
                )
                // Collapse clipped projections to zero area while preserving hidden and opacity settings.
                layer.transform = projection.isVisible
                    ? CATransform3DConcat(projection.matrix.caTransform3D, original)
                    : CATransform3DMakeScale(0, 0, 0)
            }
            if frame.channels.contains(.opacity) {
                layer.opacity = Float(pose.opacity)
            }
            if frame.channels.contains(.backgroundColor) {
                layer.backgroundColor = pose.backgroundColor.cgColor
            }
        }
    }
}
#endif
