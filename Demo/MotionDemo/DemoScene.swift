import Motion
import SwiftUI

struct DemoViewport: Equatable, Sendable {
    let width: Double
    let height: Double
    let fullWidth: Double
    let fullHeight: Double
}

@MainActor
struct DemoSceneContext<ID: Hashable & Sendable> {
    let viewport: DemoViewport
    let reduceMotion: Bool
    let renderer: DemoRenderer
    let session: DemoPlayback<ID>.Session
    let status: DemoPlayback<ID>.Status

    var finished: Bool { status == .finished }

    var hasSamples: Bool {
        switch status {
        case .playing, .finished, .cancelled, .targetLost: true
        case .ready, .error: false
        }
    }

    func target<Content: View>(
        _ id: ID,
        initiallyHidden: Bool = false,
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            .demoAnimatedTarget(id, using: renderer, swiftUI: session.swiftUI, uiKit: session.uiKit)
            .id(ObjectIdentifier(session.swiftUI))
            .opacity(initiallyHidden && !hasSamples ? 0 : 1)
            .accessibilityHidden(initiallyHidden && !finished)
    }
}

@MainActor
struct DemoScene<ID: Hashable & Sendable, Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Binding private var renderer: DemoRenderer
    @StateObject private var playback: DemoPlayback<ID>
    @State private var replay = 0
    @State private var activeRequest: RunRequest?
    @State private var showsDefinition = false

    private let scenario: DemoScenario
    private let backdrop: Color
    private let timeline: @MainActor (DemoViewport, Bool) -> MotionTimeline<ID>
    private let content: @MainActor (DemoSceneContext<ID>) -> Content

    private struct RunRequest: Equatable, Sendable {
        let viewport: DemoViewport
        let reduceMotion: Bool
        let renderer: DemoRenderer
        let replay: Int
    }

    init(
        _ scenario: DemoScenario,
        renderer: Binding<DemoRenderer>,
        backdrop: Color,
        timeline: @escaping @MainActor (DemoViewport, Bool) -> MotionTimeline<ID>,
        @ViewBuilder content: @escaping @MainActor (DemoSceneContext<ID>) -> Content
    ) {
        self.scenario = scenario
        _renderer = renderer
        self.backdrop = backdrop
        self.timeline = timeline
        self.content = content
        _playback = StateObject(wrappedValue: DemoPlayback<ID>())
    }

    var body: some View {
        GeometryReader { geometry in
            let insets = geometry.safeAreaInsets
            let viewport = DemoViewport(
                width: geometry.size.width,
                height: geometry.size.height,
                fullWidth: geometry.size.width + insets.leading + insets.trailing,
                fullHeight: geometry.size.height + insets.top + insets.bottom
            )
            let request = RunRequest(viewport: viewport, reduceMotion: reduceMotion, renderer: renderer, replay: replay)
            let status: DemoPlayback<ID>.Status = activeRequest == request ? playback.status : .ready

            content(DemoSceneContext(
                viewport: viewport, reduceMotion: reduceMotion, renderer: renderer,
                session: playback.session, status: status
            ))
            .frame(width: geometry.size.width, height: geometry.size.height)
            .overlay(alignment: .top) { controls }
            .overlay(alignment: .bottom) {
                if case .error(let message) = status {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.white)
                        .padding(18)
                }
            }
            .task(id: request) { await run(request) }
        }
        .background(backdrop.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .statusBarHidden()
        .sheet(isPresented: $showsDefinition) {
            DemoDefinitionView(source: DemoDefinitionSource.read(for: scenario))
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background { playback.cancel() }
        }
        .onDisappear { playback.cancel() }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Button {
                dismiss()
            } label: {
                controlLabel { Image(systemName: "chevron.left") }
            }
            .accessibilityLabel("Back to demos")

            Spacer()

            Button {
                replay += 1
            } label: {
                controlLabel { Image(systemName: "arrow.counterclockwise") }
            }
            .accessibilityLabel("Replay")

            Menu {
                Picker("Renderer", selection: $renderer) {
                    ForEach(DemoRenderer.allCases) { renderer in
                        Text(renderer.rawValue).tag(renderer)
                    }
                }
            } label: {
                controlLabel { Image(systemName: "ellipsis") }
            }
            .accessibilityLabel("Renderer")

            Button {
                showsDefinition = true
            } label: {
                controlLabel { Text("Definition") }
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    private func controlLabel<Label: View>(@ViewBuilder _ label: () -> Label) -> some View {
        label()
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 13)
            .frame(minWidth: 44, minHeight: 44)
            .background(.black.opacity(0.72), in: Capsule())
    }

    private func run(_ request: RunRequest) async {
        guard request.viewport.width > 0, request.viewport.height > 0 else { return }
        playback.reset()
        activeRequest = request
        let sequence = timeline(request.viewport, request.reduceMotion)

        // Give both renderers a chance to register the targets after reset.
        for attempt in 0..<24 {
            do {
                await Task.yield()
                try Task.checkCancellation()
                try playback.start(sequence, using: request.renderer)
                return
            } catch is CancellationError {
                return
            } catch MotionError.missingTarget where attempt < 23 {
                do { try await Task.sleep(for: .milliseconds(16)) }
                catch { return }
            } catch {
                playback.report(error)
                return
            }
        }
    }
}
