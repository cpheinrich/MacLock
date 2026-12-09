import AppKit
import Foundation

public protocol TorAccessBlocking: AnyObject {
    func begin()
    func enforce()
    func end()
}

public protocol TorProcessTerminating: AnyObject {
    func terminateTorProcesses()
}

public final class SystemTorAccessBlocker: TorAccessBlocking {
    private static let braveTorDisabledKey = "TorDisabled"
    private static let backupCapturedKey = "torLock.braveBackupCaptured"
    private static let backupHadValueKey = "torLock.braveBackupHadValue"
    private static let backupValueKey = "torLock.braveBackupValue"

    private let braveDefaults: UserDefaults
    private let backupDefaults: UserDefaults
    private let processTerminator: TorProcessTerminating

    public init(
        braveDefaults: UserDefaults? = UserDefaults(suiteName: "com.brave.Browser"),
        backupDefaults: UserDefaults = .standard,
        processTerminator: TorProcessTerminating = SystemTorProcessTerminator()
    ) {
        self.braveDefaults = braveDefaults ?? .standard
        self.backupDefaults = backupDefaults
        self.processTerminator = processTerminator
    }

    public func begin() {
        captureBravePreferenceIfNeeded()
        enforce()
    }

    public func enforce() {
        braveDefaults.set(true, forKey: Self.braveTorDisabledKey)
        braveDefaults.synchronize()

        processTerminator.terminateTorProcesses()
    }

    public func end() {
        guard backupDefaults.bool(forKey: Self.backupCapturedKey) else { return }

        if backupDefaults.bool(forKey: Self.backupHadValueKey) {
            braveDefaults.set(
                backupDefaults.bool(forKey: Self.backupValueKey),
                forKey: Self.braveTorDisabledKey
            )
        } else {
            braveDefaults.removeObject(forKey: Self.braveTorDisabledKey)
        }
        braveDefaults.synchronize()

        backupDefaults.removeObject(forKey: Self.backupCapturedKey)
        backupDefaults.removeObject(forKey: Self.backupHadValueKey)
        backupDefaults.removeObject(forKey: Self.backupValueKey)
    }

    private func captureBravePreferenceIfNeeded() {
        guard !backupDefaults.bool(forKey: Self.backupCapturedKey) else { return }

        let existingValue = braveDefaults.object(forKey: Self.braveTorDisabledKey) as? NSNumber
        backupDefaults.set(existingValue != nil, forKey: Self.backupHadValueKey)
        if let existingValue {
            backupDefaults.set(existingValue.boolValue, forKey: Self.backupValueKey)
        }
        backupDefaults.set(true, forKey: Self.backupCapturedKey)
    }
}

public final class SystemTorProcessTerminator: TorProcessTerminating {
    static let braveTorCommandPattern =
        "cldoidikboihgcjfkhdeidbpclkineef/.*/tor-[^/ ]+-darwin-brave-[^/ ]+"

    private let workspace: NSWorkspace

    public init(workspace: NSWorkspace = .shared) {
        self.workspace = workspace
    }

    public func terminateTorProcesses() {
        for application in workspace.runningApplications where isTorBrowser(application) {
            application.forceTerminate()
        }

        terminateProcesses(named: "tor")
        terminateProcesses(named: "arti")
        terminateProcesses(matchingCommandLine: Self.braveTorCommandPattern)
    }

    private func isTorBrowser(_ application: NSRunningApplication) -> Bool {
        let bundleIdentifier = application.bundleIdentifier?.lowercased() ?? ""
        let name = application.localizedName?.lowercased() ?? ""
        return bundleIdentifier.contains("torproject.torbrowser") || name == "tor browser"
    }

    private func terminateProcesses(named name: String) {
        run("/usr/bin/killall", arguments: [name])
    }

    private func terminateProcesses(matchingCommandLine pattern: String) {
        run("/usr/bin/pkill", arguments: ["-f", pattern])
    }

    private func run(_ executable: String, arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            // Enforcement is best-effort and the next pass retries a failed system command.
        }
    }
}
