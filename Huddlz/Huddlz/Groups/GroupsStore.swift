import Foundation
import Observation

/// A list shows either the member’s groups or the results of a public search.
@MainActor
@Observable
final class GroupsStore {
    private(set) var groups: [HostingGroup] = []
    private(set) var isLoading = false
    private(set) var loadFailed = false
    private(set) var loadedUserID: String?
    private(set) var nextPage: URL?
    private(set) var isLoadingMore = false
    private(set) var moreFailed = false
    private var revision = UUID()

    private let client: DiscoveryClient

    init(client: DiscoveryClient = DiscoveryClient()) {
        self.client = client
    }

    func clear() {
        revision = UUID()
        groups = []
        nextPage = nil
        loadedUserID = nil
        isLoading = false
        loadFailed = false
        isLoadingMore = false
        moreFailed = false
    }

    func load(account: AccountStore) async {
        guard let userID = account.user?.id else { clear(); return }
        await loadPage(userID: userID) { try await account.groups() }
    }

    // Membership search must include groups beyond the first page.
    func loadMemberships(account: AccountStore) async {
        guard let userID = account.user?.id else { clear(); return }
        await loadPage(userID: userID) {
            var page = try await account.groups()
            var rows = page.groups
            var ids = Set(rows.map(\.id))
            var visited = Set<URL>()
            while let next = page.next, visited.insert(next).inserted {
                try Task.checkCancellation()
                guard account.user?.id == userID else { throw CancellationError() }
                page = try await account.groupsPage(at: next)
                rows += page.groups.filter { ids.insert($0.id).inserted }
            }
            return GroupsPage(groups: rows, next: nil)
        }
    }

    func matching(_ text: String) -> [HostingGroup] {
        let term = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.isEmpty ? groups : groups.filter { $0.attributes.name.localizedStandardContains(term) }
    }

    func search(_ text: String) async {
        await loadPage(userID: nil) { try await client.searchGroups(text) }
    }

    private func loadPage(userID: String?, fetch: () async throws -> GroupsPage) async {
        clear()
        let request = revision
        isLoading = true
        defer { if request == revision { isLoading = false } }
        do {
            let page = try await fetch()
            guard request == revision, !Task.isCancelled else { return }
            groups = page.groups
            nextPage = page.next
            loadedUserID = userID
        } catch is CancellationError {
            return
        } catch {
            guard request == revision, !Task.isCancelled else { return }
            loadFailed = true
            loadedUserID = userID
        }
    }

    func loadMore(account: AccountStore) async {
        guard let next = nextPage, !isLoading, !isLoadingMore else { return }
        let request = revision
        isLoadingMore = true
        moreFailed = false
        defer { if request == revision { isLoadingMore = false } }
        do {
            let page = try await loadedUserID == nil
                ? client.publicGroupsPage(at: next)
                : account.groupsPage(at: next)
            guard request == revision, !Task.isCancelled else { return }
            var known = Set(groups.map(\.id))
            groups += page.groups.filter { known.insert($0.id).inserted }
            nextPage = page.next == next ? nil : page.next
        } catch is CancellationError {
            return
        } catch {
            guard request == revision, !Task.isCancelled else { return }
            moreFailed = true
        }
    }
}
