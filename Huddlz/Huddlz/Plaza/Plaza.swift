import CoreGraphics
import Foundation
import simd

/// A crowd on a patch of ground. Tell it what to do (spell a word, act out a huddl) and it runs
/// there, a frame at a time. It only keeps score; `PlazaView` draws it.
@MainActor
final class Plaza {
    enum Show: Equatable {
        /// Spelled by the crowd, seen from above.
        case word(String)
        /// One circle of people doing something.
        case scene(PlazaKind, people: Int)
        /// You, alone, with people coming over.
        case alone
    }

    /// A circle of people and the things around them.
    struct Circle: Identifiable {
        let id = UUID()
        var act: PlazaAct
        var bornAt: Float
        var leftAt: Float?
        var open: Float = 0
        var greet: Float = 0
    }

    struct Camera: Equatable {
        var x: Float = 0
        var y: Float = 0
        var z: Float = 0
        var distance: Float = 1000
        var tilt: Float = 0.34
        var yaw: Float = 0
        var lift: Float = 0
    }

    private(set) var people: [PlazaPerson] = []
    private(set) var you = PlazaPerson.you
    private(set) var youAreHere = false
    private(set) var circle: Circle?
    private(set) var leaving: [Circle] = []
    private(set) var camera = Camera()
    private(set) var time: Float = 0
    private(set) var show: Show?
    /// Trees and lamps around the plaza.
    private(set) var decor = PlazaSet()
    private(set) var lamps: [Vec2] = []

    var hour = PlazaHour.day { didSet { if size.width <= 1 { look = .at(hour) } } }
    private(set) var look = PlazaLook.day
    /// Close and low, for a scene worth looking at; the usual view is higher.
    var isCloseUp = false { didSet { if oldValue != isCloseUp { frameShow() } } }
    /// A little "you" over your head.
    var showsYourTag = true
    /// Room for everyone to let you in, with waves.
    var welcomesYou = false

    /// The view in points, and the part of it where things happen.
    private(set) var size = CGSize(width: 1, height: 1)
    /// You asked to join before there was a circle to join.
    private var isComing = false
    private var stage = CGRect(x: 0, y: 0, width: 1, height: 1)
    /// Points per unit of ground when seen from above; someone is about 46 units tall.
    let scale: Float
    /// Half the ground in view, seen from above.
    var reach: Float { max(ground.x, ground.y) / 2 }
    private var ground: Vec2 { Vec2(Float(size.width), Float(size.height)) / scale }

    private var places: [PlazaPlace] = []
    private var block: (low: Vec2, high: Vec2)?
    /// Walkers stay below this line, clear of whatever is written above the stage.
    private var keepBelow = -Float.infinity
    private var aim = Camera()
    private var speed = Camera(distance: 0, tilt: 0)
    private var ease: Float = 0.8
    private var drift: Float = 0
    private var cheering: Float = 0
    private var joy: Float = 0
    private var youGoal: (at: Vec2, facing: Float)?
    private var youArrivedAt: Float?
    private var random: PlazaRandom
    private let strollers: Int
    /// Counts your comings and goings, so a still picture knows to be taken again.
    private(set) var comings = 0

    static let fieldOfView: Float = 30 * .pi / 180
    nonisolated static let halfView = Float(0.2679492) // tan(15°)

    init(people count: Int, strollers: Int = 18, scale: Float = 0.345, seed: UInt64 = 7) {
        random = PlazaRandom(seed: seed)
        self.scale = scale
        self.strollers = strollers
        people = (0..<count).map { PlazaPerson(number: $0, random: &random) }
    }

    // MARK: What the app tells it

    /// Call when the view changes size. `stage` is the part nothing covers, in the view's points.
    func fit(_ size: CGSize, stage: CGRect) {
        guard size.width > 1, size.height > 1, size != self.size || stage != self.stage else { return }
        let first = self.size.width <= 1
        self.size = size
        self.stage = stage
        plant()
        if first { scatter() }
        if let show { stageShow(show) } else { frameShow() }
        if first { camera = aim }
    }

    func perform(_ next: Show) {
        guard next != show else { return }
        show = next
        leave()
        guard size.width > 1 else { return }
        stageShow(next)
    }

    /// Everyone jumps and waves for a moment.
    func cheer(for seconds: Float = 1.1) { cheering = max(cheering, seconds) }

    /// You run to a point in the view.
    func bringYou(to point: CGPoint) {
        guard let spot = groundUnder(point) else { return }
        arrive(from: spot)
        youGoal = (spot, PlazaMath.down)
        youArrivedAt = nil
    }

