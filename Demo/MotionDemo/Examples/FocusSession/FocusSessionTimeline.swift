import Motion

enum FocusSessionTarget: Hashable, Sendable {
    case dial, arc, pulse, timer, title, summary
}

struct FocusSessionLayout {
    let width: Double
    let height: Double

    var diameter: Double { max(72, min(248, min(width - 68, height * 0.40))) }
    var unit: Double { min(1, max(0.60, height / 540)) }
    var lift: Double { min(48, diameter * 0.26) }
}

enum FocusSessionTimeline {
    private static let details: [FocusSessionTarget] = [.timer, .title, .summary]

    static func make(layout: FocusSessionLayout, reduceMotion: Bool) -> Timeline<FocusSessionTarget> {
        if reduceMotion { return reduced }

        return Timeline {
            Timeline(playback: .parallel) {
                Track(target: .dial) {
                    Motion(easing: .easeInOut, duration: 0.20)
                        .scale(from: 0.76, to: 0.76)
                        .translateY(from: layout.lift, to: layout.lift)
                }
                Track(target: .arc) {
                    Motion(easing: .easeInOut, duration: 0.20)
                        .scale(from: 0.76, to: 0.76)
                        .translateY(from: layout.lift, to: layout.lift)
                        .rotateZ(from: -1.62, to: -1.62)
                        .opacity(from: 0.55, to: 0.55)
                }
                for target in details + [.pulse] {
                    Track(target: target) {
                        Motion(easing: .easeInOut, duration: 0.20)
                            .opacity(from: 0, to: 0)
                    }
                }
            }

            Timeline(playback: .parallel) {
                Track(target: .dial) {
                    Motion(easing: .spring(dampingRatio: 0.68, stiffness: 195), duration: 0.52)
                        .translateY(to: 0)
                        .scale(to: 1)
                }
                Track(target: .arc) {
                    Motion(easing: .spring(dampingRatio: 0.68, stiffness: 195), duration: 0.52)
                        .translateY(to: 0)
                        .scale(to: 1)
                        .rotateZ(to: 0)
                        .opacity(to: 1)
                }
                Timeline(playback: .serial) {
                    Track(target: .pulse) { Motion(easing: .easeOut, duration: 0.36) }
                    Timeline(playback: .parallel) {
                        Track(target: .pulse) {
                            Motion(easing: .easeOut, duration: 0.14)
                                .scale(from: 0.95, to: 1.04)
                                .opacity(to: 0.56)
                            Motion(easing: .easeOut, duration: 0.44)
                                .scale(to: 1.21)
                                .opacity(to: 0)
                        }
                        Timeline(playback: .stagger(delay: 0.105)) {
                            for target in details {
                                Track(target: target) {
                                    Motion(easing: .spring(dampingRatio: 0.77, stiffness: 250), duration: 0.39)
                                        .translateY(from: 16, to: 0)
                                        .opacity(to: 1)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private static var reduced: Timeline<FocusSessionTarget> {
        Timeline(playback: .parallel) {
            for target in details {
                Track(target: target) {
                    Motion(easing: .easeOut, duration: 0.24).opacity(from: 0, to: 1)
                }
            }
        }
    }
}
