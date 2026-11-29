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
    enum Status: Equatable {
        case ready, playing, finished, cancelled, targetLost
        case error(String)
    }

    @Published private(set) var timeline = Timeline<ID> {}
    @Published private(set) var status: Status = .ready
    private(set) var targetIdentity = UUID()
    private var activeRun: UUID?

    func start() throws {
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
            try timeline.play(completion: completion)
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
        timeline.cancel()
    }

    func reset(to timeline: Timeline<ID>) {
        activeRun = nil
        cancel()
        targetIdentity = UUID()
        self.timeline = timeline
        status = .ready
    }
}
