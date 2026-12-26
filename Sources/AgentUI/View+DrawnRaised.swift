import SwiftUI

extension View {
    /// Drawn `height` points higher, in place in the layout, for a phone's
    /// keyboard. Not on a Mac, whose list clips each row to its own frame:
    /// a row drawn above it loses its top line. Nor on the other SwiftUIs,
    /// which lack `visualEffect` (`drawsRaised`).
    func drawnRaised(by height: CGFloat) -> some View {
        #if canImport(UIKit)
        visualEffect { content, _ in content.offset(y: -height) }
        #else
        self
        #endif
    }
}

/// Whether `drawnRaised(by:)` draws anything raised.
#if canImport(UIKit)
let drawsRaised = true
#else
let drawsRaised = false
#endif
