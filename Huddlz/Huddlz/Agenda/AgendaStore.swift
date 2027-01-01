import Foundation
import Observation

/// One upcoming huddl on the member's agenda with their RSVP.
struct AgendaEntry: Identifiable, Hashable, Sendable, Decodable {
    let huddl: Huddl
    let attendance: AttendanceState
    var id: String { huddl.id }

    init(huddl: Huddl, attendance: AttendanceState) {
        self.huddl = huddl
        self.attendance = attendance
    }

    // The RSVP rides alongside the huddl's own attributes in the same resource.
    init(from decoder: Decoder) throws {
        struct Attributes: Decodable { let attendanceState: AttendanceState? }
        struct Resource: Decodable { let attributes: Attributes }
        huddl = try Huddl(from: decoder)
        attendance = try Resource(from: decoder).attributes.attendanceState ?? .none
    }
}

struct AgendaDay: Identifiable, Equatable {
    let id: String
    let dateKey: String
    /// "September 10".
    let date: String
    let entries: [AgendaEntry]

    /// Groups adjacent entries by local day, preserving soonest-first order across time zones.
    static func days(for entries: [AgendaEntry]) -> [AgendaDay] {
        let sorted = entries.sorted { $0.huddl.attributes.startsAt < $1.huddl.attributes.startsAt }
        var days: [AgendaDay] = []
        for entry in sorted {
            let zone = TimeZone(identifier: entry.huddl.attributes.timeZone) ?? .gmt
            let key = DateFormatter()
            key.timeZone = zone
            key.dateFormat = "yyyy-MM-dd"
            let dateKey = key.string(from: entry.huddl.attributes.startsAt)
            if let last = days.last, last.dateKey == dateKey {
                days[days.count - 1] = AgendaDay(id: last.id, dateKey: dateKey, date: last.date, entries: last.entries + [entry])
            } else {
                let date = DateFormatter()
                date.timeZone = zone
                date.setLocalizedDateFormatFromTemplate("MMMMd")
                days.append(AgendaDay(id: entry.id, dateKey: dateKey, date: date.string(from: entry.huddl.attributes.startsAt), entries: [entry]))
            }
        }
        return days
    }
}

/// Holds the signed-in member's upcoming RSVPs; responses for a previous account never apply.
@MainActor
@Observable
final class AgendaStore {
    private(set) var days: [AgendaDay] = []
    private(set) var isLoading = false
    private(set) var loadFailed = false
    private(set) var loadedUserID: String?
    private var revision = UUID()

    /// What you are going to, and what you are only hoping for.
    var summary: String {
        let entries = days.flatMap(\.entries)
        let waiting = entries.count { $0.attendance == .waitlisted }, going = entries.count - waiting
        if waiting == 0 { return going == 1 ? "One huddl coming up." : "\(Self.spell(going).capitalizedFirst) huddlz coming up." }
        if going == 0 { return waiting == 1 ? "On the waitlist for one huddl." : "On the waitlist for \(Self.spell(waiting)) huddlz." }
        return "\(Self.spell(going).capitalizedFirst) going, \(Self.spell(waiting)) on the waitlist."
    }

    private static func spell(_ count: Int) -> String {
        guard count < 10 else { return count.formatted() }
        let formatter = NumberFormatter()
        formatter.numberStyle = .spellOut
        return formatter.string(from: count as NSNumber) ?? "\(count)"
    }

    func clear() {
        revision = UUID()
        days = []
        loadedUserID = nil
        isLoading = false
        loadFailed = false
    }

    func load(account: AccountStore) async {
        // Keep this person's plans on screen while they refresh.
        if loadedUserID == nil || loadedUserID != account.user?.id { clear() }
        revision = UUID()
        loadFailed = false
        guard let userID = account.user?.id else { return }
        let request = revision
        isLoading = true
        defer { if request == revision { isLoading = false } }
        do {
            let entries = try await account.agenda()
            guard request == revision, !Task.isCancelled else { return }
            days = AgendaDay.days(for: entries)
            loadedUserID = userID
        } catch is CancellationError {
            return
        } catch {
            guard request == revision, !Task.isCancelled else { return }
            loadFailed = true
            loadedUserID = userID
        }
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
