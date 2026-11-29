#if os(iOS)
import Combine
import SwiftUI
import XCTest
@testable import Motion

final class SwiftUIMotionPlayerTests: XCTestCase {
    @MainActor
    func testMountCancelReplayAndRemount() async throws {
        let clock = SwiftUITestClock()
        let player = SwiftUIMotionPlayer<Int>(clock: clock)
        let target = SwiftUIMotionTargetState<Int>()
        let untouched = SwiftUIMotionTargetState<Int>()
        let tint = MotionColor(red: 0.25, green: 0.5, blue: 0.75)
        let timeline = MotionTimeline<Int> {
            .track(1) {
                MotionStep(duration: 1) {
                    MotionEffect.translateX(to: 24)
                    MotionEffect.rotateZ(to: .pi)
                    MotionEffect.opacity(to: 0.5)
                    MotionEffect.backgroundColor(to: tint)
                }
            }
        }

        XCTAssertThrowsError(try player.play(timeline)) {
            XCTAssertEqual($0 as? MotionError, .missingTarget(id: "1"))
        }
        XCTAssertEqual(clock.readCount, 0)
        target.appear(id: 1, player: player)
        target.appear(id: 1, player: player)
        untouched.appear(id: 2, player: player)
        XCTAssertEqual(target.pose, MotionPose())

        var notifications = 0
        let observation = untouched.objectWillChange.sink { notifications += 1 }
        defer { observation.cancel() }
        var outcomes: [MotionOutcome] = []
        try player.play(timeline) { outcomes.append($0) }
        clock.fire(at: 0.5)
        XCTAssertEqual(target.pose.translateX, 12)
        XCTAssertEqual(target.pose.rotateZ, .pi / 2)
        XCTAssertEqual(target.pose.opacity, 0.75)
        XCTAssertEqual(target.pose.backgroundColor.alpha, 0.5)
        let cancelled = target.pose
        player.cancel()
        clock.fire(at: 0.75)
        XCTAssertEqual(target.pose, cancelled)
        XCTAssertEqual(outcomes, [.cancelled])

        try player.play(move(1, to: 32), repeating: .count(2)) { outcomes.append($0) }
        clock.fire(at: 1.75)
        XCTAssertEqual(target.pose, cancelled)
        clock.fire(at: 10)
        var finished = cancelled
        finished.translateX = 32
        XCTAssertEqual(target.pose, finished)
        XCTAssertEqual(outcomes, [.cancelled, .finished])
        XCTAssertEqual(notifications, 0)

        target.disappear()
        XCTAssertThrowsError(try player.play(timeline)) {
            XCTAssertEqual($0 as? MotionError, .missingTarget(id: "1"))
        }
        target.appear(id: 1, player: player)
        XCTAssertEqual(target.pose, MotionPose())
        try player.play(timeline) { outcomes.append($0) }
        clock.fire(at: 11)
        XCTAssertEqual(target.pose, MotionPose(translateX: 24, rotateZ: .pi, opacity: 0.5, backgroundColor: tint))
        XCTAssertEqual(outcomes, [.cancelled, .finished, .finished])
    }

    @MainActor
    func testDuplicateIDsAreUnavailableAndCauseActiveTargetLoss() async throws {
        let clock = SwiftUITestClock()
        let player = SwiftUIMotionPlayer<Int>(clock: clock)
        let first = SwiftUIMotionTargetState<Int>()
        let duplicate = SwiftUIMotionTargetState<Int>()
        first.appear(id: 1, player: player)
        duplicate.appear(id: 1, player: player)
        XCTAssertThrowsError(try player.play(move(1, to: 20))) {
            XCTAssertEqual($0 as? MotionError, .missingTarget(id: "1"))
        }
        XCTAssertEqual(clock.readCount, 0)

        duplicate.disappear()
        var outcomes: [MotionOutcome] = []
        try player.play(move(1, to: 20)) { outcomes.append($0) }
        clock.fire(at: 0.5)
        duplicate.appear(id: 1, player: player)
        XCTAssertEqual(outcomes, [.targetLost])
        XCTAssertEqual(first.pose.translateX, 10)
        XCTAssertEqual(duplicate.pose, MotionPose())

        first.disappear()
        try player.play(move(1, to: 21)) { outcomes.append($0) }
        first.disappear()
        clock.fire(at: 1.5)
        XCTAssertEqual(duplicate.pose.translateX, 21)
        XCTAssertEqual(outcomes, [.targetLost, .finished])
    }

