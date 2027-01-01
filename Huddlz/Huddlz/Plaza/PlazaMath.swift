import Foundation
import simd

typealias Vec2 = SIMD2<Float>
typealias Vec3 = SIMD3<Float>
typealias Vec4 = SIMD4<Float>

nonisolated enum PlazaMath {
    static let tau = Float.pi * 2
    /// Facing the viewer.
    static let down = Float.pi / 2

    static func clamp(_ value: Float, _ low: Float, _ high: Float) -> Float { min(max(value, low), high) }
    static func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }

    static func smooth(_ value: Float) -> Float {
        let t = clamp(value, 0, 1)
        return t * t * (3 - 2 * t)
    }

    /// From one angle toward another, the short way round.
    static func turn(_ from: Float, _ to: Float, _ t: Float) -> Float {
        var d = (to - from).truncatingRemainder(dividingBy: tau)
        if d > .pi { d -= tau }
        if d < -.pi { d += tau }
        return from + d * t
    }

    /// Lights add up in linear color; the screen wants sRGB. Everything drawn starts here.
    static func linear(_ hex: UInt32) -> Vec3 {
        func channel(_ shift: UInt32) -> Float {
            let c = Float((hex >> shift) & 0xFF) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return Vec3(channel(16), channel(8), channel(0))
    }

    static func translation(_ v: Vec3) -> float4x4 {
        float4x4(columns: (Vec4(1, 0, 0, 0), Vec4(0, 1, 0, 0), Vec4(0, 0, 1, 0), Vec4(v.x, v.y, v.z, 1)))
    }

    static func scaling(_ v: Vec3) -> float4x4 { float4x4(diagonal: Vec4(v.x, v.y, v.z, 1)) }

    /// Turns about x, then y, then z, as the website's drawing library does.
    static func rotation(_ r: Vec3) -> float4x4 {
        if r == .zero { return matrix_identity_float4x4 }
        let (cx, sx, cy, sy, cz, sz) = (cos(r.x), sin(r.x), cos(r.y), sin(r.y), cos(r.z), sin(r.z))
        return float4x4(columns: (
            Vec4(cy * cz, cx * sz + sx * sy * cz, sx * sz - cx * sy * cz, 0),
            Vec4(-cy * sz, cx * cz - sx * sy * sz, sx * cz + cx * sy * sz, 0),
            Vec4(sy, -sx * cy, cx * cy, 0),
            Vec4(0, 0, 0, 1)
        ))
    }

    static func look(from eye: Vec3, at target: Vec3, up: Vec3) -> float4x4 {
        let z = normalize(eye - target), x = normalize(cross(up, z)), y = cross(z, x)
        return float4x4(columns: (
            Vec4(x.x, y.x, z.x, 0), Vec4(x.y, y.y, z.y, 0), Vec4(x.z, y.z, z.z, 0),
            Vec4(-dot(x, eye), -dot(y, eye), -dot(z, eye), 1)
        ))
    }

    /// `lift` moves the picture up by that share of its height.
    static func perspective(halfView: Float, aspect: Float, near: Float, far: Float, lift: Float) -> float4x4 {
        let y = 1 / halfView, x = y / aspect, z = far / (near - far)
        return float4x4(columns: (Vec4(x, 0, 0, 0), Vec4(0, y, 0, 0), Vec4(0, -2 * lift, z, -1), Vec4(0, 0, z * near, 0)))
    }

    static func orthographic(reach: Float, near: Float, far: Float) -> float4x4 {
        float4x4(columns: (
            Vec4(1 / reach, 0, 0, 0), Vec4(0, 1 / reach, 0, 0), Vec4(0, 0, 1 / (near - far), 0), Vec4(0, 0, near / (near - far), 1)
        ))
    }
}

/// The same seed always gives the same crowd, so a picture of one never changes.
nonisolated struct PlazaRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// From 0 up to 1.
    mutating func unit() -> Float { Float(next() >> 40) / Float(1 << 24) }
    mutating func angle() -> Float { unit() * PlazaMath.tau }
    mutating func pick<T>(_ list: [T]) -> T { list[Int(next() % UInt64(list.count))] }
}
