import Foundation
import Testing
@testable import MacLockCore

@Suite("ActiveLockState")
struct ActiveLockStateTests {
    @Test("Either future deadline keeps enforcement active")
    func futureDeadlinesAreActive() throws {
        let defaults = try temporaryDefaults()
        let now = Date(timeIntervalSince1970: 1_700_000_000)

        defaults.set(now.addingTimeInterval(60), forKey: ActiveLockState.macDeadlineKey)
        #expect(ActiveLockState.hasActiveLock(defaults: defaults, now: now))

        defaults.removeObject(forKey: ActiveLockState.macDeadlineKey)
        defaults.set(now.addingTimeInterval(60), forKey: ActiveLockState.torDeadlineKey)
        #expect(ActiveLockState.hasActiveLock(defaults: defaults, now: now))
        #expect(!ActiveLockState.hasActiveLock(defaults: defaults, now: now, torEnabled: false))
    }

    @Test("Missing and expired deadlines are inactive")
    func expiredDeadlinesAreInactive() throws {
        let defaults = try temporaryDefaults()
        let now = Date(timeIntervalSince1970: 1_700_000_000)

        #expect(!ActiveLockState.hasActiveLock(defaults: defaults, now: now))
        defaults.set(now, forKey: ActiveLockState.macDeadlineKey)
        defaults.set(now.addingTimeInterval(-1), forKey: ActiveLockState.torDeadlineKey)
        #expect(!ActiveLockState.hasActiveLock(defaults: defaults, now: now))
    }

    @Test("An app-block deadline keeps the direct-download guardian active")
    func appBlockDeadlineIsActive() throws {
        let defaults = try temporaryDefaults()
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        defaults.set(now.addingTimeInterval(60), forKey: ActiveLockState.appDeadlineKey)
        #if APP_STORE
        #expect(!ActiveLockState.hasActiveLock(defaults: defaults, now: now, torEnabled: false))
        #else
        #expect(ActiveLockState.hasActiveLock(defaults: defaults, now: now, torEnabled: false))
        #endif
        defaults.set(now, forKey: ActiveLockState.appDeadlineKey)
        #expect(!ActiveLockState.hasActiveLock(defaults: defaults, now: now, torEnabled: false))
    }

    @Test("A scheduled Mac lock persists both times and keeps the guardian active")
    func scheduledMacLockPersistence() throws {
        let defaults = try temporaryDefaults()
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let start = now.addingTimeInterval(45 * 60)
        let end = start.addingTimeInterval(15 * 60)
        let store = UserDefaultsLockStateStore(defaults: defaults)
        store.saveScheduledStart(start)
        store.saveDeadline(end)

        let relaunchedStore = UserDefaultsLockStateStore(defaults: defaults)
        #expect(relaunchedStore.loadScheduledStart() == start)
        #expect(relaunchedStore.loadDeadline() == end)
        #expect(ActiveLockState.hasActiveLock(defaults: defaults, now: now))

        relaunchedStore.saveDeadline(nil)
        relaunchedStore.saveScheduledStart(nil)
        #expect(!ActiveLockState.hasActiveLock(defaults: defaults, now: now))
    }

    @Test("Guardian relaunches only for an active lock in an active session")
    func guardianRelaunchPolicy() {
        #expect(GuardianPolicy.shouldRelaunch(sessionIsActive: true, appIsRunning: false, hasActiveLock: true))
        #expect(!GuardianPolicy.shouldRelaunch(sessionIsActive: false, appIsRunning: false, hasActiveLock: true))
        #expect(!GuardianPolicy.shouldRelaunch(sessionIsActive: true, appIsRunning: true, hasActiveLock: true))
        #expect(!GuardianPolicy.shouldRelaunch(sessionIsActive: true, appIsRunning: false, hasActiveLock: false))
    }

    @Test("Guardian resolves its containing application bundle")
    func guardianAppBundleURL() {
        let executable = URL(fileURLWithPath:
            "/Applications/MacLock.app/Contents/Library/Helpers/MacLockGuardian")
        #expect(GuardianPolicy.appBundleURL(forGuardianExecutable: executable).path ==
            "/Applications/MacLock.app")
    }

    @Test("Guardian resolves an absolute existing executable path")
    func guardianExecutableURL() throws {
        let executableURL = try #require(GuardianExecutable.currentURL())

        #expect(executableURL.path.hasPrefix("/"))
        #expect(FileManager.default.fileExists(atPath: executableURL.path))
    }

    @Test("Guardian canonicalizes a relative symlink before resolving its app bundle")
    func guardianCanonicalizesRelativeSymlink() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let executableURL = root
            .appendingPathComponent("MacLock.app", isDirectory: true)
            .appendingPathComponent("Contents", isDirectory: true)
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Helpers", isDirectory: true)
            .appendingPathComponent("MacLockGuardian")
        try FileManager.default.createDirectory(
            at: executableURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        #expect(FileManager.default.createFile(atPath: executableURL.path, contents: Data()))

        let linkURL = root.appendingPathComponent("guardian-link")
        try FileManager.default.createSymbolicLink(at: linkURL, withDestinationURL: executableURL)

        let canonicalURL = GuardianExecutable.currentURL(
            reportedPath: "guardian-link",
            relativeTo: root
        )

        #expect(canonicalURL == executableURL.resolvingSymlinksInPath())
        #expect(
            GuardianPolicy.appBundleURL(forGuardianExecutable: try #require(canonicalURL))
                == root.appendingPathComponent("MacLock.app", isDirectory: true)
        )
    }

    private func temporaryDefaults() throws -> UserDefaults {
        let name = "MacLockTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return defaults
    }
}