    /// You run in and take the place people made for you at the front of the circle.
    func bringYouIn() {
        guard let circle else { isComing = true; return }
        isComing = false
        let spot = Vec2(0, circle.act.rz * 0.98)
        youAreHere = true
        comings += 1
        you.at = Vec2(circle.act.r * 0.4, circle.act.rz + 300)
        youGoal = (spot, -PlazaMath.down)
        youArrivedAt = nil
        welcomesYou = true
    }

    func sendYouAway() {
        isComing = false
        leave()
    }

    private func leave() {
        if youAreHere { comings += 1 }
        youAreHere = false
        youGoal = nil
        youArrivedAt = nil
        welcomesYou = false
    }

    private func arrive(from spot: Vec2) {
        guard !youAreHere else { return }
        youAreHere = true
        you.at = spot + Vec2(spot.x < 0 ? -260 : 260, 60)
    }

    // MARK: Where everyone goes

    private func stageShow(_ show: Show) {
        // Making room for more words on the page doesn’t send you home.
        if case .scene = show, welcomesYou, youAreHere { isComing = true }
        if var old = circle {
            old.leftAt = time
            leaving.append(old)
        }
        circle = nil
        block = nil
        leave()
        switch show {
        case .word(let text): spell(text)
        case .scene(let kind, let count):
            gather(PlazaScenes.act(kind, people: count, random: &random))
            if isComing { bringYouIn() }
        case .alone:
            var act = PlazaScenes.act(.chat, people: 16, random: &random)
            act.set = PlazaSet()
            gather(act)
            youAreHere = true
            you.at = Vec2(0, 260)
            youGoal = (.zero, PlazaMath.down)
            welcomesYou = true
        }
        frameShow()
    }

    private func spell(_ text: String) {
        let low = Vec2(Float(stage.minX - size.width / 2), Float(stage.minY - size.height / 2)) / scale
        let high = Vec2(Float(stage.maxX - size.width / 2), Float(stage.maxY - size.height / 2)) / scale
        let word = PlazaLettering(text, low: low, high: high, most: people.count * 95 / 100)
        block = (word.low, word.high)
        // People who left come back in from just outside.
        for i in people.indices where abs(people[i].at.x) > ground.x / 2 + 120 {
            people[i].at = Vec2((people[i].at.x < 0 ? -1 : 1) * (ground.x / 2 + 40 + random.unit() * 80), (random.unit() - 0.5) * ground.y * 0.9)
            people[i].velocity = .zero
        }
        let since = time, across = ground.x
        assign(word.spots.map { spot in
            let beat = random.angle(), at = spot + Vec2(random.unit() - 0.5, random.unit() - 0.5) * 2
            // Once the word stands, a wave of looking up runs through it.
            return { t, q in
                let wave = t - since - 1.5 - (at.x / across + 0.5) * 0.7
                let up = PlazaMath.smooth(wave / 0.4) * (1 - PlazaMath.smooth((wave - 1.7) / 0.5))
                q.x = at.x
                q.z = at.y
                q.a = PlazaMath.down + sin(t * 0.7 + beat) * 0.3
                q.nod = up * 1.05
                q.s = up * (beat > 4.2 ? 1.25 + sin(t * 12 + beat) * 0.25 : 0)
                q.still = true
            }
        })
    }

    private func gather(_ act: PlazaAct) {
        circle = Circle(act: act, bornAt: time + 0.25)
        assign(act.people)
    }

    /// The nearest free person takes each place; the others stroll or leave.
    private func assign(_ next: [PlazaPlace]) {
        places = next
        var free = Array(people.indices)
        for i in free { people[i].place = nil }
        for place in next.indices.shuffled(using: &random) {
            guard !free.isEmpty else { break }
            var pose = PlazaPose()
            next[place](time, &pose)
            let spot = Vec2(pose.x, pose.z)
            var best = 0, shortest = Float.infinity
            for (n, i) in free.enumerated() {
                let d = distance_squared(people[i].at, spot)
                if d < shortest { shortest = d; best = n }
            }
            let i = free[best]
            free.swapAt(best, free.count - 1)
            free.removeLast()
            people[i].place = place
            people[i].wait = random.unit() * 0.16
            people[i].role = .cast
        }
        for (n, i) in free.shuffled(using: &random).enumerated() {
            people[i].role = n < strollers ? .stroll : .away
            people[i].exit = (people[i].at.x < 0 ? -1 : 1) * (ground.x / 2 + 170 + random.unit() * 260)
            people[i].heading = random.angle()
        }
    }

