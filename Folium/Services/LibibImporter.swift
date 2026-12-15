import Foundation

struct LibibRow: Equatable {
    var title = ""
    var author = ""
    var publisher = ""
    var year = ""
    var isbn = ""
    var summary = ""
    var notes = ""
    var tags = ""
    var pages = 0
    var isComic = false
}

struct LibibPreview {
    var rows: [LibibRow]
    var withoutISBN: Int { rows.filter { $0.isbn.isEmpty }.count }
    var withoutPublisher: Int { rows.filter { $0.publisher.isEmpty }.count }
    var duplicatedPublishers: Int { Publishers.groups(rows.map(\.publisher)).count }
}

enum CSV {
    /// Leitor de CSV que respeita aspas, vírgulas e quebras de linha dentro do campo.
    static func parse(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if quoted {
                if c == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" {
                        field.append("\"")
                        i += 1
                    } else {
                        quoted = false
                    }
                } else {
                    field.append(c)
                }
            } else if c == "\"" {
                quoted = true
            } else if c == "," {
                row.append(field)
                field = ""
            } else if c == "\n" || c == "\r" || c == "\r\n" {
                if c == "\r" && i + 1 < chars.count && chars[i + 1] == "\n" { i += 1 }
                row.append(field)
                field = ""
                if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
                row = []
            } else {
                field.append(c)
            }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            rows.append(row)
        }
        return rows
    }
}

enum LibibImporter {
    static func preview(csv text: String) -> LibibPreview {
        let table = CSV.parse(text)
        guard let header = table.first else { return LibibPreview(rows: []) }
        var index: [String: Int] = [:]
        for (i, name) in header.enumerated() {
            index[name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] = i
        }

        func value(_ row: [String], _ column: String) -> String {
            guard let i = index[column], i < row.count else { return "" }
            return row[i].trimmingCharacters(in: .whitespacesAndNewlines)
        }

        var rows: [LibibRow] = []
        for line in table.dropFirst() {
            var item = LibibRow()
            item.title = value(line, "title")
            guard !item.title.isEmpty else { continue }
            item.author = value(line, "creators")
            item.publisher = value(line, "publisher")
            item.year = String(value(line, "publish_date").prefix(4))
            let isbn13 = ISBN.clean(value(line, "ean_isbn13"))
            let isbn10 = ISBN.clean(value(line, "upc_isbn10"))
            item.isbn = isbn13.isEmpty ? isbn10 : isbn13
            item.summary = value(line, "description")
            item.notes = value(line, "notes")
            item.tags = value(line, "tags")
            item.pages = Int(value(line, "length")) ?? 0
            let type = value(line, "item_type").lowercased()
            let tags = TextTools.fold(item.tags)
            item.isComic = type.contains("comic") || tags.contains("gibi") || tags.contains("quadrinho") || tags.contains("manga")
            rows.append(item)
        }
        return LibibPreview(rows: rows)
    }

    /// Chave para não trazer o mesmo livro duas vezes.
    static func key(title: String, author: String, isbn: String) -> String {
        isbn.isEmpty ? TextTools.fold(title + "|" + author) : isbn
    }

    static func makeBook(_ row: LibibRow) -> Book {
        let book = Book(title: row.title, author: row.author)
        book.publisher = row.publisher
        book.year = row.year
        book.isbn = row.isbn
        book.summary = row.summary
        book.notes = row.notes
        book.tagsRaw = row.tags
        book.pages = row.pages
        book.isComic = row.isComic
        return book
    }
}

struct PublisherGroup: Identifiable {
    var key: String
    var variants: [String: Int]
    var id: String { key }
    var canonical: String { TextTools.bestPublisherName(variants) }
    var total: Int { variants.values.reduce(0, +) }
}

enum Publishers {
    /// Editoras que aparecem com mais de uma grafia.
    static func groups(_ names: [String]) -> [PublisherGroup] {
        var buckets: [String: [String: Int]] = [:]
        for name in names where !name.isEmpty {
            let key = TextTools.publisherKey(name)
            guard !key.isEmpty else { continue }
            buckets[key, default: [:]][name, default: 0] += 1
        }
        return buckets
            .filter { $0.value.count > 1 }
            .map { PublisherGroup(key: $0.key, variants: $0.value) }
            .sorted { $0.total > $1.total }
    }
}
