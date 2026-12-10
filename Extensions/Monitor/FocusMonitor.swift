import DeviceActivity

final class FocusMonitor: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        reconcile()
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        reconcile()
    }

    private func reconcile() {
        do {
            try FocusStorage.update()
        } catch {
            RestrictionPolicy.store.clearAllSettings()
        }
    }
}
