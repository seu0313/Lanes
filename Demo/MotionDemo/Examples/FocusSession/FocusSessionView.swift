import SwiftUI

@MainActor
struct FocusSessionView: View {
    @Binding var renderer: DemoRenderer

    var body: some View {
        DemoScene(.focusSession, renderer: $renderer, backdrop: Color(red: 0.04, green: 0.10, blue: 0.12), timeline: { viewport, reduced in
            FocusSessionTimeline.make(layout: FocusSessionLayout(width: viewport.width, height: viewport.height), reduceMotion: reduced)
        }) { context in
            FocusSessionStage(context: context)
        }
    }
}

@MainActor
private struct FocusSessionStage: View {
    let context: DemoSceneContext<FocusSessionTarget>

    private let mint = Color(red: 0.52, green: 0.96, blue: 0.79)

    var body: some View {
        let layout = FocusSessionLayout(width: context.viewport.width, height: context.viewport.height)
        VStack(spacing: 14 * layout.unit) {
            Spacer(minLength: 52)
            instrument(layout)
                .padding(.bottom, 8 * layout.unit)

            context.target(.title, initiallyHidden: true) {
                VStack(spacing: 5 * layout.unit) {
                    Text("Ready to focus")
                        .font(.system(size: 30 * layout.unit, weight: .heavy, design: .rounded))
                        .accessibilityAddTraits(.isHeader)
                    Text("A dedicated block for your next task.")
                        .font(.system(size: 14 * layout.unit))
                        .foregroundStyle(.white.opacity(0.66))
                }
                .frame(maxWidth: .infinity)
                .foregroundStyle(.white)
            }
            .frame(height: 62 * layout.unit)

            context.target(.summary, initiallyHidden: true) {
                HStack(spacing: 10) {
                    Label("25-minute block", systemImage: "clock")
                    Spacer(minLength: 8)
                    Label("Deep work", systemImage: "moon.stars")
                }
                .font(.system(size: 12 * layout.unit, weight: .semibold))
                .foregroundStyle(mint)
                .padding(.horizontal, 15 * layout.unit)
                .frame(maxHeight: .infinity)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
            }
            .frame(width: max(1, min(352, context.viewport.width - 40)), height: 58 * layout.unit)
            Spacer(minLength: 10)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RadialGradient(colors: [Color(red: 0.10, green: 0.28, blue: 0.24), .clear],
                           center: .center, startRadius: 16, endRadius: 350)
                .ignoresSafeArea()
        }
    }

    private func instrument(_ layout: FocusSessionLayout) -> some View {
        let size = layout.diameter
        let resting = !context.hasSamples && !context.reduceMotion
        return ZStack {
            context.target(.dial) {
                ZStack {
                    Circle().fill(Color(red: 0.075, green: 0.17, blue: 0.17))
                    Circle().strokeBorder(.white.opacity(0.12), lineWidth: 1)
                    ForEach(0..<24) { tick in
                        Capsule()
                            .fill(.white.opacity(tick.isMultiple(of: 6) ? 0.44 : 0.20))
                            .frame(width: 1.5, height: tick.isMultiple(of: 6) ? 8 : 5)
                            .offset(y: -size * 0.38)
                            .rotationEffect(.degrees(Double(tick) * 15))
                    }
                }
            }
            .frame(width: size, height: size)
            .scaleEffect(resting ? 0.76 : 1)
            .offset(y: resting ? layout.lift : 0)
            .accessibilityHidden(true)

            context.target(.arc) {
                Circle()
                    .trim(from: 0.025, to: 0.79)
                    .stroke(AngularGradient(colors: [mint.opacity(0.2), mint, mint], center: .center),
                            style: StrokeStyle(lineWidth: max(3, size * 0.026), lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(max(3, size * 0.028))
            }
            .frame(width: size, height: size)
            .rotationEffect(.radians(resting ? -1.62 : 0))
            .scaleEffect(resting ? 0.76 : 1)
            .opacity(resting ? 0.55 : 1)
            .offset(y: resting ? layout.lift : 0)
            .accessibilityHidden(true)

            if !context.reduceMotion {
                context.target(.pulse, initiallyHidden: true) {
                    Circle().strokeBorder(mint.opacity(0.67), lineWidth: 2)
                }
                .frame(width: size, height: size)
                .accessibilityHidden(true)
            }

            context.target(.timer, initiallyHidden: true) {
                VStack(spacing: 3) {
                    Text("25:00").font(.system(size: size * 0.21, weight: .bold, design: .monospaced))
                    Text("SESSION").font(.system(size: size * 0.048, weight: .heavy)).tracking(2)
                        .foregroundStyle(mint)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .foregroundStyle(.white)
                .accessibilityLabel("25-minute focus session")
            }
            .frame(width: size, height: size * 0.45)
        }
        .frame(width: size, height: size)
    }
}
