import SwiftUI
import SwiftData

/// Gibi entra pela capa: ela identifica a edição e vira figurinha no álbum.
struct ComicCoverScanView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(AppState.self) private var app
    @Query(sort: \ComicSeries.createdAt) private var series: [ComicSeries]
    @Query private var issues: [ComicIssue]

    @State private var image: UIImage?
    @State private var seriesID: UUID?
    @State private var number = ""
    @State private var busy = false
    @State private var note: String?

    private var currentSeries: ComicSeries? {
        series.first { $0.uid == seriesID } ?? series.first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 300)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .shadow(color: .black.opacity(0.5), radius: 14, y: 8)
                        .overlay {
                            if busy { ScanSweep().clipShape(RoundedRectangle(cornerRadius: 10)) }
                        }
                    form
                } else {
                    Text("Fotografe a capa do gibi").font(Theme.title(24))
                    Text("De frente, com o número da edição aparecendo.")
                        .font(Theme.text(15))
                        .foregroundStyle(Theme.muted)
                    ImageSourceButtons(cameraTitle: "Fotografar a capa") { picked in
                        image = picked
                        if ClaudeClient.hasKey { identify(picked) }
                    }
                }
                if let note {
                    Text(note).font(Theme.text(14)).foregroundStyle(Theme.clay)
                }
            }
            .padding(20)
        }
        .cozyScreen()
        .navigationTitle("Capa de gibi")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 14) {
            if busy {
                HStack(spacing: 8) {
                    ProgressView().tint(Theme.amber)
                    Text("Identificando a edição…").font(Theme.text(14)).foregroundStyle(Theme.muted)
                }
            }
            Text("Coleção").font(Theme.text(14, .semibold))
            Picker("Coleção", selection: Binding(get: { currentSeries?.uid }, set: { seriesID = $0 })) {
                ForEach(series) { item in
                    Text(item.name).tag(Optional(item.uid))
                }
            }
            .pickerStyle(.menu)
            .tint(Theme.amber)

            Text("Número da edição").font(Theme.text(14, .semibold))
            TextField("Ex.: 37", text: $number)
                .keyboardType(.numberPad)
                .textFieldStyle(.plain)
                .font(Theme.title(28))
                .padding(12)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))

            Button {
                stick()
            } label: {
                Label("Colar no álbum", systemImage: "seal.fill")
            }
            .buttonStyle(CozyButtonStyle())
            .disabled((Int(number) ?? 0) < 1 || currentSeries == nil)

            Button("Outra foto") { image = nil }
                .font(Theme.text(14, .semibold))
        }
    }

    private func identify(_ picture: UIImage) {
        busy = true
        note = nil
        Task {
            do {
                let reading = try await ClaudeClient.fromKeychain().readComicCover(picture)
                if reading.number > 0 { number = "\(reading.number)" }
                let wanted = Set(TextTools.tokens(reading.series))
                let best = series.max { first, second in
                    wanted.intersection(TextTools.tokens(first.name)).count < wanted.intersection(TextTools.tokens(second.name)).count
                }
                if let best, !wanted.intersection(TextTools.tokens(best.name)).isEmpty {
                    seriesID = best.uid
                } else if !reading.series.isEmpty {
                    note = "Parece ser de \"\(reading.series)\". Confira a coleção antes de colar."
                }
            } catch {
                note = error.localizedDescription
            }
            busy = false
        }
    }

    private func stick() {
        guard let target = currentSeries, let value = Int(number), value > 0 else { return }
        if value > target.total { target.total = value }
        let existing = issues.first { $0.seriesID == target.uid && $0.number == value }
        let issue = existing ?? ComicIssue(seriesID: target.uid, number: value)
        if existing == nil { ctx.insert(issue) }
        issue.coverImage = image?.coverData()
        if existing == nil {
            Game.award(.comic, "Edição \(value) colada no álbum", ctx: ctx, app: app)
        } else {
            app.celebrate("Capa da edição \(value) atualizada", leaves: 0)
        }
        image = nil
        number = ""
    }
}
