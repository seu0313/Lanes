import Foundation

/// A versioned Lanes JSON document that can also be played by Android and React.
public struct LanesDocument: Decodable {
    private let standard: Timeline<String>
    private let reduced: Timeline<String>?

    public init(data: Data) throws {
        self = try JSONDecoder().decode(Self.self, from: data)
    }

    public init(contentsOf url: URL) throws {
        try self.init(data: Data(contentsOf: url))
    }

    /// Returns the authored reduced-motion sequence when requested and available.
    public func timeline(reduceMotion: Bool = false) -> Timeline<String> {
        reduceMotion ? reduced ?? standard : standard
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: DocumentKey.self)
        let version = try container.decode(Int.self, forKey: .version)
        guard version == 1 else {
            throw DecodingError.dataCorruptedError(
                forKey: .version, in: container, debugDescription: "Unsupported Lanes JSON document version \(version)"
            )
        }
        standard = Self.makeTimeline(try container.decode([Node].self, forKey: .nodes))
        reduced = try container.decodeIfPresent([Node].self, forKey: .reducedMotionNodes).map(Self.makeTimeline)
        _ = try standard.duration()
        if let reduced {
            _ = try reduced.duration()
        }
    }

    private enum DocumentKey: String, CodingKey {
        case version, nodes, reducedMotionNodes
    }

    private static func makeTimeline(_ nodes: [Node]) -> Timeline<String> {
        Timeline {
            for node in nodes { node.value }
        }
    }

    private struct Node: Decodable {
        let value: Timeline<String>

        private enum Kind: String, Decodable {
            case lane, serial, parallel, stagger
        }

        private enum Key: String, CodingKey {
            case type, target, steps, children, delay, playCount
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: Key.self)
            let kind = try container.decode(Kind.self, forKey: .type)
            let content: Timeline<String>.Content
            switch kind {
            case .lane:
                let id = try container.decode(String.self, forKey: .target)
                guard !id.isEmpty else {
                    throw DecodingError.dataCorruptedError(
                        forKey: .target, in: container, debugDescription: "Motion target IDs must be nonempty"
                    )
                }
                let playCount = try container.decodeIfPresent(Int.self, forKey: .playCount) ?? 1
                guard (1...Int(Int32.max)).contains(playCount) else {
                    throw DecodingError.dataCorruptedError(
                        forKey: .playCount, in: container, debugDescription: "Lane play counts must be positive integers"
                    )
                }
                let steps = try container.decode([Step].self, forKey: .steps)
                content = .lane(Lane(target: id, playCount: playCount) {
                    for step in steps { step.value }
                })
            case .serial:
                content = .group(.serial, try container.decode([Node].self, forKey: .children).map(\.value))
            case .parallel:
                content = .group(.parallel, try container.decode([Node].self, forKey: .children).map(\.value))
            case .stagger:
                let delay = try container.decode(Double.self, forKey: .delay)
                content = .group(.stagger(delay: delay), try container.decode([Node].self, forKey: .children).map(\.value))
            }
            value = Timeline(content: content)
        }
    }

    private struct Step: Decodable {
        let duration: Double
        let easing: Easing?
        let effects: [Effect]

        var value: Motion {
            Motion(duration: duration, easing: easing?.value ?? .linear) {
                for effect in effects { effect.value }
            }
        }
    }

    private struct Easing: Decodable {
        let value: MotionEasing

        private enum Kind: String, Decodable {
            case linear, ease, easeIn, easeOut, easeInOut, cubicBezier, spring
        }

        private enum Key: String, CodingKey {
            case type, x1, y1, x2, y2, dampingRatio, stiffness
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: Key.self)
            switch try container.decode(Kind.self, forKey: .type) {
            case .linear: value = .linear
            case .ease: value = .ease
            case .easeIn: value = .easeIn
            case .easeOut: value = .easeOut
            case .easeInOut: value = .easeInOut
            case .cubicBezier:
                value = .cubicBezier(
                    x1: try container.decode(Double.self, forKey: .x1),
                    y1: try container.decode(Double.self, forKey: .y1),
                    x2: try container.decode(Double.self, forKey: .x2),
                    y2: try container.decode(Double.self, forKey: .y2)
                )
            case .spring:
                value = .spring(
                    dampingRatio: try container.decode(Double.self, forKey: .dampingRatio),
                    stiffness: try container.decode(Double.self, forKey: .stiffness)
                )
            }
        }
    }

    private struct Effect: Decodable {
        let value: MotionEffect

        private enum Key: String, CodingKey {
            case property, from, to
        }

        private struct RGBA: Decodable {
            let red: Double
            let green: Double
            let blue: Double
            let alpha: Double

            var value: MotionColor { MotionColor(red: red, green: green, blue: blue, alpha: alpha) }
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: Key.self)
            let property = try container.decode(String.self, forKey: .property)
            if property == "backgroundColor" {
                let from = try container.decodeIfPresent(RGBA.self, forKey: .from)?.value
                let to = try container.decode(RGBA.self, forKey: .to).value
                value = .backgroundColor(from: from, to: to)
                return
            }

            let from = try container.decodeIfPresent(Double.self, forKey: .from)
            let to = try container.decode(Double.self, forKey: .to)
            switch property {
            case "translateX": value = .translateX(from: from, to: to)
            case "translateY": value = .translateY(from: from, to: to)
            case "translateZ": value = .translateZ(from: from, to: to)
            case "scale": value = .scale(from: from, to: to)
            case "scaleX": value = .scaleX(from: from, to: to)
            case "scaleY": value = .scaleY(from: from, to: to)
            case "scaleZ": value = .scaleZ(from: from, to: to)
            case "rotateX": value = .rotateX(from: from, to: to)
            case "rotateY": value = .rotateY(from: from, to: to)
            case "rotateZ": value = .rotateZ(from: from, to: to)
            case "opacity": value = .opacity(from: from, to: to)
            default:
                throw DecodingError.dataCorruptedError(
                    forKey: .property, in: container, debugDescription: "Unknown Motion property \(property)"
                )
            }
        }
    }
}
