import Motion
import SwiftUI
import UIKit

enum DemoRenderer: String, CaseIterable, Identifiable {
    case swiftUI = "SwiftUI"
    case uiKit = "UIKit"

    var id: Self { self }
}

enum DemoStyle {
    static let tileSpacing: CGFloat = 18
    static let tileFill = 0.045
    static let tileBorder = 0.23
    static let tileInk = 0.96
}

@MainActor
struct SwiftUIDemoStage: View {
    let player: SwiftUIMotionPlayer<DemoTarget>
    let includesCenter: Bool

    var body: some View {
        HStack(spacing: DemoStyle.tileSpacing) {
            ForEach(DemoTarget.allCases, id: \.self) { target in
                ZStack {
                    if target != .center || includesCenter {
                        Image(systemName: target.symbol)
                            .font(.system(size: target.symbolSize, weight: .semibold))
                            .foregroundStyle(.white.opacity(DemoStyle.tileInk))
                            .frame(width: target.size, height: target.size)
                            .background(.white.opacity(DemoStyle.tileFill))
                            .overlay {
                                Rectangle()
                                    .strokeBorder(.white.opacity(DemoStyle.tileBorder), lineWidth: 1)
                            }
                            .motionTarget(target, player: player)
                    }
                }
                .frame(width: target.size, height: target.size)
            }
        }
    }
}

@MainActor
struct UIKitDemoStage: UIViewRepresentable {
    let player: UIKitMotionPlayer<DemoTarget>
    let includesCenter: Bool

    func makeUIView(context: Context) -> UIKitTileStageView {
        UIKitTileStageView(player: player, includesCenter: includesCenter)
    }

    func updateUIView(_ uiView: UIKitTileStageView, context: Context) {
        if !includesCenter { uiView.removeCenterTarget() }
    }

    static func dismantleUIView(_ uiView: UIKitTileStageView, coordinator: ()) {
        uiView.unbindTargets()
    }
}

@MainActor
final class UIKitTileStageView: UIView {
    private let player: UIKitMotionPlayer<DemoTarget>
    private var boundTargets: [DemoTarget] = []
    private var centerTile: UIView?

    init(player: UIKitMotionPlayer<DemoTarget>, includesCenter: Bool) {
        self.player = player
        super.init(frame: .zero)
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = DemoStyle.tileSpacing
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.centerXAnchor.constraint(equalTo: centerXAnchor),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        for target in DemoTarget.allCases {
            let slot = UIView()
            slot.translatesAutoresizingMaskIntoConstraints = false
            row.addArrangedSubview(slot)
            NSLayoutConstraint.activate([
                slot.widthAnchor.constraint(equalToConstant: target.size),
                slot.heightAnchor.constraint(equalToConstant: target.size),
            ])
            guard target != .center || includesCenter else { continue }

            let tile = makeTile(for: target)
            slot.addSubview(tile)
            NSLayoutConstraint.activate([
                tile.leadingAnchor.constraint(equalTo: slot.leadingAnchor),
                tile.trailingAnchor.constraint(equalTo: slot.trailingAnchor),
                tile.topAnchor.constraint(equalTo: slot.topAnchor),
                tile.bottomAnchor.constraint(equalTo: slot.bottomAnchor),
            ])
            do {
                try player.bind(tile, to: target)
                boundTargets.append(target)
                if target == .center { centerTile = tile }
            } catch {
                showBindingError(error)
                unbindTargets()
                break
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(player:)") }

    func removeCenterTarget() {
        guard let centerTile else { return }
        centerTile.removeFromSuperview()
        self.centerTile = nil
        boundTargets.removeAll { $0 == .center }
        player.unbind(.center)
    }

    func unbindTargets() {
        for target in boundTargets {
            player.unbind(target)
        }
        boundTargets.removeAll()
    }

    private func makeTile(for target: DemoTarget) -> UIView {
        let tile = UIView()
        tile.translatesAutoresizingMaskIntoConstraints = false
        tile.layer.borderWidth = 1
        tile.layer.borderColor = UIColor.white.withAlphaComponent(DemoStyle.tileBorder).cgColor

        let configuration = UIImage.SymbolConfiguration(pointSize: target.symbolSize, weight: .semibold)
        let icon = UIImageView(image: UIImage(systemName: target.symbol, withConfiguration: configuration))
        icon.contentMode = .center
        icon.tintColor = .white.withAlphaComponent(DemoStyle.tileInk)
        icon.backgroundColor = .white.withAlphaComponent(DemoStyle.tileFill)
        icon.translatesAutoresizingMaskIntoConstraints = false
        tile.addSubview(icon)

        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: tile.leadingAnchor),
            icon.trailingAnchor.constraint(equalTo: tile.trailingAnchor),
            icon.topAnchor.constraint(equalTo: tile.topAnchor),
            icon.bottomAnchor.constraint(equalTo: tile.bottomAnchor),
        ])
        return tile
    }

    private func showBindingError(_ error: Error) {
        let label = UILabel()
        label.text = error.localizedDescription
        label.textColor = .white
        label.font = .preferredFont(forTextStyle: .footnote)
        label.textAlignment = .center
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
        ])
    }
}
