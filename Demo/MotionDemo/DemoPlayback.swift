import Foundation
import Motion
import SwiftUI

enum DemoRenderer: String, CaseIterable, Identifiable, Sendable {
    case swiftUI = "SwiftUI"
    case uiKit = "UIKit"

    var id: Self { self }
}

@MainActor
final class DemoPlayback<ID: Hashable & Sendable>: ObservableObject {
    struct Session {
        let swiftUI: SwiftUIMotionPlayer<ID>
        let uiKit: UIKitMotionPlayer<ID>

        @MainActor
        init() {
            swiftUI = SwiftUIMotionPlayer()
            uiKit = UIKitMotionPlayer()
        }
    }

    enum Status: Equatable {
        case ready, playing, finished, cancelled, targetLost
        case error(String)
    }

    @Published private(set) var session: Session
    @Published private(set) var status: Status = .ready
    private var activeRun: UUID?

    init() {
        session = Session()
    }

    func start(_ timeline: MotionTimeline<ID>, using renderer: DemoRenderer) throws {
        guard activeRun == nil else { throw MotionError.busy }
        let run = UUID()
        activeRun = run

        let completion: @MainActor (MotionOutcome) -> Void = { [weak self] outcome in
            // Unbinding can finish a run during a SwiftUI update.
            Task { @MainActor [weak self] in
                guard let self, activeRun == run else { return }
                activeRun = nil
                status = switch outcome {
                case .finished: .finished
                case .cancelled: .cancelled
                case .targetLost: .targetLost
                }
            }
        }

        do {
            switch renderer {
            case .swiftUI:
                try session.swiftUI.play(timeline, completion: completion)
            case .uiKit:
                try session.uiKit.play(timeline, completion: completion)
            }
        } catch {
            activeRun = nil
            throw error
        }
        status = .playing
    }

    func report(_ error: Error) {
        status = .error(error.localizedDescription)
    }

    func cancel() {
        session.swiftUI.cancel()
        session.uiKit.cancel()
    }

    func reset() {
        activeRun = nil
        cancel()
        session = Session()
        status = .ready
    }
}
