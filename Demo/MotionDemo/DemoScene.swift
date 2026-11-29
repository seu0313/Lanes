import Motion
import SwiftUI
import UIKit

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
    let replay: @MainActor () -> Void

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
    @State private var isSceneVisible = false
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
                session: playback.session, status: status, replay: restart
            ))
            .frame(width: geometry.size.width, height: geometry.size.height)
            .transaction { transaction in
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
            .overlay(alignment: .top) { controls }
            .overlay(alignment: .bottom) {
                if case .error(let message) = status {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.white)
                        .padding(18)
                }
            }
            .task(id: canStart ? request : nil) {
                guard canStart, activeRequest != request else { return }
                await run(request)
            }
        }
        .background {
            DemoSceneAppearance { isVisible in
                isSceneVisible = isVisible
                if !isVisible { playback.cancel() }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .background(backdrop.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .statusBarHidden()
        .sheet(isPresented: $showsDefinition) {
            DemoDefinitionView(source: DemoDefinitionSource.read(for: scenario))
        }
        .onChange(of: scenePhase) { phase in
            if phase != .active { playback.cancel() }
        }
        .onDisappear { playback.cancel() }
    }

    private var canStart: Bool {
        isSceneVisible && scenePhase == .active && !showsDefinition
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Button {
                isSceneVisible = false
                playback.cancel()
                dismiss()
            } label: {
                controlLabel { Image(systemName: "chevron.left") }
            }
            .accessibilityLabel("Back to demos")

            Spacer()

            Button {
                restart()
            } label: {
                controlLabel { Image(systemName: "arrow.counterclockwise") }
            }
            .accessibilityLabel("Replay")
            .disabled(!canStart)

            Button {
                playback.cancel()
                renderer = renderer == .swiftUI ? .uiKit : .swiftUI
            } label: {
                controlLabel { Text(renderer.rawValue) }
            }
            .accessibilityLabel("Renderer")
            .accessibilityValue(renderer.rawValue)
            .accessibilityHint("Switches between SwiftUI and UIKit.")
            .disabled(!canStart)

            Button {
                playback.cancel()
                showsDefinition = true
            } label: {
                controlLabel { Text("Definition") }
            }
            .disabled(!canStart)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    private func restart() {
        guard canStart else { return }
        playback.cancel()
        replay += 1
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
        guard !Task.isCancelled, request.viewport.width > 0, request.viewport.height > 0 else { return }
        activeRequest = nil
        playback.reset()
        let sequence = timeline(request.viewport, request.reduceMotion)

        // Give both renderers a chance to register the targets after reset.
        for attempt in 0..<24 {
            do {
                await Task.yield()
                try Task.checkCancellation()
                guard canStart else { return }
                try playback.start(sequence, using: request.renderer)
                activeRequest = request
                return
            } catch is CancellationError {
                return
            } catch MotionError.missingTarget where attempt < 23 {
                do { try await Task.sleep(for: .milliseconds(16)) }
                catch { return }
            } catch {
                activeRequest = request
                playback.report(error)
                return
            }
        }
    }
}

@MainActor
private struct DemoSceneAppearance: UIViewControllerRepresentable {
    let onChange: @MainActor (Bool) -> Void

    func makeUIViewController(context: Context) -> Observer {
        let observer = Observer(nibName: nil, bundle: nil)
        observer.onChange = onChange
        return observer
    }

    func updateUIViewController(_ observer: Observer, context: Context) {
        observer.onChange = onChange
    }

    static func dismantleUIViewController(_ observer: Observer, coordinator: ()) {
        observer.stopReporting()
    }

    final class Observer: UIViewController {
        var onChange: (@MainActor (Bool) -> Void)?
        private var pendingReport: Task<Void, Never>?

        override func loadView() {
            let observerView = UIView()
            observerView.isUserInteractionEnabled = false
            view = observerView
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            report(true)
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            report(false)
        }

        func stopReporting() {
            pendingReport?.cancel()
            onChange = nil
        }

        private func report(_ isVisible: Bool) {
            pendingReport?.cancel()
            // Appearance callbacks can be delivered during a SwiftUI update.
            pendingReport = Task { @MainActor [weak self] in
                guard !Task.isCancelled else { return }
                self?.onChange?(isVisible)
            }
        }
    }
}
