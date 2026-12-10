import SwiftUI

struct FocusShortcut: Codable, Identifiable {
    var id = UUID()
    var label: String
    var shortcutName: String

    var url: URL? {
        var components = URLComponents()
        components.scheme = "shortcuts"
        components.host = "run-shortcut"
        components.queryItems = [URLQueryItem(name: "name", value: shortcutName)]
        return components.url
    }
}

struct FocusShortcuts: View {
    @AppStorage("offgrid.focusShortcuts") private var stored = Data()
    @State private var name = ""
    @State private var label = ""

    private var shortcuts: [FocusShortcut] {
        (try? PropertyListDecoder().decode([FocusShortcut].self, from: stored)) ?? []
    }

    var body: some View {
        Form {
            Section {
                ForEach(shortcuts) { shortcut in
                    LabeledContent(shortcut.label, value: shortcut.shortcutName)
                }
                .onMove { indices, destination in
                    var updated = shortcuts
                    updated.move(fromOffsets: indices, toOffset: destination)
                    save(updated)
                }
                .onDelete { indices in
                    var updated = shortcuts
                    updated.remove(atOffsets: indices)
                    save(updated)
                }
            } header: {
                Text("Focus tab")
            } footer: {
                Text("Create a shortcut in Apple Shortcuts, such as Open Maps, and enter its exact name below. OffGrid shields still apply when you use it.")
            }
            Section("Add a shortcut") {
                TextField("Display label", text: $label)
                TextField("Name in Apple Shortcuts", text: $name)
                Button("Add shortcut") {
                    save(shortcuts + [FocusShortcut(label: trimmedLabel, shortcutName: trimmedName)])
                    label = ""
                    name = ""
                }
                .disabled(trimmedLabel.isEmpty || trimmedName.isEmpty)
            }
        }
        .navigationTitle("Focus shortcuts")
        .toolbar { EditButton() }
    }

    private var trimmedLabel: String { label.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func save(_ shortcuts: [FocusShortcut]) {
        if let data = try? PropertyListEncoder().encode(shortcuts) { stored = data }
    }
}

struct FocusShortcutLinks: View {
    @AppStorage("offgrid.focusShortcuts") private var stored = Data()

    var body: some View {
        if let shortcuts = try? PropertyListDecoder().decode([FocusShortcut].self, from: stored),
           !shortcuts.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("Shortcuts").font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(shortcuts) { shortcut in
                    if let url = shortcut.url {
                        Link(destination: url) {
                            HStack {
                                Text(shortcut.label)
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.footnote)
                                    .accessibilityHidden(true)
                            }
                            .frame(minHeight: 44)
                        }
                    }
                }
            }
            .padding(20)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
        }
    }
}
