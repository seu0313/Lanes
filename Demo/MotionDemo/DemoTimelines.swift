import Foundation
import Motion

// demo-definition: targets
enum DemoTarget: Hashable {
    case tile(DemoTile)
    case inboxBanner, inboxMessage(Int), inboxFooter
    case cover, trackInfo, transport, queueItem(Int)
    case paymentCheck, orderStatus, receiptLine(Int), receiptTotal
    case sparkCard, sparkMascot, sparkShadow, sparkGuide, sparkTitle, sparkDetail, sparkAction

    static let inboxMessages = (0..<3).map(Self.inboxMessage)
    static let queueItems = (0..<2).map(Self.queueItem)
    static let receiptLines = (0..<3).map(Self.receiptLine)
}

enum DemoTile: CaseIterable, Hashable {
    case left, center, right

    var target: DemoTarget { .tile(self) }
}
// end-demo-definition

enum DemoInterface {
    case inbox, nowPlaying, checkout
}

enum DemoScenario: String, CaseIterable, Identifiable {
    case sparkSequence = "Spark Sequence"
    case inboxRefresh = "Inbox Refresh"
    case nowPlaying = "Now Playing"
    case checkout = "Checkout Confirmation"
    case serial = "Serial"
    case parallel = "Parallel"
    case stagger = "Stagger"
    case spring = "Spring"
    case tilt = "3D Tilt"
    case color = "Color & Opacity"
    case repeatPlayback = "Repeat"
    case cancelPlayback = "Cancel Mid-Flight"
    case targetLoss = "Target Loss"

    enum Group: String, CaseIterable, Identifiable {
        case interfaces = "App Interfaces"
        case timing = "Timing"
        case effects = "Effects"
        case playback = "Playback"

        var id: Self { self }
    }

    var id: Self { self }

    var group: Group {
        switch self {
        case .sparkSequence, .inboxRefresh, .nowPlaying, .checkout: .interfaces
        case .serial, .parallel, .stagger: .timing
        case .spring, .tilt, .color: .effects
        case .repeatPlayback, .cancelPlayback, .targetLoss: .playback
        }
    }

    var detail: String {
        switch self {
        case .sparkSequence: "Two little bounces lead into a full-screen card expansion and a staggered reveal."
        case .inboxRefresh: "A sync banner appears as messages arrive in order. The updated timestamp follows the last row."
        case .nowPlaying: "Artwork tilts into place as track info, playback controls, and the queue appear."
        case .checkout: "The confirmation lands first, then receipt lines appear and the total settles."
        case .serial: "Each tile lifts and settles before the next one starts."
        case .parallel: "All three tiles lift and settle at the same time."
        case .stagger: "The tiles enter one by one, 120 ms apart."
        case .spring: "The tiles scale together and overshoot as the spring settles."
        case .tilt: "The center tile rotates in depth while its background changes color."
        case .color: "Watch the center tile change color and fade, then return to its starting appearance."
        case .repeatPlayback: "Play three pulses with 3× selected. Playback should report Finished once."
        case .cancelPlayback: "Tap Cancel mid-sweep. The tiles should hold their position and report Cancelled."
        case .targetLoss: "Tap Remove Center during playback. The side tiles should stop and report Target Lost."
        }
    }

    var interface: DemoInterface? {
        switch self {
        case .inboxRefresh: .inbox
        case .nowPlaying: .nowPlaying
        case .checkout: .checkout
        default: nil
        }
    }

    var definitionSections: [String] {
        switch self {
        case .sparkSequence: ["spark-sequence"]
        case .inboxRefresh: ["inbox", "entrance"]
        case .nowPlaying: ["now-playing", "entrance"]
        case .checkout: ["checkout", "entrance"]
        case .serial: ["serial", "lift"]
        case .parallel, .repeatPlayback: ["parallel", "lift"]
        case .stagger: ["stagger"]
        case .spring: ["spring"]
        case .tilt: ["tilt"]
        case .color: ["color"]
        case .cancelPlayback, .targetLoss: ["sweep"]
        }
    }

