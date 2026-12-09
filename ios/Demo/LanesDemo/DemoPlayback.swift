import Foundation
import Lanes
import SwiftUI

enum DemoRenderer: String, CaseIterable, Identifiable, Sendable {
    case swiftUI = "SwiftUI"
    case uiKit = "UIKit"

    var id: Self { self }
}

@MainActor
final class DemoPlayback<ID: Hashable & Sendable>: ObservableObject {
    enum Status: Equatable {
        case ready, playing, paused, finished, cancelled, targetLost
        case error(String)
    }

    @Published private(set) var timeline = Timeline<ID> {}
    @Published private(set) var status: Status = .ready
    private(set) var duration = 0.0
    private(set) var intervals: [MotionInterval<ID>] = []
    private(set) var targetIdentity = UUID()
    private var activeRun: UUID?

    func start(backward: Bool = false) throws {
        let previousRun = activeRun
        let run = UUID()
        activeRun = run

        let completion: @MainActor (MotionOutcome) -> Void = { [weak self] outcome in
            // Unbinding can finish a run during a SwiftUI update.
            Task { @MainActor [weak self] in
                // Swift 6 requires explicit self here because the enclosing closure also captures it weakly.
                guard let self, self.activeRun == run else { return }
                self.activeRun = nil
                self.status = switch outcome {
                case .finished: self.timeline.currentTime == self.duration ? .finished : .paused
                case .cancelled: .cancelled
                case .targetLost: .targetLost
                }
            }
        }

        do {
            let directed = backward ? timeline.backward : timeline.forward
            try directed.play(completion: completion)
        } catch {
            activeRun = previousRun
            throw error
        }
        status = .playing
    }

    func pause() {
        guard timeline.isPlaying else { return }
        timeline.pause()
        status = .paused
    }

    func seek(to seconds: Double) {
        do {
            try timeline.seek(seconds)
            if !timeline.isPlaying {
                status = timeline.currentTime == duration ? .finished : .paused
            }
        } catch {
            report(error)
        }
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
        duration = (try? timeline.duration()) ?? 0
        intervals = (try? timeline.intervals()) ?? []
        self.timeline = timeline
        status = .ready
    }
}
