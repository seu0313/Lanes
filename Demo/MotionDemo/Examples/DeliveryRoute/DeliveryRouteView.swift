import SwiftUI

@MainActor
struct DeliveryRouteView: View {
    @Binding var renderer: DemoRenderer

    var body: some View {
        DemoScene(.deliveryRoute, renderer: $renderer, backdrop: Color(red: 0.08, green: 0.105, blue: 0.12), timeline: { viewport, reduced in
            DeliveryRouteTimeline.make(layout: DeliveryRouteLayout(width: viewport.width, height: viewport.height), reduceMotion: reduced)
        }) { context in
            DeliveryRouteStage(context: context)
        }
    }
}

@MainActor
private struct DeliveryRouteStage: View {
    let context: DemoSceneContext<DeliveryRouteTarget>

    private let apricot = Color(red: 1, green: 0.75, blue: 0.48)
    private let ink = Color(red: 0.18, green: 0.11, blue: 0.08)

    var body: some View {
        let layout = DeliveryRouteLayout(width: context.viewport.width, height: context.viewport.height)
        let u = layout.unit
        VStack(alignment: .leading, spacing: 12 * u) {
            Spacer(minLength: 49)
            HStack(alignment: .firstTextBaseline) {
                Text("Delivery route")
                    .font(.system(size: 32 * u, weight: .heavy, design: .rounded))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text("DR 2084").font(.system(size: 11 * u, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.64))
            }

            routePanel(layout)
            deliveryDetails(layout)
            Spacer(minLength: 8)
        }
        .frame(width: layout.panelWidth)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(.white)
        .background {
            RadialGradient(colors: [Color(red: 0.15, green: 0.25, blue: 0.24), .clear],
                           center: .center, startRadius: 0, endRadius: 330)
                .ignoresSafeArea()
        }
    }

    private func routePanel(_ layout: DeliveryRouteLayout) -> some View {
        let span = layout.routeWidth
        let u = layout.unit
        return ZStack {
            RoundedRectangle(cornerRadius: 24).fill(Color(red: 0.105, green: 0.19, blue: 0.20))
            mapGrid
            ZStack {
                Capsule()
                    .fill(.white.opacity(0.14))
                    .frame(width: span, height: 4)

                context.target(.progress, initiallyHidden: true) {
                    Capsule().fill(apricot)
                }
                .frame(width: span, height: 4)

                Circle().fill(apricot).frame(width: 11, height: 11)
                    .offset(x: -span / 2)
                waypoint(.hub)
                waypoint(.destination)
                    .offset(x: span / 2)

                label("Depot", x: -span / 2, unit: u)
                label("Local hub", x: 0, unit: u)
                label("Front door", x: span / 2, unit: u)

                context.target(.parcel) {
                    Image(systemName: "shippingbox.fill")
                        .font(.system(size: 19 * u, weight: .semibold))
                        .foregroundStyle(ink)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(apricot, in: RoundedRectangle(cornerRadius: 13))
                }
                .frame(width: 41 * u, height: 41 * u)
                .offset(x: parcelOffset(span: span), y: -36)
                .accessibilityHidden(true)
            }
            .offset(y: 17)
        }
        .frame(width: layout.panelWidth, height: layout.routeHeight)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(.white.opacity(0.09), lineWidth: 1) }
    }

    private func parcelOffset(span: Double) -> Double {
        if context.reduceMotion { return span / 2 }
        return context.hasSamples ? 0 : -span / 2
    }

    private func waypoint(_ id: DeliveryRouteTarget) -> some View {
        context.target(id) {
            Circle().fill(Color(red: 0.105, green: 0.19, blue: 0.20))
                .overlay { Circle().strokeBorder(apricot, lineWidth: 2) }
        }
        .frame(width: 12, height: 12)
        .accessibilityHidden(true)
    }

    private func label(_ text: String, x: Double, unit: Double) -> some View {
        Text(text)
            .font(.system(size: 11 * unit, weight: .semibold))
            .foregroundStyle(.white.opacity(0.74))
            .offset(x: x, y: 17)
    }

    private var mapGrid: some View {
        Canvas { context, size in
            let spacing: CGFloat = 24
            var streets = Path()
            for x in stride(from: CGFloat.zero, through: size.width + size.height, by: spacing) {
                streets.move(to: CGPoint(x: x, y: 0))
                streets.addLine(to: CGPoint(x: x - size.height * 0.76, y: size.height))
            }
            for y in stride(from: CGFloat.zero, through: size.height + 38, by: spacing) {
                streets.move(to: CGPoint(x: 0, y: y))
                streets.addLine(to: CGPoint(x: size.width, y: y - 38))
            }
            context.stroke(streets, with: .color(.white.opacity(0.065)), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }

    private func deliveryDetails(_ layout: DeliveryRouteLayout) -> some View {
        let u = layout.unit
        return VStack(spacing: 9 * u) {
            context.target(.confirmation, initiallyHidden: true) {
                HStack(spacing: 12 * u) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 26 * u, weight: .semibold))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Delivered").font(.system(size: 19 * u, weight: .bold))
                        Text("Left at the front door").font(.system(size: 12 * u))
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(ink)
                .padding(.horizontal, 15 * u)
                .frame(maxHeight: .infinity)
                .background(apricot, in: RoundedRectangle(cornerRadius: 18))
            }
            .frame(height: 71 * u)

            context.target(.arrival, initiallyHidden: true) {
                HStack {
                    Label("Arrival", systemImage: "clock")
                    Spacer()
                    Text("Today, 11:42 AM").monospacedDigit()
                }
                .font(.system(size: 12 * u, weight: .medium))
                .foregroundStyle(.white.opacity(0.76))
                .padding(.horizontal, 10 * u)
                .frame(maxHeight: .infinity)
            }
            .frame(height: 29 * u)
        }
    }
}
