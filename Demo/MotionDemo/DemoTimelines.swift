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

enum DemoScenario: String, CaseIterable, Identifiable {
    case serial = "Serial"
    case parallel = "Parallel"
    case stagger = "Stagger"
    case spring = "Spring"
    case tilt = "3D Tilt"
    case color = "Color & Opacity"
    case repeatPlayback = "Repeat"
    case cancelPlayback = "Cancel Mid-Flight"
    case targetLoss = "Target Loss"

    enum Group: String, CaseIterable, Identifiable {
        case timing = "Timing"
        case effects = "Effects"
        case playback = "Playback"

        var id: Self { self }
    }

    var id: Self { self }

    var group: Group {
        switch self {
        case .serial, .parallel, .stagger: .timing
        case .spring, .tilt, .color: .effects
        case .repeatPlayback, .cancelPlayback, .targetLoss: .playback
        }
    }

    var detail: String {
        switch self {
        case .serial: "Each tile lifts and settles before the next one starts."
        case .parallel: "All three tiles lift and settle at the same time."
        case .stagger: "The tiles enter one by one, 120 ms apart."
        case .spring: "The tiles scale together and overshoot as the spring settles."
        case .tilt: "The center tile rotates in depth while its background changes color."
        case .color: "Watch the center tile change color and fade, then return to its starting appearance."
        case .repeatPlayback: "Play three pulses with 3× selected. Playback should report Finished once."
        case .cancelPlayback: "Tap Cancel mid-sweep. The tiles should hold their position and report Cancelled."
        case .targetLoss: "Tap Remove Center during playback. The side tiles should stop and report Target Lost."
        }
    }

    var defaultRepeat: DemoRepeat {
        switch self {
        case .repeatPlayback: .threeTimes
        case .cancelPlayback, .targetLoss: .forever
        default: .once
        }
    }

    var timeline: MotionTimeline<DemoTarget> {
        switch self {
        case .serial: serialTimeline
        case .parallel, .repeatPlayback: parallelTimeline
        case .stagger: staggerTimeline
        case .spring: springTimeline
        case .tilt: tiltTimeline
        case .color: colorTimeline
        case .cancelPlayback, .targetLoss: sweepTimeline
        }
    }

    private var serialTimeline: MotionTimeline<DemoTarget> {
        MotionTimeline {
            MotionNode.serial {
                for target in DemoTarget.allCases { liftTrack(target) }
            }
        }
    }

    private var parallelTimeline: MotionTimeline<DemoTarget> {
        MotionTimeline {
            MotionNode.parallel {
                for target in DemoTarget.allCases { liftTrack(target) }
            }
        }
    }

    private func liftTrack(_ target: DemoTarget) -> MotionNode<DemoTarget> {
        .track(target) {
            MotionStep(duration: 0.25, easing: .easeOut) {
                MotionEffect.translateY(from: 0, to: -34)
                MotionEffect.scale(from: 1, to: 1.16)
            }
            MotionStep(duration: 0.3, easing: .easeInOut) {
                MotionEffect.translateY(to: 0)
                MotionEffect.scale(to: 1)
            }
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

    private var colorTimeline: MotionTimeline<DemoTarget> {
        MotionTimeline {
            MotionNode.track(.center) {
                MotionStep(duration: 0.65, easing: .easeInOut) {
                    MotionEffect.backgroundColor(from: .clear, to: MotionColor(red: 0.77, green: 0.21, blue: 0.54))
                    MotionEffect.opacity(from: 1, to: 0.48)
                }
                MotionStep(duration: 0.65, easing: .easeInOut) {
                    MotionEffect.backgroundColor(to: MotionColor(red: 0.13, green: 0.73, blue: 0.82))
                    MotionEffect.opacity(to: 1)
                }
                MotionStep(duration: 0.55, easing: .easeOut) {
                    MotionEffect.backgroundColor(to: .clear)
                }
            }
        }
    }

    private var sweepTimeline: MotionTimeline<DemoTarget> {
        MotionTimeline {
            MotionNode.parallel {
                for target in DemoTarget.allCases {
                    MotionNode.track(target) {
                        MotionStep(duration: 1.2, easing: .easeInOut) {
                            MotionEffect.translateY(from: 0, to: 54)
                            MotionEffect.rotateZ(from: 0, to: 0.55)
                        }
                        MotionStep(duration: 1.2, easing: .easeInOut) {
                            MotionEffect.translateY(to: -54)
                            MotionEffect.rotateZ(to: -0.55)
                        }
                        MotionStep(duration: 1.2, easing: .easeInOut) {
                            MotionEffect.translateY(to: 0)
                            MotionEffect.rotateZ(to: 0)
                        }
                    }
                }
            }
        }
    }
}

enum DemoRepeat: String, CaseIterable, Identifiable {
    case once = "Once"
    case threeTimes = "3×"
    case forever = "Loop"

    var id: Self { self }

    var mode: MotionRepeat {
        switch self {
        case .once: .once
        case .threeTimes: .count(3)
        case .forever: .forever
        }
    }
}
