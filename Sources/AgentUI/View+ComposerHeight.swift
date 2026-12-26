import SwiftUI

/// Whether the thread's room changes in one step, which the thread then
/// takes in one step too: on a Mac, where it is the composer growing by a
/// line (or the window). Elsewhere it is mostly a keyboard, which takes its
/// time, and the thread eases with it.
#if os(macOS)
let roomChangesAtOnce = true
#else
let roomChangesAtOnce = false
#endif

extension View {
    /// Runs `action` when the composer below the thread changes height, on
    /// a Mac. Elsewhere the change reaches the scroll view as a change in
    /// its visible height (`onVisibleHeightChange`), which already keeps
    /// the bottom in view; doing it twice there would fight the send's own
    /// scroll.
    @ViewBuilder func onComposerHeightChange(_ height: CGFloat, _ action: @escaping () -> Void) -> some View {
        #if os(macOS)
        onChange(of: height) { old, new in
            if old > 0, old != new { action() }
        }
        #else
        self
        #endif
    }
}
