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

    var body: some View {
        HStack(spacing: DemoStyle.tileSpacing) {
            ForEach(DemoTarget.allCases, id: \.self) { target in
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
    }
}

@MainActor
struct UIKitDemoStage: UIViewRepresentable {
    let player: UIKitMotionPlayer<DemoTarget>

    func makeUIView(context: Context) -> UIKitTileStageView {
        UIKitTileStageView(player: player)
    }

    func updateUIView(_ uiView: UIKitTileStageView, context: Context) {}

    static func dismantleUIView(_ uiView: UIKitTileStageView, coordinator: ()) {
        uiView.unbindTargets()
    }
}

@MainActor
final class UIKitTileStageView: UIView {
    private let player: UIKitMotionPlayer<DemoTarget>
    private var boundTargets: [DemoTarget] = []

    init(player: UIKitMotionPlayer<DemoTarget>) {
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
            let tile = makeTile(for: target)
            row.addArrangedSubview(tile)
            do {
                try player.bind(tile, to: target)
                boundTargets.append(target)
            } catch {
                showBindingError(error)
                unbindTargets()
                break
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(player:)") }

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
            tile.widthAnchor.constraint(equalToConstant: target.size),
            tile.heightAnchor.constraint(equalToConstant: target.size),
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