    @MainActor
    func testPendingTargetDisappearanceFreezesOtherTargetsAndStaleTick() async throws {
        let clock = SwiftUITestClock()
        let player = SwiftUIMotionPlayer<Int>(clock: clock)
        let first = SwiftUIMotionTargetState<Int>()
        let pending = SwiftUIMotionTargetState<Int>()
        first.appear(id: 1, player: player)
        pending.appear(id: 2, player: player)
        let sequence = MotionTimeline<Int> {
            MotionNode.track(1) { MotionStep(duration: 1) { .translateX(to: 8) } }
            MotionNode.track(2) { MotionStep(duration: 1) { .translateX(from: 4, to: 12) } }
        }
        var outcomes: [MotionOutcome] = []
        try player.play(sequence) { outcomes.append($0) }
        let staleTick = try XCTUnwrap(clock.handler)
        clock.fire(at: 0.5)
        XCTAssertEqual(first.pose.translateX, 4)
        XCTAssertEqual(pending.pose, MotionPose())
        pending.disappear()
        XCTAssertEqual(outcomes, [.targetLost])

        let replacement = SwiftUIMotionTargetState<Int>()
        replacement.appear(id: 2, player: player)
        try player.play(sequence) { outcomes.append($0) }
        pending.disappear()
        staleTick(20)
        XCTAssertEqual(first.pose.translateX, 4)
        XCTAssertEqual(replacement.pose, MotionPose())
        clock.fire(at: 2.5)
        XCTAssertEqual(first.pose.translateX, 8)
        XCTAssertEqual(replacement.pose.translateX, 12)
        XCTAssertEqual(outcomes, [.targetLost, .finished])
    }

    @MainActor
    func testChangingIDOrPlayerRebindsTheMountedTargetBeforeCompletingLostRun() async throws {
        let clock = SwiftUITestClock()
        let player = SwiftUIMotionPlayer<Int>(clock: clock)
        let otherClock = SwiftUITestClock()
        let otherPlayer = SwiftUIMotionPlayer<Int>(clock: otherClock)
        let target = SwiftUIMotionTargetState<Int>()
        target.update(id: 1, player: player)
        XCTAssertThrowsError(try player.play(move(1, to: 6))) {
            XCTAssertEqual($0 as? MotionError, .missingTarget(id: "1"))
        }
        target.appear(id: 1, player: player)
        let newTimeline = move(2, to: 12)
        var outcomes: [MotionOutcome] = []
        try player.play(move(1, to: 6)) { outcome in
            outcomes.append(outcome)
            do {
                try player.play(newTimeline) { outcomes.append($0) }
            } catch {
                XCTFail("Playing the new ID during completion failed: \(error)")
            }
        }
        clock.fire(at: 0.5)
        target.update(id: 1, player: player)
        XCTAssertTrue(outcomes.isEmpty)
        target.update(id: 2, player: player)
        XCTAssertEqual(outcomes, [.targetLost])
        XCTAssertEqual(target.pose.translateX, 3)
        clock.fire(at: 1.5)
        XCTAssertEqual(outcomes, [.targetLost, .finished])
        XCTAssertEqual(target.pose.translateX, 12)

        try player.play(move(2, to: 24)) { outcomes.append($0) }
        clock.fire(at: 2)
        target.update(id: 2, player: otherPlayer)
        XCTAssertEqual(outcomes, [.targetLost, .finished, .targetLost])
        XCTAssertThrowsError(try player.play(move(2, to: 24))) {
            XCTAssertEqual($0 as? MotionError, .missingTarget(id: "2"))
        }
        try otherPlayer.play(move(2, to: 30)) { outcomes.append($0) }
        XCTAssertEqual(target.pose.translateX, 18)
        otherClock.fire(at: 1)
        XCTAssertEqual(target.pose.translateX, 30)
        XCTAssertEqual(outcomes, [.targetLost, .finished, .targetLost, .finished])
    }

    @MainActor
    func testNewMountCannotReceiveAnInitialFrameBoundToAnOldToken() async throws {
        let clock = SwiftUITestClock()
        let player = SwiftUIMotionPlayer<Int>(clock: clock)
        let first = SwiftUIMotionTargetState<Int>()
        let remounted = SwiftUIMotionTargetState<Int>()
        first.appear(id: 1, player: player)
        remounted.appear(id: 2, player: player)
        clock.onRead = {
            remounted.disappear()
            remounted.appear(id: 2, player: player)
        }

        let parallel = MotionTimeline<Int> {
            .parallel {
                MotionNode.track(1) { MotionStep(duration: 1) { .translateX(from: 10, to: 20) } }
                MotionNode.track(2) { MotionStep(duration: 1) { .translateX(from: 11, to: 21) } }
            }
        }
        var outcomes: [MotionOutcome] = []
        try player.play(parallel) { outcomes.append($0) }
        XCTAssertEqual(outcomes, [.targetLost])
        XCTAssertNil(clock.handler)
        XCTAssertEqual(first.pose, MotionPose())
        XCTAssertEqual(remounted.pose, MotionPose())

        try player.play(parallel)
        XCTAssertEqual(first.pose.translateX, 10)
        XCTAssertEqual(remounted.pose.translateX, 11)
        clock.fire(at: 1)
        XCTAssertEqual(first.pose.translateX, 20)
        XCTAssertEqual(remounted.pose.translateX, 21)
    }

