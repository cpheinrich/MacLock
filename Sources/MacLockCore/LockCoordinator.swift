import Combine
import Foundation

@MainActor
public final class LockCoordinator: ObservableObject {
    @Published public private(set) var deadline: Date?
    @Published public private(set) var scheduledStart: Date?
    @Published public private(set) var remaining: TimeInterval = 0
    @Published public private(set) var untilStart: TimeInterval = 0
    @Published public private(set) var errorMessage: String?
    @Published public private(set) var hasAccessibilityPermission: Bool

    public var isActive: Bool { deadline != nil }
    public var isPending: Bool { scheduledStart != nil && untilStart > 0 }
    public static let editFreezeWindow: TimeInterval = 30 * 60

    private let store: LockStateStoring
    private let screenLocker: ScreenLocking
    private let sleepPreventer: SleepPreventing
    private let loginItemRegistrar: LoginItemRegistering
    private let enforcementInterval: TimeInterval
    private var timer: Timer?
    private var lastLockAttempt: Date?
    private var registrationErrorMessage: String?
    private var sleepErrorMessage: String?
    private var lockErrorMessage: String?
    private var sleepPreventionStarted = false

    public init(
        store: LockStateStoring = UserDefaultsLockStateStore(),
        screenLocker: ScreenLocking = SystemScreenLocker(),
        sleepPreventer: SleepPreventing = SystemSleepPreventer(),
        loginItemRegistrar: LoginItemRegistering = SystemLoginItemRegistrar(),
        enforcementInterval: TimeInterval = 1
    ) {
        self.store = store
        self.screenLocker = screenLocker
        self.sleepPreventer = sleepPreventer
        self.loginItemRegistrar = loginItemRegistrar
        self.enforcementInterval = enforcementInterval
        hasAccessibilityPermission = screenLocker.hasAccessibilityPermission
    }

    public func restore(now: Date = Date()) {
        guard let persistedDate = store.loadDeadline() else {
            store.saveScheduledStart(nil)
            return
        }
        guard let restoredDeadline = LockDeadline(persistedDate: persistedDate, now: now) else {
            store.saveDeadline(nil)
            store.saveScheduledStart(nil)
            return
        }

        deadline = restoredDeadline.date
        if let storedStart = store.loadScheduledStart(), storedStart < restoredDeadline.date {
            scheduledStart = storedStart
        } else {
            scheduledStart = nil
        }
        remaining = restoredDeadline.remaining(at: now)
        untilStart = max(0, (scheduledStart ?? now).timeIntervalSince(now))
        activateServicesAndTimer(now: now)
        enforce(now: now, force: true)
    }

    @discardableResult
    public func requestAccessibilityPermission() -> Bool {
        hasAccessibilityPermission = screenLocker.requestAccessibilityPermission()
        return hasAccessibilityPermission
    }

    public func refreshAccessibilityPermission() {
        hasAccessibilityPermission = screenLocker.hasAccessibilityPermission
    }

    public func start(duration: TimeInterval, now: Date = Date()) throws {
        let newDeadline = try LockDeadline(startingAt: now, duration: duration)
        try start(until: newDeadline.date, selectedAt: now, now: now)
    }

    public func start(until deadline: Date, selectedAt: Date, now: Date = Date()) throws {
        guard !isActive else { throw ScheduledLockError.alreadyCommitted }
        let selectedDuration = deadline.timeIntervalSince(selectedAt)
        let newDeadline = try LockDeadline(startingAt: selectedAt, duration: selectedDuration)
        guard newDeadline.date > now else {
            throw LockDeadlineError.deadlinePassed
        }
        guard screenLocker.hasAccessibilityPermission else {
            throw SystemServiceError.accessibilityPermissionRequired
        }

        do {
            try loginItemRegistrar.registerIfNeeded()
            registrationErrorMessage = nil
        } catch {
            registrationErrorMessage = error.localizedDescription
        }
        try sleepPreventer.begin()
        sleepPreventionStarted = true
        sleepErrorMessage = nil

        self.deadline = newDeadline.date
        scheduledStart = nil
        untilStart = 0
        remaining = newDeadline.remaining(at: now)
        lockErrorMessage = nil
        refreshErrorMessage()
        store.saveDeadline(newDeadline.date)
        store.saveScheduledStart(nil)
        startTimer()
        enforce(now: now, force: true)
    }