    var defaultRepeat: DemoRepeat {
        switch self {
        case .repeatPlayback: .threeTimes
        case .cancelPlayback, .targetLoss: .forever
        default: .once
        }
    }

    var timeline: MotionTimeline<DemoTarget> {
        switch self {
        case .sparkSequence: SparkSequence.timeline(in: SparkViewport(width: 390, height: 844), reduceMotion: false)
        case .inboxRefresh: inboxTimeline
        case .nowPlaying: nowPlayingTimeline
        case .checkout: checkoutTimeline
        case .serial: serialTimeline
        case .parallel, .repeatPlayback: parallelTimeline
        case .stagger: staggerTimeline
        case .spring: springTimeline
        case .tilt: tiltTimeline
        case .color: colorTimeline
        case .cancelPlayback, .targetLoss: sweepTimeline
        }
    }

    // demo-definition: inbox
    private var inboxTimeline: MotionTimeline<DemoTarget> {
        MotionTimeline {
            prepareEntrance([.inboxBanner, .inboxFooter] + DemoTarget.inboxMessages, offset: 16)
            MotionNode.parallel {
                reveal(.inboxBanner, duration: 0.26)
                MotionNode.serial {
                    MotionNode.track(.inboxMessage(0)) { MotionStep(duration: 0.10) {} }
                    MotionNode.stagger(delay: 0.09) {
                        for target in DemoTarget.inboxMessages {
                            reveal(target, duration: 0.34)
                        }
                    }
                    reveal(.inboxFooter, duration: 0.20)
                }
            }
        }
    }
    // end-demo-definition

    // demo-definition: now-playing
    private var nowPlayingTimeline: MotionTimeline<DemoTarget> {
        MotionTimeline {
            prepareEntrance([.cover, .trackInfo, .transport] + DemoTarget.queueItems, offset: 14)
            MotionNode.parallel {
                MotionNode.track(.cover) {
                    MotionStep(duration: 0.68, easing: .spring(dampingRatio: 0.72, stiffness: 175)) {
                        MotionEffect.rotateY(from: -0.45, to: 0)
                        MotionEffect.translateY(to: 0)
                        MotionEffect.translateZ(from: -42, to: 0)
                        MotionEffect.scale(from: 0.82, to: 1)
                        MotionEffect.opacity(from: 0.25, to: 1)
                    }
                }
                MotionNode.stagger(delay: 0.16) {
                    reveal(.trackInfo, duration: 0.32)
                    reveal(.transport, duration: 0.39)
                    MotionNode.stagger(delay: 0.08) {
                        for target in DemoTarget.queueItems {
                            reveal(target, duration: 0.30)
                        }
                    }
                }
            }
        }
    }
    // end-demo-definition

    // demo-definition: checkout
    private var checkoutTimeline: MotionTimeline<DemoTarget> {
        MotionTimeline {
            prepareEntrance([.paymentCheck, .orderStatus, .receiptTotal] + DemoTarget.receiptLines, offset: 12)
            MotionNode.parallel {
                MotionNode.track(.paymentCheck) {
                    MotionStep(duration: 0.66, easing: .spring(dampingRatio: 0.58, stiffness: 205)) {
                        MotionEffect.scale(from: 0.64, to: 1)
                        MotionEffect.rotateZ(from: -0.24, to: 0)
                        MotionEffect.translateY(to: 0)
                        MotionEffect.opacity(from: 0, to: 1)
                    }
                }
                MotionNode.serial {
                    reveal(.orderStatus, duration: 0.30)
                    MotionNode.stagger(delay: 0.08) {
                        for target in DemoTarget.receiptLines {
                            reveal(target, duration: 0.28)
                        }
                    }
                    reveal(.receiptTotal, duration: 0.34)
                }
            }
        }
    }
    // end-demo-definition

    // demo-definition: entrance
    private func prepareEntrance(_ targets: [DemoTarget], offset: Double) -> MotionNode<DemoTarget> {
        .parallel {
            for target in targets {
                MotionNode.track(target) {
                    MotionStep(duration: 0.01) {
                        MotionEffect.translateY(from: offset, to: offset)
                        MotionEffect.opacity(from: 0, to: 0)
                    }
                }
            }
        }
    }

