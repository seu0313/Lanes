import SwiftUI

@main
@MainActor
struct MotionDemoApp: App {
    var body: some Scene {
        WindowGroup {
            DemoCatalogView()
                .preferredColorScheme(.dark)
        }
    }
}

@MainActor
private struct DemoCatalogView: View {
    @State private var renderer: DemoRenderer = .swiftUI

    var body: some View {
        NavigationStack {
            List(DemoScenario.allCases) { scenario in
                NavigationLink(value: scenario) {
                    HStack(spacing: 14) {
                        Image(systemName: scenario.symbol)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(accent)
                            .frame(width: 48, height: 48)
                            .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(scenario.rawValue).font(.headline)
                            Text(scenario.detail)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Motion Demo")
            .navigationDestination(for: DemoScenario.self) { scenario in
                switch scenario {
                case .arrival: ArrivalView(renderer: $renderer)
                case .sparkSequence: SparkSequenceView(renderer: $renderer)
                case .gatePass: GatePassView(renderer: $renderer)
                case .focusSession: FocusSessionView(renderer: $renderer)
                case .deliveryRoute: DeliveryRouteView(renderer: $renderer)
                }
            }
        }
        .tint(accent)
    }

    private let accent = Color(red: 0.74, green: 0.68, blue: 1)
}
