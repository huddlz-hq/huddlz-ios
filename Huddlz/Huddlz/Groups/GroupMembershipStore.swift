import Foundation
import Observation

@MainActor
@Observable
final class GroupMembershipStore {
    enum State { case visitor, checking, nonmember, member, owner, unavailable }

    let groupID: String
    private(set) var state: State = .checking
    private(set) var isChanging = false
    private(set) var errorMessage: String?
    private var revision = UUID()

    init(groupID: String) { self.groupID = groupID }

    func load(account: AccountStore) async {
        let request = UUID()
        revision = request
        errorMessage = nil
        guard account.user != nil else { state = .visitor; return }
        state = .checking
        do {
            let result = try await account.membership(groupID: groupID)
            guard request == revision else { return }
            state = result
        } catch {
            guard request == revision, !Task.isCancelled else { return }
            state = account.user == nil ? .visitor : .unavailable
        }
    }

    func join(account: AccountStore) async {
        await change(joining: true, account: account)
    }

    func leave(account: AccountStore) async {
        await change(joining: false, account: account)
    }

    private func change(joining: Bool, account: AccountStore) async {
        guard state == (joining ? .nonmember : .member), !isChanging else { return }
        let request = revision
        errorMessage = nil
        isChanging = true
        defer { isChanging = false }
        do {
            if joining { try await account.joinGroup(groupID) }
            else { try await account.leaveGroup(groupID) }
            guard request == revision else { return }
            state = joining ? .member : .nonmember
        } catch {
            guard request == revision, account.user != nil else { return }
            errorMessage = joining
                ? "Couldn’t join. Check your connection and confirm your email, then try again."
                : "Couldn’t leave this group. Please try again."
        }
    }
}
