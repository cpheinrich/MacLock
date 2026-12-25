import Foundation
import Testing

@testable import MacLockCore

@MainActor
@Suite("Remote control")
struct RemoteControlTests {
    @Test("Published installation rejects a Tor request without starting enforcement")
    func publishedRejectsTor() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let services = Services()
        let request = ControlRequest(
            operation: .blockTor, selectedAt: now,
            endAt: now.addingTimeInterval(600)
        )
        let response = ControlRequestHandler.handle(
            request, mac: services.mac, tor: services.tor,
            torEnabled: false, now: now
        )
        #expect(!response.accepted)
        #expect(services.torStore.deadline == nil)
    }

    @Test("A remote Mac request uses the normal coordinator and persists the exact deadline")
    func macRequest() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let services = Services()
        let request = ControlRequest(
            operation: .lockMac, selectedAt: now,
            endAt: now.addingTimeInterval(3_600)
        )
        let response = ControlRequestHandler.handle(
            request, mac: services.mac, tor: services.tor, now: now.addingTimeInterval(2)
        )

        #expect(response.accepted)
        #expect(response.macEnd == request.endAt)
        #expect(services.macStore.deadline == request.endAt)
        #expect(services.locker.lockCount == 1)
        #expect(services.sleep.beginCount == 1)
        #expect(services.torStore.deadline == nil)
    }

    @Test("A longer existing Mac lock satisfies a request without another screen lock")
    func alreadyLockedMac() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let services = Services()
        let first = ControlRequest(
            operation: .lockMac, selectedAt: now, endAt: now.addingTimeInterval(3_600)
        )
        let second = ControlRequest(
            operation: .lockMac, selectedAt: now, endAt: now.addingTimeInterval(600)
        )
        #expect(ControlRequestHandler.handle(first, mac: services.mac, tor: services.tor, now: now).accepted)
        let answer = ControlRequestHandler.handle(second, mac: services.mac, tor: services.tor, now: now)
        #expect(answer.accepted)
        #expect(answer.macEnd == first.endAt)
        #expect(services.locker.lockCount == 1)
    }

    @Test("A delayed remote request preserves start, end, and the edit cutoff")
    func scheduleRequest() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let start = now.addingTimeInterval(3_600)
        let services = Services()
        let request = ControlRequest(
            operation: .scheduleMac, selectedAt: now,
            startAt: start, endAt: start.addingTimeInterval(900)
        )
        let response = ControlRequestHandler.handle(
            request, mac: services.mac, tor: services.tor, now: now)
        #expect(response.accepted)
        #expect(response.macStart == start)
        #expect(services.mac.canEditSchedule(now: start.addingTimeInterval(-1_801)))
        #expect(!services.mac.canEditSchedule(now: start.addingTimeInterval(-1_800)))
        let cancel = ControlRequest(
            operation: .cancelMacSchedule, selectedAt: start.addingTimeInterval(-1_800))
        let rejected = ControlRequestHandler.handle(
            cancel, mac: services.mac, tor: services.tor, now: start.addingTimeInterval(-1_800)
        )
        #expect(!rejected.accepted)
        #expect(services.macStore.deadline == request.endAt)
    }

    @Test("Remote schedules validate both multi-day intervals before committing", arguments: [
        (2_592_000.0, 2_592_000.0, true),
        (2_592_001.0, 900.0, false),
        (3_600.0, 2_592_001.0, false),
    ])
    func multiDaySchedule(delay: TimeInterval, duration: TimeInterval, accepted: Bool) {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let start = now.addingTimeInterval(delay)
        let services = Services()
        let request = ControlRequest(
            operation: .scheduleMac, selectedAt: now,
            startAt: start, endAt: start.addingTimeInterval(duration)
        )
        let response = ControlRequestHandler.handle(
            request, mac: services.mac, tor: services.tor, now: now)
        #expect(response.accepted == accepted)
        #expect(services.macStore.start == (accepted ? start : nil))
        #expect(services.macStore.deadline == (accepted ? request.endAt : nil))
    }

    @Test("An existing longer Tor block satisfies a request without shortening it")
    func cannotShortenTor() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let services = Services()
        let first = ControlRequest(
            operation: .blockTor, selectedAt: now,
            endAt: now.addingTimeInterval(3_600)
        )
        let second = ControlRequest(
            operation: .blockTor, selectedAt: now,
            endAt: now.addingTimeInterval(600)
        )
        #expect(
            ControlRequestHandler.handle(first, mac: services.mac, tor: services.tor, now: now).accepted)
        let rejected = ControlRequestHandler.handle(
            second, mac: services.mac, tor: services.tor, now: now)
        #expect(rejected.accepted)
        #expect(rejected.torEnd == first.endAt)
        #expect(services.torStore.deadline == first.endAt)
    }

    @Test("A remote request cannot extend or replace an active Tor block")
    func cannotReplaceTor() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let services = Services()
        let first = ControlRequest(
            operation: .blockTor, selectedAt: now, endAt: now.addingTimeInterval(600)
        )
        let second = ControlRequest(
            operation: .blockTor, selectedAt: now, endAt: now.addingTimeInterval(3_600)
        )
        #expect(
            ControlRequestHandler.handle(first, mac: services.mac, tor: services.tor, now: now).accepted)
        let rejected = ControlRequestHandler.handle(
            second, mac: services.mac, tor: services.tor, now: now)
        #expect(!rejected.accepted)
        #expect(services.torStore.deadline == first.endAt)
    }

    @Test("Old remote commands cannot start a lock after a delayed connection")
    func staleRequest() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let services = Services()
        let request = ControlRequest(
            operation: .blockTor, selectedAt: now.addingTimeInterval(-121),
            endAt: now.addingTimeInterval(3_600)
        )
        let response = ControlRequestHandler.handle(
            request, mac: services.mac, tor: services.tor, now: now)
        #expect(!response.accepted)
        #expect(services.torStore.deadline == nil)
    }

    @Test("A deliberate confirmation delay does not make a newly issued request stale")
    func confirmationDelay() {
        let selectedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let issuedAt = selectedAt.addingTimeInterval(180)
        let services = Services()
        let request = ControlRequest(
            operation: .blockTor, issuedAt: issuedAt, selectedAt: selectedAt,
            endAt: selectedAt.addingTimeInterval(900)
        )
        let answer = ControlRequestHandler.handle(request, mac: services.mac, tor: services.tor, now: issuedAt)
        #expect(answer.accepted)
        #expect(services.torStore.deadline == request.endAt)
    }

    @Test("Device settings validate SSH destinations and survive reload")
    func deviceSettings() throws {
        let suite = "RemoteControlTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = RemoteDeviceStore(defaults: defaults)
        let device = try RemoteDevice(
            name: "Mac mini", host: "mac-mini.example.test", username: "test-user"
        )
        store.upsert(device)
        #expect(RemoteDeviceStore(defaults: defaults).devices == [device])
        #expect(throws: RemoteDeviceError.self) {
            try RemoteDevice(name: "Bad", host: "-example-option", username: "test-user")
        }
        store.remove(device.id)
        #expect(RemoteDeviceStore(defaults: defaults).devices.isEmpty)
    }

    @Test("Each remote schedule keeps its own accepted time after a partial edit")
    func independentRemoteSchedules() throws {
        let suite = "RemoteScheduleTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = RemoteScheduleStore(defaults: defaults)
        let first = UUID()
        let second = UUID()
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let oldStart = now.addingTimeInterval(3_600)
        store.upsert(
            RemoteSchedule(deviceID: first, start: oldStart, end: oldStart.addingTimeInterval(900)))
        store.upsert(
            RemoteSchedule(deviceID: second, start: oldStart, end: oldStart.addingTimeInterval(900)))

        let revisedStart = oldStart.addingTimeInterval(600)
        store.upsert(
            RemoteSchedule(
                deviceID: first, start: revisedStart, end: revisedStart.addingTimeInterval(900)
            ))

        let reloaded = RemoteScheduleStore(defaults: defaults)
        #expect(reloaded.schedule(for: first)?.start == revisedStart)
        #expect(reloaded.schedule(for: second)?.start == oldStart)
        reloaded.remove(first)
        #expect(reloaded.schedule(for: second)?.end == oldStart.addingTimeInterval(900))
    }

    @Test("The inbox returns one response for a duplicate request ID")
    func inboxIdempotence() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacLockControlTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let inbox = ControlInbox(root: directory)
        let services = Services()
        let now = Date()
        let request = ControlRequest(
            operation: .blockTor, selectedAt: now, endAt: now.addingTimeInterval(600)
        )
        try inbox.submit(request)
        inbox.processPending(mac: services.mac, tor: services.tor)
        let firstResponse = try inbox.response(for: request.id)
        let first = try #require(firstResponse)
        #expect(first.accepted)
        #expect(services.blocker.beginCount == 1)
        try inbox.submit(request)
        inbox.processPending(mac: services.mac, tor: services.tor)
        #expect(try inbox.response(for: request.id)?.torEnd == first.torEnd)
        #expect(services.blocker.beginCount == 1)
    }
}

