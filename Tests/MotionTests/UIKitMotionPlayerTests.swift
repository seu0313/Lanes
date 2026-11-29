#if os(iOS)
import QuartzCore
import UIKit
import XCTest
@testable import Motion

final class UIKitMotionPlayerTests: XCTestCase {
    private typealias Player = UIKitMotionPlayer<Int>

    @MainActor
    func testBindingsAreWeakAndRejectLiveAliasesAndReplacements() async throws {
        let clock = UIKitTestClock()
        let player = Player(clock: clock)
        var view: UIView? = UIView()
        weak var weakView: UIView?
        weakView = view
        let candidate = UIView()

        try player.bind(XCTUnwrap(view), to: 1)
        XCTAssertThrowsError(try player.bind(XCTUnwrap(view), to: 2)) {
            XCTAssertEqual($0 as? Player.BindingError, .viewAlreadyBound)
        }
        XCTAssertThrowsError(try player.bind(candidate, to: 1)) {
            XCTAssertEqual($0 as? Player.BindingError, .idAlreadyBound)
        }

        view = nil
        XCTAssertNil(weakView)
        XCTAssertThrowsError(try player.play(move(to: 30))) {
            XCTAssertEqual($0 as? MotionError, .missingTarget(id: "1"))
        }
        XCTAssertNil(clock.tick)
        try player.bind(candidate, to: 1)
        player.unbind(1)
        try player.bind(candidate, to: 2)
    }

    @MainActor
    func testDeallocatedTargetEndsWholeBatchAndReplacementStaysUntouched() async throws {
        let clock = UIKitTestClock()
        let player = Player(clock: clock)
        let first = UIView()
        var second: UIView? = UIView()
        weak var weakSecond: UIView?
        weakSecond = second
        let replacement = UIView()
        try player.bind(first, to: 1)
        try player.bind(XCTUnwrap(second), to: 2)

        var outcomes: [MotionOutcome] = []
        try player.play(parallelMoves()) { outcomes.append($0) }
        clock.fire(at: 0.25)
        let last = first.layer.transform
        XCTAssertEqual(last.m41, 10, accuracy: 1e-12)

        second = nil
        XCTAssertNil(weakSecond)
        try player.bind(replacement, to: 2)
        clock.fire(at: 0.5)

        XCTAssertEqual(outcomes, [.targetLost])
        XCTAssertNil(clock.tick)
        XCTAssertTrue(CATransform3DEqualToTransform(first.layer.transform, last))
        XCTAssertEqual(replacement.layer.opacity, 1)
    }

    @MainActor
    func testInitialFrameChecksRegistrationsBeforeApplyingAnyValues() async throws {
        let clock = UIKitTestClock()
        let player = Player(clock: clock)
        let first = UIView()
        let second = UIView()
        let replacement = UIView()
        try player.bind(first, to: 1)
        try player.bind(second, to: 2)
        clock.onRead = {
            player.unbind(2)
            do {
                try player.bind(replacement, to: 2)
            } catch {
                XCTFail("Rebinding failed: \(error)")
            }
        }

        var outcomes: [MotionOutcome] = []
        try player.play(parallelMoves(from: 5)) { outcomes.append($0) }
        clock.onRead = nil

        XCTAssertEqual(outcomes, [.targetLost])
        XCTAssertEqual(clock.startCount, 0)
        XCTAssertTrue(CATransform3DIsIdentity(first.layer.transform))
        XCTAssertEqual(second.layer.opacity, 1)
        XCTAssertEqual(replacement.layer.opacity, 1)
    }

    @MainActor
    func testUnbindEndsOnlyRunsUsingThatRegistrationAndCompletionCanReplay() async throws {
        let clock = UIKitTestClock()
        let player = Player(clock: clock)
        let view = UIView()
        let unused = UIView()
        let replacement = UIView()
        try player.bind(view, to: 1)
        try player.bind(unused, to: 2)

        var outcomes: [MotionOutcome] = []
        try player.play(move(to: 40), repeating: .forever) { outcome in
            outcomes.append(outcome)
            XCTAssertNil(clock.tick)
            do {
                try player.bind(replacement, to: 1)
                try player.play(self.move(to: 10)) { outcomes.append($0) }
            } catch {
                XCTFail("Reentrant play failed: \(error)")
            }
        }
        player.unbind(2)
        XCTAssertEqual(outcomes, [])
        clock.fire(at: 0.25)
        let last = view.layer.transform
        XCTAssertEqual(last.m41, 10, accuracy: 1e-12)

        player.unbind(1)
        XCTAssertEqual(outcomes, [.targetLost])
        clock.fire(at: 2)
        XCTAssertEqual(outcomes, [.targetLost, .finished])
        XCTAssertTrue(CATransform3DEqualToTransform(view.layer.transform, last))
        XCTAssertEqual(replacement.layer.transform.m41, 10, accuracy: 1e-12)
    }

