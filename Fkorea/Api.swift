import Foundation

private struct Items: Decodable { let items: [Drama] }

/// The fkorea server (../fkorea-web/src/server.rs). `base` is e.g. http://mf-asus.local:3007.
struct Api: Equatable, Sendable {
    var base = Server.address

    // The server may have to ask the drama site for these, which can be slow.
    func list(_ name: String) async throws -> [Drama] { (try await get("/api/lists?tab=" + name, timeout: 60) as Items).items }
    func search(_ words: String) async throws -> [Drama] { (try await get("/api/search?q=" + Self.coded(words), timeout: 60) as Items).items }
    func detail(_ id: Int) async throws -> Detail { try await get("/api/drama/\(id)", timeout: 60) }

    func disk() async throws -> Disk { try await get("/api/disk") }
    func downloads() async throws -> Downloads { try await get("/api/downloads") }
    func settings() async throws -> Settings { try await get("/api/settings") }

    /// The languages of an episode's subtitles.
    func languages(_ episode: Int) async throws -> [String] {
        struct Answer: Decodable { let langs: [String] }
        return (try await get("/api/subs/\(episode)", timeout: 60) as Answer).langs
    }

    func subtitles(_ episode: Int, _ language: String) async throws -> Subtitles {
        Subtitles(String(decoding: try await send(URLRequest(url: url("/sub/\(episode)/\(language)"), timeoutInterval: 60)), as: UTF8.self))
    }

    func keep(_ id: Int, inList: Bool) async throws {
        struct Change: Encodable { let id: Int, on: Bool }
        try await post("/api/list", Change(id: id, on: inList))
    }

    func save(_ settings: Settings) async throws { try await post("/api/settings", settings) }

    func download(_ id: Int, _ episodes: [Int]) async throws {
        struct Order: Encodable { let dramaId: Int, episodes: [Int] }
        try await post("/api/download", Order(dramaId: id, episodes: episodes))
    }

    /// What the web page with this code is doing. Waits up to ten seconds for something newer than `version`.
    func remote(_ code: String, after version: Int) async throws -> RemoteNews {
        try await get("/api/remote/state?code=\(code)&phone=\(Remote.phone)&name=\(Self.coded(await Remote.name))&v=\(version)", timeout: 20)
    }

    func command(_ code: String, _ command: RemoteCommand) async throws { try await post("/api/remote/command", RemoteOrder(code: code, command: command)) }

    func leave(_ code: String) async throws { try await post("/api/remote/leave", ["code": code, "phone": Remote.phone]) }

    func video(_ episode: Int) -> URL { url("/video/\(episode)") }

    /// An address that the server gave.
    func address(_ path: String) -> URL { url(path) }

    func cover(_ drama: Int) -> URL { url("/cover/\(drama)") }

    /// Letters and digits stay, everything else is written as %XX (a "+" would arrive as a space).
    static func coded(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"))!
    }

    private func url(_ path: String) -> URL { URL(string: base + path)! }

    private func get<Answer: Decodable>(_ path: String, timeout: TimeInterval = 10) async throws -> Answer {
        try JSONDecoder().decode(Answer.self, from: try await send(URLRequest(url: url(path), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)))
    }

    private func post(_ path: String, _ body: some Encodable) async throws {
        var request = URLRequest(url: url(path), timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        _ = try await send(request)
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status != 200 { throw Refused(status, data) }
        return data
    }
}
