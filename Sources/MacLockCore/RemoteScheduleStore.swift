import Combine
import Foundation

public struct RemoteSchedule: Codable, Identifiable, Equatable, Sendable {
    public let deviceID: UUID
    public var start: Date
    public var end: Date
    public var id: UUID { deviceID }

    public init(deviceID: UUID, start: Date, end: Date) {
        self.deviceID = deviceID
        self.start = start
        self.end = end
    }
}

@MainActor
public final class RemoteScheduleStore: ObservableObject {
    @Published public private(set) var schedules: [RemoteSchedule]
    private let defaults: UserDefaults
    private let key: String

    public init(defaults: UserDefaults = .standard, key: String = "remoteLockSchedules") {
        self.defaults = defaults
        self.key = key
        if let data = defaults.data(forKey: key),
            let saved = try? JSONDecoder().decode([RemoteSchedule].self, from: data)
        {
            schedules = saved
        } else {
            schedules = []
        }
    }

    public func active(now: Date = Date()) -> [RemoteSchedule] {
        schedules.filter { $0.end > now }
    }

    public func schedule(for deviceID: UUID) -> RemoteSchedule? {
        schedules.first { $0.deviceID == deviceID }
    }

    public func upsert(_ schedule: RemoteSchedule) {
        if let index = schedules.firstIndex(where: { $0.deviceID == schedule.deviceID }) {
            schedules[index] = schedule
        } else {
            schedules.append(schedule)
        }
        save()
    }

    public func remove(_ deviceID: UUID) {
        schedules.removeAll { $0.deviceID == deviceID }
        save()
    }

    public func reconcile(_ response: ControlResponse, for deviceID: UUID) {
        if let start = response.macStart, let end = response.macEnd, end > Date() {
            upsert(RemoteSchedule(deviceID: deviceID, start: start, end: end))
        } else {
            remove(deviceID)
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(schedules) else { return }
        defaults.set(data, forKey: key)
    }
}
