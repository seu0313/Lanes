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

    static func make(layout: GatePassLayout, reduceMotion: Bool) -> Timeline<GatePassTarget> {
        if reduceMotion { return reduced }

        return Timeline {
            Timeline(playback: .parallel) {
                Track(target: .card) {
                    Motion(easing: .easeInOut, duration: 0.22)
                        .scaleX(from: layout.pocketScaleX, to: layout.pocketScaleX)
                        .scaleY(from: layout.pocketScaleY, to: layout.pocketScaleY)
                        .translateY(from: layout.pocketOffset, to: layout.pocketOffset)
                }
                for target in ticketContent {
                    Track(target: target) {
                        Motion(easing: .easeInOut, duration: 0.22)
                            .translateY(from: 18, to: 18)
                            .opacity(from: 0, to: 0)
                    }
                }
            }

            Timeline(playback: .parallel) {
                Track(target: .card) {
                    Motion(easing: .easeInOut, duration: 0.18)
                        .translateY(to: layout.pocketOffset - 13)
                        .rotateZ(from: 0, to: -0.055)
                        .scaleX(to: layout.pocketScaleX * 1.04)
                    Motion(easing: .spring(dampingRatio: 0.76, stiffness: 210), duration: 0.51)
                        .translateY(to: 0)
                        .scaleX(to: 1)
                        .scaleY(to: 1)
                        .rotateZ(to: 0)
                }
                Track(target: .walletLabel) {
                    Motion(easing: .easeInOut, duration: 0.18)
                        .translateY(from: 0, to: -13)
                        .rotateZ(from: 0, to: -0.055)
                    Motion(easing: .easeInOut, duration: 0.22)
                        .translateY(to: -34)
                        .scale(from: 1, to: 0.92)
                        .opacity(from: 1, to: 0)
                }
                Timeline(playback: .serial) {
                    Track(target: .flight) { Motion(easing: .easeOut, duration: 0.44) }
                    Timeline(playback: .stagger(delay: 0.095)) {
                        for target in ticketContent {
                            Track(target: target) {
                                Motion(easing: .spring(dampingRatio: 0.79, stiffness: 260), duration: 0.36)
                                    .translateY(to: 0)
                                    .opacity(to: 1)
                            }
                        }
                    }
                }
            }
        }
    }

    private static var reduced: Timeline<GatePassTarget> {
        Timeline(playback: .parallel) {
            Track(target: .walletLabel) {
                Motion(easing: .easeOut, duration: 0.16).opacity(from: 1, to: 0)
            }
            for target in ticketContent {
                Track(target: target) {
                    Motion(easing: .easeOut, duration: 0.10).opacity(from: 0, to: 0)
                    Motion(easing: .easeOut, duration: 0.20).opacity(to: 1)
                }
            }
        }
    }
}
