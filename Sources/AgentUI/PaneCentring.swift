import Observation
import SwiftUI

/// The room a Mac's list keeps beside its rows on the trailing side (its
/// scroller's), so that the transcript's column can keep the same room on
/// its leading side and be centred in the pane, as the composer is (#107):
/// the column then has the composer's width and centre. Widths, not
/// positions, as before #107: the list's own width (the pane's) against a
/// row's. iOS, iPadOS and Isomer keep none (0 there), so nothing moves.
@MainActor
@Observable
final class PaneCentring {
    var leading: CGFloat = 0

    /// The list's whole width, and a row's (whichever last changed size: a
    /// list lays out only the rows on screen).
    @ObservationIgnored var pane: CGFloat = 0 {
        didSet { if pane != oldValue { measure() } }
    }
    @ObservationIgnored var row: CGFloat = 0 {
        didSet { if row != oldValue { measure() } }
    }

    /// Whole points, and only a change written.
    private func measure() {
        guard pane > 0, row > 0 else { return }
        let leading = max(0, (pane - row).rounded())
        if leading != self.leading { self.leading = leading }
    }
}
