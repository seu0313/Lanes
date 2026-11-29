import Foundation
import Motion
import SwiftUI

@MainActor
struct ArrivalView: View {
    @Binding var renderer: DemoRenderer

    private static let document = Result {
        guard let url = DemoDefinitionSource.url(for: .arrival) else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try MotionDocument(contentsOf: url)
    }

    var body: some View {
        switch Self.document {
        case .success(let document):
            DemoScene(.arrival, renderer: $renderer, backdrop: ArrivalStage.backdrop, timeline: { _, reduced in
                document.timeline(reduceMotion: reduced)
            }) { context in
                ArrivalStage(context: context)
            }
        case .failure(let error):
            VStack(spacing: 12) {
                Text("Couldn’t load Arrival").font(.headline)
                Text(error.localizedDescription).font(.footnote).foregroundStyle(.secondary)
            }
            .padding(24)
        }
    }
}

@MainActor
private struct ArrivalStage: View {
    static let backdrop = Color(red: 21 / 255, green: 17 / 255, blue: 38 / 255)

    let context: DemoSceneContext<String>

    private let accent = Color(red: 0.72, green: 0.63, blue: 1)
    private let ink = Color(red: 0.12, green: 0.09, blue: 0.22)

    var body: some View {
        let columnWidth = max(0, min(380, context.viewport.width - 48))

        ScrollView {
            VStack(spacing: 14) {
                context.target("card", initiallyHidden: true) { card }
                    .frame(width: columnWidth, height: 158)
                    .padding(.bottom, 9)

                context.target("badge", initiallyHidden: true) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(ink)
                        .frame(width: 52, height: 52)
                        .background(accent, in: Circle())
                }
                .frame(width: 52, height: 52)
                .accessibilityHidden(true)

                context.target("title", initiallyHidden: true) {
                    Text("Arrival confirmed")
                        .font(.largeTitle.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                }
                .frame(width: columnWidth)

                context.target("detail", initiallyHidden: true) {
                    Text("Your Kyoto pass is ready.")
                        .font(.body)
                        .foregroundStyle(.white.opacity(0.72))
                }
                .frame(width: columnWidth)

                context.target("action", initiallyHidden: true) {
                    Button {
                        context.replay()
                    } label: {
                        Label("Replay", systemImage: "arrow.counterclockwise")
                            .font(.headline)
                            .foregroundStyle(ink)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(!context.finished)
                }
                .frame(width: columnWidth)
                .padding(.top, 10)
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: max(0, context.viewport.height - 68))
            .padding(.top, 54)
            .padding(.bottom, 14)
        }
        .scrollIndicators(.hidden)
    }

    private var card: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 7) {
                Text("ARRIVAL")
                    .font(.caption.monospaced().weight(.bold))
                    .tracking(3)
                    .foregroundStyle(accent)
                Text("Kyoto")
                    .font(.system(size: 39, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            Spacer(minLength: 8)
            Image(systemName: "airplane.arrival")
                .font(.system(size: 23, weight: .semibold))
                .frame(width: 54, height: 54)
                .foregroundStyle(accent)
                .background(accent.opacity(0.13), in: RoundedRectangle(cornerRadius: 15))
                .accessibilityHidden(true)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            LinearGradient(
                colors: [Color(red: 0.26, green: 0.17, blue: 0.38), Color(red: 0.15, green: 0.10, blue: 0.25)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .overlay(alignment: .top) {
                LinearGradient(colors: [Color(red: 0.45, green: 0.31, blue: 0.81), accent],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(height: 6)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(accent.opacity(0.3)))
    }
}
