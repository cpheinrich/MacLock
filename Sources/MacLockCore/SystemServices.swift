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
    func registerIfNeeded() throws
}

enum LoginItemRegistrationAction: Equatable {
    case skip
    case register
    case requiresApproval
}

public enum SystemServiceError: LocalizedError {
    case accessibilityPermissionRequired
    case unableToCreateKeyboardEvent
    case unableToPreventSleep(IOReturn)
    case loginItemRequiresApproval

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

    public init() {}

    public func registerIfNeeded() throws {
        try register(SMAppService.agent(plistName: Self.guardianPlistName))
    }

    static func registrationAction(for status: SMAppService.Status) -> LoginItemRegistrationAction {
        switch status {
        case .enabled:
            .skip
        case .notRegistered, .notFound:
            .register
        case .requiresApproval:
            .requiresApproval
        @unknown default:
            .requiresApproval
        }
    }

    private func register(_ service: SMAppService) throws {
        switch Self.registrationAction(for: service.status) {
        case .skip:
            return
        case .register:
            // A bundled service that Background Task Management has never recorded is reported
            // as notFound. Registration creates that record and makes its status meaningful.
            try service.register()
        case .requiresApproval:
            throw SystemServiceError.loginItemRequiresApproval
        }
    }
}
