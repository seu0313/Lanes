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

    static func timeline(in viewport: SparkViewport, reduceMotion: Bool) -> Timeline<SparkTarget> {
        if reduceMotion { return reducedTimeline }

        return Timeline {
            Timeline(playback: .parallel) {
                for target in content {
                    Track(target: target) {
                        Motion(easing: .easeOut, duration: 0.18)
                            .translateY(from: 60, to: 60)
                            .opacity(from: 0, to: 0)
                    }
                }
            }

            Timeline(playback: .parallel) {
                Track(target: .sparkMascot, playCount: 2) {
                    Motion(easing: .easeOut, duration: 0.22)
                        .translateY(from: 0, to: -18)
                        .scale(from: 1, to: 1.1)
                    Motion(easing: .spring(dampingRatio: 0.58, stiffness: 300), duration: 0.48)
                        .translateY(to: 0)
                        .scale(to: 1)
                }
                Track(target: .sparkShadow, playCount: 2) {
                    Motion(easing: .easeOut, duration: 0.22)
                        .scaleX(from: 1, to: 0.72)
                        .opacity(from: 1, to: 0.48)
                    Motion(easing: .spring(dampingRatio: 0.68, stiffness: 300), duration: 0.48)
                        .scaleX(to: 1)
                        .opacity(to: 1)
                }
            }

            Timeline(playback: .parallel) {
                Track(target: .sparkCard) {
                    Motion(easing: .cubicBezier(x1: 0.28, y1: 0.05, x2: 0.13, y2: 1), duration: 0.40)
                        .scale(from: 1, to: viewport.coverScale)
                }
                Track(target: .sparkMascot) {
                    Motion(easing: .easeInOut, duration: 0.32)
                        .translateY(to: 34)
                        .scale(to: 0.54)
                        .opacity(from: 1, to: 0)
                }
                Track(target: .sparkShadow) {
                    Motion(easing: .easeOut, duration: 0.24)
                        .opacity(to: 0)
                }
                Timeline(playback: .serial) {
                    Track(target: .sparkGuide) { Motion(easing: .easeOut, duration: 0.30) }
                    Timeline(playback: .stagger(delay: 0.10)) {
                        for target in content {
                            Track(target: target) {
                                Motion(easing: .spring(dampingRatio: 0.72, stiffness: 215), duration: 0.65)
                                    .translateY(to: 0)
                                    .opacity(to: 1)
                            }
                        }
                    }
                }
            }
        }
    }

    private static var reducedTimeline: Timeline<SparkTarget> {
        Timeline(playback: .parallel) {
            Track(target: .sparkCard) {
                Motion(easing: .easeInOut, duration: 0.22).opacity(from: 0, to: 1)
            }
            Track(target: .sparkMascot) {
                Motion(easing: .easeOut, duration: 0.16).opacity(from: 1, to: 0)
            }
            Track(target: .sparkShadow) {
                Motion(easing: .easeOut, duration: 0.16).opacity(from: 1, to: 0)
            }
            for target in content {
                Track(target: target) {
                    Motion(easing: .easeOut, duration: 0.10).opacity(from: 0, to: 0)
                    Motion(easing: .easeOut, duration: 0.20).opacity(to: 1)
                }
            }
        }
    }
}
