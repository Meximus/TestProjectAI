import SwiftUI

/// Draws the playfield and every effect, once per display frame.
struct BoardView: View {
    let engine: GameEngine

    var body: some View {
        TimelineView(.animation(paused: engine.phase == .paused)) { timeline in
            Canvas { ctx, size in
                BoardRenderer(engine: engine, t: timeline.date.timeIntervalSinceReferenceDate, size: size)
                    .draw(in: &ctx)
            }
        }
        .aspectRatio(CGFloat(GameEngine.cols) / CGFloat(GameEngine.rows), contentMode: .fit)
    }
}

private struct BoardRenderer {
    let engine: GameEngine
    let t: TimeInterval
    let size: CGSize

    var fx: EffectState { engine.effects }
    var cell: CGFloat { size.width / CGFloat(GameEngine.cols) }

    func rect(_ x: Double, _ y: Double) -> CGRect {
        CGRect(x: x * cell, y: y * cell, width: cell, height: cell)
    }

    func draw(in ctx: inout GraphicsContext) {
        let shake = fx.shake(at: t)
        ctx.translateBy(x: shake.x, y: shake.y)

        let frame = CGRect(origin: .zero, size: size)
        let framePath = Path(roundedRect: frame, cornerRadius: cell * 0.35)
        drawFrame(&ctx, framePath)

        var inner = ctx
        inner.clip(to: framePath)
        drawGrid(&inner)
        drawFlash(&inner, frame)
        drawLockedCells(&inner)
        drawClearingRows(&inner)
        drawLockFlash(&inner)
        drawGhost(&inner)
        drawTrails(&inner)
        drawCurrent(&inner)

        drawParticles(&ctx)
        drawPopups(&ctx)
    }

    // MARK: Board

