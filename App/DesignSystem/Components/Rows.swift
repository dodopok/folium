import SwiftUI

/// List row with an optional icon on the left and a value or a chevron on the right.
struct ListRow: View {
    var icon: Icon?
    let title: String
    var value: String?
    var action: (() -> Void)?

    var body: some View {
        Button {
            action?()
        } label: {
            HStack(spacing: 12) {
                if let icon { IconView(icon, size: 22) }
                Text(title).frame(maxWidth: .infinity, alignment: .leading)
                if let value {
                    Text(value).foregroundStyle(Color(hex: "A6A6AF"))
                } else {
                    IconView(.chevron, size: 16).foregroundStyle(Color.textTertiary)
                }
            }
            .font(.system(size: 16))
            .foregroundStyle(.white)
            .frame(minHeight: 54)
            .bottomSeparator()
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .disabled(action == nil)
    }
}

extension View {
    func bottomSeparator(_ color: Color = .separator) -> some View {
        overlay(alignment: .bottom) { color.frame(height: 1) }
    }
}

/// Thin bar that shows how much is done.
struct ProgressBar: View {
    /// From 0 to 1.
    let value: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.track)
                Capsule().fill(.white).frame(width: max(value > 0 ? 6 : 0, geometry.size.width * min(1, value)))
            }
        }
        .frame(height: 6)
        .animation(.easeOut(duration: 0.6), value: value)
        .accessibilityHidden(true)
    }
}

/// Breaks chips into as many lines as needed.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width ?? 320).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, origin) in zip(subviews, arrange(subviews, width: bounds.width).origins) {
            subview.place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (origins: [CGPoint], size: CGSize) {
        var origins: [CGPoint] = []
        var cursor = CGPoint.zero
        var lineHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if cursor.x > 0, cursor.x + size.width > width {
                cursor = CGPoint(x: 0, y: cursor.y + lineHeight + spacing)
                lineHeight = 0
            }
            origins.append(cursor)
            cursor.x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
        return (origins, CGSize(width: width, height: cursor.y + lineHeight))
    }
}
