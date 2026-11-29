#if os(iOS)
import Foundation
import UIKit
import XCTest
@testable import Motion

final class MotionPlayerTests: XCTestCase {
    @MainActor
    func testMixedTargetsShareTheSerialTimelineAndRepeatBoundary() async throws {
        let clock = MixedTestClock()
        let player = MotionPlayer<String>(clock: clock)
        let card = UIView()
        let title = SwiftUIMotionTargetState<String>()
        try player.bind(card, to: "card")
        title.appear(id: "title", player: player)

        let timeline = MotionTimeline<String> {
            MotionNode.track("card") { MotionStep(duration: 1) { .opacity(from: 0.25, to: 1) } }
            MotionNode.track("title") { MotionStep(duration: 1) { .translateY(from: 0, to: 32) } }
        }
        var outcomes: [MotionOutcome] = []
        try timeline.play(on: player, repeating: .count(2)) { outcomes.append($0) }
        XCTAssertEqual(clock.startCount, 1)
        XCTAssertThrowsError(try player.play(timeline)) {
            XCTAssertEqual($0 as? MotionError, .busy)
        }
        clock.fire(at: 0.5)
        XCTAssertEqual(card.layer.opacity, 0.625)
        XCTAssertEqual(title.pose.translateY, 0)
        clock.fire(at: 1.5)
        XCTAssertEqual(card.layer.opacity, 1)
        XCTAssertEqual(title.pose.translateY, 16)
        clock.fire(at: 2)
        XCTAssertEqual(card.layer.opacity, 0.25)
        XCTAssertEqual(title.pose.translateY, 0)
        clock.fire(at: 4)
        XCTAssertEqual(card.layer.opacity, 1)
        XCTAssertEqual(title.pose.translateY, 32)
        XCTAssertEqual(outcomes, [.finished])
        XCTAssertFalse(player.isRunning)
    }

    @MainActor
    func testCrossRendererDuplicateAndDisappearanceEndTheWholeRun() async throws {
        let clock = MixedTestClock()
        let player = MotionPlayer<String>(clock: clock)
        let card = UIView()
        let title = SwiftUIMotionTargetState<String>()
        let duplicate = SwiftUIMotionTargetState<String>()
        try player.bind(card, to: "card")
        title.appear(id: "title", player: player)
        duplicate.appear(id: "card", player: player)

        let timeline = MotionTimeline<String> {
            .parallel {
                MotionNode.track("card") { MotionStep(duration: 1) { .opacity(from: 0, to: 1) } }
                MotionNode.track("title") { MotionStep(duration: 1) { .translateY(from: 0, to: 32) } }
            }
        }
        XCTAssertThrowsError(try player.play(timeline)) {
            XCTAssertEqual($0 as? MotionError, .missingTarget(id: "card"))
        }
        duplicate.disappear()

        var outcomes: [MotionOutcome] = []
        try player.play(timeline) { outcomes.append($0) }
        clock.fire(at: 0.25)
        duplicate.appear(id: "card", player: player)
        clock.fire(at: 0.5)
        XCTAssertEqual(outcomes, [.targetLost])
        XCTAssertEqual(card.layer.opacity, 0.25)
        XCTAssertEqual(title.pose.translateY, 8)
        XCTAssertEqual(duplicate.pose, MotionPose())
        duplicate.disappear()

        try player.play(timeline) { outcomes.append($0) }
        clock.fire(at: 0.75)
        title.disappear()
        clock.fire(at: 1)
        XCTAssertEqual(outcomes, [.targetLost, .targetLost])
        XCTAssertEqual(card.layer.opacity, 0.25)

        title.appear(id: "title", player: player)
        try player.play(timeline) { outcomes.append($0) }
        clock.fire(at: 1.5)
        player.unbind("card")
        clock.fire(at: 1.75)
        XCTAssertEqual(outcomes, [.targetLost, .targetLost, .targetLost])
        XCTAssertEqual(title.pose.translateY, 16)
    }

    @MainActor
    func testDocumentSelectsReduceMotionAndUIKitUnbindLeavesSwiftUIRegistered() async throws {
        let clock = MixedTestClock()
        let player = MotionPlayer<String>(clock: clock)
        let title = SwiftUIMotionTargetState<String>()
        title.appear(id: "title", player: player)
        let view = UIView()
        try player.bind(view, to: "title")
        player.unbind("title")

        let source = """
        {
          "version": 1,
          "nodes": [{"type":"track","target":"title","steps":[
            {"duration":1,"effects":[{"property":"translateY","to":32}]}
          ]}],
          "reducedMotionNodes": [{"type":"track","target":"title","steps":[
            {"duration":1,"effects":[{"property":"opacity","from":0,"to":1}]}
          ]}]
        }
        """
        let document = try MotionDocument(data: Data(source.utf8))
        try player.play(document, reduceMotion: true)
        clock.fire(at: 0.5)
        XCTAssertEqual(title.pose.opacity, 0.5)
        XCTAssertEqual(title.pose.translateY, 0)
        player.cancel()

        try player.play(document, reduceMotion: false)
        clock.fire(at: 1)
        XCTAssertEqual(title.pose.opacity, 0.5)
        XCTAssertEqual(title.pose.translateY, 16)
    }
}

@MainActor
private final class MixedTestClock: MotionClock {
    private(set) var now = 0.0
    private(set) var startCount = 0
    private var tick: (@MainActor (Double) -> Void)?

    func start(_ tick: @escaping @MainActor (Double) -> Void) {
        startCount += 1
        self.tick = tick
    }

    func stop() { tick = nil }

    func fire(at time: Double) {
        now = time
        tick?(time)
    }
}
#endif
