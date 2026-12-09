import Combine
import Foundation

public struct RemoteDevice: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var host: String
    public var username: String

    public init(id: UUID = UUID(), name: String, host: String, username: String) throws {
        let cleanedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedName.isEmpty, cleanedName.count <= 60 else {
            throw RemoteDeviceError.invalidName
        }
        let allowed = CharacterSet(
            charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        guard !cleanedHost.isEmpty, cleanedHost.first != "-",
            cleanedHost.unicodeScalars.allSatisfy(allowed.contains)
        else {
            throw RemoteDeviceError.invalidHost
        }
        guard !cleanedUsername.isEmpty, cleanedUsername.first != "-",
            cleanedUsername.unicodeScalars.allSatisfy(allowed.contains)
        else {
            throw RemoteDeviceError.invalidUsername
        }
        self.id = id
        self.name = cleanedName
        self.host = cleanedHost
        self.username = cleanedUsername
    }
}

public enum RemoteDeviceError: LocalizedError {
    case invalidName
    case invalidHost
    case invalidUsername

    public var errorDescription: String? {
        switch self {
        case .invalidName: "Enter a device name (up to 60 characters)."
        case .invalidHost: "Enter a Tailscale host name or IP address."
        case .invalidUsername: "Enter the macOS account name used by SSH."
        }
    }
}

@MainActor
public final class RemoteDeviceStore: ObservableObject {
    @Published public private(set) var devices: [RemoteDevice]
    private let defaults: UserDefaults
    private let key: String

    public init(defaults: UserDefaults = .standard, key: String = "remoteLockDevices") {
        self.defaults = defaults
        self.key = key
        if let data = defaults.data(forKey: key),
            let saved = try? JSONDecoder().decode([RemoteDevice].self, from: data)
        {
            devices = saved
        } else {
            devices = []
        }
    }

    public func upsert(_ device: RemoteDevice) {
        if let index = devices.firstIndex(where: { $0.id == device.id }) {
            devices[index] = device
        } else {
            devices.append(device)
        }
        save()
    }

    public func remove(_ id: UUID) {
        devices.removeAll { $0.id == id }
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(devices) else { return }
        defaults.set(data, forKey: key)
    }
}
