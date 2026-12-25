import SwiftUI

/// What the server downloads now, and what it did before.
struct DownloadsPage: View {
    let api: Api
    @State private var downloads: Downloads?
    @State private var failed: String?
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                if let downloads {
                    head("Active & Queued Downloads")
                    if downloads.waiting.isEmpty { empty("No active or queued downloads.") }
                    ForEach(Array(downloads.waiting.enumerated()), id: \.offset) { row($1) }
                    head("Download History").padding(.top, 14)
                    let history = downloads.history
                    if history.isEmpty { empty("No download history yet.") }
                    ForEach(Array(history.enumerated()), id: \.offset) { finished($1) }
                } else if let failed {
                    Note(text: failed)
                } else {
                    Loader().padding(40)
                }
            }
            .padding(12)
            .frame(maxWidth: 820).frame(maxWidth: .infinity)
        }
        .page("Downloads")
        .task(id: phase) {
            while !Task.isCancelled, phase == .active {
                await load()
                try? await Task.sleep(for: .seconds(1.5))
            }
        }
    }

    private func load() async {
        do {
            let new = try await api.downloads()
            if new != downloads { downloads = new }
            failed = nil
        } catch {
            if !Task.isCancelled { failed = "Error: \(error.localizedDescription)" }
        }
    }

    private func head(_ text: String) -> some View { Text(verbatim: text).font(.subheadline.weight(.semibold)).accessibilityAddTraits(.isHeader) }
    private func empty(_ text: String) -> some View { Text(verbatim: text).font(.footnote).foregroundStyle(Color.muted) }

    private func row(_ job: Job) -> some View {
        box(job.dramaId, job.title, job.number) {
            Badge(text: job.state == "downloading" ? job.progress : job.state, tint: job.state == "downloading" ? .busy : .waiting)
            if job.state == "downloading" { ProgressView(value: job.part).tint(Color(hex: 0x3B82F6)) }
        }
    }

    private func finished(_ item: Job) -> some View {
        box(item.dramaId, item.title, item.number) {
            HStack(spacing: 6) {
                Badge(text: item.auto == true ? "Auto" : "Manual", tint: item.auto == true ? .busy : .muted)
                Badge(text: item.state == "done" ? sizeLabel(item.size ?? 0) : item.state == "error" ? item.error ?? "error" : item.state, tint: item.state == "done" ? .good : .waiting)
                Spacer(minLength: 0)
                if let time = item.finishedAt, time > 0 { Text(verbatim: Date(timeIntervalSince1970: time).formatted(date: .abbreviated, time: .shortened)).font(.caption2).foregroundStyle(Color.muted).multilineTextAlignment(.trailing) }
            }
        }
    }

    private func box(_ id: Int, _ title: String, _ episode: Double, @ViewBuilder _ rest: () -> some View) -> some View {
        NavigationLink(value: Route.drama(id, title)) {
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: "\(title) — Ep \(numberLabel(episode))").font(.footnote.weight(.semibold)).multilineTextAlignment(.leading)
                rest()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12).background(Color.surface, in: .rect(cornerRadius: 10)).overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.line) }.contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
