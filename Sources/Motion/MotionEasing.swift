import Foundation

public enum MotionEasing: Equatable, Sendable {
    case linear
    case ease
    case easeIn
    case easeOut
    case easeInOut

    /// A timing curve with endpoints `(0, 0)` and `(1, 1)`. The x coordinates are in `0...1`.
    case cubicBezier(x1: Double, y1: Double, x2: Double, y2: Double)

    /// A zero-initial-velocity spring with unit mass. Stiffness is in seconds⁻².
    case spring(dampingRatio: Double, stiffness: Double)

    func isValid(duration: Double) -> Bool {
        switch self {
        case .cubicBezier(let x1, let y1, let x2, let y2):
            (0...1).contains(x1) && (0...1).contains(x2) && y1.isFinite && y2.isFinite
        case .spring(let dampingRatio, let stiffness):
            dampingRatio.isFinite && dampingRatio >= 0 && stiffness.isFinite && stiffness > 0
                && (sqrt(stiffness) * duration).isFinite
        default:
            true
        }
    }

    func value(at progress: Double, duration: Double) -> Double {
        if progress <= 0 { return 0 }
        if progress >= 1 { return 1 }

        switch self {
        case .linear:
            return progress
        case .ease:
            return Self.bezier(progress, 0.25, 0.1, 0.25, 1)
        case .easeIn:
            return Self.bezier(progress, 0.42, 0, 1, 1)
        case .easeOut:
            return Self.bezier(progress, 0, 0, 0.58, 1)
        case .easeInOut:
            return Self.bezier(progress, 0.42, 0, 0.58, 1)
        case .cubicBezier(let x1, let y1, let x2, let y2):
            return Self.bezier(progress, x1, y1, x2, y2)
        case .spring(let dampingRatio, let stiffness):
            return Self.springResponse(phase: (sqrt(stiffness) * duration) * progress, dampingRatio: dampingRatio)
        }
    }

    private static func bezier(_ progress: Double, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> Double {
        if x1 == y1 && x2 == y2 { return progress }

        var lower = 0.0
        var upper = 1.0
        for _ in 0..<52 {
            let middle = (lower + upper) / 2
            let x = cubic(at: middle, control1: x1, control2: x2)
            if x == progress { return cubic(at: middle, control1: y1, control2: y2) }
            if x < progress {
                lower = middle
            } else {
                upper = middle
            }
        }
        return cubic(at: (lower + upper) / 2, control1: y1, control2: y2)
    }

    private static func cubic(at t: Double, control1: Double, control2: Double) -> Double {
        let u = 1 - t
        return (3 * u * u * t) * control1 + (3 * u * t * t) * control2 + t * t * t
    }

    private static func springResponse(phase: Double, dampingRatio: Double) -> Double {
        if dampingRatio <= 1 {
            let decay = dampingRatio * phase
            let angle = phase * sqrt((1 - dampingRatio) * (1 + dampingRatio))
            let sinc = angle == 0 ? 1 : sin(angle) / angle
            let envelope = exp(-decay)
            return 1 - (envelope * cos(angle) + (decay * envelope) * sinc)
        }

        if phase == 0 { return 0 }
        let root = sqrt((dampingRatio - 1) / dampingRatio) * sqrt(1 + 1 / dampingRatio)
        let slowDecay = exp(-(phase / dampingRatio) / (1 + root))
        let rootSeparation = 2 * root * (dampingRatio * phase)
        return 1 - slowDecay * (1 - 0.5 * (1 / root - 1) * expm1(-rootSeparation))
    }
}
