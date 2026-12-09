import Foundation
import Testing
@testable import MacLockCore

@Suite("TorLockDeadline")
struct TorLockDeadlineTests {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    @Test("Accepts one minute through exactly 999 days", arguments: [
        60.0,
        TorLockDeadline.maximumDuration,
    ])
    func acceptsDurationBounds(duration: TimeInterval) throws {
        let deadline = try TorLockDeadline(startingAt: start, duration: duration)
        #expect(deadline.date == start.addingTimeInterval(duration))
    }

    @Test("Rejects durations outside the Tor bounds", arguments: [
        (59.0, TorLockDeadlineError.durationTooShort),
        (TorLockDeadline.maximumDuration + 60, TorLockDeadlineError.durationTooLong),
    ])
    func rejectsInvalidDuration(duration: TimeInterval, expectedError: TorLockDeadlineError) {
        #expect(throws: expectedError) {
            try TorLockDeadline(startingAt: start, duration: duration)
        }
    }

    @Test("Restores only a future Tor deadline")
    func restoresFutureDeadline() {
        #expect(TorLockDeadline(persistedDate: start.addingTimeInterval(1), now: start) != nil)
        #expect(TorLockDeadline(persistedDate: start, now: start) == nil)
        #expect(TorLockDeadline(persistedDate: start.addingTimeInterval(-1), now: start) == nil)
    }
}
