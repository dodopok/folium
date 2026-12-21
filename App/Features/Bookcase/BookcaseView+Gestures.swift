import UIKit

extension BookcaseView: UIGestureRecognizerDelegate {
    func setUpGestures() {
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan))
        pan.maximumNumberOfTouches = 2
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch))
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(handleHold))
        hold.minimumPressDuration = 0.26
        hold.allowableMovement = 9
        for gesture in [pan, pinch, tap, hold] {
            gesture.delegate = self
            addGestureRecognizer(gesture)
        }
    }

    func gestureRecognizer(
        _ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        (gesture is UIPanGestureRecognizer && other is UIPinchGestureRecognizer)
            || (gesture is UIPinchGestureRecognizer && other is UIPanGestureRecognizer)
    }

    override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard gesture is UILongPressGestureRecognizer else { return true }
        return camera.zoom > BookcaseViewport.browsingZoom && state.locatedBookID == nil
    }

    /// Any touch stops the camera, like catching a page that is still sliding.
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if state.opening == .books {
            state.finishOpening()
        } else {
            animator.stop()
        }
        super.touchesBegan(touches, with: event)
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard !isBrowsing else { return }
        switch gesture.state {
        case .began, .changed:
            if gesture.state == .began { animator.stop() }
            camera = viewport.panned(camera, by: gesture.translation(in: self))
            gesture.setTranslation(.zero, in: self)
        case .ended:
            glide(velocity: gesture.velocity(in: self))
        default:
            break
        }
    }

    /// Keeps moving after the finger leaves, slowing down.
    private func glide(velocity: CGPoint) {
        guard hypot(velocity.x, velocity.y) > 60, !UIAccessibility.isReduceMotionEnabled else {
            cameraDidStop()
            return
        }
        var velocity = velocity
        var lastTime = CACurrentMediaTime()
        animator.start { [weak self] time in
            guard let self else { return false }
            let elapsed = CGFloat(min(0.05, max(0.001, time - lastTime)))
            lastTime = time
            let step = CGPoint(x: velocity.x * elapsed, y: velocity.y * elapsed)
            self.camera = self.viewport.panned(self.camera, by: step)
            let friction = pow(0.94, elapsed * 60)
            velocity = CGPoint(x: velocity.x * friction, y: velocity.y * friction)
            guard hypot(velocity.x, velocity.y) > 14 else {
                self.cameraDidStop()
                return false
            }
            return true
        }
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        switch gesture.state {
        case .began, .changed:
            guard gesture.numberOfTouches > 1 else { return }
            if gesture.state == .began { animator.stop() }
            camera = viewport.zoomed(camera, by: gesture.scale, around: gesture.location(in: self))
            gesture.scale = 1
        case .ended:
            settleZoom()
        default:
            break
        }
    }

    /// There is nothing to see between the two modes, so the zoom ends in the closest one.
    private func settleZoom() {
        if camera.zoom < 0.4 {
            showWholeBookcase(duration: 0.42)
        } else if camera.zoom < 0.62 {
            fly(to: BookcaseCamera(x: camera.x, y: camera.y, zoom: 0.8), duration: 0.42)
        } else {
            cameraDidStop()
        }
    }

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        let point = gesture.location(in: self)
        let worldPoint = viewport.worldPoint(point, camera: camera)
        let shelf = BookcaseWorld.shelf(at: worldPoint)
        if camera.zoom < BookcaseViewport.browsingZoom {
            guard let target = shelf ?? BookcaseWorld.top(at: worldPoint) else { return }
            Haptics.light()
            fly(to: target)
        } else if let id = bookID(at: point) {
            open(id)
        } else if let shelf, layout[shelf].isEmpty {
            onSelectEmptyShelf(shelf)
        }
    }

    /// Holding turns the finger into a bookmark: spines rise as it slides over them.
    @objc private func handleHold(_ gesture: UILongPressGestureRecognizer) {
        let id = bookID(at: gesture.location(in: self))
        switch gesture.state {
        case .began:
            isBrowsing = true
            browsingFeedback.prepare()
            browse(id)
        case .changed:
            browse(id ?? browsedID)
        case .ended:
            isBrowsing = false
            let selected = browsedID
            browse(nil)
            if let selected, selected == id { open(selected) }
        default:
            isBrowsing = false
            browse(nil)
        }
    }

    private func browse(_ id: String?) {
        guard id != browsedID else { return }
        let previousShelf = browsedID.flatMap(shelf)
        let nextShelf = id.flatMap(shelf)
        browsedID = id
        state.browsedBookID = id
        if id != nil {
            browsingFeedback.selectionChanged()
            browsingFeedback.prepare()
        }
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.18)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1))
        if let previousShelf, previousShelf != nextShelf { shelfLayers[previousShelf]?.raiseBooks(around: nil) }
        if let nextShelf { shelfLayers[nextShelf]?.raiseBooks(around: id) }
        CATransaction.commit()
    }
}
