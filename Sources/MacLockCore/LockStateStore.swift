import Foundation

public protocol LockStateStoring: AnyObject {
    func loadDeadline() -> Date?
    func saveDeadline(_ deadline: Date?)
    func loadScheduledStart() -> Date?
    func saveScheduledStart(_ start: Date?)
}

public final class UserDefaultsLockStateStore: LockStateStoring {
    private let defaults: UserDefaults
    private let key: String
    private let scheduledStartKey = "scheduledMacLockStart"

    public init(defaults: UserDefaults = .standard, key: String = "activeLockDeadline") {
        self.defaults = defaults
        self.key = key
    }

    public func loadDeadline() -> Date? {
        defaults.object(forKey: key) as? Date
    }

    public func saveDeadline(_ deadline: Date?) {
        if let deadline {
            defaults.set(deadline, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    public func loadScheduledStart() -> Date? {
        defaults.object(forKey: scheduledStartKey) as? Date
    }

    public func saveScheduledStart(_ start: Date?) {
        if let start {
            defaults.set(start, forKey: scheduledStartKey)
        } else {
            defaults.removeObject(forKey: scheduledStartKey)
        }
    }
}
