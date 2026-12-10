import Combine
import DeviceActivity
import FamilyControls
import Foundation
import ManagedSettings
import UserNotifications

@MainActor
final class FocusManager: ObservableObject {
    @Published private(set) var status = AuthorizationCenter.shared.authorizationStatus
    @Published private(set) var state = FocusState()
    @Published private(set) var requesting = false
    @Published private(set) var ready = false
    @Published var errorMessage: String?
    @Published private(set) var exitAvailableAt: Date?
    @Published private(set) var completionAlerts = UserDefaults.standard.bool(forKey: "offgrid.completionAlerts")

    private var authorizationObserver: AnyCancellable?

    init() {
        authorizationObserver = AuthorizationCenter.shared.$authorizationStatus.sink { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        refresh()
    }

    var isAuthorized: Bool { status == .approved }

    func requestAuthorization() async -> Bool {
        guard !requesting else { return false }
        if isAuthorized { return ready }
        requesting = true
        defer { requesting = false }
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            refresh()
            if !isAuthorized { errorMessage = "Screen Time access was declined. You can try again or review OffGrid’s access in Settings." }
        } catch {
            refresh()
            errorMessage = "Screen Time access couldn’t be enabled. \(error.localizedDescription)"
        }
        return isAuthorized && ready
    }

    func refresh() {
        status = AuthorizationCenter.shared.authorizationStatus
        let previousSessionID = state.session?.id
        do {
            if isAuthorized {
                state = try FocusStorage.update { saved, _ in
                    // Legacy tokens represented apps and sites the user wanted to keep.
                    let defaults = UserDefaults.standard
                    guard !defaults.bool(forKey: "offgrid.migratedKeepList") else { return }
                    if let data = defaults.data(forKey: "offgrid.familyActivitySelection"),
                       let previous = try? PropertyListDecoder().decode(FamilyActivitySelection.self, from: data) {
                        saved.essentials.applicationTokens = Set(previous.applicationTokens.prefix(49))
                        saved.essentials.webDomainTokens = Set(previous.webDomainTokens.prefix(49))
                    }
                }
                UserDefaults.standard.set(true, forKey: "offgrid.migratedKeepList")
                ActivitySchedule.removeObsolete(state)
            } else {
                state = try FocusStorage.update(applyingShields: false) { saved, now in
                    if saved.session != nil || saved.modes.contains(where: { $0.schedule != nil }) {
                        saved.finishSession(at: now)
                        saved.schedulesPaused = true
                    }
                    saved.request = nil
                    saved.unlock = nil
                }
                ActivitySchedule.stop(DeviceActivityCenter().activities)
                RestrictionPolicy.store.clearAllSettings()
            }
            ready = true
        } catch {
            ready = false
            errorMessage = error.localizedDescription
            RestrictionPolicy.store.clearAllSettings()
        }
        if let previousSessionID, state.session?.id != previousSessionID, !isAuthorized {
            cancelAlert(for: previousSessionID)
        }
        // Clear shields from the prototype’s unnamed, broad allow-list store.
        ManagedSettingsStore().clearAllSettings()
    }

