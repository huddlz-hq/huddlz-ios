import Foundation

/// The house a group lives in. Its shape and paint come from the group's id, the same way the website
/// picks them, so a group has the same house everywhere.
nonisolated struct HousePlan: Equatable, Sendable {
    enum Shape: Int, CaseIterable, Sendable { case gable, shop, tall, barn, cottage, cabin }

    struct Paint: Equatable, Sendable { let wall, roof, trim: UInt32 }

    static let paints = [
        Paint(wall: 0x3A5AF0, roof: 0x1A2A86, trim: 0xFFFFFF),
        Paint(wall: 0xFF4B3E, roof: 0x8F1710, trim: 0xFFFFFF),
        Paint(wall: 0x0F8F60, roof: 0x06412B, trim: 0xFFFFFF),
        Paint(wall: 0xFF8A1F, roof: 0x7D3200, trim: 0xFFFFFF),
        Paint(wall: 0xFF7AB8, roof: 0x961C58, trim: 0xFFFFFF),
        Paint(wall: 0x9A66F5, roof: 0x43208F, trim: 0xFFFFFF),
        Paint(wall: 0xFFFAF0, roof: 0x1F5FBF, trim: 0xFFD21F),
    ]

    let shape: Shape
    let paint: Paint

    init(groupID: String) {
        shape = Shape.allCases[ErlangHash.pick(groupID, of: Shape.allCases.count)]
        paint = Self.paints[ErlangHash.pick(groupID, of: Self.paints.count)]
    }
}

/// The server's `:erlang.phash2({id, count}, count)`, for the two kinds of term it is used with here.
nonisolated enum ErlangHash {
    static func pick(_ id: String, of count: Int) -> Int {
        var hash = mix(constant(9) &+ 2, constant(9), 0)
        hash = block(Array(id.utf8), constant(13) &+ hash)
        hash = mix(constant(1) &+ UInt32(count), constant(1), hash)
        return Int(hash % UInt32(count))
    }

    private static func constant(_ n: UInt32) -> UInt32 { 0x9E37_79B9 &* n }

    private static func mix(_ a: UInt32, _ b: UInt32, _ c: UInt32) -> UInt32 {
        var (a, b, c) = (a, b, c)
        stir(&a, &b, &c)
        return c
    }

    private static func stir(_ a: inout UInt32, _ b: inout UInt32, _ c: inout UInt32) {
        a = (a &- b &- c) ^ (c >> 13)
        b = (b &- c &- a) ^ (a << 8)
        c = (c &- a &- b) ^ (b >> 13)
        a = (a &- b &- c) ^ (c >> 12)
        b = (b &- c &- a) ^ (a << 16)
        c = (c &- a &- b) ^ (b >> 5)
        a = (a &- b &- c) ^ (c >> 3)
        b = (b &- c &- a) ^ (a << 10)
        c = (c &- a &- b) ^ (b >> 15)
    }

    /// Bob Jenkins' hash of a run of bytes, which Erlang uses for strings.
    private static func block(_ bytes: [UInt8], _ seed: UInt32) -> UInt32 {
        var (a, b, c) = (constant(1), constant(1), seed)
        func word(_ i: Int, _ count: Int = 4) -> UInt32 {
            (0..<count).reduce(0) { $0 | UInt32(bytes[i + $1]) << UInt32(8 * $1) }
        }
        var at = 0
        while bytes.count - at >= 12 {
            a = a &+ word(at)
            b = b &+ word(at + 4)
            c = c &+ word(at + 8)
            stir(&a, &b, &c)
            at += 12
        }
        let left = bytes.count - at
        c = c &+ UInt32(bytes.count)
        if left > 8 { c = c &+ word(at + 8, left - 8) << 8 }
        if left > 4 { b = b &+ word(at + 4, min(left - 4, 4)) }
        if left > 0 { a = a &+ word(at, min(left, 4)) }
        stir(&a, &b, &c)
        return c
    }
}
