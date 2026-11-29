import Motion

enum SparkTarget: Hashable, Sendable {
    case sparkCard, sparkMascot, sparkShadow, sparkGuide, sparkTitle, sparkDetail, sparkAction
}

struct SparkViewport: Equatable {
    let width: Double
    let height: Double

    var cardWidth: Double { min(180, min(width, height) * 0.52) }
    var cardHeight: Double { cardWidth * 0.84 }
    var cornerRadius: Double { cardHeight * 0.20 }
    var mascotSize: Double { cardWidth * 0.62 }

    var coverScale: Double {
        // The rectangle inside the rounded corners must cover even the viewport's corners.
        let solidWidth = max(1, cardWidth - 2 * cornerRadius)
        let solidHeight = max(1, cardHeight - 2 * cornerRadius)
        return max((width + 4) / solidWidth, (height + 4) / solidHeight) * 1.12
    }
}

enum SparkSequence {
    private static let content: [SparkTarget] = [.sparkGuide, .sparkTitle, .sparkDetail, .sparkAction]

    static func timeline(in viewport: SparkViewport, reduceMotion: Bool) -> MotionTimeline<SparkTarget> {
        if reduceMotion { return reducedTimeline }

        return MotionTimeline {
            MotionNode.parallel {
                for target in content {
                    MotionNode.track(target) {
                        MotionStep(duration: 0.18, easing: .easeOut) {
                            MotionEffect.translateY(from: 60, to: 60)
                            MotionEffect.opacity(from: 0, to: 0)
                        }
                    }
                }
            }

            MotionNode.parallel {
                MotionNode.track(.sparkMascot) {
                    for _ in 0..<2 {
                        MotionStep(duration: 0.22, easing: .easeOut) {
                            MotionEffect.translateY(from: 0, to: -18)
                            MotionEffect.scale(from: 1, to: 1.1)
                        }
                        MotionStep(duration: 0.48, easing: .spring(dampingRatio: 0.58, stiffness: 300)) {
                            MotionEffect.translateY(to: 0)
                            MotionEffect.scale(to: 1)
                        }
                    }
                }
                MotionNode.track(.sparkShadow) {
                    for _ in 0..<2 {
                        MotionStep(duration: 0.22, easing: .easeOut) {
                            MotionEffect.scaleX(from: 1, to: 0.72)
                            MotionEffect.opacity(from: 1, to: 0.48)
                        }
                        MotionStep(duration: 0.48, easing: .spring(dampingRatio: 0.68, stiffness: 300)) {
                            MotionEffect.scaleX(to: 1)
                            MotionEffect.opacity(to: 1)
                        }
                    }
                }
            }

            MotionNode.parallel {
                MotionNode.track(.sparkCard) {
                    MotionStep(duration: 0.40, easing: .cubicBezier(x1: 0.28, y1: 0.05, x2: 0.13, y2: 1)) {
                        MotionEffect.scale(from: 1, to: viewport.coverScale)
                    }
                }
                MotionNode.track(.sparkMascot) {
                    MotionStep(duration: 0.32, easing: .easeInOut) {
                        MotionEffect.translateY(to: 34)
                        MotionEffect.scale(to: 0.54)
                        MotionEffect.opacity(from: 1, to: 0)
                    }
                }
                MotionNode.track(.sparkShadow) {
                    MotionStep(duration: 0.24, easing: .easeOut) {
                        MotionEffect.opacity(to: 0)
                    }
                }
                MotionNode.serial {
                    MotionNode.track(.sparkGuide) { MotionStep(duration: 0.30, easing: .easeOut) {} }
                    MotionNode.stagger(delay: 0.10) {
                        for target in content {
                            MotionNode.track(target) {
                                MotionStep(duration: 0.65, easing: .spring(dampingRatio: 0.72, stiffness: 215)) {
                                    MotionEffect.translateY(to: 0)
                                    MotionEffect.opacity(to: 1)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private static var reducedTimeline: MotionTimeline<SparkTarget> {
        MotionTimeline {
            MotionNode.parallel {
                MotionNode.track(.sparkCard) {
                    MotionStep(duration: 0.22, easing: .easeInOut) { MotionEffect.opacity(from: 0, to: 1) }
                }
                MotionNode.track(.sparkMascot) {
                    MotionStep(duration: 0.16, easing: .easeOut) { MotionEffect.opacity(from: 1, to: 0) }
                }
                MotionNode.track(.sparkShadow) {
                    MotionStep(duration: 0.16, easing: .easeOut) { MotionEffect.opacity(from: 1, to: 0) }
                }
                for target in content {
                    MotionNode.track(target) {
                        MotionStep(duration: 0.10, easing: .easeOut) { MotionEffect.opacity(from: 0, to: 0) }
                        MotionStep(duration: 0.20, easing: .easeOut) { MotionEffect.opacity(to: 1) }
                    }
                }
            }
        }
    }
}
