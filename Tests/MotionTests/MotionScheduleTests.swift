import XCTest
@testable import Motion

final class MotionScheduleTests: XCTestCase {
    func testNestedGroupsAndBuilders() throws {
        let includeLast = true
        let timeline = MotionTimeline<String> {
            MotionNode.serial {
                MotionNode.track("start") {
                    MotionStep(duration: 1) { .translateY(to: 10) }
                }
                MotionNode.parallel {
                    MotionNode.track("parallel") {
                        for _ in 0..<2 {
                            MotionStep(duration: 1) { .opacity(to: 0.5) }
                        }
                    }
                    MotionNode.stagger(delay: 0.5) {
                        for id in ["first", "second"] {
                            MotionNode.track(id) {
                                MotionStep(duration: id == "first" ? 2 : 3) {
                                    for effect in [MotionEffect.translateX(to: 5), .translateZ(to: 6)] {
                                        effect
                                    }
                                    if id == "first" {
                                        MotionEffect.scale(to: 2)
                                    } else {
                                        MotionEffect.rotateZ(to: .pi)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            if includeLast {
                MotionNode.track("last") {
                    if includeLast {
                        MotionStep(duration: 0.5) { .translateY(to: 15) }
                    } else {
                        MotionStep(duration: 5) { .rotateY(to: .pi) }
                    }
                }
            }
        }

        let schedule = try MotionSchedule(timeline)
        XCTAssertEqual(schedule.duration, 5)
        XCTAssertEqual(schedule.targetIDs, ["start", "parallel", "first", "second", "last"])
        let sampler = try schedule.resolve { _, _ in MotionPose() }
        let frame = sampler.frame(at: 2)
        XCTAssertEqual(frame["parallel"]?.pose.opacity, 0.5)
        XCTAssertEqual(frame["first"]?.pose.translateX, 2.5)
        XCTAssertEqual(try XCTUnwrap(frame["second"]).pose.translateX, 5 / 6, accuracy: 1e-12)
        XCTAssertEqual(frame["last"]?.pose.translateY, 0)
    }

    func testDisjointChannelsAndTargetsCanRunTogether() throws {
        let timeline = MotionTimeline<String> {
            MotionNode.parallel {
                MotionNode.track("one") { MotionStep(duration: 1) { .scaleX(to: 4) } }
                MotionNode.track("one") { MotionStep(duration: 2) { .scaleY(to: 5) } }
                MotionNode.track("two") { MotionStep(duration: 1) { .scaleX(to: 6) } }
            }
        }
        let schedule = try MotionSchedule(timeline)
        XCTAssertEqual(schedule.duration, 2)
        let frame = try schedule.resolve { _, _ in MotionPose() }.frame(at: 1)
        XCTAssertEqual(frame["one"]?.pose, MotionPose(scaleX: 4, scaleY: 3))
        XCTAssertEqual(frame["two"]?.pose, MotionPose(scaleX: 6))
    }

    func testHalfOpenIntervalsResolveEarlierEndpointDespiteTraversalOrder() throws {
        let timeline = MotionTimeline<Int> {
            MotionNode.parallel {
                MotionNode.track(0) {
                    MotionStep(duration: 2) {}
                    MotionStep(duration: 1) { .scale(to: 10) }
                }
                MotionNode.track(0) {
                    MotionStep(duration: 2) { .scaleX(from: 6, to: 8) }
                }
            }
        }
        let sampler = try MotionSchedule(timeline).resolve { _, _ in MotionPose(scaleY: 4) }
        XCTAssertEqual(sampler.frame(at: 2)[0]?.pose, MotionPose(scaleX: 8, scaleY: 4))
        XCTAssertEqual(sampler.frame(at: 2.5)[0]?.pose, MotionPose(scaleX: 9, scaleY: 7, scaleZ: 5.5))
        XCTAssertEqual(sampler.frame(at: 3)[0]?.pose, MotionPose(scaleX: 10, scaleY: 10, scaleZ: 10))
    }

    func testUniformScaleConflictAndDuplicateEffect() {
        let overlap = MotionTimeline<Int> {
            MotionNode.stagger(delay: 0.5) {
                MotionNode.track(1) { MotionStep(duration: 1) { .scale(to: 2) } }
                MotionNode.track(1) { MotionStep(duration: 1) { .scaleZ(to: 3) } }
            }
        }
        XCTAssertThrowsError(try overlap.duration()) {
            XCTAssertEqual($0 as? MotionError, .overlap(id: "1", channel: "scaleZ", previousEnd: 1, nextStart: 0.5))
        }

        XCTAssertThrowsError(try singleStep {
            MotionEffect.translateY(to: 1)
            MotionEffect.translateY(to: 2)
        }.duration()) {
            XCTAssertEqual($0 as? MotionError, .overlap(id: "subject", channel: "translateY", previousEnd: 1, nextStart: 0))
        }
    }

    func testGapsAndAffectedChannels() throws {
        let timeline = MotionTimeline<Int> {
            MotionNode.track(1) {
                MotionStep(duration: 1) {}
                MotionStep(duration: 2) { .translateY(from: 5, to: 9) }
                MotionStep(duration: 1) {}
                MotionStep(duration: 1) { .translateY(to: 11) }
                MotionStep(duration: 1) {}
            }
            MotionNode.track(2) {}
        }
        let schedule = try MotionSchedule(timeline)
        XCTAssertEqual(schedule.duration, 6)
        XCTAssertEqual(schedule.targetIDs, [1])
        var captured: [Int] = []
        let sampler = try schedule.resolve { id, channels in
            XCTAssertEqual(channels, [.translateY])
            captured.append(id)
            return MotionPose(translateY: 2, opacity: 0.75)
        }
        XCTAssertEqual(captured, [1])
        let expected: [(Double, Double)] = [(0, 2), (0.5, 2), (1, 5), (2, 7), (3, 9), (3.75, 9), (4.5, 10), (6, 11)]
        for (time, value) in expected {
            let frame = try XCTUnwrap(sampler.frame(at: time)[1])
            XCTAssertEqual(frame.pose.translateY, value)
            XCTAssertEqual(frame.channels, [.translateY])
            XCTAssertTrue(frame.affectsTransform)
            var livePose = MotionPose(translateX: 3, scaleZ: -2, opacity: 0.25)
            livePose.apply(frame)
            XCTAssertEqual(livePose, MotionPose(translateX: 3, translateY: value, scaleZ: -2, opacity: 0.25))
        }
    }

    func testEmptyGroupsAndStaggerDuration() throws {
        XCTAssertEqual(try MotionTimeline<Int> {}.duration(), 0)
        XCTAssertEqual(try MotionTimeline<Int> {
            MotionNode.serial {}
            MotionNode.parallel {}
            MotionNode.track(0) {}
            MotionNode.stagger(delay: 8) {}
        }.duration(), 0)
        XCTAssertEqual(try MotionTimeline<Int> {
            MotionNode.stagger(delay: 2) {
                MotionNode.track(0) { MotionStep(duration: 3) { .scale(to: 0) } }
                MotionNode.serial {}
                MotionNode.track(1) { MotionStep(duration: 1) { .scale(to: -1) } }
            }
        }.duration(), 5)
        XCTAssertEqual(try MotionTimeline<Int> {
            MotionNode.stagger(delay: 2) {
                MotionNode.parallel {}
                MotionNode.serial {}
            }
        }.duration(), 2)
    }

    func testValidationOfDurationsDelaysAndEasing() {
        for duration in [0, -1, Double.infinity, .nan] {
            XCTAssertThrowsError(try singleStep(duration: duration) {}.duration()) {
                guard case MotionError.invalidStepDuration = $0 else { return XCTFail("Unexpected error \($0)") }
            }
        }
        for delay in [-1, Double.infinity, .nan] {
            XCTAssertThrowsError(try MotionTimeline<Int> { .stagger(delay: delay) {} }.duration()) {
                guard case MotionError.invalidStaggerDelay = $0 else { return XCTFail("Unexpected error \($0)") }
            }
        }
        let invalidEasings: [MotionEasing] = [
            .cubicBezier(x1: -1, y1: 0, x2: 1, y2: 0), .cubicBezier(x1: 0, y1: .infinity, x2: 1, y2: 0),
            .spring(dampingRatio: -0.5, stiffness: 200), .spring(dampingRatio: 1, stiffness: 0),
            .spring(dampingRatio: .infinity, stiffness: 1),
        ]
        for easing in invalidEasings {
            XCTAssertThrowsError(try singleStep(easing: easing) { .opacity(to: 1) }.duration()) {
                XCTAssertEqual($0 as? MotionError, .invalidEasing(id: "subject", easing: easing))
            }
        }
    }

    func testValidationOfEffectAndBaselineRanges() throws {
        XCTAssertThrowsError(try singleStep { .opacity(from: -0.1, to: 1) }.duration()) {
            XCTAssertEqual($0 as? MotionError, .invalidEffectValue(id: "subject", channel: "opacity", endpoint: "from"))
        }
        XCTAssertThrowsError(try singleStep { .opacity(to: 1.001) }.duration())
        XCTAssertThrowsError(try singleStep { .scaleY(to: .infinity) }.duration())
        XCTAssertThrowsError(try singleStep { .rotateX(to: .nan) }.duration())
        let invalidColors = [
            MotionColor(red: -1, green: 0, blue: 0), MotionColor(red: 0, green: 1.1, blue: 0),
            MotionColor(red: 0, green: 0, blue: .nan), MotionColor(red: 0, green: 0, blue: 0, alpha: .infinity),
        ]
        for invalidColor in invalidColors {
            XCTAssertThrowsError(try singleStep { .backgroundColor(to: invalidColor) }.duration()) {
                XCTAssertEqual($0 as? MotionError, .invalidEffectValue(id: "subject", channel: "backgroundColor", endpoint: "to"))
            }
        }
        let schedule = try MotionSchedule(singleStep { .opacity(to: 0) })
        XCTAssertThrowsError(try schedule.resolve { _, _ in MotionPose(opacity: .nan) }) {
            XCTAssertEqual($0 as? MotionError, .invalidBaseline(id: "subject", channel: "opacity"))
        }
        XCTAssertNoThrow(try schedule.resolve { _, _ in MotionPose(translateX: .nan) })
    }

    func testTimingOverflowAndPrecisionLoss() {
        for duration in [Double.greatestFiniteMagnitude, 1] {
            let sum = MotionTimeline<Int> {
                MotionNode.track(0) {
                    MotionStep(duration: .greatestFiniteMagnitude) {}
                    MotionStep(duration: duration) {}
                }
            }
            XCTAssertThrowsError(try sum.duration()) { XCTAssertEqual($0 as? MotionError, .timingOverflow) }
        }
        XCTAssertThrowsError(try MotionTimeline<Int> {
            MotionNode.stagger(delay: .greatestFiniteMagnitude) {
                MotionNode.serial {}
                MotionNode.serial {}
                MotionNode.serial {}
            }
        }.duration()) { XCTAssertEqual($0 as? MotionError, .timingOverflow) }
        XCTAssertThrowsError(try MotionTimeline<Int> {
            MotionNode.track(0) { MotionStep(duration: 1e16) {} }
            MotionNode.stagger(delay: 1.2) {
                MotionNode.serial {}
                MotionNode.serial {}
                MotionNode.serial {}
            }
        }.duration()) { XCTAssertEqual($0 as? MotionError, .timingOverflow) }
    }

    private func singleStep(
        duration: Double = 1,
        easing: MotionEasing = .linear,
        @MotionEffectBuilder _ effects: () -> [MotionEffect]
    ) -> MotionTimeline<String> {
        MotionTimeline {
            MotionNode.track("subject") {
                MotionStep(duration: duration, easing: easing, effects)
            }
        }
    }
}
