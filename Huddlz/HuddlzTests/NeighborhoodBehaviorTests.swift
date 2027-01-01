import Foundation
import Testing
@testable import Huddlz

@MainActor
struct NeighborhoodBehaviorTests {
    /// Answers from the server's own `:erlang.phash2({id, count}, count)`.
    @Test("A group lives in the same house here as on the website", arguments: [
        ("375b78cf-73d4-48f0-9ec2-8330eb07e782", 2, 5), ("91ce46f4-e956-4837-bac0-fb3ef00c385d", 0, 3),
        ("0191d3b0-1f2e-7c3a-9b1d-2f3e4a5b6c7d", 5, 5), ("twelve-bytes", 3, 0), ("neighbors", 1, 0), ("a", 0, 6)
    ])
    func sameHouseAsTheWebsite(id: String, shape: Int, paint: Int) {
        let house = HousePlan(groupID: id)
        #expect(house.shape.rawValue == shape)
        #expect(house.paint == HousePlan.paints[paint])
    }
}
