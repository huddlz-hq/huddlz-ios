import Foundation
import Testing
@testable import Huddlz

@MainActor
struct GroupsBehaviorTests {
    private static let session = #"{"token":"fixture-token","user":{"id":"neighbor","email":"neighbor@example.com"}}"#
    private static let neighbors = #"{"type":"group","id":"neighbors","attributes":{"name":"Juniper Neighbors","location":"Austin, TX","image_url":"https://huddlz.com/uploads/groups/neighbors_thumb.jpg"}}"#

    @Test("Searching your groups finds a membership on another page and clearing restores the full list")
    func searchMemberships() async {
        let tokens = SessionTokenStore(service: "com.huddlz.tests.\(UUID())")
        defer { Task { try? await tokens.clear() } }
        let account = AccountStore(client: AccountClient { request in
            guard request.url?.path == "/api/json/groups/mine" else {
                return HTTPFixture.response(request, body: Self.session)
            }
            if HTTPFixture.parameters(request)["page[offset]"] == "20" {
                let books = #"{"id":"books","attributes":{"name":"Book Club"}}"#
                return HTTPFixture.response(request, body: HTTPFixture.page([books]))
            }
            let next = "https://huddlz.com/api/json/groups/mine?page%5Boffset%5D=20"
            return HTTPFixture.response(request, body: HTTPFixture.page([Self.neighbors], next: next))
        }, tokens: tokens)
        await account.signIn(email: "neighbor@example.com", password: "sample-password")
        let store = GroupsStore()
        await store.loadMemberships(account: account)
        #expect(store.matching("  BOOK ").map(\.id) == ["books"])
        #expect(store.matching("").map(\.id) == ["neighbors", "books"])
    }

    @Test("Visitors can find groups by name and clear the search to browse all groups")
    func browsePublicGroups() async {
        let store = GroupsStore(client: DiscoveryClient { request in
            guard request.url?.path == "/api/json/groups/search",
                  request.value(forHTTPHeaderField: "Authorization") == nil else { throw URLError(.badURL) }
            let rows = HTTPFixture.parameters(request)["search"] == "book club" ? [] : [Self.neighbors]
            return HTTPFixture.response(request, body: HTTPFixture.page(rows))
        })
        await store.search(" book club ")
        #expect(store.groups.isEmpty && !store.loadFailed)
        await store.search("")
        #expect(store.groups.map(\.attributes.name) == ["Juniper Neighbors"])
    }

    @Test("Coming back from a group keeps the groups you had loaded, and refreshing keeps them in view")
    func returnFromGroup() async {
        let next = "https://huddlz.com/api/json/groups/search?page%5Boffset%5D=20"
        var store: GroupsStore!
        var seenWhileLoading: [Int] = []
        store = GroupsStore(client: DiscoveryClient { request in
            await MainActor.run { seenWhileLoading.append(store.groups.count) }
            guard HTTPFixture.parameters(request)["page[offset]"] == "20" else {
                return HTTPFixture.response(request, body: HTTPFixture.page([Self.neighbors], next: next))
            }
            let books = #"{"id":"books","attributes":{"name":"Book club"}}"#
            return HTTPFixture.response(request, body: HTTPFixture.page([books]))
        })
        await store.browse("")
        await store.loadMore(account: AccountStore())
        await store.browse("")
        #expect(store.groups.map(\.id) == ["neighbors", "books"])
        await store.search("")
        #expect(seenWhileLoading == [0, 1, 2])
        await store.browse("club")
        #expect(seenWhileLoading.last == 0)
    }

