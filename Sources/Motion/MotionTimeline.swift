/// A value describing motion for targets identified by `ID`. The top-level nodes run in order.
public struct MotionTimeline<ID: Hashable> {
    let nodes: [MotionNode<ID>]

    public init(@MotionNodeBuilder<ID> _ content: () -> [MotionNode<ID>]) {
        nodes = content()
    }
}

public struct MotionNode<ID: Hashable> {
    indirect enum Content {
        case track(ID, [MotionStep])
        case serial([MotionNode])
        case parallel([MotionNode])
        case stagger(Double, [MotionNode])
    }

    let content: Content

    /// A sequence of steps for one target.
    public static func track(_ id: ID, @MotionStepBuilder _ content: () -> [MotionStep]) -> Self {
        Self(content: .track(id, content()))
    }

    public static func serial(@MotionNodeBuilder<ID> _ content: () -> [Self]) -> Self {
        Self(content: .serial(content()))
    }

    public static func parallel(@MotionNodeBuilder<ID> _ content: () -> [Self]) -> Self {
        Self(content: .parallel(content()))
    }

    /// Starts each child `delay` seconds after the preceding child's start.
    public static func stagger(delay: Double, @MotionNodeBuilder<ID> _ content: () -> [Self]) -> Self {
        Self(content: .stagger(delay, content()))
    }
}

public struct MotionStep {
    let duration: Double
    let easing: MotionEasing
    let effects: [MotionEffect]

    /// A step with no effects can add a timed gap between effects.
    public init(duration: Double, easing: MotionEasing = .linear, @MotionEffectBuilder _ content: () -> [MotionEffect]) {
        self.duration = duration
        self.easing = easing
        effects = content()
    }
}

@resultBuilder
public enum MotionNodeBuilder<ID: Hashable> {
    public static func buildExpression(_ node: MotionNode<ID>) -> [MotionNode<ID>] { [node] }
    public static func buildBlock(_ parts: [MotionNode<ID>]...) -> [MotionNode<ID>] { parts.flatMap { $0 } }
    public static func buildOptional(_ part: [MotionNode<ID>]?) -> [MotionNode<ID>] { part ?? [] }
    public static func buildEither(first: [MotionNode<ID>]) -> [MotionNode<ID>] { first }
    public static func buildEither(second: [MotionNode<ID>]) -> [MotionNode<ID>] { second }
    public static func buildArray(_ parts: [[MotionNode<ID>]]) -> [MotionNode<ID>] { parts.flatMap { $0 } }
    public static func buildLimitedAvailability(_ part: [MotionNode<ID>]) -> [MotionNode<ID>] { part }
}

@resultBuilder
public enum MotionStepBuilder {
    public static func buildExpression(_ step: MotionStep) -> [MotionStep] { [step] }
    public static func buildBlock(_ parts: [MotionStep]...) -> [MotionStep] { parts.flatMap { $0 } }
    public static func buildOptional(_ part: [MotionStep]?) -> [MotionStep] { part ?? [] }
    public static func buildEither(first: [MotionStep]) -> [MotionStep] { first }
    public static func buildEither(second: [MotionStep]) -> [MotionStep] { second }
    public static func buildArray(_ parts: [[MotionStep]]) -> [MotionStep] { parts.flatMap { $0 } }
    public static func buildLimitedAvailability(_ part: [MotionStep]) -> [MotionStep] { part }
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
