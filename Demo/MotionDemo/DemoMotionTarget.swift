import Motion
import SwiftUI
import UIKit

extension View {
    @MainActor
    @ViewBuilder
    func demoAnimatedTarget<ID: Hashable & Sendable>(
        _ id: ID,
        using renderer: DemoRenderer,
        swiftUI: SwiftUIMotionPlayer<ID>,
        uiKit: UIKitMotionPlayer<ID>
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
private struct UIKitInterfaceTarget<ID: Hashable & Sendable, Content: View>: UIViewControllerRepresentable {
    let id: ID
    let player: UIKitMotionPlayer<ID>
    let content: Content

    func makeUIViewController(context: Context) -> HostedMotionTarget<ID, Content> {
        HostedMotionTarget(id: id, player: player, content: content)
    }

    func updateUIViewController(_ controller: HostedMotionTarget<ID, Content>, context: Context) {
        controller.host.rootView = content
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiViewController: HostedMotionTarget<ID, Content>, context: Context) -> CGSize? {
        guard proposal.height == nil, let width = proposal.width, width.isFinite else { return nil }
        let fitted = uiViewController.host.sizeThatFits(in: CGSize(width: width, height: UIView.layoutFittingExpandedSize.height))
        return CGSize(width: width, height: fitted.height)
    }

    static func dismantleUIViewController(_ controller: HostedMotionTarget<ID, Content>, coordinator: ()) {
        controller.unbind()
    }
}

@MainActor
private final class HostedMotionTarget<ID: Hashable & Sendable, Content: View>: UIViewController {
    let host: UIHostingController<Content>
    private let id: ID
    private let player: UIKitMotionPlayer<ID>
    private var isBound = false

    init(id: ID, player: UIKitMotionPlayer<ID>, content: Content) {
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