    private func reveal(_ target: DemoTarget, duration: Double) -> MotionNode<DemoTarget> {
        .track(target) {
            MotionStep(duration: duration, easing: .easeOut) {
                MotionEffect.translateY(to: 0)
                MotionEffect.opacity(to: 1)
            }
        }
    }
    // end-demo-definition

    // demo-definition: serial
    private var serialTimeline: MotionTimeline<DemoTarget> {
        MotionTimeline {
            MotionNode.serial {
                for tile in DemoTile.allCases { liftTrack(tile.target) }
            }
        }
    }
    // end-demo-definition

    // demo-definition: parallel
    private var parallelTimeline: MotionTimeline<DemoTarget> {
        MotionTimeline {
            MotionNode.parallel {
                for tile in DemoTile.allCases { liftTrack(tile.target) }
            }
        }
    }
    // end-demo-definition

    // demo-definition: lift
    private func liftTrack(_ target: DemoTarget) -> MotionNode<DemoTarget> {
        .track(target) {
            MotionStep(duration: 0.25, easing: .easeOut) {
                MotionEffect.translateY(from: 0, to: -34)
                MotionEffect.scale(from: 1, to: 1.16)
            }
            MotionStep(duration: 0.3, easing: .easeInOut) {
                MotionEffect.translateY(to: 0)
                MotionEffect.scale(to: 1)
            }
        }
    }
    // end-demo-definition

    // demo-definition: stagger
    private var staggerTimeline: MotionTimeline<DemoTarget> {
        MotionTimeline {
            MotionNode.parallel {
                for tile in DemoTile.allCases {
                    MotionNode.track(tile.target) {
                        MotionStep(duration: 0.01) {
                            MotionEffect.translateY(from: 38, to: 38)
                            MotionEffect.scale(from: 0.8, to: 0.8)
                            MotionEffect.opacity(from: 0.1, to: 0.1)
                        }
                    }
                }
            }
            MotionNode.stagger(delay: 0.12) {
                for tile in DemoTile.allCases {
                    MotionNode.track(tile.target) {
                        MotionStep(duration: 0.46, easing: .easeOut) {
                            MotionEffect.translateY(to: 0)
                            MotionEffect.scale(to: 1)
                            MotionEffect.opacity(to: 1)
                        }
                    }
                }
            }
        }
    }
    // end-demo-definition

    // demo-definition: spring
    private var springTimeline: MotionTimeline<DemoTarget> {
        MotionTimeline {
            MotionNode.parallel {
                for tile in DemoTile.allCases {
                    MotionNode.track(tile.target) {
                        MotionStep(duration: 0.28, easing: .easeIn) {
                            MotionEffect.scale(from: 1, to: 0.65)
                            MotionEffect.translateY(from: 0, to: 15)
                        }
                        MotionStep(duration: 0.85, easing: .spring(dampingRatio: 0.41, stiffness: 280)) {
                            MotionEffect.scale(to: 1)
                            MotionEffect.translateY(to: 0)
                        }
                    }
                }
            }
        }
    }
    // end-demo-definition

    // demo-definition: tilt
    private var tiltTimeline: MotionTimeline<DemoTarget> {
        MotionTimeline {
            MotionNode.track(.tile(.center)) {
                MotionStep(duration: 0.55, easing: .easeInOut) {
                    MotionEffect.rotateX(from: 0, to: 0.42)
                    MotionEffect.rotateY(from: 0, to: -0.7)
                    MotionEffect.translateZ(from: 0, to: 120)
                    MotionEffect.scaleZ(from: 1, to: 1.35)
                    MotionEffect.backgroundColor(from: .clear, to: MotionColor(red: 0.34, green: 0.2, blue: 0.85))
                }
                MotionStep(duration: 0.18) {}
                MotionStep(duration: 0.55, easing: .easeInOut) {
                    MotionEffect.rotateX(to: 0)
                    MotionEffect.rotateY(to: 0)
                    MotionEffect.translateZ(to: 0)
                    MotionEffect.scaleZ(to: 1)
                    MotionEffect.backgroundColor(to: .clear)
                }
            }
        }
    }
    // end-demo-definition

