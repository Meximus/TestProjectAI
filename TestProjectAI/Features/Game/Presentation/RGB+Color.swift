import SwiftUI

extension RGB {
    /// The SwiftUI color for drawing. Kept out of Domain so the game logic doesn't depend on SwiftUI.
    func color(_ opacity: Double = 1) -> Color { Color(red: r, green: g, blue: b).opacity(opacity) }
}
