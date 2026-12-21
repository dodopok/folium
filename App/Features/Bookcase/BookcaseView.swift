import UIKit

/// The whole bookcase with its own camera: drag, pinch, fly to a book, and hold to browse spines.
final class BookcaseView: UIView {
    let state: BookcaseState
    var onSelectBook: (String) -> Void = { _ in }
    var onSelectEmptyShelf: (ShelfID) -> Void = { _ in }

    /// Vertical band left free by the title and the categories.
    var farBand: ClosedRange<CGFloat> = 220...627 {
        didSet { if farBand != oldValue { updateViewport() } }
    }

    private(set) var viewport = BookcaseViewport(size: CGSize(width: 390, height: 844), farBand: 220...627)
    var camera = BookcaseCamera(x: 0, y: 0, zoom: 0) { didSet { cameraChanged() } }

    let world = CALayer()
    private let selectionRing = CALayer()
    private(set) var shelfLayers: [ShelfID: ShelfLayer] = [:]
    private var pileLayers: [PileLayer] = []
    private var locations: [String: (layer: SpineLayer, shelf: ShelfID)] = [:]
    private(set) var layout = BookcaseLayout(books: [], confirmedShelves: [], comics: [])
    private(set) var books: [String: Book] = [:]

    private var highlightedIDs: Set<String>?
    private var locatedID: String?
    var browsedID: String?
    var isBrowsing = false
    let browsingFeedback = UISelectionFeedbackGenerator()
    let animator = DisplayLinkAnimator()
    /// Built on demand and discarded when the camera stops somewhere else.
    var cachedAccessibilityElements: [Any]?