    // demo-definition: color
    private var colorTimeline: MotionTimeline<DemoTarget> {
        MotionTimeline {
            MotionNode.track(.tile(.center)) {
                MotionStep(duration: 0.65, easing: .easeInOut) {
                    MotionEffect.backgroundColor(from: .clear, to: MotionColor(red: 0.77, green: 0.21, blue: 0.54))
                    MotionEffect.opacity(from: 1, to: 0.48)
                }
                MotionStep(duration: 0.65, easing: .easeInOut) {
                    MotionEffect.backgroundColor(to: MotionColor(red: 0.13, green: 0.73, blue: 0.82))
                    MotionEffect.opacity(to: 1)
                }
                MotionStep(duration: 0.55, easing: .easeOut) {
                    MotionEffect.backgroundColor(to: .clear)
                }
            }
        }
    }
    // end-demo-definition

    // demo-definition: sweep
    private var sweepTimeline: MotionTimeline<DemoTarget> {
        MotionTimeline {
            MotionNode.parallel {
                for tile in DemoTile.allCases {
                    MotionNode.track(tile.target) {
                        MotionStep(duration: 1.2, easing: .easeInOut) {
                            MotionEffect.translateY(from: 0, to: 54)
                            MotionEffect.rotateZ(from: 0, to: 0.55)
                        }
                        MotionStep(duration: 1.2, easing: .easeInOut) {
                            MotionEffect.translateY(to: -54)
                            MotionEffect.rotateZ(to: -0.55)
                        }
                        MotionStep(duration: 1.2, easing: .easeInOut) {
                            MotionEffect.translateY(to: 0)
                            MotionEffect.rotateZ(to: 0)
                        }
                    }
                }
            }
        }
    }
    // end-demo-definition
}

// demo-definition: spark-sequence
struct SparkViewport: Equatable {
    let width: Double
    let height: Double

    var cardWidth: Double { min(180, min(width, height) * 0.52) }
    var cardHeight: Double { cardWidth * 0.84 }
    var cornerRadius: Double { cardHeight * 0.20 }
    var mascotSize: Double { cardWidth * 0.62 }

    var coverScale: Double {
        // The rectangle inside the rounded corners must cover even the viewport's corners.
        let solidWidth = max(1, cardWidth - 2 * cornerRadius)
        let solidHeight = max(1, cardHeight - 2 * cornerRadius)
        return max((width + 4) / solidWidth, (height + 4) / solidHeight) * 1.12
    }
}

enum SparkSequence {
    private static let content: [DemoTarget] = [.sparkGuide, .sparkTitle, .sparkDetail, .sparkAction]

