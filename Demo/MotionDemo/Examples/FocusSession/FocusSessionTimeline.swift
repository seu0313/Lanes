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

    static func make(layout: FocusSessionLayout, reduceMotion: Bool) -> MotionTimeline<FocusSessionTarget> {
        if reduceMotion { return reduced }

        return MotionTimeline {
            MotionNode.parallel {
                MotionNode.track(.dial) {
                    MotionStep(duration: 0.20, easing: .easeInOut) {
                        MotionEffect.scale(from: 0.76, to: 0.76)
                        MotionEffect.translateY(from: layout.lift, to: layout.lift)
                    }
                }
                MotionNode.track(.arc) {
                    MotionStep(duration: 0.20, easing: .easeInOut) {
                        MotionEffect.scale(from: 0.76, to: 0.76)
                        MotionEffect.translateY(from: layout.lift, to: layout.lift)
                        MotionEffect.rotateZ(from: -1.62, to: -1.62)
                        MotionEffect.opacity(from: 0.55, to: 0.55)
                    }
                }
                for target in details + [.pulse] {
                    MotionNode.track(target) {
                        MotionStep(duration: 0.20, easing: .easeInOut) {
                            MotionEffect.opacity(from: 0, to: 0)
                        }
                    }
                }
            }

            MotionNode.parallel {
                MotionNode.track(.dial) {
                    MotionStep(duration: 0.52, easing: .spring(dampingRatio: 0.68, stiffness: 195)) {
                        MotionEffect.translateY(to: 0)
                        MotionEffect.scale(to: 1)
                    }
                }
                MotionNode.track(.arc) {
                    MotionStep(duration: 0.52, easing: .spring(dampingRatio: 0.68, stiffness: 195)) {
                        MotionEffect.translateY(to: 0)
                        MotionEffect.scale(to: 1)
                        MotionEffect.rotateZ(to: 0)
                        MotionEffect.opacity(to: 1)
                    }
                }
                MotionNode.serial {
                    MotionNode.track(.pulse) { MotionStep(duration: 0.36, easing: .easeOut) {} }
                    MotionNode.parallel {
                        MotionNode.track(.pulse) {
                            MotionStep(duration: 0.14, easing: .easeOut) {
                                MotionEffect.scale(from: 0.95, to: 1.04)
                                MotionEffect.opacity(to: 0.56)
                            }
                            MotionStep(duration: 0.44, easing: .easeOut) {
                                MotionEffect.scale(to: 1.21)
                                MotionEffect.opacity(to: 0)
                            }
                        }
                        MotionNode.stagger(delay: 0.105) {
                            for target in details {
                                MotionNode.track(target) {
                                    MotionStep(duration: 0.39, easing: .spring(dampingRatio: 0.77, stiffness: 250)) {
                                        MotionEffect.translateY(from: 16, to: 0)
                                        MotionEffect.opacity(to: 1)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private static var reduced: MotionTimeline<FocusSessionTarget> {
        MotionTimeline {
            MotionNode.parallel {
                for target in details {
                    MotionNode.track(target) {
                        MotionStep(duration: 0.24, easing: .easeOut) { MotionEffect.opacity(from: 0, to: 1) }
                    }
                }
            }
        }
    }
}
