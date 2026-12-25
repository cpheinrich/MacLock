import Foundation

/// Keep the raw input so clearing a field cannot silently shorten a timer.
public struct LockTimeFields: Equatable, Sendable {
    public var days: String
    public var hours: String
    public var minutes: String

    public init(totalMinutes: Int) {
        days = String(totalMinutes / 1_440)
        hours = String((totalMinutes % 1_440) / 60)
        minutes = String(totalMinutes % 60)
    }

    public var duration: TimeInterval? {
        guard
            let days = Int(days.trimmingCharacters(in: .whitespaces)),
            let hours = Int(hours.trimmingCharacters(in: .whitespaces)),
            let minutes = Int(minutes.trimmingCharacters(in: .whitespaces)),
            (0...LockDeadline.maximumDays).contains(days),
            (0...23).contains(hours) || (hours == 24 && days == 0 && minutes == 0),
            (0...59).contains(minutes)
        else { return nil }

        let seconds = TimeInterval(days * 86_400 + hours * 3_600 + minutes * 60)
        return (LockDeadline.minimumDuration...LockDeadline.maximumDuration).contains(seconds)
            ? seconds : nil
    }
}
