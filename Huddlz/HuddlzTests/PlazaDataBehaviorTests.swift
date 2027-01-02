import Foundation
import Testing
@testable import Huddlz

@MainActor
struct PlazaDataBehaviorTests {
    private static let session = #"{"token":"fixture-token","user":{"id":"neighbor","email":"neighbor@example.com"}}"#

    private static func huddl(_ id: String, starts: String, zone: String = "America/New_York", group: String = "neighbors") -> String {
        #"{"type":"huddl","id":"\#(id)","attributes":{"title":"\#(id)","starts_at":"\#(starts)","ends_at":"2026-12-31T00:00:00Z","time_zone":"\#(zone)","event_type":"in_person","status":"upcoming"},"relationships":{"group":{"data":{"type":"group","id":"\#(group)"}}}}"#
    }

    @Test("Search results name the group behind each huddl and count every match, not only the loaded ones")
    func resultsNameTheGroupAndCountEverything() async {
        let client = DiscoveryClient { request in
            let asked = HTTPFixture.parameters(request)
            guard asked["include"] == "group", asked["page[count]"] == "true" else { throw URLError(.badURL) }
            return HTTPFixture.response(request, body: """
            {"data":[\(Self.huddl("coffee", starts: "2026-09-10T13:00:00Z"))],
             "included":[{"type":"group","id":"neighbors","attributes":{"name":"Juniper Neighbors","slug":"juniper"}}],
             "meta":{"page":{"total":179}}}
            """)
        }
        let discovery = DiscoveryStore(client: client)
        await discovery.search(DiscoveryQuery())
        #expect(discovery.huddlz.map(\.hostName) == ["Juniper Neighbors"])
        #expect(discovery.total == 179)
    }

    @Test("Results fall under Today, Tomorrow and weekdays in each huddl’s own time zone")
    func resultsFallUnderDays() async throws {
        let rows = [Self.huddl("tonight", starts: "2026-09-11T02:00:00Z"), Self.huddl("morning", starts: "2026-09-11T12:00:00Z"),
                    Self.huddl("evening", starts: "2026-09-11T23:00:00Z"), Self.huddl("later", starts: "2026-09-14T12:00:00Z")]
        let discovery = DiscoveryStore(client: DiscoveryClient { request in HTTPFixture.response(request, body: HTTPFixture.page(rows)) })
        await discovery.search(DiscoveryQuery())
        let now = try #require(ISO8601DateFormatter().date(from: "2026-09-10T15:00:00Z"))
        let days = HuddlDay.days(for: discovery.huddlz, now: now)
        // Two in the morning in London is still Thursday night in New York.
        #expect(days.map(\.name) == ["Today", "Tomorrow", "Monday"])
        #expect(days.map { $0.huddlz.map(\.id) } == [["tonight"], ["morning", "evening"], ["later"]])
        #expect(days.map(\.date) == ["September 10", "September 11", "September 14"])
    }

    @Test("A huddl further off than this week gives its date, so nobody turns up on the wrong Saturday", arguments: [
        ("2026-09-10T22:00:00Z", "Today", "Today"), ("2026-09-11T22:00:00Z", "Tomorrow", "Tomorrow"), ("2026-09-16T22:00:00Z", "Wednesday", "Wednesday"),
        ("2026-09-17T22:00:00Z", "Thursday, September 17", "Sep 17"), ("2026-09-26T22:00:00Z", "Saturday, September 26", "Sep 26")
    ])
    func farOffDaysGiveTheDate(starts: String, full: String, short: String) async throws {
        let client = DiscoveryClient { request in HTTPFixture.response(request, body: "{\"data\":\(Self.huddl("salsa", starts: starts))}") }
        let huddl = try await client.detail(id: "salsa")
        let now = try #require(ISO8601DateFormatter().date(from: "2026-09-10T15:00:00Z"))
        #expect(HuddlDay.fullName(of: huddl, now: now) == full)
        #expect(HuddlDay.shortName(of: huddl, now: now) == short)
    }

