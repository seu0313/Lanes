import Motion
import SwiftUI
import UIKit

@MainActor
struct InterfaceDemoStage: View {
    let interface: DemoInterface
    let renderer: DemoRenderer
    let swiftUIPlayer: SwiftUIMotionPlayer<DemoTarget>
    let uiKitPlayer: UIKitMotionPlayer<DemoTarget>

    var body: some View {
        Group {
            switch interface {
            case .inbox: inbox
            case .nowPlaying: nowPlaying
            case .checkout: checkout
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Color(red: 0.10, green: 0.105, blue: 0.15))
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(.white.opacity(0.12), lineWidth: 1)
        }
    }

    private var inbox: some View {
        let messages = [
            ("Mina Park", "The review notes are ready", "Now", "person.fill", Color.indigo),
            ("Studio Team", "Friday's demo agenda", "2m", "person.2.fill", Color.teal),
            ("Alex Chen", "Updated the motion spec", "5m", "paperplane.fill", Color.orange),
        ]
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Inbox").font(.title3.bold())
                Spacer()
                Text("3 unread")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            target(.inboxBanner, height: 35) {
                Label("Synced 3 new messages", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.mint)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .background(.mint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            }

            ForEach(DemoTarget.inboxMessages.indices, id: \.self) { index in
                let (name, subject, time, symbol, tint) = messages[index]
                target(DemoTarget.inboxMessages[index], height: 54) {
                    HStack(spacing: 10) {
                        Image(systemName: symbol)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(tint)
                            .frame(width: 32, height: 32)
                            .background(tint.opacity(0.18), in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(name).font(.subheadline.weight(.semibold))
                            Text(subject).font(.caption).foregroundStyle(.secondary)
                        }
                        .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(time).font(.caption2).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .frame(maxHeight: .infinity)
                    .background(.white.opacity(index == 0 ? 0.10 : 0.06), in: RoundedRectangle(cornerRadius: 12))
                }
            }

            target(.inboxFooter, height: 20) {
                Text("Updated just now")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var nowPlaying: some View {
        let queue = [("Blue Hour", "3:18"), ("Open Water", "4:02")]
        return VStack(alignment: .leading, spacing: 10) {
            Text("Now Playing").font(.title3.bold())

            HStack(spacing: 14) {
                target(.cover, height: 76) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14)
                            .fill(LinearGradient(colors: [.indigo, .teal], startPoint: .topLeading, endPoint: .bottomTrailing))
                        Image(systemName: "waveform")
                            .font(.title.weight(.medium))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 76)

                target(.trackInfo, height: 76) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("After the Rain").font(.headline)
                        Text("North Coast").font(.subheadline).foregroundStyle(.secondary)
                        Text("Field Recordings").font(.caption).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                }
            }

            target(.transport, height: 66) {
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Text("1:24").font(.caption2.monospacedDigit())
                        ProgressView(value: 0.4).tint(.mint)
                        Text("3:30").font(.caption2.monospacedDigit())
                    }
                    HStack(spacing: 27) {
                        Image(systemName: "backward.fill")
                        Image(systemName: "pause.circle.fill").font(.title2)
                        Image(systemName: "forward.fill")
                    }
                    .font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityLabel("Playback preview at one minute twenty-four seconds")
            }

            Text("Up Next").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(DemoTarget.queueItems.indices, id: \.self) { index in
                let (title, length) = queue[index]
                target(DemoTarget.queueItems[index], height: 27) {
                    HStack {
                        Image(systemName: "music.note").foregroundStyle(.mint)
                        Text(title).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(length).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .font(.caption)
                }
            }
        }
    }

    private var checkout: some View {
        let receipt = [("Fieldwork Headphones", "$84.00"), ("Shipping", "$5.00"), ("Tax", "$7.12")]
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                target(.paymentCheck, height: 52) {
                    Image(systemName: "checkmark")
                        .font(.title3.bold())
                        .foregroundStyle(.mint)
                        .frame(width: 52, height: 52)
                        .background(.mint.opacity(0.16), in: Circle())
                }
                .frame(width: 52)

                target(.orderStatus, height: 58) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Payment confirmed").font(.headline)
                        Text("Order MO-2046").font(.caption).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                }
            }

            VStack(spacing: 6) {
                ForEach(DemoTarget.receiptLines.indices, id: \.self) { index in
                    let (label, value) = receipt[index]
                    target(DemoTarget.receiptLines[index], height: 27) {
                        HStack {
                            Text(label).lineLimit(1)
                            Spacer(minLength: 4)
                            Text(value).monospacedDigit()
                        }
                        .font(.subheadline)
                    }
                }
                Divider()
                target(.receiptTotal, height: 42) {
                    HStack {
                        Text("Total paid")
                        Spacer()
                        Text("$96.12").monospacedDigit()
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.mint)
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private func target<Content: View>(
        _ id: DemoTarget,
        height: CGFloat,
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .demoAnimatedTarget(id, using: renderer, swiftUI: swiftUIPlayer, uiKit: uiKitPlayer)
            .frame(height: height)
    }
}

extension View {
    @MainActor
    @ViewBuilder
    func demoAnimatedTarget(
        _ id: DemoTarget,
        using renderer: DemoRenderer,
        swiftUI: SwiftUIMotionPlayer<DemoTarget>,
        uiKit: UIKitMotionPlayer<DemoTarget>
    ) -> some View {
        switch renderer {
        case .swiftUI:
            motionTarget(id, player: swiftUI)
        case .uiKit:
            UIKitInterfaceTarget(id: id, player: uiKit, content: self)
        }
    }
}

@MainActor
private struct UIKitInterfaceTarget<Content: View>: UIViewControllerRepresentable {
    let id: DemoTarget
    let player: UIKitMotionPlayer<DemoTarget>
    let content: Content

    func makeUIViewController(context: Context) -> HostedMotionTarget<Content> {
        HostedMotionTarget(id: id, player: player, content: content)
    }

    func updateUIViewController(_ controller: HostedMotionTarget<Content>, context: Context) {
        controller.host.rootView = content
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiViewController: HostedMotionTarget<Content>, context: Context) -> CGSize? {
        guard proposal.height == nil, let width = proposal.width, width.isFinite else { return nil }
        let fitted = uiViewController.host.sizeThatFits(in: CGSize(width: width, height: UIView.layoutFittingExpandedSize.height))
        return CGSize(width: width, height: fitted.height)
    }

    static func dismantleUIViewController(_ controller: HostedMotionTarget<Content>, coordinator: ()) {
        controller.unbind()
    }
}

@MainActor
private final class HostedMotionTarget<Content: View>: UIViewController {
    let host: UIHostingController<Content>
    private let id: DemoTarget
    private let player: UIKitMotionPlayer<DemoTarget>
    private var isBound = false

    init(id: DemoTarget, player: UIKitMotionPlayer<DemoTarget>, content: Content) {
        self.id = id
        self.player = player
        host = UIHostingController(rootView: content)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(id:player:content:)") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        // SwiftUI owns the representable container's layout. Animate a child inside it.
        let target = UIView()
        target.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(target)
        NSLayoutConstraint.activate([
            target.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            target.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            target.topAnchor.constraint(equalTo: view.topAnchor),
            target.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        addChild(host)
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        target.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: target.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: target.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: target.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: target.bottomAnchor),
        ])
        host.didMove(toParent: self)

        isBound = (try? player.bind(target, to: id)) != nil
    }

    func unbind() {
        guard isBound else { return }
        isBound = false
        player.unbind(id)
    }
}
