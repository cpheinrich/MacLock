import Foundation

public struct FeatureConfiguration: Decodable, Sendable {
    public let torBlocking: Bool

    public init(torBlocking: Bool = false) {
        self.torBlocking = torBlocking
    }

    public static var current: Self {
        #if PRIVATE_BUILD
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/maclock/features.json")
        return loadPersonal(from: url)
        #else
        return Self()
        #endif
    }

    static func loadPersonal(from url: URL) -> Self {
        guard let data = try? Data(contentsOf: url),
              let configuration = try? JSONDecoder().decode(Self.self, from: data)
        else { return Self() }
        return configuration
    }
}