    init(state: BookcaseState) {
        self.state = state
        super.init(frame: .zero)
        backgroundColor = .black
        clipsToBounds = true
        isMultipleTouchEnabled = true
        setUpLayers()
        setUpGestures()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func setUpLayers() {
        world.anchorPoint = .zero
        world.bounds = CGRect(origin: .zero, size: BookcaseWorld.size)
        layer.addSublayer(world)

        let frame = CALayer()
        frame.frame = world.bounds
        frame.backgroundColor = UIColor(hex: "1B1B1E").cgColor
        frame.borderColor = UIColor(hex: "29292D").cgColor
        frame.borderWidth = 1.5
        world.addSublayer(frame)

        pileLayers = (0..<BookcaseLayout.pileCount).map(PileLayer.init)
        pileLayers.forEach(world.addSublayer)
        for shelf in Bookcase.shelves {
            let layer = ShelfLayer(shelf)
            layer.position = BookcaseWorld.frame(of: shelf).origin
            world.addSublayer(layer)
            shelfLayers[shelf] = layer
        }

        selectionRing.borderColor = UIColor.white.cgColor
        selectionRing.borderWidth = 2
        selectionRing.cornerRadius = 3
        selectionRing.isHidden = true
        selectionRing.zPosition = 50
        world.addSublayer(selectionRing)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateViewport()
    }

    private func updateViewport() {
        guard bounds.width > 0 else { return }
        let wasFar = camera.zoom <= viewport.minimumZoom + 0.001
        let newViewport = BookcaseViewport(size: bounds.size, farBand: farBand)
        guard newViewport != viewport || camera.zoom == 0 else { return }
        viewport = newViewport
        camera = wasFar ? viewport.farCamera : viewport.clamped(camera)
    }

    // MARK: - Content

    func show(_ layout: BookcaseLayout, books: [Book]) {
        self.layout = layout
        self.books = Dictionary(books.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        CATransaction.withoutAnimation {
            for (shelf, layer) in shelfLayers { layer.show(layout[shelf], books: self.books) }
            for (layer, pile) in zip(pileLayers, layout.piles) { layer.show(pile.compactMap { self.books[$0] }) }
        }
        locations = [:]
        for (shelf, layer) in shelfLayers {
            for (id, book) in layer.bookLayers { locations[id] = (book, shelf) }
        }
        for (index, layer) in pileLayers.enumerated() {
            for (id, book) in layer.bookLayers { locations[id] = (book, Bookcase.tops[index / 2]) }
        }
        cachedAccessibilityElements = nil
        updateHighlight(animated: false)
        updateDetail()
    }

    func forEachBookLayer(_ body: (String, SpineLayer) -> Void) {
        for (id, location) in locations { body(id, location.layer) }
    }

    /// Lights up some books and fades the others. `located` also gets a ring around it.
    func highlight(_ ids: Set<String>?, located: String?) {
        guard ids != highlightedIDs || located != locatedID else { return }
        let isNewSelection = ids != nil && ids != highlightedIDs
        highlightedIDs = ids
        locatedID = located
        updateHighlight(animated: true)
        if isNewSelection { hopHighlightedBooks() }
    }

    /// The books that light up jump a little, one after the other from left to right.
    private func hopHighlightedBooks() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let start = CACurrentMediaTime()
        for id in highlightedIDs ?? [] {
            guard let layer = locations[id]?.layer else { continue }
            let x = layer.convert(layer.bounds, to: world).midX
            let hop = CAKeyframeAnimation(keyPath: "transform.translation.y")
            hop.values = [0, -16, 0, -4, 0]
            hop.keyTimes = [0, 0.35, 0.7, 0.85, 1]
            hop.calculationMode = .cubic
            hop.duration = 0.5
            hop.beginTime = start + 0.35 * Double(x / BookcaseWorld.size.width)
            layer.add(hop, forKey: "hop")
        }
    }

    private func updateHighlight(animated: Bool) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.3)
        CATransaction.setDisableActions(!animated)
        let locatedShelf = locatedID.flatMap { locations[$0]?.shelf }
        for (id, location) in locations {
            let isLit = id == locatedID || highlightedIDs?.contains(id) == true
            location.layer.opacity = isLit ? 1 : fadedOpacity(on: location.shelf, locatedShelf: locatedShelf)
            if id != locatedID, id != browsedID { location.layer.raise(0) }
        }
        for (shelf, layer) in shelfLayers {
            layer.comicsLayer.opacity = fadedOpacity(on: shelf, locatedShelf: locatedShelf)
        }
        CATransaction.commit()
        updateSelectionRing()
    }

    private func fadedOpacity(on shelf: ShelfID, locatedShelf: ShelfID?) -> Float {
        if highlightedIDs != nil { return 0.12 }
        guard let locatedShelf else { return 1 }
        return shelf == locatedShelf && !shelf.isTop ? 0.5 : 0.22
    }

    private func updateSelectionRing() {
        guard let locatedID, let location = locations[locatedID] else {
            CATransaction.withoutAnimation { selectionRing.isHidden = true }
            return
        }
        if !location.shelf.isTop { location.layer.raise(12) }
        CATransaction.withoutAnimation {
            selectionRing.isHidden = false
            selectionRing.frame = location.layer.convert(location.layer.bounds, to: world).insetBy(dx: -2, dy: -2)
        }
    }

    /// Drops a book that was just stored into its spot.
    func dropBook(_ id: String) {
        guard let layer = locations[id]?.layer, !UIAccessibility.isReduceMotionEnabled else { return }
        let duration = 0.95
        let fall = CAKeyframeAnimation(keyPath: "transform.translation.y")
        fall.values = [-190, 0, -5, 0]
        fall.keyTimes = [0, 0.72, 0.84, 1]
        fall.timingFunctions = [.easeIn, .easeOut, .easeIn].map { CAMediaTimingFunction(name: $0) }
        fall.duration = duration
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 1, 1]
        fade.keyTimes = [0, 0.2, 1]
        fade.duration = duration
        layer.zPosition = 20
        layer.add(fall, forKey: "fall")
        layer.add(fade, forKey: "fade")
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(duration * 0.72))
            Haptics.medium()
            try? await Task.sleep(for: .seconds(duration * 0.28))
            layer.zPosition = 0
        }
    }

    // MARK: - Camera

    private func cameraChanged() {
        guard bounds.width > 0 else { return }
        CATransaction.withoutAnimation { world.transform = viewport.transform(camera) }
        let farOpacity = viewport.farOpacity(camera), nearOpacity = viewport.nearOpacity(camera)
        // Assigning only what changed avoids rebuilding the SwiftUI overlay on every frame.
        if state.farOpacity != farOpacity { state.farOpacity = farOpacity }
        if state.nearOpacity != nearOpacity {
            state.nearOpacity = nearOpacity
            CATransaction.withoutAnimation { shelfLayers.values.forEach { $0.setLabelOpacity(nearOpacity) } }
        }
        if nearOpacity > 0 { state.mapWindow = viewport.mapWindow(camera, mapSize: BookcaseState.mapSize) }
        updateDetail()
    }

    private func updateDetail() {
        guard bounds.width > 0 else { return }
        let isNear = camera.zoom >= 0.62
        let visible = viewport.visibleWorldRect(camera).insetBy(dx: -40, dy: -60)
        for (shelf, layer) in shelfLayers {
            layer.setNearQuality(isNear && visible.intersects(BookcaseWorld.frame(of: shelf)))
        }
    }

    func fly(to destination: BookcaseCamera, duration: CFTimeInterval = 0.85) {
        animator.stop()
        let destination = viewport.clamped(destination)
        guard !UIAccessibility.isReduceMotionEnabled, window != nil else {
            camera = destination
            cameraDidStop()
            return
        }
        let flight = CameraFlight(origin: camera, destination: destination, duration: duration)
        let start = CACurrentMediaTime()
        animator.start { [weak self] time in
            guard let self else { return false }
            let elapsed = time - start
            self.camera = flight.camera(at: elapsed)
            guard flight.isFinished(at: elapsed) else { return true }
            self.cameraDidStop()
            return false
        }
    }

    func cameraDidStop() {
        cachedAccessibilityElements = nil
        UIAccessibility.post(notification: .layoutChanged, argument: nil)
    }

    func showWholeBookcase(duration: CFTimeInterval = 0.75) { fly(to: viewport.farCamera, duration: duration) }

    func jumpToWholeBookcase() {
        animator.stop()
        camera = viewport.farCamera
        cachedAccessibilityElements = nil
    }

    func fly(to shelf: ShelfID) { fly(to: viewport.camera(facing: shelf)) }

    func jump(to shelf: ShelfID) {
        animator.stop()
        camera = viewport.clamped(viewport.camera(facing: shelf))
        cachedAccessibilityElements = nil
    }

    func flyToBook(_ id: String) {
        guard let location = locations[id] else { return }
        let frame = location.layer.convert(location.layer.bounds, to: world)
        let y = location.shelf.isTop ? frame.midY + 30 : frame.maxY - 64
        fly(to: BookcaseCamera(x: frame.midX, y: y, zoom: 1.55), duration: 1.1)
    }

    /// Moves the camera to a point of the map, given in map points.
    func moveToMapPoint(_ point: CGPoint, animated: Bool) {
        let target = BookcaseCamera(
            x: point.x / BookcaseState.mapSize.width * BookcaseWorld.size.width,
            y: point.y / BookcaseState.mapSize.height * BookcaseWorld.size.height,
            zoom: camera.zoom)
        if animated {
            fly(to: target, duration: 0.26)
        } else {
            animator.stop()
            camera = viewport.clamped(target)
        }
    }

    // MARK: - Finding books

    /// Frame of the spine on screen.
    func screenFrame(of id: String) -> CGRect? {
        locations[id].map { $0.layer.convert($0.layer.bounds, to: layer) }
    }

    func bookID(at point: CGPoint) -> String? {
        let worldPoint = viewport.worldPoint(point, camera: camera)
        if worldPoint.y < 0 { return pileLayers.lazy.compactMap { $0.bookID(atWorldPoint: worldPoint) }.first }
        guard let shelf = BookcaseWorld.shelf(at: worldPoint), let layer = shelfLayers[shelf] else { return nil }
        return layer.bookID(at: CGPoint(x: worldPoint.x - layer.position.x, y: worldPoint.y - layer.position.y))
    }

    func shelf(of id: String) -> ShelfID? { locations[id]?.shelf }

    func open(_ id: String) {
        let fallback = CGRect(x: bounds.midX - 10, y: viewport.centerY - 60, width: 20, height: 120)
        state.transitionSource = screenFrame(of: id) ?? fallback
        Haptics.light()
        onSelectBook(id)
    }
}