    @MainActor
    func testStyleSamplesUseModelBaselinesAndPreserveUnownedLayerPropertiesAndAnimations() async throws {
        let clock = UIKitTestClock()
        let player = Player(clock: clock)
        let view = UIView(frame: CGRect(x: 10, y: 20, width: 120, height: 80))
        let layer = view.layer
        try player.bind(view, to: 1)
        let start = MotionColor(red: 1, green: 0, blue: 0, alpha: 0.5)
        let end = MotionColor(red: 0, green: 0, blue: 1, alpha: 0.25)
        let transform = CATransform3DMakeTranslation(5, 6, 0)
        layer.transform = transform
        layer.opacity = 0.75
        layer.backgroundColor = start.cgColor
        view.isHidden = true
        layer.cornerRadius = 7
        layer.borderWidth = 3
        layer.shadowOpacity = 0.5
        let bounds = layer.bounds
        let position = layer.position
        let animation = CABasicAnimation(keyPath: "borderWidth")
        animation.duration = 60
        layer.add(animation, forKey: "client.borderWidth")

        let timeline = MotionTimeline<Int> {
            MotionNode.track(1) {
                MotionStep(duration: 1) {
                    MotionEffect.opacity(to: 0.25)
                    MotionEffect.backgroundColor(to: end)
                }
            }
        }
        var outcomes: [MotionOutcome] = []
        try player.play(timeline, repeating: .count(2)) { outcomes.append($0) }
        XCTAssertEqual(layer.opacity, 0.75)
        XCTAssertEqual(MotionColor(cgColor: try XCTUnwrap(layer.backgroundColor)), start)
        clock.fire(at: 0.5)
        XCTAssertEqual(layer.opacity, 0.5)
        clock.fire(at: 1)
        XCTAssertEqual(layer.opacity, 0.75)
        clock.fire(at: 3)

        XCTAssertEqual(outcomes, [.finished])
        XCTAssertEqual(layer.opacity, 0.25)
        XCTAssertEqual(MotionColor(cgColor: try XCTUnwrap(layer.backgroundColor)), end)
        XCTAssertTrue(CATransform3DEqualToTransform(layer.transform, transform))
        XCTAssertEqual(layer.cornerRadius, 7)
        XCTAssertEqual(layer.borderWidth, 3)
        XCTAssertEqual(layer.shadowOpacity, 0.5)
        XCTAssertEqual(layer.bounds, bounds)
        XCTAssertEqual(layer.position, position)
        XCTAssertTrue(view.isHidden)
        XCTAssertEqual(layer.animationKeys(), ["client.borderWidth"])
    }

