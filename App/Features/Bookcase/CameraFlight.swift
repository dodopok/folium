import QuartzCore

/// Smooth trip between two camera positions. Long trips between shelves pull back a little on the way.
struct CameraFlight {
    let origin: BookcaseCamera
    let destination: BookcaseCamera
    let duration: CFTimeInterval

    private var pullBack: CGFloat {
        guard origin.zoom > 0.6, destination.zoom > 0.6 else { return 0 }
        return min(0.6, hypot(destination.x - origin.x, destination.y - origin.y) / 1500)
    }

    func camera(at elapsed: CFTimeInterval) -> BookcaseCamera {
        let progress = CGFloat(min(1, max(0, elapsed / duration)))
        guard progress < 1 else { return destination }
        let eased = progress < 0.5 ? 4 * pow(progress, 3) : 1 - pow(-2 * progress + 2, 3) / 2
        let zoom = exp(log(origin.zoom) + (log(destination.zoom) - log(origin.zoom)) * eased)
        // Moving at constant screen speed needs the position to follow the inverse of the zoom.
        let inverseRange = 1 / origin.zoom - 1 / destination.zoom
        let travelled = abs(inverseRange) < 0.08 ? eased : (1 / origin.zoom - 1 / zoom) / inverseRange
        return BookcaseCamera(
            x: origin.x + (destination.x - origin.x) * travelled,
            y: origin.y + (destination.y - origin.y) * travelled,
            zoom: zoom * (1 - pullBack * sin(.pi * eased)))
    }

    func isFinished(at elapsed: CFTimeInterval) -> Bool { elapsed >= duration }
}
