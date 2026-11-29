import Foundation

/// Validation and playback errors.
public enum MotionError: LocalizedError, Equatable, Sendable {
    case invalidStepDuration(id: String, duration: Double)
    case invalidStaggerDelay(Double)
    case invalidEasing(id: String, easing: MotionEasing)
    case invalidEffectValue(id: String, channel: String, endpoint: String)
    case invalidBaseline(id: String, channel: String)
    case overlap(id: String, channel: String, previousEnd: Double, nextStart: Double)
    case timingOverflow
    case invalidRepeatCount(Int)
    case missingTarget(id: String)
    case invalidClockTime
    case invalidSeekTime
    case busy

    public var errorDescription: String? {
        switch self {
        case .invalidStepDuration(let id, let duration):
            "Motion step for \(id) has duration \(duration). Step durations must be finite and positive."
        case .invalidStaggerDelay(let delay):
            "Motion stagger delay \(delay) must be finite and nonnegative."
        case .invalidEasing(let id, let easing):
            "Motion step for \(id) has invalid easing parameters \(easing)."
        case .invalidEffectValue(let id, let channel, let endpoint):
            "Motion effect for \(id) has an invalid \(endpoint) value for \(channel)."
        case .invalidBaseline(let id, let channel):
            "Motion target \(id) has an invalid starting value for \(channel)."
        case .overlap(let id, let channel, let previousEnd, let nextStart):
            "Motion effects for \(id) overlap on \(channel), with one ending at \(previousEnd)s and another starting at \(nextStart)s."
        case .timingOverflow:
            "Motion timing exceeds the representable range or precision of seconds."
        case .invalidRepeatCount(let count):
            "Motion repeat count \(count) must be positive."
        case .missingTarget(let id):
            "Motion target \(id) is unavailable."
        case .invalidClockTime:
            "Motion clock returned a nonfinite start time."
        case .invalidSeekTime:
            "Motion seek time must be finite."
        case .busy:
            "Motion playback is already running."
        }
    }
}
