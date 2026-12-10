import FamilyControls
import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var manager = FocusManager()
    @AppStorage("offgrid.theme") private var theme = "System"
    @AppStorage("offgrid.onboarded") private var onboarded = false
    @State private var selectedModeID: UUID?
    @State private var minutes = 25
    @State private var editor: FocusMode?
    @State private var essentialsOpen = false
    @State private var showEssentialsAfterOnboarding = false
    @State private var reflectionOpen = false
    @State private var unlockOpen = false
    @State private var tab = Tab.focus

    enum Tab { case focus, modes, progress, settings }

    private var selectedMode: FocusMode? {
        manager.state.modes.first { $0.id == selectedModeID } ?? manager.state.modes.first
    }

    var body: some View {
        TabView(selection: $tab) {
            dashboard
                .tabItem { Label("Focus", systemImage: "circle.lefthalf.filled") }
                .tag(Tab.focus)
            modes
                .tabItem { Label("Modes", systemImage: "slider.horizontal.3") }
                .tag(Tab.modes)
            ProgressScreen(state: manager.state, isAuthorized: manager.isAuthorized)
                .tabItem { Label("Progress", systemImage: "chart.bar.xaxis") }
                .tag(Tab.progress)
            settings
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(Tab.settings)
        }
        .tint(Color(uiColor: .label))
        .preferredColorScheme(theme == "Dark" ? .dark : theme == "Light" ? .light : nil)
        .fullScreenCover(isPresented: Binding(get: { !onboarded }, set: { onboarded = !$0 }), onDismiss: {
            if showEssentialsAfterOnboarding { essentialsOpen = true }
        }) {
            onboarding
        }
        .sheet(item: $editor) { mode in
            ModeEditor(manager: manager, mode: mode)
        }
        .sheet(isPresented: $essentialsOpen) {
            EssentialsEditor(manager: manager)
        }
        .sheet(isPresented: $reflectionOpen) {
            reflection
        }
        .sheet(isPresented: $unlockOpen) {
            unlockPrompt
        }
        .alert("OffGrid", isPresented: Binding(
            get: { manager.errorMessage != nil && editor == nil && !essentialsOpen && onboarded && !unlockOpen },
            set: { if !$0 { manager.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { manager.errorMessage = nil }
        } message: {
            Text(manager.errorMessage ?? "")
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active { manager.refresh() }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 1_000_000_000) } catch { return }
                manager.checkBoundaries()
            }
        }
    }

    private var dashboard: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("Less scrolling.\nMore living.")
                        .font(.largeTitle.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    focusCard
                    if !manager.isAuthorized || !manager.ready {
                        accessButton
                    }
                    if manager.state.request != nil {
                        Button { unlockOpen = true } label: {
                            Label("Review unlock request", systemImage: "lock.open")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                    if let unlock = manager.state.unlock {
                        HStack {
                            Label("Temporary access ends", systemImage: "lock.open")
                            Spacer()
                            Text(unlock.expiresAt, style: .time)
                        }
                        .font(.footnote)
                    }
                    if manager.state.schedulesPaused && manager.state.modes.contains(where: { $0.schedule != nil }) {
                        Button("Resume schedules", action: manager.resumeSchedules)
                            .buttonStyle(.bordered)
                    }
                    FocusShortcutLinks()
                    Button("Release all OffGrid shields", action: manager.emergencyRelease)
                        .font(.footnote.weight(.semibold))
                        .frame(minHeight: 44)
                        .accessibilityHint("Ends the current session and pauses all schedules immediately.")
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 18)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("OffGrid")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var focusCard: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let now = timeline.date
            let scheduled = manager.state.activeModes(at: now).filter { $0.id != manager.state.session?.modeID }
            VStack(alignment: .leading, spacing: 20) {
                if let session = manager.state.session, session.endsAt > now {
                    Label(session.name, systemImage: "circle.lefthalf.filled")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    ViewThatFits(in: .horizontal) {
                        HStack { countdown(session); Spacer(); ring(session, now: now) }
                        VStack(alignment: .leading) { countdown(session); ring(session, now: now) }
                    }
                    Button {
                        if manager.requiresReflection {
                            if manager.exitAvailableAt == nil { manager.beginReflection() }
                            reflectionOpen = true
                        } else {
                            manager.stopSession()
                        }
                    } label: {
                        Text("End session").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                } else {
                    Label("Start a focus session", systemImage: "timer")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    if let selectedMode {
                        Picker("Mode", selection: Binding(
                            get: { selectedMode.id }, set: { selectedModeID = $0 }
                        )) {
                            ForEach(manager.state.modes) { mode in Text(mode.name).tag(mode.id) }
                        }
                        .pickerStyle(.menu)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Picker("Duration", selection: $minutes) {
                            ForEach([15, 25, 45, 60, 90, 120], id: \.self) { duration in
                                Text("\(duration) minutes").tag(duration)
                            }
                        }
                        .pickerStyle(.menu)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Button {
                            if selectedMode.blocked.isEmpty {
                                editor = selectedMode
                            } else {
                                manager.start(selectedMode, minutes: minutes)
                            }
                        } label: {
                            Text(selectedMode.blocked.isEmpty ? "Set up \(selectedMode.name)" : "Start focus")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!manager.ready || (!manager.isAuthorized && !selectedMode.blocked.isEmpty))
                    } else {
                        Button("Create a mode") { editor = FocusMode(name: "") }
                            .buttonStyle(.borderedProminent)
                    }
                }
                if !scheduled.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Scheduled now").font(.caption.weight(.semibold))
                        Text(scheduled.map(\.name).joined(separator: ", ")).font(.subheadline)
                    }
                    .foregroundStyle(.secondary)
                }
            }
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
        }
    }

    private func countdown(_ session: FocusSession) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(timerInterval: session.startedAt...session.endsAt, countsDown: true)
                .font(.system(.largeTitle, design: .monospaced).weight(.semibold))
                .monospacedDigit()
            Text("Ends at \(session.endsAt.formatted(date: .omitted, time: .shortened))")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func ring(_ session: FocusSession, now: Date) -> some View {
        let total = session.endsAt.timeIntervalSince(session.startedAt)
        let progress = min(1, max(0, now.timeIntervalSince(session.startedAt) / total))
        return ZStack {
            Circle().stroke(.quaternary, lineWidth: 5)
            Circle().trim(from: 0, to: progress)
                .stroke(.primary, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 56, height: 56)
        .accessibilityHidden(true)
    }

    private var modes: some View {
        NavigationStack {
            List {
                ForEach(manager.state.modes) { mode in
                    Button { editor = mode } label: {
                        HStack(spacing: 14) {
                            Image(systemName: mode.symbol).frame(width: 25)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(mode.name).font(.headline)
                                Text(mode.blocked.isEmpty ? "Add distractions" : mode.blocked.summary)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if mode.schedule != nil { Image(systemName: "calendar").accessibilityLabel("Scheduled") }
                            if mode.strict { Image(systemName: "lock").accessibilityLabel("Strict") }
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, 7)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .overlay {
                if manager.state.modes.isEmpty {
                    Button("Create a mode") { editor = FocusMode(name: "") }
                        .buttonStyle(.borderedProminent)
                }
            }
            .navigationTitle("Focus modes")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { editor = FocusMode(name: "") } label: {
                        Label("New mode", systemImage: "plus")
                    }
                    .disabled(manager.state.modes.count >= 12)
                }
            }
        }
    }

    private var settings: some View {
        NavigationStack {
            Form {
                Section("Screen Time") {
                    if manager.isAuthorized && manager.ready {
                        Label("Access enabled", systemImage: "checkmark.circle")
                    } else {
                        accessButton
                    }
                    Button { essentialsOpen = true } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Essential apps and websites")
                            Text("Always excluded from OffGrid shields")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        Link("Open iOS Settings", destination: url)
                    }
                }
                Section("Focus tab") {
                    NavigationLink("Manage shortcuts") { FocusShortcuts() }
                }
                Section("Notifications") {
                    Toggle("Timed session completion", isOn: Binding(
                        get: { manager.completionAlerts },
                        set: { enabled in Task { await manager.setCompletionAlerts(enabled) } }
                    ))
                }
                Section("Appearance") {
                    Picker("Theme", selection: $theme) {
                        ForEach(["System", "Light", "Dark"], id: \.self) { Text($0) }
                    }
                }
                Section("Privacy") {
                    Text("OffGrid stores your selections and session history on this device. Apple’s Screen Time report displays usage in a separate extension.")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
        }
    }

    private var accessButton: some View {
        Button {
            Task {
                if manager.isAuthorized { manager.refresh() }
                else { _ = await manager.requestAuthorization() }
            }
        } label: {
            Label(manager.isAuthorized ? "Check Screen Time setup" : "Enable Screen Time", systemImage: "lock.shield")
                .frame(minHeight: 35)
        }
        .buttonStyle(.bordered)
        .disabled(manager.requesting)
    }

    private var onboarding: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Image(systemName: "circle.lefthalf.filled")
                    .font(.system(size: 52, weight: .light))
                    .accessibilityHidden(true)
                Text("Less scrolling.\nMore living.")
                    .font(.largeTitle.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                Text("OffGrid uses Apple Screen Time to shield the distractions you select. Choose your essentials before you block an entire category.")
                Label("Your selections and focus history stay on this iPhone.", systemImage: "lock.shield")
                    .foregroundStyle(.secondary)
                if let problem = manager.errorMessage {
                    Text(problem).font(.footnote)
                }
                Button {
                    Task {
                        if await manager.requestAuthorization() {
                            manager.errorMessage = nil
                            showEssentialsAfterOnboarding = true
                            onboarded = true
                        }
                    }
                } label: {
                    if manager.requesting { ProgressView().frame(maxWidth: .infinity) }
                    else { Text("Enable Screen Time").frame(maxWidth: .infinity) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(manager.requesting)
                Button("Explore OffGrid first") {
                    manager.errorMessage = nil
                    onboarded = true
                }
                .frame(minHeight: 44)
            }
            .padding(30)
            .frame(maxWidth: 540)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .interactiveDismissDisabled()
    }

    private var reflection: some View {
        NavigationStack {
            Form {
                Text("What do you need to do now? Take a moment to decide whether it can wait.")
                TimelineView(.periodic(from: .now, by: 1)) { timeline in
                    let remaining = max(0, Int(ceil((manager.exitAvailableAt ?? .now).timeIntervalSince(timeline.date))))
                    if remaining > 0 {
                        Text("You can end this session in \(remaining) seconds.")
                            .monospacedDigit()
                    }
                    Button("End focus session", role: .destructive) {
                        manager.stopSession()
                        reflectionOpen = false
                    }
                    .disabled(remaining > 0 || manager.state.session == nil)
                }
            }
            .navigationTitle("End strict session?")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Keep focusing") { reflectionOpen = false; manager.cancelReflection() }
                }
            }
        }
        .onDisappear { manager.cancelReflection() }
    }

    private var unlockPrompt: some View {
        NavigationStack {
            Form {
                if let request = manager.state.request {
                    switch request.target {
                    case .app(let token): Label(token)
                    case .website(let token): Label(token)
                    }
                    Text("Is this necessary right now? You can open this one item for five minutes. Your other shields stay on.")
                    Button("Allow for 5 minutes") {
                        if manager.approveUnlock() { unlockOpen = false }
                    }
                    Button("Keep shield on", role: .cancel) {
                        manager.dismissUnlock()
                        unlockOpen = false
                    }
                } else {
                    Text("The request has expired.")
                }
                if let error = manager.errorMessage { Text(error).font(.footnote) }
            }
            .navigationTitle("Temporary access")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { unlockOpen = false }
                }
            }
        }
        .onDisappear { manager.errorMessage = nil }
    }
}
