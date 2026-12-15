import SwiftUI
import SwiftData

/// O gabinete das raridades, cada uma com o motivo de ser rara.
struct RaritiesView: View {
    @Query(sort: \Book.title) private var books: [Book]
    @State private var adding = false
    @State private var appeared = false

    private var rare: [Book] { books.filter(\.isRare) }
    private var told: Int { rare.filter { !$0.rarityWhy.isEmpty }.count }
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if rare.isEmpty {
                    ContentUnavailableView(
                        "Gabinete vazio",
                        systemImage: "crown",
                        description: Text("Marque um livro como raridade e conte por que ele é especial.")
                    )
                } else {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(Array(rare.enumerated()), id: \.element.uid) { index, book in
                            NavigationLink(value: book) { card(book) }
                                .buttonStyle(PressStyle(scale: 0.96))
                                .opacity(appeared ? 1 : 0)
                                .offset(y: appeared ? 0 : 20)
                                .animation(.spring(response: 0.5, dampingFraction: 0.75).delay(Double(min(index, 10)) * 0.05), value: appeared)
                        }
                    }
                }
                Button {
                    adding = true
                } label: {
                    Label("Adicionar raridade", systemImage: "plus")
                }
                .buttonStyle(CozyButtonStyle())
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .cozyScreen()
        .toolbar(.visible, for: .navigationBar)
        .navigationTitle("Raridades")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $adding) {
            BookPickerView(title: "Qual é a raridade?", prompt: "Título, autor ou tag", filter: { !$0.isRare }) { book in
                withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { book.isRare = true }
            }
        }
        .onAppear { appeared = true }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(told) de \(rare.count) com história")
                .font(Theme.title(22))
                .contentTransition(.numericText())
            ProgressView(value: rare.isEmpty ? 0 : Double(told) / Double(rare.count))
                .tint(Theme.amber)
                .animation(.spring, value: told)
            Text("Toque num livro para contar por que ele é raro. Cada história vale 20 folhas.")
                .font(Theme.text(13))
                .foregroundStyle(Theme.muted)
        }
        .cozyCard()
    }

    private func card(_ book: Book) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .bottom) {
                SpineView(book: book, height: 96)
                Spacer()
                Image(systemName: book.rarityWhy.isEmpty ? "pencil.line" : "checkmark.seal.fill")
                    .foregroundStyle(book.rarityWhy.isEmpty ? Theme.muted : Theme.amber)
            }
            Text(book.title)
                .font(Theme.text(15, .bold))
                .foregroundStyle(Theme.cream)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(book.rarityWhy.isEmpty ? "Conte por que é raro" : book.rarityWhy)
                .font(Theme.text(12))
                .foregroundStyle(book.rarityWhy.isEmpty ? Theme.clay : Theme.muted)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 210, alignment: .topLeading)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Theme.amber.opacity(0.55), lineWidth: 1.5)
        )
    }
}