    /// Everyone somewhere on the ground to start with.
    private func scatter() {
        for i in people.indices {
            people[i].at = Vec2((random.unit() - 0.5) * ground.x * 1.1, (random.unit() - 0.5) * ground.y * 1.1)
        }
    }

    /// Everyone at once where they are headed, for a still picture.
    func settle() {
        time += 3
        for i in people.indices {
            guard let place = people[i].place else {
                if people[i].role == .away { people[i].at.x = people[i].exit }
                continue
            }
            var pose = PlazaPose()
            places[place](time, &pose)
            people[i].at = Vec2(pose.x, pose.z)
            people[i].velocity = .zero
            people[i].facing = pose.a
            (people[i].f, people[i].s, people[i].sit, people[i].up, people[i].wait) = (pose.f, pose.s, pose.sit, pose.up, 0)
        }
        if let youGoal { you.at = youGoal.at; you.facing = youGoal.facing }
        circle?.bornAt = time - 2
        leaving = []
        look = .at(hour)
        camera = aim
        for _ in 0..<50 { step(0.03) }
        // No one stands still behind the words above the stage.
        for i in people.indices where people[i].role == .stroll && people[i].at.y < keepBelow { people[i].at.x = people[i].exit }
        camera = aim
    }

    // MARK: The camera

    private func frameShow() {
        guard size.width > 1 else { return }
        let w = Float(size.width), h = Float(size.height)
        let middle = (0.5 - Float(stage.midY) / h)
        guard let act = circle?.act else {
            aim = Camera(distance: ground.y / 2 / Self.halfView * 1.02, tilt: 0.34)
            ease = 0.85
            drift = 0
            return
        }
        let tilt: Float = isCloseUp ? 1.0 : 0.66
        let wide = act.r * 2 + 34, deep = act.rz * 2 * cos(tilt) + 62 * sin(tilt)
        let byWidth = wide / (2 * Self.halfView * w / h) / (Float(stage.width) / w)
        let byDepth = deep / (2 * Self.halfView) / (Float(stage.height) / h)
        aim = Camera(y: 14, distance: PlazaMath.clamp(max(byWidth, byDepth), 300, 2600), tilt: tilt, yaw: isCloseUp ? -0.2 : 0, lift: middle)
        ease = 1.1
        drift = 1
    }

    private func film(_ dt: Float) {
        func settle(_ key: WritableKeyPath<Camera, Float>) {
            let w = 2 / ease, x = w * dt, e = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
            let d = camera[keyPath: key] - aim[keyPath: key], t = (speed[keyPath: key] + w * d) * dt
            speed[keyPath: key] = (speed[keyPath: key] - w * t) * e
            camera[keyPath: key] = aim[keyPath: key] + (d + t) * e
        }
        for key in [\Camera.x, \.y, \.z, \.distance, \.tilt, \.yaw, \.lift] { settle(key) }
    }

    /// Where the camera is and which way is up, with a slow sway.
    var eye: (position: Vec3, target: Vec3, up: Vec3) {
        let low = PlazaMath.smooth(camera.tilt / 0.7)
        let yaw = camera.yaw + sin(time * 0.11) * 0.1 * drift * low
        let x = camera.x + sin(time * 0.09) * 18 * drift * low
        let (st, ct, sy, cy) = (sin(camera.tilt), cos(camera.tilt), sin(yaw), cos(yaw))
        return (Vec3(x + sy * st * camera.distance, camera.y + ct * camera.distance, camera.z + cy * st * camera.distance),
                Vec3(x, camera.y, camera.z), Vec3(-sy * ct, st, -cy * ct))
    }

    var viewProjection: float4x4 {
        let eye = eye, aspect = Float(size.width / max(size.height, 1))
        return PlazaMath.perspective(halfView: Self.halfView, aspect: aspect, near: 10, far: 6000, lift: camera.lift)
            * PlazaMath.look(from: eye.position, at: eye.target, up: eye.up)
    }

