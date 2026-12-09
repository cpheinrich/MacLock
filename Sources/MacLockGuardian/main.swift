import AppKit
import Foundation
import MacLockCore

@MainActor
final class Guardian {
    private let defaults: UserDefaults
    private let workspace: NSWorkspace
    private let appURL: URL
    private var launchInFlight = false
    private var sessionIsActive = true
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []

    init?(workspace: NSWorkspace = .shared) {
        guard let defaults = UserDefaults(suiteName: ActiveLockState.appBundleIdentifier) else {
            return nil
        }

        guard let executableURL = GuardianExecutable.currentURL() else { return nil }

        self.defaults = defaults
        self.workspace = workspace
        appURL = GuardianPolicy.appBundleURL(
            forGuardianExecutable: executableURL
        )
    }

    func run() {
        let center = workspace.notificationCenter
        observers.append(center.addObserver(
            forName: NSWorkspace.willPowerOffNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.sessionIsActive = false }
        })
        observers.append(center.addObserver(
            forName: NSWorkspace.sessionDidResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.sessionIsActive = false }
        })
        observers.append(center.addObserver(
            forName: NSWorkspace.sessionDidBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.sessionIsActive = true
                self?.relaunchIfNeeded()
            }
        })

        relaunchIfNeeded()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.relaunchIfNeeded() }
        }
        RunLoop.main.run()
    }

    private func relaunchIfNeeded(now: Date = Date()) {
        guard !launchInFlight else { return }
        let appIsRunning = !NSRunningApplication.runningApplications(
            withBundleIdentifier: ActiveLockState.appBundleIdentifier
        ).isEmpty
        guard GuardianPolicy.shouldRelaunch(
            sessionIsActive: sessionIsActive,
            appIsRunning: appIsRunning,
            hasActiveLock: ActiveLockState.hasActiveLock(
                defaults: defaults, now: now,
                torEnabled: FeatureConfiguration.current.torBlocking
            )
        ) else { return }

        launchInFlight = true
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        Task { [weak self, workspace, appURL] in
            defer { self?.launchInFlight = false }
            _ = try? await workspace.openApplication(at: appURL, configuration: configuration)
        }
    }
}

Guardian()?.run()
