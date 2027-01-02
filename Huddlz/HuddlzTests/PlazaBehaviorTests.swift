import CoreGraphics
import Foundation
import simd
import Testing
@testable import Huddlz

@MainActor
struct PlazaBehaviorTests {
    private func plaza(_ count: Int = 300) -> Plaza {
        let plaza = Plaza(people: count)
        plaza.fit(CGSize(width: 402, height: 420), stage: CGRect(x: 14, y: 130, width: 374, height: 240))
        return plaza
    }

    private func run(_ plaza: Plaza, seconds: Float) {
        for _ in 0..<Int(seconds * 60) { plaza.step(1 / 60) }
    }

    @Test("The crowd runs in and spells the word in view within a few seconds")
    func crowdSpellsAWord() {
        let plaza = plaza()
        plaza.perform(.word("huddlz"))
        run(plaza, seconds: 4)
        let spelling = plaza.people.filter { $0.role == .cast }
        #expect(spelling.count > 150)
        #expect(spelling.count(where: \.arrived) > spelling.count * 95 / 100)
        let onScreen = spelling.map { plaza.onScreen(Vec3($0.at.x, 0, $0.at.y)) }
        #expect(onScreen.allSatisfy { CGRect(x: 0, y: 110, width: 402, height: 290).contains($0) })
    }

    @Test("People out for a walk stay off the words above the plaza", arguments: ["hi", "huddlz"])
    func walkersKeepOffTheHeadline(word: String) {
        let plaza = plaza(200)
        plaza.perform(.word(word))
        run(plaza, seconds: 8)
        let walkers = plaza.people.filter { $0.role == .stroll }
        #expect(!walkers.isEmpty)
        for _ in 0..<10 {
            run(plaza, seconds: 1)
            let feet = plaza.people.filter { $0.role == .stroll }.map { plaza.onScreen(Vec3($0.at.x, 0, $0.at.y)).y }
            #expect(feet.allSatisfy { $0 > 122 })
        }
    }

    @Test("Every kind of huddl is acted out by the people it asks for, all in view", arguments: PlazaKind.allCases)
    func everyKindIsActedOut(kind: PlazaKind) {
        let plaza = plaza(80)
        plaza.perform(.scene(kind, people: 24))
        run(plaza, seconds: 5)
        let cast = plaza.people.filter { $0.role == .cast }
        #expect(cast.count >= 16)
        let onScreen = cast.map { plaza.onScreen(Vec3($0.at.x, 20, $0.at.y)) }
        #expect(onScreen.allSatisfy { CGRect(x: -10, y: 60, width: 422, height: 350).contains($0) })
    }

    @Test("A long city name takes two lines, so its letters are big enough to read")
    func longNamesBreak() {
        let low = Vec2(-500, -290), high = Vec2(500, 290)
        let long = PlazaLettering("Jacksonville", low: low, high: high, most: 400)
        let short = PlazaLettering("Austin", low: low, high: high, most: 400)
        #expect(long.high.y - long.low.y > (short.high.y - short.low.y) * 1.2)
        #expect(long.low.x > low.x - 40 && long.high.x < high.x + 40)
    }

    @Test("A crowd that is slow to draw moves less smoothly instead of holding up scrolling and typing, and recovers", arguments: [
        (0.001, 60), (0.005, 30), (0.008, 20), (0.014, 12), (0.1, 12)
    ])
    func slowCrowdsGiveWay(seconds: Double, pace: Int) {
        var crowd = PlazaPace()
        // One late frame is no reason to slow down.
        for _ in 0..<60 { crowd.drew(in: 0.001) }
        crowd.drew(in: 0.02)
        #expect(crowd.framesPerSecond == 60)
        for _ in 0..<60 { crowd.drew(in: seconds) }
        #expect(crowd.framesPerSecond == pace)
        for _ in 0..<60 { crowd.drew(in: 0.001) }
        #expect(crowd.framesPerSecond == 60)
        crowd.drew(in: 0.001, savesPower: true)
        #expect(crowd.framesPerSecond == 30, "Low Power Mode and a hot phone draw half as often")
    }

    @Test("You are in the crowd however early you join, and stay when the page makes room for more words")
    func joiningEarly() {
        let plaza = Plaza(people: 80)
        plaza.perform(.scene(.yoga, people: 24))
        plaza.bringYouIn()
        #expect(!plaza.youAreHere, "There is no crowd to join before the page has a size")
        plaza.fit(CGSize(width: 402, height: 874), stage: CGRect(x: 10, y: 78, width: 382, height: 470))
        plaza.settle()
        #expect(plaza.youAreHere)
        plaza.fit(CGSize(width: 402, height: 874), stage: CGRect(x: 10, y: 78, width: 382, height: 430))
        plaza.settle()
        #expect(plaza.youAreHere)
        plaza.sendYouAway()
        plaza.fit(CGSize(width: 402, height: 874), stage: CGRect(x: 10, y: 78, width: 382, height: 400))
        #expect(!plaza.youAreHere)
    }

