import UIKit

struct ComicSeries: Identifiable, Hashable {
    var name: String
    var comics: [Comic]
    var id: String { name }
}

extension LibraryStore {
    enum ComicAddition: Equatable { case added, duplicate }

    /// Owned issues of Turma da Mônica Jovem, by number.
    var monicaJovemIssues: [Int: Comic] {
        Dictionary(comics.filter(\.isMonicaJovem).map { ($0.number, $0) }, uniquingKeysWith: { first, _ in first })
    }

    var missingMonicaJovemIssues: [Int] {
        let owned = monicaJovemIssues
        return MonicaJovem.issues.filter { owned[$0] == nil }
    }

    /// Every other comic, grouped by series, the largest series first.
    var classicSeries: [ComicSeries] {
        Dictionary(grouping: comics.filter { !$0.isMonicaJovem }, by: \.series)
            .map { ComicSeries(name: $0.key, comics: $0.value.sorted { $0.number < $1.number }) }
            .sorted { ($1.comics.count, $0.name) < ($0.comics.count, $1.name) }
    }

    @discardableResult
    func addComic(series: String, number: Int, cover: UIImage?) -> ComicAddition {
        if var owned = comic(Comic.makeID(series: series, number: number)) {
            owned.duplicates += 1
            save(owned)
            return .duplicate
        }
        let photoID = cover.flatMap { addPhoto($0, longestSide: 900) }
        save(Comic(series: series, number: number, coverPhotoID: photoID))
        return .added
    }

    /// Takes back one copy, exactly undoing the last `addComic`.
    func removeComicCopy(_ id: String) {
        guard var comic = comic(id) else { return }
        if comic.duplicates > 0 {
            comic.duplicates -= 1
            save(comic)
        } else {
            delete(id)
        }
    }
}