    /// The ground under a point in the view.
    func groundUnder(_ point: CGPoint) -> Vec2? {
        let back = viewProjection.inverse
        let x = Float(point.x / size.width) * 2 - 1, y = 1 - Float(point.y / size.height) * 2
        let near = back * Vec4(x, y, 0, 1), far = back * Vec4(x, y, 1, 1)
        let a = Vec3(near.x, near.y, near.z) / near.w, b = Vec3(far.x, far.y, far.z) / far.w
        guard abs(b.y - a.y) > 0.001 else { return nil }
        let t = a.y / (a.y - b.y)
        return t > 0 ? Vec2(a.x + (b.x - a.x) * t, a.z + (b.z - a.z) * t) : nil
    }

    /// Where a spot above the ground shows in the view.
    func onScreen(_ spot: Vec3) -> CGPoint {
        let clip = viewProjection * Vec4(spot.x, spot.y, spot.z, 1)
        return CGPoint(x: CGFloat(clip.x / clip.w + 1) / 2 * size.width, y: CGFloat(1 - clip.y / clip.w) / 2 * size.height)
    }

    /// Where to put your name, when you are on the plaza.
    var yourTag: CGPoint? { youAreHere ? onScreen(Vec3(you.at.x, 58 * you.tall, you.at.y)) : nil }

    // MARK: Movement

    private static let cell: Float = 20
    private var columns = 1, rows = 1
    private var gridLow = Vec2.zero
    private var firstInCell: [Int32] = []
    private var nextInCell: [Int32] = []
    private var cells: [Int32] = []

    func step(_ dt: Float) {
        time += dt
        cheering = max(0, cheering - dt)
        joy += ((cheering > 0 ? 1 : 0) - joy) * (1 - exp(-dt * 6))
        sortIntoCells()
        keepBelow = groundUnder(CGPoint(x: stage.midX, y: stage.minY))?.y ?? -.infinity
        let quick = 1 - exp(-dt * 9), soft = 1 - exp(-dt * 7)
        let open = circle?.open ?? 0, greet = circle?.greet ?? 0, act = circle?.act
        let waving = youAreHere && youArrivedAt.map { time - $0 < 2.4 } ?? false

        people.withUnsafeMutableBufferPointer { crowd in
            for i in 0..<crowd.count {
                var p = crowd[i]
                var want = Want()
                var pose = PlazaPose()
                if p.wait > 0 { p.wait -= dt }
                if let place = p.place, p.wait <= 0 {
                    pose.open = open
                    places[place](time, &pose)
                    if greet > 0.05, !pose.pump {
                        pose.f *= 1 - greet
                        pose.s = max(pose.s, greet * (1.1 + sin(time * 11 + pose.x) * 0.3))
                    }
                    headForPlace(&p, pose, &want)
                } else if p.role == .away {
                    leave(&p, &want)
                } else {
                    stroll(&p, dt, act, &want)
                }
                keepApart(p, i, crowd, &want)
                if youAreHere { greetYou(p, &want) }
                move(&p, pose, want, dt, quick, soft)
                crowd[i] = p
            }
        }
        moveYou(dt, quick, soft, waving)
        if circle != nil {
            circle!.open += ((welcomesYou ? 1 : 0) - circle!.open) * soft
            circle!.greet += ((welcomesYou && waving ? 1 : 0) - circle!.greet) * soft
            let t = time
            circle!.act.tick?(t, &circle!.act.set)
        }
        leaving.removeAll { time - ($0.leftAt ?? 0) > 0.3 }
        look.drift(to: .at(hour), 1 - exp(-dt * 3))
        film(dt)
    }

    /// Things pop in, and shrink away when the circle breaks up.
    func growth(of circle: Circle) -> Float {
        if let leftAt = circle.leftAt { return max(0.001, 1 - (time - leftAt) / 0.3) }
        let t = PlazaMath.clamp((time - circle.bornAt) / 0.55, 0, 1)
        return t <= 0 ? 0.001 : max(0.001, 1 + 2.2 * pow(t - 1, 3) + 1.2 * pow(t - 1, 2))
    }

    /// How someone wants to move and stand this instant.
    private struct Want {
        var velocity = Vec2.zero
        var face: Float?
        var f: Float = 0, s: Float = 0, sit: Float = 0, lie: Float = 0, up: Float = 0, nod: Float = 0
        var tint: Vec3?
        var gap: Float = 16
        var pump = false
    }

