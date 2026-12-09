import Combine
import Foundation

@MainActor
public final class TorLockCoordinator: ObservableObject {
    @Published public private(set) var deadline: Date?
    @Published public private(set) var remaining: TimeInterval = 0
    @Published public private(set) var errorMessage: String?

    public var isActive: Bool { deadline != nil }

    private let store: LockStateStoring
    private let blocker: TorAccessBlocking
    private let loginItemRegistrar: LoginItemRegistering
    private let enforcementInterval: TimeInterval
    private var timer: Timer?
    private var lastEnforcement: Date?

    public init(
        store: LockStateStoring = UserDefaultsLockStateStore(key: "activeTorLockDeadline"),
        blocker: TorAccessBlocking = SystemTorAccessBlocker(),
        loginItemRegistrar: LoginItemRegistering = SystemLoginItemRegistrar(),
        enforcementInterval: TimeInterval = 1
    ) {
        self.store = store
        self.blocker = blocker
        self.loginItemRegistrar = loginItemRegistrar
        self.enforcementInterval = enforcementInterval
    }

    public func restore(now: Date = Date()) {
        guard let persistedDate = store.loadDeadline() else {
            blocker.end()
            return
        }
        guard let restoredDeadline = TorLockDeadline(persistedDate: persistedDate, now: now) else {
            store.saveDeadline(nil)
            blocker.end()
            return
        }

        deadline = restoredDeadline.date
        remaining = restoredDeadline.remaining(at: now)
        registerGuardian()
        blocker.begin()
        startTimer()
        enforce(now: now, force: true)
    }

    public func start(duration: TimeInterval, now: Date = Date()) throws {
        let newDeadline = try TorLockDeadline(startingAt: now, duration: duration)
        try start(until: newDeadline.date, selectedAt: now, now: now)
    }

    public func start(until deadline: Date, selectedAt: Date, now: Date = Date()) throws {
        guard !isActive else { throw TorLockDeadlineError.alreadyCommitted }
        let selectedDuration = deadline.timeIntervalSince(selectedAt)
        let newDeadline = try TorLockDeadline(startingAt: selectedAt, duration: selectedDuration)
        guard newDeadline.date > now else {
            throw TorLockDeadlineError.deadlinePassed
        }

        self.deadline = newDeadline.date
        remaining = newDeadline.remaining(at: now)
        store.saveDeadline(newDeadline.date)
        registerGuardian()
        blocker.begin()
        startTimer()
        enforce(now: now, force: true)
    }

    public func enforce(now: Date = Date(), force: Bool = false) {
        guard let deadline else { return }
        remaining = max(0, deadline.timeIntervalSince(now))

        guard remaining > 0 else {
            finish()
            return
        }

        if !force, let lastEnforcement,
           now.timeIntervalSince(lastEnforcement) < enforcementInterval
        {
            return
        }

        blocker.enforce()
        lastEnforcement = now
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.enforce()
            }
        }
        if let timer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    private func registerGuardian() {
        do {
            try loginItemRegistrar.registerIfNeeded()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func finish() {
        timer?.invalidate()
        timer = nil
        deadline = nil
        remaining = 0
        lastEnforcement = nil
        errorMessage = nil
        store.saveDeadline(nil)
        blocker.end()
    }
}
