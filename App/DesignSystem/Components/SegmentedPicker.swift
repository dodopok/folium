import SwiftUI

/// Row of options with a highlight that slides to the chosen one.
struct SegmentedPicker<Option: Hashable, Label: View>: View {
    let options: [Option]
    @Binding var selection: Option
    var highlight = Color.highlight
    var track = Color.surface
    var cornerRadius: CGFloat = 12
    var padding: CGFloat = 3
    let accessibilityLabel: (Option) -> String
    /// Receives the option and whether it is selected.
    @ViewBuilder let label: (Option, Bool) -> Label
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                let isSelected = selection == option
                Button {
                    guard !isSelected else { return }
                    Haptics.selection()
                    withAnimation(.quick) { selection = option }
                } label: {
                    label(option, isSelected)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: cornerRadius - padding)
                                    .fill(highlight)
                                    .matchedGeometryEffect(id: "highlight", in: namespace)
                            }
                        }
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(accessibilityLabel(option))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(padding)
        .background(track, in: RoundedRectangle(cornerRadius: cornerRadius))
        .animation(.quick, value: selection)
    }
}
