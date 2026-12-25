import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var connected = NotionKey.current != nil
    @State private var checking = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if connected {
                        Label("Connected", systemImage: "checkmark.circle.fill")
                        Button("Disconnect", role: .destructive) {
                            NotionKey.remove()
                            connected = false
                        }
                    } else {
                        SecureField("Paste key", text: $key)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button(checking ? "Checking…" : "Connect") { Task { await connect() } }
                            .disabled(checking || trimmed.isEmpty)
                    }
                } header: {
                    Text("Notion key")
                } footer: {
                    if let problem {
                        Text(problem).foregroundStyle(.red)
                    } else {
                        Text(connected ? "Tasks, flashcards and workouts sync with Notion."
                                       : "Optional. Without one, workouts stay on this phone.")
                    }
                }
            }
            .bentoScreen()
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private var trimmed: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func connect() async {
        let candidate = trimmed
        checking = true
        defer { checking = false }
        problem = await NotionKey.problem(with: candidate)
        guard problem == nil else { return }
        guard NotionKey.save(candidate) else { problem = "Couldn't save the key on this phone."; return }
        key = ""
        connected = true
    }
}