    @MainActor
    func testProjectionUsesCurrentBoundsAndMasksWithoutChangingSampledOpacity() async throws {
        let clock = SwiftUITestClock()
        let player = SwiftUIMotionPlayer<Int>(clock: clock)
        let target = SwiftUIMotionTargetState<Int>()
        target.appear(id: 1, player: player)
        try player.play(MotionTimeline {
            .track(1) {
                MotionStep(duration: 1) {
                    MotionEffect.rotateY(to: .pi / 2)
                    MotionEffect.translateZ(to: 760)
                    MotionEffect.opacity(to: 0.5)
                }
                MotionStep(duration: 1) {
                    MotionEffect.translateZ(to: 0)
                    MotionEffect.opacity(to: 0.25)
                }
            }
        })

        clock.fire(at: 1)
        let effect = SwiftUIMotionGeometryEffect(pose: target.pose)
        let wide = CGSize(width: 120, height: 80)
        let narrow = CGSize(width: 60, height: 80)
        XCTAssertFalse(effect.projection(for: wide).isVisible)
        XCTAssertTrue(effect.effectValue(size: wide).isIdentity)
        XCTAssertTrue(effect.projection(for: narrow).isVisible)
        XCTAssertFalse(effect.effectValue(size: narrow).isIdentity)
        XCTAssertEqual(target.pose.opacity, 0.5)

        clock.fire(at: 1.5)
        let visible = SwiftUIMotionGeometryEffect(pose: target.pose)
        XCTAssertTrue(visible.projection(for: wide).isVisible)
        XCTAssertEqual(target.pose.opacity, 0.375)
        clock.fire(at: 2)
        XCTAssertEqual(target.pose.opacity, 0.25)
    }

    @MainActor
    func testPlaneCoordinatesAgreeWithCenteredLayerProjection() async {
        let size = CGSize(width: 120, height: 80)
        let pose = MotionPose(translateX: 12, translateY: -9, translateZ: 45, scaleX: 1.2, rotateX: 0.37, rotateY: -0.58)
        let transform = SwiftUIMotionGeometryEffect(pose: pose).effectValue(size: size)
        let centered = MotionGeometry.projection(for: pose, width: 120, height: 80).matrix

        for x in [0.0, 60.0, 120.0] {
            for y in [0.0, 40.0, 80.0] {
                let point = centered.transform(SIMD4(x - 60, y - 40, 0, 1))
                let w = x * Double(transform.m13) + y * Double(transform.m23) + Double(transform.m33)
                let projectedX = (x * Double(transform.m11) + y * Double(transform.m21) + Double(transform.m31)) / w
                let projectedY = (x * Double(transform.m12) + y * Double(transform.m22) + Double(transform.m32)) / w
                XCTAssertEqual(projectedX, point.x / point.w + 60, accuracy: 1e-10)
                XCTAssertEqual(projectedY, point.y / point.w + 40, accuracy: 1e-10)
            }
        }
    }

    @MainActor
    func testRegistryAndSessionDoNotKeepTheirOwnersAlive() async throws {
        let clock = SwiftUITestClock()
        let target = SwiftUIMotionTargetState<Int>()
        weak var releasedPlayer: SwiftUIMotionPlayer<Int>?
        do {
            let player = SwiftUIMotionPlayer<Int>(clock: clock)
            releasedPlayer = player
            target.appear(id: 1, player: player)
            try player.play(move(1, to: 12))
        }
        XCTAssertNil(releasedPlayer)
        clock.fire(at: 1)
        XCTAssertEqual(target.pose, MotionPose())

        let player = SwiftUIMotionPlayer<Int>(clock: clock)
        var outcomes: [MotionOutcome] = []
        weak var releasedTarget: SwiftUIMotionTargetState<Int>?
        do {
            let mounted = SwiftUIMotionTargetState<Int>()
            releasedTarget = mounted
            mounted.appear(id: 1, player: player)
            try player.play(move(1, to: 12)) { outcomes.append($0) }
            withExtendedLifetime(mounted) {}
        }
        XCTAssertNil(releasedTarget)
        clock.fire(at: 1.5)
        XCTAssertEqual(outcomes, [.targetLost])
    }

    private func move(_ id: Int, to end: Double) -> MotionTimeline<Int> {
        MotionTimeline { .track(id) { MotionStep(duration: 1) { .translateX(to: end) } } }
    }
}

@MainActor
private final class SwiftUITestClock: MotionClock {
    private var time = 0.0
    private(set) var readCount = 0
    private(set) var handler: (@MainActor (Double) -> Void)?
    var onRead: (@MainActor () -> Void)?

    var now: Double {
        readCount += 1
        let onRead = self.onRead
        self.onRead = nil
        onRead?()
        return time
    }

    func start(_ tick: @escaping @MainActor (Double) -> Void) {
        handler = tick
    }

    func stop() {
        handler = nil
    }

    func fire(at time: Double) {
        self.time = time
        handler?(time)
    }
}
#endif
