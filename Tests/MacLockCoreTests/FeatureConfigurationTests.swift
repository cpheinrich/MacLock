import Foundation
import Testing

@testable import MacLockCore

@Suite("Feature configuration")
struct FeatureConfigurationTests {
    @Test("Published builds disable optional Tor blocking")
    func publishedDefault() {
        #if !PRIVATE_BUILD
        #expect(!FeatureConfiguration.current.torBlocking)
        #endif
    }

    @Test("Personal feature file enables Tor only when present and valid")
    func loadsPersonalConfig() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("maclock-features-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(!FeatureConfiguration.loadPersonal(from: url).torBlocking)
        try Data(#"{"torBlocking":true}"#.utf8).write(to: url)
        let config = FeatureConfiguration.loadPersonal(from: url)
        #expect(config.torBlocking)
        try Data(#"{"torBlocking":"invalid"}"#.utf8).write(to: url)
        #expect(!FeatureConfiguration.loadPersonal(from: url).torBlocking)
    }
}
