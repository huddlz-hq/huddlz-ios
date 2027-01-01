import Foundation
import simd

/// The colors and light of the plaza at one time of day.
nonisolated struct PlazaLook {
    var ground: Vec3
    var shade: Vec3
    /// How dark shadows are.
    var dark: Float
    var sun: Vec3
    /// Where the sun stands.
    var way: Vec3
    var sky: Vec3
    var below: Vec3
    /// How far lamps and fires shine.
    var glow: Float

    private init(ground: UInt32, shade: UInt32, dark: Float, sun: UInt32, power: Float, way: Vec3, sky: UInt32, below: UInt32, fill: Float, glow: Float) {
        self.ground = PlazaMath.linear(ground)
        self.shade = PlazaMath.linear(shade)
        self.dark = dark
        self.sun = PlazaMath.linear(sun) * power
        self.way = normalize(way)
        self.sky = PlazaMath.linear(sky) * fill
        self.below = PlazaMath.linear(below) * fill
        self.glow = glow
    }

    static let day = PlazaLook(ground: 0xFFD21F, shade: 0x6B3F00, dark: 0.27, sun: 0xFFF4DC, power: 0.72, way: Vec3(-0.62, 0.72, -0.36), sky: 0xFFFFFF, below: 0xFFE9A0, fill: 0.62, glow: 0)
    static let evening = PlazaLook(ground: 0xFF8F5E, shade: 0x5A1050, dark: 0.3, sun: 0xFFD0A0, power: 0.8, way: Vec3(-0.82, 0.46, -0.3), sky: 0xFFE3E8, below: 0xFF9A70, fill: 0.56, glow: 0.12)
    static let night = PlazaLook(ground: 0x2C2170, shade: 0x0A0530, dark: 0.42, sun: 0xF0EDFF, power: 0.95, way: Vec3(-0.5, 0.8, -0.4), sky: 0xCFD3FF, below: 0x9F92E8, fill: 0.74, glow: 1)

    static func at(_ hour: PlazaHour) -> PlazaLook {
        switch hour {
        case .day: day
        case .evening: evening
        case .night: night
        }
    }

    mutating func drift(to other: PlazaLook, _ t: Float) {
        ground += (other.ground - ground) * t
        shade += (other.shade - shade) * t
        dark += (other.dark - dark) * t
        sun += (other.sun - sun) * t
        way = normalize(way + (other.way - way) * t)
        sky += (other.sky - sky) * t
        below += (other.below - below) * t
        glow += (other.glow - glow) * t
    }
}

/// The plaza keeps your hours: sunny, then sunset, then lamplight.
nonisolated enum PlazaHour: Hashable {
    case day, evening, night

    init(date: Date, isDark: Bool, calendar: Calendar = .current) {
        let hour = calendar.component(.hour, from: date)
        self = isDark ? .night : (17..<20).contains(hour) ? .evening : .day
    }
}
