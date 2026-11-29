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
    static func make(layout: DeliveryRouteLayout, reduceMotion: Bool) -> MotionTimeline<DeliveryRouteTarget> {
        if reduceMotion { return reduced }
        let width = layout.routeWidth

        return MotionTimeline {
            MotionNode.parallel {
                MotionNode.track(.parcel) {
                    MotionStep(duration: 0.22, easing: .easeInOut) {
                        MotionEffect.translateX(from: -width / 2, to: -width / 2)
                    }
                }
                MotionNode.track(.progress) {
                    MotionStep(duration: 0.22, easing: .easeInOut) {
                        MotionEffect.opacity(from: 0, to: 0)
                    }
                }
                MotionNode.track(.confirmation) {
                    MotionStep(duration: 0.22, easing: .easeInOut) { MotionEffect.opacity(from: 0, to: 0) }
                }
                MotionNode.track(.arrival) {
                    MotionStep(duration: 0.22, easing: .easeInOut) { MotionEffect.opacity(from: 0, to: 0) }
                }
            }

            travel(width: width, from: 0, to: 0.5, duration: 0.48)
            pulse(.hub)
            travel(width: width, from: 0.5, to: 1, duration: 0.57)

            MotionNode.parallel {
                pulse(.destination)
                MotionNode.stagger(delay: 0.11) {
                    MotionNode.track(.confirmation) {
                        MotionStep(duration: 0.44, easing: .spring(dampingRatio: 0.75, stiffness: 225)) {
                            MotionEffect.translateY(from: 34, to: 0)
                            MotionEffect.opacity(to: 1)
                        }
                    }
                    MotionNode.track(.arrival) {
                        MotionStep(duration: 0.36, easing: .easeOut) {
                            MotionEffect.translateY(from: 15, to: 0)
                            MotionEffect.opacity(to: 1)
                        }
                    }
                }
            }
        }
    }

    private static func travel(
        width: Double, from start: Double, to end: Double, duration: Double
    ) -> MotionNode<DeliveryRouteTarget> {
        let startScale = max(0.001, start)
        return .parallel {
            MotionNode.track(.parcel) {
                MotionStep(duration: duration, easing: .easeInOut) {
                    MotionEffect.translateX(from: width * (start - 0.5), to: width * (end - 0.5))
                }
            }
            MotionNode.track(.parcel) {
                MotionStep(duration: duration / 2, easing: .easeOut) {
                    MotionEffect.translateY(from: 0, to: -15)
                    MotionEffect.rotateZ(from: 0, to: -0.12)
                }
                MotionStep(duration: duration / 2, easing: .easeInOut) {
                    MotionEffect.translateY(to: 0)
                    MotionEffect.rotateZ(to: 0)
                }
            }
            MotionNode.track(.progress) {
                MotionStep(duration: duration, easing: .easeInOut) {
                    MotionEffect.scaleX(from: startScale, to: end)
                    MotionEffect.translateX(from: -width * (1 - startScale) / 2, to: -width * (1 - end) / 2)
                    MotionEffect.opacity(from: 1, to: 1)
                }
            }
        }
    }

    private static func pulse(_ target: DeliveryRouteTarget) -> MotionNode<DeliveryRouteTarget> {
        .track(target) {
            MotionStep(duration: 0.11, easing: .easeOut) { MotionEffect.scale(from: 1, to: 1.72) }
            MotionStep(duration: 0.15, easing: .spring(dampingRatio: 0.77, stiffness: 340)) { MotionEffect.scale(to: 1) }
        }
    }

    private static var reduced: MotionTimeline<DeliveryRouteTarget> {
        MotionTimeline {
            MotionNode.parallel {
                MotionNode.track(.progress) {
                    MotionStep(duration: 0.18, easing: .easeOut) { MotionEffect.opacity(from: 0, to: 1) }
                }
                for target in [DeliveryRouteTarget.confirmation, .arrival] {
                    MotionNode.track(target) {
                        MotionStep(duration: 0.08, easing: .easeOut) { MotionEffect.opacity(from: 0, to: 0) }
                        MotionStep(duration: 0.22, easing: .easeOut) { MotionEffect.opacity(to: 1) }
                    }
                }
            }
        }
    }
}
