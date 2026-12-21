import Foundation

/// Where the library is kept between launches.
protocol LibraryStorage: Sendable {
    func load() -> LibrarySnapshot?
    func save(_ snapshot: LibrarySnapshot)
}

/// One JSON file, written atomically outside the main thread.
final class FileLibraryStorage: LibraryStorage {
    private let file: URL
    private let queue = DispatchQueue(label: "com.dodopok.folium.storage", qos: .utility)

    init(directory: URL = AppDirectories.library) {
        file = directory.appendingPathComponent("library.json")
    }

    func load() -> LibrarySnapshot? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        do {
            return try JSONDecoder.folium.decode(LibrarySnapshot.self, from: data)
        } catch {
            // Never let the next save overwrite a file that could not be read.
            let backupName = "library-unreadable-\(Int(Date().timeIntervalSince1970)).json"
            let backup = file.deletingLastPathComponent().appendingPathComponent(backupName)
            try? FileManager.default.copyItem(at: file, to: backup)
            return nil
        }
    }

    func save(_ snapshot: LibrarySnapshot) {
        queue.async { [file] in
            guard let data = try? JSONEncoder.folium.encode(snapshot) else { return }
            try? data.write(to: file, options: .atomic)
        }
    }

    /// Waits for pending writes.
    func flush() { queue.sync {} }
}

enum AppDirectories {
    static let library: URL = {
        var base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        #if DEBUG
            // Lets the app run on sample data without touching the real library.
            if ProcessInfo.processInfo.environment["FOLIUM_TEMPORARY_LIBRARY"] != nil {
                base = FileManager.default.temporaryDirectory
            }
        #endif
        return created(base.appendingPathComponent("FoliumLibrary", isDirectory: true))
    }()

    static let photos = created(library.appendingPathComponent("Photos", isDirectory: true))

    private static func created(_ url: URL) -> URL {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
