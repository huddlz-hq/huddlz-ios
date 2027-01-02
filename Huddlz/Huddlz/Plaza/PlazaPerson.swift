import Foundation
import simd

/// One person in the crowd: where they are, how they stand, and what they wear.
nonisolated struct PlazaPerson {
    enum Role { case cast, stroll, away }

    var at = Vec2.zero
    var velocity = Vec2.zero
    var facing: Float = 0
    var step: Float = 0
    var stride: Float = 0
    var f: Float = 0
    var s: Float = 0
    var sit: Float = 0
    var lie: Float = 0
    var up: Float = 0
    var nod: Float = 0

    /// Which of the plaza's places is held for this person, if any.
    var place: Int?
    var wait: Float = 0
    var role = Role.away
    var heading: Float = 0
    var exit: Float = 0
    /// Whether they have reached their place.
    var arrived = false
    var beat: Float = 0
    var pace: Float = 40
    var shy: Float = 0

    var tall: Float = 1
    var coat = Vec3.zero
    var hair = Vec3.zero
    var skin = Vec3.zero
    var legs = Vec3.zero
    var shoe: Float = 0
    var flare: Float = 0
    var haircut: Float = 0
    var tint: Vec3?

    init() {}

    init(number i: Int, random: inout PlazaRandom) {
        facing = random.angle()
        step = random.unit() * 9
        heading = random.angle()
        beat = random.angle()
        pace = 34 + random.unit() * 26
        shy = random.unit() * 120
        tall = 0.9 + random.unit() * 0.2
        haircut = random.pick([0, 0, 1, 2, 3, 4, 2, 4])
        coat = Self.coats[i % Self.coats.count]
        // Four is a hat, in a coat color.
        hair = haircut == 4 ? Self.coats[i % 7] : random.pick(Self.hairs)
        skin = random.pick(Self.skins)
        legs = Self.trousers[i % Self.trousers.count]
        shoe = i % 3 == 0 ? 0.9 : 0.02
        flare = i % 5 == 2 ? 0.55 : 0
    }

    /// The one in turquoise is you.
    static var you: PlazaPerson {
        var you = PlazaPerson()
        you.coat = PlazaMath.linear(0x18CBD4)
        you.hair = PlazaMath.linear(0x1D1310)
        you.skin = skins[2]
        you.legs = PlazaMath.linear(0x1B1503)
        you.shoe = 0.9
        you.haircut = 3
        you.tall = 1.08
        return you
    }

    private static let coats = [0xFF4B3E, 0x2747D9, 0xFFFFFF, 0x1B1503, 0xFF7AB8, 0x0F7A52, 0x7B45D6, 0xFF8A1F, 0x1B1503, 0x2747D9, 0xFF4B3E].map(PlazaMath.linear)
    private static let hairs = [0x1D1310, 0x3A2417, 0x6B3D1F, 0x1D1310, 0xC9772F, 0xD8D0C4, 0xA63A1E, 0x1D1310].map(PlazaMath.linear)
    private static let skins = [0xF3C7A6, 0xE3A878, 0xC98A5A, 0x8A5636, 0x5B3622].map(PlazaMath.linear)
    private static let trousers = [0x1F2F5C, 0x1B1503, 0x6B4A2F, 0x3D3D46, 0xEFE6D4, 0x7A1F3D].map(PlazaMath.linear)
}
