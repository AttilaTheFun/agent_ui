import SwiftUI

/// What the thread does after a layout: at most one thing, so nothing is
/// asked for while the thread isn't where it belongs.
enum ThreadStep: Equatable, Sendable {
    /// It stands where it belongs, and needs nothing.
    case rest
    /// The thread goes to this offset, now (or is there: a scroll view keeps
    /// to its end by itself once sent to it). `seen`: how far down the rows on
    /// screen go with it (up: negative), 0 where what is read stays put.
    case move(to: CGFloat, seen: CGFloat)
    case askEarlier
    case askLater
}
