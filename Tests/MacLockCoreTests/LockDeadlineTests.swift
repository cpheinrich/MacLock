import Foundation
import Testing
@testable import MacLockCore

@Suite("LockDeadline")
struct LockDeadlineTests {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    @Test("Creates an absolute deadline")
    func createsDeadline() throws {
        let deadline = try LockDeadline(startingAt: start, duration: 4 * 60 * 60)

        #expect(deadline.date == start.addingTimeInterval(14_400))
        #expect(deadline.remaining(at: start.addingTimeInterval(400)) == 14_000)
    }

    @Test("Rejects unsafe duration bounds", arguments: [
        (30.0, LockDeadlineError.durationTooShort),
        (2_592_001.0, LockDeadlineError.durationTooLong),
    ])
    func rejectsInvalidDuration(duration: TimeInterval, expectedError: LockDeadlineError) {
        #expect(throws: expectedError) {
            try LockDeadline(startingAt: start, duration: duration)
        }
    }

    @Test("Restores only a future deadline")
    func restoresFutureDeadline() {
        #expect(LockDeadline(persistedDate: start.addingTimeInterval(1), now: start) != nil)
        #expect(LockDeadline(persistedDate: start, now: start) == nil)
        #expect(LockDeadline(persistedDate: start.addingTimeInterval(-1), now: start) == nil)
    }
}