    func drawFrame(_ ctx: inout GraphicsContext, _ path: Path) {
        ctx.fill(path, with: .linearGradient(
            Gradient(colors: [Color(red: 0.06, green: 0.05, blue: 0.16).opacity(0.88),
                              Color(red: 0.02, green: 0.02, blue: 0.08).opacity(0.92)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))

        // Border glows brighter on level up and pulses gently otherwise.
        let levelUp = max(0, 1 - (t - fx.levelUpStart) / 1.2)
        let pulse = 0.35 + 0.15 * sin(t * 2)
        let hue = (t * 0.05).truncatingRemainder(dividingBy: 1)
        let borderColors = [
            Color(hue: hue, saturation: 0.8, brightness: 1),
            Color(hue: (hue + 0.33).truncatingRemainder(dividingBy: 1), saturation: 0.8, brightness: 1),
            Color(hue: (hue + 0.66).truncatingRemainder(dividingBy: 1), saturation: 0.8, brightness: 1),
            Color(hue: hue, saturation: 0.8, brightness: 1),
        ]
        let shading = GraphicsContext.Shading.conicGradient(
            Gradient(colors: borderColors), center: CGPoint(x: size.width / 2, y: size.height / 2))
        var glow = ctx
        glow.addFilter(.blur(radius: cell * (0.3 + levelUp * 0.6)))
        glow.opacity = pulse + levelUp * 0.6
        glow.stroke(path, with: shading, lineWidth: cell * (0.12 + levelUp * 0.25))
        ctx.stroke(path, with: shading, style: StrokeStyle(lineWidth: 1.5))
    }

    func drawGrid(_ ctx: inout GraphicsContext) {
        var grid = Path()
        for x in 1..<GameEngine.cols {
            grid.move(to: CGPoint(x: CGFloat(x) * cell, y: 0))
            grid.addLine(to: CGPoint(x: CGFloat(x) * cell, y: size.height))
        }
        for y in 1..<GameEngine.rows {
            grid.move(to: CGPoint(x: 0, y: CGFloat(y) * cell))
            grid.addLine(to: CGPoint(x: size.width, y: CGFloat(y) * cell))
        }
        ctx.stroke(grid, with: .color(.white.opacity(0.045)), lineWidth: 1)
    }

    func drawFlash(_ ctx: inout GraphicsContext, _ frame: CGRect) {
        let p = (t - fx.flashStart) / 0.45
        guard p >= 0, p < 1 else { return }
        ctx.fill(Path(frame), with: .color(.white.opacity(0.35 * (1 - p))))
    }

    // MARK: Cells

    /// A glassy, glowing block.
    func drawBlock(_ ctx: inout GraphicsContext, _ r: CGRect, _ c: RGB, opacity: Double = 1) {
        let b = r.insetBy(dx: cell * 0.06, dy: cell * 0.06)
        let path = Path(roundedRect: b, cornerRadius: cell * 0.2)
        ctx.fill(path, with: .linearGradient(
            Gradient(colors: [c.lighter.color(opacity), c.color(opacity), c.darker.color(opacity)]),
            startPoint: b.origin, endPoint: CGPoint(x: b.maxX, y: b.maxY)))
        let shine = CGRect(x: b.minX + b.width * 0.16, y: b.minY + b.height * 0.12,
                           width: b.width * 0.68, height: b.height * 0.2)
        ctx.fill(Path(roundedRect: shine, cornerRadius: shine.height / 2),
                 with: .color(.white.opacity(0.38 * opacity)))
        ctx.stroke(path, with: .color(c.lighter.color(0.9 * opacity)), lineWidth: max(1, cell * 0.04))
    }

    /// Draws cells twice: a blurred pass for glow, then crisp blocks.
    func drawGlowing(_ ctx: inout GraphicsContext, _ cells: [(CGRect, RGB)], glow: Double = 0.55, opacity: Double = 1) {
        guard !cells.isEmpty else { return }
        var g = ctx
        g.addFilter(.blur(radius: cell * 0.4))
        g.opacity = glow * opacity
        for (r, c) in cells { g.fill(Path(roundedRect: r, cornerRadius: cell * 0.2), with: .color(c.color())) }
        for (r, c) in cells { drawBlock(&ctx, r, c, opacity: opacity) }
    }

    func drawLockedCells(_ ctx: inout GraphicsContext) {
        var cells: [(CGRect, RGB)] = []
        let overAt = fx.gameOverStart
        for y in 0..<GameEngine.rows {
            let lift = fx.rowLift(y, at: t)
            for x in 0..<GameEngine.cols {
                guard let kind = engine.board[y][x] else { continue }
                var color = kind.rgb
                if let overAt {
                    // Rows turn to ash from the bottom up.
                    let delay = Double(GameEngine.rows - 1 - y) * 0.045
                    let p = (t - overAt - delay) / 0.25
                    color = color.mixed(with: .ash, min(max(p, 0), 1))
                }
                cells.append((rect(Double(x), Double(y) - lift), color))
            }
        }
        drawGlowing(&ctx, cells, glow: 0.45)
    }

    func drawClearingRows(_ ctx: inout GraphicsContext) {
        let p = (t - fx.clearStart) / EffectState.clearFlash
        guard p >= 0, p < 1 else { return }
        for row in fx.clearingRows {
            var cells: [(CGRect, RGB)] = []
            for (x, c) in row.cells.enumerated() {
                guard let c else { continue }
                // Cells whiten and swell before they burst.
                let r = rect(Double(x), Double(row.row)).insetBy(dx: -cell * 0.08 * p, dy: -cell * 0.08 * p)
                cells.append((r, c.mixed(with: .white, p)))
            }
            drawGlowing(&ctx, cells, glow: 0.6 + p)
            // A bright beam sweeps out from the centre.
            let w = size.width * EffectState.easeOut(p * 1.4)
            let beam = CGRect(x: (size.width - w) / 2, y: CGFloat(row.row) * cell + cell * 0.3,
                              width: w, height: cell * 0.4)
            var b = ctx
            b.addFilter(.blur(radius: cell * 0.25))
            b.fill(Path(roundedRect: beam, cornerRadius: cell * 0.2), with: .color(.white.opacity(0.9)))
        }
    }

    func drawLockFlash(_ ctx: inout GraphicsContext) {
        let p = (t - fx.lockStart) / 0.22
        guard p >= 0, p < 1 else { return }
        for c in fx.lockedCells where c.y >= 0 {
            let r = rect(Double(c.x), Double(c.y) - fx.rowLift(c.y, at: t)).insetBy(dx: cell * 0.06, dy: cell * 0.06)
            ctx.fill(Path(roundedRect: r, cornerRadius: cell * 0.2), with: .color(.white.opacity(0.55 * (1 - p))))
        }
    }

    // MARK: Active piece

    func drawGhost(_ ctx: inout GraphicsContext) {
        guard let ghost = engine.ghost, let current = engine.current, ghost.y != current.y else { return }
        let c = ghost.kind.rgb
        let pulse = 0.5 + 0.25 * sin(t * 5)
        for cellPos in ghost.cells where cellPos.y >= 0 {
            let r = rect(Double(cellPos.x), Double(cellPos.y)).insetBy(dx: cell * 0.1, dy: cell * 0.1)
            let path = Path(roundedRect: r, cornerRadius: cell * 0.18)
            ctx.fill(path, with: .color(c.color(0.08)))
            ctx.stroke(path, with: .color(c.color(pulse)),
                       style: StrokeStyle(lineWidth: max(1, cell * 0.05), dash: [cell * 0.18, cell * 0.1]))
        }
    }

    func drawTrails(_ ctx: inout GraphicsContext) {
        for trail in fx.trails {
            let p = (t - trail.start) / 0.35
            guard p >= 0, p < 1 else { continue }
            for col in trail.columns {
                let top = CGFloat(col.fromY) * cell
                let bottom = CGFloat(col.toY) * cell
                guard bottom > top else { continue }
                let r = CGRect(x: CGFloat(col.x) * cell + cell * 0.15, y: top,
                               width: cell * 0.7, height: bottom - top + cell * 0.5)
                ctx.fill(Path(roundedRect: r, cornerRadius: cell * 0.3), with: .linearGradient(
                    Gradient(colors: [trail.color.color(0), trail.color.color(0.75 * (1 - p))]),
                    startPoint: CGPoint(x: r.midX, y: r.minY), endPoint: CGPoint(x: r.midX, y: r.maxY)))
            }
        }
    }

    func drawCurrent(_ ctx: inout GraphicsContext) {
        guard let piece = engine.current else { return }
        let off = fx.pieceOffset(at: t)
        let angle = fx.pieceRotation(at: t)
        let spawn = EffectState.easeOut((t - fx.spawnStart) / 0.16)

        var c = ctx
        let n = Double(piece.kind.boxSize)
        let center = CGPoint(x: (Double(piece.x) + off.x + n / 2) * cell,
                             y: (Double(piece.y) + off.y + n / 2) * cell)
        c.translateBy(x: center.x, y: center.y)
        c.rotate(by: .degrees(angle))
        let scale = 0.6 + 0.4 * spawn
        c.scaleBy(x: scale, y: scale)
        c.translateBy(x: -center.x, y: -center.y)

        let cells = piece.cells.map { (rect(Double($0.x) + off.x, Double($0.y) + off.y), piece.kind.rgb) }
        drawGlowing(&c, cells, glow: 0.8 + 0.15 * sin(t * 6), opacity: spawn)
    }

    // MARK: Particles & text

    func drawParticles(_ ctx: inout GraphicsContext) {
        guard !fx.particles.isEmpty else { return }
        var c = ctx
        c.blendMode = .plusLighter
        for p in fx.particles {
            let dt = t - p.start
            guard dt >= 0, dt < p.life else { continue }
            let x = p.x + p.vx * dt
            let y = p.y + p.vy * dt + 14 * dt * dt
            let fade = 1 - dt / p.life
            let s = p.size * (0.5 + fade * 0.5) * cell
            let r = CGRect(x: x * cell - s / 2, y: y * cell - s / 2, width: s, height: s)
            c.fill(Path(ellipseIn: r.insetBy(dx: -s, dy: -s)), with: .color(p.color.color(0.18 * fade)))
            c.fill(Path(roundedRect: r, cornerRadius: s * 0.25), with: .color(p.color.color(fade)))
        }
    }

    func drawPopups(_ ctx: inout GraphicsContext) {
        for popup in fx.popups {
            let dt = t - popup.start
            guard dt >= 0, dt < 1.3 else { continue }
            let pop = dt < 0.18 ? EffectState.easeOut(dt / 0.18) * 1.25 : 1.25 - min((dt - 0.18) / 0.15, 1) * 0.25
            let fade = dt < 0.9 ? 1 : 1 - (dt - 0.9) / 0.4
            let rise = dt * 1.1
            let fontSize = cell * (popup.big ? 1.15 : 0.72) * pop
            let text = Text(popup.text)
                .font(.system(size: fontSize, weight: .black, design: .rounded))
                .foregroundStyle(popup.color.color(fade))
            let point = CGPoint(x: popup.x * cell, y: (popup.y - rise) * cell)
            var glow = ctx
            glow.addFilter(.blur(radius: cell * 0.25))
            glow.opacity = 0.9 * fade
            glow.draw(Text(popup.text)
                .font(.system(size: fontSize, weight: .black, design: .rounded))
                .foregroundStyle(popup.big ? Color.pink : Color.cyan), at: point)
            ctx.draw(text, at: point)
        }
    }
}
