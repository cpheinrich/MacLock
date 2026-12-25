import Foundation

public struct LockDeadline: Equatable, Sendable {
    public static let minimumDuration: TimeInterval = 60
    public static let maximumDays = 30
    public static let maximumDuration = TimeInterval(maximumDays * 86_400)

    public let date: Date

    public init(startingAt startDate: Date, duration: TimeInterval) throws {
        guard duration >= Self.minimumDuration else {
            throw LockDeadlineError.durationTooShort
        }
        guard duration <= Self.maximumDuration else {
            throw LockDeadlineError.durationTooLong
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

public enum LockDeadlineError: LocalizedError, Equatable {
    case durationTooShort
    case durationTooLong
    case deadlinePassed

    public var errorDescription: String? {
        switch self {
        case .durationTooShort:
            "Choose at least one minute."
        case .durationTooLong:
            "Choose no more than \(LockDeadline.maximumDays) days."
        case .deadlinePassed:
            "The confirmed lock time has already passed. Choose a duration again."
        }
    }
}
