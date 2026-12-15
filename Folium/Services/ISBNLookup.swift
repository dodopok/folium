import Foundation

struct BookInfo {
    var title = ""
    var author = ""
    var publisher = ""
    var year = ""
    var pages = 0
    var summary = ""
    var isbn = ""
    var cover: Data?
}

/// Busca os dados do livro pelo ISBN no Google Books e, se faltar, na Open Library.
enum ISBNLookup {
    static func find(_ raw: String) async -> BookInfo? {
        let isbn = ISBN.clean(raw)
        guard !isbn.isEmpty else { return nil }
        var info = await google(isbn)
        if info == nil { info = await openLibrary(isbn) }
        guard var found = info else { return nil }
        found.isbn = isbn
        if found.cover == nil { found.cover = await openLibraryCover(isbn) }
        return found
    }

    static func cover(for raw: String) async -> Data? {
        let isbn = ISBN.clean(raw)
        guard !isbn.isEmpty else { return nil }
        if let info = await google(isbn), let cover = info.cover { return cover }
        return await openLibraryCover(isbn)
    }

    private static func json(_ address: String) async -> [String: Any]? {
        guard let url = URL(string: address) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200
        else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private static func image(_ address: String) async -> Data? {
        let secure = address.replacingOccurrences(of: "http://", with: "https://")
        guard let url = URL(string: secure) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              data.count > 2_000
        else { return nil }
        return data
    }

    private static func google(_ isbn: String) async -> BookInfo? {
        guard let root = await json("https://www.googleapis.com/books/v1/volumes?q=isbn:\(isbn)&maxResults=1"),
              let items = root["items"] as? [[String: Any]],
              let volume = items.first?["volumeInfo"] as? [String: Any]
        else { return nil }
        var info = BookInfo()
        info.title = volume["title"] as? String ?? ""
        if let subtitle = volume["subtitle"] as? String, !subtitle.isEmpty {
            info.title += ": " + subtitle
        }
        info.author = (volume["authors"] as? [String] ?? []).joined(separator: ", ")
        info.publisher = volume["publisher"] as? String ?? ""
        info.year = String((volume["publishedDate"] as? String ?? "").prefix(4))
        info.pages = volume["pageCount"] as? Int ?? 0
        info.summary = volume["description"] as? String ?? ""
        if let links = volume["imageLinks"] as? [String: Any],
           let link = (links["thumbnail"] ?? links["smallThumbnail"]) as? String {
            info.cover = await image(link.replacingOccurrences(of: "&edge=curl", with: ""))
        }
        return info.title.isEmpty ? nil : info
    }

    private static func openLibrary(_ isbn: String) async -> BookInfo? {
        guard let root = await json("https://openlibrary.org/api/books?bibkeys=ISBN:\(isbn)&format=json&jscmd=data"),
              let entry = root["ISBN:\(isbn)"] as? [String: Any]
        else { return nil }
        var info = BookInfo()
        info.title = entry["title"] as? String ?? ""
        info.author = (entry["authors"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }.joined(separator: ", ")
        info.publisher = (entry["publishers"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }.first ?? ""
        let date = entry["publish_date"] as? String ?? ""
        info.year = String(date.suffix(4)).allSatisfy(\.isNumber) ? String(date.suffix(4)) : ""
        info.pages = entry["number_of_pages"] as? Int ?? 0
        return info.title.isEmpty ? nil : info
    }

    private static func openLibraryCover(_ isbn: String) async -> Data? {
        await image("https://covers.openlibrary.org/b/isbn/\(isbn)-L.jpg?default=false")
    }
}
