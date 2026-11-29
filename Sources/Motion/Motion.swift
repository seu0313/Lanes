/// One timed animation. All chained properties change together using the same easing.
public struct Motion {
    let duration: Double
    let easing: MotionEasing
    private(set) var effects: [MotionEffect]

    /// A motion with no property changes acts as a timed hold.
    public init(easing: MotionEasing = .easeInOut, duration: Double = 0.3) {
        self.duration = duration
        self.easing = easing
        effects = []
    }

    /// Builds a motion from individual effects using the original step syntax.
    public init(duration: Double, easing: MotionEasing = .linear, @MotionEffectBuilder _ content: () -> [MotionEffect]) {
        self.duration = duration
        self.easing = easing
        effects = content()
    }

    public func translateX(from: Double? = nil, to: Double? = nil) -> Self {
        adding(MotionEffect([.translateX], from: from, to: to))
    }

    public func translateY(from: Double? = nil, to: Double? = nil) -> Self {
        adding(MotionEffect([.translateY], from: from, to: to))
    }

    public func translateZ(from: Double? = nil, to: Double? = nil) -> Self {
        adding(MotionEffect([.translateZ], from: from, to: to))
    }

    public func scale(from: Double? = nil, to: Double? = nil) -> Self {
        adding(MotionEffect([.scaleX, .scaleY, .scaleZ], from: from, to: to))
    }

    public func scaleX(from: Double? = nil, to: Double? = nil) -> Self {
        adding(MotionEffect([.scaleX], from: from, to: to))
    }

    public func scaleY(from: Double? = nil, to: Double? = nil) -> Self {
        adding(MotionEffect([.scaleY], from: from, to: to))
    }

    public func scaleZ(from: Double? = nil, to: Double? = nil) -> Self {
        adding(MotionEffect([.scaleZ], from: from, to: to))
    }

    /// Rotates about the x axis in radians.
    public func rotateX(from: Double? = nil, to: Double? = nil) -> Self {
        adding(MotionEffect([.rotateX], from: from, to: to))
    }

    /// Rotates about the y axis in radians.
    public func rotateY(from: Double? = nil, to: Double? = nil) -> Self {
        adding(MotionEffect([.rotateY], from: from, to: to))
    }

    /// Rotates about the z axis in radians.
    public func rotateZ(from: Double? = nil, to: Double? = nil) -> Self {
        adding(MotionEffect([.rotateZ], from: from, to: to))
    }

    public func opacity(from: Double? = nil, to: Double? = nil) -> Self {
        adding(MotionEffect([.opacity], from: from, to: to))
    }

    public func backgroundColor(from: MotionColor? = nil, to: MotionColor? = nil) -> Self {
        adding(MotionEffect(from: from, to: to))
    }

    private func adding(_ effect: MotionEffect) -> Self {
        var motion = self
        motion.effects.append(effect)
        return motion
    }
}

@resultBuilder
public enum MotionBuilder {
    public static func buildExpression(_ motion: Motion) -> [Motion] { [motion] }
    public static func buildBlock(_ parts: [Motion]...) -> [Motion] { parts.flatMap { $0 } }
    public static func buildOptional(_ part: [Motion]?) -> [Motion] { part ?? [] }
    public static func buildEither(first: [Motion]) -> [Motion] { first }
    public static func buildEither(second: [Motion]) -> [Motion] { second }
    public static func buildArray(_ parts: [[Motion]]) -> [Motion] { parts.flatMap { $0 } }
    public static func buildLimitedAvailability(_ part: [Motion]) -> [Motion] { part }
}

@resultBuilder
public enum MotionEffectBuilder {
    public static func buildExpression(_ effect: MotionEffect) -> [MotionEffect] { [effect] }
    public static func buildBlock(_ parts: [MotionEffect]...) -> [MotionEffect] { parts.flatMap { $0 } }
    public static func buildOptional(_ part: [MotionEffect]?) -> [MotionEffect] { part ?? [] }
    public static func buildEither(first: [MotionEffect]) -> [MotionEffect] { first }
    public static func buildEither(second: [MotionEffect]) -> [MotionEffect] { second }
    public static func buildArray(_ parts: [[MotionEffect]]) -> [MotionEffect] { parts.flatMap { $0 } }
    public static func buildLimitedAvailability(_ part: [MotionEffect]) -> [MotionEffect] { part }
}
