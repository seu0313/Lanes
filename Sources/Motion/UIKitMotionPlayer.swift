#if os(iOS)
import QuartzCore
import UIKit

/// The UIKit player name retained for source compatibility.
@MainActor
public final class UIKitMotionPlayer<ID: Hashable>: MotionPlayer<ID> {}

@MainActor
final class UIKitMotionTarget {
    private(set) weak var view: UIView?
    private var pose = MotionPose()
    private var originalTransform: CATransform3D?

    init(view: UIView) {
        self.view = view
    }

    func baseline(for view: UIView, id: String, channels: Set<MotionChannel>) throws -> MotionPose {
        var baseline = pose
        if channels.contains(.opacity) {
            baseline.opacity = Double(view.layer.opacity)
        }
        if channels.contains(.backgroundColor) {
            baseline.backgroundColor = .clear
            if let modelColor = view.layer.backgroundColor {
                guard let color = MotionColor(cgColor: modelColor) else {
                    throw MotionError.invalidBaseline(id: id, channel: MotionChannel.backgroundColor.rawValue)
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
#endif
