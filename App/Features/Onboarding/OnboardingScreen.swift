import SwiftUI

/// First launch. Creates the library from the Libib catalogue, finds the one already in iCloud, or waits for
/// the invitation.
struct OnboardingScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(CloudSync.self) private var cloud
    @Environment(AppRouter.self) private var router
    @State private var existingRole: LibraryRole?
    @State private var isOpening = false
    @State private var showsInvitationHelp = false
    /// The text only appears once the app knows which of the two versions to show, so it never swaps on screen.
    @State private var isReady = false

    private let seed = SeedLibrary.bundled

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 0)
            Group {
                if existingRole != nil { existingLibrary } else { newLibrary }
            }
            .opacity(isReady ? 1 : 0)
            .offset(y: isReady ? 0 : 14)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background {
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.1), location: 0.22),
                    .init(color: .black.opacity(0.86), location: 0.54),
                    .init(color: .black, location: 0.62),
                ], startPoint: .top, endPoint: .bottom)
        }
        // As a background, the mosaic can be larger than the screen without widening the text.
        .background(alignment: .top) { CoverMosaic(books: seed.books) }
        .foregroundStyle(.white)
        .ignoresSafeArea()
        .task { await checkCloud() }
        .task {
            try? await Task.sleep(for: Self.longestCloudCheck)
            show()
        }
        .alert("Abra o link do convite", isPresented: $showsInvitationHelp) {
            Button("Entendi", role: .cancel) {}
        } message: {
            Text("Toque no link que chegou no Mensagens. A biblioteca abre aqui sozinha, sem senha nem configuração.")
        }
    }

    /// Without a connection the check can take long, and nobody should stare at an empty screen.
    private static let longestCloudCheck = Duration.seconds(2)

    private func checkCloud() async {
        let role = await cloud.existingRole()
        withAnimation(.easeOut(duration: 0.3)) { existingRole = role }
        show()
    }

    private func show() {
        guard !isReady else { return }
        withAnimation(.easeOut(duration: 0.45)) { isReady = true }
    }

    // MARK: - New library

    @ViewBuilder
    private var newLibrary: some View {
        let count = seed.books.count
        title(
            count == 0
                ? "Sua biblioteca começa aqui" : "\(counted(count, "livro importado", "livros importados")) do Libib")
        text(
            count == 0
                ? "Fotografe uma capa, um código de barras ou uma prateleira inteira."
                : "Títulos, autores e editoras já estão aqui. Fotografe cada prateleira para o app saber onde está cada livro."
        )
        if count > 0 { figures.padding(.top, 20) }
        PillButton(title: "Fotografar a primeira prateleira") { create(startsScanning: true) }.padding(.top, 20)
        HStack {
            secondaryButton("Fazer depois") { create(startsScanning: false) }
            secondaryButton("Recebi um convite") { showsInvitationHelp = true }
        }
        .padding(.top, 4)
    }

    private var figures: some View {
        let withISBN = seed.books.count { !$0.isbn.isEmpty }
        return HStack(spacing: 8) {
            figure(withISBN, "com ISBN")
            figure(seed.books.count - withISBN, "sem ISBN")
            figure(Bookcase.shelves.count, "prateleiras")
        }
    }

    private func figure(_ value: Int, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(value)").font(.system(size: 20, weight: .bold))
            Text(label).font(.system(size: 13)).foregroundStyle(Color(hex: "A6A6AF"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    private func create(startsScanning: Bool) {
        Haptics.light()
        library.createLibrary(from: seed)
        if startsScanning { router.capture = CaptureRequest(mode: .shelf) }
    }

    // MARK: - Library already in iCloud

    @ViewBuilder
    private var existingLibrary: some View {
        title("Sua biblioteca já está no iCloud")
        text("Os livros, os lugares e as fotos voltam para este iPhone.")
        PillButton(title: "Abrir a biblioteca", isBusy: isOpening) {
            guard let existingRole else { return }
            isOpening = true
            Task { await cloud.open(existingRole) }
        }
        .padding(.top, 24)
    }

    // MARK: - Pieces

    private func title(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 32, weight: .bold))
            .tracking(-0.7)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private func text(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 16))
            .lineSpacing(4)
            .foregroundStyle(Color.textBody)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 12)
    }

    private func secondaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .medium))
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
    }
}

/// Tilted wall of covers behind the first screen.
private struct CoverMosaic: View {
    let books: [Book]

    private static let columns = 5
    private static let rows = 5
    private static let columnOffsets: [CGFloat] = [0, -46, -14, -60, -24]

    var body: some View {
        let covers = Array(books.filter(\.hasCover).prefix(Self.columns * Self.rows))
        HStack(alignment: .top, spacing: 12) {
            ForEach(0..<Self.columns, id: \.self) { column in
                VStack(spacing: 12) {
                    ForEach(covers.indices.filter { $0 % Self.columns == column }, id: \.self) { index in
                        BookCover(book: covers[index], width: 102)
                    }
                }
                .offset(y: Self.columnOffsets[column])
            }
        }
        .fixedSize()
        .rotationEffect(.degrees(-11))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .offset(y: -40)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
