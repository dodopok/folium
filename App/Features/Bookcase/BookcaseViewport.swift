import QuartzCore

/// What the bookcase shows: the world point at the centre of the screen and the zoom.
struct BookcaseCamera: Equatable {
    var x: CGFloat
    var y: CGFloat
    var zoom: CGFloat
}

/// Converts between the bookcase world and the screen, and keeps the camera inside the bookcase.
///
/// Seen from afar the bookcase is stretched vertically so it fills the space between the title and the categories.
/// The stretch disappears gradually as the camera gets closer.
struct BookcaseViewport: Equatable {
    static let maximumZoom: CGFloat = 2.4
    /// Below this zoom, a tap goes to a shelf instead of opening a book.
    static let browsingZoom: CGFloat = 0.6
    private static let undistortedZoom: CGFloat = 0.8
    private static let bottomMargin: CGFloat = 122
    /// Extra room below the last shelf when it is seen up close, so the map does not cover its label.
    private static let mapClearance: CGFloat = 26
    private static let sideMargin: CGFloat = 12

    let size: CGSize
    /// Vertical band available for the bookcase when it is seen as a whole.
    let farBand: ClosedRange<CGFloat>

    let minimumZoom: CGFloat
    private let farStretch: CGFloat
    private let topMargin: CGFloat
    let centerY: CGFloat

    init(size: CGSize, farBand: ClosedRange<CGFloat>) {
        self.size = size
        self.farBand = farBand
        minimumZoom = max(0.01, (size.width - 2 * Self.sideMargin) / BookcaseWorld.size.width)
        let bandHeight = farBand.upperBound - farBand.lowerBound
        let verticalScale = bandHeight / (BookcaseWorld.size.height + BookcaseWorld.pileHeight)
        farStretch = verticalScale / minimumZoom
        centerY = size.height * 0.51
        topMargin =
            farBand.lowerBound + farBand.upperBound - (size.height - Self.bottomMargin) + 11 * verticalScale
    }

    var farCamera: BookcaseCamera {
        clamped(BookcaseCamera(x: BookcaseWorld.center.x, y: BookcaseWorld.center.y, zoom: minimumZoom))
    }

    func camera(facing shelf: ShelfID) -> BookcaseCamera {
        let frame = BookcaseWorld.frame(of: shelf)
        return BookcaseCamera(x: frame.midX, y: shelf.isTop ? -40 : frame.midY, zoom: 1)
    }

    func verticalScale(_ zoom: CGFloat) -> CGFloat {
        zoom * (1 + (farStretch - 1) * distance(zoom))
    }

    /// 1 when the whole bookcase is visible, 0 when it is close enough to have no stretch.
    private func distance(_ zoom: CGFloat) -> CGFloat {
        min(1, max(0, (Self.undistortedZoom - zoom) / (Self.undistortedZoom - minimumZoom)))
    }

    func clamped(_ camera: BookcaseCamera) -> BookcaseCamera {
        let zoom = min(Self.maximumZoom, max(minimumZoom, camera.zoom))
        let scaleY = verticalScale(zoom)
        let halfWidth = min(BookcaseWorld.size.width / 2, (size.width / 2 - 14) / zoom)
        let highest = -147 + (centerY - topMargin) / scaleY
        let bottomMargin = Self.bottomMargin + Self.mapClearance * (1 - distance(zoom))
        let lowest = 800 - (size.height - bottomMargin - centerY) / scaleY
        let y = highest < lowest ? min(lowest, max(highest, camera.y)) : (highest + lowest) / 2
        let x = min(BookcaseWorld.size.width - halfWidth, max(halfWidth, camera.x))
        return BookcaseCamera(x: x, y: y, zoom: zoom)
    }

    func worldPoint(_ point: CGPoint, camera: BookcaseCamera) -> CGPoint {
        CGPoint(
            x: camera.x + (point.x - size.width / 2) / camera.zoom,
            y: camera.y + (point.y - centerY) / verticalScale(camera.zoom))
    }

    func screenPoint(_ point: CGPoint, camera: BookcaseCamera) -> CGPoint {
        CGPoint(
            x: size.width / 2 + (point.x - camera.x) * camera.zoom,
            y: centerY + (point.y - camera.y) * verticalScale(camera.zoom))
    }

    /// Moves the camera with the finger.
    func panned(_ camera: BookcaseCamera, by translation: CGPoint) -> BookcaseCamera {
        clamped(
            BookcaseCamera(
                x: camera.x - translation.x / camera.zoom,
                y: camera.y - translation.y / verticalScale(camera.zoom),
                zoom: camera.zoom))
    }

    /// Zooms while keeping the same book under the fingers.
    func zoomed(_ camera: BookcaseCamera, by factor: CGFloat, around point: CGPoint) -> BookcaseCamera {
        let anchor = worldPoint(point, camera: camera)
        let zoom = min(Self.maximumZoom, max(minimumZoom, camera.zoom * factor))
        return clamped(
            BookcaseCamera(
                x: anchor.x - (point.x - size.width / 2) / zoom,
                y: anchor.y - (point.y - centerY) / verticalScale(zoom),
                zoom: zoom))
    }

    func transform(_ camera: BookcaseCamera) -> CATransform3D {
        let scaleY = verticalScale(camera.zoom)
        return CATransform3DConcat(
            CATransform3DMakeScale(camera.zoom, scaleY, 1),
            CATransform3DMakeTranslation(size.width / 2 - camera.x * camera.zoom, centerY - camera.y * scaleY, 0))
    }

    func visibleWorldRect(_ camera: BookcaseCamera) -> CGRect {
        let scaleY = verticalScale(camera.zoom)
        return CGRect(
            x: camera.x - size.width / 2 / camera.zoom, y: camera.y - centerY / scaleY,
            width: size.width / camera.zoom, height: size.height / scaleY)
    }

    // MARK: - Interface fades

    /// Opacity of the title and categories shown from afar.
    func farOpacity(_ camera: BookcaseCamera) -> Double {
        1 - Double(min(1, max(0, (camera.zoom - minimumZoom * 1.236) / 0.14)))
    }

    /// Opacity of the shelf labels and map shown up close.
    func nearOpacity(_ camera: BookcaseCamera) -> Double {
        Double(min(1, max(0, (camera.zoom - 0.42) / 0.1)))
    }

    /// Part of the map covered by the screen, in map points.
    func mapWindow(_ camera: BookcaseCamera, mapSize: CGSize) -> CGRect {
        let scale = CGPoint(
            x: mapSize.width / BookcaseWorld.size.width, y: mapSize.height / BookcaseWorld.size.height)
        let visibleHeight = (size.height - 204) / verticalScale(camera.zoom)
        let width = min(mapSize.width, size.width / camera.zoom * scale.x)
        let height = min(mapSize.height, visibleHeight * scale.y)
        return CGRect(
            x: min(mapSize.width - width, max(0, camera.x * scale.x - width / 2)),
            y: min(mapSize.height - height, max(0, camera.y * scale.y - height / 2)),
            width: width, height: height)
    }
}
