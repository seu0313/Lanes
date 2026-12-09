#if os(iOS)
import Foundation
import QuartzCore

@MainActor
final class MotionDisplayLinkClock: MotionClock {
    private var displayLink: CADisplayLink?
    private var tick: (@MainActor (Double) -> Void)?

    var now: Double { CACurrentMediaTime() }

    func start(_ tick: @escaping @MainActor (Double) -> Void) {
        stop()
        self.tick = tick
        let target = Target(owner: self)
        let displayLink = CADisplayLink(target: target, selector: #selector(Target.fire(_:)))
        displayLink.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        self.displayLink = displayLink
        displayLink.add(to: .main, forMode: .common)
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        tick = nil
    }

    @MainActor
    private final class Target: NSObject {
        weak var owner: MotionDisplayLinkClock?

        init(owner: MotionDisplayLinkClock) {
            self.owner = owner
        }

        @objc func fire(_ sender: CADisplayLink) {
            guard let owner, owner.displayLink === sender else {
                sender.invalidate()
                return
            }
            owner.tick?(sender.timestamp)
        }
    }
}
#endif
