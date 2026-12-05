import SwiftUI

/// Slowly drifting aurora blobs over a twinkling star field.
struct AnimatedBackground: View {
    var intensity: Double = 1

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                    Gradient(colors: [Color(red: 0.05, green: 0.02, blue: 0.14),
                                      Color(red: 0.01, green: 0.03, blue: 0.10)]),
                    startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))

                var blobs = ctx
                blobs.addFilter(.blur(radius: min(size.width, size.height) * 0.12))
                let palette: [Color] = [.pink, .purple, .cyan, .indigo, .mint]
                for i in 0..<5 {
                    let d = Double(i)
                    let x = size.width * (0.5 + 0.42 * sin(t * 0.07 * (1 + d * 0.3) + d * 1.7))
                    let y = size.height * (0.5 + 0.42 * cos(t * 0.05 * (1 + d * 0.2) + d * 2.3))
                    let r = min(size.width, size.height) * (0.28 + 0.06 * sin(t * 0.3 + d))
                    blobs.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                               with: .color(palette[i].opacity(0.22 * intensity)))
                }

                // Deterministic star positions; each twinkles and drifts slowly downward.
                for i in 0..<90 {
                    let seed = Double(i) * 12.9898
                    let fx = (sin(seed) * 43758.5453).truncatingRemainder(dividingBy: 1).magnitude
                    let fy = (sin(seed * 1.7) * 24634.6345).truncatingRemainder(dividingBy: 1).magnitude
                    let speed = 0.004 + fx * 0.01
                    let y = (fy + t * speed).truncatingRemainder(dividingBy: 1) * size.height
                    let x = fx * size.width
                    let twinkle = 0.35 + 0.65 * (0.5 + 0.5 * sin(t * (1 + fy * 3) + seed))
                    let s = 1 + fy * 1.8
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: s, height: s)),
                             with: .color(.white.opacity(twinkle * 0.7)))
                }
            }
        }
    }
}

/// A small rendering of a piece, centred in its box.
struct PiecePreview: View {
    let kind: PieceKind?
    var dimmed = false

    var body: some View {
        Canvas { ctx, size in
            guard let kind else { return }
            let cells = kind.cells(rotation: 0)
            let minX = cells.map(\.x).min()!, maxX = cells.map(\.x).max()!
            let minY = cells.map(\.y).min()!, maxY = cells.map(\.y).max()!
            let w = Double(maxX - minX + 1), h = Double(maxY - minY + 1)
            let unit = min(size.width / 4.4, size.height / 2.6)
            let ox = (size.width - w * unit) / 2, oy = (size.height - h * unit) / 2
            let c = dimmed ? kind.rgb.mixed(with: .ash, 0.7) : kind.rgb

            var glow = ctx
            glow.addFilter(.blur(radius: unit * 0.35))
            glow.opacity = dimmed ? 0.15 : 0.6
            for cell in cells {
                let r = CGRect(x: ox + Double(cell.x - minX) * unit, y: oy + Double(cell.y - minY) * unit,
                               width: unit, height: unit).insetBy(dx: unit * 0.07, dy: unit * 0.07)
                glow.fill(Path(roundedRect: r, cornerRadius: unit * 0.2), with: .color(c.color()))
            }
            for cell in cells {
                let r = CGRect(x: ox + Double(cell.x - minX) * unit, y: oy + Double(cell.y - minY) * unit,
                               width: unit, height: unit).insetBy(dx: unit * 0.07, dy: unit * 0.07)
                let path = Path(roundedRect: r, cornerRadius: unit * 0.2)
                ctx.fill(path, with: .linearGradient(
                    Gradient(colors: [c.lighter.color(), c.color(), c.darker.color()]),
                    startPoint: r.origin, endPoint: CGPoint(x: r.maxX, y: r.maxY)))
                ctx.stroke(path, with: .color(c.lighter.color(0.9)), lineWidth: 1)
            }
        }
    }
}

/// Frosted glass card used for side panels and the HUD.
struct GlassCard<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 6) {
            if let title {
                Text(title)
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .tracking(2)
                    .foregroundStyle(.white.opacity(0.6))
            }
            content
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(.white.opacity(0.12), lineWidth: 1))
    }
}

/// Title text with a hue-cycling gradient.
struct PrismTitle: View {
    var size: CGFloat

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Text("PRISM DROP")
                .font(.system(size: size, weight: .black, design: .rounded))
                .tracking(size * 0.06)
                .foregroundStyle(LinearGradient(
                    colors: [.pink, .orange, .yellow, .mint, .cyan, .purple, .pink],
                    startPoint: UnitPoint(x: -1 + (t * 0.25).truncatingRemainder(dividingBy: 2), y: 0),
                    endPoint: UnitPoint(x: 1 + (t * 0.25).truncatingRemainder(dividingBy: 2), y: 1)))
                .shadow(color: .pink.opacity(0.6), radius: size * 0.3)
        }
    }
}
