import Foundation
import Testing
@testable import MacLockCore

@MainActor
@Suite("LockCoordinator")
struct LockCoordinatorTests {
    @Test("Starting persists and enforces the lock")
    func startsLock() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let store = MemoryStore()
        let locker = FakeScreenLocker()
        let sleepPreventer = FakeSleepPreventer()
        let loginItem = FakeLoginItemRegistrar()
        let coordinator = LockCoordinator(
            store: store,
            screenLocker: locker,
            sleepPreventer: sleepPreventer,
            loginItemRegistrar: loginItem
        )

        try coordinator.start(duration: 3_600, now: now)

        #expect(coordinator.deadline == now.addingTimeInterval(3_600))
        #expect(store.deadline == coordinator.deadline)
        #expect(locker.lockCount == 1)
        #expect(sleepPreventer.beginCount == 1)
        #expect(loginItem.registrationCount == 1)
    }

    @Test("Finishing clears persistence and releases the assertion")
    func finishesLock() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let store = MemoryStore()
        let sleepPreventer = FakeSleepPreventer()
        let coordinator = LockCoordinator(
            store: store,
            screenLocker: FakeScreenLocker(),
            sleepPreventer: sleepPreventer,
            loginItemRegistrar: FakeLoginItemRegistrar()
        )

        try coordinator.start(duration: 60, now: now)
        coordinator.enforce(now: now.addingTimeInterval(60))

        #expect(!coordinator.isActive)
        #expect(store.deadline == nil)
        #expect(sleepPreventer.endCount == 1)
    }

    @Test("A confirmed one-minute deadline remains exact after confirmation delay")
    func startsOneMinuteDeadlineAfterConfirmationDelay() throws {
        let selectedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let deadline = selectedAt.addingTimeInterval(60)
        let confirmationTime = selectedAt.addingTimeInterval(2)
        let coordinator = LockCoordinator(
            store: MemoryStore(),
            screenLocker: FakeScreenLocker(),
            sleepPreventer: FakeSleepPreventer(),
            loginItemRegistrar: FakeLoginItemRegistrar()
        )

        try coordinator.start(until: deadline, selectedAt: selectedAt, now: confirmationTime)

        #expect(coordinator.deadline == deadline)
        #expect(coordinator.remaining == 58)
    }

    @Test("Login item failure does not prevent a new lock")
    func startsWhenLoginRegistrationFails() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let locker = FakeScreenLocker()
        let sleepPreventer = FakeSleepPreventer()
        let coordinator = LockCoordinator(
            store: MemoryStore(),
            screenLocker: locker,
            sleepPreventer: sleepPreventer,
            loginItemRegistrar: FakeLoginItemRegistrar(error: TestError.registrationFailed)
        )

        try coordinator.start(duration: 60, now: now)

        #expect(coordinator.isActive)
        #expect(locker.lockCount == 1)
        #expect(sleepPreventer.beginCount == 1)
        #expect(coordinator.errorMessage == TestError.registrationFailed.localizedDescription)
    }

    @Test("Expired persisted deadlines do not restart")
    func ignoresExpiredDeadline() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let store = MemoryStore(deadline: now.addingTimeInterval(-1))
        let locker = FakeScreenLocker()
        let coordinator = LockCoordinator(
            store: store,
            screenLocker: locker,
            sleepPreventer: FakeSleepPreventer(),
            loginItemRegistrar: FakeLoginItemRegistrar()
        )

        coordinator.restore(now: now)

        #expect(store.deadline == nil)
        #expect(locker.lockCount == 0)
    }

    @Test("Future persisted deadlines restore services and enforcement")
    func restoresFutureDeadline() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let deadline = now.addingTimeInterval(3_600)
        let store = MemoryStore(deadline: deadline)
        let locker = FakeScreenLocker()
        let sleepPreventer = FakeSleepPreventer()
        let loginItem = FakeLoginItemRegistrar()
        let coordinator = LockCoordinator(
            store: store,
            screenLocker: locker,
            sleepPreventer: sleepPreventer,
            loginItemRegistrar: loginItem,
            enforcementInterval: 1
        )

        coordinator.restore(now: now)
        coordinator.enforce(now: now.addingTimeInterval(2))

        #expect(coordinator.deadline == deadline)
        #expect(coordinator.remaining == 3_598)
        #expect(loginItem.registrationCount == 1)
        #expect(sleepPreventer.beginCount == 1)
        #expect(locker.lockCount == 2)
    }

    @Test("Restore still prevents sleep when login registration fails")
    func restoreSeparatesServiceFailures() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let sleepPreventer = FakeSleepPreventer()
        let coordinator = LockCoordinator(
            store: MemoryStore(deadline: now.addingTimeInterval(3_600)),
            screenLocker: FakeScreenLocker(),
            sleepPreventer: sleepPreventer,
            loginItemRegistrar: FakeLoginItemRegistrar(error: TestError.registrationFailed)
        )

        coordinator.restore(now: now)

        #expect(coordinator.isActive)
        #expect(sleepPreventer.beginCount == 1)
        #expect(coordinator.errorMessage == TestError.registrationFailed.localizedDescription)
    }

    @Test("A delayed lock starts at the selected absolute time")
    func delayedLockTransitions() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let start = now.addingTimeInterval(45 * 60)
        let store = MemoryStore()
        let locker = FakeScreenLocker()
        let sleepPreventer = FakeSleepPreventer()
        let coordinator = LockCoordinator(
            store: store,
            screenLocker: locker,
            sleepPreventer: sleepPreventer,
            loginItemRegistrar: FakeLoginItemRegistrar()
        )

        try coordinator.schedule(startAt: start, duration: 15 * 60, selectedAt: now, now: now)
        #expect(store.scheduledStart == start)
        #expect(store.deadline == start.addingTimeInterval(15 * 60))
        #expect(coordinator.isPending)
        #expect(locker.lockCount == 0)
        #expect(sleepPreventer.beginCount == 0)

        coordinator.enforce(now: start.addingTimeInterval(-1))
        #expect(locker.lockCount == 0)
        coordinator.enforce(now: start)
        #expect(!coordinator.isPending)
        #expect(locker.lockCount == 1)
        #expect(sleepPreventer.beginCount == 1)
        coordinator.enforce(now: start.addingTimeInterval(15 * 60))
        #expect(!coordinator.isActive)
        #expect(store.scheduledStart == nil)
        #expect(store.deadline == nil)
    }

    @Test("Edit and cancel close exactly 30 minutes before start")
    func editCutoff() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let start = now.addingTimeInterval(45 * 60)
        let store = MemoryStore()
        let coordinator = LockCoordinator(
            store: store,
            screenLocker: FakeScreenLocker(),
            sleepPreventer: FakeSleepPreventer(),
            loginItemRegistrar: FakeLoginItemRegistrar()
        )
        try coordinator.schedule(startAt: start, duration: 900, selectedAt: now, now: now)

        let justBefore = start.addingTimeInterval(-1_801)
        let cutoff = start.addingTimeInterval(-1_800)
        #expect(coordinator.canEditSchedule(now: justBefore))
        #expect(!coordinator.canEditSchedule(now: cutoff))
        let revisedStart = start.addingTimeInterval(60)
        try coordinator.schedule(
            startAt: revisedStart,
            duration: 1_200,
            selectedAt: now,
            now: justBefore
        )
        #expect(store.scheduledStart == revisedStart)
        #expect(store.deadline == revisedStart.addingTimeInterval(1_200))
        let revisedCutoff = revisedStart.addingTimeInterval(-1_800)
        #expect(throws: ScheduledLockError.alreadyCommitted) {
            try coordinator.cancelSchedule(now: revisedCutoff)
        }
        #expect(throws: ScheduledLockError.alreadyCommitted) {
            try coordinator.schedule(
                startAt: start.addingTimeInterval(600),
                duration: 900,
                selectedAt: revisedCutoff,
                now: revisedCutoff
            )
        }
        #expect(store.scheduledStart == revisedStart)

        try coordinator.cancelSchedule(now: justBefore)
        #expect(store.scheduledStart == nil)
        #expect(store.deadline == nil)
    }

    @Test("A 20-minute delay is committed immediately and survives restore")
    func shortScheduleRestores() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let start = now.addingTimeInterval(20 * 60)
        let store = MemoryStore()
        let coordinator = LockCoordinator(
            store: store,
            screenLocker: FakeScreenLocker(),
            sleepPreventer: FakeSleepPreventer(),
            loginItemRegistrar: FakeLoginItemRegistrar()
        )
        try coordinator.schedule(startAt: start, duration: 900, selectedAt: now, now: now)
        #expect(!coordinator.canEditSchedule(now: now))

        let locker = FakeScreenLocker()
        let restored = LockCoordinator(
            store: store,
            screenLocker: locker,
            sleepPreventer: FakeSleepPreventer(),
            loginItemRegistrar: FakeLoginItemRegistrar()
        )
        restored.restore(now: now.addingTimeInterval(60))
        #expect(restored.isPending)
        #expect(locker.lockCount == 0)
        restored.enforce(now: start)
        #expect(locker.lockCount == 1)
    }

    @Test("A guardian registration failure stays visible when a delayed lock starts")
    func scheduledGuardianFailureRemainsVisible() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let start = now.addingTimeInterval(20 * 60)
        let coordinator = LockCoordinator(
            store: MemoryStore(),
            screenLocker: FakeScreenLocker(),
            sleepPreventer: FakeSleepPreventer(),
            loginItemRegistrar: FakeLoginItemRegistrar(error: TestError.registrationFailed)
        )

        try coordinator.schedule(startAt: start, duration: 900, selectedAt: now, now: now)
        #expect(coordinator.errorMessage == TestError.registrationFailed.localizedDescription)
        coordinator.enforce(now: start)
        #expect(coordinator.errorMessage == TestError.registrationFailed.localizedDescription)
    }
}

