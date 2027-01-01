import Foundation
import Observation

@MainActor
@Observable
final class HuddlAttendanceStore {
    private(set) var attendance: AttendanceState?
    private(set) var loadedUserID: String?
    private(set) var loadFailed = false
    private(set) var isChanging = false
    private(set) var actionError: String?
    private(set) var offersWaitlist = false
    private var readRevision = UUID()
    private var wantsSpot = false

    /// Someone asked for a spot before signing in.
    func askForSpot() { wantsSpot = true }

    /// Takes the spot asked for, now that the person is signed in. Returns whether they got it.
    func takeSpotAskedFor(huddlID: String, account: AccountStore) async -> Bool {
        guard wantsSpot else { return false }
        wantsSpot = false
        guard let userID = account.user?.id else { return false }
        if loadedUserID != userID || loadFailed { await load(huddlID: huddlID, account: account) }
        guard attendance == AttendanceState.none else { return false }
        await change(huddlID: huddlID, action: .reserve, account: account)
        return attendance == .confirmed
    }

    func clear() {
        readRevision = UUID()
        attendance = nil
        loadedUserID = nil
        loadFailed = false
        actionError = nil
        offersWaitlist = false
    }

    func load(huddlID: String, account: AccountStore) async {
        clear()
        let request = readRevision
        guard let userID = account.user?.id else { return }
        do {
            let result = try await account.attendance(huddlID: huddlID)
            guard !Task.isCancelled, request == readRevision else { return }
            attendance = result
            loadedUserID = userID
        } catch {
            guard !Task.isCancelled, request == readRevision else { return }
            loadFailed = true
            loadedUserID = userID
        }
    }

    func change(huddlID: String, action: RSVPAction, account: AccountStore) async {
        guard !isChanging else { return }
        isChanging = true
        defer { isChanging = false }
        actionError = nil
        do {
            let result = try await account.changeAttendance(huddlID: huddlID, action: action)
            readRevision = UUID()
            attendance = result
            loadedUserID = account.user?.id
            offersWaitlist = false
        } catch is CancellationError {
            return
        } catch let error as RSVPError {
            actionError = error.message
            // Capacity isn't in the public response. Only offer a place after the server refuses a full RSVP.
            if action == .reserve {
                offersWaitlist = error.message.localizedCaseInsensitiveContains("huddl is full")
            } else if action == .waitlist, error.message.localizedCaseInsensitiveContains("RSVP directly") {
                offersWaitlist = false
            }
        } catch {
            actionError = "Couldn’t update your RSVP. Please try again."
        }
    }
}
