import Foundation

/// A drama in a list.
struct Drama: Decodable, Equatable, Identifiable, Sendable {
    let id: Int
    let title: String
    var episodes: Int?
    var status: String?
    var downloaded: Int?

    /// "Completed • 16 eps"
    var line: String {
        let count = (episodes ?? 0) > 0 ? "\(episodes!) ep\(episodes == 1 ? "" : "s")" : ""
        return [status ?? "", count].filter { !$0.isEmpty }.joined(separator: " • ")
    }
}

struct Job: Decodable, Equatable, Sendable {
    let epId, dramaId: Int
    let title: String
    let number: Double
    let state: String
    let error: String?
    let size: Double?
    let auto: Bool?
    let finishedAt: Double?
    /// bytes, only for the one that is on its way
    let done, total, speed: Double?
    /// where it can be played from before it is complete
    let play: String?

    /// it is on its way or waits for its turn
    var going: Bool { ["queued", "downloading"].contains(state) }

    var part: Double {
        guard let done, let total, total > 0 else { return 0 }
        return min(1, max(0, done / total))
    }

    /// "42% • 80.1 MB / 190.5 MB • 1.0 MB/s"
    var progress: String {
        guard let done, let total, total > 0 else { return "Starting..." }
        return ["\(Int(part * 100))%", "\(sizeLabel(done)) / \(sizeLabel(total))", speedLabel(speed ?? 0)].filter { !$0.isEmpty }.joined(separator: " • ")
    }
}

/// `id` is the drama site's own number for it; `number` is what people call it, and can have a part (12.5).
struct Episode: Decodable, Equatable, Identifiable, Sendable {
    let id: Int
    let number: Double
    let job: Job?

    var downloaded: Bool { job?.state == "done" }
    var playable: Bool { downloaded || job?.play != nil }
    var label: String { numberLabel(number) }

    enum Tone { case plain, busy, waiting, bad }

    /// What the page says under the episode's number.
    var status: (text: String, tone: Tone) {
        guard let job else { return ("Tap to download", .plain) }
        switch job.state {
        case "done": return ("Downloaded • \(sizeLabel(job.size ?? 0))", .plain)
        case "downloading": return (job.progress + (playable ? " • Tap to play" : ""), .busy)
        case "queued": return ("Queued", .waiting)
        case "error": return ("Error: \(job.error ?? "failed")", .bad)
        default: return ("Tap to download", .plain)
        }
    }
}

struct Detail: Decodable, Equatable, Sendable {
    struct About: Decodable, Equatable, Sendable {
        let id: Int
        let title: String
        let description, status, country, released: String?
        let inList: Bool

        /// "South Korea • 2021 • Completed"
        var line: String { [country ?? "", String((released ?? "").prefix(4)), status ?? ""].filter { !$0.isEmpty }.joined(separator: " • ") }
    }

    let drama: About
    let episodes: [Episode]

    /// what "All Missing Episodes" asks for
    var missing: [Int] { episodes.filter { !$0.downloaded && $0.job?.going != true }.map(\.id) }
    /// what "Latest Episode Only" asks for
    var latest: [Int] { episodes.last.map { $0.downloaded || $0.job?.going == true ? [] : [$0.id] } ?? [] }
}

struct Downloads: Decodable, Equatable, Sendable {
    let waiting, history: [Job]
}

/// The server's settings.
struct Settings: Codable, Equatable, Sendable {
    var limitKb: Int
    var auto: Bool

    static let speeds = [512, 1024, 2048, 0]

    static func speed(_ limit: Int) -> String {
        switch limit {
        case 0: "Unlimited"
        case 512: "500 KB/s"
        case 1024: "1 MB/s (Default)"
        case 2048: "2 MB/s"
        default: "\(limit) KB/s"
        }
    }
}

func numberLabel(_ number: Double) -> String { number == number.rounded() ? String(Int(number)) : String(number) }

func sizeLabel(_ bytes: Double) -> String { String(format: "%.1f MB", bytes / 1_048_576) }

func speedLabel(_ bytes: Double) -> String {
    if bytes <= 0 { return "" }
    return bytes >= 1_048_576 ? String(format: "%.1f MB/s", bytes / 1_048_576) : String(format: "%.0f KB/s", bytes / 1024)
}
