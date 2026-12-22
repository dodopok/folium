import PhotosUI
import SwiftUI

/// Camera for books, shelves and comics.
struct CaptureScreen: View {
    private enum Step {
        case camera
        case proposal(BookProposal)
        case shelf(ShelfScan)
    }

    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router
    @Environment(\.bookIdentifier) private var identifier
    @State private var mode: CaptureRequest.Mode
    @State private var shelf: ShelfID
    @State private var step = Step.camera
    @State private var camera = CameraController()
    @State private var isSaving = false

    init(request: CaptureRequest) {
        _mode = State(initialValue: request.mode)
        _shelf = State(initialValue: request.shelf ?? ShelfID(""))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch step {
            case .camera:
                if mode == .comics, let identifier {
                    ComicCaptureScreen(
                        camera: camera, session: ComicSession(library: library, recognizer: identifier.recognizer),
                        onClose: close)
                } else {
                    BookCameraScreen(
                        camera: camera, mode: $mode, shelf: $shelf, onClose: close,
                        onProposal: { show(.proposal($0)) }, onScan: { show(.shelf($0)) })
                }
            case .proposal(let proposal):
                BookProposalScreen(proposal: proposal, onBack: { show(.camera) }, onStored: stored)
                    .transition(.opacity)
            case .shelf(let scan):
                ShelfReviewScreen(scan: scan, onBack: { show(.camera) }, onConfirm: confirm)
                    .disabled(isSaving)
                    .transition(.opacity)
            }
        }
        .foregroundStyle(.white)
        .onAppear(perform: chooseFirstUncheckedShelf)
        .onDisappear { camera.stop() }
    }

    private func show(_ next: Step) {
        if case .camera = next { camera.acceptSameCoverAgain() }
        withAnimation(.easeOut(duration: 0.25)) { step = next }
    }

    private func close() { router.capture = nil }

    private func chooseFirstUncheckedShelf() {
        guard shelf.rawValue.isEmpty else { return }
        let confirmed = library.confirmedShelves
        shelf = Bookcase.shelves.first { !confirmed.contains($0) } ?? Bookcase.shelves[0]
    }

    private func stored(_ book: Book, on shelf: ShelfID) {
        router.finishCapture {
            router.bookWasPlaced(book, on: shelf, position: library.layout.positionDescription(of: book.id))
        }
    }

    private func confirm(_ scan: ShelfScan, keepsMissing: Bool) {
        guard !isSaving else { return }
        isSaving = true
        Task { save(scan, spinePhotos: await scan.spinePhotos(), keepsMissing: keepsMissing) }
    }

    private func save(_ scan: ShelfScan, spinePhotos: [String: UIImage], keepsMissing: Bool) {
        var readings = scan.readings
        for index in readings.indices {
            let id = readings[index].book.id
            if !readings[index].book.hasCover {
                readings[index].book.coverPhotoID = scan.cover(of: id).flatMap { library.addPhoto($0) }
            }
            if let photo = spinePhotos[id] { library.setSpinePhoto(photo, of: &readings[index].book) }
        }
        library.confirm(
            scan.shelf, with: readings, photoID: library.addPhoto(scan.photo, longestSide: 2000),
            keepsMissing: keepsMissing)
        Haptics.success()
        let count = library.placedBooks(on: scan.shelf).count
        router.finishCapture { router.shelfWasConfirmed(scan.shelf, bookCount: count) }
    }
}