    @Test("A failed public page can be retried without losing groups or repeating a row")
    func morePublicGroups() async {
        let next = "https://huddlz.com/api/json/groups/search?search=club&page%5Boffset%5D=20"
        var retry = false
        let store = GroupsStore(client: DiscoveryClient { request in
            guard HTTPFixture.parameters(request)["page[offset]"] == "20" else {
                return HTTPFixture.response(request, body: HTTPFixture.page([Self.neighbors], next: next))
            }
            guard retry else { retry = true; throw URLError(.timedOut) }
            let books = #"{"id":"books","attributes":{"name":"Book club"}}"#
            return HTTPFixture.response(request, body: HTTPFixture.page([Self.neighbors, books]))
        })
        await store.search("club")
        let account = AccountStore()
        await store.loadMore(account: account)
        #expect(store.moreFailed && store.groups.count == 1)
        await store.loadMore(account: account)
        #expect(store.groups.map(\.id) == ["neighbors", "books"])
        #expect(!store.moreFailed && store.nextPage == nil)
    }

    @Test("A visitor can return after signing in, retry a failed join and see the group in their memberships")
    func joinFromGroup() async {
        let tokens = SessionTokenStore(service: "com.huddlz.tests.\(UUID())")
        defer { Task { try? await tokens.clear() } }
        var joined = false
        var retry = false
        let account = AccountStore(client: AccountClient { request in
            switch request.url?.path {
            case "/api/json/groups/mine":
                return HTTPFixture.response(request, body: HTTPFixture.page(joined ? [Self.neighbors] : []))
            case "/api/json/group_members/join":
                guard retry else { retry = true; throw URLError(.timedOut) }
                let json = try JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any]
                let data = json?["data"] as? [String: Any]
                guard (data?["attributes"] as? [String: String])?["group_id"] == "neighbors",
                      request.httpMethod == "POST" else { throw URLError(.badURL) }
                joined = true
                return HTTPFixture.response(request, body: #"{"data":{"id":"row","attributes":{"role":"member"}}}"#, status: 201)
            default: return HTTPFixture.response(request, body: Self.session)
            }
        }, tokens: tokens)
        let membership = GroupMembershipStore(groupID: "neighbors")
        await membership.load(account: account)
        #expect(membership.state == .visitor)
        await account.signIn(email: "neighbor@example.com", password: "sample-password")
        await membership.load(account: account)
        #expect(membership.state == .nonmember)
        await membership.join(account: account)
        #expect(membership.state == .nonmember && membership.errorMessage != nil)
        await membership.join(account: account)
        #expect(membership.state == .member && membership.errorMessage == nil)
        let list = GroupsStore()
        await list.load(account: account)
        #expect(list.groups.map(\.id) == ["neighbors"])
    }