    private func sortIntoCells() {
        let low = -ground / 2 - Vec2(repeating: 500)
        gridLow = low
        columns = Int((ground.x + 1000) / Self.cell) + 1
        rows = Int((ground.y + 1000) / Self.cell) + 1
        firstInCell = [Int32](repeating: -1, count: columns * rows)
        if nextInCell.count != people.count {
            nextInCell = [Int32](repeating: -1, count: people.count)
            cells = nextInCell
        }
        for i in people.indices {
            let p = (people[i].at - low) / Self.cell
            let column = min(max(Int(p.x), 0), columns - 1), row = min(max(Int(p.y), 0), rows - 1)
            let cell = column + columns * row
            cells[i] = Int32(cell)
            nextInCell[i] = firstInCell[cell]
            firstInCell[cell] = Int32(i)
        }
    }

    private func headForPlace(_ p: inout PlazaPerson, _ q: PlazaPose, _ want: inout Want) {
        let way = Vec2(q.x, q.z) - p.at, d = max(length(way), 0.001)
        let v = min(d * 5, (420 + max(0, d - 140) * 1.9) * p.tall)
        want.velocity = way / d * v
        p.arrived = d < 15
        want.tint = d < 120 ? q.tint : nil
        want.pump = q.pump
        guard p.arrived else {
            if v > 130 { want.f = 0.5; want.pump = true }
            return
        }
        (want.face, want.f, want.s, want.sit, want.lie, want.up, want.nod, want.gap) = (q.a, q.f, q.s, q.sit, q.lie, q.up, q.nod, 8)
        guard joy > 0.05 else { return }
        want.f *= 1 - joy
        want.s = max(want.s, joy * (1.3 + sin(time * 12 + p.beat) * 0.3))
        if want.sit == 0 { want.up += joy * abs(sin(time * 8 + p.beat)) * 7 }
    }

    private func leave(_ p: inout PlazaPerson, _ want: inout Want) {
        p.arrived = false
        let d = p.exit - p.at.x, v = min(abs(d) * 3, 330 * p.tall)
        want.velocity.x = d < 0 ? -v : v
        if v > 130 { want.f = 0.5; want.pump = true }
    }

    /// Wander about, around the circle and off the words.
    private func stroll(_ p: inout PlazaPerson, _ dt: Float, _ act: PlazaAct?, _ want: inout Want) {
        p.arrived = false
        p.heading += (random.unit() - 0.5) * dt * 1.3
        want.velocity = Vec2(cos(p.heading), sin(p.heading)) * p.pace
        let side = ground.x / 2 * (act == nil ? 0.99 : 1.2)
        let far = max(-ground.y / 2 * (act == nil ? 1 : 1.5) + p.shy * 0.7, keepBelow + 14), near = ground.y / 2 * (act == nil ? 0.97 : 0.8) - p.shy * 0.3
        if p.at.x < -side { p.heading = (random.unit() - 0.5) * 1.4 } else if p.at.x > side { p.heading = .pi + (random.unit() - 0.5) * 1.4 }
        if p.at.y < far {
            p.heading = PlazaMath.down + (random.unit() - 0.5) * 1.4
            want.velocity.y = min(300, 60 + (far - p.at.y) * 2)
        } else if p.at.y > near {
            p.heading = -PlazaMath.down + (random.unit() - 0.5) * 1.4
            want.velocity.y = -min(300, 60 + (p.at.y - near) * 2)
        }
        if let act {
            let away = p.at / Vec2(act.r + 24, act.rz + 24), d = length(away)
            if d < 1, d > 0.001 {
                want.velocity += away / d * 190
                p.heading = atan2(away.y, away.x) + 0.6
            }
        }
        if let block, p.at.x > block.low.x, p.at.x < block.high.x, p.at.y > block.low.y, p.at.y < block.high.y {
            let upward = p.at.y - block.low.y < block.high.y - p.at.y
            if upward ? block.low.y > far + 20 : block.high.y < near - 20 {
                want.velocity.y += upward ? -200 : 200
                p.heading = upward ? -PlazaMath.down : PlazaMath.down
            } else {
                // The word fills the plaza from top to bottom, so go around its end.
                want.velocity.x += p.at.x < 0 ? -200 : 200
                p.heading = p.at.x < 0 ? .pi : 0
            }
        }
    }

    private func keepApart(_ p: PlazaPerson, _ i: Int, _ crowd: UnsafeMutableBufferPointer<PlazaPerson>, _ want: inout Want) {
        let cell = Int(cells[i]), column = cell % columns, row = cell / columns
        for a in max(0, column - 1)...min(columns - 1, column + 1) {
            for b in max(0, row - 1)...min(rows - 1, row + 1) {
                var j = Int(firstInCell[a + b * columns])
                while j >= 0 {
                    if j != i {
                        let away = p.at - crowd[j].at, d2 = length_squared(away)
                        if d2 < want.gap * want.gap, d2 > 0.01 {
                            let d = d2.squareRoot()
                            want.velocity += away / d * ((want.gap - d) / want.gap * 130)
                        }
                    }
                    j = Int(nextInCell[j])
                }
            }
        }
    }

