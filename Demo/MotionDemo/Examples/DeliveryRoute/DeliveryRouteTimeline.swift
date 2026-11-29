import Motion

enum DeliveryRouteTarget: Hashable, Sendable {
    case parcel, progress, hub, destination, confirmation, arrival
}

struct DeliveryRouteLayout {
    let width: Double
    let height: Double

    var panelWidth: Double { max(1, min(446, width - 34)) }
    var routeWidth: Double { max(1, panelWidth - 82) }
    var routeHeight: Double { max(110, min(212, height * 0.34)) }
    var unit: Double { min(1, max(0.67, height / 510)) }
}

enum DeliveryRouteTimeline {
    static func make(layout: DeliveryRouteLayout, reduceMotion: Bool) -> Timeline<DeliveryRouteTarget> {
        if reduceMotion { return reduced }
        let width = layout.routeWidth

        return Timeline {
            Timeline(playback: .parallel) {
                Track(target: .parcel) {
                    Motion(easing: .easeInOut, duration: 0.22)
                        .translateX(from: -width / 2, to: -width / 2)
                }
                Track(target: .progress) {
                    Motion(easing: .easeInOut, duration: 0.22)
                        .opacity(from: 0, to: 0)
                }
                Track(target: .confirmation) {
                    Motion(easing: .easeInOut, duration: 0.22).opacity(from: 0, to: 0)
                }
                Track(target: .arrival) {
                    Motion(easing: .easeInOut, duration: 0.22).opacity(from: 0, to: 0)
                }
            }

            travel(width: width, from: 0, to: 0.5, duration: 0.48)
            pulse(.hub)
            travel(width: width, from: 0.5, to: 1, duration: 0.57)

            Timeline(playback: .parallel) {
                pulse(.destination)
                Timeline(playback: .stagger(delay: 0.11)) {
                    Track(target: .confirmation) {
                        Motion(easing: .spring(dampingRatio: 0.75, stiffness: 225), duration: 0.44)
                            .translateY(from: 34, to: 0)
                            .opacity(to: 1)
                    }
                    Track(target: .arrival) {
                        Motion(easing: .easeOut, duration: 0.36)
                            .translateY(from: 15, to: 0)
                            .opacity(to: 1)
                    }
                }
            }
        }
    }

    private static func travel(
        width: Double, from start: Double, to end: Double, duration: Double
    ) -> Timeline<DeliveryRouteTarget> {
        let startScale = max(0.001, start)
        return Timeline(playback: .parallel) {
            Track(target: .parcel) {
                Motion(easing: .easeInOut, duration: duration)
                    .translateX(from: width * (start - 0.5), to: width * (end - 0.5))
            }
            Track(target: .parcel) {
                Motion(easing: .easeOut, duration: duration / 2)
                    .translateY(from: 0, to: -15)
                    .rotateZ(from: 0, to: -0.12)
                Motion(easing: .easeInOut, duration: duration / 2)
                    .translateY(to: 0)
                    .rotateZ(to: 0)
            }
            Track(target: .progress) {
                Motion(easing: .easeInOut, duration: duration)
                    .scaleX(from: startScale, to: end)
                    .translateX(from: -width * (1 - startScale) / 2, to: -width * (1 - end) / 2)
                    .opacity(from: 1, to: 1)
            }
        }
    }

    private static func pulse(_ target: DeliveryRouteTarget) -> Track<DeliveryRouteTarget> {
        Track(target: target) {
            Motion(easing: .easeOut, duration: 0.11).scale(from: 1, to: 1.72)
            Motion(easing: .spring(dampingRatio: 0.77, stiffness: 340), duration: 0.15).scale(to: 1)
        }
    }

    private static var reduced: Timeline<DeliveryRouteTarget> {
        Timeline(playback: .parallel) {
            Track(target: .progress) {
                Motion(easing: .easeOut, duration: 0.18).opacity(from: 0, to: 1)
            }
            for target in [DeliveryRouteTarget.confirmation, .arrival] {
                Track(target: target) {
                    Motion(easing: .easeOut, duration: 0.08).opacity(from: 0, to: 0)
                    Motion(easing: .easeOut, duration: 0.22).opacity(to: 1)
                }
            }
        }
    }
}
