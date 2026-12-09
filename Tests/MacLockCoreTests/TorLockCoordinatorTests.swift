import Foundation
import Testing
@testable import MacLockCore

@MainActor
@Suite("TorLockCoordinator")
struct TorLockCoordinatorTests {
    @Test("Starting persists and immediately enforces the Tor block")
    func startsBlock() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let store = TorMemoryStore()
        let blocker = FakeTorBlocker()
        let loginItem = TorFakeLoginItemRegistrar()
        let coordinator = TorLockCoordinator(
            store: store,
            blocker: blocker,
            loginItemRegistrar: loginItem
        )

        try coordinator.start(duration: 3_600, now: now)

        #expect(coordinator.deadline == now.addingTimeInterval(3_600))
        #expect(store.deadline == coordinator.deadline)
        #expect(blocker.beginCount == 1)
        #expect(blocker.enforceCount == 2)
        #expect(loginItem.registrationCount == 1)
    }

    @Test("Finishing clears only Tor persistence and restores Brave policy")
    func finishesBlock() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let store = TorMemoryStore()
        let blocker = FakeTorBlocker()
        let coordinator = TorLockCoordinator(
            store: store,
            blocker: blocker,
            loginItemRegistrar: TorFakeLoginItemRegistrar()
        )

        try coordinator.start(duration: 60, now: now)
        coordinator.enforce(now: now.addingTimeInterval(60))

        #expect(!coordinator.isActive)
        #expect(store.deadline == nil)
        #expect(blocker.endCount == 1)
    }

    @Test("A confirmed one-minute Tor deadline remains exact after confirmation delay")
    func startsOneMinuteDeadlineAfterConfirmationDelay() throws {
        let selectedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let deadline = selectedAt.addingTimeInterval(60)
        let confirmationTime = selectedAt.addingTimeInterval(2)
        let coordinator = TorLockCoordinator(
            store: TorMemoryStore(),
            blocker: FakeTorBlocker(),
            loginItemRegistrar: TorFakeLoginItemRegistrar()
        )

        try coordinator.start(until: deadline, selectedAt: selectedAt, now: confirmationTime)

        #expect(coordinator.deadline == deadline)
        #expect(coordinator.remaining == 58)
    }

    @Test("An expired persisted Tor block restores the prior Brave preference")
    func expiresPersistedBlock() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let store = TorMemoryStore(deadline: now.addingTimeInterval(-1))
        let blocker = FakeTorBlocker()
        let coordinator = TorLockCoordinator(
            store: store,
            blocker: blocker,
            loginItemRegistrar: TorFakeLoginItemRegistrar()
        )

        coordinator.restore(now: now)

        #expect(store.deadline == nil)
        #expect(blocker.beginCount == 0)
        #expect(blocker.endCount == 1)
    }

    @Test("Startup without a deadline cleans up a stale Brave preference backup")
    func cleansUpStalePolicyWithoutDeadline() {
        let blocker = FakeTorBlocker()
        let coordinator = TorLockCoordinator(
            store: TorMemoryStore(),
            blocker: blocker,
            loginItemRegistrar: TorFakeLoginItemRegistrar()
        )

        coordinator.restore()

        #expect(blocker.endCount == 1)
    }

    @Test("A future persisted Tor block resumes enforcement")
    func restoresFutureBlock() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let deadline = now.addingTimeInterval(3_600)
        let blocker = FakeTorBlocker()
        let coordinator = TorLockCoordinator(
            store: TorMemoryStore(deadline: deadline),
            blocker: blocker,
            loginItemRegistrar: TorFakeLoginItemRegistrar(),
            enforcementInterval: 1
        )

        coordinator.restore(now: now)
        coordinator.enforce(now: now.addingTimeInterval(2))

        #expect(coordinator.deadline == deadline)
        #expect(coordinator.remaining == 3_598)
        #expect(blocker.beginCount == 1)
        #expect(blocker.enforceCount == 3)
    }

    @Test("Login item failure does not prevent a Tor block")
    func startsWhenLoginRegistrationFails() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let blocker = FakeTorBlocker()
        let coordinator = TorLockCoordinator(
            store: TorMemoryStore(),
            blocker: blocker,
            loginItemRegistrar: TorFakeLoginItemRegistrar(error: TorTestError.registrationFailed)
        )

        try coordinator.start(duration: 60, now: now)

        #expect(coordinator.isActive)
        #expect(blocker.beginCount == 1)
        #expect(coordinator.errorMessage == TorTestError.registrationFailed.localizedDescription)
    }

    @Test("Tor expiration does not change an active Mac lock")
    func remainsIndependentFromMacLock() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let macCoordinator = LockCoordinator(
            store: TorMemoryStore(),
            screenLocker: TorFakeScreenLocker(),
            sleepPreventer: TorFakeSleepPreventer(),
            loginItemRegistrar: TorFakeLoginItemRegistrar()
        )
        let torCoordinator = TorLockCoordinator(
            store: TorMemoryStore(),
            blocker: FakeTorBlocker(),
            loginItemRegistrar: TorFakeLoginItemRegistrar()
        )

        try macCoordinator.start(duration: 3_600, now: now)
        try torCoordinator.start(duration: 60, now: now)
        torCoordinator.enforce(now: now.addingTimeInterval(60))

        #expect(macCoordinator.isActive)
        #expect(macCoordinator.deadline == now.addingTimeInterval(3_600))
        #expect(!torCoordinator.isActive)
    }
}

private enum TorTestError: LocalizedError {
    case registrationFailed

    var errorDescription: String? { "Registration failed." }
}

private final class TorMemoryStore: LockStateStoring {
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

private final class FakeTorBlocker: TorAccessBlocking {
    var beginCount = 0
    var enforceCount = 0
    var endCount = 0

    func begin() {
        beginCount += 1
        enforceCount += 1
    }

    func enforce() { enforceCount += 1 }
    func end() { endCount += 1 }
}

private final class TorFakeLoginItemRegistrar: LoginItemRegistering {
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

private final class TorFakeScreenLocker: ScreenLocking {
    var hasAccessibilityPermission = true

    func requestAccessibilityPermission() -> Bool { true }
    func lockScreen() throws {}
}

private final class TorFakeSleepPreventer: SleepPreventing {
    func begin() throws {}
    func end() {}
}
