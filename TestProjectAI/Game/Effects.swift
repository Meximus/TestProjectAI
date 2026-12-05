import Foundation

/// Everything the renderer needs to animate. All effects are timestamp-based, so the
/// board Canvas can draw any frame as a pure function of "now" without mutating state.
struct Particle {
    var x: Double, y: Double      // board cell units
    var vx: Double, vy: Double    // cells / second
    var size: Double              // cell units
    var life: Double              // seconds
    var color: RGB
    var start: TimeInterval
}

struct Popup {
    var text: String
    var x: Double, y: Double      // cell units
    var color: RGB
    var start: TimeInterval
    var big: Bool
}

struct ClearingRow {
    var row: Int
    var cells: [RGB?]
}

struct Trail {
    var columns: [(x: Int, fromY: Int, toY: Int)]
    var color: RGB
    var start: TimeInterval
}

struct EffectState {
    // Smooth sliding of the active piece between grid positions.
    var offsetX = 0.0, offsetY = 0.0
    var offsetStart: TimeInterval = 0
    var offsetDuration = 0.07

    // Rotation spin of the active piece.
    var rotationFrom = 0.0
    var rotationStart: TimeInterval = 0

    var spawnStart: TimeInterval = 0

    var lockedCells: [Cell] = []
    var lockStart: TimeInterval = -10

    var clearingRows: [ClearingRow] = []
    var clearStart: TimeInterval = -10

    var rowDrop = Array(repeating: 0, count: GameEngine.rows)
    var dropStart: TimeInterval = -10

    var particles: [Particle] = []
    var popups: [Popup] = []
    var trails: [Trail] = []

    var shakeStart: TimeInterval = -10
    var shakeAmount = 0.0

    var flashStart: TimeInterval = -10
    var levelUpStart: TimeInterval = -10
    var gameOverStart: TimeInterval?

    static let clearFlash = 0.16
    static let dropDuration = 0.24

    static func easeOut(_ p: Double) -> Double {
        let c = min(max(p, 0), 1)
        return 1 - pow(1 - c, 3)
    }

    func pieceOffset(at t: TimeInterval) -> (x: Double, y: Double) {
        let k = 1 - Self.easeOut((t - offsetStart) / offsetDuration)
        return (offsetX * k, offsetY * k)
    }

    func pieceRotation(at t: TimeInterval) -> Double {
        rotationFrom * (1 - Self.easeOut((t - rotationStart) / 0.11))
    }

    /// How many cells a (new) row is still raised above its resting place.
    func rowLift(_ row: Int, at t: TimeInterval) -> Double {
        let drop = rowDrop[row]
        guard drop > 0 else { return 0 }
        let p = (t - dropStart) / Self.dropDuration
        if p >= 1 { return 0 }
        // Slight overshoot gives the landing a little bounce.
        let c = max(p, 0)
        let s = 1.4
        let back = 1 + (s + 1) * pow(c - 1, 3) + s * pow(c - 1, 2)
        return Double(drop) * (1 - back)
    }

    func shake(at t: TimeInterval) -> (x: Double, y: Double) {
        let dt = t - shakeStart
        guard dt >= 0, dt < 0.5 else { return (0, 0) }
        let decay = exp(-dt * 9) * shakeAmount
        return (cos(dt * 61) * decay * 0.5, sin(dt * 73) * decay)
    }

    mutating func prune(at t: TimeInterval) {
        particles.removeAll { t - $0.start > $0.life }
        popups.removeAll { t - $0.start > 1.3 }
        trails.removeAll { t - $0.start > 0.35 }
    }
}
