import SwiftUI

extension View {
    /// Drawn `height` points higher, in place in the layout. Not on the
    /// other SwiftUIs, which lack `visualEffect`: there nothing is drawn
    /// raised (`drawsRaised`).
    func drawnRaised(by height: CGFloat) -> some View {
        #if canImport(UIKit) || canImport(AppKit)
        visualEffect { content, _ in content.offset(y: -height) }
        #else
        self
        #endif
    }
}

/// Whether `drawnRaised(by:)` draws anything raised.
#if canImport(UIKit) || canImport(AppKit)
let drawsRaised = true
#else
let drawsRaised = false
#endif
