import SwiftUI

/// Shrinks slightly while pressed. Every button in the app uses it.
struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? 0.965 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
}

/// Lights up while pressed. For full-width rows, where shrinking would look like the list is moving.
struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .background {
                RoundedRectangle(cornerRadius: 10)
                    .fill(.white.opacity(configuration.isPressed ? 0.08 : 0))
                    .padding(.horizontal, -8)
            }
            .animation(.easeOut(duration: configuration.isPressed ? 0.05 : 0.3), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == RowButtonStyle {
    static var row: RowButtonStyle { RowButtonStyle() }
}

struct CircleButton: View {
    let icon: Icon
    let label: String
    var iconSize: CGFloat = 20
    var background = Color.surface
    let action: () -> Void

    var body: some View {
        Button(action: action) { CircleButtonLabel(icon: icon, iconSize: iconSize, background: background) }
            .buttonStyle(.pressable)
            .accessibilityLabel(label)
    }
}

/// Also used as the label of menus, which cannot be plain buttons.
struct CircleButtonLabel: View {
    let icon: Icon
    var iconSize: CGFloat = 20
    var iconWeight: CGFloat = 1.9
    var background = Color.surface

    var body: some View {
        IconView(icon, size: iconSize, weight: iconWeight)
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .background(background, in: Circle())
    }
}

/// Full-width pill. White for the main action of the screen, grey for the alternative.
struct PillButton: View {
    enum Prominence { case primary, secondary }

    let title: String
    var height: CGFloat = 54
    var prominence = Prominence.primary
    var isBusy = false
    let action: () -> Void

    private var foreground: Color { prominence == .primary ? .black : .white }

    var body: some View {
        Button(action: action) {
            ZStack {
                // The title keeps its place while the spinner covers it.
                Text(title).lineLimit(1).minimumScaleFactor(0.8).opacity(isBusy ? 0 : 1)
                    .contentTransition(.opacity)
                if isBusy { ProgressView().tint(foreground).transition(.opacity) }
            }
            .animation(.quick, value: isBusy)
            .animation(.quick, value: title)
            .font(.system(size: height > 50 ? 17 : 16, weight: .semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(prominence == .primary ? Color.white : .control, in: Capsule())
        }
        .buttonStyle(.pressable)
        .disabled(isBusy)
    }
}

struct Chip: View {
    let title: String
    let isSelected: Bool
    var background = Color.surface
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14.5, weight: .semibold))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(isSelected ? .black : Color(hex: "E4E4E8"))
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background(isSelected ? Color.highlight : background, in: Capsule())
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .animation(.quick, value: isSelected)
    }
}
