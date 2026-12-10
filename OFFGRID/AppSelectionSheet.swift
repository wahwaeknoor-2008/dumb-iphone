import FamilyControls
import SwiftUI

struct AppSelectionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: FamilyActivitySelection
    let essentials: Bool
    let onSave: (FamilyActivitySelection) -> Bool

    init(selection: FamilyActivitySelection, essentials: Bool, onSave: @escaping (FamilyActivitySelection) -> Bool) {
        _draft = State(initialValue: selection)
        self.essentials = essentials
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Text(essentials
                     ? "Choose individual apps and sites that should always stay available. Include communication, medical and authentication apps you rely on."
                     : "Choose distractions to shield. Expand a category to select individual apps.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                #if targetEnvironment(simulator)
                Text("Use a physical iPhone to see your installed apps in Apple’s picker.")
                    .font(.footnote)
                    .padding([.horizontal, .bottom])
                #endif
                FamilyActivityPicker(selection: $draft)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationTitle(essentials ? "Essential apps" : "Block list")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if onSave(draft) { dismiss() }
                    }
                    .disabled(essentials && !draft.categoryTokens.isEmpty)
                }
            }
        }
    }
}
