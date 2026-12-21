import UIKit

/// Runs a closure on every screen refresh until it returns `false`.
@MainActor
final class DisplayLinkAnimator: NSObject {
    typealias Step = (CFTimeInterval) -> Bool

    private var displayLink: CADisplayLink?
    private var step: Step?

    /// The display link keeps this object alive while running, so owners must capture themselves weakly in `step`.
    func start(_ step: @escaping Step) {
        stop()
        self.step = step
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        step = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        // Only stops if the step did not start another animation in the meantime.
        if let step, !step(link.targetTimestamp), displayLink === link { stop() }
    }
}
