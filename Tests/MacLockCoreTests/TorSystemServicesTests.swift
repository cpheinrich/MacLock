import Foundation
import Testing
@testable import MacLockCore

@Suite("SystemTorAccessBlocker")
struct TorSystemServicesTests {
    @Test("Public upgrade restores Brave and retires an old Tor deadline")
    func publishedUpgrade() {
        let braveSuite = "MacLockTests.Brave.\(UUID().uuidString)"
        let backupSuite = "MacLockTests.Backup.\(UUID().uuidString)"
        let braveDefaults = UserDefaults(suiteName: braveSuite)!
        let backupDefaults = UserDefaults(suiteName: backupSuite)!
        defer {
            braveDefaults.removePersistentDomain(forName: braveSuite)
            backupDefaults.removePersistentDomain(forName: backupSuite)
        }
        braveDefaults.set(false, forKey: "TorDisabled")
        let blocker = SystemTorAccessBlocker(
            braveDefaults: braveDefaults,
            backupDefaults: backupDefaults,
            processTerminator: FakeTorProcessTerminator()
        )
        let store = UserDefaultsLockStateStore(
            defaults: backupDefaults, key: ActiveLockState.torDeadlineKey
        )
        store.saveDeadline(Date().addingTimeInterval(3_600))
        blocker.begin()
        #expect(braveDefaults.bool(forKey: "TorDisabled"))

        TorFeatureMigration.disable(blocker: blocker, store: store)
        #expect(braveDefaults.object(forKey: "TorDisabled") as? Bool == false)
        #expect(store.loadDeadline() == nil)
        TorFeatureMigration.disable(blocker: blocker, store: store)
        #expect(braveDefaults.object(forKey: "TorDisabled") as? Bool == false)
    }

    @Test("A Tor block restores an absent Brave preference")
    func restoresAbsentPreference() {
        let braveSuite = "MacLockTests.Brave.\(UUID().uuidString)"
        let backupSuite = "MacLockTests.Backup.\(UUID().uuidString)"
        let braveDefaults = UserDefaults(suiteName: braveSuite)!
        let backupDefaults = UserDefaults(suiteName: backupSuite)!
        let processTerminator = FakeTorProcessTerminator()
        defer {
            braveDefaults.removePersistentDomain(forName: braveSuite)
            backupDefaults.removePersistentDomain(forName: backupSuite)
        }
        let blocker = SystemTorAccessBlocker(
            braveDefaults: braveDefaults,
            backupDefaults: backupDefaults,
            processTerminator: processTerminator
        )

        blocker.begin()
        #expect(braveDefaults.bool(forKey: "TorDisabled"))
        #expect(processTerminator.terminationCount == 1)

        blocker.end()
        #expect(braveDefaults.object(forKey: "TorDisabled") == nil)
    }

    @Test("A Tor block restores an existing Brave preference")
    func restoresExistingPreference() {
        let braveSuite = "MacLockTests.Brave.\(UUID().uuidString)"
        let backupSuite = "MacLockTests.Backup.\(UUID().uuidString)"
        let braveDefaults = UserDefaults(suiteName: braveSuite)!
        let backupDefaults = UserDefaults(suiteName: backupSuite)!
        let processTerminator = FakeTorProcessTerminator()
        defer {
            braveDefaults.removePersistentDomain(forName: braveSuite)
            backupDefaults.removePersistentDomain(forName: backupSuite)
        }
        braveDefaults.set(false, forKey: "TorDisabled")
        let blocker = SystemTorAccessBlocker(
            braveDefaults: braveDefaults,
            backupDefaults: backupDefaults,
            processTerminator: processTerminator
        )

        blocker.begin()
        blocker.end()

        #expect(braveDefaults.object(forKey: "TorDisabled") as? Bool == false)
        #expect(processTerminator.terminationCount == 1)
    }

    @Test("Brave's versioned Tor component has an explicit process pattern")
    func recognizesBraveTorComponent() {
        #expect(SystemTorProcessTerminator.braveTorCommandPattern.contains("cldoidikboihgcjfkhdeidbpclkineef"))
        #expect(SystemTorProcessTerminator.braveTorCommandPattern.contains("darwin-brave"))
    }
}

private final class FakeTorProcessTerminator: TorProcessTerminating {
    var terminationCount = 0

    func terminateTorProcesses() {
        terminationCount += 1
    }
}
