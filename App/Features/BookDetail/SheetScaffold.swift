import SwiftUI

/// Common frame of every sheet: title, cancel and the main action.
struct SheetScaffold<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    var confirmTitle: String?
    var canConfirm = true
    var onConfirm: () -> Void = {}
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            header
            content()
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .keyboardDismissButton()
        .presentationBackground(Color.sheet)
        .presentationCornerRadius(26)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        ZStack {
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 90)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button(confirmTitle == nil ? "Fechar" : "Cancelar") { dismiss() }
                    .foregroundStyle(Color.textSecondary)
                Spacer()
                if let confirmTitle {
                    Button(confirmTitle) {
                        onConfirm()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(canConfirm ? .white : Color.textTertiary)
                    .disabled(!canConfirm)
                }
            }
            .font(.system(size: 16))
            .buttonStyle(.pressable)
        }
        .frame(height: 56)
        .padding(.horizontal, 18)
    }
}

struct LabeledField: View {
    let label: String
    @Binding var text: String
    var keyboard = UIKeyboardType.default
    var maximumLines = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.system(size: 14)).foregroundStyle(Color.textSecondary)
            TextField("", text: $text, axis: maximumLines > 1 ? .vertical : .horizontal)
                .lineLimit(1...maximumLines)
                .font(.system(size: 17))
                .keyboardType(keyboard)
                .submitLabel(.done)
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(Color.field, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityLabel(label)
        }
    }
}
