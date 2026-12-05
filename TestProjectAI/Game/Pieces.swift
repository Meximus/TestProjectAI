import SwiftUI

/// A simple RGB color that is cheap to mix and convert (used heavily by the renderer).
struct RGB: Equatable {
    var r: Double, g: Double, b: Double

    func mixed(with o: RGB, _ t: Double) -> RGB {
        RGB(r: r + (o.r - r) * t, g: g + (o.g - g) * t, b: b + (o.b - b) * t)
    }
    var lighter: RGB { mixed(with: .white, 0.45) }
    var darker: RGB { mixed(with: RGB(r: 0, g: 0, b: 0.08), 0.45) }
    func color(_ opacity: Double = 1) -> Color { Color(red: r, green: g, blue: b).opacity(opacity) }

    static let white = RGB(r: 1, g: 1, b: 1)
    static let ash = RGB(r: 0.33, g: 0.35, b: 0.45)
}

struct Cell: Hashable {
    var x: Int, y: Int
}

/// The seven four-block shapes.
enum PieceKind: Int, CaseIterable {
    case i, o, t, s, z, j, l

    /// Size of the square bounding box the shape rotates inside.
    var boxSize: Int {
        switch self {
        case .i: 4
        case .o: 2
        default: 3
        }
    }

    /// Cells for rotation 0, in box coordinates (y grows downward).
    private var baseCells: [Cell] {
        switch self {
        case .i: [Cell(x: 0, y: 1), Cell(x: 1, y: 1), Cell(x: 2, y: 1), Cell(x: 3, y: 1)]
        case .o: [Cell(x: 0, y: 0), Cell(x: 1, y: 0), Cell(x: 0, y: 1), Cell(x: 1, y: 1)]
        case .t: [Cell(x: 1, y: 0), Cell(x: 0, y: 1), Cell(x: 1, y: 1), Cell(x: 2, y: 1)]
        case .s: [Cell(x: 1, y: 0), Cell(x: 2, y: 0), Cell(x: 0, y: 1), Cell(x: 1, y: 1)]
        case .z: [Cell(x: 0, y: 0), Cell(x: 1, y: 0), Cell(x: 1, y: 1), Cell(x: 2, y: 1)]
        case .j: [Cell(x: 0, y: 0), Cell(x: 0, y: 1), Cell(x: 1, y: 1), Cell(x: 2, y: 1)]
        case .l: [Cell(x: 2, y: 0), Cell(x: 0, y: 1), Cell(x: 1, y: 1), Cell(x: 2, y: 1)]
        }
    }

    /// Cells for a rotation (0...3, clockwise), in box coordinates.
    func cells(rotation: Int) -> [Cell] {
        let n = boxSize
        var cells = baseCells
        for _ in 0..<(((rotation % 4) + 4) % 4) {
            cells = cells.map { Cell(x: n - 1 - $0.y, y: $0.x) }
        }
        return cells
    }

    /// Prism Drop's own neon palette.
    var rgb: RGB {
        switch self {
        case .i: RGB(r: 1.00, g: 0.32, b: 0.62)  // hot pink
        case .o: RGB(r: 1.00, g: 0.76, b: 0.22)  // amber
        case .t: RGB(r: 0.66, g: 0.42, b: 1.00)  // violet
        case .s: RGB(r: 0.45, g: 1.00, b: 0.48)  // lime
        case .z: RGB(r: 1.00, g: 0.45, b: 0.30)  // coral
        case .j: RGB(r: 0.30, g: 0.62, b: 1.00)  // azure
        case .l: RGB(r: 0.20, g: 0.95, b: 0.86)  // teal
        }
    }
}

struct Piece {
    var kind: PieceKind
    var rotation = 0
    var x: Int
    var y: Int

    var cells: [Cell] {
        kind.cells(rotation: rotation).map { Cell(x: $0.x + x, y: $0.y + y) }
    }

    func moved(dx: Int = 0, dy: Int = 0) -> Piece {
        var p = self
        p.x += dx
        p.y += dy
        return p
    }

    func rotated(_ dir: Int) -> Piece {
        var p = self
        p.rotation = (rotation + dir + 4) % 4
        return p
    }
}

/// A queued piece with a stable identity so the "Next" column can animate as it shifts.
struct QueuedPiece: Identifiable, Equatable {
    let id: Int
    let kind: PieceKind
}
