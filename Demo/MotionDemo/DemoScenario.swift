import Foundation

enum DemoScenario: String, CaseIterable, Identifiable {
    case sparkSequence = "Spark Sequence"
    case gatePass = "Gate Pass"
    case focusSession = "Focus Session"
    case deliveryRoute = "Delivery Route"

    var id: Self { self }

    var detail: String {
        switch self {
        case .sparkSequence: "A bouncing character carries a white card into a full-screen reveal."
        case .gatePass: "A pocket-sized pass springs open into a readable boarding ticket."
        case .focusSession: "A compact dial lifts into place as the timer and focus controls come together."
        case .deliveryRoute: "Follow a parcel through two waypoints to its delivery confirmation."
        }
    }

    var symbol: String {
        switch self {
        case .sparkSequence: "sparkle"
        case .gatePass: "airplane"
        case .focusSession: "timer"
        case .deliveryRoute: "shippingbox"
        }
    }

    var definitionName: String {
        switch self {
        case .sparkSequence: "SparkSequenceTimeline"
        case .gatePass: "GatePassTimeline"
        case .focusSession: "FocusSessionTimeline"
        case .deliveryRoute: "DeliveryRouteTimeline"
        }
    }
}

enum DemoDefinitionSource {
    static func read(for scenario: DemoScenario, bundle: Bundle = .main) -> String? {
        guard let url = bundle.url(forResource: scenario.definitionName, withExtension: "txt") else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }
}
