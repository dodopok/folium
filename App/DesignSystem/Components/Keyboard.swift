import SwiftUI
import UIKit

/// There are always three ways out of the keyboard: the floating button, a tap outside the field, and dragging the
/// content down where it scrolls.
enum Keyboard {
    @MainActor static func dismiss() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    /// Text fields keep the keyboard, and so do alerts: hiding it would move their buttons away from the finger.
    @MainActor static func isDismissed(byTouching view: UIResponder?) -> Bool {
        !sequence(first: view, next: { $0?.next }).contains {
            $0 is UITextField || $0 is UITextView || $0 is UIAlertController
        }
    }
}

extension View {
    /// Shows a button to hide the keyboard right above it. It floats, so nothing moves when it appears.
    func keyboardDismissButton() -> some View { modifier(KeyboardDismissButton()) }

    /// Hides the keyboard when the user touches anything that is not a text field. Apply once, at the root: sheets
    /// and full-screen covers live in the same window.
    func dismissesKeyboardOnOutsideTap() -> some View { background(OutsideTapInstaller()) }
}

private struct KeyboardDismissButton: ViewModifier {
    @State private var isKeyboardVisible = false

    /// A hardware keyboard only brings a short bar, which needs no button.
    private static let minimumKeyboardHeight: CGFloat = 120

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottomTrailing) {
                if isKeyboardVisible {
                    Button {
                        Haptics.light()
                        Keyboard.dismiss()
                    } label: {
                        IconView(.keyboardDown, size: 22)
                            .foregroundStyle(.white)
                            .frame(width: 48, height: 44)
                            .background(Color.control, in: Capsule())
                            .shadow(color: .black.opacity(0.5), radius: 10, y: 4)
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel("Fechar o teclado")
                    .padding(12)
                    .transition(.scale(scale: 0.6, anchor: .bottomTrailing).combined(with: .opacity))
                }
            }
            .animation(.quick, value: isKeyboardVisible)
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) {
                let frame = $0.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
                isKeyboardVisible = (frame?.height ?? 0) > Self.minimumKeyboardHeight
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                isKeyboardVisible = false
            }
    }
}

private struct OutsideTapInstaller: UIViewRepresentable {
    func makeUIView(context: Context) -> InstallerView { InstallerView() }
    func updateUIView(_ view: InstallerView, context: Context) {}

    final class InstallerView: UIView, UIGestureRecognizerDelegate {
        private lazy var tap: UITapGestureRecognizer = {
            let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
            // The touch still reaches buttons and rows.
            tap.cancelsTouchesInView = false
            tap.delegate = self
            return tap
        }()

        private var isKeyboardVisible = false

        override func didMoveToWindow() {
            super.didMoveToWindow()
            tap.view?.removeGestureRecognizer(tap)
            window?.addGestureRecognizer(tap)
            let center = NotificationCenter.default
            center.removeObserver(self)
            guard window != nil else { return }
            center.addObserver(
                self, selector: #selector(keyboardDidShow), name: UIResponder.keyboardDidShowNotification, object: nil)
            center.addObserver(
                self, selector: #selector(keyboardWillHide), name: UIResponder.keyboardWillHideNotification,
                object: nil)
        }

        @objc private func keyboardDidShow() { isKeyboardVisible = true }
        @objc private func keyboardWillHide() { isKeyboardVisible = false }

        @objc private func tapped() { Keyboard.dismiss() }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            isKeyboardVisible && Keyboard.isDismissed(byTouching: touch.view)
        }

        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool { true }
    }
}
