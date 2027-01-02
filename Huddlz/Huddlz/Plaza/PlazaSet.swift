import CoreGraphics
import Foundation
import simd

/// How one person stands this instant. Scenes fill it in; the crowd moves toward it.
nonisolated struct PlazaPose {
    var x: Float = 0
    var z: Float = 0
    /// Which way they face.
    var a: Float = 0
    /// Arms forward, and out to the sides.
    var f: Float = 0
    var s: Float = 0
    var sit: Float = 0
    var lie: Float = 0
    var up: Float = 0
    var nod: Float = 0
    /// A team shirt, over their own coat.
    var tint: Vec3?
    /// Arms pumping, as when running.
    var pump = false
    /// Feet stay put even while the body sways.
    var still = false
    /// How far a circle has opened to let someone in, from 0 to 1. Set before the scene poses anyone.
    var open: Float = 0
}

/// Poses a person at a time in seconds.
typealias PlazaPlace = (Float, inout PlazaPose) -> Void

/// The things standing around a circle of people: tables, a stage, a running track.
nonisolated struct PlazaSet {
    enum Shape: Int, CaseIterable { case box, can, cone, tent, ball, disc, wheel }

    struct Prop {
        var shape: Shape
        var color: Vec3
        var position: Vec3
        var scale: Vec3
        var rotation = Vec3.zero
        /// What it hangs on; 0 is the circle itself.
        var node = 0
        var unlit = false
    }

    struct Node {
        var position = Vec3.zero
        var scale = Vec3(repeating: 1)
        var rotation = Vec3.zero
    }

    /// Paint on the ground, as triangles.
    struct Flat { var points: [Vec2]; var color: Vec3; var y: Float }

    struct Decal { var picture: PlazaPicture; var size: Vec2; var position: Vec3; var turn: Float; var standing = false; var grown: Float = 1 }

    var props: [Prop] = []
    var nodes = [Node()]
    var flats: [Flat] = []
    var decals: [Decal] = []

    mutating func node(at position: Vec3 = .zero) -> Int {
        nodes.append(Node(position: position))
        return nodes.count - 1
    }

    @discardableResult
    mutating func add(_ shape: Shape, _ color: UInt32, _ position: Vec3, _ scale: Vec3, turn: Float = 0, on node: Int = 0) -> Int {
        props.append(Prop(shape: shape, color: PlazaMath.linear(color), position: position, scale: scale, rotation: Vec3(0, turn, 0), node: node))
        return props.count - 1
    }

    @discardableResult
    mutating func box(_ w: Float, _ h: Float, _ d: Float, _ c: UInt32, _ x: Float, _ y: Float, _ z: Float, _ turn: Float = 0, on node: Int = 0) -> Int {
        add(.box, c, Vec3(x, y, z), Vec3(w, h, d), turn: turn, on: node)
    }

    @discardableResult
    mutating func can(_ r: Float, _ h: Float, _ c: UInt32, _ x: Float, _ y: Float, _ z: Float, on node: Int = 0) -> Int {
        add(.can, c, Vec3(x, y, z), Vec3(r, h, r), on: node)
    }

    @discardableResult
    mutating func ball(_ r: Float, _ c: UInt32, _ x: Float, _ y: Float, _ z: Float, _ sx: Float = 1, _ sy: Float = 1, _ sz: Float = 1, on node: Int = 0) -> Int {
        add(.ball, c, Vec3(x, y, z), Vec3(r * sx, r * sy, r * sz), on: node)
    }

    mutating func disc(_ r: Float, _ c: UInt32, _ x: Float, _ z: Float, _ y: Float = 0.5) {
        add(.disc, c, Vec3(x, y, z), Vec3(r, 1, r))
    }

    mutating func tree(_ r: Float, _ x: Float, _ z: Float, _ h: Float = 40) {
        can(r * 0.14, h, 0x5B3622, x, h / 2, z)
        ball(r, 0x0F7A52, x, h + r * 0.4, z, 1, 0.86, 1)
        ball(r * 0.7, 0x17935F, x - r * 0.5, h + r * 0.75, z + r * 0.35)
        ball(r * 0.62, 0x2BAB70, x + r * 0.35, h + r * 0.95, z + r * 0.1)
    }

    /// The band between two ovals: a track, or a line painted on one.
    mutating func band(_ straight: Float, outer: Float, inner: Float, _ c: UInt32, _ y: Float) {
        let out = Self.oval(straight, outer), inn = Self.oval(straight, inner)
        var points: [Vec2] = []
        points.reserveCapacity(out.count * 6)
        for i in out.indices {
            let j = (i + 1) % out.count
            points += [out[i], inn[i], out[j], out[j], inn[i], inn[j]]
        }
        flats.append(Flat(points: points, color: PlazaMath.linear(c), y: y))
    }

    mutating func picture(_ picture: PlazaPicture, _ w: Float, _ d: Float, _ x: Float, _ y: Float, _ z: Float, _ turn: Float = 0) {
        decals.append(Decal(picture: picture, size: Vec2(w, d), position: Vec3(x, y, z), turn: turn))
    }

    private static func oval(_ straight: Float, _ r: Float) -> [Vec2] {
        let steps = 28
        let right = (0...steps).map { i -> Vec2 in
            let a = -Float.pi / 2 + .pi * Float(i) / Float(steps)
            return Vec2(straight + cos(a) * r, sin(a) * r)
        }
        let left = (0...steps).map { i -> Vec2 in
            let a = Float.pi / 2 + .pi * Float(i) / Float(steps)
            return Vec2(-straight + cos(a) * r, sin(a) * r)
        }
        return right + left
    }
}

/// Something flat with a picture on it. Equal pictures are drawn once and shared.
nonisolated enum PlazaPicture: Hashable {
    case checks(UInt32, UInt32, Int)
    case pitch
    case bubble(String, UInt32, UInt32)
}

/// What a circle of people is doing.
nonisolated struct PlazaAct {
    /// Half the ground it takes, across and deep.
    var r: Float
    var rz: Float
    /// Light from a fire, at night.
    var glow: Float = 0
    var people: [PlazaPlace]
    var set = PlazaSet()
    /// Moves the things that move.
    var tick: ((Float, inout PlazaSet) -> Void)?
}
