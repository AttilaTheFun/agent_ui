import SwiftUI

/// When to ask for the next page at one edge of the thread: as the reader
/// comes near it, once for each row the edge has had.
struct ThreadPages: Equatable, Sendable {
    /// How near is near, in panes: a page is asked for before its edge is
    /// reached.
    static let near: CGFloat = 2

    /// The edge's message when a page was last asked for.
    private var asked: String?

    /// Whether to ask now, with `message` at the edge and the edge
    /// `distance` away. `moved`: by the reader. A page that went in asks for
    /// no other by itself, unless the edge is still in view: it was all part
    /// of a row that was there (a run of tool calls), or shorter than the
    /// pane.
    mutating func asks(past message: String?, distance: CGFloat, pane: CGFloat, moved: Bool) -> Bool {
        guard pane > 0, let message else { return false }
        guard distance < pane * Self.near else {
            asked = nil
            return false
        }
        guard message != asked, moved || distance < TranscriptMetrics.edgeRowHeight else { return false }
        asked = message
        return true
    }

    /// The reader takes the thread anew: a page that never came may be asked
    /// for again.
    mutating func readerBegan() { asked = nil }
}
