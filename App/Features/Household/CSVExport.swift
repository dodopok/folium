import CoreTransferable
import Foundation

/// The whole library as a CSV file for the share sheet. The text is only built when someone asks for it.
struct CSVExport: Transferable {
    let snapshot: LibrarySnapshot
    let layout: BookcaseLayout

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { export in
            Data(
                CSVExporter.export(
                    books: export.snapshot.books, comics: export.snapshot.comics, layout: export.layout
                ).utf8)
        }
        .suggestedFileName("biblioteca.csv")
    }
}