    static func timeline(in viewport: SparkViewport, reduceMotion: Bool) -> MotionTimeline<DemoTarget> {
        if reduceMotion { return reducedTimeline }

        return MotionTimeline {
            MotionNode.parallel {
                for target in content {
                    MotionNode.track(target) {
                        MotionStep(duration: 0.18, easing: .easeOut) {
                            MotionEffect.translateY(from: 60, to: 60)
                            MotionEffect.opacity(from: 0, to: 0)
                        }
                    }
                }
            }

            MotionNode.parallel {
                MotionNode.track(.sparkMascot) {
                    for _ in 0..<2 {
                        MotionStep(duration: 0.22, easing: .easeOut) {
                            MotionEffect.translateY(from: 0, to: -18)
                            MotionEffect.scale(from: 1, to: 1.1)
                        }
                        MotionStep(duration: 0.48, easing: .spring(dampingRatio: 0.58, stiffness: 300)) {
                            MotionEffect.translateY(to: 0)
                            MotionEffect.scale(to: 1)
                        }
                    }
                }
                MotionNode.track(.sparkShadow) {
                    for _ in 0..<2 {
                        MotionStep(duration: 0.22, easing: .easeOut) {
                            MotionEffect.scaleX(from: 1, to: 0.72)
                            MotionEffect.opacity(from: 1, to: 0.48)
                        }
                        MotionStep(duration: 0.48, easing: .spring(dampingRatio: 0.68, stiffness: 300)) {
                            MotionEffect.scaleX(to: 1)
                            MotionEffect.opacity(to: 1)
                        }
                    }
                }
            }

            MotionNode.parallel {
                MotionNode.track(.sparkCard) {
                    MotionStep(duration: 0.40, easing: .cubicBezier(x1: 0.28, y1: 0.05, x2: 0.13, y2: 1)) {
                        MotionEffect.scale(from: 1, to: viewport.coverScale)
                    }
                }
                MotionNode.track(.sparkMascot) {
                    MotionStep(duration: 0.32, easing: .easeInOut) {
                        MotionEffect.translateY(to: 34)
                        MotionEffect.scale(to: 0.54)
                        MotionEffect.opacity(from: 1, to: 0)
                    }
                }
                MotionNode.track(.sparkShadow) {
                    MotionStep(duration: 0.24, easing: .easeOut) {
                        MotionEffect.opacity(to: 0)
                    }
                }
                MotionNode.serial {
                    MotionNode.track(.sparkGuide) { MotionStep(duration: 0.30, easing: .easeOut) {} }
                    MotionNode.stagger(delay: 0.10) {
                        for target in content {
                            MotionNode.track(target) {
                                MotionStep(duration: 0.65, easing: .spring(dampingRatio: 0.72, stiffness: 215)) {
                                    MotionEffect.translateY(to: 0)
                                    MotionEffect.opacity(to: 1)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private static var reducedTimeline: MotionTimeline<DemoTarget> {
        MotionTimeline {
            MotionNode.parallel {
                MotionNode.track(.sparkCard) {
                    MotionStep(duration: 0.22, easing: .easeInOut) { MotionEffect.opacity(from: 0, to: 1) }
                }
                MotionNode.track(.sparkMascot) {
                    MotionStep(duration: 0.16, easing: .easeOut) { MotionEffect.opacity(from: 1, to: 0) }
                }
                MotionNode.track(.sparkShadow) {
                    MotionStep(duration: 0.16, easing: .easeOut) { MotionEffect.opacity(from: 1, to: 0) }
                }
                for target in content {
                    MotionNode.track(target) {
                        MotionStep(duration: 0.10, easing: .easeOut) { MotionEffect.opacity(from: 0, to: 0) }
                        MotionStep(duration: 0.20, easing: .easeOut) { MotionEffect.opacity(to: 1) }
                    }
                }
            }
        }
    }
}
// end-demo-definition

enum DemoRepeat: String, CaseIterable, Identifiable {
    case once = "Once"
    case threeTimes = "3×"
    case forever = "Loop"

    var id: Self { self }

    var mode: MotionRepeat {
        switch self {
        case .once: .once
        case .threeTimes: .count(3)
        case .forever: .forever
        }
    }
}

enum DemoDefinitionSource {
    static func read(for scenario: DemoScenario, bundle: Bundle = .main) -> String? {
        guard let url = bundle.url(forResource: "DemoTimelineDefinitions", withExtension: "txt"),
              let source = try? String(contentsOf: url, encoding: .utf8) else {
            return nil
        }
        return excerpt(for: scenario, from: source)
    }

    static func excerpt(for scenario: DemoScenario, from source: String) -> String? {
        var blocks = ["import Motion"]
        for name in ["targets"] + scenario.definitionSections {
            guard let start = source.range(of: "// demo-definition: \(name)\n"),
                  let end = source.range(of: "// end-demo-definition", range: start.upperBound..<source.endIndex) else {
                return nil
            }

            let lines = source[start.upperBound..<end.lowerBound].split(separator: "\n", omittingEmptySubsequences: false)
            let indentation = lines.filter { $0.contains(where: { !$0.isWhitespace }) }
                .map { $0.prefix(while: \.isWhitespace).count }
                .min() ?? 0
            let block = lines.map { $0.dropFirst(indentation) }
                .joined(separator: "\n")
                .trimmingCharacters(in: .newlines)
            blocks.append(block)
        }
        return blocks.joined(separator: "\n\n") + "\n"
    }
}
