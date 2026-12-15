import Foundation
import UIKit

enum ClaudeError: LocalizedError {
    case noKey
    case http(Int, String)
    case refused
    case truncated
    case empty

    var errorDescription: String? {
        switch self {
        case .noKey:
            return "Cadastre sua chave da Anthropic em Jornada, Ajustes."
        case .http(let code, let message):
            if code == 401 { return "A chave da Anthropic não foi aceita." }
            if code == 429 { return "Muitas chamadas seguidas. Tente de novo em instantes." }
            return "A Anthropic respondeu com erro \(code). \(message)"
        case .refused:
            return "O Claude não quis responder a este pedido."
        case .truncated:
            return "A resposta veio cortada. Tente com menos livros na foto."
        case .empty:
            return "A resposta veio vazia."
        }
    }
}

struct ShelfSpine: Decodable {
    var title: String
    var author: String
    var x0: Int
    var y0: Int
    var x1: Int
    var y1: Int
}

struct ShelfReading: Decodable {
    var spines: [ShelfSpine]
}

struct SpineReading: Decodable {
    var title: String
    var author: String
    var publisher: String
}

struct ComicReading: Decodable {
    var series: String
    var number: Int
    var title: String
}

/// Chamadas diretas à API de mensagens da Anthropic. Não existe SDK oficial para Swift.
struct ClaudeClient {
    static let model = "claude-opus-5-5"
    static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    static let system = """
    Você ajuda um casal a organizar a biblioteca de casa num aplicativo chamado Folium. \
    Os livros são, em sua maioria, em português do Brasil. Leia as imagens com cuidado e \
    responda só com o que dá para ver. Quando não conseguir ler um campo, devolva texto vazio.
    """

    var apiKey: String

    static func fromKeychain() throws -> ClaudeClient {
        guard let key = Keychain.get(Keychain.anthropicKey) else { throw ClaudeError.noKey }
        return ClaudeClient(apiKey: key)
    }

    static var hasKey: Bool { Keychain.get(Keychain.anthropicKey) != nil }

    static func body(text: String, images: [Data], schema: [String: Any]?, maxTokens: Int) -> [String: Any] {
        var content: [[String: Any]] = images.map { data in
            [
                "type": "image",
                "source": ["type": "base64", "media_type": "image/jpeg", "data": data.base64EncodedString()],
            ]
        }
        content.append(["type": "text", "text": text])
        var body: [String: Any] = [
            "model": model,
            "max_tokens": maxTokens,
            "system": system,
            // Se um filtro de segurança recusar, a própria API tenta de novo em outro modelo.
            "fallbacks": "default",
            "messages": [["role": "user", "content": content]],
        ]
        if let schema {
            body["output_config"] = ["format": ["type": "json_schema", "schema": schema]]
        }
        return body
    }

