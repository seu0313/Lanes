import Motion

enum DemoTarget: CaseIterable, Hashable {
    case left, center, right

    var symbol: String {
        switch self {
        case .left: "circle.hexagongrid.fill"
        case .center: "sparkle"
        case .right: "waveform"
        }
    }

    var size: Double { self == .center ? 88 : 48 }
    var symbolSize: Double { self == .center ? 37 : 20 }
}

enum DemoPreset: String, CaseIterable, Identifiable {
    case stagger = "Stagger"
    case spring = "Spring"
    case tilt = "3D Tilt"

    var id: Self { self }

    var detail: String {
        switch self {
        case .stagger: "The tiles enter one by one, 120 ms apart."
        case .spring: "The tiles scale together and overshoot as the spring settles."
        case .tilt: "The center tile rotates in depth while its background changes color."
        }
    }

    var timeline: MotionTimeline<DemoTarget> {
        switch self {
        case .stagger: staggerTimeline
        case .spring: springTimeline
        case .tilt: tiltTimeline
        }
    }

    private var staggerTimeline: MotionTimeline<DemoTarget> {
        MotionTimeline {
            MotionNode.parallel {
                for target in DemoTarget.allCases {
                    MotionNode.track(target) {
                        MotionStep(duration: 0.01) {
                            MotionEffect.translateY(from: 38, to: 38)
                            MotionEffect.scale(from: 0.8, to: 0.8)
                            MotionEffect.opacity(from: 0.1, to: 0.1)
                        }
                    }
                }
            }
            MotionNode.stagger(delay: 0.12) {
                for target in DemoTarget.allCases {
                    MotionNode.track(target) {
                        MotionStep(duration: 0.46, easing: .easeOut) {
                            MotionEffect.translateY(to: 0)
                            MotionEffect.scale(to: 1)
                            MotionEffect.opacity(to: 1)
                        }
                    }
                }
            }
        }
    }

    private var springTimeline: MotionTimeline<DemoTarget> {
        MotionTimeline {
            MotionNode.parallel {
                for target in DemoTarget.allCases {
                    MotionNode.track(target) {
                        MotionStep(duration: 0.28, easing: .easeIn) {
                            MotionEffect.scale(from: 1, to: 0.65)
                            MotionEffect.translateY(from: 0, to: 15)
                        }
                        MotionStep(duration: 0.85, easing: .spring(dampingRatio: 0.41, stiffness: 280)) {
                            MotionEffect.scale(to: 1)
                            MotionEffect.translateY(to: 0)
                        }
                    }
                }
            }
        }
    }

    private var tiltTimeline: MotionTimeline<DemoTarget> {
        MotionTimeline {
            MotionNode.track(.center) {
                MotionStep(duration: 0.55, easing: .easeInOut) {
                    MotionEffect.rotateX(from: 0, to: 0.42)
                    MotionEffect.rotateY(from: 0, to: -0.7)
                    MotionEffect.translateZ(from: 0, to: 120)
                    MotionEffect.scaleZ(from: 1, to: 1.35)
                    MotionEffect.backgroundColor(from: .clear, to: MotionColor(red: 0.34, green: 0.2, blue: 0.85))
                }
                MotionStep(duration: 0.18) {}
                MotionStep(duration: 0.55, easing: .easeInOut) {
                    MotionEffect.rotateX(to: 0)
                    MotionEffect.rotateY(to: 0)
                    MotionEffect.translateZ(to: 0)
                    MotionEffect.scaleZ(to: 1)
                    MotionEffect.backgroundColor(to: .clear)
                }
            }
        }
    }
}