    /// People make room for you, and wave when you come by.
    private func greetYou(_ p: PlazaPerson, _ want: inout Want) {
        let away = p.at - you.at, d = length(away)
        if d < 24, d > 0.01 { want.velocity += away / d * (24 - d) * 11 }
        guard d < 64, p.arrived, want.sit == 0, !want.pump else { return }
        want.face = atan2(-away.y, -away.x)
        want.nod = 0
        if d < 44 { want.s = max(want.s, 1.2 + 0.3 * sin(time * 11 + p.beat)) }
    }

    private func move(_ p: inout PlazaPerson, _ q: PlazaPose, _ want: Want, _ dt: Float, _ quick: Float, _ soft: Float) {
        p.velocity += (want.velocity - p.velocity) * quick
        p.at += p.velocity * dt
        let v = min(460, length(p.velocity))
        let stride = p.arrived && q.still ? 0 : PlazaMath.clamp(v / 75, 0, want.pump ? 1.25 : 0.8)
        p.step += v * dt / (want.pump ? 10 : 8.5)
        p.stride += (stride - p.stride) * quick
        let face: Float = if let facing = want.face, v < 60 || p.arrived { facing } else if v > 5 { atan2(p.velocity.y, p.velocity.x) } else { p.facing }
        p.facing = PlazaMath.turn(p.facing, face, quick)
        p.f += (want.f - p.f) * soft
        p.s += (want.s - p.s) * soft
        p.sit += (want.sit - p.sit) * soft
        p.lie += (want.lie - p.lie) * soft
        p.nod += (want.nod - p.nod) * soft
        p.up += (want.up - p.up) * (want.up > 11 ? soft : 0.5)
        p.tint = want.tint
    }

    private func moveYou(_ dt: Float, _ quick: Float, _ soft: Float, _ waving: Bool) {
        guard youAreHere, let goal = youGoal else { return }
        let way = goal.at - you.at, d = max(length(way), 0.001), v = min(d * 6, 300)
        you.at += way / d * v * dt
        you.step += v * dt / 10
        you.stride += (PlazaMath.clamp(v / 75, 0, 1.25) - you.stride) * quick
        you.f += ((v > 130 ? 0.5 : 0) - you.f) * soft
        let there = d < 12
        if there, youArrivedAt == nil { youArrivedAt = time }
        // Waving is for the person holding the phone, so you turn around to do it.
        let facing = there ? (waving ? PlazaMath.down : goal.facing) : atan2(way.y, way.x)
        you.facing = PlazaMath.turn(you.facing, facing, 0.16)
        you.s += ((waving ? 1.3 + sin(time * 11) * 0.3 : 0) - you.s) * soft
        you.up += ((joy > 0.05 && there ? abs(sin(time * 8)) * 7 * joy : 0) - you.up) * 0.5
    }

    // MARK: Trees and lamps

    private func plant() {
        decor = PlazaSet()
        let x = ground.x / 2, z = ground.y / 2
        for (a, b, r) in [(-x * 0.95, -z - 150, 60), (-x * 0.5, -z - 260, 70), (-x * 0.1, -z - 215, 54), (x * 0.36, -z - 280, 66),
                          (x * 0.75, -z - 190, 74), (x * 1.12, -z - 40, 58), (-x * 1.2, -z + 60, 64), (x * 1.3, z * 0.2, 60),
                          (-x * 1.34, z * 0.35, 60)] as [(Float, Float, Float)] {
            decor.tree(r, a, b, 40)
        }
        lamps = [Vec2(-x + 40, z * 0.55), Vec2(x - 40, z * 0.55)]
        // On a short stage the far lamps would stand in the words above it.
        if stage.height > 180 { lamps += [Vec2(-x + 40, -z * 0.3), Vec2(x - 40, -z * 0.3)] }
        for lamp in lamps {
            decor.can(2, 78, 0x1B1503, lamp.x, 39, lamp.y)
            decor.can(6, 3, 0x1B1503, lamp.x, 1.5, lamp.y)
            let bulb = decor.ball(7, 0xFFF3D0, lamp.x, 82, lamp.y)
            decor.props[bulb].unlit = true
        }
    }
}
