import Foundation

/// An RGBA color with sRGB-encoded components and linear alpha, each in `0...1`.
public struct MotionColor: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    public static let clear = Self(red: 0, green: 0, blue: 0, alpha: 0)

    var isValid: Bool {
        (0...1).contains(red) && (0...1).contains(green) && (0...1).contains(blue) && (0...1).contains(alpha)
    }

    func interpolated(to end: Self, progress: Double) -> Self {
        let progress = min(1, max(0, progress))
        if progress == 0 || self == end { return self }
        if progress == 1 { return end }

        let startWeight = (1 - progress) * alpha
        let endWeight = progress * end.alpha
        let mixedAlpha = startWeight + endWeight
        guard mixedAlpha > 0 else { return .clear }

        let startShare = startWeight / mixedAlpha
        let endShare = endWeight / mixedAlpha
        return Self(
            red: Self.encode(startShare * Self.decode(red) + endShare * Self.decode(end.red)),
            green: Self.encode(startShare * Self.decode(green) + endShare * Self.decode(end.green)),
            blue: Self.encode(startShare * Self.decode(blue) + endShare * Self.decode(end.blue)),
            alpha: mixedAlpha
        )
    }

    private static func decode(_ value: Double) -> Double {
        if value <= 0.04045 { return value / 12.92 }
        return pow((value + 0.055) / 1.055, 2.4)
    }

    private static func encode(_ value: Double) -> Double {
        if value <= 0.0031308 { return 12.92 * value }
        if value >= 1 { return 1 }
        return 1.055 * pow(value, 1 / 2.4) - 0.055
    }
}

/// An effect on an individual property. Omitted start values inherit the channel's preceding value.
public struct MotionEffect {
    let channels: [MotionChannel]
    let from: MotionValue?
    let to: MotionValue?

    init(_ channels: [MotionChannel], from: Double?, to: Double?) {
        self.channels = channels
        self.from = from.map(MotionValue.scalar)
        self.to = to.map(MotionValue.scalar)
    }

    init(from: MotionColor?, to: MotionColor?) {
        channels = [.backgroundColor]
        self.from = from.map(MotionValue.color)
        self.to = to.map(MotionValue.color)
    }

    public static func translateX(from: Double? = nil, to: Double) -> Self { Self([.translateX], from: from, to: to) }
    public static func translateY(from: Double? = nil, to: Double) -> Self { Self([.translateY], from: from, to: to) }
    public static func translateZ(from: Double? = nil, to: Double) -> Self { Self([.translateZ], from: from, to: to) }

    public static func scale(from: Double? = nil, to: Double) -> Self { Self([.scaleX, .scaleY, .scaleZ], from: from, to: to) }
    public static func scaleX(from: Double? = nil, to: Double) -> Self { Self([.scaleX], from: from, to: to) }
    public static func scaleY(from: Double? = nil, to: Double) -> Self { Self([.scaleY], from: from, to: to) }
    public static func scaleZ(from: Double? = nil, to: Double) -> Self { Self([.scaleZ], from: from, to: to) }

    /// Rotation in radians about the x axis.
    public static func rotateX(from: Double? = nil, to: Double) -> Self { Self([.rotateX], from: from, to: to) }
    /// Rotation in radians about the y axis.
    public static func rotateY(from: Double? = nil, to: Double) -> Self { Self([.rotateY], from: from, to: to) }
    /// Rotation in radians about the z axis.
    public static func rotateZ(from: Double? = nil, to: Double) -> Self { Self([.rotateZ], from: from, to: to) }

    public static func opacity(from: Double? = nil, to: Double) -> Self { Self([.opacity], from: from, to: to) }
    public static func backgroundColor(from: MotionColor? = nil, to: MotionColor) -> Self { Self(from: from, to: to) }
}

enum MotionChannel: String, CaseIterable {
    case translateX, translateY, translateZ
    case scaleX, scaleY, scaleZ
    case rotateX, rotateY, rotateZ
    case opacity, backgroundColor

    static let transformChannels: Set<Self> = [
        .translateX, .translateY, .translateZ, .scaleX, .scaleY, .scaleZ, .rotateX, .rotateY, .rotateZ,
    ]

    var scalarKeyPath: WritableKeyPath<MotionPose, Double>? {
        switch self {
        case .translateX: \MotionPose.translateX
        case .translateY: \MotionPose.translateY
        case .translateZ: \MotionPose.translateZ
        case .scaleX: \MotionPose.scaleX
        case .scaleY: \MotionPose.scaleY
        case .scaleZ: \MotionPose.scaleZ
        case .rotateX: \MotionPose.rotateX
        case .rotateY: \MotionPose.rotateY
        case .rotateZ: \MotionPose.rotateZ
        case .opacity: \MotionPose.opacity
        case .backgroundColor: nil
        }
    }
}

enum MotionValue {
    case scalar(Double)
    case color(MotionColor)

    func isValid(for channel: MotionChannel) -> Bool {
        switch self {
        case .scalar(let value): channel == .opacity ? (0...1).contains(value) : value.isFinite
        case .color(let value): value.isValid
        }
    }

    func interpolated(to end: Self, progress: Double, channel: MotionChannel) -> Self {
        switch (self, end) {
        case (.scalar(let from), .scalar(let to)):
            let progress = channel == .opacity ? min(1, max(0, progress)) : progress
            if progress == 0 || from == to { return self }
            if progress == 1 { return end }
            if (0...1).contains(progress) {
                let value = from * (1 - progress) + to * progress
                return .scalar(min(max(from, to), max(min(from, to), value)))
            }
            let delta = to - from
            let value: Double
            if delta.isFinite {
                value = from.addingProduct(delta, progress)
            } else {
                let magnitude = max(abs(from), abs(to))
                let normalizedFrom = from / magnitude
                let normalizedDelta = to / magnitude - normalizedFrom
                value = normalizedFrom.addingProduct(normalizedDelta, progress) * magnitude
            }
            return .scalar(min(Double.greatestFiniteMagnitude, max(-Double.greatestFiniteMagnitude, value)))
        case (.color(let from), .color(let to)):
            return .color(from.interpolated(to: to, progress: progress))
        default:
            preconditionFailure("Motion channel value types must match")
        }
    }
}

/// A target's logical values. Transform components describe a centered planar view.
struct MotionPose: Equatable {
    var translateX: Double = 0
    var translateY: Double = 0
    var translateZ: Double = 0
    var scaleX: Double = 1
    var scaleY: Double = 1
    var scaleZ: Double = 1
    var rotateX: Double = 0
    var rotateY: Double = 0
    var rotateZ: Double = 0
    var opacity: Double = 1
    var backgroundColor: MotionColor = .clear

    subscript(channel: MotionChannel) -> MotionValue {
        get {
            if let keyPath = channel.scalarKeyPath { return .scalar(self[keyPath: keyPath]) }
            return .color(backgroundColor)
        }
        set {
            switch newValue {
            case .scalar(let value): self[keyPath: channel.scalarKeyPath!] = value
            case .color(let value): backgroundColor = value
            }
        }
    }

    /// Merges only the animated properties into a pose the adapter maintains.
    mutating func apply(_ frame: MotionFrame) {
        for channel in frame.channels {
            self[channel] = frame.pose[channel]
        }
    }
}

struct MotionFrame: Equatable {
    let pose: MotionPose
    let channels: Set<MotionChannel>

    var affectsTransform: Bool { !channels.isDisjoint(with: MotionChannel.transformChannels) }
}
