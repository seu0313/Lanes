import Foundation
import Motion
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
            List {
                ForEach(DemoScenario.Group.allCases) { group in
                    Section(group.rawValue) {
                        ForEach(DemoScenario.allCases.filter { $0.group == group }) { scenario in
                            NavigationLink(value: scenario) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(scenario.rawValue)
                                        .font(.headline)
                                    Text(scenario.detail)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Motion Demo")
            .navigationDestination(for: DemoScenario.self) { scenario in
                if scenario == .sparkSequence {
                    SparkSequenceView(renderer: $renderer)
                } else {
                    DemoScenarioView(scenario: scenario, renderer: $renderer)
                }
            }
        }
        .tint(Color(red: 0.74, green: 0.68, blue: 1))
    }
}

@MainActor
private struct DemoScenarioView: View {
    let scenario: DemoScenario
    @Binding var renderer: DemoRenderer

    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var playback = DemoPlayback()
    @State private var repeatSelection: DemoRepeat
    @State private var includesCenter = true
    @State private var showsDefinition = false

    init(scenario: DemoScenario, renderer: Binding<DemoRenderer>) {
        self.scenario = scenario
        _renderer = renderer
        _repeatSelection = State(initialValue: scenario.defaultRepeat)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(scenario.detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Picker("Renderer", selection: $renderer) {
                    ForEach(DemoRenderer.allCases) { renderer in
                        Text(renderer.rawValue).tag(renderer)
                    }
                }
                .pickerStyle(.segmented)

                stage

                HStack(alignment: .firstTextBaseline) {
                    Text(playback.status.text)
                        .accessibilityIdentifier("playback-status")
                    Spacer()
                    if let duration = try? scenario.timeline.duration() {
                        Text("\(duration, specifier: "%.2f") s per cycle")
                            .monospacedDigit()
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)

                Picker("Repeat", selection: $repeatSelection) {
                    ForEach(DemoRepeat.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(playback.status == .playing)

                controls

                if scenario == .targetLoss {
                    Button(role: .destructive) {
                        includesCenter = false
                    } label: {
                        Label("Remove Center", systemImage: "minus.circle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(playback.status != .playing || !includesCenter)
                }
            }
            .padding(22)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(Color(red: 0.065, green: 0.063, blue: 0.09).ignoresSafeArea())
        .navigationTitle(scenario.rawValue)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Definition") { showsDefinition = true }
            }
        }
        .sheet(isPresented: $showsDefinition) {
            DemoDefinitionView(source: DemoDefinitionSource.read(for: scenario))
        }
        .onChange(of: renderer) { _ in resetStage() }
        .onChange(of: scenePhase) { phase in
            if phase == .background { playback.cancel() }
        }
        .onDisappear { playback.cancel() }
    }

    @ViewBuilder
    private var stage: some View {
        if let interface = scenario.interface {
            InterfaceDemoStage(
                interface: interface,
                renderer: renderer,
                swiftUIPlayer: playback.session.swiftUI,
                uiKitPlayer: playback.session.uiKit
            )
            .id(ObjectIdentifier(playback.session.swiftUI))
        } else {
            tileStage
        }
    }

    private var tileStage: some View {
        ZStack {
            StageGrid()
            switch renderer {
            case .swiftUI:
                SwiftUIDemoStage(player: playback.session.swiftUI, includesCenter: includesCenter)
                    .id(ObjectIdentifier(playback.session.swiftUI))
            case .uiKit:
                UIKitDemoStage(player: playback.session.uiKit, includesCenter: includesCenter)
                    .id(ObjectIdentifier(playback.session.uiKit))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 258)
        .background(Color(red: 0.115, green: 0.11, blue: 0.16))
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(.white.opacity(0.12), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }

    private var controls: some View {
        HStack {
            Button {
                playback.play(scenario.timeline, using: renderer, repeating: repeatSelection.mode)
            } label: {
                Label("Play", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(.black)
            }
            .buttonStyle(.borderedProminent)
            .disabled(playback.status == .playing || !includesCenter)

            Button("Cancel") { playback.cancel() }
                .buttonStyle(.bordered)
                .disabled(playback.status != .playing)

            Button("Reset") { resetStage() }
                .buttonStyle(.bordered)
                .disabled(playback.status == .ready)
        }
        .controlSize(.large)
    }

    private func resetStage() {
        includesCenter = true
        playback.reset()
    }
}

private struct StageGrid: View {
    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let step: CGFloat = 24
            var grid = Path()

            for x in stride(from: center.x.truncatingRemainder(dividingBy: step), through: size.width, by: step) {
                grid.move(to: CGPoint(x: x, y: 0))
                grid.addLine(to: CGPoint(x: x, y: size.height))
            }
            for y in stride(from: center.y.truncatingRemainder(dividingBy: step), through: size.height, by: step) {
                grid.move(to: CGPoint(x: 0, y: y))
                grid.addLine(to: CGPoint(x: size.width, y: y))
            }

            var axes = Path()
            axes.move(to: CGPoint(x: center.x, y: 0))
            axes.addLine(to: CGPoint(x: center.x, y: size.height))
            axes.move(to: CGPoint(x: 0, y: center.y))
            axes.addLine(to: CGPoint(x: size.width, y: center.y))

            context.stroke(grid, with: .color(.white.opacity(0.055)), lineWidth: 1)
            context.stroke(axes, with: .color(.white.opacity(0.12)), lineWidth: 1)
        }
    }
}

@MainActor
final class DemoPlayback: ObservableObject {
    struct Session {
        let swiftUI: SwiftUIMotionPlayer<DemoTarget>
        let uiKit: UIKitMotionPlayer<DemoTarget>

        @MainActor
        init() {
            swiftUI = SwiftUIMotionPlayer()
            uiKit = UIKitMotionPlayer()
        }
    }

    enum Status: Equatable {
        case ready, playing, finished, cancelled, targetLost
        case error(String)

        var text: String {
            switch self {
            case .ready: "Ready"
            case .playing: "Playing"
            case .finished: "Finished"
            case .cancelled: "Cancelled"
            case .targetLost: "Target Lost"
            case .error(let message): message
            }
        }
    }

    @Published private(set) var session = Session()
    @Published private(set) var status: Status = .ready
    private var activeRun: UUID?

    func play(_ timeline: MotionTimeline<DemoTarget>, using renderer: DemoRenderer, repeating: MotionRepeat) {
        guard activeRun == nil else { return }
        do {
            try start(timeline, using: renderer, repeating: repeating)
        } catch {
            report(error)
        }
    }

    func start(_ timeline: MotionTimeline<DemoTarget>, using renderer: DemoRenderer, repeating: MotionRepeat = .once) throws {
        guard activeRun == nil else { throw MotionError.busy }
        let run = UUID()
        activeRun = run
        let completion: @MainActor (MotionOutcome) -> Void = { [weak self] outcome in
            // Target removal can finish while SwiftUI is updating the stage.
            Task { @MainActor [weak self] in
                guard let self, activeRun == run else { return }
                activeRun = nil
                status = switch outcome {
                case .finished: .finished
                case .cancelled: .cancelled
                case .targetLost: .targetLost
                }
            }
        }

        do {
            switch renderer {
            case .swiftUI:
                try session.swiftUI.play(timeline, repeating: repeating, completion: completion)
            case .uiKit:
                try session.uiKit.play(timeline, repeating: repeating, completion: completion)
            }
        } catch {
            activeRun = nil
            throw error
        }
        status = .playing
    }

    func report(_ error: Error) {
        status = .error(error.localizedDescription)
    }

    func cancel() {
        session.swiftUI.cancel()
        session.uiKit.cancel()
    }

    func reset() {
        activeRun = nil
        cancel()
        session = Session()
        status = .ready
    }
}
