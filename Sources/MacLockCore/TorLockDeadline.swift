import Foundation

public struct TorLockDeadline: Equatable, Sendable {
    public static let minimumDuration: TimeInterval = 60
    public static let maximumDuration: TimeInterval = 999 * 24 * 60 * 60

    public let date: Date

    public init(startingAt startDate: Date, duration: TimeInterval) throws {
        guard duration >= Self.minimumDuration else {
            throw TorLockDeadlineError.durationTooShort
        }
        guard duration <= Self.maximumDuration else {
            throw TorLockDeadlineError.durationTooLong
        }
        date = startDate.addingTimeInterval(duration)
    }

    public init?(persistedDate: Date, now: Date) {
        guard persistedDate > now else { return nil }
        date = persistedDate
    }

    public func remaining(at date: Date) -> TimeInterval {
        max(0, self.date.timeIntervalSince(date))
    }
}

public enum TorLockDeadlineError: LocalizedError, Equatable {
    case durationTooShort
    case durationTooLong
    case deadlinePassed
    case alreadyCommitted

    public var errorDescription: String? {
        switch self {
        case .durationTooShort:
            "Choose at least one minute."
        case .durationTooLong:
            "Choose no more than 999 days."
        case .deadlinePassed:
            "The confirmed Tor lock time has already passed. Choose a duration again."
        case .alreadyCommitted:
            "An active Tor block cannot be changed or shortened."
        }
    }
}
