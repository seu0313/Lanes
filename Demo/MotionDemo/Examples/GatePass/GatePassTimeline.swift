import Motion

enum GatePassTarget: Hashable, Sendable {
    case card, walletLabel, flight, boarding, barcode, passenger
}

struct GatePassLayout {
    let width: Double
    let height: Double

    var ticketWidth: Double { max(1, min(402, width - 40)) }
    var ticketHeight: Double { max(190, min(390, height - 106)) }
    var unit: Double { ticketHeight / 390 }
    var pocketWidth: Double { min(232, ticketWidth * 0.86) }
    var pocketHeight: Double { min(84, ticketHeight * 0.40) }
    var pocketOffset: Double { min(34, ticketHeight * 0.12) }
    var pocketScaleX: Double { pocketWidth / ticketWidth }
    var pocketScaleY: Double { pocketHeight / ticketHeight }
}

enum GatePassTimeline {
    private static let ticketContent: [GatePassTarget] = [.flight, .boarding, .barcode, .passenger]

    static func make(layout: GatePassLayout, reduceMotion: Bool) -> MotionTimeline<GatePassTarget> {
        if reduceMotion { return reduced }

        return MotionTimeline {
            MotionNode.parallel {
                MotionNode.track(.card) {
                    MotionStep(duration: 0.22, easing: .easeInOut) {
                        MotionEffect.scaleX(from: layout.pocketScaleX, to: layout.pocketScaleX)
                        MotionEffect.scaleY(from: layout.pocketScaleY, to: layout.pocketScaleY)
                        MotionEffect.translateY(from: layout.pocketOffset, to: layout.pocketOffset)
                    }
                }
                for target in ticketContent {
                    MotionNode.track(target) {
                        MotionStep(duration: 0.22, easing: .easeInOut) {
                            MotionEffect.translateY(from: 18, to: 18)
                            MotionEffect.opacity(from: 0, to: 0)
                        }
                    }
                }
            }

            MotionNode.parallel {
                MotionNode.track(.card) {
                    MotionStep(duration: 0.18, easing: .easeInOut) {
                        MotionEffect.translateY(to: layout.pocketOffset - 13)
                        MotionEffect.rotateZ(from: 0, to: -0.055)
                        MotionEffect.scaleX(to: layout.pocketScaleX * 1.04)
                    }
                    MotionStep(duration: 0.51, easing: .spring(dampingRatio: 0.76, stiffness: 210)) {
                        MotionEffect.translateY(to: 0)
                        MotionEffect.scaleX(to: 1)
                        MotionEffect.scaleY(to: 1)
                        MotionEffect.rotateZ(to: 0)
                    }
                }
                MotionNode.track(.walletLabel) {
                    MotionStep(duration: 0.18, easing: .easeInOut) {
                        MotionEffect.translateY(from: 0, to: -13)
                        MotionEffect.rotateZ(from: 0, to: -0.055)
                    }
                    MotionStep(duration: 0.22, easing: .easeInOut) {
                        MotionEffect.translateY(to: -34)
                        MotionEffect.scale(from: 1, to: 0.92)
                        MotionEffect.opacity(from: 1, to: 0)
                    }
                }
                MotionNode.serial {
                    MotionNode.track(.flight) { MotionStep(duration: 0.44, easing: .easeOut) {} }
                    MotionNode.stagger(delay: 0.095) {
                        for target in ticketContent {
                            MotionNode.track(target) {
                                MotionStep(duration: 0.36, easing: .spring(dampingRatio: 0.79, stiffness: 260)) {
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

    private static var reduced: MotionTimeline<GatePassTarget> {
        MotionTimeline {
            MotionNode.parallel {
                MotionNode.track(.walletLabel) {
                    MotionStep(duration: 0.16, easing: .easeOut) { MotionEffect.opacity(from: 1, to: 0) }
                }
                for target in ticketContent {
                    MotionNode.track(target) {
                        MotionStep(duration: 0.10, easing: .easeOut) { MotionEffect.opacity(from: 0, to: 0) }
                        MotionStep(duration: 0.20, easing: .easeOut) { MotionEffect.opacity(to: 1) }
                    }
                }
            }
        }
    }
}
