#if os(iOS)
import Foundation
import UIKit
import XCTest
@testable import Motion

final class MotionPlayerTests: XCTestCase {
    @MainActor
    func testStandaloneTrackAndParentTimelineReuseTheViewWithoutAPlayerArgument() async throws {
        let view = UIView()
        var track = Track(view: view) {
            Motion(easing: .linear, duration: 1).opacity(from: 0, to: 1)
        }
        let _: Track<ObjectIdentifier> = track
        let clock = MixedTestClock()
        track.playbackState = TimelinePlaybackState(clock: clock)
        try track.seek(0.25)
        XCTAssertEqual(view.layer.opacity, 0.25)
        try track.play()
        clock.fire(at: 0.25)
        track.pause()
        XCTAssertEqual(track.currentTime, 0.5)
        XCTAssertFalse(track.isPlaying)
        try track.backward.play()
        clock.fire(at: 0.5)
        XCTAssertEqual(view.layer.opacity, 0.25)
        track.cancel()

        let scene = Timeline { track }
        try scene.seek(0.75)
        XCTAssertEqual(view.layer.opacity, 0.75)
        XCTAssertFalse(scene.isPlaying)
    }

    @MainActor
    func testTimelineCanSeekBothKindsAndLosesAPausedBinding() async throws {
        var scene = Timeline {
            Track(target: "card") { Motion(easing: .linear, duration: 1).opacity(from: 0, to: 1) }
            Track(target: "title") { Motion(easing: .linear, duration: 1).translateY(to: 24) }
        }
        let clock = MixedTestClock()
        scene.playbackState = TimelinePlaybackState(clock: clock)
        let view = UIView()
        let title = SwiftUIMotionTargetState<String>()
        try scene.bind(view, to: "card")
        title.appear(id: "title", player: scene.playbackState.player)
        var outcomes: [MotionOutcome] = []
        try scene.backward.play { outcomes.append($0) }
        clock.fire(at: 0.5)
        XCTAssertEqual(title.pose.translateY, 12)
        scene.pause()
        try scene.seek(0.75)
        XCTAssertEqual(view.layer.opacity, 0.75)
        XCTAssertEqual(title.pose.translateY, 0)
        title.disappear()
        XCTAssertEqual(outcomes, [.targetLost])
        XCTAssertThrowsError(try scene.play()) {
            XCTAssertEqual($0 as? MotionError, .missingTarget(id: "title"))
        }
    }

    @MainActor
    func testTemporaryDirectTrackIsRetainedOnlyUntilPlaybackFinishes() async throws {
        let view = UIView()
        let clock = MixedTestClock()
        weak var playback: TimelinePlaybackState<ObjectIdentifier>?

        do {
            var track = Track(view: view) { Motion(duration: 1).opacity(to: 0.5) }
            track.playbackState = TimelinePlaybackState(clock: clock)
            playback = track.playbackState
            try track.play()
        }

        XCTAssertNotNil(playback)
        clock.fire(at: 1)
        XCTAssertEqual(view.layer.opacity, 0.5)
        XCTAssertNil(playback)
    }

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
