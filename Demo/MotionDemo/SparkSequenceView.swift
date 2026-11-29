import Motion
import SwiftUI

@MainActor
struct SparkSequenceView: View {
    @Binding var renderer: DemoRenderer

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 56
    @ScaledMetric(relativeTo: .headline) private var buttonHeight: CGFloat = 58
    @StateObject private var playback = DemoPlayback()
    @State private var replay = 0
    @State private var showsDefinition = false

    private let ink = Color(red: 0.075, green: 0.065, blue: 0.13)
    private let violet = Color(red: 0.30, green: 0.23, blue: 0.76)

    private struct RunRequest: Equatable {
        let viewport: SparkViewport
        let reduceMotion: Bool
        let renderer: DemoRenderer
        let replay: Int
    }

    var body: some View {
        GeometryReader { geometry in
            let insets = geometry.safeAreaInsets
            let viewport = SparkViewport(
                width: geometry.size.width + insets.leading + insets.trailing,
                height: geometry.size.height + insets.top + insets.bottom
            )
            let request = RunRequest(viewport: viewport, reduceMotion: reduceMotion, renderer: renderer, replay: replay)

            ZStack {
                GeometryReader { canvas in
                    stage(in: viewport)
                        .frame(width: canvas.size.width, height: canvas.size.height)
                }
                .ignoresSafeArea()
                .accessibilityHidden(true)
                finale(availableHeight: geometry.size.height)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .overlay(alignment: .top) { controls }
            .overlay(alignment: .bottom) {
                if case .error(let message) = playback.status {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.white)
                        .padding(18)
                }
            }
            .task(id: request) { await run(request) }
        }
        .background(Color.black.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .statusBarHidden()
        .sheet(isPresented: $showsDefinition) {
            DemoDefinitionView(source: DemoDefinitionSource.read(for: .sparkSequence))
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background { playback.cancel() }
        }
        .onDisappear { playback.cancel() }
    }

    private func stage(in viewport: SparkViewport) -> some View {
        let card = RoundedRectangle(cornerRadius: viewport.cornerRadius, style: .continuous)
            .fill(.white)
            .frame(width: viewport.cardWidth, height: viewport.cardHeight)
        let mascotSize = viewport.mascotSize

        return ZStack {
            Color.black
            if reduceMotion {
                card
                target(.sparkCard) { Color.white.frame(width: viewport.width, height: viewport.height) }
                    .frame(width: viewport.width, height: viewport.height)
                    .opacity(hasSamples ? 1 : 0)
            } else {
                target(.sparkCard) { card }
                    .frame(width: viewport.cardWidth, height: viewport.cardHeight)
            }

            target(.sparkShadow) {
                Capsule()
                    .fill(Color.indigo.opacity(0.15))
                    .frame(width: mascotSize * 0.46, height: mascotSize * 0.075)
            }
            .frame(width: mascotSize * 0.46, height: mascotSize * 0.075)
            .offset(y: mascotSize * 0.39)

            target(.sparkMascot) {
                Image(decorative: "SparkMascot", bundle: .main)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: mascotSize, height: mascotSize)
            }
            .frame(width: mascotSize, height: mascotSize)
        }
        .frame(width: viewport.width, height: viewport.height)
        .clipped()
    }

    private func finale(availableHeight: CGFloat) -> some View {
        let finished = playback.status == .finished

        return VStack(spacing: 12) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    target(.sparkGuide) {
                        Text("SETUP COMPLETE")
                            .font(.caption.weight(.heavy))
                            .tracking(2.6)
                            .foregroundStyle(violet)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    target(.sparkTitle) {
                        Text("Your space\nis ready.")
                            .font(.system(size: titleSize, weight: .heavy))
                            .tracking(-1.8)
                            .foregroundStyle(ink)
                            .accessibilityAddTraits(.isHeader)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    target(.sparkDetail) {
                        Text("Start with the essentials. Make the rest your own.")
                            .font(.body)
                            .foregroundStyle(ink.opacity(0.70))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .frame(maxWidth: 476)
                .padding(.horizontal, 28)
                .frame(maxWidth: .infinity)
                .padding(.top, min(150, max(67, availableHeight * 0.23)))
                .padding(.bottom, 70)
            }
            .scrollIndicators(.hidden)
            .scrollDisabled(!finished)

            target(.sparkAction) {
                Button {
                    dismiss()
                } label: {
                    HStack {
                        Spacer(minLength: 0)
                        Text("Continue").font(.headline)
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.right").accessibilityHidden(true)
                    }
                    .padding(.horizontal, 21)
                    .frame(maxWidth: .infinity, minHeight: buttonHeight)
                    .background(violet, in: RoundedRectangle(cornerRadius: 20))
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: 476)
            .frame(height: buttonHeight)
            .padding(.horizontal, 28)
            .padding(.bottom, 18)
        }
        .opacity(hasSamples ? 1 : 0)
        .allowsHitTesting(finished)
        .accessibilityHidden(!finished)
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

    private var hasSamples: Bool {
        switch playback.status {
        case .playing, .finished, .cancelled, .targetLost: true
        case .ready, .error: false
        }
    }

    private func target<Content: View>(_ id: DemoTarget, @ViewBuilder content: () -> Content) -> some View {
        content()
            .demoAnimatedTarget(id, using: renderer, swiftUI: playback.session.swiftUI, uiKit: playback.session.uiKit)
            .id(ObjectIdentifier(playback.session.swiftUI))
    }

    private func run(_ request: RunRequest) async {
        guard request.viewport.width > 0, request.viewport.height > 0 else { return }
        playback.reset()
        let timeline = SparkSequence.timeline(in: request.viewport, reduceMotion: request.reduceMotion)

        // Allow freshly reset SwiftUI and UIKit targets to register before the initial sample.
        for attempt in 0..<24 {
            do {
                await Task.yield()
                try Task.checkCancellation()
                try playback.start(timeline, using: request.renderer)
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
