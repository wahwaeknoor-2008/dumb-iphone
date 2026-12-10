import FamilyControls
import Foundation
import ManagedSettings

struct FocusMode: Codable, Identifiable {
    var id = UUID()
    var name: String
    var symbol = "scope"
    var blocked = FamilyActivitySelection()
    var strict = false
    var schedule: FocusSchedule?

    static var presets: [Self] {
        [
            Self(name: "Dumb Phone", symbol: "iphone"),
            Self(name: "Study", symbol: "book"),
            Self(name: "Work", symbol: "briefcase"),
            Self(name: "Sleep", symbol: "moon")
        ]
    }
}

struct FocusSession: Codable, Identifiable {
    var id = UUID()
    let modeID: UUID
    let name: String
    let startedAt: Date
    let endsAt: Date
    var finishedAt: Date?

    var duration: TimeInterval { max(0, (finishedAt ?? startedAt).timeIntervalSince(startedAt)) }
}

enum UnlockTarget: Codable, Equatable {
    case app(ApplicationToken)
    case website(WebDomainToken)
}

struct UnlockRequest: Codable {
    let target: UnlockTarget
    let createdAt: Date
}

struct TemporaryUnlock: Codable {
    let id: UUID
    let target: UnlockTarget
    let expiresAt: Date
}

struct FocusState: Codable {
    var modes = FocusMode.presets
    var essentials = FamilyActivitySelection()
    var schedulesPaused = false
    var session: FocusSession?
    var history: [FocusSession] = []
    var request: UnlockRequest?
    var unlock: TemporaryUnlock?

    func activeModes(at date: Date) -> [FocusMode] {
        modes.filter { mode in
            if let session, session.endsAt > date, session.modeID == mode.id { return true }
            return !schedulesPaused && mode.schedule?.contains(date) == true
        }
    }

    mutating func finishSession(at date: Date) {
        guard var current = session else { return }
        current.finishedAt = min(date, current.endsAt)
        if current.duration > 0 {
            history.insert(current, at: 0)
            history = Array(history.prefix(1000))
        }
        session = nil
    }
}

extension FamilyActivitySelection {
    var isEmpty: Bool {
        applicationTokens.isEmpty && categoryTokens.isEmpty && webDomainTokens.isEmpty
    }

    var summary: String {
        "\(applicationTokens.count) apps · \(categoryTokens.count) categories · \(webDomainTokens.count) sites"
    }
}
