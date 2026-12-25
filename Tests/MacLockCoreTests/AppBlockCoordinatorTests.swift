import Foundation
import Testing
@testable import MacLockCore

@MainActor
@Suite("AppBlockCoordinator")
struct AppBlockCoordinatorTests {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    @Test("Adding, deduplicating, and removing an app persists its bundle identity")
    func selectionPersists() throws {
        let domain = "MacLockAppBlockTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let appURL = try makeApplication(bundleID: "com.openai.codex", name: "Codex")
        defer { try? FileManager.default.removeItem(at: appURL.deletingLastPathComponent()) }
        let store = UserDefaultsAppBlockStateStore(defaults: defaults)
        let coordinator = AppBlockCoordinator(
            store: store, terminator: RecordingTerminator(), registrar: NoopRegistrar()
        )

        try coordinator.addApplication(at: appURL)
        try coordinator.addApplication(at: appURL)
        #expect(coordinator.selection == [BlockedApp(bundleIdentifier: "com.openai.codex", name: "Codex")])
        #expect(store.loadSelection() == coordinator.selection)

        #expect(!coordinator.removeApplication(bundleIdentifier: "com.openai.codex"))
        #expect(AppBlockCoordinator(
            store: store, terminator: RecordingTerminator(), registrar: NoopRegistrar()
        ).selection.isEmpty)
    }

    #if !APP_STORE
    @Test("A running block keeps its committed apps when the saved list changes")
    func activeSnapshotSurvivesSelectionChange() throws {
        let store = MemoryAppBlockStore(selection: [
            BlockedApp(bundleIdentifier: "com.openai.codex", name: "Codex")
        ])
        let terminator = RecordingTerminator()
        let coordinator = AppBlockCoordinator(
            store: store, terminator: terminator, registrar: NoopRegistrar()
        )

        try coordinator.start(duration: 60, now: now)
        #expect(coordinator.removeApplication(bundleIdentifier: "com.openai.codex", now: now))
        coordinator.enforce(now: now.addingTimeInterval(59))

        #expect(store.selection.isEmpty)
        #expect(store.activeIDs == ["com.openai.codex"])
        #expect(coordinator.activeApps.map(\.name) == ["Codex"])
        #expect(terminator.calls.last == ["com.openai.codex"])
        coordinator.enforce(now: now.addingTimeInterval(60))
        #expect(store.deadline == nil)
        #expect(store.activeIDs.isEmpty)
        #expect(coordinator.activeApps.isEmpty)
        #expect(!coordinator.isActive)
    }

    @Test("Adding during a running block enforces immediately and survives relaunch")
    func additionJoinsRunningBlock() throws {
        let domain = "MacLockAppBlockTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let original = BlockedApp(bundleIdentifier: "com.example.first", name: "First")
        let appURL = try makeApplication(bundleID: "com.example.second", name: "Second")
        defer { try? FileManager.default.removeItem(at: appURL.deletingLastPathComponent()) }
        let store = UserDefaultsAppBlockStateStore(defaults: defaults)
        store.saveSelection([original])
        let terminator = RecordingTerminator()
        let coordinator = AppBlockCoordinator(store: store, terminator: terminator, registrar: NoopRegistrar())

        try coordinator.start(duration: 60, now: now)
        let duringBlock = now.addingTimeInterval(15)
        try coordinator.addApplication(at: appURL, now: duringBlock)
        try coordinator.addApplication(at: appURL, now: duringBlock)
        #expect(terminator.calls == [[original.id], [original.id, "com.example.second"]])
        #expect(store.loadDeadline() == now.addingTimeInterval(60))
        #expect(coordinator.removeApplication(bundleIdentifier: "com.example.second", now: duringBlock))
        #expect(store.loadSelection() == [original])

        let resumed = AppBlockCoordinator(store: store, terminator: terminator, registrar: NoopRegistrar())
        resumed.restore(now: duringBlock)
        #expect(resumed.activeApps.map(\.name) == ["First", "Second"])
        #expect(terminator.calls.last == [original.id, "com.example.second"])
        resumed.enforce(now: now.addingTimeInterval(60))
        #expect(store.loadActiveIDs().isEmpty)
        #expect(store.loadActiveNames().isEmpty)
        try resumed.start(duration: 60, now: now.addingTimeInterval(60))
        #expect(terminator.calls.last == [original.id])
    }

    @Test("Adding before a scheduled block starts or after it ends applies only to future locks")
    func additionRespectsBlockBoundaries() throws {
        let original = BlockedApp(bundleIdentifier: "com.example.first", name: "First")
        let appURL = try makeApplication(bundleID: "com.example.second", name: "Second")
        defer { try? FileManager.default.removeItem(at: appURL.deletingLastPathComponent()) }
        let start = now.addingTimeInterval(60)
        let end = start.addingTimeInterval(60)
        let store = MemoryAppBlockStore(selection: [original])
        let terminator = RecordingTerminator()
        let coordinator = AppBlockCoordinator(store: store, terminator: terminator, registrar: NoopRegistrar())

        try coordinator.schedule(startAt: start, duration: 60, now: now)
        try coordinator.addApplication(at: appURL, now: start.addingTimeInterval(-1))
        #expect(terminator.calls.isEmpty)
        #expect(store.activeIDs == [original.id])
        #expect(store.selection.map(\.name) == ["First", "Second"])

        coordinator.enforce(now: start)
        #expect(terminator.calls == [[original.id]])
        try coordinator.addApplication(at: appURL, now: start)
        #expect(terminator.calls == [[original.id], [original.id, "com.example.second"]])
        #expect(store.deadline == end)
        #expect(store.selection.map(\.name) == ["First", "Second"])
        #expect(!coordinator.removeApplication(bundleIdentifier: "com.example.second", now: end))
        let calls = terminator.calls
        try coordinator.addApplication(at: appURL, now: end)
        #expect(terminator.calls == calls)
        coordinator.enforce(now: end)
        #expect(coordinator.activeApps.isEmpty)
        #expect(store.selection.map(\.name) == ["First", "Second"])
    }

    @Test("A scheduled block waits for its start, resumes, and expires")
    func scheduledWindow() throws {
        let store = MemoryAppBlockStore(selection: [
            BlockedApp(bundleIdentifier: "com.openai.codex", name: "Codex")
        ])
        let terminator = RecordingTerminator()
        let start = now.addingTimeInterval(600)
        let coordinator = AppBlockCoordinator(
            store: store, terminator: terminator, registrar: NoopRegistrar()
        )
        try coordinator.schedule(startAt: start, duration: 60, now: now)

        #expect(store.scheduledStart == start)
        #expect(store.deadline == start.addingTimeInterval(60))
        #expect(terminator.calls.isEmpty)

        let resumed = AppBlockCoordinator(
            store: store, terminator: terminator, registrar: NoopRegistrar()
        )
        resumed.restore(now: now.addingTimeInterval(300))
        #expect(terminator.calls.isEmpty)
        resumed.enforce(now: start)
        #expect(terminator.calls.last == ["com.openai.codex"])
        resumed.enforce(now: start.addingTimeInterval(60))
        #expect(store.deadline == nil)
        #expect(store.scheduledStart == nil)
    }

    @Test("A selected-app block accepts the maximum delay and duration independently")
    func multiDayBlock() throws {
        let store = MemoryAppBlockStore(selection: [
            BlockedApp(bundleIdentifier: "com.example.notes", name: "Notes")
        ])
        let coordinator = AppBlockCoordinator(
            store: store, terminator: RecordingTerminator(), registrar: NoopRegistrar()
        )
        let start = now.addingTimeInterval(2_592_000)
        try coordinator.schedule(startAt: start, duration: 2_592_000, now: now)
        #expect(store.scheduledStart == start)
        #expect(store.deadline == start.addingTimeInterval(2_592_000))
    }

    @Test("A delay must be at least a minute at selection and still pending at confirmation")
    func minimumDelayAndConfirmation() throws {
        let store = MemoryAppBlockStore(selection: [
            BlockedApp(bundleIdentifier: "com.example.first", name: "First")
        ])
        let coordinator = AppBlockCoordinator(
            store: store, terminator: RecordingTerminator(), registrar: NoopRegistrar()
        )
        let start = now.addingTimeInterval(60)
        #expect(throws: AppBlockError.invalidStart) {
            try coordinator.schedule(startAt: now.addingTimeInterval(59), duration: 60, now: now)
        }
        #expect(throws: AppBlockError.invalidStart) {
            try coordinator.schedule(startAt: start, duration: 60, selectedAt: now, now: start)
        }
        #expect(throws: AppBlockError.invalidStart) {
            try coordinator.schedule(
                startAt: now.addingTimeInterval(2_592_001), duration: 60,
                selectedAt: now, now: now.addingTimeInterval(5)
            )
        }
        #expect(store.scheduledStart == nil)
        #expect(store.deadline == nil)
        #expect(store.activeIDs.isEmpty)
        #expect(!coordinator.isActive)

        try coordinator.schedule(
            startAt: start, duration: 60, selectedAt: now, now: now.addingTimeInterval(5)
        )
        #expect(store.scheduledStart == start)
        #expect(store.deadline == start.addingTimeInterval(60))
    }

    @Test("Only a future scheduled block can be cancelled")
    func cancellationAndStartBounds() throws {
        let store = MemoryAppBlockStore(selection: [
            BlockedApp(bundleIdentifier: "com.openai.codex", name: "Codex")
        ])
        let coordinator = AppBlockCoordinator(
            store: store, terminator: RecordingTerminator(), registrar: NoopRegistrar()
        )
        #expect(throws: AppBlockError.invalidStart) {
            try coordinator.schedule(startAt: now, duration: 60, now: now)
        }
        #expect(throws: AppBlockError.invalidStart) {
            try coordinator.schedule(startAt: now.addingTimeInterval(2_592_001), duration: 60, now: now)
        }
        try coordinator.schedule(startAt: now.addingTimeInterval(600), duration: 60, now: now)
        try coordinator.cancelSchedule(now: now.addingTimeInterval(599))
        #expect(!coordinator.isActive)
        try coordinator.start(duration: 60, now: now)
        #expect(throws: AppBlockError.noScheduledBlock) {
            try coordinator.cancelSchedule(now: now)
        }
    }

    @Test("Blocks require a valid selection and duration")
    func rejectsInvalidStarts() throws {
        let store = MemoryAppBlockStore(selection: [])
        let coordinator = AppBlockCoordinator(
            store: store, terminator: RecordingTerminator(), registrar: NoopRegistrar()
        )
        #expect(throws: AppBlockError.noSelection) {
            try coordinator.start(duration: 60, now: now)
        }
        store.selection = [BlockedApp(bundleIdentifier: "com.openai.codex", name: "Codex")]
        let selected = AppBlockCoordinator(
            store: store, terminator: RecordingTerminator(), registrar: NoopRegistrar()
        )
        #expect(throws: LockDeadlineError.durationTooShort) {
            try selected.start(duration: 59, now: now)
        }
        #expect(throws: LockDeadlineError.durationTooLong) {
            try selected.start(duration: 2_592_001, now: now)
        }
        #expect(store.deadline == nil)
    }

    @Test("Persistent termination failure is shown and clears when the app exits")
    func reportsFailure() throws {
        let store = MemoryAppBlockStore(selection: [
            BlockedApp(bundleIdentifier: "com.example.calculator", name: "Calculator")
        ])
        let terminator = RecordingTerminator()
        terminator.stillRunning = ["com.example.calculator"]
        let coordinator = AppBlockCoordinator(
            store: store, terminator: terminator, registrar: NoopRegistrar()
        )
        try coordinator.start(duration: 60, now: now)
        #expect(coordinator.errorMessage == nil)
        coordinator.enforce(now: now.addingTimeInterval(3))
        #expect(coordinator.errorMessage?.contains("Could not close") == true)
        terminator.stillRunning = []
        coordinator.enforce(now: now.addingTimeInterval(4))
        #expect(coordinator.errorMessage == nil)
    }
    #endif

    #if APP_STORE
    @Test("Store edition refuses new app blocks")
    func storeRejectsStarts() throws {
        let store = MemoryAppBlockStore(selection: [
            BlockedApp(bundleIdentifier: "com.openai.codex", name: "Codex")
        ])
        let coordinator = AppBlockCoordinator(
            store: store, terminator: RecordingTerminator(), registrar: NoopRegistrar()
        )
        #expect(throws: AppBlockError.unavailableInStore) {
            try coordinator.start(duration: 60, now: now)
        }
        #expect(throws: AppBlockError.unavailableInStore) {
            try coordinator.schedule(startAt: now.addingTimeInterval(60), duration: 60, now: now)
        }
        #expect(store.deadline == nil)
    }

    @Test("Store edition clears a previously saved app block")
    func storeDoesNotRestore() {
        let store = MemoryAppBlockStore(selection: [])
        store.activeIDs = ["com.openai.codex"]
        store.deadline = now.addingTimeInterval(60)
        store.scheduledStart = now
        let terminator = RecordingTerminator()
        let coordinator = AppBlockCoordinator(
            store: store, terminator: terminator, registrar: NoopRegistrar()
        )
        coordinator.restore(now: now)
        #expect(!coordinator.isActive)
        #expect(store.deadline == nil)
        #expect(store.activeIDs.isEmpty)
        #expect(terminator.calls.isEmpty)
    }
    #endif

    @Test("MacLock cannot be added to its own block list")
    func rejectsSelf() throws {
        let appURL = try makeApplication(
            bundleID: ActiveLockState.appBundleIdentifier, name: "MacLock"
        )
        defer { try? FileManager.default.removeItem(at: appURL.deletingLastPathComponent()) }
        let coordinator = AppBlockCoordinator(
            store: MemoryAppBlockStore(selection: []),
            terminator: RecordingTerminator(), registrar: NoopRegistrar()
        )
        #expect(throws: AppBlockError.cannotBlockMacLock) {
            try coordinator.addApplication(at: appURL)
        }
        #expect(coordinator.selection.isEmpty)
    }

    private func makeApplication(bundleID: String, name: String) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let app = root.appendingPathComponent("\(name).app")
        let contents = app.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist = ["CFBundleIdentifier": bundleID, "CFBundleName": name, "CFBundlePackageType": "APPL"]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
        return app
    }

}

private final class MemoryAppBlockStore: AppBlockStateStoring {
    var selection: [BlockedApp]
    var activeIDs: [String] = []
    var deadline: Date?
    var scheduledStart: Date?

    init(selection: [BlockedApp]) { self.selection = selection }
    func loadSelection() -> [BlockedApp] { selection }
    func saveSelection(_ apps: [BlockedApp]) { selection = apps }
    func loadActiveIDs() -> [String] { activeIDs }
    func saveActiveIDs(_ ids: [String]) { activeIDs = ids }
    func loadDeadline() -> Date? { deadline }
    func saveDeadline(_ date: Date?) { deadline = date }
    func loadScheduledStart() -> Date? { scheduledStart }
    func saveScheduledStart(_ date: Date?) { scheduledStart = date }
}

private final class RecordingTerminator: AppProcessTerminating {
    var calls: [Set<String>] = []
    var stillRunning: Set<String> = []
    func terminateApplications(bundleIDs: Set<String>) -> Set<String> {
        calls.append(bundleIDs)
        return stillRunning
    }
}

private final class NoopRegistrar: LoginItemRegistering {
    func registerIfNeeded() throws {}
}
