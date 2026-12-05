import SwiftUI

/// Preferences window: launch at login, retention, excluded apps, and clearing history.
struct SettingsView: View {
    @AppStorage("retentionCount") private var retentionCount = 500
    @AppStorage("retentionDays") private var retentionDays = 30
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var excluded: [String] = Array(NotchSettings.excludedApps).sorted()
    @State private var newApp = ""
    @State private var message: String?

    var onClear: () -> Void

    var body: some View {
        Form {
            Section("General") {
                Toggle("Open NotchClip at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        do {
                            try LoginItem.set(on)
                        } catch {
                            message = "Could not change login item: \(error.localizedDescription)"
                            launchAtLogin = LoginItem.isEnabled
                        }
                    }
            }
            Section("History") {
                Stepper("Keep up to \(retentionCount) items", value: $retentionCount, in: 50...5000, step: 50)
                Stepper("Remove unpinned items unused for \(retentionDays) days", value: $retentionDays, in: 1...365)
                Text("Pinned items are never removed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Clear history (keeps pinned)", role: .destructive, action: onClear)
            }
            Section("Don't record copies from these apps") {
                ForEach(excluded, id: \.self) { bundle in
                    HStack {
                        Text(bundle).font(.system(size: 12, design: .monospaced))
                        Spacer()
                        Button(role: .destructive) {
                            excluded.removeAll { $0 == bundle }
                            NotchSettings.setExcludedApps(excluded)
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                    }
                }
                HStack {
                    TextField("App bundle ID, e.g. com.example.app", text: $newApp)
                    Button("Add") {
                        let id = newApp.trimmingCharacters(in: .whitespaces)
                        guard !id.isEmpty, !excluded.contains(id) else { return }
                        excluded.append(id)
                        NotchSettings.setExcludedApps(excluded)
                        newApp = ""
                    }
                    .disabled(newApp.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            if let message {
                Text(message).font(.caption).foregroundStyle(.red)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 520)
    }
}
