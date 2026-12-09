@preconcurrency import ApplicationServices
import Foundation
import IOKit.pwr_mgt
import ServiceManagement

public protocol ScreenLocking: AnyObject {
    var hasAccessibilityPermission: Bool { get }
    @discardableResult func requestAccessibilityPermission() -> Bool
    func lockScreen() throws
}

public protocol SleepPreventing: AnyObject {
    func begin() throws
    func end()
}

public protocol LoginItemRegistering: AnyObject {
    @MainActor func registerIfNeeded() throws
}

enum LoginItemRegistrationAction: Equatable {
    case skip
    case refresh
    case register
    case requiresApproval
}

public enum SystemServiceError: LocalizedError {
    case accessibilityPermissionRequired
    case unableToCreateKeyboardEvent
    case unableToPreventSleep(IOReturn)
    case loginItemRequiresApproval
    case guardianUpdating

    public var errorDescription: String? {
        switch self {
        case .accessibilityPermissionRequired:
            "MacLock needs Accessibility permission to invoke the macOS Lock Screen command."
        case .unableToCreateKeyboardEvent:
            "MacLock could not create the keyboard event needed to lock the screen."
        case let .unableToPreventSleep(code):
            "MacLock could not keep the Mac awake (IOKit error \(code))."
        case .loginItemRequiresApproval:
            "Approve MacLock under System Settings → General → Login Items, then try again."
        case .guardianUpdating:
            "MacLock is updating its background helper. Try again in a moment."
        }
    }
}

public final class SystemScreenLocker: ScreenLocking {
    public init() {}

    public var hasAccessibilityPermission: Bool {
        AXIsProcessTrusted()
    }

    @discardableResult
    public func requestAccessibilityPermission() -> Bool {
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary)
    }

    public func lockScreen() throws {
        guard hasAccessibilityPermission else {
            throw SystemServiceError.accessibilityPermissionRequired
        }

        guard
            let keyDown = CGEvent(keyboardEventSource: nil, virtualKey: 12, keyDown: true),
            let keyUp = CGEvent(keyboardEventSource: nil, virtualKey: 12, keyDown: false)
        else {
            throw SystemServiceError.unableToCreateKeyboardEvent
        }

        let flags: CGEventFlags = [.maskCommand, .maskControl]
        keyDown.flags = flags
        keyUp.flags = flags
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }
}

public final class SystemSleepPreventer: SleepPreventing {
    private var assertionID: IOPMAssertionID?

    public init() {}

    deinit {
        end()
    }

    public func begin() throws {
        guard assertionID == nil else { return }

        var newAssertionID: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "MacLock timer is active" as CFString,
            &newAssertionID
        )
        guard result == kIOReturnSuccess else {
            throw SystemServiceError.unableToPreventSleep(result)
        }
        assertionID = newAssertionID
    }

    public func end() {
        guard let assertionID else { return }
        IOPMAssertionRelease(assertionID)
        self.assertionID = nil
    }
}

public final class SystemLoginItemRegistrar: LoginItemRegistering {
    public static let guardianPlistName = "com.cpheinrich.MacLock.Guardian.plist"

    private static let buildKey = "guardianRegisteredBuild"
    @MainActor private static var refreshing = false

    public init() {}

    @MainActor
    public func registerIfNeeded() throws {
        guard !Self.refreshing else { throw SystemServiceError.guardianUpdating }
        let service = SMAppService.agent(plistName: Self.guardianPlistName)
        switch Self.registrationAction(for: service.status) {
        case .skip, .refresh:
            return
        case .register:
            try service.register()
            if let build { UserDefaults.standard.set(build, forKey: Self.buildKey) }
        case .requiresApproval:
            throw SystemServiceError.loginItemRequiresApproval
        }
    }

    @MainActor
    public func prepareOnLaunch() async throws {
        let service = SMAppService.agent(plistName: Self.guardianPlistName)
        let defaults = UserDefaults.standard
        guard let build, Self.registrationAction(
            for: service.status, currentBuild: build, registeredBuild: defaults.string(forKey: Self.buildKey)
        ) == .refresh else {
            try registerIfNeeded()
            return
        }
        guard !Self.refreshing else { throw SystemServiceError.guardianUpdating }

        Self.refreshing = true
        defer { Self.refreshing = false }
        // Wait for ServiceManagement to reap the old launch agent before registering it again.
        try await Self.refreshGuardian(
            unregister: { try await service.unregister() },
            register: { try service.register() },
            recordBuild: { defaults.set(build, forKey: Self.buildKey) }
        )
    }

    @MainActor
    static func refreshGuardian(
        unregister: @MainActor () async throws -> Void,
        register: @MainActor () throws -> Void,
        recordBuild: @MainActor () -> Void
    ) async throws {
        try await unregister()
        try register()
        recordBuild()
    }

    private var build: String? {
        #if APP_STORE
        nil
        #else
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        #endif
    }

    static func registrationAction(
        for status: SMAppService.Status,
        currentBuild: String? = nil,
        registeredBuild: String? = nil
    ) -> LoginItemRegistrationAction {
        switch status {
        case .enabled:
            currentBuild != nil && currentBuild != registeredBuild ? .refresh : .skip
        case .notRegistered, .notFound:
            .register
        case .requiresApproval:
            .requiresApproval
        @unknown default:
            .requiresApproval
        }
    }
}
