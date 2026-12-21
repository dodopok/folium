import PhotosUI
import SwiftUI

/// Sequence of comics: put one over the other and the app does the rest.
struct ComicCaptureScreen: View {
    @Environment(LibraryStore.self) private var library
    let camera: CameraController
    @State var session: ComicSession
    let onClose: () -> Void
    @State private var pickedPhotos: [PhotosPickerItem] = []
    @State private var typesNumber = false
    @State private var typedNumber = ""
    @State private var typedSeries = ""

    private static let panelHeight: CGFloat = 262

    var body: some View {
        ZStack(alignment: .bottom) {
            CameraView(
                camera: camera, restingFrame: CGRect(x: 0.2, y: 0.22, width: 0.6, height: 0.56),
                bracketColor: bracketColor
            )
            .clipped()
            .padding(.bottom, Self.panelHeight - 24)
            .ignoresSafeArea(edges: .top)
            VStack(spacing: 0) {
                header
                Spacer()
                CameraStatus(text: statusText, isBusy: session.state == .reading).padding(.bottom, 16)
                panel
            }
        }
        .onAppear(perform: connectCamera)
        .onDisappear { session.finish() }
        .onChange(of: pickedPhotos) { readPickedPhotos() }
        .alert("Qual é a edição?", isPresented: $typesNumber) {
            TextField("Revista", text: $typedSeries)
            TextField("Número", text: $typedNumber).keyboardType(.numberPad)
            Button("Cancelar", role: .cancel) {}
            Button("Adicionar", action: addTypedNumber)
        }
    }

    private var bracketColor: Color {
        if case .asking = session.state { return .warning }
        return camera.coverState == .alreadyCaptured ? .detected : .white
    }

