import SwiftUI

/// Chips that light up part of the bookcase.
struct BookcaseFilters: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router

    private var state: BookcaseState { router.bookcase }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if state.showsTones { toneOptions } else { highlightOptions }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
        }
        .scrollClipDisabled()
    }

    @ViewBuilder
    private var toneOptions: some View {
        Chip(title: "Limpar", isSelected: false) { withAnimation(.quick) { state.clearHighlight() } }
        ForEach(BookTone.allCases) { tone in
            let isSelected = state.highlight == .tone(tone)
            Button {
                Haptics.selection()
                state.highlight = .tone(tone)
            } label: {
                Circle()
                    .fill(Color(hex: tone.hex))
                    .strokeBorder(.white.opacity(0.18), lineWidth: 1)
                    .frame(width: 34, height: 34)
                    .overlay { if isSelected { Circle().stroke(.white, lineWidth: 2).padding(-3) } }
            }
            .buttonStyle(.pressable)
            .padding(.horizontal, 2)
            .accessibilityLabel(tone.label)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    @ViewBuilder
    private var highlightOptions: some View {
        Chip(title: "Todos", isSelected: state.highlight == nil) { state.clearHighlight() }
        Chip(title: "Cor", isSelected: false) {
            withAnimation(.quick) {
                state.showsTones = true
                state.highlight = .tone(.blue)
            }
        }
        ForEach(availableHighlights, id: \.self) { highlight in
            Chip(title: highlight.label, isSelected: state.highlight == highlight) {
                Haptics.selection()
                state.highlight = state.highlight == highlight ? nil : highlight
            }
        }
    }

    /// Only offers what would light up at least one book.
    private var availableHighlights: [BookHighlight] {
        var options: [BookHighlight] = []
        if case .search = state.highlight, let current = state.highlight { options.append(current) }
        options += [.rare, .anglican, .personal].filter { !$0.books(in: library).isEmpty }
        return options + library.prominentAuthors.prefix(5).map { .author($0.name) }
    }
}
