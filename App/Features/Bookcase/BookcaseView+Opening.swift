import UIKit

/// The opening of the app: the real bookcase fills up with its books.
extension BookcaseView {
    /// Leaves the stage empty and the camera close, behind the title.
    func prepareOpening() {
        CATransaction.withoutAnimation { world.opacity = 0 }
        var start = viewport.farCamera
        start.zoom = BookcaseOpening.startingZoom
        camera = viewport.clamped(start)
    }

    func playOpening() {
        let now = CACurrentMediaTime()
        CATransaction.withoutAnimation { world.opacity = 1 }
        world.add(fade(duration: 0.35), forKey: "opening")
        for layer in shelfLayers.values {
            layer.comicsLayer.add(
                fade(duration: 0.4, beginTime: now + BookcaseOpening.interfaceDelay * 0.7), forKey: "opening")
        }
        forEachBookLayer { id, layer in
            let frame = layer.convert(layer.bounds, to: world)
            let delay = BookcaseOpening.delay(of: frame, seed: books[id]?.artSeed ?? 0)
            layer.add(landing(beginTime: now + delay), forKey: "opening")
        }
        fly(to: viewport.farCamera, duration: BookcaseOpening.flightDuration)
    }

    /// A touch during the opening goes straight to the bookcase.
    func finishOpening() {
        world.removeAnimation(forKey: "opening")
        shelfLayers.values.forEach { $0.comicsLayer.removeAnimation(forKey: "opening") }
        forEachBookLayer { _, layer in layer.removeAnimation(forKey: "opening") }
        CATransaction.withoutAnimation { world.opacity = 1 }
        showWholeBookcase(duration: 0.4)
    }

    private func landing(beginTime: CFTimeInterval) -> CAAnimation {
        let fall = CAKeyframeAnimation(keyPath: "transform.translation.y")
        fall.values = [-86, 0, -5, 0]
        fall.keyTimes = [0, 0.66, 0.82, 1]
        fall.timingFunctions = [.easeIn, .easeOut, .easeIn].map { CAMediaTimingFunction(name: $0) }
        fall.isAdditive = false
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 1]
        fade.keyTimes = [0, 0.45]
        let group = CAAnimationGroup()
        group.animations = [fall, fade]
        group.duration = BookcaseOpening.fallDuration
        group.beginTime = beginTime
        group.fillMode = .backwards
        return group
    }

    private func fade(duration: CFTimeInterval, beginTime: CFTimeInterval = 0) -> CAAnimation {
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.duration = duration
        fade.beginTime = beginTime
        fade.fillMode = .backwards
        return fade
    }
}
