import Foundation

/// How often to draw the crowd. Scrolling and typing come first, so a crowd that is slow to draw is drawn less often.
nonisolated struct PlazaPace {
    private(set) var framesPerSecond = 60
    /// How long a frame usually takes, in seconds.
    private var usual = 0.0

    /// The share of the phone's attention the crowd may take, and the smaller share it must fit to speed up again.
    private static let share = 0.2, easyShare = 0.15
    private static let paces = [60, 30, 20, 12]

    mutating func drew(in seconds: Double, savesPower: Bool = false) {
        // A single late frame counts for little.
        usual += (min(seconds, 0.1) - usual) * 0.1
        let fitting = Self.paces.first { pace in
            usual * Double(pace) <= (pace > framesPerSecond ? Self.easyShare : Self.share)
        }
        framesPerSecond = min(fitting ?? Self.paces.last!, savesPower ? 30 : 60)
    }
}
