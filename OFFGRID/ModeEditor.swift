import FamilyControls
import SwiftUI

struct ModeEditor: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var manager: FocusManager
    @State private var draft: FocusMode
    @State private var schedule: FocusSchedule
    @State private var useSchedule: Bool
    @State private var showingPicker = false
    @State private var confirmingDelete = false

    init(manager: FocusManager, mode: FocusMode) {
        self.manager = manager
        _draft = State(initialValue: mode)
        _schedule = State(initialValue: mode.schedule ?? FocusSchedule())
        _useSchedule = State(initialValue: mode.schedule != nil)
    }

    private var editingExisting: Bool { manager.state.modes.contains { $0.id == draft.id } }
    private var running: Bool { manager.state.session?.modeID == draft.id }

    var body: some View {
        NavigationStack {
            Form {
                Section("Profile") {
                    TextField("Name", text: $draft.name)
                    Button {
                        Task {
                            if await manager.requestAuthorization() { showingPicker = true }
                        }
                    } label: {
                        HStack {
                            Label("Choose distractions", systemImage: "hand.raised")
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption)
                        }
                        .frame(minHeight: 35)
                    }
                    .disabled(manager.requesting)
                    Text(draft.blocked.summary).foregroundStyle(.secondary)
                }
                Section {
                    Toggle("Strict sessions", isOn: $draft.strict)
                } footer: {
                    Text("Ending a timed session early requires a 30-second pause. Emergency release stays available.")
                }
                Section {
                    Toggle("Run on a schedule", isOn: $useSchedule)
                    if useSchedule {
                        DatePicker("Start", selection: timeBinding(\.start), displayedComponents: .hourAndMinute)
                        DatePicker("End", selection: timeBinding(\.end), displayedComponents: .hourAndMinute)
                        ForEach(Array(Calendar.current.weekdaySymbols.enumerated()), id: \.offset) { index, day in
                            Toggle(day, isOn: Binding(
                                get: { schedule.days.contains(index + 1) },
                                set: { enabled in
                                    if enabled { schedule.days.insert(index + 1) }
                                    else { schedule.days.remove(index + 1) }
                                }
                            ))
                        }
                    }
                } footer: {
                    if useSchedule {
                        Text("Choose start days and a window of at least 15 minutes. If the end is earlier than the start, the window ends the next day.")
                    }
                }
                if running {
                    Text("You can edit this mode when its timed session ends.").font(.footnote)
                } else if editingExisting {
                    Button("Delete mode", role: .destructive) { confirmingDelete = true }
                }
            }
            .disabled(running)
            .navigationTitle(editingExisting ? "Edit mode" : "New mode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        draft.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        draft.schedule = useSchedule ? schedule : nil
                        if manager.save(draft) { dismiss() }
                    }
                    .disabled(running || !manager.ready)
                }
            }
            .sheet(isPresented: $showingPicker) {
                AppSelectionSheet(selection: draft.blocked, essentials: false) {
                    draft.blocked = $0
                    return true
                }
            }
            .confirmationDialog("Delete \(draft.name)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete mode", role: .destructive) {
                    if manager.deleteMode(draft.id) { dismiss() }
                }
            }
            .alert("OffGrid", isPresented: Binding(
                get: { manager.errorMessage != nil }, set: { if !$0 { manager.errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { manager.errorMessage = nil }
            } message: {
                Text(manager.errorMessage ?? "")
            }
        }
    }

    private func timeBinding(_ keyPath: WritableKeyPath<FocusSchedule, Int>) -> Binding<Date> {
        Binding(
            get: {
                let minutes = schedule[keyPath: keyPath]
                return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                schedule[keyPath: keyPath] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }
        )
    }
}

struct EssentialsEditor: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var manager: FocusManager

    var body: some View {
        Group {
            if manager.isAuthorized && manager.ready {
                AppSelectionSheet(selection: manager.state.essentials, essentials: true, onSave: manager.saveEssentials)
            } else {
                NavigationStack {
                    Form {
                        Text("Enable Screen Time to select the apps and websites you depend on.")
                        Button("Enable Screen Time") { Task { _ = await manager.requestAuthorization() } }
                            .disabled(manager.requesting)
                    }
                    .navigationTitle("Essential apps")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { dismiss() }
                        }
                    }
                }
            }
        }
        .alert("OffGrid", isPresented: Binding(
            get: { manager.errorMessage != nil }, set: { if !$0 { manager.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { manager.errorMessage = nil }
        } message: {
            Text(manager.errorMessage ?? "")
        }
    }
}
