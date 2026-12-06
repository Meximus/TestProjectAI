import Foundation
import Observation

enum GamePhase {
    case ready, playing, paused, over
}

@MainActor
@Observable
final class GameEngine {
    static let cols = 10
    static let rows = 20

    private(set) var board: [[PieceKind?]] = GameEngine.emptyBoard()
    private(set) var current: Piece?
    private(set) var queue: [QueuedPiece] = []
    private(set) var held: PieceKind?
    private(set) var canHold = true

    private(set) var score = 0
    private(set) var lines = 0
    private(set) var level = 1
    private(set) var highScore = UserDefaults.standard.integer(forKey: "prismDrop.highScore")
    private(set) var phase: GamePhase = .ready

    // Counters that views use as triggers for haptics.
    private(set) var moveEvent = 0
    private(set) var lockEvent = 0
    private(set) var hardDropEvent = 0
    private(set) var clearEvent = 0
    private(set) var gameOverEvent = 0

    /// Animation state, read by the board every frame. Not observed on purpose:
    /// the board redraws continuously, so no SwiftUI invalidation is needed.
    @ObservationIgnored private(set) var effects = EffectState()

    @ObservationIgnored private var bag: [PieceKind] = []
    @ObservationIgnored private var queueCounter = 0
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var lastFall: TimeInterval = 0
    @ObservationIgnored private var lockStart: TimeInterval?
    @ObservationIgnored private var lockResets = 0
    @ObservationIgnored private var spawnAt: TimeInterval?
    @ObservationIgnored private var combo = -1

    private static let lockDelay = 0.5
    private static let maxLockResets = 15

    static func emptyBoard() -> [[PieceKind?]] {
        Array(repeating: Array(repeating: nil, count: cols), count: rows)
    }

    static var now: TimeInterval { Date.timeIntervalSinceReferenceDate }

    var fallInterval: Double {
        let l = Double(level - 1)
        return max(pow(0.8 - l * 0.007, l), 0.03)
    }

    var ghost: Piece? {
        guard var p = current else { return nil }
        while fits(p.moved(dy: 1)) { p.y += 1 }
        return p
    }

    // MARK: - Lifecycle

    func start() {
        board = Self.emptyBoard()
        score = 0
        lines = 0
        level = 1
        combo = -1
        held = nil
        canHold = true
        bag = []
        queue = []
        effects = EffectState()
        fillQueue()
        phase = .playing
        spawn()
        runLoop()
    }

    func togglePause() {
        switch phase {
        case .playing:
            phase = .paused
            loop?.cancel()
        case .paused:
            phase = .playing
            let t = Self.now
            lastFall = t
            if lockStart != nil { lockStart = t }
            if spawnAt != nil { spawnAt = t + 0.1 }
            runLoop()
        default:
            break
        }
    }

    func pauseIfPlaying() {
        if phase == .playing { togglePause() }
    }

