import SwiftUI

/// O botão do meio: os quatro jeitos de cadastrar.
struct ScanHubView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var shown = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("O que vamos guardar?")
                        .font(Theme.title(26))
                        .padding(.bottom, 4)
                    card(0, "Prateleira inteira", "Uma foto e o Claude lê todas as lombadas, na ordem.", "rectangle.split.3x1.fill", Theme.amber) {
                        ShelfScanView()
                    }
                    card(1, "Uma lombada", "Fotografe, ajuste os quatro cantos e ela vai para a estante.", "camera.viewfinder", Theme.sage) {
                        SpineCaptureView(book: nil)
                    }
                    card(2, "Código de barras ou ISBN", "Aponte para o código ou digite o número. A ficha e a capa vêm sozinhas.", "barcode.viewfinder", Theme.clay) {
                        BarcodeScanView()
                    }
                    card(3, "Capa de gibi", "Gibi não tem lombada. A capa identifica a edição e cola a figurinha no álbum.", "book.pages.fill", Theme.album) {
                        ComicCoverScanView()
                    }
                }
                .padding(20)
            }
            .cozyScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } }
            }
            .onAppear { shown = true }
        }
    }

    private func card<Destination: View>(
        _ index: Int, _ title: String, _ detail: String, _ symbol: String, _ color: Color,
        @ViewBuilder destination: @escaping () -> Destination
    ) -> some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(Theme.bg)
                    .frame(width: 58, height: 58)
                    .background(color, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(Theme.text(18, .bold)).foregroundStyle(Theme.cream)
                    Text(detail)
                        .font(Theme.text(13))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
            }
            .cozyCard(padding: 14)
        }
        .buttonStyle(PressStyle(scale: 0.97))
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 24)
        .animation(.spring(response: 0.5, dampingFraction: 0.75).delay(Double(index) * 0.07), value: shown)
    }
}
