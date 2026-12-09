import Foundation

public enum TorFeatureMigration {
    public static func disable(
        blocker: TorAccessBlocking = SystemTorAccessBlocker(),
        store: LockStateStoring = UserDefaultsLockStateStore(key: ActiveLockState.torDeadlineKey)
    ) {
        blocker.end()
        store.saveDeadline(nil)
    }
}
