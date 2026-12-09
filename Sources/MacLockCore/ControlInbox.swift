import Foundation

public struct ControlInbox: Sendable {
    public let root: URL

    public init(root: URL? = nil) {
        if let root {
            self.root = root
        } else {
            self.root = FileManager.default.urls(
                for: .applicationSupportDirectory, in: .userDomainMask
            )[0].appendingPathComponent("MacLock/Control", isDirectory: true)
        }
    }

    public var requests: URL { root.appendingPathComponent("requests", isDirectory: true) }
    public var responses: URL { root.appendingPathComponent("responses", isDirectory: true) }

    public func prepare() throws {
        for directory in [root, requests, responses] {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o700], ofItemAtPath: directory.path
            )
        }
    }

    public func requestURL(for id: UUID) -> URL {
        requests.appendingPathComponent("\(id.uuidString).json")
    }

    public func responseURL(for id: UUID) -> URL {
        responses.appendingPathComponent("\(id.uuidString).json")
    }

    public func submit(_ request: ControlRequest) throws {
        try prepare()
        let data = try JSONEncoder().encode(request)
        try data.write(to: requestURL(for: request.id), options: .atomic)
    }

    public func response(for id: UUID) throws -> ControlResponse? {
        let url = responseURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try JSONDecoder().decode(ControlResponse.self, from: Data(contentsOf: url))
    }

    public func pendingRequestURLs() throws -> [URL] {
        try prepare()
        return try FileManager.default.contentsOfDirectory(
            at: requests, includingPropertiesForKeys: nil
        ).filter { $0.pathExtension == "json" }
    }

    public func removeRequest(_ request: ControlRequest) {
        try? FileManager.default.removeItem(at: requestURL(for: request.id))
    }

    @MainActor
    public func processPending(mac: LockCoordinator, tor: TorLockCoordinator, torEnabled: Bool = true) {
        guard let urls = try? pendingRequestURLs() else { return }
        for url in urls {
            guard
                let request = try? JSONDecoder().decode(
                    ControlRequest.self, from: Data(contentsOf: url)
                )
            else {
                try? FileManager.default.removeItem(at: url)
                continue
            }
            // A repeated request id receives its original answer, never a second mutation.
            if FileManager.default.fileExists(atPath: responseURL(for: request.id).path) {
                try? FileManager.default.removeItem(at: url)
                continue
            }
            let response = ControlRequestHandler.handle(
                request, mac: mac, tor: tor, torEnabled: torEnabled
            )
            if let data = try? JSONEncoder().encode(response) {
                try? data.write(to: responseURL(for: request.id), options: .atomic)
            }
            try? FileManager.default.removeItem(at: url)
        }
    }
}
