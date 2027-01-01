import Foundation
import simd

/// A solid thing made of triangles, ready for the graphics chip.
nonisolated struct PlazaShape {
    /// Matches `Corner` in PlazaShaders.swift.
    struct Corner {
        var position: Vec4
        var normal: Vec4
    }

    private(set) var corners: [Corner] = []
    private(set) var order: [UInt16] = []

    /// Spins an outline, given as distance from the middle and height, around the y axis.
    static func spun(_ outline: [(r: Float, y: Float)], sides: Int, sharp: Bool = false) -> PlazaShape {
        var shape = PlazaShape()
        let edges = zip(outline, outline.dropFirst()).map { a, b in
            let d = Vec2(b.y - a.y, a.r - b.r)
            return length(d) > 0 ? normalize(d) : .zero
        }
        func ring(_ point: (r: Float, y: Float), _ n: Vec2) {
            for i in 0...sides {
                let a = Float(i) / Float(sides) * PlazaMath.tau
                shape.corners.append(Corner(position: Vec4(cos(a) * point.r, point.y, sin(a) * point.r, 1), normal: Vec4(cos(a) * n.x, n.y, sin(a) * n.x, 0)))
            }
        }
        func join(_ a: Int, _ b: Int) {
            for i in 0..<sides {
                let (p, q) = (a * (sides + 1) + i, b * (sides + 1) + i)
                shape.order += [p, q, p + 1, p + 1, q, q + 1].map(UInt16.init)
            }
        }
        if sharp {
            for (i, n) in edges.enumerated() {
                ring(outline[i], n)
                ring(outline[i + 1], n)
                join(i * 2, i * 2 + 1)
            }
        } else {
            for i in outline.indices {
                let around = (i > 0 ? edges[i - 1] : .zero) + (i < edges.count ? edges[i] : .zero)
                ring(outline[i], length(around) > 0 ? normalize(around) : Vec2(0, 1))
                if i > 0 { join(i - 1, i) }
            }
        }
        return shape
    }

    static func ball(_ r: Float, sides: Int, rings: Int) -> PlazaShape {
        spun((0...rings).map { i in
            let a = Float(i) / Float(rings) * .pi
            return (sin(a) * r, -cos(a) * r)
        }, sides: sides)
    }

    static func capsule(_ r: Float, length: Float, rings: Int, sides: Int) -> PlazaShape {
        let bottom = (0...rings).map { i in
            let a = Float(i) / Float(rings) * .pi / 2
            return (r: sin(a) * r, y: -length / 2 - cos(a) * r)
        }
        return spun(bottom + bottom.reversed().map { ($0.r, -$0.y) }, sides: sides)
    }

    static func cylinder(top: Float, bottom: Float, height: Float, sides: Int) -> PlazaShape {
        spun([(0, -height / 2), (bottom, -height / 2), (top, height / 2), (0, height / 2)], sides: sides, sharp: true)
    }

    static func box() -> PlazaShape {
        var shape = PlazaShape()
        for axis in 0..<3 {
            for side: Float in [-1, 1] {
                var n = Vec3.zero, u = Vec3.zero, v = Vec3.zero
                n[axis] = side
                u[(axis + 1) % 3] = 1
                v[(axis + 2) % 3] = side
                let first = UInt16(shape.corners.count)
                for (a, b) in [(-1, -1), (1, -1), (-1, 1), (1, 1)] as [(Float, Float)] {
                    let p = (n + u * a + v * b) / 2
                    shape.corners.append(Corner(position: Vec4(p.x, p.y, p.z, 1), normal: Vec4(n.x, n.y, n.z, 0)))
                }
                shape.order += [first, first + 1, first + 2, first + 2, first + 1, first + 3]
            }
        }
        return shape
    }

    static func ring(_ r: Float, tube: Float, sides: Int, around: Int) -> PlazaShape {
        var shape = PlazaShape()
        for i in 0...around {
            let a = Float(i) / Float(around) * PlazaMath.tau
            for j in 0...sides {
                let b = Float(j) / Float(sides) * PlazaMath.tau
                let n = Vec3(cos(a) * cos(b), sin(a) * cos(b), sin(b)), p = Vec3(cos(a), sin(a), 0) * r + n * tube
                shape.corners.append(Corner(position: Vec4(p.x, p.y, p.z, 1), normal: Vec4(n.x, n.y, n.z, 0)))
            }
        }
        for i in 0..<around {
            for j in 0..<sides {
                let p = i * (sides + 1) + j, q = p + sides + 1
                shape.order += [p, q, p + 1, p + 1, q, q + 1].map(UInt16.init)
            }
        }
        return shape
    }

    static func prop(_ shape: PlazaSet.Shape) -> PlazaShape {
        switch shape {
        case .box: box()
        case .can: cylinder(top: 1, bottom: 1, height: 1, sides: 24)
        case .cone: cylinder(top: 0, bottom: 1, height: 1, sides: 18)
        case .tent: cylinder(top: 0, bottom: 1, height: 1, sides: 4)
        case .ball: ball(1, sides: 16, rings: 12)
        case .disc: spun([(1, 0), (0, 0)], sides: 64)
        case .wheel: ring(8, tube: 1.2, sides: 6, around: 18)
        }
    }

    func scaled(_ x: Float, _ y: Float, _ z: Float) -> PlazaShape {
        var shape = self
        for i in shape.corners.indices {
            shape.corners[i].position *= Vec4(x, y, z, 1)
            let n = shape.corners[i].normal / Vec4(x, y, z, 1)
            shape.corners[i].normal = length(n) > 0 ? normalize(n) : n
        }
        return shape
    }

    func moved(_ x: Float, _ y: Float, _ z: Float) -> PlazaShape {
        var shape = self
        for i in shape.corners.indices { shape.corners[i].position += Vec4(x, y, z, 0) }
        return shape
    }

    private mutating func attach(_ other: PlazaShape, part: Float, side: Float = 0) {
        let first = UInt16(corners.count)
        corners += other.corners.map { corner in
            Corner(position: Vec4(corner.position.x, corner.position.y, corner.position.z, part),
                   normal: Vec4(corner.normal.x, corner.normal.y, corner.normal.z, side))
        }
        order += other.order.map { $0 + first }
    }

    /// One person, in the parts the shader knows how to pose: 0 coat, 1 skin, 2 hair, 3 arms, 4 hands,
    /// 5 legs, 6 shoes, 7 eyes, 8 cap, 9 smile, 10 bun. `plain` is for people too small to see closely.
    static func person(plain: Bool) -> PlazaShape {
        var body = PlazaShape()
        func n(_ fine: Int, _ coarse: Int) -> Int { plain ? coarse : fine }
        let coat: [(r: Float, y: Float)] = [(0.01, 12), (6, 12.4), (7, 16), (7.3, 22), (8.2, 26.6), (6.6, 29.6), (2.8, 31.4), (0.01, 31.6)]
        body.attach(spun(coat, sides: n(14, 9)).scaled(0.68, 1, 1.04), part: 0)
        body.attach(ball(6.3, sides: n(14, 9), rings: n(11, 7)).scaled(1, 1.06, 0.97).moved(0.4, 38.2, 0), part: 1)
        body.attach(cylinder(top: 2.3, bottom: 2.5, height: 5, sides: n(8, 5)).moved(0, 32, 0), part: 1)
        body.attach(ball(6.8, sides: n(14, 9), rings: n(10, 7)).moved(-1.2, 39.5, 0), part: 2)
        for s: Float in [-1, 1] {
            body.attach(capsule(2.15, length: 9.5, rings: n(3, 2), sides: n(7, 5)).moved(0, -5.6, 0), part: 3, side: s)
            body.attach(ball(2.35, sides: n(7, 5), rings: n(6, 4)).moved(0, -13.2, 0), part: 4, side: s)
            body.attach(capsule(2.75, length: 8.5, rings: 2, sides: n(7, 5)).moved(0, -6.2, 0), part: 5, side: s)
            body.attach(ball(2.4, sides: n(8, 5), rings: n(6, 4)).scaled(1.55, 0.72, 0.95).moved(1.3, -13.4, 0), part: 6, side: s)
            body.attach(ball(0.85, sides: n(6, 4), rings: n(5, 3)).scaled(0.6, 1.25, 1).moved(6.35, 38.9, 2.15 * s), part: 7)
        }
        body.attach(ball(4.3, sides: n(10, 7), rings: n(6, 4)).scaled(1, 0.34, 1.1).moved(4.6, 42.2, 0), part: 8)
        var smile = ball(1, sides: n(9, 5), rings: n(6, 3)).scaled(0.55, 0.42, 2.1).moved(6.2, 35.3, 0)
        for i in smile.corners.indices {
            let z = smile.corners[i].position.z
            smile.corners[i].position += Vec4(-z * z * 0.13, z * z * 0.33, 0, 0)
        }
        body.attach(smile, part: 9)
        body.attach(ball(2.9, sides: n(8, 6), rings: n(6, 4)).moved(-3.4, 46.2, 0), part: 10)
        return body
    }
}
