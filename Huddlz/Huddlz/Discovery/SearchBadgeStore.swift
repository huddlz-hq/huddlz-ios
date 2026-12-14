import Foundation
import Observation

@MainActor
@Observable
final class SearchBadgeStore {
    private var states: [String: AttendanceState] = [:]
    private var userID: String?
    private var revision = UUID()

    func attendance(for id: String, userID: String?) -> AttendanceState? {
        guard let userID, userID == self.userID else { return nil }
        return states[id]
    }

    func clear() {
        revision = UUID()
        states = [:]
        userID = nil
    }

    func update(_ attendance: AttendanceState, for id: String, userID: String) {
        revision = UUID()
        if self.userID != userID { states = [:] }
        self.userID = userID
        states[id] = attendance
    }

    func load(huddlIDs: Set<String>, account: AccountStore) async {
        revision = UUID()
        let request = revision
        guard let userID = account.user?.id, !huddlIDs.isEmpty else { clear(); return }
        let result = try? await account.attendances(huddlIDs: huddlIDs)
        guard request == revision, !Task.isCancelled else { return }
        guard let states = result, account.user?.id == userID else { clear(); return }
        self.states = states
        self.userID = userID
    }
}
