import SwiftUI

struct ScreenTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 28, weight: .bold))
            .tracking(-0.5)
            .foregroundStyle(.white)
            .accessibilityAddTraits(.isHeader)
    }
}

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(.white)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Small label for the shelf of a book.
struct Badge: View {
    let text: String
    var background = Color.surfaceRaised

    var body: some View {
        Text(text)
            .font(.system(size: 14, weight: .semibold))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(background, in: RoundedRectangle(cornerRadius: 8))
    }
}

/// Centered message for lists with nothing to show.
struct EmptyMessage: View {
    let title: String
    var detail = ""

    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
            if !detail.isEmpty {
                Text(detail).font(.system(size: 15)).foregroundStyle(Color.textSecondary)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
        .padding(.horizontal, 20)
    }
}
