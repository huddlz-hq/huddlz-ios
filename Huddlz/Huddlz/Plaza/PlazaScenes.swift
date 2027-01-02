import Foundation
import simd

/// The scenes the crowd can act out, one for each kind of huddl. They follow the website's
/// `assets/js/plaza/scenes.mjs`, so a huddl looks the same in both.
nonisolated enum PlazaScenes {
    private static let red: UInt32 = 0xFF4B3E, blue: UInt32 = 0x2747D9, white: UInt32 = 0xFFFFFF, ink: UInt32 = 0x1B1503
    private static let pink: UInt32 = 0xFF7AB8, green: UInt32 = 0x0F7A52, purple: UInt32 = 0x7B45D6, orange: UInt32 = 0xFF8A1F
    private static let wood: UInt32 = 0xB8743A, dark: UInt32 = 0x5B3622
    private static let hues = [red, blue, white, pink, green, purple, orange]
    private static let tau = PlazaMath.tau, down = PlazaMath.down

    static func act(_ kind: PlazaKind, people n: Int, random: inout PlazaRandom) -> PlazaAct {
        switch kind {
        case .chat: chat(n, &random)
        case .run: run(n, &random)
        case .games: games(n, laptops: false, &random)
        case .laptops: games(n, laptops: true, &random)
        case .yoga: yoga(n)
        case .dance: dance(n)
        case .soccer: soccer(n, &random)
        case .music: music(n, &random)
        case .choir: choir(n)
        case .food: food(n, &random)
        case .books: books(n, &random)
        case .knit: knit(n, &random)
        case .dogs: dogs(n, &random)
        case .camp: camp(n, &random)
        case .talk: talk(n, &random)
        case .garden: garden(n, &random)
        case .bike: bike(n, &random)
        case .art: art(n, &random)
        case .hike: hike(n, &random)
        }
    }

    // MARK: Building blocks

    private static func chatter(_ t: Float, _ b: Float) -> Float { max(0, sin(t * 1.1 + b * 3) - 0.5) * 1.5 }
    private static func roomFor(_ n: Int, _ gap: Float = 21, _ least: Float = 26) -> Float { max(least, Float(n) * gap / tau) }
    /// Where person `i` of `n` stands on a circle.
    private static func seat(_ i: Int, _ n: Int) -> Float { (Float(i) + 0.5) / Float(n) * tau + down }

    private static func circle(_ n: Int, _ r: Float, _ random: inout PlazaRandom, extra: ((Float, inout PlazaPose, Int, Float) -> Void)? = nil) -> [PlazaPlace] {
        (0..<n).map { i in
            let b = random.angle(), a0 = seat(i, n)
            return { t, q in
                let u = (a0 - down) / tau - 0.5
                let a = down + tau * (0.5 + u * (1 - 0.7 * q.open / Float(n))) + sin(t * 0.8 + b) * 0.02
                q.x = cos(a) * r
                q.z = sin(a) * r
                q.a = a + .pi + sin(t * 0.5 + b) * 0.35
                q.f = chatter(t, b)
                q.nod = sin(t * 1.7 + b) * 0.08
                extra?(t, &q, i, b)
            }
        }
    }

    /// A spot `d` along an oval track, and the way it runs there.
    private static func along(_ distance: Float, _ straight: Float, _ r: Float) -> (x: Float, z: Float, a: Float) {
        let lap = 4 * straight + tau * r
        var d = distance.truncatingRemainder(dividingBy: lap)
        if d < 0 { d += lap }
        if d < 2 * straight { return (-straight + d, -r, 0) }
        d -= 2 * straight
        if d < .pi * r {
            let a = d / r - .pi / 2
            return (straight + cos(a) * r, sin(a) * r, a + .pi / 2)
        }
        d -= .pi * r
        if d < 2 * straight { return (straight - d, r, .pi) }
        d -= 2 * straight
        let a = d / r + .pi / 2
        return (-straight + cos(a) * r, sin(a) * r, a + .pi / 2)
    }

    // MARK: Scenes

    private static func chat(_ n: Int, _ random: inout PlazaRandom) -> PlazaAct {
        let r = roomFor(n)
        return PlazaAct(r: r + 14, rz: r + 14, people: circle(n, r, &random))
    }

    private static func run(_ n: Int, _ random: inout PlazaRandom) -> PlazaAct {
        let st = 62 + Float(n), lane: Float = 21, lanes = 3, top: Float = 92, t0 = random.unit() * 99
        let people: [PlazaPlace] = (0..<n).map { i in
            let w = i % lanes
            let d = Float(i / lanes) * 30 + Float(w) * 11 + (i > n / 2 ? 190 : 0), v = 66 + Float(w) * 2
            return { t, q in
                let spot = along(d + (t + t0) * v, st, top - (Float(w) + 0.5) * lane)
                (q.x, q.z, q.a) = spot
                q.f = 0.55
                q.pump = true
            }
        }
        var act = PlazaAct(r: st + top, rz: top, people: people)
        act.set.band(st, outer: top, inner: top - Float(lanes) * lane, 0xFF6B52, 0.4)
        for i in 0...lanes { act.set.band(st, outer: top - Float(i) * lane + 0.9, inner: top - Float(i) * lane - 0.9, white, 0.7) }
        act.set.picture(.checks(white, ink, 6), 20, Float(lanes) * lane, -st + 20, 0.9, -top + Float(lanes) * lane / 2)
        return act
    }

    private static func games(_ n: Int, laptops: Bool, _ random: inout PlazaRandom) -> PlazaAct {
        let tables = (n + 3) / 4, columns = Int(ceil(sqrt(Float(tables) * 1.7))), rows = (tables + columns - 1) / columns
        let gap: Float = 88
        let at: [(x: Float, z: Float, turn: Float)] = (0..<tables).map { i in
            let row = i / columns, inRow = min(columns, tables - row * columns)
            return ((Float(i % columns) - Float(inRow - 1) / 2) * gap, (Float(row) - Float(rows - 1) / 2) * gap * 0.92, (random.unit() - 0.5) * 0.5)
        }
        let people: [PlazaPlace] = (0..<n).map { i in
            let c = at[i / 4], here = min(4, n - i / 4 * 4), b = random.angle()
            let a0 = c.turn + Float(i % 4) * tau / Float(here) + (here == 2 ? 0 : .pi / 4)
            return { t, q in
                q.x = c.x + cos(a0) * 29
                q.z = c.z + sin(a0) * 29
                q.a = a0 + .pi
                q.sit = 0.55
                q.f = laptops ? 0.75 + sin(t * 13 + b) * 0.04 : 0.5 + max(0, sin(t * 0.9 + b)) * 0.6
                q.nod = -0.22 + max(0, sin(t * 0.7 + b * 2)) * 0.3
                q.still = true
            }
        }
        var act = PlazaAct(r: Float(max(columns, 1)) * gap / 2 + 8, rz: Float(rows) * gap * 0.46 + 8, people: people)
        for (j, c) in at.enumerated() {
            act.set.can(20, 2.4, white, c.x, 17, c.z)
            act.set.can(2.6, 16, ink, c.x, 8, c.z)
            if laptops {
                for i in 0..<4 {
                    let a = c.turn + Float(i) * tau / 4 + .pi / 4
                    act.set.box(8, 6, 0.8, ink, c.x + cos(a) * 9, 21, c.z + sin(a) * 9, -a + .pi / 2)
                }
            } else {
                act.set.picture(.checks(white, hues[j % 6 == 2 ? 4 : j % 6], 4), 21, 21, c.x, 18.6, c.z, -c.turn)
                for i in 0..<6 {
                    act.set.can(1.2, 3.4, i % 2 == 1 ? ink : red, c.x + (random.unit() - 0.5) * 17, 20, c.z + (random.unit() - 0.5) * 17)
                }
            }
        }
        return act
    }

    private static func yoga(_ n: Int) -> PlazaAct {
        let columns = Int(ceil(sqrt(Float(n) * 1.9))), rows = (n + columns - 1) / columns, gx: Float = 48, gz: Float = 64
        let at: [Vec2] = (0..<n).map { i in
            let row = i / columns, inRow = min(columns, n - row * columns)
            return Vec2((Float(i % columns) - Float(inRow - 1) / 2) * gx, (Float(row) - Float(rows - 1) / 2) * gz)
        }
        let people: [PlazaPlace] = at.map { spot in
            { t, q in
                let w = t * 0.85 - spot.x * 0.002 - spot.y * 0.001, a = sin(w), b = sin(w * 0.5)
                q.x = spot.x
                q.z = spot.y + 6
                q.a = down
                q.s = max(0, a) * 1.65
                q.f = max(0, -a) * 1.1
                q.sit = max(0, b - 0.55) * 2.2
                q.nod = max(0, a) * 0.3
                q.still = true
            }
        }
        var act = PlazaAct(r: Float(columns) * gx / 2 + 6, rz: Float(rows) * gz / 2 + 6, people: people)
        for (i, spot) in at.enumerated() { act.set.box(30, 1, 56, hues[(i * 2 + i / columns * 3) % 6], spot.x, 0.6, spot.y) }
        return act
    }

    private static func dance(_ n: Int) -> PlazaAct {
        let couples = n / 2
        var left = couples, q0: Float = couples > 5 ? 34 : 24
        var rings: [(radius: Float, count: Int)] = []
        while left > 0 {
            let c = min(left, max(3, Int(tau * q0 / 52)))
            rings.append((q0, c))
            left -= c
            q0 += 46
        }
        var people: [PlazaPlace] = []
        for (j, ring) in rings.enumerated() {
            for i in 0..<ring.count {
                for h in [Float(0), .pi] {
                    let way: Float = j % 2 == 1 ? -1 : 1, place = Float(i)
                    people.append { t, q in
                        let a = place / Float(ring.count) * tau + way * t * 14 / ring.radius
                        let w = t * 2.3 * way + place * 1.1 + h
                        let lift = max(0, sin(t * 1.15 + place)), d = 10 + 3 * lift
                        q.x = cos(a) * ring.radius + cos(w) * d
                        q.z = sin(a) * ring.radius + sin(w) * d
                        q.a = w + .pi
                        q.f = 0.9
                        q.s = 0.25 + lift * 0.6
                        q.up = abs(sin(t * 5 + place)) * 2
                    }
                }
            }
        }
        if n % 2 == 1 { people.append { t, q in q.a = t * 1.5; q.s = 1.3 } }
        let r = q0 - 16
        var act = PlazaAct(r: r, rz: r, people: people)
        act.set.disc(r, red, 0, 0, 0.4)
        act.set.disc(r * 0.72, pink, 0, 0, 0.7)
        act.set.disc(r * 0.4, red, 0, 0, 1)
        return act
    }

    private static func soccer(_ n: Int, _ random: inout PlazaRandom) -> PlazaAct {
        let w: Float = 270, h: Float = 160, playing = min(n, 14)
        let ball: (Float) -> Vec2 = { t in Vec2(sin(t * 0.83) * w * 0.34 + sin(t * 2.1) * w * 0.06, sin(t * 1.27 + 1) * h * 0.32) }
        let base: [Vec2] = [[0.07, 0.5], [0.26, 0.25], [0.26, 0.75], [0.36, 0.5], [0.44, 0.2], [0.44, 0.8], [0.18, 0.5]]
        let shirts = [PlazaMath.linear(red), PlazaMath.linear(blue)]
        var people: [PlazaPlace] = (0..<playing).map { i in
            let team = i % 2, home = base[i >> 1], b = random.unit() * 9, pull: Float = i > 1 ? 0.45 : 0.06
            return { t, q in
                let o = ball(t - 0.25 - Float(i % 3) * 0.12)
                let hx = ((team == 1 ? 1 - home.x : home.x) - 0.5) * w, hz = (home.y - 0.5) * h
                q.x = hx + (o.x - hx) * pull + sin(t * 1.3 + b) * 13
                q.z = hz + (o.y - hz) * pull + cos(t * 1.1 + b) * 13
                q.a = atan2(o.y - q.z, o.x - q.x)
                q.f = 0.4
                q.s = 0.15
                q.tint = shirts[team]
                q.pump = true
            }
        }
        for i in playing..<max(n, playing) {
            let x = (Float(i - playing) - Float(n - playing - 1) / 2) * 24, b = random.unit() * 9
            people.append { t, q in
                q.x = x
                q.z = -h / 2 - 18
                q.a = down
                q.s = max(0, sin(t * 2 + b) - 0.5) * 3
            }
        }
        var act = PlazaAct(r: w / 2 + 14, rz: h / 2 + 12, people: people)
        act.set.picture(.pitch, w, h, 0, 0.5, 0)
        for s: Float in [-1, 1] {
            for e: Float in [-1, 1] { act.set.box(2, 26, 2, white, s * w / 2, 13, e * 22) }
            act.set.box(2, 2, 46, white, s * w / 2, 26, 0)
        }
        let football = act.set.ball(5, white, 0, 5, 0)
        act.tick = { t, set in
            let at = ball(t)
            set.props[football].position = Vec3(at.x, 5 + abs(sin(t * 3)) * 9, at.y)
        }
        return act
    }

    private static func music(_ n: Int, _ random: inout PlazaRandom) -> PlazaAct {
        let stage: Float = -78, fans = max(0, n - 4)
        let spots: [(x: Float, z: Float, f: Float, s: Float)] = [(-34, 6, 0.75, 0.3), (0, 14, 0.9, 0.1), (36, 6, 0.75, 0.3), (4, -12, 0.7, 0.35)]
        var people: [PlazaPlace] = (0..<min(4, n)).map { i in
            { t, q in
                let spot = spots[i], k = Float(i)
                q.x = spot.x
                q.z = stage + spot.z
                q.a = down + sin(t * 1.3 + k) * 0.25
                q.f = spot.f + sin(t * 9 + k * 2) * 0.16
                q.s = spot.s
                q.up = 12 + abs(sin(t * 4.6 + k)) * 2
                q.nod = sin(t * 4.6) * 0.15
                q.still = true
            }
        }
        var made = 0, row = 0, far: Float = 0
        while made < fans {
            let radius = 74 + Float(row) * 27, m = min(fans - made, Int(radius * 2 / 23))
            for i in 0..<m {
                let a = down + (Float(i) - Float(m - 1) / 2) * 23 / radius, b = random.angle()
                people.append { t, q in
                    let beat = abs(sin(t * 4.6 + b * 0.25))
                    q.x = cos(a) * radius
                    q.z = stage + sin(a) * radius
                    q.a = a + .pi
                    q.up = beat * 5
                    q.s = b > 2.6 ? 1.35 + sin(t * 4.6 + b) * 0.2 : 0.1
                    q.f = b > 2.6 ? 0.2 : 0.5
                    q.nod = 0.2
                }
            }
            made += m
            far = radius
            row += 1
        }
        var act = PlazaAct(r: max(84, far * 0.86), rz: 100, people: people)
        act.set.box(132, 12, 54, ink, 0, 6, stage)
        act.set.box(132, 3, 54, red, 0, 13, stage)
        for s: Float in [-1, 1] { act.set.box(20, 46, 18, ink, s * 78, 23, stage + 8) }
        act.set.can(10, 14, white, 4, 20, stage - 1)
        act.set.can(6, 8, blue, -10, 22, stage + 1)
        act.set.can(6, 8, blue, 18, 22, stage + 1)
        act.set.can(9, 1, orange, 24, 33, stage - 6)
        act.set.can(0.8, 34, ink, 0, 30, stage + 24)
        act.set.ball(2.4, ink, 0, 47, stage + 24)
        for s: Float in [-34, 36] {
            act.set.ball(7, orange, s, 32, stage + 14, 1, 1.15, 0.35)
            act.set.box(20, 2, 1.6, dark, s + 13, 36, stage + 14, 0.1)
        }
        return act
    }

    private static func choir(_ n: Int) -> PlazaAct {
        let rows = 3, per = max(1, (n - 1 + rows - 1) / rows)
        var people: [PlazaPlace] = [{ t, q in
            q.z = 74
            q.a = -down
            q.f = 0.7 + sin(t * 2.4) * 0.35
            q.s = 0.6 + cos(t * 2.4) * 0.5
        }]
        for i in 0..<max(0, n - 1) {
            let row = i / per, m = min(per, n - 1 - row * per), radius = 92 + Float(row) * 24
            let a = -down + (Float(i % per) - Float(m - 1) / 2) * 23 / radius
            people.append { t, q in
                q.x = cos(a) * radius
                q.z = 74 + sin(a) * radius
                q.a = a + .pi
                q.up = Float(row) * 9
                q.f = 0.65
                q.nod = 0.12 + sin(t * 2.4 + Float(row)) * 0.12
                q.still = true
            }
        }
        var act = PlazaAct(r: Float(per) * 11.5 + 12, rz: 80, people: people)
        for row in 1..<rows {
            for j in -4...4 {
                let radius = 92 + Float(row) * 24, a = -down + Float(j) * Float(per) * 23 / 8 / radius
                act.set.box(Float(per) * 23 / 8 + 4, Float(row) * 9, 24, row % 2 == 1 ? blue : purple, cos(a) * radius, Float(row) * 4.5, 74 + sin(a) * radius, -a - down)
            }
        }
        act.set.can(9, 6, red, 0, 1, 74)
        return act
    }

    private static func food(_ n: Int, _ random: inout PlazaRandom) -> PlazaAct {
        let side = (n + 1) / 2, rows = side > 10 ? 2 : 1, per = (side + rows - 1) / rows, gap: Float = 25, long = Float(per) * gap
        let people: [PlazaPlace] = (0..<n).map { i in
            let row = i / 2 / per, c = Float(i / 2 % per), s: Float = i % 2 == 1 ? 1 : -1, b = random.angle()
            return { t, q in
                let pass = max(0, sin(t * 1.5 - c * 0.5 + Float(row)) - 0.6) * 1.6
                q.x = (c - Float(per - 1) / 2) * gap
                q.z = (Float(row) - Float(rows - 1) / 2) * 96 + s * 29
                q.a = -s * down + sin(t * 0.8 + b) * 0.45
                q.sit = 0.55
                q.f = 0.4 + pass
                q.still = true
            }
        }
        var act = PlazaAct(r: long / 2 + 14, rz: Float(rows) * 48 + 6, people: people)
        for row in 0..<rows {
            let z = (Float(row) - Float(rows - 1) / 2) * 96
            act.set.box(long + 8, 2.4, 32, white, 0, 17, z)
            for s: Float in [-1, 1] {
                act.set.box(3, 16, 26, wood, s * long * 0.42, 8, z)
                act.set.box(long, 2.4, 9, wood, 0, 6.4, z + s * 29)
            }
            for c in 0..<per {
                let x = (Float(c) - Float(per - 1) / 2) * gap
                for s in [0, 1] {
                    let zz = z + (s == 1 ? 9 : -9)
                    act.set.can(6, 0.8, [0xBFE9FF, 0xFFB4CB, 0xFFE28A][(c + s) % 3], x, 18.8, zz)
                    act.set.ball(2.6, [red, green, orange][(c + s) % 3], x, 20, zz, 1, 0.6, 1)
                }
                if c % 3 == 1 { act.set.can(5, 4, blue, x + gap / 2, 20, z) } else if c % 3 == 2 { act.set.can(1.6, 9, green, x + gap / 2, 23, z) }
            }
        }
        return act
    }

    private static func books(_ n: Int, _ random: inout PlazaRandom) -> PlazaAct {
        let r = roomFor(n, 27, 36)
        var act = PlazaAct(r: r + 16, rz: r + 16, people: circle(n, r, &random) { t, q, i, b in
            q.sit = 0.92
            q.f = 0.72
            q.a = seat(i, n) + .pi
            q.nod = -0.28 + max(0, sin(t * 0.6 + b)) * 0.5
            q.still = true
        })
        for i in 0..<n {
            let a = seat(i, n), x = cos(a) * (r - 16), z = sin(a) * (r - 16)
            act.set.can(13, 5, hues[i * 3 % 7], cos(a) * r, 2.5, sin(a) * r)
            for s: Float in [-1, 1] {
                let page = act.set.box(5, 0.9, 7, white, x - sin(a) * s * 2.4, 19, z + cos(a) * s * 2.4, -a)
                act.set.props[page].rotation.z = 0.1
            }
        }
        for i in 0..<6 { act.set.box(15, 4, 11, hues[i], 0, 2 + Float(i) * 4, 0, Float(i) * 0.7) }
        return act
    }

    private static func knit(_ n: Int, _ random: inout PlazaRandom) -> PlazaAct {
        let r = roomFor(n, 27, 36)
        var act = PlazaAct(r: r + 16, rz: r + 16, people: circle(n, r, &random) { t, q, i, b in
            q.sit = 0.92
            q.a = seat(i, n) + .pi
            q.f = 0.8 + sin(t * 9 + b) * 0.05
            q.nod = -0.2 + max(0, sin(t * 0.6 + b)) * 0.4
            q.still = true
        })
        for i in 0..<n { act.set.can(13, 5, hues[(i * 3 + 1) % 7], cos(seat(i, n)) * r, 2.5, sin(seat(i, n)) * r) }
        for i in 0..<7 { act.set.ball(6, hues[i], cos(Float(i) * 2.4) * (4 + Float(i) * 2), 6, sin(Float(i) * 2.4) * (4 + Float(i) * 2)) }
        // One long striped scarf, in everybody's lap.
        let scarf = act.set.node(), stitches = 48
        for i in 0..<stitches {
            let a = Float(i) / Float(stitches) * tau
            act.set.box(tau * (r - 15) / Float(stitches) + 1, 3.4, 11, [red, white, blue, white, pink, white, green, white][i % 8], cos(a) * (r - 15), 17, sin(a) * (r - 15), -a - down, on: scarf)
        }
        act.tick = { t, set in set.nodes[scarf].rotation.y = t * 0.12 }
        return act
    }

    private static func dogs(_ n: Int, _ random: inout PlazaRandom) -> PlazaAct {
        let r = roomFor(n, 30, 62), m = max(4, Int((Float(n) * 0.8).rounded()))
        var act = PlazaAct(r: r + 14, rz: r + 14, people: circle(n, r, &random) { t, q, _, b in q.f = max(0, sin(t * 0.9 + b)) * 1.3 })
        struct Dog { var node: Int; var v: Float; var b: Float; var m: Float }
        let dogs: [Dog] = (0..<m).map { i in
            let dog = act.set.node(), c: UInt32 = [wood, white, ink, 0xC9772F, 0xE6E0D6][i % 5]
            act.set.box(16, 7, 7.4, c, 0, 9, 0, on: dog)
            act.set.box(8, 7, 7, c, 11, 14, 0, on: dog)
            act.set.box(5, 3.4, 4, i % 5 == 2 ? wood : ink, 16, 12.6, 0, on: dog)
            for e: Float in [-1, 1] {
                act.set.box(2, 6, 2.4, i % 5 == 1 ? wood : dark, 10, 15, e * 4, on: dog)
                act.set.box(2.4, 6, 2.4, c, 6, 3, e * 2.4, on: dog)
                act.set.box(2.4, 6, 2.4, c, -6, 3, e * 2.4, on: dog)
            }
            let tail = act.set.box(7, 2.2, 2.2, c, -10, 13, 0, on: dog)
            act.set.props[tail].rotation.z = -0.7
            act.set.nodes[dog].scale = Vec3(repeating: 0.75 + Float(i % 3) * 0.22)
            return Dog(node: dog, v: 0.7 + random.unit() * 0.5, b: random.angle(), m: 1 + Float(i % 2))
        }
        let ball = act.set.ball(4, red, 0, 4, 0)
        let path: (Float, Dog) -> Vec2 = { t, d in
            Vec2(sin(t * d.v + d.b) * (r - 26) * cos(t * d.v * 0.37 + d.b), sin(t * d.v * d.m * 0.7 + d.b * 2) * (r - 26))
        }
        act.tick = { t, set in
            for dog in dogs {
                let now = path(t, dog), next = path(t + 0.05, dog)
                set.nodes[dog.node].position = Vec3(now.x, abs(sin(t * 9 + dog.b)) * 5, now.y)
                set.nodes[dog.node].rotation = Vec3(0, -atan2(next.y - now.y, next.x - now.x), sin(t * 9 + dog.b) * 0.12)
            }
            let lead = path(t + 0.25, dogs[0])
            set.props[ball].position = Vec3(lead.x, 4 + abs(sin(t * 4)) * 16, lead.y)
        }
        return act
    }

    private static func camp(_ n: Int, _ random: inout PlazaRandom) -> PlazaAct {
        let r = roomFor(n, 27, 46)
        var act = PlazaAct(r: r + 30, rz: r + 30, glow: 1.5, people: circle(n, r, &random) { t, q, i, b in
            q.sit = 0.72
            q.a = seat(i, n) + .pi
            q.f = 0.3 + chatter(t, b)
            q.nod = max(0, sin(t * 0.35 + b)) * 0.7
            q.still = true
        })
        for i in 0..<5 {
            let a = Float(i) * 1.26, log = act.set.can(2.4, 22, dark, cos(a) * 5, 5, sin(a) * 5)
            act.set.props[log].rotation = Vec3(0.9 * cos(a), 0, 0.9 * sin(a))
        }
        for i in 0..<9 { act.set.ball(3.6, 0x8D8D94, cos(Float(i) * 0.7) * 15, 2, sin(Float(i) * 0.7) * 15, 1, 0.8, 1) }
        let tall: [Float] = [26, 20, 12]
        let flames = zip([(9, 0xFF5A1F), (6, 0xFFB31A), (3.4, 0xFFF2B0)] as [(Float, UInt32)], tall).map { flame, h in
            let i = act.set.add(.cone, flame.1, Vec3(0, h / 2 + 3, 0), Vec3(flame.0, h, flame.0))
            act.set.props[i].unlit = true
            return i
        }
        for i in stride(from: 0, to: n, by: 2) {
            let a = Float(i + 1) / Float(n) * tau + down, log = act.set.can(4.6, 44, wood, cos(a) * r, 5, sin(a) * r)
            act.set.props[log].rotation = Vec3(.pi / 2, 0, a)
        }
        for (a, c) in [(-0.9, red), (-1.57, blue), (-2.24, orange)] as [(Float, UInt32)] {
            act.set.add(.tent, c, Vec3(cos(a) * (r + 52), 17, sin(a) * (r + 52)), Vec3(30, 34, 30), turn: .pi / 4)
        }
        act.tick = { t, set in
            for (i, flame) in flames.enumerated() {
                set.props[flame].scale.y = tall[i] * (1 + sin(t * (11 + Float(i) * 3)) * 0.14)
                set.props[flame].position.x = sin(t * 7 + Float(i)) * 1.2
            }
        }
        return act
    }

    private static func talk(_ n: Int, _ random: inout PlazaRandom) -> PlazaAct {
        let g = max(1, Int((Float(n) / 3).rounded()))
        let at: [Vec2] = (0..<g).map { i in
            let a = Float(i) / Float(g) * tau + 0.5
            return g == 1 ? .zero : Vec2(cos(a) * Float(g) * 13, sin(a) * Float(g) * 11)
        }
        let people: [PlazaPlace] = (0..<n).map { i in
            let c = at[i % g], m = (n - i % g + g - 1) / g, a = Float(i / g) / Float(m) * tau + Float(i % g), b = random.angle()
            return { t, q in
                q.x = c.x + cos(a) * 17
                q.z = c.y + sin(a) * 17
                q.a = a + .pi
                q.f = chatter(t, b) * 1.2
                q.s = chatter(t + 1, b) * 0.4
                q.nod = sin(t * 2 + b) * 0.12
            }
        }
        let r = g == 1 ? 32 : Float(g) * 13 + 34, words = ["¡Hola!", "Bonjour", "Ciao", "こんにちは", "Olá", "Hallo", "안녕", "Salut"]
        var act = PlazaAct(r: r, rz: r, people: people)
        for (i, c) in at.enumerated() {
            let bubble = PlazaPicture.bubble(words[i % words.count], [white, blue, red][i % 3], i % 3 == 0 ? ink : white)
            act.set.decals.append(PlazaSet.Decal(picture: bubble, size: Vec2(48, 24), position: Vec3(c.x + 12, 66, c.y), turn: 0, standing: true))
        }
        act.tick = { t, set in
            for i in set.decals.indices { set.decals[i].grown = PlazaMath.clamp(sin(t * 0.9 + Float(i) * 1.9) * 3 + 0.6, 0, 1) }
        }
        return act
    }

    private static func garden(_ n: Int, _ random: inout PlazaRandom) -> PlazaAct {
        let beds = max(2, (n + 5) / 6), gap: Float = 66, w: Float = 120
        let people: [PlazaPlace] = (0..<n).map { i in
            let b = Float(i % beds), s: Float = i / beds % 2 == 1 ? 1 : -1, c = random.angle()
            let x = Float(i / beds / 2 - 1) * 40 + (random.unit() - 0.5) * 10
            return { t, q in
                q.x = x
                q.z = (b - Float(beds - 1) / 2) * gap + s * 25
                q.a = -s * down
                q.sit = 0.5 + sin(t * 0.8 + c) * 0.12
                q.f = 0.75 + sin(t * 2.4 + c) * 0.25
                q.nod = -0.35
                q.still = true
            }
        }
        var act = PlazaAct(r: w / 2 + 18, rz: Float(beds) * gap / 2 + 4, people: people)
        var flowers: [(node: Int, beat: Float)] = []
        for b in 0..<beds {
            let z = (Float(b) - Float(beds - 1) / 2) * gap
            act.set.box(w, 7, 24, wood, 0, 3.5, z)
            act.set.box(w - 6, 2, 19, dark, 0, 7, z)
            for i in 0..<9 {
                for s: Float in [-5, 5] {
                    let flower = act.set.node(at: Vec3(Float(i - 4) * 12.6, 8, z + s))
                    act.set.can(0.8, 12, green, 0, 6, 0, on: flower)
                    act.set.ball(4, [red, pink, white, orange, purple][(b * 2 + i) % 5], 0, 14, 0, 1, 0.8, 1, on: flower)
                    act.set.ball(1.7, 0xFFD21F, 0, 16.4, 0, on: flower)
                    flowers.append((flower, Float(i) * 0.5 + Float(b) + s))
                }
            }
        }
        act.tick = { [flowers] t, set in
            for (node, beat) in flowers {
                set.nodes[node].scale = Vec3(repeating: 0.82 + sin(t * 0.8 - beat) * 0.24)
                set.nodes[node].rotation.z = sin(t * 1.4 + beat) * 0.1
            }
        }
        return act
    }

    private static func bike(_ n: Int, _ random: inout PlazaRandom) -> PlazaAct {
        let st = 70 + Float(n) * 2, r: Float = 78, t0 = random.unit() * 99
        let ride: (Int, Float) -> (x: Float, z: Float, a: Float) = { i, t in
            along(Float(i) * 44 + Float(i % 2) * 12 + (t + t0) * 92, st, r - Float(i % 2) * 26)
        }
        let people: [PlazaPlace] = (0..<n).map { i in
            { t, q in
                (q.x, q.z, q.a) = ride(i, t)
                q.f = 0.8
                q.sit = 0.35
                q.up = 13
                q.pump = true
            }
        }
        var act = PlazaAct(r: st + r + 8, rz: r + 8, people: people)
        act.set.band(st, outer: r + 15, inner: r - 42, 0x4A4F63, 0.4)
        for i in 0..<26 {
            let mark = along(Float(i) / 26 * (4 * st + tau * (r - 13)), st, r - 13)
            act.set.box(12, 0.4, 1.8, white, mark.x, 0.8, mark.z, -mark.a)
        }
        let bikes = (0..<n).map { i in
            let bike = act.set.node(), c = hues[i % 7]
            for x: Float in [-13, 13] { act.set.add(.wheel, ink, Vec3(x, 9, 0), Vec3(repeating: 1), on: bike) }
            act.set.box(24, 2, 2, c, 0, 15, 0, on: bike)
            act.set.box(2, 12, 2, c, 11, 18, 0, on: bike)
            act.set.box(2, 2, 12, ink, 10, 25, 0, on: bike)
            return bike
        }
        act.tick = { t, set in
            for (i, bike) in bikes.enumerated() {
                let at = ride(i, t)
                set.nodes[bike].position = Vec3(at.x, 0, at.z)
                set.nodes[bike].rotation.y = -at.a
            }
        }
        return act
    }

    private static func art(_ n: Int, _ random: inout PlazaRandom) -> PlazaAct {
        let r = roomFor(n, 34, 62)
        var act = PlazaAct(r: r + 16, rz: r + 16, people: circle(n, r, &random) { t, q, i, b in
            q.a = seat(i, n) + .pi
            q.f = 0.95 + sin(t * 3 + b) * 0.22
            q.s = 0.12
            q.nod = sin(t * 0.9 + b) * 0.25
            q.still = true
        })
        for i in 0..<n {
            let a = seat(i, n), easel = act.set.node(at: Vec3(cos(a) * (r - 19), 0, sin(a) * (r - 19)))
            act.set.nodes[easel].rotation.y = .pi / 2 - a
            act.set.box(2, 34, 2, wood, -8, 16, 0, on: easel)
            act.set.box(2, 34, 2, wood, 8, 16, 0, on: easel)
            act.set.box(24, 26, 1.6, white, 0, 28, 1, on: easel)
            for j in 0..<4 {
                act.set.ball(3 + random.unit() * 3, hues[(i + j) % 7], (random.unit() - 0.5) * 14, 28 + (random.unit() - 0.5) * 14, 2, 1, 1, 0.15, on: easel)
            }
        }
        act.set.can(15, 18, white, 0, 9, 0)
        act.set.can(6, 18, blue, 0, 27, 0)
        for i in 0..<7 { act.set.ball(5, [red, pink, orange][i % 3], cos(Float(i)) * 7, 42 + Float(i % 3) * 4, sin(Float(i) * 1.7) * 7) }
        return act
    }

    private static func hike(_ n: Int, _ random: inout PlazaRandom) -> PlazaAct {
        let st: Float = 70, r: Float = 88, t0 = random.unit() * 99
        let people: [PlazaPlace] = (0..<n).map { i in
            { t, q in
                (q.x, q.z, q.a) = along(Float(i) * 27 + (t + t0) * 40, st, r + sin(Float(i) * 0.9) * 3)
                q.f = 0.25
                q.pump = true
            }
        }
        var act = PlazaAct(r: st + r + 14, rz: r + 14, people: people)
        act.set.band(st, outer: r + 12, inner: r - 12, 0xE9B778, 0.4)
        act.set.disc(62, 0x2BAB70, 0, 0, 0.5)
        for (x, z, size) in [(-62, -14, 22), (-20, 14, 27), (30, -20, 24), (66, 16, 20), (4, -36, 18), (-44, 34, 15)] as [(Float, Float, Float)] {
            act.set.tree(size, x, z, 30)
        }
        for (x, z) in [(-90, 20), (92, -18), (40, 34)] as [(Float, Float)] { act.set.ball(9, 0x9A9AA2, x, 4, z, 1.2, 0.8, 1) }
        return act
    }
}
