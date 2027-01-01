import SwiftUI

/// Where the thread stands, whatever its rows do: the one thing that says
/// so. Only the reader changes it.
enum ThreadHold: Equatable, Sendable {
    /// On its end: rows that come are followed.
    case end
    /// On a row being read, its top `y` points under the pane's top edge
    /// (negative: cut off above).
    case row(String, y: CGFloat)
    /// Somewhere else, which the host's own list keeps (ThreadList).
    case host
}