    private var statusText: String {
        switch session.state {
        case .reading: return "Lendo a capa"
        case .asking(let question):
            return question.options.isEmpty ? "Não consegui ler o número" : "Fiquei em dúvida no número"
        case .waiting:
            if camera.coverState == .holding { return "Segure firme" }
            return session.message ?? "Mostre a capa de um gibi"
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            CircleButton(icon: .close, label: "Fechar câmera", iconSize: 18, background: .field, action: onClose)
            Spacer()
            VStack(spacing: 0) {
                Text("Adicionar gibis").font(.system(size: 17, weight: .semibold))
                Text("Ponha um sobre o outro").font(.system(size: 14)).foregroundStyle(Color.textBody)
            }
            .shadow(color: .black.opacity(0.8), radius: 6)
            Spacer()
            PhotosPicker(
                selection: $pickedPhotos, maxSelectionCount: 100, selectionBehavior: .ordered, matching: .images
            ) {
                CircleButtonLabel(icon: .photo, background: .field)
            }
            .tint(.blue)
            .buttonStyle(.pressable)
            .accessibilityLabel("Escolher das Fotos")
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    // MARK: - Panel

    private var panel: some View {
        Group {
            if case .asking(let question) = session.state {
                questionPanel(question).transition(.opacity)
            } else {
                progressPanel.transition(.opacity)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .frame(height: Self.panelHeight, alignment: .top)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 26))
        .padding(.horizontal, 12)
        .animation(.sheet, value: session.state)
    }

    private var progressPanel: some View {
        let isMonicaJovem = session.currentSeries == MonicaJovem.series
        let total = MonicaJovem.issues.count
        let owned = total - library.missingMonicaJovemIssues.count
        let count = library.classicSeries.first { $0.name == session.currentSeries }?.comics.count ?? 0
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(isMonicaJovem ? "\(owned) de \(total)" : counted(count, "edição", "edições"))
                    .font(.system(size: 20, weight: .bold))
                    .contentTransition(.numericText())
                Spacer()
                Text("\(session.entries.count) agora")
                    .font(.system(size: 15))
                    .contentTransition(.numericText(value: Double(session.entries.count)))
                    .opacity(session.entries.isEmpty ? 0 : 1)
                    .foregroundStyle(Color.textSecondary)
            }
            Text(isMonicaJovem ? "\(MonicaJovem.series), 1ª série" : session.currentSeries)
                .font(.system(size: 14))
                .foregroundStyle(Color.textSecondary)
                .padding(.top, 1)
            if isMonicaJovem { ProgressBar(value: Double(owned) / Double(total)).padding(.top, 11) }
            recentCovers.padding(.top, 14)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                PillButton(title: "Desfazer", height: 50, prominence: .secondary) { undo() }
                    .disabled(session.entries.isEmpty)
                    .opacity(session.entries.isEmpty ? 0.4 : 1)
                PillButton(title: "Concluir", height: 50, action: onClose)
            }
        }
        .animation(.sheet, value: session.entries)
    }

    private static let visibleCovers = 6

    private var recentCovers: some View {
        HStack(spacing: 7) {
            ForEach(session.entries.suffix(Self.visibleCovers).reversed()) { entry in
                if let comic = library.comic(entry.comicID) {
                    ComicCover(comic: comic, width: 48)
                        .overlay(alignment: .topTrailing) {
                            if entry.wasDuplicate {
                                Circle().fill(Color.warning).frame(width: 10, height: 10).padding(4)
                            }
                        }
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 68, maxHeight: 68, alignment: .leading)
        .background(alignment: .leading) {
            // Places waiting for the next covers.
            HStack(spacing: 7) {
                ForEach(0..<Self.visibleCovers, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 3)
                        .strokeBorder(Color.separatorRaised, lineWidth: 1)
                        .frame(width: 48, height: 67)
                }
            }
        }
    }

    private func questionPanel(_ question: ComicSession.Question) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Qual é a edição?").font(.system(size: 20, weight: .bold))
            Text(
                question.options.isEmpty ? "Digite o número ou fotografe de novo." : "Escolha uma ou fotografe de novo."
            )
            .font(.system(size: 14))
            .foregroundStyle(Color.textSecondary)
            .padding(.top, 2)
            HStack(spacing: 10) {
                ForEach(question.options, id: \.self) { number in
                    optionButton {
                        session.answer(number: number)
                    } label: {
                        Text("\(number)").font(.system(size: 32, weight: .bold))
                    }
                    .accessibilityLabel("Edição \(number)")
                }
                optionButton {
                    typedNumber = ""
                    typedSeries = question.series
                    typesNumber = true
                } label: {
                    VStack(spacing: 4) {
                        IconView(.keyboard, size: 22)
                        Text("Digitar").font(.system(size: 14, weight: .semibold))
                    }
                }
            }
            .padding(.top, 16)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Button("Pular") { session.skip() }
                    .font(.system(size: 16, weight: .semibold))
                    .buttonStyle(.pressable)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                PillButton(title: "Fotografar de novo", height: 50) {
                    session.skip()
                    camera.acceptSameCoverAgain()
                }
            }
        }
    }

    private func optionButton(
        action: @escaping () -> Void, @ViewBuilder label: () -> some View
    ) -> some View {
        Button(action: action) {
            label()
                .frame(maxWidth: .infinity)
                .frame(height: 76)
                .background(Color.control, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.pressable)
    }

    // MARK: - Actions

    private func connectCamera() {
        camera.looksForCovers = true
        camera.onBarcode = nil
        camera.onSteadyCover = {
            guard session.state == .waiting else { return }
            Task { if let photo = await camera.takePhoto() { await session.read(photo) } }
        }
    }

    private func undo() {
        session.undo()
        camera.acceptSameCoverAgain()
    }

    private func readPickedPhotos() {
        guard !pickedPhotos.isEmpty else { return }
        let items = pickedPhotos
        pickedPhotos = []
        Task {
            for item in items {
                guard let photo = await item.loadPhoto() else { continue }
                await session.read(photo)
                // Waits for the answer before going to the next photo.
                while case .asking = session.state { try? await Task.sleep(for: .milliseconds(200)) }
            }
        }
    }

    private func addTypedNumber() {
        guard let number = Int(typedNumber.trimmed), number > 0 else { return }
        session.answer(number: number, series: typedSeries.trimmed.isEmpty ? nil : typedSeries.trimmed)
    }
}
