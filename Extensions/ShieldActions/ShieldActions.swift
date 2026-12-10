import ManagedSettings

final class ShieldActions: ShieldActionDelegate {
    override func handle(action: ShieldAction, for application: ApplicationToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(response(to: action, target: .app(application)))
    }

    override func handle(action: ShieldAction, for webDomain: WebDomainToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(response(to: action, target: .website(webDomain)))
    }

    override func handle(action: ShieldAction, for category: ActivityCategoryToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        // This callback lacks an individual item token. A category-wide break would unblock unrelated apps.
        completionHandler(.close)
    }

    private func response(to action: ShieldAction, target: UnlockTarget) -> ShieldActionResponse {
        guard action == .secondaryButtonPressed else { return .close }
        do {
            try FocusStorage.update(applyingShields: false) { state, now in
                guard !state.activeModes(at: now).isEmpty else { return }
                state.request = UnlockRequest(target: target, createdAt: now)
            }
        } catch {
            return .defer
        }
        return .close
    }
}