    /// Lê a resposta da API e devolve o texto, conferindo antes por que ela parou.
    static func text(from data: Data, status: Int) throws -> String {
        let json = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any]) ?? [:]
        guard status == 200 else {
            let message = ((json["error"] as? [String: Any])?["message"] as? String) ?? ""
            throw ClaudeError.http(status, message)
        }
        let stop = json["stop_reason"] as? String
        if stop == "refusal" { throw ClaudeError.refused }
        if stop == "max_tokens" { throw ClaudeError.truncated }
        let blocks = json["content"] as? [[String: Any]] ?? []
        let text = blocks
            .filter { ($0["type"] as? String) == "text" }
            .compactMap { $0["text"] as? String }
            .joined()
        guard !text.isEmpty else { throw ClaudeError.empty }
        return text
    }

    func message(text: String, images: [Data] = [], schema: [String: Any]? = nil, maxTokens: Int = 16000) async throws -> String {
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 300
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        request.httpBody = try JSONSerialization.data(
            withJSONObject: Self.body(text: text, images: images, schema: schema, maxTokens: maxTokens)
        )
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        return try Self.text(from: data, status: status)
    }

    private func decoded<T: Decodable>(_ type: T.Type, text: String, images: [Data], schema: [String: Any]) async throws -> T {
        let answer = try await message(text: text, images: images, schema: schema)
        return try JSONDecoder().decode(T.self, from: Data(answer.utf8))
    }

    private static func object(_ properties: [String: Any]) -> [String: Any] {
        [
            "type": "object",
            "properties": properties,
            "required": Array(properties.keys).sorted(),
            "additionalProperties": false,
        ]
    }

    private static let string: [String: Any] = ["type": "string"]
    private static let integer: [String: Any] = ["type": "integer"]

    /// Foto de uma prateleira inteira: uma entrada por lombada, da esquerda para a direita.
    func readShelf(_ image: UIImage) async throws -> [ShelfSpine] {
        guard let jpeg = image.normalized(maxSide: 2000).jpegData(compressionQuality: 0.8) else { throw ClaudeError.empty }
        let spine = Self.object([
            "title": Self.string, "author": Self.string,
            "x0": Self.integer, "y0": Self.integer, "x1": Self.integer, "y1": Self.integer,
        ])
        let schema = Self.object(["spines": ["type": "array", "items": spine]])
        let prompt = """
        Esta é a foto de uma prateleira. Liste cada lombada visível, da esquerda para a direita. \
        Para cada uma, dê o título e o autor como estão escritos na lombada, e a caixa que a \
        envolve: x0 e y0 são o canto de cima à esquerda, x1 e y1 o canto de baixo à direita, \
        em números inteiros de 0 a 1000 relativos à largura e à altura da imagem. \
        Inclua também as lombadas que não der para ler, com título e autor vazios.
        """
        let reading = try await decoded(ShelfReading.self, text: prompt, images: [jpeg], schema: schema)
        return reading.spines.sorted { $0.x0 < $1.x0 }
    }

    func readSpine(_ image: UIImage) async throws -> SpineReading {
        guard let jpeg = image.normalized(maxSide: 1568).jpegData(compressionQuality: 0.85) else { throw ClaudeError.empty }
        let schema = Self.object(["title": Self.string, "author": Self.string, "publisher": Self.string])
        let prompt = "Esta é a lombada de um livro, talvez deitada. Leia o título, o autor e a editora."
        return try await decoded(SpineReading.self, text: prompt, images: [jpeg], schema: schema)
    }

    func readComicCover(_ image: UIImage) async throws -> ComicReading {
        guard let jpeg = image.normalized(maxSide: 1568).jpegData(compressionQuality: 0.85) else { throw ClaudeError.empty }
        let schema = Self.object(["series": Self.string, "number": Self.integer, "title": Self.string])
        let prompt = """
        Esta é a capa de um gibi. Diga o nome da série, o número da edição impresso na capa \
        e o título da história, se houver. Se não der para ler o número, devolva 0.
        """
        return try await decoded(ComicReading.self, text: prompt, images: [jpeg], schema: schema)
    }

    /// Rascunho de "por que é raro", para a pessoa revisar.
    func rarityDraft(title: String, author: String, publisher: String, year: String, edition: String, notes: String) async throws -> String {
        let prompt = """
        Escreva um rascunho curto, de dois a quatro períodos, em português do Brasil, explicando \
        por que este exemplar pode ser considerado raro numa biblioteca particular. Use só os \
        dados abaixo e o que for de conhecimento geral e seguro sobre a obra e o autor. Não \
        invente tiragem, preço nem fatos sobre este exemplar. Onde faltar informação, deixe \
        uma pergunta entre colchetes para o dono completar. Responda só com o texto.

        Título: \(title)
        Autor: \(author)
        Editora: \(publisher)
        Ano: \(year)
        Edição ou detalhe do exemplar: \(edition)
        Anotações do dono: \(notes)
        """
        return try await message(text: prompt, maxTokens: 4000)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func ping() async throws {
        _ = try await message(text: "Responda só com a palavra: ok", maxTokens: 2000)
    }
}
