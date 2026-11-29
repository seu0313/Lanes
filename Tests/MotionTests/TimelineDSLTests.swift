import XCTest
@testable import Motion

final class TimelineDSLTests: XCTestCase {
    func testTimelineGroupsAndTrackCountsShareOneSchedule() throws {
        let timeline = Timeline(playback: .serial) {
            Track(target: "card", playCount: 2) {
                Motion(easing: .linear, duration: 0.5)
                    .translateX(to: 24)
                    .scale(to: 2)
                Motion(duration: 0.25)
            }
            Timeline(playback: .parallel) {
                Track(target: "card") { Motion(easing: .linear, duration: 0.5).translateX(to: 32) }
                Timeline(playback: .stagger(delay: 0.125)) {
                    Track(target: "title") { Motion(easing: .linear, duration: 0.25).opacity(from: 0) }
                    Track(target: "action") { Motion(easing: .linear, duration: 0.25).translateY(from: 24) }
                }
            }
        }
        let schedule = try MotionSchedule(timeline)
        XCTAssertEqual(schedule.duration, 2)
        let sampler = try schedule.resolve { _, _ in MotionPose(translateX: 8) }

        XCTAssertEqual(sampler.frame(at: 0.25)["card"]?.pose.translateX, 16)
        XCTAssertEqual(sampler.frame(at: 0.25)["card"]?.pose.scaleZ, 1.5)
        XCTAssertEqual(sampler.frame(at: 0.625)["card"]?.pose.translateX, 24)
        XCTAssertEqual(sampler.frame(at: 0.75)["card"]?.pose.translateX, 8)
        XCTAssertEqual(sampler.frame(at: 1)["card"]?.pose.translateX, 16)
        XCTAssertEqual(sampler.frame(at: 1.5)["card"]?.pose.translateX, 24)
        XCTAssertEqual(sampler.frame(at: 1.625)["title"]?.pose.opacity, 0.5)
        XCTAssertEqual(sampler.frame(at: 1.625)["action"]?.pose.translateY, 24)
        XCTAssertEqual(sampler.frame(at: 2)["card"]?.pose.translateX, 32)
        XCTAssertEqual(sampler.frame(at: 2)["action"]?.pose.translateY, 0)
    }

    func testFromOnlyReturnsToTheInheritedValueAndTimelinesRemainValues() throws {
        let movement = Motion(easing: .linear, duration: 1).translateX(from: -10)
        let highlighted = movement.opacity(from: 0)
        let timeline = Timeline {
            Track(target: "icon") {
                Motion(duration: 0.25).translateX(to: 20)
                movement
                highlighted
            }
        }
        let sampler = try MotionSchedule(timeline).resolve { _, _ in MotionPose() }
        XCTAssertEqual(sampler.frame(at: 0.75)["icon"]?.pose.translateX, 5)
        XCTAssertEqual(sampler.frame(at: 0.75)["icon"]?.pose.opacity, 1)
        XCTAssertEqual(sampler.frame(at: 1.25)["icon"]?.pose.opacity, 0)
        XCTAssertEqual(sampler.frame(at: 2.25)["icon"]?.pose.translateX, 20)
        XCTAssertEqual(sampler.frame(at: 2.25)["icon"]?.pose.opacity, 1)
    }

    func testLongRepeatsAndExactBoundariesAtNonzeroOffsets() throws {
        let timeline = Timeline {
            Track(target: "icon") { Motion(duration: 0.18) }
            Track(target: "icon", playCount: 1_000_000_000) {
                Motion(easing: .linear, duration: 0.7).translateX(to: 32)
            }
        }
        let schedule = try MotionSchedule(timeline)
        let sampler = try schedule.resolve { _, _ in MotionPose() }
        let boundary = 0.18 + 0.7
        XCTAssertEqual(sampler.frame(at: boundary)["icon"]?.pose.translateX, 0)
        XCTAssertEqual(try XCTUnwrap(sampler.frame(at: boundary + 0.35)["icon"]).pose.translateX, 16, accuracy: 1e-12)
        XCTAssertEqual(sampler.frame(at: schedule.duration)["icon"]?.pose.translateX, 32)
        XCTAssertEqual(schedule.duration, 700_000_000.18, accuracy: 1e-6)
    }

    func testDSLUsesExistingValidationForCountsAndChannels() {
        XCTAssertThrowsError(try Timeline {
            Track(target: "icon", playCount: 0) { Motion().opacity(to: 0) }
        }.duration()) {
            XCTAssertEqual($0 as? MotionError, .invalidRepeatCount(0))
        }
        XCTAssertThrowsError(try Timeline {
            Track(target: "icon", playCount: Int.max) { Motion(duration: 1).opacity(to: 0) }
        }.duration()) {
            XCTAssertEqual($0 as? MotionError, .timingOverflow)
        }
        XCTAssertThrowsError(try Timeline {
            Track(target: "icon", playCount: 2) { Motion().scale(to: 2).scaleX(to: 3) }
        }.duration()) {
            XCTAssertEqual($0 as? MotionError, .overlap(id: "icon", channel: "scaleX", previousEnd: 0.3, nextStart: 0))
        }
        XCTAssertThrowsError(try Timeline(playback: .parallel) {
            Track(target: "icon", playCount: 2) {
                Motion(duration: 1).opacity(to: 0)
                Motion(duration: 1)
            }
            Track(target: "icon") {
                Motion(duration: 1)
                Motion(duration: 1).opacity(to: 1)
            }
        }.duration()) {
            XCTAssertEqual($0 as? MotionError, .overlap(id: "icon", channel: "opacity", previousEnd: 4, nextStart: 1))
        }
        XCTAssertThrowsError(try Timeline {
            Track(target: "icon") { Motion().opacity() }
        }.duration()) {
            XCTAssertEqual($0 as? MotionError, .invalidEffectValue(id: "icon", channel: "opacity", endpoint: "from/to"))
        }
    }
}
