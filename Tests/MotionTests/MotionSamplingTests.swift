import XCTest
@testable import Motion

final class MotionSamplingTests: XCTestCase {
    func testBezierUsesTimeAxisAndPresets() {
        let curve = MotionEasing.cubicBezier(x1: 0, y1: 0, x2: 0, y2: 1)
        XCTAssertEqual(curve.value(at: 0.125, duration: 1), 0.5, accuracy: 1e-12)
        XCTAssertLessThan(MotionEasing.easeIn.value(at: 0.5, duration: 1), 0.5)
        XCTAssertGreaterThan(MotionEasing.easeOut.value(at: 0.5, duration: 1), 0.5)
        XCTAssertEqual(MotionEasing.easeInOut.value(at: 0.5, duration: 1), 0.5, accuracy: 1e-12)
    }

    func testSpringUsesSecondsAndHasExactEndpoints() {
        let spring = MotionEasing.spring(dampingRatio: 0, stiffness: 100)
        XCTAssertEqual(spring.value(at: 0.5, duration: .pi / 5), 2, accuracy: 1e-12)
        XCTAssertEqual(spring.value(at: 0.25, duration: 2), spring.value(at: 0.5, duration: 1), accuracy: 1e-12)
        for ratio in [0, 0.5, 1.0.nextDown, 1, 1.0.nextUp, 2, .greatestFiniteMagnitude] {
            let curve = MotionEasing.spring(dampingRatio: ratio, stiffness: 100)
            XCTAssertEqual(curve.value(at: 0, duration: 1), 0)
            XCTAssertEqual(curve.value(at: 1, duration: 1), 1)
            XCTAssertTrue(curve.value(at: 0.5, duration: 1).isFinite)
        }

        let critical = MotionEasing.spring(dampingRatio: 1, stiffness: 4).value(at: 0.5, duration: 1)
        XCTAssertEqual(critical, 1 - 2 * exp(-1), accuracy: 1e-12)
        let overdamped = MotionEasing.spring(dampingRatio: 2, stiffness: 4).value(at: 0.5, duration: 1)
        XCTAssertGreaterThan(overdamped, 0)
        XCTAssertLessThan(overdamped, critical)
    }

    func testColorMixesInPremultipliedLinearSRGB() throws {
        let black = MotionColor(red: 0, green: 0, blue: 0)
        let white = MotionColor(red: 1, green: 1, blue: 1)
        let gray = black.interpolated(to: white, progress: 0.5)
        XCTAssertEqual(gray.red, 0.7353569830524495, accuracy: 1e-13)
        XCTAssertEqual(gray.green, gray.red)
        XCTAssertEqual(gray.blue, gray.red)
        XCTAssertEqual(gray.alpha, 1)

        let transparentRed = MotionColor(red: 1, green: 0, blue: 0, alpha: 0)
        let blue = MotionColor(red: 0, green: 0, blue: 1)
        let timeline = MotionTimeline<Int> {
            MotionNode.track(1) { MotionStep(duration: 1) { .backgroundColor(to: blue) } }
        }
        let sampler = try MotionSchedule(timeline).resolve { _, _ in MotionPose(backgroundColor: transparentRed) }
        XCTAssertEqual(sampler.frame(at: 0)[1]?.pose.backgroundColor, transparentRed)
        let frame = try XCTUnwrap(sampler.frame(at: 0.5)[1])
        XCTAssertEqual(frame.channels, [.backgroundColor])
        XCTAssertFalse(frame.affectsTransform)
        XCTAssertEqual(frame.pose.backgroundColor.red, 0)
        XCTAssertEqual(frame.pose.backgroundColor.green, 0)
        XCTAssertEqual(frame.pose.backgroundColor.blue, 1, accuracy: 1e-13)
        XCTAssertEqual(frame.pose.backgroundColor.alpha, 0.5)
        XCTAssertEqual(sampler.frame(at: 1)[1]?.pose.backgroundColor, blue)
    }

    func testOvershootIsClampedAtOpacityAndColorEndpoints() throws {
        let start = MotionColor(red: 0.25, green: 0, blue: 0, alpha: 0.25)
        let end = MotionColor(red: 0.75, green: 0, blue: 0, alpha: 0.75)
        for control in [-2.0, 3] {
            let timeline = MotionTimeline<Int> {
                MotionNode.track(1) {
                    MotionStep(duration: 1, easing: .cubicBezier(x1: 0, y1: control, x2: 1, y2: control)) {
                        MotionEffect.translateX(from: 0, to: 10)
                        MotionEffect.opacity(from: 0.25, to: 0.75)
                        MotionEffect.backgroundColor(from: start, to: end)
                    }
                }
            }
            let sampler = try MotionSchedule(timeline).resolve { _, _ in MotionPose() }
            let pose = try XCTUnwrap(sampler.frame(at: 0.5)[1]?.pose)
            if control < 0 {
                XCTAssertLessThan(pose.translateX, 0)
                XCTAssertEqual(pose.opacity, 0.25)
                XCTAssertEqual(pose.backgroundColor, start)
            } else {
                XCTAssertGreaterThan(pose.translateX, 10)
                XCTAssertEqual(pose.opacity, 0.75)
                XCTAssertEqual(pose.backgroundColor, end)
            }
            XCTAssertEqual(sampler.frame(at: 1)[1]?.pose, MotionPose(translateX: 10, opacity: 0.75, backgroundColor: end))
        }
    }

    func testFiniteScalarInterpolationAcrossEntireDoubleRange() throws {
        let timeline = MotionTimeline<Int> {
            MotionNode.track(1) {
                MotionStep(duration: 1) { .translateX(from: -.greatestFiniteMagnitude, to: .greatestFiniteMagnitude) }
                MotionStep(duration: 1, easing: .cubicBezier(x1: 0, y1: 3, x2: 1, y2: 3)) {
                    MotionEffect.translateX(to: -.greatestFiniteMagnitude)
                }
            }
        }
        let sampler = try MotionSchedule(timeline).resolve { _, _ in MotionPose() }
        XCTAssertEqual(sampler.frame(at: 0.5)[1]?.pose.translateX, 0)
        XCTAssertEqual(sampler.frame(at: 1.5)[1]?.pose.translateX, -.greatestFiniteMagnitude)
        XCTAssertEqual(sampler.frame(at: 2)[1]?.pose.translateX, -.greatestFiniteMagnitude)
    }
}