/// Live camera for a book or a whole shelf.
private struct BookCameraScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(\.bookIdentifier) private var identifier
    let camera: CameraController
    @Binding var mode: CaptureRequest.Mode
    @Binding var shelf: ShelfID
    let onClose: () -> Void
    let onProposal: (BookProposal) -> Void
    let onScan: (ShelfScan) -> Void

    @State private var reading: Task<Void, Never>?
    @State private var frozenPhoto: UIImage?
    @State private var failure: String?
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var showsLookup = false
    @State private var showsShelfPicker = false

    private static let panelHeight: CGFloat = 196

    private var isReading: Bool { reading != nil }

    var body: some View {
        ZStack(alignment: .bottom) {
            CameraView(camera: camera, showsBrackets: mode == .book && frozenPhoto == nil)
                .overlay {
                    if let frozenPhoto {
                        Color.black.overlay {
                            let isWide = frozenPhoto.size.width > frozenPhoto.size.height
                            Image(uiImage: frozenPhoto).resizable()
                                .aspectRatio(contentMode: isWide ? .fit : .fill)
                                .opacity(0.6)
                        }
                        .allowsHitTesting(false)
                        .transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: 0.2), value: frozenPhoto)
                .clipped()
                .padding(.bottom, Self.panelHeight - 34)
                .ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                Spacer()
                CameraStatus(text: statusText, isBusy: isReading).padding(.bottom, 24)
                panel
            }
        }
        .onAppear(perform: connectCamera)
        .onDisappear {
            reading?.cancel()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        // A shelf takes longer to read than the phone takes to lock itself.
        .onChange(of: isReading) { UIApplication.shared.isIdleTimerDisabled = isReading }
        .onChange(of: mode) {
            failure = nil
            connectCamera()
        }
        .onChange(of: pickedPhoto) { loadPickedPhoto() }
        .sheet(isPresented: $showsLookup) { BookLookupSheet(onProposal: onProposal) }
        .sheet(isPresented: $showsShelfPicker) { ShelfPickerSheet(selection: shelf) { shelf = $0 } }
    }

    // MARK: - Pieces

    private static let overlayBackground = Color(hex: "141416").opacity(0.6)

    private var topBar: some View {
        HStack {
            CircleButton(
                icon: .close, label: "Fechar câmera", iconSize: 18, background: Self.overlayBackground, action: onClose)
            Spacer()
            if mode == .shelf {
                Button {
                    showsShelfPicker = true
                } label: {
                    VStack(spacing: 0) {
                        Text("Prateleira \(shelf.rawValue)").font(.system(size: 17, weight: .semibold))
                        Text("Toque para trocar").font(.system(size: 13)).foregroundStyle(Color.textBody)
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                    .background(Self.overlayBackground, in: Capsule())
                }
                .buttonStyle(.pressable)
                Spacer()
            }
            CircleButton(
                icon: .flash, label: camera.isTorchOn ? "Apagar a lanterna" : "Acender a lanterna", iconSize: 18,
                background: camera.isTorchOn ? .warning.opacity(0.7) : Self.overlayBackground,
                action: camera.toggleTorch
            )
            .opacity(camera.hasTorch ? 1 : 0)
            .disabled(!camera.hasTorch)
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private var statusText: String {
        if isReading { return mode == .shelf ? "Lendo as lombadas, leva cerca de 1 minuto" : "Reconhecendo o livro" }
        if let failure { return failure }
        if mode == .shelf { return "Enquadre a prateleira inteira" }
        return switch camera.coverState {
        case .searching: "Mostre a capa, a lombada ou o código de barras"
        case .holding, .steady, .alreadyCaptured: "Capa encontrada, segure firme"
        }
    }

    private var panel: some View {
        VStack(spacing: 16) {
            SegmentedPicker(
                options: Self.modes, selection: $mode, highlight: .field, track: .clear, cornerRadius: 18, padding: 0,
                accessibilityLabel: title(of:)
            ) { mode, isSelected in
                Text(title(of: mode))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(isSelected ? .white : Color.textSecondary)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
            }
            HStack {
                sideButton(icon: .keyboard, title: "Digitar") { showsLookup = true }
                Spacer()
                shutter
                Spacer()
                PhotosPicker(selection: $pickedPhoto, matching: .images) { sideLabel(icon: .photo, title: "Fotos") }
                    .tint(.blue)
                    .buttonStyle(.pressable)
            }
            .padding(.horizontal, 34)
        }
        .padding(.top, 14)
        .frame(maxWidth: .infinity)
        .frame(height: Self.panelHeight - 34, alignment: .top)
        .background(Color.black.ignoresSafeArea())
        .disabled(isReading)
    }

    private static let modes: [CaptureRequest.Mode] = [.book, .shelf, .comics]

    private func title(of mode: CaptureRequest.Mode) -> String {
        switch mode {
        case .book: "Livro"
        case .shelf: "Prateleira"
        case .comics: "Gibis"
        }
    }

    private var shutter: some View {
        Button(action: takePhoto) {
            Circle().fill(.white).padding(4)
                .overlay { Circle().strokeBorder(.white, lineWidth: 4).padding(-4) }
                .frame(width: 74, height: 74)
        }
        .buttonStyle(.pressable)
        .opacity(camera.availability == .ready ? 1 : 0.35)
        .disabled(camera.availability != .ready)
        .accessibilityLabel("Fotografar")
    }

    private func sideButton(icon: Icon, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { sideLabel(icon: icon, title: title) }.buttonStyle(.pressable)
    }

    private func sideLabel(icon: Icon, title: String) -> some View {
        VStack(spacing: 3) {
            IconView(icon, size: 20).frame(width: 44, height: 44).background(Color.surface, in: Circle())
            Text(title).font(.system(size: 13))
        }
        .frame(width: 68)
    }

    // MARK: - Reading

    private func connectCamera() {
        camera.looksForCovers = mode == .book
        camera.onSteadyCover = { if mode == .book { takePhoto() } }
        camera.onBarcode = { isbn in
            guard mode == .book, !isReading, let identifier else { return }
            Haptics.medium()
            read { onProposal(await identifier.identify(isbn)) }
        }
    }

    private func takePhoto() {
        guard !isReading else { return }
        Haptics.medium()
        read {
            if let photo = await camera.takePhoto() { try await recognize(photo) }
        }
    }

    private func loadPickedPhoto() {
        guard let pickedPhoto else { return }
        self.pickedPhoto = nil
        read {
            if let photo = await pickedPhoto.loadPhoto() { try await recognize(photo) }
        }
    }

    private func recognize(_ photo: UIImage) async throws {
        guard let identifier else { return }
        frozenPhoto = photo
        if mode == .shelf {
            let spines = try await identifier.recognizer.spines(in: photo)
            guard !spines.isEmpty else {
                failure = "Nenhuma lombada encontrada, chegue mais perto"
                return
            }
            Haptics.success()
            onScan(ShelfScan(shelf: shelf, photo: photo, spines: spines, library: library.books))
        } else if let proposal = try await identifier.identify(photo) {
            Haptics.success()
            onProposal(proposal)
        } else {
            failure = "Não reconheci, tente com mais luz"
        }
    }

    /// Runs one reading at a time and shows what went wrong.
    private func read(_ work: @escaping () async throws -> Void) {
        failure = nil
        reading = Task {
            defer {
                reading = nil
                frozenPhoto = nil
            }
            do {
                try await work()
            } catch is CancellationError {
            } catch {
                failure = "Não deu para ler a foto, tente de novo"
            }
            if failure != nil { Haptics.warning() }
        }
    }
}

struct ShelfPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var selection: ShelfID?
    let onPick: (ShelfID) -> Void

    var body: some View {
        SheetScaffold(title: "Qual prateleira?") {
            VStack(alignment: .leading, spacing: 14) {
                ShelfGrid(selection: $selection, includesTops: false)
                Text("As colunas são os módulos da estante, da esquerda para a direita.")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.textSecondary)
            }
            .padding(18)
        }
        .presentationDetents([.height(430)])
        .onChange(of: selection) {
            if let selection { onPick(selection) }
            dismiss()
        }
    }
}
