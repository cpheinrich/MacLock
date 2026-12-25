import Foundation
import Testing

@testable import MacLockCore

@Suite("Lock time fields")
struct LockTimeFieldsTests {
    @Test("Presets and edited schedules decompose into explicit units", arguments: [
        (1, "0", "0", "1"),
        (15, "0", "0", "15"),
        (45, "0", "0", "45"),
        (720, "0", "12", "0"),
        (1_440, "1", "0", "0"),
        (3_003, "2", "2", "3"),
        (43_200, "30", "0", "0"),
    ])
    func roundTrip(total: Int, days: String, hours: String, minutes: String) {
        let fields = LockTimeFields(totalMinutes: total)
        #expect(fields.days == days)
        #expect(fields.hours == hours)
        #expect(fields.minutes == minutes)
        #expect(fields.duration == TimeInterval(total * 60))
    }

    @Test("A day-only change counts as a schedule edit")
    func editedDays() {
        let original = LockTimeFields(totalMinutes: 45)
        var changed = original
        changed.days = "1"
        #expect(changed != original)
        #expect(changed.duration == 89_100)
    }

    @Test("Preserves the existing 24-hour entry")
    func fullDay() {
        var fields = LockTimeFields(totalMinutes: 0)
        fields.hours = "24"
        #expect(fields.duration == 86_400)
    }

    @Test("Missing units, invalid components and unsafe totals disable submission", arguments: [
        ("", "1", "5"), ("1", "", "5"), ("1", "0", ""), ("  ", "1", "0"),
        ("0", "0", "0"), ("-1", "0", "1"), ("x", "1", "1"),
        ("0", "24", "1"), ("1", "24", "0"), ("1", "0", "60"),
        ("30", "0", "1"), ("31", "0", "0"),
        (String(Int.max), "0", "0"), ("1", String(Int.max), "0"), ("1", "0", String(Int.max)),
    ])
    func invalid(days: String, hours: String, minutes: String) {
        var fields = LockTimeFields(totalMinutes: 15)
        fields.days = days
        fields.hours = hours
        fields.minutes = minutes
        #expect(fields.duration == nil)
    }
}
