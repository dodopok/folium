import Testing
import UIKit

@testable import Folium

@MainActor
struct KeyboardTests {
    @Test func `a tap outside a field hides the keyboard`() {
        #expect(Keyboard.isDismissed(byTouching: UIView()))
    }

    @Test func `a tap in a field keeps the keyboard`() {
        let field = UITextField(), inside = UIView()
        field.addSubview(inside)
        #expect(!Keyboard.isDismissed(byTouching: inside))
    }

    @Test func `a tap on an alert keeps the keyboard, so its buttons do not move`() {
        let alert = UIAlertController(title: "Nome", message: nil, preferredStyle: .alert)
        #expect(!Keyboard.isDismissed(byTouching: alert.view))
    }
}