    private func runLoop() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(8))
                // Stop once the engine is gone (e.g. GameView torn down on sign-out).
                guard let self else { return }
                self.tick()
            }
        }
    }

    private func tick() {
        guard phase == .playing else { return }
        let t = Self.now
        effects.prune(at: t)

        guard let piece = current else {
            if let s = spawnAt, t >= s { spawn() }
            return
        }

        if fits(piece.moved(dy: 1)) {
            lockStart = nil
            if t - lastFall >= fallInterval {
                current = piece.moved(dy: 1)
                nudge(dy: -1, duration: min(0.08, fallInterval * 0.9))
                lastFall = t
            }
        } else {
            if lockStart == nil { lockStart = t }
            if let ls = lockStart, t - ls >= Self.lockDelay { lock() }
        }
    }

    // MARK: - Controls

    func moveLeft() { shift(-1) }
    func moveRight() { shift(1) }

    private func shift(_ dx: Int) {
        guard phase == .playing, let p = current, fits(p.moved(dx: dx)) else { return }
        current = p.moved(dx: dx)
        nudge(dx: Double(-dx))
        resetLock()
        moveEvent += 1
    }

    func softDrop() {
        guard phase == .playing, let p = current, fits(p.moved(dy: 1)) else { return }
        current = p.moved(dy: 1)
        nudge(dy: -1, duration: 0.05)
        lastFall = Self.now
        score += 1
    }

    func hardDrop() {
        guard phase == .playing, let p = current, let g = ghost else { return }
        let distance = g.y - p.y
        let t = Self.now
        if distance > 0 {
            var columns: [Int: (Int, Int)] = [:]
            for c in p.cells {
                let landed = c.y + distance
                if let existing = columns[c.x] {
                    columns[c.x] = (min(existing.0, c.y), min(existing.1, landed))
                } else {
                    columns[c.x] = (c.y, landed)
                }
            }
            effects.trails.append(Trail(
                columns: columns.map { (x: $0.key, fromY: $0.value.0, toY: $0.value.1) },
                color: p.kind.rgb,
                start: t))
        }
        current = g
        effects.offsetX = 0
        effects.offsetY = 0
        score += distance * 2
        effects.shakeStart = t
        effects.shakeAmount = min(3 + Double(distance) * 0.35, 9)
        hardDropEvent += 1
        lock()
    }

    func rotate(clockwise: Bool = true) {
        guard phase == .playing, let p = current, p.kind != .o else { return }
        let dir = clockwise ? 1 : -1
        let r = p.rotated(dir)
        let kicks: [(Int, Int)] = p.kind == .i
            ? [(0, 0), (-1, 0), (1, 0), (-2, 0), (2, 0), (0, -1), (0, 1)]
            : [(0, 0), (-1, 0), (1, 0), (0, -1), (-1, -1), (1, -1), (0, 1)]
        for (kx, ky) in kicks {
            let candidate = r.moved(dx: kx, dy: ky)
            if fits(candidate) {
                current = candidate
                let t = Self.now
                effects.rotationFrom = clockwise ? -90 : 90
                effects.rotationStart = t
                effects.offsetX = Double(-kx)
                effects.offsetY = Double(-ky)
                effects.offsetStart = t
                effects.offsetDuration = 0.09
                resetLock()
                moveEvent += 1
                return
            }
        }
    }

    func hold() {
        guard phase == .playing, canHold, let p = current else { return }
        canHold = false
        let previous = held
        held = p.kind
        if let previous {
            current = spawnPiece(previous)
            effects.spawnStart = Self.now
            resetFallState()
        } else {
            current = nil
            spawn()
        }
        canHold = false
    }

    // MARK: - Internals

    private func fits(_ p: Piece) -> Bool {
        for c in p.cells {
            if c.x < 0 || c.x >= Self.cols || c.y >= Self.rows { return false }
            if c.y >= 0, board[c.y][c.x] != nil { return false }
        }
        return true
    }

    private func nudge(dx: Double = 0, dy: Double = 0, duration: Double = 0.07) {
        let t = Self.now
        let remaining = effects.pieceOffset(at: t)
        effects.offsetX = max(-2, min(2, remaining.x + dx))
        effects.offsetY = max(-2, min(2, remaining.y + dy))
        effects.offsetStart = t
        effects.offsetDuration = duration
    }

    private func resetLock() {
        guard lockStart != nil, lockResets < Self.maxLockResets else { return }
        lockStart = Self.now
        lockResets += 1
    }

    private func resetFallState() {
        lastFall = Self.now
        lockStart = nil
        lockResets = 0
        effects.offsetX = 0
        effects.offsetY = 0
        effects.rotationFrom = 0
    }

    private func fillQueue() {
        while queue.count < 5 {
            if bag.isEmpty { bag = PieceKind.allCases.shuffled() }
            queueCounter += 1
            queue.append(QueuedPiece(id: queueCounter, kind: bag.removeLast()))
        }
    }

    private func spawnPiece(_ kind: PieceKind) -> Piece {
        Piece(kind: kind, x: (Self.cols - kind.boxSize) / 2, y: kind == .i ? -1 : 0)
    }

    private func spawn() {
        spawnAt = nil
        let kind = queue.removeFirst().kind
        fillQueue()
        let p = spawnPiece(kind)
        current = p
        effects.spawnStart = Self.now
        resetFallState()
        if !fits(p) { endGame() }
    }

    private func lock() {
        guard let p = current else { return }
        let t = Self.now
        var toppedOut = false
        for c in p.cells {
            if c.y < 0 { toppedOut = true; continue }
            board[c.y][c.x] = p.kind
        }
        effects.lockedCells = p.cells
        effects.lockStart = t
        current = nil
        canHold = true
        lockEvent += 1

        if toppedOut {
            endGame()
            return
        }
        let cleared = clearLines(at: t)
        spawnAt = t + (cleared > 0 ? EffectState.clearFlash + 0.14 : 0.04)
    }

    /// Removes full rows, sets up the burst / fall animations, and scores. Returns rows cleared.
    private func clearLines(at t: TimeInterval) -> Int {
        let full = (0..<Self.rows).filter { r in board[r].allSatisfy { $0 != nil } }
        guard !full.isEmpty else {
            combo = -1
            return 0
        }

        // Remember the cleared rows so they can flash and burst.
        effects.clearingRows = full.map { r in ClearingRow(row: r, cells: board[r].map { $0?.rgb }) }
        effects.clearStart = t
        for r in full {
            for x in 0..<Self.cols {
                guard let color = board[r][x]?.rgb else { continue }
                for _ in 0..<5 {
                    let angle = Double.random(in: 0..<(2 * .pi))
                    let speed = Double.random(in: 2...9)
                    effects.particles.append(Particle(
                        x: Double(x) + 0.5 + .random(in: -0.3...0.3),
                        y: Double(r) + 0.5 + .random(in: -0.3...0.3),
                        vx: cos(angle) * speed + Double(x - Self.cols / 2) * 0.4,
                        vy: sin(angle) * speed - 6,
                        size: .random(in: 0.08...0.24),
                        life: .random(in: 0.5...1.1),
                        color: color.mixed(with: .white, .random(in: 0...0.5)),
                        start: t + EffectState.clearFlash * 0.7))
                }
            }
        }

        // Collapse the board and record how far each surviving row fell.
        let kept = (0..<Self.rows).filter { !full.contains($0) }
        var newBoard = Array(repeating: [PieceKind?](repeating: nil, count: Self.cols), count: full.count)
        var drops = Array(repeating: 0, count: Self.rows)
        for (i, oldRow) in kept.enumerated() {
            let newRow = full.count + i
            newBoard.append(board[oldRow])
            drops[newRow] = newRow - oldRow
        }
        board = newBoard
        effects.rowDrop = drops
        effects.dropStart = t + EffectState.clearFlash

        // Scoring.
        let n = full.count
        combo += 1
        let base = [0, 100, 300, 500, 800][min(n, 4)]
        let gained = base * level + max(combo, 0) * 50 * level
        score += gained
        lines += n
        clearEvent += 1

        let names = ["", "Nice", "Double", "Triple", "PRISM!"]
        let centerY = Double(full.reduce(0, +)) / Double(n) + 0.5
        let popupColor: RGB = n == 4 ? RGB(r: 1, g: 0.85, b: 0.35) : .white
        effects.popups.append(Popup(text: names[min(n, 4)], x: 5, y: centerY - 0.6, color: popupColor, start: t, big: n == 4))
        effects.popups.append(Popup(text: "+\(gained)", x: 5, y: centerY + 0.7, color: RGB(r: 0.7, g: 0.95, b: 1), start: t + 0.08, big: false))
        if combo > 0 {
            effects.popups.append(Popup(text: "Combo ×\(combo)", x: 5, y: centerY + 1.9, color: RGB(r: 1, g: 0.6, b: 0.9), start: t + 0.16, big: false))
        }
        effects.shakeStart = t
        effects.shakeAmount = Double(n) * 2.5 + (n == 4 ? 6 : 0)
        if n == 4 { effects.flashStart = t }

        let newLevel = lines / 10 + 1
        if newLevel > level {
            level = newLevel
            effects.levelUpStart = t
            effects.popups.append(Popup(text: "Level \(level)", x: 5, y: 7, color: RGB(r: 0.6, g: 1, b: 0.7), start: t + 0.35, big: true))
        }
        return n
    }

    private func endGame() {
        phase = .over
        loop?.cancel()
        current = nil
        spawnAt = nil
        effects.gameOverStart = Self.now
        gameOverEvent += 1
        if score > highScore {
            highScore = score
            UserDefaults.standard.set(score, forKey: "prismDrop.highScore")
        }
    }
}
