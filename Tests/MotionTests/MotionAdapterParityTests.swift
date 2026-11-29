#if os(iOS)
import QuartzCore
import SwiftUI
import UIKit
import XCTest
@testable import Motion

final class MotionAdapterParityTests: XCTestCase {
    @MainActor
    func testSameTimelineProducesMatchingPlanarGeometryAndStyle() async throws {
        let uiKitClock = AdapterParityClock()
        let swiftUIClock = AdapterParityClock()
        let uiKitPlayer = UIKitMotionPlayer<Int>(clock: uiKitClock)
        let swiftUIPlayer = SwiftUIMotionPlayer<Int>(clock: swiftUIClock)
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 120, height: 80))
        let swiftUITarget = SwiftUIMotionTargetState<Int>()
        try uiKitPlayer.bind(view, to: 1)
        swiftUITarget.appear(id: 1, player: swiftUIPlayer)

        let startColor = MotionColor(red: 1, green: 0.2, blue: 0, alpha: 0.25)
        let endColor = MotionColor(red: 0, green: 0.4, blue: 1, alpha: 0.75)
        let timeline = MotionTimeline<Int> {
            .track(1) {
                MotionStep(duration: 1, easing: .easeInOut) {
                    MotionEffect.translateX(to: 16)
                    MotionEffect.translateY(to: -12)
                    MotionEffect.translateZ(to: 90)
                    MotionEffect.rotateX(to: 0.4)
                    MotionEffect.rotateY(to: -0.6)
                    MotionEffect.rotateZ(to: 0.25)
                    MotionEffect.scaleX(to: 1.2)
                    MotionEffect.scaleY(to: 0.9)
                    MotionEffect.scaleZ(to: 1.4)
                    MotionEffect.opacity(from: 1, to: 0.4)
                    MotionEffect.backgroundColor(from: startColor, to: endColor)
                }
            }
        }

        var uiKitOutcomes: [MotionOutcome] = []
        var swiftUIOutcomes: [MotionOutcome] = []
        try uiKitPlayer.play(timeline, repeating: .count(2)) { uiKitOutcomes.append($0) }
        try swiftUIPlayer.play(timeline, repeating: .count(2)) { swiftUIOutcomes.append($0) }

        for time in [0.0, 0.2, 0.65, 1.0, 1.25, 2.1] {
            uiKitClock.fire(at: time)
            swiftUIClock.fire(at: time)
            try assertEqualRendering(layer: view.layer, swiftUIPose: swiftUITarget.pose)
        }

        XCTAssertEqual(uiKitOutcomes, [.finished])
        XCTAssertEqual(swiftUIOutcomes, [.finished])
        XCTAssertEqual(swiftUITarget.pose.translateZ, 90)
        XCTAssertEqual(swiftUITarget.pose.scaleZ, 1.4)
        XCTAssertEqual(swiftUITarget.pose.backgroundColor, endColor)
    }

    @MainActor
    private func assertEqualRendering(layer: CALayer, swiftUIPose: MotionPose) throws {
        let size = layer.bounds.size
        let transform = layer.transform
        let swiftUI = SwiftUIMotionGeometryEffect(pose: swiftUIPose).effectValue(size: size)
        let midX = size.width / 2
        let midY = size.height / 2

        for x in [0, size.width] {
            for y in [0, size.height] {
                let centeredX = x - midX
                let centeredY = y - midY
                let layerW = centeredX * transform.m14 + centeredY * transform.m24 + transform.m44
                let layerX = (centeredX * transform.m11 + centeredY * transform.m21 + transform.m41) / layerW + midX
                let layerY = (centeredX * transform.m12 + centeredY * transform.m22 + transform.m42) / layerW + midY
                let swiftUIW = x * swiftUI.m13 + y * swiftUI.m23 + swiftUI.m33
                XCTAssertEqual((x * swiftUI.m11 + y * swiftUI.m21 + swiftUI.m31) / swiftUIW, layerX, accuracy: 1e-8)
                XCTAssertEqual((x * swiftUI.m12 + y * swiftUI.m22 + swiftUI.m32) / swiftUIW, layerY, accuracy: 1e-8)
            }
        }

        XCTAssertEqual(Double(layer.opacity), swiftUIPose.opacity, accuracy: 1e-6)
        let layerColor = try XCTUnwrap(MotionColor(cgColor: XCTUnwrap(layer.backgroundColor)))
        let expected = swiftUIPose.backgroundColor
        XCTAssertEqual(layerColor.red, expected.red, accuracy: 1e-6)
        XCTAssertEqual(layerColor.green, expected.green, accuracy: 1e-6)
        XCTAssertEqual(layerColor.blue, expected.blue, accuracy: 1e-6)
        XCTAssertEqual(layerColor.alpha, expected.alpha, accuracy: 1e-6)
    }
}

@MainActor
private final class AdapterParityClock: MotionClock {
    var now: Double { 0 }
    private var tick: (@MainActor (Double) -> Void)?

    func start(_ tick: @escaping @MainActor (Double) -> Void) {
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