    @MainActor
    func testTransformsUseActualGeometryAndKeepLogicalPoseAndOriginalModelAfterCancel() async throws {
        let clock = UIKitTestClock()
        let player = Player(clock: clock)
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 120, height: 80))
        let layer = view.layer
        try player.bind(view, to: 1)
        let original = CATransform3DMakeScale(2, 3, 1)
        layer.transform = original
        layer.anchorPoint = CGPoint(x: 0.25, y: 0.75)
        layer.opacity = 0.375
        let background = MotionColor(red: 1, green: 0, blue: 0)
        layer.backgroundColor = background.cgColor

        let timeline = MotionTimeline<Int> {
            MotionNode.track(1) {
                MotionStep(duration: 1) {
                    MotionEffect.translateX(to: 12)
                    MotionEffect.rotateY(to: .pi / 2)
                }
            }
        }
        var outcomes: [MotionOutcome] = []
        try player.play(timeline) { outcomes.append($0) }
        clock.fire(at: 0.5)
        let sampled = layer.transform
        let expected = MotionGeometry.projection(
            for: MotionPose(translateX: 6, rotateY: .pi / 4), width: 120, height: 80, pivotX: 0.25, pivotY: 0.75
        )
        XCTAssertTrue(CATransform3DEqualToTransform(sampled, CATransform3DConcat(expected.matrix.caTransform3D, original)))
        player.cancel()
        clock.fire(at: 1)
        XCTAssertTrue(CATransform3DEqualToTransform(layer.transform, sampled))

        layer.bounds.size.width = 200
        try player.play(MotionTimeline { .track(1) { MotionStep(duration: 1) { .translateY(to: 14) } } }) {
            outcomes.append($0)
        }
        clock.fire(at: 1)
        let final = MotionGeometry.projection(
            for: MotionPose(translateX: 6, translateY: 14, rotateY: .pi / 4),
            width: 200, height: 80, pivotX: 0.25, pivotY: 0.75
        )
        XCTAssertTrue(CATransform3DEqualToTransform(layer.transform, CATransform3DConcat(final.matrix.caTransform3D, original)))
        XCTAssertEqual(outcomes, [.cancelled, .finished])
        XCTAssertEqual(layer.anchorPoint, CGPoint(x: 0.25, y: 0.75))
        XCTAssertEqual(layer.bounds.size.width, 200)
        XCTAssertEqual(layer.opacity, 0.375)
        XCTAssertEqual(MotionColor(cgColor: try XCTUnwrap(layer.backgroundColor)), background)
    }

    @MainActor
    func testClippedProjectionRecoversWithoutOwningClientVisibilityOrOpacity() async throws {
        let clock = UIKitTestClock()
        let player = Player(clock: clock)
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 120, height: 80))
        let layer = view.layer
        try player.bind(view, to: 1)
        layer.opacity = 0.75
        let collapse = CATransform3DMakeScale(0, 0, 0)

        try player.play(MotionTimeline { .track(1) { MotionStep(duration: 1) { .translateZ(to: 1_000) } } })
        clock.fire(at: 1)
        XCTAssertTrue(CATransform3DEqualToTransform(layer.transform, collapse))
        XCTAssertFalse(view.isHidden)
        XCTAssertEqual(layer.opacity, 0.75)

        view.isHidden = true
        layer.opacity = 0
        try player.play(MotionTimeline { .track(1) { MotionStep(duration: 1) { .translateZ(to: 0) } } })
        XCTAssertTrue(CATransform3DEqualToTransform(layer.transform, collapse))
        clock.fire(at: 1)
        XCTAssertTrue(CATransform3DEqualToTransform(layer.transform, MotionGeometry.projection(
            for: MotionPose(), width: 120, height: 80
        ).matrix.caTransform3D))
        XCTAssertTrue(view.isHidden)
        XCTAssertEqual(layer.opacity, 0)
    }

    @MainActor
    func testClockDoesNotRetainPlayerDuringPlayback() async throws {
        let clock = UIKitTestClock()
        var player: Player? = Player(clock: clock)
        weak var weakPlayer: Player?
        weakPlayer = player
        let view = UIView()
        try player?.bind(view, to: 1)
        try player?.play(move(to: 50), repeating: .forever)
        let last = view.layer.transform
        XCTAssertNotNil(clock.tick)

        player = nil
        XCTAssertNil(weakPlayer)
        clock.fire(at: 0.5)
        XCTAssertTrue(CATransform3DEqualToTransform(view.layer.transform, last))
    }

    private func move(to x: Double) -> MotionTimeline<Int> {
        MotionTimeline { .track(1) { MotionStep(duration: 1) { .translateX(to: x) } } }
    }

    private func parallelMoves(from x: Double? = nil) -> MotionTimeline<Int> {
        MotionTimeline {
            MotionNode.parallel {
                MotionNode.track(1) { MotionStep(duration: 1) { .translateX(from: x, to: 40) } }
                MotionNode.track(2) { MotionStep(duration: 1) { .opacity(from: 0.75, to: 0.5) } }
            }
        }
    }
}

@MainActor
private final class UIKitTestClock: MotionClock {
    var onRead: (@MainActor () -> Void)?
    private(set) var startCount = 0
    private(set) var tick: (@MainActor (Double) -> Void)?

    var now: Double {
        onRead?()
        return 0
    }

    func start(_ tick: @escaping @MainActor (Double) -> Void) {
        startCount += 1
        self.tick = tick
    }

    func stop() {
        tick = nil
    }

    func fire(at time: Double) {
        tick?(time)
    }
}
#endif
