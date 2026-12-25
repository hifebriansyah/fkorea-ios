import Foundation

/// The subtitles of one episode in one language, as the server sends them (WebVTT).
struct Subtitles: Equatable, Sendable {
    struct Cue: Equatable, Sendable {
        let start, end: Double
        let text: String
    }

    let cues: [Cue]

    init(_ vtt: String) {
        let lines = vtt.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n")
        var found: [Cue] = [], times: (Double, Double)?, words: [String] = []
        func close() {
            let text = Self.plain(words.joined(separator: "\n"))
            if let times, !text.isEmpty { found.append(Cue(start: times.0, end: times.1, text: text)) }
            (times, words) = (nil, [])
        }
        for line in lines.map({ $0.trimmingCharacters(in: .whitespaces) }) {
            let sides = line.components(separatedBy: "-->")
            if line.isEmpty {
                close()
            } else if sides.count == 2, let start = Self.seconds(sides[0]), let end = Self.seconds(sides[1]) {
                close()
                times = (start, end)
            } else if times != nil {
                words.append(line)
            }
        }
        close()
        cues = found
    }

    /// What to show at this moment, or an empty text.
    func at(_ time: Double) -> String { cues.filter { time >= $0.start && time < $0.end }.map(\.text).joined(separator: "\n") }

    /// "en" is "English".
    static func language(_ code: String) -> String { Locale(identifier: "en").localizedString(forIdentifier: code) ?? code }

    /// The kept language if there is one like that, else English, else the first; "off" for none.
    static func wanted(_ kept: String, from languages: [String]) -> String {
        if kept == "off" || languages.contains(kept) { return kept }
        return languages.contains("en") ? "en" : languages.first ?? "off"
    }

    /// "01:02:03.500", with or without the hours
    private static func seconds(_ text: String) -> Double? {
        guard let clock = text.split(separator: " ").first else { return nil }
        let parts = clock.replacing(",", with: ".").split(separator: ":").map { Double($0) }
        guard (2...3).contains(parts.count), !parts.contains(nil) else { return nil }
        return parts.reduce(0) { $0 * 60 + $1! }
    }

    private static func plain(_ text: String) -> String {
        var text = text.replacing(#/<[^>]*>/#, with: "")
        for (code, letter) in [("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&")] { text = text.replacingOccurrences(of: code, with: letter) }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
