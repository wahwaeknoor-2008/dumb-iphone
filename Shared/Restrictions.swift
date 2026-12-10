import Darwin
import FamilyControls
import Foundation
import ManagedSettings

enum RestrictionPolicy {
    static let store = ManagedSettingsStore(named: .init("offgrid.focus"))

    // Apple limits each shield list and category exception list to 50 tokens.
    static let limit = 50

    struct Rules {
        var apps = Set<ApplicationToken>()
        var categories = Set<ActivityCategoryToken>()
        var websites = Set<WebDomainToken>()
        var essentialApps = Set<ApplicationToken>()
        var essentialWebsites = Set<WebDomainToken>()

        var hasShields: Bool {
            !categories.isEmpty || !apps.subtracting(essentialApps).isEmpty || !websites.subtracting(essentialWebsites).isEmpty
        }

        var fits: Bool {
            apps.count <= limit && categories.count <= limit && websites.count <= limit
                && essentialApps.count < limit && essentialWebsites.count < limit
        }
    }

    static func rules(for modes: [FocusMode], essentials: FamilyActivitySelection) -> Rules {
        var rules = Rules(essentialApps: essentials.applicationTokens, essentialWebsites: essentials.webDomainTokens)
        for mode in modes {
            rules.apps.formUnion(mode.blocked.applicationTokens)
            rules.categories.formUnion(mode.blocked.categoryTokens)
            rules.websites.formUnion(mode.blocked.webDomainTokens)
        }
        return rules
    }

    static func apply(_ state: FocusState, now: Date) {
        let active = state.activeModes(at: now)
        var rules = rules(for: active, essentials: state.essentials)
        guard !active.isEmpty, rules.fits else {
            store.clearAllSettings()
            return
        }

        if let unlock = state.unlock, unlock.expiresAt > now {
            switch unlock.target {
            case .app(let token): rules.essentialApps.insert(token)
            case .website(let token): rules.essentialWebsites.insert(token)
            }
        }

        let apps = rules.apps.subtracting(rules.essentialApps)
        let sites = rules.websites.subtracting(rules.essentialWebsites)
        store.shield.applications = apps.isEmpty ? nil : apps
        store.shield.webDomains = sites.isEmpty ? nil : sites
        store.shield.applicationCategories = rules.categories.isEmpty
            ? nil : .specific(rules.categories, except: rules.essentialApps)
        store.shield.webDomainCategories = rules.categories.isEmpty
            ? nil : .specific(rules.categories, except: rules.essentialWebsites)
    }
}

enum FocusStorage {
    enum Failure: LocalizedError {
        case unavailable
        case lockFailed

        var errorDescription: String? {
            switch self {
            case .unavailable: return "OffGrid’s shared container is unavailable. Check the App Groups capability for your signing team."
            case .lockFailed: return "OffGrid couldn’t lock its local settings. Try again."
            }
        }
    }

    /// The app and Screen Time extensions share a lock so each update and its shield changes are ordered.
    @discardableResult
    static func update(
        applyingShields: Bool = true,
        _ change: (inout FocusState, Date) throws -> Void = { _, _ in }
    ) throws -> FocusState {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "OffGridAppGroup") as? String,
              let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
        else { throw Failure.unavailable }

        let lock = open(folder.appendingPathComponent("focus.lock").path, O_CREAT | O_RDWR, mode_t(S_IRUSR | S_IWUSR))
        guard lock >= 0 else { throw Failure.lockFailed }
        defer { close(lock) }
        while flock(lock, LOCK_EX) != 0 {
            guard errno == EINTR else { throw Failure.lockFailed }
        }
        defer { flock(lock, LOCK_UN) }

        let file = folder.appendingPathComponent("focus.plist")
        let original: Data?
        do {
            original = try Data(contentsOf: file)
        } catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError {
            original = nil
        }

        var state = try original.map { try PropertyListDecoder().decode(FocusState.self, from: $0) } ?? FocusState()
        let now = Date()
        if let session = state.session, session.endsAt <= now { state.finishSession(at: now) }
        if let unlock = state.unlock, unlock.expiresAt <= now { state.unlock = nil }
        if let request = state.request, request.createdAt.addingTimeInterval(600) <= now { state.request = nil }
        try change(&state, now)
        if state.activeModes(at: now).isEmpty {
            state.request = nil
            state.unlock = nil
        }
        let data = try PropertyListEncoder().encode(state)
        if data != original {
            try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
        if applyingShields { RestrictionPolicy.apply(state, now: now) }
        return state
    }
}
