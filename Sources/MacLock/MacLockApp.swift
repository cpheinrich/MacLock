import AppKit
import MacLockCore
import SwiftUI

@main
struct MacLockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        guard
            let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
            let icon = NSImage(contentsOf: iconURL)
        else { return }

        NSApplication.shared.applicationIconImage = icon
    }

    var body: some Scene {
        WindowGroup {
            ContentView(
                coordinator: appDelegate.coordinator,
                appBlockCoordinator: appDelegate.appBlockCoordinator,
                torCoordinator: appDelegate.torCoordinator,
                features: appDelegate.features,
                deviceStore: appDelegate.deviceStore,
                scheduleStore: appDelegate.scheduleStore
            )
            .safeAreaInset(edge: .top) {
                if let warning = appDelegate.guardianWarning {
                    Label(warning, systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.regularMaterial)
                }
            }
        }
        .windowResizability(.contentSize)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    @Published private(set) var guardianWarning: String?
    let features = FeatureConfiguration.current
    let coordinator = LockCoordinator()
    let appBlockCoordinator = AppBlockCoordinator()
    let torCoordinator = TorLockCoordinator()
    let deviceStore = RemoteDeviceStore()
    let scheduleStore = RemoteScheduleStore()
    private let inbox = ControlInbox()
    private var inboxTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        coordinator.restore()
        #if !APP_STORE
        appBlockCoordinator.restore()
        #endif
        if features.torBlocking {
            torCoordinator.restore()
        } else {
            #if !APP_STORE
            TorFeatureMigration.disable()
            #endif
        }
        Task {
            do {
                try await SystemLoginItemRegistrar().prepareOnLaunch()
                guardianWarning = nil
            } catch {
                guardianWarning = "MacLock could not prepare its background helper. Keep MacLock open during a timer. \(error.localizedDescription)"
            }
        }
        inbox.processPending(mac: coordinator, tor: torCoordinator, torEnabled: features.torBlocking)
        inboxTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.inbox.processPending(
                    mac: self.coordinator, tor: self.torCoordinator,
                    torEnabled: self.features.torBlocking
                )
            }
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        .terminateNow
    }
}