    @Test("The welcome says when to turn up, or how long is left once a huddl has started", arguments: [
        ("2026-09-10T22:00:00Z", "Today at 6:00 PM EDT"), ("2026-09-26T22:00:00Z", "Saturday, September 26 at 6:00 PM EDT"),
        ("2026-09-10T14:00:00Z", "On now until 7:00 PM EDT")
    ])
    func welcomeSaysWhen(starts: String, plan: String) async throws {
        let client = DiscoveryClient { request in HTTPFixture.response(request, body: "{\"data\":\(Self.huddl("salsa", starts: starts))}") }
        let huddl = try await client.detail(id: "salsa")
        let now = try #require(ISO8601DateFormatter().date(from: "2026-09-10T15:00:00Z"))
        #expect(HuddlDay.plan(for: huddl, now: now).replacing("\u{202F}", with: " ") == plan)
    }

    @Test("Someone who is going sees who else is, without the waitlist, and nobody after signing out")
    func attendeesSeeEachOther() async {
        let tokens = SessionTokenStore(service: "com.huddlz.tests.\(UUID())")
        defer { Task { try? await tokens.clear() } }
        let account = AccountStore(client: AccountClient { request in
            guard request.url?.path == "/api/json/huddl_attendees/by_huddl" else { return HTTPFixture.response(request, body: Self.session) }
            guard HTTPFixture.parameters(request)["huddl_id"] == "coffee",
                  request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture-token" else { throw URLError(.badURL) }
            let people = ["Ana Reyes", "Ben Ode", "Cleo Park", "Dee Ray"].map { #"{"id":"\#($0)","attributes":{"display_name":"\#($0)"}}"# }
            let waiting = #"{"id":"Eve","attributes":{"display_name":"Eve","waitlisted_at":"2026-09-10T13:00:00Z"}}"#
            return HTTPFixture.response(request, body: HTTPFixture.page(people + [waiting]))
        }, tokens: tokens)
        await account.signIn(email: "neighbor@example.com", password: "sample-password")
        let attendees = AttendeesStore()
        await attendees.load(huddlID: "coffee", account: account)
        #expect(attendees.people.map(\.name) == ["Ana Reyes", "Ben Ode", "Cleo Park", "Dee Ray"])
        #expect(attendees.summary == "Ana, Ben and 2 more")
        await account.signOut()
        await attendees.load(huddlID: "coffee", account: account)
        #expect(attendees.people.isEmpty)
    }

    @Test("Each group shows its soonest huddl, and is called quiet only when everything upcoming was seen", arguments: [true, false])
    func groupsShowTheirNextHuddl(hasMore: Bool) async {
        let rows = [Self.huddl("coffee", starts: "2026-09-10T13:00:00Z"), Self.huddl("hike", starts: "2026-09-12T13:00:00Z"),
                    Self.huddl("books", starts: "2026-09-13T13:00:00Z", group: "readers")]
        let street = NeighborhoodStore(client: DiscoveryClient { request in
            HTTPFixture.response(request, body: HTTPFixture.page(rows, next: hasMore ? "https://huddlz.com/api/json/huddlz?page%5Bafter%5D=x" : nil))
        })
        await street.load()
        #expect(street.next.mapValues(\.id) == ["neighbors": "coffee", "readers": "books"])
        #expect(street.knowsEveryone == !hasMore)
    }

    @Test("The newest organizer update comes first")
    func newestUpdateFirst() async throws {
        let client = DiscoveryClient { request in
            guard request.url?.path == "/api/json/huddl_updates/by_huddl" else { throw URLError(.badURL) }
            return HTTPFixture.response(request, body: HTTPFixture.page([
                #"{"id":"old","attributes":{"author_name":"Ana","body":"Bring a mug.","sent_at":"2026-09-08T13:00:00Z"}}"#,
                #"{"id":"new","attributes":{"author_name":"Ana","body":"We moved to the patio.","sent_at":"2026-09-09T13:00:00.123456Z"}}"#
            ]))
        }
        #expect(try await client.updates(id: "coffee").map(\.id) == ["new", "old"])
    }
}
