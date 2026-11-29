/// How a timeline starts its children. A track's motions always run in order.
public enum TimelinePlayback: Equatable, Sendable {
    case serial
    case parallel
    /// Child `n` starts `n × delay` seconds after the group starts.
    case stagger(delay: Double)
}

/// A composable motion sequence for targets identified by stable IDs.
public struct Timeline<ID: Hashable> {
    indirect enum Content {
        case track(Track<ID>)
        case group(TimelinePlayback, [Timeline])
    }

    let content: Content
    #if os(iOS)
    var playbackState = TimelinePlaybackState<ID>()
    var direction = MotionDirection.forward
    #endif

    public init(playback: TimelinePlayback = .serial, @TimelineBuilder<ID> _ content: () -> [Timeline]) {
        self.content = .group(playback, content())
    }

    init(content: Content) {
        self.content = content
    }

    public static func track(
        _ id: ID, playCount: Int = 1, @MotionBuilder _ content: () -> [Motion]
    ) -> Self {
        Self(content: .track(Track(target: id, playCount: playCount, content)))
    }

    public static func serial(@TimelineBuilder<ID> _ content: () -> [Self]) -> Self {
        Self(playback: .serial, content)
    }

    public static func parallel(@TimelineBuilder<ID> _ content: () -> [Self]) -> Self {
        Self(playback: .parallel, content)
    }

    public static func stagger(delay: Double, @TimelineBuilder<ID> _ content: () -> [Self]) -> Self {
        Self(playback: .stagger(delay: delay), content)
    }
}

/// Runs a sequence of motions on one target.
public struct Track<ID: Hashable> {
    let target: ID
    let playCount: Int
    let motions: [Motion]
    #if os(iOS)
    var playbackState = TimelinePlaybackState<ID>()
    var direction = MotionDirection.forward
    var nativeTarget: WeakMotionView?
    #endif

    /// `playCount` is the total number of plays, including the first.
    public init(target: ID, playCount: Int = 1, @MotionBuilder _ content: () -> [Motion]) {
        self.target = target
        self.playCount = playCount
        motions = content()
    }

    /// The duration in seconds, including all iterations.
    public func duration() throws -> Double { try Timeline(content: .track(self)).duration() }
}

public typealias MotionTimeline<ID: Hashable> = Timeline<ID>
public typealias MotionNode<ID: Hashable> = Timeline<ID>
public typealias MotionStep = Motion
public typealias MotionNodeBuilder<ID: Hashable> = TimelineBuilder<ID>
public typealias MotionStepBuilder = MotionBuilder

@resultBuilder
public enum TimelineBuilder<ID: Hashable> {
    public static func buildExpression(_ timeline: Timeline<ID>) -> [Timeline<ID>] { [timeline] }
    public static func buildExpression(_ track: Track<ID>) -> [Timeline<ID>] { [Timeline(content: .track(track))] }
    public static func buildBlock(_ parts: [Timeline<ID>]...) -> [Timeline<ID>] { parts.flatMap { $0 } }
    public static func buildOptional(_ part: [Timeline<ID>]?) -> [Timeline<ID>] { part ?? [] }
    public static func buildEither(first: [Timeline<ID>]) -> [Timeline<ID>] { first }
    public static func buildEither(second: [Timeline<ID>]) -> [Timeline<ID>] { second }
    public static func buildArray(_ parts: [[Timeline<ID>]]) -> [Timeline<ID>] { parts.flatMap { $0 } }
    public static func buildLimitedAvailability(_ part: [Timeline<ID>]) -> [Timeline<ID>] { part }
}
