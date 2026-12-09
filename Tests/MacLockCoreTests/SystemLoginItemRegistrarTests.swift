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
}