    @Test("Leaving removes only this membership, and owners keep their group", arguments: [true, false])
    func leaveGroup(owner: Bool) async {
        let tokens = SessionTokenStore(service: "com.huddlz.tests.\(UUID())")
        defer { Task { try? await tokens.clear() } }
        var left = false
        let account = AccountStore(client: AccountClient { request in
            switch request.url?.path {
            case "/api/json/groups/mine":
                let group = #"{"id":"neighbors","attributes":{"owned_by_me":\#(owner)}}"#
                return HTTPFixture.response(request, body: HTTPFixture.page(left ? [] : [group]))
            case "/api/json/group_members/mine":
                return HTTPFixture.response(request, body: #"{"data":[{"id":"other-group"},{"id":"my-row"}]}"#)
            case "/api/json/group_members/by_group":
                guard HTTPFixture.parameters(request)["group_id"] == "neighbors" else { throw URLError(.badURL) }
                return HTTPFixture.response(request, body: #"{"data":[{"id":"other-person"},{"id":"my-row"}]}"#)
            case "/api/json/group_members/my-row" where request.httpMethod == "DELETE":
                left = true
                return HTTPFixture.response(request, body: "", status: 204)
            default: return HTTPFixture.response(request, body: Self.session)
            }
        }, tokens: tokens)
        await account.signIn(email: "neighbor@example.com", password: "sample-password")
        let membership = GroupMembershipStore(groupID: "neighbors")
        await membership.load(account: account)
        #expect(membership.state == (owner ? .owner : .member))
        await membership.leave(account: account)
        #expect(membership.state == (owner ? .owner : .nonmember))
        await membership.load(account: account)
        #expect(membership.state == (owner ? .owner : .nonmember))
    }

    @Test("A groups response that arrives after signing out cannot fill the list")
    func lateGroupsCannotOutliveTheAccount() async throws {
        let pending = PendingHTTPResponse()
        let tokens = SessionTokenStore(service: "com.huddlz.tests.\(UUID())")
        defer { Task { try? await tokens.clear() } }
        let account = AccountStore(client: AccountClient { request in
            switch request.url?.path {
            case "/api/json/groups/mine": return try await pending.fetch(request)
            case "/api/auth/sign_out": return HTTPFixture.response(request, body: "", status: 204)
            default: return HTTPFixture.response(request, body: Self.session)
            }
        }, tokens: tokens)
        await account.signIn(email: "neighbor@example.com", password: "sample-password")
        let store = GroupsStore()
        let loading = Task { await store.load(account: account) }
        await pending.waitUntilRequested()
        await account.signOut()
        pending.finish(body: "{\"data\":[\(Self.neighbors)]}")
        await loading.value
        #expect(store.groups.isEmpty)
        #expect(store.loadedUserID == nil)
        #expect(!store.loadFailed)
    }

    @Test("Loading more follows only the API's own next link for the member's groups")
    func loadMoreRejectsForeignLinks() async {
        let tokens = SessionTokenStore(service: "com.huddlz.tests.\(UUID())")
        defer { Task { try? await tokens.clear() } }
        let requested = Requests()
        let account = AccountStore(client: AccountClient { request in
            await requested.add(request.url!)
            guard request.url?.path == "/api/json/groups/mine" else { return HTTPFixture.response(request, body: Self.session) }
            let next = "https://example.com/api/json/groups/mine?page%5Boffset%5D=20"
            return HTTPFixture.response(request, body: "{\"data\":[\(Self.neighbors)],\"links\":{\"next\":\"\(next)\"}}")
        }, tokens: tokens)
        await account.signIn(email: "neighbor@example.com", password: "sample-password")
        let store = GroupsStore()
        await store.load(account: account)
        #expect(store.groups.map(\.id) == ["neighbors"])
        #expect(store.groups.first?.imageURL?.absoluteString == "https://huddlz.com/uploads/groups/neighbors_thumb.jpg")
        #expect(store.nextPage != nil)
        await store.loadMore(account: account)
        #expect(store.moreFailed)
        #expect(store.groups.map(\.id) == ["neighbors"])
        let hosts = await requested.urls.compactMap(\.host)
        #expect(!hosts.contains("example.com"))
    }

    @Test("Having no groups loads without an error")
    func noGroups() async {
        let tokens = SessionTokenStore(service: "com.huddlz.tests.\(UUID())")
        defer { Task { try? await tokens.clear() } }
        let account = AccountStore(client: AccountClient { request in
            guard request.url?.path == "/api/json/groups/mine" else { return HTTPFixture.response(request, body: Self.session) }
            return HTTPFixture.response(request, body: #"{"data":[],"links":{"next":null}}"#)
        }, tokens: tokens)
        await account.signIn(email: "neighbor@example.com", password: "sample-password")
        let store = GroupsStore()
        await store.load(account: account)
        #expect(store.groups.isEmpty)
        #expect(!store.loadFailed)
        #expect(store.nextPage == nil)
    }

    @Test("A failed groups load can be retried", arguments: [503, -1])
    func failedGroupsCanRetry(status: Int) async {
        let tokens = SessionTokenStore(service: "com.huddlz.tests.\(UUID())")
        defer { Task { try? await tokens.clear() } }
        var attempts = 0
        let account = AccountStore(client: AccountClient { request in
            guard request.url?.path == "/api/json/groups/mine" else { return HTTPFixture.response(request, body: Self.session) }
            attempts += 1
            if attempts == 1 {
                if status < 0 { throw URLError(.notConnectedToInternet) }
                return HTTPFixture.response(request, body: "{}", status: status)
            }
            return HTTPFixture.response(request, body: "{\"data\":[\(Self.neighbors)]}")
        }, tokens: tokens)
        await account.signIn(email: "neighbor@example.com", password: "sample-password")
        let store = GroupsStore()
        await store.load(account: account)
        #expect(store.loadFailed)
        #expect(store.groups.isEmpty)
        await store.load(account: account)
        #expect(!store.loadFailed)
        #expect(store.groups.map(\.id) == ["neighbors"])
    }

    @Test("Loading more adds the next page of groups and stops at the end")
    func loadMoreAddsTheNextPage() async {
        let tokens = SessionTokenStore(service: "com.huddlz.tests.\(UUID())")
        defer { Task { try? await tokens.clear() } }
        let runners = #"{"type":"group","id":"runners","attributes":{"name":"River Runners","location":"Portland, OR"}}"#
        let next = "https://huddlz.com/api/json/groups/mine?page%5Blimit%5D=20&page%5Boffset%5D=20"
        let account = AccountStore(client: AccountClient { request in
            guard request.url?.path == "/api/json/groups/mine" else { return HTTPFixture.response(request, body: Self.session) }
            if HTTPFixture.parameters(request)["page[offset]"] == "20" {
                return HTTPFixture.response(request, body: "{\"data\":[\(Self.neighbors),\(runners)],\"links\":{\"next\":null}}")
            }
            return HTTPFixture.response(request, body: "{\"data\":[\(Self.neighbors)],\"links\":{\"next\":\"\(next)\"}}")
        }, tokens: tokens)
        await account.signIn(email: "neighbor@example.com", password: "sample-password")
        let store = GroupsStore()
        await store.load(account: account)
        #expect(store.groups.map(\.id) == ["neighbors"])
        await store.loadMore(account: account)
        #expect(store.groups.map(\.id) == ["neighbors", "runners"])
        #expect(store.nextPage == nil)
        #expect(!store.moreFailed)
    }

    @Test("Signing out and in as someone else shows only the new member's groups")
    func groupsFollowTheSignedInMember() async {
        let tokens = SessionTokenStore(service: "com.huddlz.tests.\(UUID())")
        defer { Task { try? await tokens.clear() } }
        let runners = #"{"type":"group","id":"runners","attributes":{"name":"River Runners","location":"Portland, OR"}}"#
        var signIns = 0
        let account = AccountStore(client: AccountClient { request in
            switch request.url?.path {
            case "/api/json/groups/mine":
                return HTTPFixture.response(request, body: "{\"data\":[\(signIns == 1 ? Self.neighbors : runners)]}")
            case "/api/auth/sign_out":
                return HTTPFixture.response(request, body: "", status: 204)
            case "/api/auth/sign_in":
                signIns += 1
                return HTTPFixture.response(request, body: Self.session)
            default:
                return HTTPFixture.response(request, body: Self.session)
            }
        }, tokens: tokens)
        await account.signIn(email: "neighbor@example.com", password: "sample-password")
        let store = GroupsStore()
        await store.load(account: account)
        #expect(store.groups.map(\.id) == ["neighbors"])
        await account.signOut()
        await store.load(account: account)
        #expect(store.groups.isEmpty)
        await account.signIn(email: "neighbor@example.com", password: "sample-password")
        await store.load(account: account)
        #expect(store.groups.map(\.id) == ["runners"])
    }

    @Test("An expired session during groups load signs the person out so they can sign in again")
    func expiredSessionSignsOutOnGroupsLoad() async throws {
        let tokens = SessionTokenStore(service: "com.huddlz.tests.\(UUID())")
        defer { Task { try? await tokens.clear() } }
        let account = AccountStore(client: AccountClient { request in
            guard request.url?.path == "/api/json/groups/mine" else { return HTTPFixture.response(request, body: Self.session) }
            return HTTPFixture.response(request, body: "{}", status: 401)
        }, tokens: tokens)
        await account.signIn(email: "neighbor@example.com", password: "sample-password")
        let store = GroupsStore()
        await store.load(account: account)
        #expect(account.user == nil)
        #expect(account.message == "Your session has expired. Please sign in again.")
        #expect(try await tokens.load() == nil)
    }

    private actor Requests {
        private(set) var urls: [URL] = []
        func add(_ url: URL) { urls.append(url) }
    }
}