    public func canEditSchedule(now: Date = Date()) -> Bool {
        guard let scheduledStart, deadline != nil else { return false }
        return scheduledStart.timeIntervalSince(now) > Self.editFreezeWindow
    }

    public func schedule(
        startAt start: Date,
        duration: TimeInterval,
        selectedAt: Date,
        now: Date = Date()
    ) throws {
        guard !isActive || canEditSchedule(now: now) else {
            throw ScheduledLockError.alreadyCommitted
        }
        _ = try LockDeadline(startingAt: selectedAt, duration: start.timeIntervalSince(selectedAt))
        guard start > selectedAt, start > now else {
            throw ScheduledLockError.startPassed
        }
        let newDeadline = try LockDeadline(startingAt: start, duration: duration)
        guard screenLocker.hasAccessibilityPermission else {
            throw SystemServiceError.accessibilityPermissionRequired
        }

        do {
            try loginItemRegistrar.registerIfNeeded()
            registrationErrorMessage = nil
        } catch {
            registrationErrorMessage = error.localizedDescription
        }

        scheduledStart = start
        deadline = newDeadline.date
        untilStart = start.timeIntervalSince(now)
        remaining = newDeadline.remaining(at: now)
        lockErrorMessage = nil
        refreshErrorMessage()
        // Write the start first so the guardian never sees a new end without its start.
        store.saveScheduledStart(start)
        store.saveDeadline(newDeadline.date)
        startTimer()
    }

    public func cancelSchedule(now: Date = Date()) throws {
        guard canEditSchedule(now: now) else {
            throw ScheduledLockError.alreadyCommitted
        }
        finish()
    }

    public func enforce(now: Date = Date(), force: Bool = false) {
        guard let deadline else { return }
        remaining = max(0, deadline.timeIntervalSince(now))

        guard remaining > 0 else {
            finish()
            return
        }

        untilStart = max(0, (scheduledStart ?? now).timeIntervalSince(now))
        if untilStart > 0 { return }

        if !sleepPreventionStarted {
            do {
                try sleepPreventer.begin()
                sleepPreventionStarted = true
                sleepErrorMessage = nil
                refreshErrorMessage()
            } catch {
                sleepErrorMessage = error.localizedDescription
                refreshErrorMessage()
            }
        }

        if !force, let lastLockAttempt, now.timeIntervalSince(lastLockAttempt) < enforcementInterval {
            return
        }

        do {
            try screenLocker.lockScreen()
            lastLockAttempt = now
            lockErrorMessage = nil
            refreshErrorMessage()
        } catch {
            lockErrorMessage = error.localizedDescription
            refreshErrorMessage()
        }
    }

    private func activateServicesAndTimer(now: Date) {
        do {
            try loginItemRegistrar.registerIfNeeded()
            registrationErrorMessage = nil
        } catch {
            registrationErrorMessage = error.localizedDescription
        }

        if scheduledStart.map({ $0 <= now }) ?? true {
            do {
                try sleepPreventer.begin()
                sleepPreventionStarted = true
                sleepErrorMessage = nil
            } catch {
                sleepErrorMessage = error.localizedDescription
            }
        }

        refreshErrorMessage()
        startTimer()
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

    private func finish() {
        timer?.invalidate()
        timer = nil
        deadline = nil
        scheduledStart = nil
        remaining = 0
        untilStart = 0
        lastLockAttempt = nil
        registrationErrorMessage = nil
        sleepErrorMessage = nil
        lockErrorMessage = nil
        refreshErrorMessage()
        store.saveDeadline(nil)
        store.saveScheduledStart(nil)
        sleepPreventer.end()
        sleepPreventionStarted = false
    }

    private func refreshErrorMessage() {
        let messages = [registrationErrorMessage, sleepErrorMessage, lockErrorMessage].compactMap { $0 }
        errorMessage = messages.isEmpty ? nil : messages.joined(separator: " ")
    }
}

public enum ScheduledLockError: LocalizedError, Equatable {
    case alreadyCommitted
    case startPassed

    public var errorDescription: String? {
        switch self {
        case .alreadyCommitted:
            "This Mac lock can no longer be changed."
        case .startPassed:
            "The confirmed start time has passed. Choose a delay again."
        }
    }
}
