import Foundation
import Darwin

public enum ActiveLockState {
    public static let appBundleIdentifier = "com.cpheinrich.MacLock"
    public static let macDeadlineKey = "activeLockDeadline"
    public static let torDeadlineKey = "activeTorLockDeadline"
    public static let appDeadlineKey = "activeAppBlockDeadline"

    public static func hasActiveLock(
        defaults: UserDefaults, now: Date = Date(), torEnabled: Bool = true
    ) -> Bool {
        #if APP_STORE
        let keys = torEnabled ? [macDeadlineKey, torDeadlineKey] : [macDeadlineKey]
        #else
        let keys = torEnabled
            ? [macDeadlineKey, torDeadlineKey, appDeadlineKey]
            : [macDeadlineKey, appDeadlineKey]
        #endif
        return keys
            .compactMap { defaults.object(forKey: $0) as? Date }
            .contains { $0 > now }
    }
}

public enum GuardianPolicy {
    public static func appBundleURL(forGuardianExecutable executableURL: URL) -> URL {
        executableURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    public static func shouldRelaunch(
        sessionIsActive: Bool,
        appIsRunning: Bool,
        hasActiveLock: Bool
    ) -> Bool {
        sessionIsActive && !appIsRunning && hasActiveLock
    }
}

public enum GuardianExecutable {
    package static func currentURL(
        reportedPath: String? = executablePathReportedByDyld(),
        relativeTo directoryURL: URL = URL(
            fileURLWithPath: FileManager.default.currentDirectoryPath
        )
    ) -> URL? {
        guard let reportedPath else { return nil }
        return URL(fileURLWithPath: reportedPath, relativeTo: directoryURL)
            .standardizedFileURL
            .resolvingSymlinksInPath()
    }

    package static func executablePathReportedByDyld() -> String? {
        var size: UInt32 = 0
        guard _NSGetExecutablePath(nil, &size) == -1, size > 0 else { return nil }

        var path = [CChar](repeating: 0, count: Int(size))
        let result = path.withUnsafeMutableBufferPointer { buffer in
            _NSGetExecutablePath(buffer.baseAddress, &size)
        }
        guard result == 0 else { return nil }

        let bytes = path.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }
}
