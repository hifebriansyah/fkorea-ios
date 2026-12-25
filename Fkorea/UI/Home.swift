import SwiftUI

enum Route: Hashable {
    case search, downloads, remote, scan
    case drama(Int, String)
}

extension Drama {
    var route: Route { .drama(id, title) }
}

/// The three lists, and the way to everything else.
struct Home: View {
    @State private var api = Api()
    /// by tab; a missing one has not been loaded yet
    @State private var lists: [Int: [Drama]] = [:]
    @State private var disk: Disk?
    @State private var failed: [Int: String] = [:]
    @State private var tab = 0
    @State private var path: [Route] = []
    @State private var changing = false
    @State private var message: String?
    @State private var remote = Remote()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                header
                TabRow(tab: $tab)
                content
            }
            .background(Color.back)
            .foregroundStyle(Color.ink)
            .toolbar(.hidden, for: .navigationBar)
            .navigationTitle("fkorea")
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .search: Search(api: api)
                case .downloads: DownloadsPage(api: api)
                case .scan: ScanPage(remote: remote) { path = [.remote] }
                case .remote: RemotePage(remote: remote)
                case let .drama(id, title): DramaPage(api: api, remote: remote, id: id, title: title) { path.append(.remote) }
                }
            }
            // also when coming back from another page, which may have changed the list
            .task(id: [phase == .active, path.isEmpty]) { if phase == .active, path.isEmpty { await load() } }
        }
        .toast($message)
        .onOpenURL { link in // fkorea://remote/123456, from the phone's own camera app
            guard let code = Remote.code(in: link.absoluteString) else { return }
            Task { if let problem = await remote.join(code) { message = problem } else { path = [.remote] } }
        }
        .onChange(of: remote.code) { if remote.code == nil, path.last == .remote { path.removeLast() } }
        .onChange(of: remote.message) { if let said = remote.message { (message, remote.message) = (said, nil) } }
        .sheet(isPresented: $changing) { SettingsSheet(api: api) { new in
            if new != api {
                api = new
                remote.api = new
                (lists, disk, failed) = ([:], nil, [:])
            }
            Task { await load() }
        } }
    }

    private var header: some View {
        HStack(spacing: 2) {
            Image("logo").resizable().frame(width: 48, height: 48).accessibilityLabel("fkorea")
            Spacer()
            DiskBadge(disk: disk) { message = $0 }.padding(.trailing, 4)
            Button { path.append(remote.code == nil ? .scan : .remote) } label: { Icon("cast").foregroundStyle(remote.code == nil ? Color.ink : .brand).frame(width: 40, height: 44).contentShape(.rect) }
                .buttonStyle(.plain).accessibilityLabel("Remote control")
            IconButton(icon: "download", label: "Downloads") { path.append(.downloads) }
            IconButton(icon: "settings", label: "Settings") { changing = true }
            IconButton(icon: "search", label: "Search") { path.append(.search) }
        }
        .padding(.leading, 12).padding(.trailing, 8)
    }

    @ViewBuilder
    private var content: some View {
        if lists.isEmpty, failed[0] != nil {
            Lost { changing = true }
        } else {
            TabView(selection: $tab) {
                ForEach(TabRow.names.indices, id: \.self) { index in
                    if lists[index] == nil, failed[index] == nil { Loader().tag(index) } else {
                        ScrollView {
                            if let failed = failed[index] { Text(verbatim: failed).font(.footnote).foregroundStyle(Color.bad).padding(.horizontal, 14).padding(.top, 6) }
                            if lists[index]?.isEmpty == true { Note(text: index == 0 ? "Your list is empty. Search for a drama to add it." : "No dramas found.") }
                            DramaGrid(api: api, list: lists[index] ?? [])
                        }
                        .contentMargins(.bottom, 30, for: .scrollContent)
                        .refreshable { await load() }
                        .tag(index)
                    }
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea(edges: .bottom)
        }
    }

    private func load() async {
        let api = api
        await withTaskGroup(of: Void.self) { all in
            for index in TabRow.names.indices { all.addTask { await load(index, api) } }
            all.addTask { if let space = try? await api.disk() { await show(space, api) } }
        }
    }

    /// The tabs do not wait for each other: List comes from the server itself, the others from the drama site.
    private func load(_ index: Int, _ api: Api) async {
        do {
            let new = try await api.list(["list", "new", "popular"][index])
            if api != self.api { return }
            if new != lists[index] { lists[index] = new }
            failed[index] = nil
        } catch {
            if api != self.api || Task.isCancelled { return }
            failed[index] = "Error: \(error.localizedDescription)"
        }
    }

    private func show(_ space: Disk, _ api: Api) { if api == self.api { disk = space } }
}

struct DramaGrid: View {
    let api: Api
    let list: [Drama]

    var body: some View {
        CardGrid {
            ForEach(list) { drama in
                NavigationLink(value: drama.route) { Card(title: drama.title, line: drama.line, badge: (drama.downloaded ?? 0) > 0 ? "\(drama.downloaded!) MP4" : nil, cover: api.cover(drama.id)) }.buttonStyle(.plain)
            }
        }
    }
}

struct Search: View {
    let api: Api
    @State private var words = ""
    @State private var results: [Drama]?
    @State private var searching: Task<Void, Never>?
    @State private var busy = false
    @State private var failed: String?

    var body: some View {
        VStack(spacing: 0) {
            SearchBox(hint: "Search Korean dramas", text: $words, onSearch: search)
            if busy {
                Loader()
            } else {
                ScrollView {
                    if let failed { Note(text: failed) } else if let results {
                        if results.isEmpty { Note(text: "No dramas found.") }
                        DramaGrid(api: api, list: results)
                    }
                }
                .scrollDismissesKeyboard(.immediately)
            }
        }
        .page("Search")
    }

    private func search() {
        let words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        if words.isEmpty { return }
        searching?.cancel()
        busy = true
        failed = nil
        searching = Task {
            do {
                let found = try await api.search(words)
                if Task.isCancelled { return }
                results = found
            } catch {
                if Task.isCancelled { return }
                failed = "Error: \(error.localizedDescription)"
            }
            busy = false
        }
    }
}
