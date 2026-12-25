import Observation
import SwiftUI

/// The room a Mac's list keeps beside its rows on the trailing side (its
/// scroller's) beyond what it keeps on the leading side, so the
/// transcript's column can keep the same on its leading side and be
/// centred in the pane, as the composer is (#107): the column then has the
/// composer's width and centre. The list's frame and a row's, both in the
/// window: a list's own insets, the same on both sides, cancel out; only the
/// scroller's room is left. iOS, iPadOS and Isomer keep none (0 there), so
/// nothing moves.
@MainActor
@Observable
final class PaneCentring {
    var leading: CGFloat = 0

    /// The list's frame, and a row's (whichever last changed: a list lays
    /// out only the rows on screen).
    @ObservationIgnored var pane: CGRect = .zero {
        didSet { if pane != oldValue { measure() } }
    }
    @ObservationIgnored var row: CGRect = .zero {
        didSet { if row != oldValue { measure() } }
    }

    /// Whole points, and only a change written. The row's own leading
    /// padding (`leading`) is inside its frame, so it doesn't feed back.
    /// Only a row inside its list counts: Isomer's on Android gives a row's
    /// frame without what is beside the list (a split view's sidebar), and
    /// twice the sidebar's width pushed the messages out of sight.
    private func measure() {
        guard pane.width > 0, row.width > 0, row.minX >= pane.minX - 1, row.maxX <= pane.maxX + 1 else { return }
        let before = row.minX - pane.minX
        let after = pane.maxX - row.maxX
        let leading = max(0, (after - before).rounded())
        if leading != self.leading { self.leading = leading }
    }
}
