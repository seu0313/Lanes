import Foundation
import XCTest
@testable import Motion

final class MotionDocumentTests: XCTestCase {
    func testPortableSamplesMatchTheSharedFixture() throws {
        let document = try MotionDocument(contentsOf: shared("parity.motion.json"))
        let expectation = try JSONDecoder().decode(
            Expectations.self, from: Data(contentsOf: shared("parity.expected.json"))
        )

        for test in expectation.cases {
            let schedule = try MotionSchedule(document.timeline(reduceMotion: test.reducedMotion))
            XCTAssertEqual(schedule.duration, test.duration, accuracy: 1e-8)
            let sampler = try schedule.resolve { id, _ in
                var pose = MotionPose()
                for (name, value) in test.baselines[id, default: [:]] {
                    let channel = try XCTUnwrap(MotionChannel(rawValue: name))
                    pose[channel] = value.motionValue
                }
                return pose
            }

            for sample in test.samples {
                let frames = sampler.frame(at: sample.time)
                XCTAssertEqual(Set(frames.keys), Set(sample.targets.keys), "At \(sample.time)s")
                for (id, expected) in sample.targets {
                    let frame = try XCTUnwrap(frames[id])
                    XCTAssertEqual(Set(frame.channels.map(\.rawValue)), Set(expected.keys), "At \(sample.time)s for \(id)")
                    for (name, value) in expected {
                        let channel = try XCTUnwrap(MotionChannel(rawValue: name))
                        assertValue(frame.pose[channel], equals: value.motionValue, at: "\(sample.time)s, \(id).\(name)")
                    }
                }
            }
        }
    }

    func testArrivalStartsHiddenAndRevealsTheActionLast() throws {
        let document = try MotionDocument(contentsOf: shared("arrival.motion.json"))
        let schedule = try MotionSchedule(document.timeline())
        XCTAssertEqual(schedule.duration, 1.06, accuracy: 1e-8)
        let sampler = try schedule.resolve { _, _ in MotionPose() }
        XCTAssertTrue(sampler.frame(at: 0).values.allSatisfy { $0.pose.opacity == 0 })
        XCTAssertGreaterThan(try XCTUnwrap(sampler.frame(at: 0.5)["badge"]).pose.opacity, 0)
        XCTAssertEqual(sampler.frame(at: 0.5)["action"]?.pose.opacity, 0)
        XCTAssertTrue(sampler.frame(at: schedule.duration).values.allSatisfy { $0.pose.opacity == 1 })

        let reduced = try MotionSchedule(document.timeline(reduceMotion: true))
        XCTAssertEqual(reduced.duration, 0.2, accuracy: 1e-8)
        let reducedSampler = try reduced.resolve { _, _ in MotionPose() }
        XCTAssertTrue(reducedSampler.frame(at: 0.1).values.allSatisfy { $0.channels == [.opacity] })
    }

    func testUnsupportedVersionAndMalformedValuesFailAtLoad() {
        for source in [
            #"{"version":2,"nodes":[]}"#,
            #"{"version":1,"nodes":[{"type":"track","target":"","steps":[]}]}"#,
            #"{"version":1,"nodes":[{"type":"track","target":"box","steps":[{"duration":1,"effects":[{"property":"opacity","to":2}]}]}]}"#,
            #"{"version":1,"nodes":[],"reducedMotionNodes":[{"type":"stagger","delay":-1,"children":[]}]}"#,
            #"{"version":1,"nodes":[{"type":"track","target":"box","steps":[{"duration":1,"effects":[{"property":"backgroundColor","to":0.5}]}]}]}"#,
        ] {
            XCTAssertThrowsError(try MotionDocument(data: Data(source.utf8)), source)
        }
    }

    func testMissingReducedMotionFallsBackToTheStandardTimeline() throws {
        let source = #"{"version":1,"nodes":[{"type":"track","target":"box","steps":[{"duration":1,"effects":[{"property":"translateY","to":10}]}]}]}"#
        let document = try MotionDocument(data: Data(source.utf8))
        XCTAssertEqual(try document.timeline(reduceMotion: true).duration(), 1)
    }

    private func shared(_ name: String) throws -> URL {
        try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: nil))
    }

    private func assertValue(_ actual: MotionValue, equals expected: MotionValue, at location: String) {
        switch (actual, expected) {
        case (.scalar(let actual), .scalar(let expected)):
            XCTAssertEqual(actual, expected, accuracy: 1e-8, location)
        case (.color(let actual), .color(let expected)):
            XCTAssertEqual(actual.red, expected.red, accuracy: 1e-8, location)
            XCTAssertEqual(actual.green, expected.green, accuracy: 1e-8, location)
            XCTAssertEqual(actual.blue, expected.blue, accuracy: 1e-8, location)
            XCTAssertEqual(actual.alpha, expected.alpha, accuracy: 1e-8, location)
        default:
            XCTFail("Mismatched value types at \(location)")
        }
    }

    private struct Expectations: Decodable {
        let cases: [TestCase]

        struct TestCase: Decodable {
            let reducedMotion: Bool
            let duration: Double
            let baselines: [String: [String: Value]]
            let samples: [Sample]
        }

        struct Sample: Decodable {
            let time: Double
            let targets: [String: [String: Value]]
        }

        struct Value: Decodable {
            let motionValue: MotionValue

            init(from decoder: any Decoder) throws {
                let container = try decoder.singleValueContainer()
                if let scalar = try? container.decode(Double.self) {
                    motionValue = .scalar(scalar)
                } else {
                    let color = try container.decode([String: Double].self)
                    motionValue = .color(try MotionColor(
                        red: XCTUnwrap(color["red"]), green: XCTUnwrap(color["green"]),
                        blue: XCTUnwrap(color["blue"]), alpha: XCTUnwrap(color["alpha"])
                    ))
                }
            }
        }
    }
}
