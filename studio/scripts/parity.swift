import Foundation

@main struct StudioParity {
    static func main() throws {
        let document = try MotionDocument(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
        let branches = try [false, true].map { reduced -> [String: Any] in
            let schedule = try MotionSchedule(document.timeline(reduceMotion: reduced))
            let sampler = try schedule.resolve { _, _ in MotionPose() }
            let samples = [0, schedule.duration / 2, schedule.duration].map { time in
                sampler.frame(at: time).mapValues { frame in
                    Dictionary(uniqueKeysWithValues: frame.channels.map { property -> (String, Any) in
                        switch frame.pose[property] {
                        case let .scalar(value): return (property.rawValue, value)
                        case let .color(color): return (property.rawValue, [
                            "red": color.red, "green": color.green, "blue": color.blue, "alpha": color.alpha,
                        ])
                        }
                    })
                }
            }
            return ["duration": schedule.duration, "samples": samples]
        }
        let bytes = try JSONSerialization.data(withJSONObject: branches)
        try bytes.write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
    }
}
