import Observation
import UIKit

/// Adds one comic after another, asking only when the number is not clear.
@MainActor @Observable
final class ComicSession {
    struct Entry: Identifiable, Equatable {
        let id = UUID()
        var comicID: String
        var series: String
        var number: Int
        var wasDuplicate: Bool
    }

    struct Question: Equatable {
        var series: String
        /// Best guess first.
        var options: [Int]
        var photo: UIImage
    }

    enum State: Equatable {
        case waiting
        case reading
        case asking(Question)
    }

    private(set) var state = State.waiting
    private(set) var entries: [Entry] = []
    /// Result of the last cover, shown over the camera.
    private(set) var message: String?

    private let library: LibraryStore
    private let recognizer: any Recognizer

    init(library: LibraryStore, recognizer: any Recognizer) {
        self.library = library
        self.recognizer = recognizer
    }

    /// Series of the last comic. Whoever is photographing a pile rarely mixes magazines.
    var currentSeries: String { entries.last?.series ?? MonicaJovem.series }

    func read(_ photo: UIImage) async {
        guard state == .waiting else { return }
        state = .reading
        message = nil
        let cover = await CoverExtractor.cover(in: photo) ?? photo
        let comic = try? await recognizer.comic(in: photo)
        guard state == .reading else { return }
        let series = comic.flatMap { $0.series.isEmpty ? nil : $0.series } ?? currentSeries
        if let number = comic?.number, comic?.confidence == .high {
            add(series: series, number: number, cover: cover)
        } else {
            let options = ([comic?.number].compactMap { $0 } + (comic?.alternatives ?? [])).uniqued()
            state = .asking(Question(series: series, options: Array(options.prefix(3)), photo: cover))
            Haptics.warning()
        }
    }

    func answer(number: Int, series: String? = nil) {
        guard case .asking(let question) = state else { return }
        add(series: series ?? question.series, number: number, cover: question.photo)
    }

    /// Leaves the doubtful cover out.
    func skip() {
        message = nil
        state = .waiting
    }

    func undo() {
        guard let last = entries.popLast() else { return }
        library.removeComicCopy(last.comicID)
        message = "Edição \(last.number) removida"
        Haptics.light()
    }

    /// Writes one line in the activity list for the whole session.
    func finish() {
        let added = entries.filter { !$0.wasDuplicate }
        guard !added.isEmpty else { return }
        let count = counted(added.count, "gibi", "gibis")
        let isOnlyMonicaJovem = added.allSatisfy { $0.series == MonicaJovem.series }
        library.log(
            isOnlyMonicaJovem
                ? "adicionou \(counted(added.count, "edição", "edições")) da Mônica Jovem" : "adicionou \(count)")
    }

    private func add(series: String, number: Int, cover: UIImage?) {
        let isDuplicate = library.addComic(series: series, number: number, cover: cover) == .duplicate
        entries.append(
            Entry(
                comicID: Comic.makeID(series: series, number: number), series: series, number: number,
                wasDuplicate: isDuplicate))
        message = isDuplicate ? "Edição \(number) repetida" : "Edição \(number) adicionada"
        state = .waiting
        if isDuplicate { Haptics.warning() } else { Haptics.success() }
    }
}
