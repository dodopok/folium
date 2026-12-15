import SwiftUI
import SwiftData
import VisionKit
import Vision

/// Leitor de código de barras ao vivo.
struct BarcodeScanner: UIViewControllerRepresentable {
    var onCode: (String) -> Void

    static var isUsable: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        controller.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in addedItems {
                if case .barcode(let barcode) = item, let code = barcode.payloadStringValue {
                    onCode(code)
                }
            }
        }
    }
}

struct BarcodeScanView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(AppState.self) private var app
    @Query private var books: [Book]

    @State private var typed = ""
    @State private var lastCode = ""
    @State private var busy = false
    @State private var found: BookInfo?
    @State private var existing: Book?
    @State private var note: String?
    @State private var placing: Book?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if BarcodeScanner.isUsable {
                    BarcodeScanner { code in handle(code) }
                        .frame(height: 220)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .strokeBorder(Theme.amber.opacity(0.6), lineWidth: 2)
                        )
                } else {
                    Label("A câmera não está disponível aqui. Digite o ISBN abaixo.", systemImage: "camera.badge.ellipsis")
                        .font(Theme.text(14))
                        .foregroundStyle(Theme.muted)
                        .cozyCard()
                }

                HStack(spacing: 10) {
                    TextField("ISBN", text: $typed)
                        .keyboardType(.numbersAndPunctuation)
                        .textFieldStyle(.plain)
                        .padding(13)
                        .background(Theme.panel, in: Capsule())
                        .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                        .onSubmit { handle(typed) }
                    Button("Buscar") { handle(typed) }
                        .buttonStyle(CozyButtonStyle(wide: false))
                        .disabled(busy || typed.isEmpty)
                }

                if busy {
                    HStack(spacing: 10) {
                        ProgressView().tint(Theme.amber)
                        Text("Procurando o livro…").font(Theme.text(14)).foregroundStyle(Theme.muted)
                    }
                }
                if let note {
                    Text(note).font(Theme.text(14)).foregroundStyle(Theme.clay)
                }
                if let existing {
                    existingCard(existing)
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                }
                if let found {
                    foundCard(found)
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                }
            }
            .padding(20)
            .animation(.spring(response: 0.45, dampingFraction: 0.75), value: found?.isbn)
            .animation(.spring(response: 0.45, dampingFraction: 0.75), value: existing?.uid)
        }
        .cozyScreen()
        .navigationTitle("Código ou ISBN")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $placing) { book in PlacePickerView(books: [book]) }
        .sensoryFeedback(.impact, trigger: lastCode)
    }

    private func existingCard(_ book: Book) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Já está no acervo", systemImage: "checkmark.seal.fill")
                .font(Theme.text(14, .bold))
                .foregroundStyle(Theme.sage)
            BookRow(book: book)
            if book.isPlaced {
                Button {
                    app.showScan = false
                    app.light(book)
                } label: {
                    Label("Acender na estante", systemImage: "lightbulb.fill")
                }
                .buttonStyle(CozyButtonStyle())
            } else {
                Button("Colocar na estante") { placing = book }
                    .buttonStyle(CozyButtonStyle())
            }
        }
        .cozyCard()
    }

    private func foundCard(_ info: BookInfo) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                if let data = info.cover, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 84)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .shadow(radius: 6, y: 4)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(info.title).font(Theme.title(19))
                    Text(info.author).font(Theme.text(14)).foregroundStyle(Theme.muted)
                    Text([info.publisher, info.year].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(Theme.text(13))
                        .foregroundStyle(Theme.muted)
                }
            }
            Button("Guardar e escolher o lugar") { add(info, place: true) }
                .buttonStyle(CozyButtonStyle())
            Button("Guardar na caixa") { add(info, place: false) }
                .buttonStyle(CozyButtonStyle(filled: false))
        }
        .cozyCard()
    }

    private func handle(_ raw: String) {
        let code = ISBN.clean(raw)
        guard !code.isEmpty, code != lastCode, !busy else { return }
        lastCode = code
        typed = code
        found = nil
        existing = nil
        note = nil
        if let match = books.first(where: { !$0.isbn.isEmpty && $0.isbn == code }) {
            existing = match
            return
        }
        guard ISBN.isValid(code) else {
            note = "Este número não parece um ISBN. Confira os dígitos."
            return
        }
        busy = true
        Task {
            let info = await ISBNLookup.find(code)
            busy = false
            if let info {
                found = info
            } else {
                var blank = BookInfo()
                blank.isbn = code
                blank.title = "Livro sem ficha na internet"
                found = blank
                note = "Não achei este ISBN. Dá para guardar assim e completar a ficha depois."
            }
        }
    }

    private func add(_ info: BookInfo, place: Bool) {
        let book = Book(title: info.title, author: info.author)
        book.publisher = info.publisher
        book.year = info.year
        book.isbn = info.isbn
        book.pages = info.pages
        book.summary = info.summary
        book.coverImage = info.cover
        ctx.insert(book)
        Game.award(.isbn, "Livro cadastrado pelo ISBN", ctx: ctx, app: app)
        found = nil
        typed = ""
        lastCode = ""
        if place { placing = book }
    }
}
