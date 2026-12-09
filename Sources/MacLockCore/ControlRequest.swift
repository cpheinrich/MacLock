import Foundation

public enum ControlOperation: String, Codable, Sendable {
    case lockMac
    case scheduleMac
    case cancelMacSchedule
    case blockTor
    case status
}

public struct ControlRequest: Codable, Sendable {
    public let id: UUID
    public let operation: ControlOperation
    public let issuedAt: Date?
    public let selectedAt: Date?
    public let startAt: Date?
    public let endAt: Date?

    public init(
        id: UUID = UUID(),
        operation: ControlOperation,
        issuedAt: Date? = nil,
        selectedAt: Date? = nil,
        startAt: Date? = nil,
        endAt: Date? = nil
    ) {
        self.id = id
        self.operation = operation
        self.issuedAt = issuedAt
        self.selectedAt = selectedAt
        self.startAt = startAt
        self.endAt = endAt
    }
}

public struct ControlResponse: Codable, Sendable {
    public let id: UUID
    public let accepted: Bool
    public let message: String
    public let macStart: Date?
    public let macEnd: Date?
    public let torEnd: Date?

    public init(
        id: UUID,
        accepted: Bool,
        message: String,
        macStart: Date?,
        macEnd: Date?,
        torEnd: Date?
    ) {
        self.id = id
        self.accepted = accepted
        self.message = message
        self.macStart = macStart
        self.macEnd = macEnd
        self.torEnd = torEnd
    }
}

public enum ControlRequestError: LocalizedError {
    case missingTime
    case staleRequest
    case featureUnavailable

    public var errorDescription: String? {
        switch self {
        case .missingTime: "The lock request is missing a required time."
        case .staleRequest: "The lock request is too old. Try again."
        case .featureUnavailable: "Tor blocking is unavailable in this installation."
        }
    }
}

@MainActor
public enum ControlRequestHandler {
    public static func handle(
        _ request: ControlRequest,
        mac: LockCoordinator,
        tor: TorLockCoordinator,
        torEnabled: Bool = true,
        now: Date = Date()
    ) -> ControlResponse {
        do {
            var alreadySatisfied = false
            if request.operation != .status {
                guard let issuedAt = request.issuedAt ?? request.selectedAt,
                    issuedAt <= now.addingTimeInterval(60),
                    issuedAt >= now.addingTimeInterval(-120)
                else { throw ControlRequestError.staleRequest }
            }
            switch request.operation {
            case .lockMac:
                guard let selectedAt = request.selectedAt, let endAt = request.endAt else {
                    throw ControlRequestError.missingTime
                }
                if mac.isActive && !mac.isPending && (mac.deadline ?? .distantPast) >= endAt {
                    alreadySatisfied = true
                } else {
                    try mac.start(until: endAt, selectedAt: selectedAt, now: now)
                }
            case .scheduleMac:
                guard let selectedAt = request.selectedAt,
                    let startAt = request.startAt,
                    let endAt = request.endAt
                else { throw ControlRequestError.missingTime }
                try mac.schedule(
                    startAt: startAt,
                    duration: endAt.timeIntervalSince(startAt),
                    selectedAt: selectedAt,
                    now: now
                )
            case .cancelMacSchedule:
                try mac.cancelSchedule(now: now)
            case .blockTor:
                guard torEnabled else { throw ControlRequestError.featureUnavailable }
                guard let selectedAt = request.selectedAt, let endAt = request.endAt else {
                    throw ControlRequestError.missingTime
                }
                if tor.isActive && (tor.deadline ?? .distantPast) >= endAt {
                    alreadySatisfied = true
                } else {
                    try tor.start(until: endAt, selectedAt: selectedAt, now: now)
                }
            case .status:
                break
            }
            let warning = [mac.errorMessage, tor.errorMessage].compactMap { $0 }.joined(separator: " ")
            return ControlResponse(
                id: request.id, accepted: true,
                message: warning.isEmpty
                    ? (alreadySatisfied ? "Already active through a later deadline" : "Accepted")
                    : warning,
                macStart: mac.scheduledStart, macEnd: mac.deadline, torEnd: tor.deadline
            )
        } catch {
            return ControlResponse(
                id: request.id, accepted: false, message: error.localizedDescription,
                macStart: mac.scheduledStart, macEnd: mac.deadline, torEnd: tor.deadline
            )
        }
    }
}
