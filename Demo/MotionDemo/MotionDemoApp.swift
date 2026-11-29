import Motion
import SwiftUI

@main
@MainActor
struct MotionDemoApp: App {
    var body: some Scene {
        WindowGroup {
            MotionDemoView()
                .preferredColorScheme(.dark)
        }
    }
}

@MainActor
private struct MotionDemoView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var playback = DemoPlayback()
    @State private var renderer: DemoRenderer = .swiftUI
    @State private var preset: DemoPreset = .stagger
    @State private var loops = false

    private let accent = Color(red: 0.74, green: 0.68, blue: 1)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Motion Demo")
                        .font(.largeTitle.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text("Play the same timeline in SwiftUI and UIKit.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Picker("Renderer", selection: $renderer) {
                    ForEach(DemoRenderer.allCases) { renderer in
                        Text(renderer.rawValue).tag(renderer)
                    }
                }
                .pickerStyle(.segmented)

                stage

                VStack(alignment: .leading, spacing: 10) {
                    Text("Timeline")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Picker("Timeline", selection: $preset) {
                        ForEach(DemoPreset.allCases) { preset in
                            Text(preset.rawValue).tag(preset)
                        }
                    }
                    .pickerStyle(.segmented)
                    Text(preset.detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Toggle("Loop", isOn: $loops)
                    .disabled(playback.status == .playing)

                controls
                Text(playback.status.text)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(22)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(Color(red: 0.065, green: 0.063, blue: 0.09).ignoresSafeArea())
        .tint(accent)
        .onChange(of: renderer) { _ in playback.reset() }
        .onChange(of: preset) { _ in playback.reset() }
        .onChange(of: scenePhase) { phase in
            if phase == .background { playback.cancel() }
        }
    }

    private var stage: some View {
        ZStack {
            StageGrid()
            switch renderer {
            case .swiftUI:
                SwiftUIDemoStage(player: playback.session.swiftUI)
                    .id(ObjectIdentifier(playback.session.swiftUI))
            case .uiKit:
                UIKitDemoStage(player: playback.session.uiKit)
                    .id(ObjectIdentifier(playback.session.uiKit))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 290)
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
                playback.play(preset.timeline, using: renderer, repeating: loops ? .forever : .once)
            } label: {
                Label("Play", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(.black)
            }
            .buttonStyle(.borderedProminent)
            .disabled(playback.status == .playing)

            Button("Cancel") { playback.cancel() }
                .buttonStyle(.bordered)
                .disabled(playback.status != .playing)

            Button("Reset") { playback.reset() }
                .buttonStyle(.bordered)
                .disabled(playback.status == .ready)
        }
        .controlSize(.large)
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
private final class DemoPlayback: ObservableObject {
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
            case .targetLost: "A target left the stage"
            case .error(let message): message
            }
        }
    }

    @Published private(set) var session = Session()
    @Published private(set) var status: Status = .ready

    func play(_ timeline: MotionTimeline<DemoTarget>, using renderer: DemoRenderer, repeating: MotionRepeat) {
        status = .playing
        let completion: @MainActor (MotionOutcome) -> Void = { [weak self] outcome in
            self?.status = switch outcome {
            case .finished: .finished
            case .cancelled: .cancelled
            case .targetLost: .targetLost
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
            status = .error(error.localizedDescription)
        }
    }

    func cancel() {
        session.swiftUI.cancel()
        session.uiKit.cancel()
    }

    func reset() {
        cancel()
        session = Session()
        status = .ready
    }
}