private enum TestError: LocalizedError {
    case registrationFailed

    var errorDescription: String? { "Registration failed." }
}

private final class MemoryStore: LockStateStoring {
    var deadline: Date?
    var scheduledStart: Date?

    init(deadline: Date? = nil) {
        self.deadline = deadline
    }

    func loadDeadline() -> Date? { deadline }
    func saveDeadline(_ deadline: Date?) { self.deadline = deadline }
    func loadScheduledStart() -> Date? { scheduledStart }
    func saveScheduledStart(_ start: Date?) { scheduledStart = start }
}

private final class FakeScreenLocker: ScreenLocking {
    var hasAccessibilityPermission = true
    var lockCount = 0

    func requestAccessibilityPermission() -> Bool { hasAccessibilityPermission }
    func lockScreen() throws { lockCount += 1 }
}

private final class FakeSleepPreventer: SleepPreventing {
    var beginCount = 0
    var endCount = 0

    func begin() throws { beginCount += 1 }
    func end() { endCount += 1 }
}

private final class FakeLoginItemRegistrar: LoginItemRegistering {
    var registrationCount = 0
    let error: Error?

    init(error: Error? = nil) {
        self.error = error
    }

    func registerIfNeeded() throws {
        registrationCount += 1
        if let error { throw error }
    }
}
