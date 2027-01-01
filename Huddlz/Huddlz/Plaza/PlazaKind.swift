import Foundation

/// What a huddl is about, judged by the words in its title and its group's name.
/// The website's plaza uses the same lists, so a huddl is acted out the same way in both.
enum PlazaKind: String, CaseIterable, Sendable {
    case dance, games, run, yoga, soccer, music, choir, food, books, dogs, camp, talk, garden, bike, art, hike, knit, laptops
    case chat

    /// "danc*" is any word that starts that way; the rest are whole words, or their plurals.
    private var words: String {
        switch self {
        case .dance: "danc* salsa swing bachata tango ballroom ballet zumba"
        case .games: "game gaming board tabletop chess catan card poker mahjong trivia puzzle crossword d&d dungeon rpg warhammer"
        case .run: "run running runner jog jogging 5k 10k marathon sprint triathlon"
        case .yoga: "yoga stretch stretching pilates breathwork meditat* mindful* wellness"
        case .soccer: "soccer football futsal basketball volleyball frisbee tennis pickleball rugby cricket baseball softball hockey badminton"
        case .music: "music concert band gig dj jazz vinyl karaoke comedy mic jam guitar ukulele"
        case .choir: "choir sing singing singalong singer shanty chorus gospel"
        case .food: "food potluck cook* dinner supper brunch lunch breakfast bake baking bread pizza taco dumpling bbq barbecue wine beer tasting coffee"
        case .books: "book read reading reader literature novel poetry zine"
        case .dogs: "dog puppy puppies pup pet"
        case .camp: "camp camping campfire stargaz* astronom* bonfire"
        case .talk: "language spanish french german italian japanese korean portuguese mandarin arabic conversation intercambio"
        case .garden: "garden* plant planting seed flower compost* allotment"
        case .bike: "bike biking cycl*"
        case .art: "art artist draw drawing paint* sketch* watercolo* pottery ceramic craft crafting photo* collage"
        case .hike: "hike hiking hiker walk walking trail climb* boulder* mountain nature cleanup"
        case .knit: "knit* crochet* yarn sewing quilt* embroider*"
        case .laptops: "code coding coder program* hack* software startup tech technology elixir python javascript rust ai writing write writer swift ruby node otp"
        case .chat: ""
        }
    }

    private static let vocabulary: [(kind: PlazaKind, whole: Set<String>, starts: [String])] = allCases.compactMap { kind in
        let stems = kind.words.split(separator: " ").map(String.init)
        guard !stems.isEmpty else { return nil }
        let whole = stems.filter { !$0.hasSuffix("*") }
        return (kind, Set(whole + whole.map { $0 + "s" }), stems.filter { $0.hasSuffix("*") }.map { String($0.dropLast()) })
    }

    private static func wordsIn(_ text: String) -> [String] {
        text.lowercased().split { !($0.isLetter || $0.isNumber || $0 == "&") }.map(String.init)
    }

    /// The best match, or nil when the words say nothing about it.
    static func about(_ title: String, group: String = "") -> PlazaKind? {
        let titleWords = wordsIn(title), groupWords = wordsIn(group)
        var best: PlazaKind?
        var most = 0
        for (kind, whole, starts) in vocabulary {
            let matches = { (word: String) in whole.contains(word) || starts.contains { word.hasPrefix($0) } }
            let points = titleWords.count(where: matches) * 3 + groupWords.count(where: matches)
            if points > most { best = kind; most = points }
        }
        return best
    }

    /// "A crowd of people dancing".
    var spoken: String {
        switch self {
        case .dance: "dancing"
        case .games: "playing board games"
        case .run: "out for a run"
        case .yoga: "doing yoga"
        case .soccer: "playing soccer"
        case .music: "watching a band"
        case .choir: "singing together"
        case .food: "sharing a meal"
        case .books: "reading together"
        case .dogs: "with their dogs"
        case .camp: "around a campfire"
        case .talk: "practicing a language"
        case .garden: "gardening"
        case .bike: "out on their bikes"
        case .art: "painting"
        case .hike: "out for a hike"
        case .knit: "knitting"
        case .laptops: "coding together"
        case .chat: "chatting"
        }
    }

    /// Roughly how many people it takes to look like what it is.
    var usualCrowd: Int {
        switch self {
        case .music: 46
        case .dance: 36
        case .food: 32
        case .yoga: 28
        case .choir: 25
        case .run: 22
        case .talk: 21
        default: 16
        }
    }
}