    func save(_ mode: FocusMode) -> Bool {
        perform {
            guard !mode.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw InputError("Give your mode a name.")
            }
            guard state.session?.modeID != mode.id else { throw InputError("End the current session before editing this mode.") }
            let previous = state.modes.first { $0.id == mode.id }
            guard previous != nil || state.modes.count < 12 else { throw InputError("You can save up to 12 modes.") }
            if let schedule = mode.schedule {
                let rules = RestrictionPolicy.rules(for: [mode], essentials: state.essentials)
                guard rules.hasShields, !schedule.days.isEmpty, schedule.duration >= 15 else {
                    throw InputError("Scheduled modes need a block list, at least one day and a window of 15 minutes or longer.")
                }
            }
            var proposed = state.modes.filter { $0.id != mode.id }
            proposed.append(mode)
            guard RestrictionPolicy.rules(for: proposed, essentials: state.essentials).fits else {
                throw InputError("Across your modes, select up to 50 apps, 50 categories and 50 websites.")
            }
            let changedSchedule = previous?.schedule != mode.schedule
            if let schedule = mode.schedule, changedSchedule {
                try requireAccess()
                try ActivitySchedule.register(schedule, for: mode.id)
            }
            do {
                try commit { saved, _ in
                    if let index = saved.modes.firstIndex(where: { $0.id == mode.id }) {
                        saved.modes[index] = mode
                    } else {
                        saved.modes.append(mode)
                    }
                }
            } catch {
                if changedSchedule {
                    if let schedule = previous?.schedule { try? ActivitySchedule.register(schedule, for: mode.id) }
                    else { ActivitySchedule.stop([ActivitySchedule.recurring(mode.id)]) }
                }
                throw error
            }
            ActivitySchedule.removeObsolete(state)
        }
    }

    func deleteMode(_ id: UUID) -> Bool {
        perform {
            guard state.session?.modeID != id else { throw InputError("End the current session before deleting this mode.") }
            try commit { saved, _ in
                saved.modes.removeAll { $0.id == id }
            }
            ActivitySchedule.removeObsolete(state)
        }
    }

    func saveEssentials(_ selection: FamilyActivitySelection) -> Bool {
        perform {
            guard selection.categoryTokens.isEmpty else {
                throw InputError("Choose individual essential apps and websites. Expand categories to select specific entries.")
            }
            guard RestrictionPolicy.rules(for: state.modes, essentials: selection).fits else {
                throw InputError("Choose up to 49 essential apps and 49 essential websites.")
            }
            try commit { saved, _ in saved.essentials = selection }
        }
    }

    func start(_ mode: FocusMode, minutes: Int) {
        perform {
            try requireAccess()
            guard state.session == nil else { throw InputError("End your current session first.") }
            let rules = RestrictionPolicy.rules(for: [mode], essentials: state.essentials)
            guard rules.hasShields else { throw InputError("Add distractions outside your essentials list before starting.") }
            let now = Date()
            let end = Date(timeIntervalSince1970: ceil(now.addingTimeInterval(Double(minutes) * 60).timeIntervalSince1970))
            let session = FocusSession(modeID: mode.id, name: mode.name, startedAt: now, endsAt: end)
            try ActivitySchedule.registerBoundary(end, id: session.id)
            do {
                try commit { saved, _ in saved.session = session }
            } catch {
                ActivitySchedule.stop([ActivitySchedule.boundary(session.id)])
                throw error
            }
            scheduleAlert(for: session)
        }
    }

    func stopSession() {
        guard !requiresReflection || exitAvailableAt.map({ $0 <= Date() }) == true else { return }
        let previous = state.session?.id
        perform {
            try commit { saved, now in
                saved.finishSession(at: now)
                saved.unlock = nil
                saved.request = nil
            }
            cancelAlert(for: previous)
            ActivitySchedule.removeObsolete(state)
            exitAvailableAt = nil
        }
    }

    var requiresReflection: Bool {
        state.modes.first(where: { $0.id == state.session?.modeID })?.strict == true
    }

    func cancelReflection() { exitAvailableAt = nil }

    func beginReflection() {
        exitAvailableAt = Date().addingTimeInterval(30)
    }

    func emergencyRelease() {
        let previous = state.session?.id
        let success = perform {
            try commit { saved, now in
                saved.finishSession(at: now)
                saved.schedulesPaused = true
                saved.unlock = nil
                saved.request = nil
            }
            ActivitySchedule.removeObsolete(state)
        }
        if !success {
            // Even if shared settings are inaccessible, remove the system shields immediately.
            ActivitySchedule.stop(DeviceActivityCenter().activities)
            RestrictionPolicy.store.clearAllSettings()
            ManagedSettingsStore().clearAllSettings()
        }
        cancelAlert(for: previous)
        exitAvailableAt = nil
    }

    func resumeSchedules() {
        perform {
            try requireAccess()
            for mode in state.modes {
                if let schedule = mode.schedule {
                    try ActivitySchedule.register(schedule, for: mode.id)
                }
            }
            try commit { saved, _ in saved.schedulesPaused = false }
        }
    }

    func dismissUnlock() {
        perform { try commit { saved, _ in saved.request = nil } }
    }

    func approveUnlock() -> Bool {
        perform {
            try requireAccess()
            guard let request = state.request,
                  request.createdAt.addingTimeInterval(600) > Date(),
                  state.unlock == nil else { throw InputError("This request expired or another temporary unlock is active.") }
            let end = Date(timeIntervalSince1970: ceil(Date().addingTimeInterval(300).timeIntervalSince1970))
            let unlock = TemporaryUnlock(id: UUID(), target: request.target, expiresAt: end)
            try ActivitySchedule.registerBoundary(end, id: unlock.id)
            do {
                try commit { saved, now in
                    guard saved.request?.createdAt == request.createdAt, !saved.activeModes(at: now).isEmpty else {
                        throw InputError("This request has expired.")
                    }
                    saved.unlock = unlock
                    saved.request = nil
                }
            } catch {
                ActivitySchedule.stop([ActivitySchedule.boundary(unlock.id)])
                throw error
            }
        }
    }

    func checkBoundaries() {
        let now = Date()
        guard state.session.map({ $0.endsAt <= now }) == true
                || state.unlock.map({ $0.expiresAt <= now }) == true
                || state.request.map({ $0.createdAt.addingTimeInterval(600) <= now }) == true else { return }
        refresh()
    }

    func setCompletionAlerts(_ enabled: Bool) async {
        let center = UNUserNotificationCenter.current()
        if enabled {
            do {
                guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                    errorMessage = "Notifications are disabled. You can allow them in iOS Settings."
                    return
                }
                completionAlerts = true
                if let session = state.session { scheduleAlert(for: session) }
            } catch {
                errorMessage = error.localizedDescription
            }
        } else {
            completionAlerts = false
            cancelAlert(for: state.session?.id)
        }
        UserDefaults.standard.set(completionAlerts, forKey: "offgrid.completionAlerts")
    }

    private func scheduleAlert(for session: FocusSession) {
        guard completionAlerts, session.endsAt > Date() else { return }
        let content = UNMutableNotificationContent()
        content.title = "Focus session complete"
        content.body = session.name
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, session.endsAt.timeIntervalSinceNow), repeats: false)
        let request = UNNotificationRequest(identifier: session.id.uuidString, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    private func cancelAlert(for id: UUID?) {
        guard let id else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id.uuidString])
    }

    private func requireAccess() throws {
        guard isAuthorized, ready else { throw InputError("Enable Screen Time access first.") }
    }

    private func commit(_ change: (inout FocusState, Date) throws -> Void) throws {
        state = try FocusStorage.update(applyingShields: isAuthorized, change)
    }

    @discardableResult
    private func perform(_ operation: () throws -> Void) -> Bool {
        do {
            try operation()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}

private struct InputError: LocalizedError {
    let message: String

    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
