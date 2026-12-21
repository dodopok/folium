import UIKit

/// VoiceOver reads the shelves from afar and the visible books up close.
extension BookcaseView {
    private final class ActionElement: UIAccessibilityElement {
        var action: () -> Void = {}

        override func accessibilityActivate() -> Bool {
            action()
            return true
        }
    }

    override var isAccessibilityElement: Bool {
        get { false }
        set {}
    }

    override var accessibilityElements: [Any]? {
        get {
            if let cachedAccessibilityElements { return cachedAccessibilityElements }
            let isFar = camera.zoom < BookcaseViewport.browsingZoom
            let elements = isFar ? shelfElements() : visibleBookElements()
            cachedAccessibilityElements = elements
            return elements
        }
        set {}
    }

    private func shelfElements() -> [Any] {
        Bookcase.shelves.compactMap { shelf in
            guard let layer = shelfLayers[shelf] else { return nil }
            let books = counted(layout[shelf].bookCount, "livro", "livros")
            let frame = layer.convert(layer.bounds, to: self.layer)
            return element("Prateleira \(shelf.rawValue), \(books)", frame: frame) { [weak self] in
                self?.fly(to: shelf)
            }
        }
    }

    private func visibleBookElements() -> [Any] {
        Bookcase.shelves
            .flatMap { layout[$0].spines.map(\.bookID) + layout[$0].flatBookIDs }
            .compactMap { id in
                guard let book = books[id], let frame = screenFrame(of: id), bounds.intersects(frame) else {
                    return nil
                }
                return element(book.title, frame: frame) { [weak self] in self?.open(id) }
            }
    }

    private func element(_ label: String, frame: CGRect, action: @escaping () -> Void) -> ActionElement {
        let element = ActionElement(accessibilityContainer: self)
        element.accessibilityLabel = label
        element.accessibilityTraits = .button
        element.accessibilityFrameInContainerSpace = frame
        element.action = action
        return element
    }
}
