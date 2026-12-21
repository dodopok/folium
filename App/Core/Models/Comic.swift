import Foundation

struct Comic: SyncedRecord {
    static let kind = RecordKind.comic

    var id: String
    var updatedAt = Date()
    var series: String
    var number: Int
    /// How many extra copies there are besides the first one.
    var duplicates = 0
    var coverPhotoID: String?
    var addedAt = Date()

    init(series: String, number: Int, coverPhotoID: String? = nil) {
        id = Self.makeID(series: series, number: number)
        self.series = series
        self.number = number
        self.coverPhotoID = coverPhotoID
    }

    /// The same issue always gets the same id, so both phones agree on what is a duplicate.
    static func makeID(series: String, number: Int) -> String {
        kind.makeID("\(series.normalized.replacingOccurrences(of: " ", with: "-")).\(number)")
    }

    var isMonicaJovem: Bool { series == MonicaJovem.series }
}

/// Turma da Mônica Jovem, first series: the collection being completed.
enum MonicaJovem {
    static let series = "Turma da Mônica Jovem"
    static let issues = 1...100
}