@MainActor
private struct Services {
    let macStore = Store()
    let torStore = Store()
    let locker = Locker()
    let sleep = Sleeper()
    let blocker = Blocker()
    let mac: LockCoordinator
    let tor: TorLockCoordinator

    init() {
        mac = LockCoordinator(
            store: macStore, screenLocker: locker,
            sleepPreventer: sleep, loginItemRegistrar: Registrar()
        )
        tor = TorLockCoordinator(store: torStore, blocker: blocker, loginItemRegistrar: Registrar())
    }
}

private final class Store: LockStateStoring {
    var deadline: Date?
    var start: Date?
    func loadDeadline() -> Date? { deadline }
    func saveDeadline(_ value: Date?) { deadline = value }
    func loadScheduledStart() -> Date? { start }
    func saveScheduledStart(_ value: Date?) { start = value }
}

private final class Locker: ScreenLocking {
    var hasAccessibilityPermission = true
    var lockCount = 0
    func requestAccessibilityPermission() -> Bool { true }
    func lockScreen() throws { lockCount += 1 }
}

private final class Sleeper: SleepPreventing {
    var beginCount = 0
    func begin() throws { beginCount += 1 }
    func end() {}
}

private final class Blocker: TorAccessBlocking {
    var beginCount = 0
    func begin() { beginCount += 1 }
    func enforce() {}
    func end() {}
}

private final class Registrar: LoginItemRegistering {
    func registerIfNeeded() throws {}
}