    @Test("When nobody has started something you are alone, until people come over")
    func peopleComeOver() {
        let plaza = plaza()
        plaza.perform(.alone)
        #expect(plaza.youAreHere)
        run(plaza, seconds: 5)
        let near = plaza.people.count { simd_distance($0.at, plaza.you.at) < 90 }
        #expect(near >= 8)
    }

    @Test("Tapping the plaza brings you to that spot")
    func youRunToYourFinger() {
        let plaza = plaza()
        plaza.perform(.word("hi"))
        run(plaza, seconds: 1)
        let spot = CGPoint(x: 300, y: 330)
        plaza.bringYou(to: spot)
        run(plaza, seconds: 4)
        let you = plaza.onScreen(Vec3(plaza.you.at.x, 0, plaza.you.at.y))
        #expect(hypot(you.x - spot.x, you.y - spot.y) < 12)
    }

    @Test("The words over the plaza say what was found", arguments: [
        ("", false, 179, "What are you into?"), ("coffee", true, nil, "Looking for “coffee”"), ("coffee", false, 12, "12 huddlz for “coffee”"),
        ("coffee", false, 1, "One huddl for “coffee”"), ("ferret yoga", false, 0, "No “ferret yoga” huddlz yet.")
    ] as [(String, Bool, Int?, String)])
    func headlineSaysWhatWasFound(words: String, isLooking: Bool, found: Int?, headline: String) {
        #expect(DiscoverStage(words: words, isLooking: isLooking, found: found).headline == headline)
    }

    @Test("The crowd spells a search, then does it, or waits alone when there is none")
    func crowdFollowsTheSearch() {
        var stage = DiscoverStage(words: "salsa", isLooking: true)
        #expect(stage.show == .word("salsa"))
        stage.isLooking = false
        stage.found = 3
        #expect(stage.show == .word("salsa"))
        stage.beat = 1
        #expect(stage.show == .scene(.dance, people: 24))
        stage.found = 0
        #expect(stage.show == .alone)
    }

    @Test("Picking a place puts its name on the plaza, until you search for something", arguments: [
        ("Austin, TX, United States", "Austin"), ("Current location", "near you")
    ])
    func crowdSpellsYourPlace(name: String, word: String) {
        let place = DiscoveryPlace(name: name, latitude: 30, longitude: -97, timeZone: nil)
        var stage = DiscoverStage(place: place, found: 4)
        #expect(stage.headline == "What’s on nearby?")
        #expect(stage.show == .word(word))
        stage.words = "chess"
        #expect(stage.headline == "4 huddlz for “chess”")
        #expect(stage.show == .word("chess"))
    }

    @Test("A place with nothing on says so, and you wait there alone")
    func emptyPlace() {
        let place = DiscoveryPlace(name: "Marfa, TX, United States", latitude: 30, longitude: -104, timeZone: nil)
        var stage = DiscoverStage(place: place, found: 0)
        #expect(stage.headline == "Nothing nearby yet.")
        #expect(stage.show == .word("Marfa"))
        stage.beat = 1
        #expect(stage.show == .alone)
    }

    @Test("A very long search is cut short in the headline")
    func longSearchesAreCutShort() {
        let stage = DiscoverStage(words: "underwater basket weaving for beginners and friends", found: 0)
        #expect(stage.headline == "No “underwater basket…” huddlz yet.")
    }

    @Test("When filters hide everything, the words blame the filters, not the neighborhood")
    func filtersAreToBlame() {
        #expect(DiscoverStage(words: "salsa", isNarrowed: true, found: 0).headline == "No “salsa” with these filters.")
        #expect(DiscoverStage(isNarrowed: true, found: 0).headline == "Nothing with these filters.")
        #expect(DiscoverStage(words: "salsa", isNarrowed: true, found: 2).headline == "2 huddlz for “salsa”")
    }

    @Test("VoiceOver hears what the crowd is doing")
    func crowdIsDescribed() {
        var stage = DiscoverStage(found: 4, kinds: [.dance])
        #expect(stage.spoken == "A crowd of people spelling “huddlz”")
        stage.beat = 1
        #expect(stage.spoken == "A crowd of people dancing")
        #expect(DiscoverStage(words: "ferret yoga", found: 0, beat: 1).spoken == "You, on your own, until people come over")
    }

    @Test("When nothing matches, the advice names only what could be hiding something")
    func advice() {
        var query = DiscoveryQuery()
        #expect(query.advice == "Check back soon.")
        query.place = DiscoveryPlace(name: "Jacksonville, FL, United States", latitude: 30.3, longitude: -81.7, timeZone: nil)
        #expect(query.advice == "Try a wider distance.")
        query.dates = .thisWeek
        query.eventType = .virtual
        #expect(query.advice == "Try any day or any type.", "Distance never hides an online huddl")
    }
}
