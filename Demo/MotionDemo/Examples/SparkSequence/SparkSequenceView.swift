import SwiftUI

@MainActor
struct SparkSequenceView: View {
    @Binding var renderer: DemoRenderer

    var body: some View {
        DemoScene(.sparkSequence, renderer: $renderer, backdrop: .black, timeline: { viewport, reduceMotion in
            SparkSequence.timeline(
                in: SparkViewport(width: viewport.fullWidth, height: viewport.fullHeight),
                reduceMotion: reduceMotion
            )
        }) { context in
            SparkSequenceLayout(context: context)
        }
    }
}

@MainActor
private struct SparkSequenceLayout: View {
    let context: DemoSceneContext<SparkTarget>

    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 56
    @ScaledMetric(relativeTo: .headline) private var buttonHeight: CGFloat = 58

    private let ink = Color(red: 0.075, green: 0.065, blue: 0.13)
    private let violet = Color(red: 0.30, green: 0.23, blue: 0.76)

    var body: some View {
        let viewport = SparkViewport(width: context.viewport.fullWidth, height: context.viewport.fullHeight)
        ZStack {
            GeometryReader { canvas in
                stage(in: viewport)
                    .frame(width: canvas.size.width, height: canvas.size.height)
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)

            finale(availableHeight: context.viewport.height)
        }
    }

    private func stage(in viewport: SparkViewport) -> some View {
        let card = RoundedRectangle(cornerRadius: viewport.cornerRadius, style: .continuous)
            .fill(.white)
            .frame(width: viewport.cardWidth, height: viewport.cardHeight)
        let mascotSize = viewport.mascotSize

        return ZStack {
            Color.black
            if context.reduceMotion {
                card
                context.target(.sparkCard) { Color.white.frame(width: viewport.width, height: viewport.height) }
                    .frame(width: viewport.width, height: viewport.height)
                    .opacity(context.hasSamples ? 1 : 0)
            } else {
                context.target(.sparkCard) { card }
                    .frame(width: viewport.cardWidth, height: viewport.cardHeight)
            }

            context.target(.sparkShadow) {
                Capsule()
                    .fill(Color.indigo.opacity(0.15))
                    .frame(width: mascotSize * 0.46, height: mascotSize * 0.075)
            }
            .frame(width: mascotSize * 0.46, height: mascotSize * 0.075)
            .offset(y: mascotSize * 0.39)

            context.target(.sparkMascot) {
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
        let finished = context.finished

        return VStack(spacing: 12) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    context.target(.sparkGuide) {
                        Text("SETUP COMPLETE")
                            .font(.caption.weight(.heavy))
                            .tracking(2.6)
                            .foregroundStyle(violet)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    context.target(.sparkTitle) {
                        Text("Your space\nis ready.")
                            .font(.system(size: titleSize, weight: .heavy))
                            .tracking(-1.8)
                            .foregroundStyle(ink)
                            .accessibilityAddTraits(.isHeader)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    context.target(.sparkDetail) {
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

            context.target(.sparkAction) {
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
        .opacity(context.hasSamples ? 1 : 0)
        .allowsHitTesting(finished)
        .accessibilityHidden(!finished)
    }
}
