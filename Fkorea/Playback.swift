import AVFoundation
import Foundation
import Observation

func timeLabel(_ seconds: Double) -> String {
    let all = seconds.isFinite ? max(0, Int(seconds)) : 0
    let rest = String(format: "%02d", all % 60)
    return all >= 3600 ? "\(all / 3600):\(String(format: "%02d", all / 60 % 60)):\(rest)" : "\(all / 60):\(rest)"
}

func rateLabel(_ rate: Float) -> String { "\(rate.formatted(.number.locale(Locale(identifier: "en")))) x".replacing(" ", with: "") }

/// What to play: one episode of a drama. `episodes` are all of them in their order, so the player knows which one is next.
struct Watching: Identifiable {
    let title: String
    let episodes: [Episode]
    let id: Int
}

@MainActor @Observable
final class Playback {
    nonisolated static let rates: [Float] = [1, 1.25, 1.5, 2, 0.75]

    let player = AVPlayer()
    let title: String
    private let episodes: [Episode]
    private var at: Int
    private(set) var time = 0.0
    private(set) var length = 0.0
    private(set) var playing = false
    private(set) var waiting = true
    private(set) var failed = false
    private(set) var rate: Float = 1
    /// seconds until the next episode starts by itself
    private(set) var countdown: Int?
    /// the words to show now
    private(set) var line = ""
    /// the languages there are
    private(set) var languages: [String] = []
    /// the one that is shown, or "off"
    private(set) var language = "off"
    private var subtitles: Subtitles?
    private let api: Api
    @ObservationIgnored private var counting: Task<Void, Never>?
    @ObservationIgnored private var asking: Task<Void, Never>?

    init(_ watching: Watching, api: Api) {
        title = watching.title
        episodes = watching.episodes
        at = watching.episodes.firstIndex { $0.id == watching.id } ?? 0
        self.api = api
    }

    var episode: Episode { episodes[at] }
    var next: Episode? { neighbour(1) }
    var previous: Episode? { neighbour(-1) }

    /// The episode before or after this one, if it can be played.
    private func neighbour(_ step: Int) -> Episode? { episodes.indices.contains(at + step) && episodes[at + step].downloaded ? episodes[at + step] : nil }

    func start() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        play(episode)
    }

    func stop() {
        cancelNext()
        asking?.cancel()
        player.pause()
        player.replaceCurrentItem(with: nil)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func play(_ wanted: Episode) {
        cancelNext()
        at = episodes.firstIndex { $0.id == wanted.id } ?? at
        (time, length, failed, waiting) = (0, 0, false, true)
        (languages, language, subtitles, line) = ([], "off", nil, "")
        // the address has no extension, so AVFoundation is told what it is
        let item = AVPlayerItem(asset: AVURLAsset(url: api.video(wanted.id), options: [AVURLAssetOverrideMIMETypeKey: "video/mp4"]))
        item.audioTimePitchAlgorithm = .timeDomain
        player.replaceCurrentItem(with: item)
        player.defaultRate = rate
        player.play()
        asking?.cancel()
        asking = Task {
            let found = (try? await api.languages(wanted.id)) ?? []
            if Task.isCancelled || found.isEmpty { return }
            languages = found
            await show(Subtitles.wanted(Self.kept, from: found))
        }
    }

    /// The language chosen last, for the next episode too.
    private static var kept: String {
        get { UserDefaults.standard.string(forKey: "subs") ?? "en" }
        set { UserDefaults.standard.set(newValue, forKey: "subs") }
    }

    /// The next language there is, and after the last one none.
    func nextLanguage() {
        let all = languages + ["off"], new = all[((all.firstIndex(of: language) ?? -1) + 1) % all.count]
        Self.kept = new
        asking?.cancel()
        asking = Task { await show(new) }
    }

    private func show(_ wanted: String) async {
        (language, subtitles, line) = (wanted, nil, "")
        if wanted == "off" { return }
        let found = try? await api.subtitles(episode.id, wanted)
        if !Task.isCancelled { subtitles = found }
    }

    /// Reads where the player is; the screen calls it a few times a second.
    func look() {
        guard let item = player.currentItem else { return }
        let now = player.currentTime().seconds, all = item.duration.seconds
        if now.isFinite, now != time { time = now }
        if all.isFinite, all != length { length = all }
        let words = subtitles?.at(time) ?? ""
        if words != line { line = words }
        let status = (playing: player.timeControlStatus != .paused, waiting: player.timeControlStatus == .waitingToPlayAtSpecifiedRate || item.status == .unknown, failed: item.status == .failed)
        if status.playing != playing { playing = status.playing }
        if status.waiting != waiting { waiting = status.waiting }
        if status.failed != failed { failed = status.failed }
    }

    func toggle() {
        cancelNext()
        if failed { return play(episode) }
        if playing {
            player.pause()
        } else {
            if length > 0, time > length - 0.5 { go(to: 0) }
            player.play()
        }
        look()
    }

    func go(to seconds: Double) {
        cancelNext()
        let target = min(max(0, seconds), length > 0 ? length : seconds)
        time = target
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func nextRate() {
        rate = Self.rates[((Self.rates.firstIndex(of: rate) ?? 0) + 1) % Self.rates.count]
        player.defaultRate = rate
        if playing { player.rate = rate }
    }

    /// The episode is over: the next one starts in five seconds.
    func ended() {
        guard let next, countdown == nil else { return }
        countdown = 5
        counting = Task {
            while let left = countdown, left > 0 {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                countdown = left - 1
            }
            play(next)
        }
    }

    func cancelNext() {
        counting?.cancel()
        counting = nil
        countdown = nil
    }
}
