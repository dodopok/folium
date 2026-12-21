import UIKit

/// One book on the bookcase. It shows a slice of the image of its shelf.
final class SpineLayer: CALayer {
    private static let leaningAngle: CGFloat = -8 * .pi / 180

    private var restingTransform = CGAffineTransform.identity
    private var lift: CGFloat = 0

    override init() {
        super.init()
        minificationFilter = .trilinear
        allowsEdgeAntialiasing = true
    }

    override init(layer: Any) { super.init(layer: layer) }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func place(_ spine: BookcaseLayout.Spine) {
        let shelf = CGSize(width: BookcaseLayout.shelfWidth, height: BookcaseLayout.shelfHeight)
        bounds = CGRect(x: 0, y: 0, width: spine.width, height: spine.height)
        contentsRect = CGRect(
            x: spine.x / shelf.width, y: (shelf.height - spine.height) / shelf.height,
            width: spine.width / shelf.width, height: spine.height / shelf.height)
        if spine.isLeaning {
            anchorPoint = CGPoint(x: 0, y: 1)
            position = CGPoint(x: spine.x, y: shelf.height)
            restingTransform = CGAffineTransform(rotationAngle: Self.leaningAngle)
            setAffineTransform(restingTransform)
        } else {
            position = CGPoint(x: spine.x + spine.width / 2, y: shelf.height - spine.height / 2)
        }
    }

    /// Pulls the book up. `priority` decides who stays in front when neighbours are also raised.
    func raise(_ distance: CGFloat, priority: CGFloat = 0) {
        guard lift != distance else { return }
        lift = distance
        zPosition = distance > 0 ? 9 + priority : 0
        setAffineTransform(restingTransform.concatenating(CGAffineTransform(translationX: 0, y: -distance)))
    }
}

extension CATransaction {
    static func withoutAnimation(_ changes: () -> Void) {
        begin()
        setDisableActions(true)
        changes()
        commit()
    }
}

/// Draws shelf images away from the main thread.
enum BookcaseDrawing {
    static let queue = DispatchQueue(
        label: "com.dodopok.folium.bookcase", qos: .userInitiated, attributes: .concurrent)
    private static let pending = DispatchGroup()

    static func render<Output>(_ draw: @escaping () -> Output, then show: @escaping (Output) -> Void) {
        pending.enter()
        queue.async {
            let output = draw()
            DispatchQueue.main.async {
                show(output)
                pending.leave()
            }
        }
    }

    /// Waits until everything requested so far is on screen, or until the time runs out.
    static func waitUntilIdle(timeout: Double) async {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                _ = pending.wait(timeout: .now() + timeout)
                continuation.resume()
            }
        }
    }
}
