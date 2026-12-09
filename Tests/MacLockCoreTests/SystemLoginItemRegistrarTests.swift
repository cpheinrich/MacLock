import ServiceManagement
import Testing

@testable import MacLockCore

@Suite("System login item registrar")
struct SystemLoginItemRegistrarTests {
  @Test("A service absent from Background Task Management is registered")
  func notFoundRegisters() {
    #expect(SystemLoginItemRegistrar.registrationAction(for: .notFound) == .register)
  }

  @Test("A known but unregistered service is registered")
  func notRegisteredRegisters() {
    #expect(SystemLoginItemRegistrar.registrationAction(for: .notRegistered) == .register)
  }

  @Test("An enabled service is left alone")
  func enabledSkipsRegistration() {
    #expect(SystemLoginItemRegistrar.registrationAction(for: .enabled) == .skip)
  }

  @Test("A service awaiting approval preserves that warning")
  func requiresApprovalSurfacesWarning() {
    #expect(
      SystemLoginItemRegistrar.registrationAction(for: .requiresApproval)
        == .requiresApproval
    )
  }
    @Test("An enabled guardian is refreshed once when the installed build changes")
    func refreshOnUpgrade() {
        #expect(SystemLoginItemRegistrar.registrationAction(
            for: .enabled, currentBuild: "12"
        ) == .refresh)
        #expect(SystemLoginItemRegistrar.registrationAction(
            for: .enabled, currentBuild: "12", registeredBuild: "11"
        ) == .refresh)
        #expect(SystemLoginItemRegistrar.registrationAction(
            for: .enabled, currentBuild: "12", registeredBuild: "12"
        ) == .skip)
        #expect(SystemLoginItemRegistrar.registrationAction(
            for: .requiresApproval, currentBuild: "12", registeredBuild: "11"
        ) == .requiresApproval)
    }

    @MainActor
    @Test("Refreshing waits for unregistration and only records a successful registration")
    func refreshSequence() async throws {
        var events: [String] = []
        try await SystemLoginItemRegistrar.refreshGuardian(
            unregister: {
                events.append("unregister")
                await Task.yield()
                #expect(events == ["unregister"])
                events.append("old agent stopped")
            },
            register: { events.append("register") },
            recordBuild: { events.append("record build") }
        )
        #expect(events == ["unregister", "old agent stopped", "register", "record build"])

        enum Failure: Error { case register }
        var recorded = false
        await #expect(throws: Failure.register) {
            try await SystemLoginItemRegistrar.refreshGuardian(
                unregister: {},
                register: { throw Failure.register },
                recordBuild: { recorded = true }
            )
        }
        #expect(!recorded)
    }
}
