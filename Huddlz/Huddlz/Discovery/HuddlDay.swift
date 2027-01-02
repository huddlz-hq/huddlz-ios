import Foundation

/// The huddlz on one day, in the order they arrived.
struct HuddlDay: Identifiable, Equatable {
    let id: String
    /// "Today", "Tomorrow", or the weekday.
    let name: String
    /// "September 10".
    let date: String
    var huddlz: [Huddl]

    /// Splits a list into days, each in its huddlz' own time zone.
    static func days(for huddlz: [Huddl], now: Date = .now) -> [HuddlDay] {
        var days: [HuddlDay] = []
        var lastKey = ""
        for huddl in huddlz {
            let key = key(huddl.attributes.startsAt, in: huddl.timeZone)
            if key == lastKey {
                days[days.count - 1].huddlz.append(huddl)
                continue
            }
            lastKey = key
            days.append(HuddlDay(id: huddl.id, name: name(of: huddl, now: now), date: huddl.attributes.startsAt.formatted(style(huddl).month(.wide).day()), huddlz: [huddl]))
        }
        return days
    }

    /// "Saturday", or "Saturday, January 16" once another Saturday comes first.
    static func fullName(of huddl: Huddl, now: Date = .now) -> String {
        isThisWeek(huddl, now: now) ? name(of: huddl, now: now) : huddl.attributes.startsAt.formatted(style(huddl).weekday(.wide).month(.wide).day())
    }

    /// "Today at 7:30 PM EST", or "On now until 9:00 PM EST" once it has started.
    static func plan(for huddl: Huddl, now: Date = .now) -> String {
        huddl.isLive(at: now) ? "On now until \(huddl.endClock)" : "\(fullName(of: huddl, now: now)) at \(huddl.clock(at: now))"
    }

    /// "Saturday", or "Jan 16" where there is less room.
    static func shortName(of huddl: Huddl, now: Date = .now) -> String {
        isThisWeek(huddl, now: now) ? name(of: huddl, now: now) : huddl.attributes.startsAt.formatted(style(huddl).month(.abbreviated).day())
    }

    private static func isThisWeek(_ huddl: Huddl, now: Date) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = huddl.timeZone
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: huddl.attributes.startsAt)).day ?? 0
        return days < 7
    }

    private static func style(_ huddl: Huddl) -> Date.FormatStyle {
        var style = Date.FormatStyle()
        style.timeZone = huddl.timeZone
        return style
    }

    static func name(of huddl: Huddl, now: Date = .now) -> String {
        let start = key(huddl.attributes.startsAt, in: huddl.timeZone)
        if start == key(now, in: huddl.timeZone) { return "Today" }
        if start == key(now.addingTimeInterval(86_400), in: huddl.timeZone) { return "Tomorrow" }
        return huddl.attributes.startsAt.formatted(style(huddl).weekday(.wide))
    }

    private static func key(_ date: Date, in zone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let day = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(day.year ?? 0)-\(day.month ?? 0)-\(day.day ?? 0)"
    }
}
