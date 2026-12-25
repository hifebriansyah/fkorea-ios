import SwiftUI

/// The server's address, and the settings the server keeps for everyone.
struct SettingsSheet: View {
    let api: Api
    let onDone: (Api) -> Void
    @State private var address: String
    @State private var before: Settings?
    @State private var settings: Settings?
    @State private var problem: String?
    @State private var saving = false
    @Environment(\.dismiss) private var dismiss

    init(api: Api, onDone: @escaping (Api) -> Void) {
        self.api = api
        self.onDone = onDone
        _address = State(initialValue: api.base.hasPrefix("http://") ? String(api.base.dropFirst(7)) : api.base)
    }

    /// the settings below belong to the old server
    private var moved: Bool { serverAddress(address) != api.base }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Server address", text: $address).keyboardType(.URL).autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.done)
                } header: { Text(verbatim: "Server address") } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if let problem { Text(verbatim: problem).foregroundStyle(Color.bad) }
                        Text(verbatim: "The computer that runs fkorea, on your own network. If its name does not work on this phone, use its IP address.")
                    }
                }
                if let shown = Binding($settings), !moved {
                    Section {
                        Picker("Speed limit", selection: shown.limitKb) {
                            ForEach(Settings.speeds + (Settings.speeds.contains(shown.wrappedValue.limitKb) ? [] : [shown.wrappedValue.limitKb]), id: \.self) { Text(verbatim: Settings.speed($0)).tag($0) }
                        }
                        Toggle("Download new episodes of My List", isOn: shown.auto)
                    } header: { Text(verbatim: "Downloads on the server") } footer: { Text(verbatim: "These count for everyone who uses this server.") }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(saving) }
            }
        }
        .tint(.brand)
        .preferredColorScheme(.dark)
        .task {
            before = try? await api.settings()
            settings = before
        }
        .onChange(of: address) { problem = nil }
    }

    private func save() {
        guard let new = serverAddress(address) else { return problem = "This is not an address. Example: mf-asus.local:3007" }
        if moved {
            Server.address = new
            onDone(Api(base: new))
            return dismiss()
        }
        guard let settings, settings != before else { return dismiss() }
        saving = true
        Task {
            do {
                try await api.save(settings)
                onDone(api)
                dismiss()
            } catch {
                problem = "Not saved: \(error.localizedDescription)"
            }
            saving = false
        }
    }
}
