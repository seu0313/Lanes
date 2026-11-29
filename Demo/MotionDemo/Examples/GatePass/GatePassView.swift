import SwiftUI

@MainActor
struct GatePassView: View {
    @Binding var renderer: DemoRenderer

    var body: some View {
        DemoScene(.gatePass, renderer: $renderer, backdrop: Color(red: 0.07, green: 0.07, blue: 0.18), timeline: { viewport, reduced in
            GatePassTimeline.make(layout: GatePassLayout(width: viewport.width, height: viewport.height), reduceMotion: reduced)
        }) { context in
            GatePassStage(context: context)
        }
    }
}

@MainActor
private struct GatePassStage: View {
    let context: DemoSceneContext<GatePassTarget>

    private let ink = Color(red: 0.12, green: 0.12, blue: 0.25)
    private let accent = Color(red: 0.28, green: 0.25, blue: 0.72)

    var body: some View {
        let layout = GatePassLayout(width: context.viewport.width, height: context.viewport.height)
        let pocket = !context.hasSamples && !context.reduceMotion

        VStack {
            Spacer(minLength: 56)
            ZStack {
                RoundedRectangle(cornerRadius: 21)
                    .fill(.white.opacity(0.10))
                    .frame(width: layout.pocketWidth * 0.93, height: layout.pocketHeight)
                    .offset(y: layout.pocketOffset + 11)

                context.target(.card) {
                    RoundedRectangle(cornerRadius: max(18, 31 * layout.unit))
                        .fill(LinearGradient(colors: [.white, Color(red: 0.91, green: 0.91, blue: 1)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                }
                .frame(width: layout.ticketWidth, height: layout.ticketHeight)
                .scaleEffect(x: pocket ? layout.pocketScaleX : 1, y: pocket ? layout.pocketScaleY : 1)
                .offset(y: pocket ? layout.pocketOffset : 0)

                ticket(layout)

                context.target(.walletLabel) {
                    HStack(spacing: 10) {
                        Image(systemName: "airplane")
                            .font(.system(size: 19 * layout.unit, weight: .semibold))
                            .foregroundStyle(accent)
                        VStack(alignment: .leading, spacing: 3 * layout.unit) {
                            Text("Boarding pass").font(.system(size: 16 * layout.unit, weight: .bold))
                            Text("ND 724 · Copenhagen").font(.system(size: 12 * layout.unit))
                                .foregroundStyle(ink.opacity(0.65))
                        }
                    }
                    .foregroundStyle(ink)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(width: layout.pocketWidth, height: layout.pocketHeight)
                .offset(y: layout.pocketOffset)
                .accessibilityHidden(context.finished)
            }
            .frame(width: layout.ticketWidth, height: layout.ticketHeight)
            Spacer(minLength: 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RadialGradient(colors: [Color(red: 0.19, green: 0.16, blue: 0.40), .clear],
                           center: .center, startRadius: 12, endRadius: 310)
                .ignoresSafeArea()
        }
    }

    private func ticket(_ layout: GatePassLayout) -> some View {
        let u = layout.unit
        return VStack(spacing: 10 * u) {
            context.target(.flight, initiallyHidden: true) {
                VStack(alignment: .leading, spacing: 5 * u) {
                    Text("BOARDING PASS")
                        .font(.system(size: 11 * u, weight: .heavy)).tracking(2)
                        .foregroundStyle(accent)
                    HStack {
                        airport("ICN", city: "Seoul", unit: u)
                        Spacer()
                        Image(systemName: "airplane").foregroundStyle(accent)
                        Spacer()
                        airport("CPH", city: "Copenhagen", unit: u)
                    }
                }
                .foregroundStyle(ink)
            }
            .frame(height: 99 * u)

            context.target(.boarding, initiallyHidden: true) {
                HStack {
                    field("Gate", value: "A12", unit: u)
                    Spacer()
                    field("Seat", value: "18A", unit: u)
                    Spacer()
                    field("Boarding", value: "17:25", unit: u)
                }
                .padding(.horizontal, 13 * u)
                .frame(maxHeight: .infinity)
                .foregroundStyle(ink)
                .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 13))
            }
            .frame(height: 67 * u)

            context.target(.barcode, initiallyHidden: true) {
                VStack(spacing: 8 * u) {
                    Divider()
                    Canvas { canvas, size in
                        let slot = size.width / 47
                        var bars = Path()
                        for index in 0..<47 {
                            let thickness: CGFloat = index.isMultiple(of: 3) ? 0.76 : 0.29
                            bars.addRect(CGRect(x: CGFloat(index) * slot, y: 0, width: slot * thickness, height: size.height))
                        }
                        canvas.fill(bars, with: .color(ink))
                    }
                    .frame(height: 46 * u)
                    .accessibilityHidden(true)
                    Text("ND 724 · 18A · ZONE 2")
                        .font(.system(size: 10 * u, weight: .medium, design: .monospaced))
                        .foregroundStyle(ink.opacity(0.64))
                }
            }
            .frame(height: 92 * u)

            context.target(.passenger, initiallyHidden: true) {
                HStack {
                    Text("MINA PARK").font(.system(size: 13 * u, weight: .bold))
                    Spacer()
                    Text("Flight ND 724").font(.system(size: 12 * u)).foregroundStyle(ink.opacity(0.68))
                }
                .foregroundStyle(ink)
            }
            .frame(height: 44 * u)
        }
        .padding(.horizontal, 19 * u)
        .foregroundStyle(ink)
        .frame(width: layout.ticketWidth, height: layout.ticketHeight)
    }

    private func airport(_ code: String, city: String, unit: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(code).font(.system(size: 35 * unit, weight: .black, design: .rounded))
            Text(city).font(.system(size: 12 * unit)).foregroundStyle(ink.opacity(0.66))
        }
    }

    private func field(_ label: String, value: String, unit: Double) -> some View {
        VStack(alignment: .leading, spacing: 3 * unit) {
            Text(label).font(.system(size: 11 * unit)).foregroundStyle(ink.opacity(0.66))
            Text(value).font(.system(size: 19 * unit, weight: .bold, design: .monospaced))
        }
    }
}
