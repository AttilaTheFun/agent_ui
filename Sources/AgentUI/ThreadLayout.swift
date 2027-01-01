import SwiftUI

/// The thread as it has just been laid out, in points.
struct ThreadLayout: Equatable, Sendable {
    /// A row that is laid out, its top from the top of the content.
    struct Row: Equatable, Sendable {
        var id: String
        var top: CGFloat
        var height: CGFloat
        var bottom: CGFloat { top + height }
    }

    /// The rows, in the thread's order. None where the host lays them out
    /// and keeps what is read in place by itself (ThreadList).
    var rows: [Row]
    /// How much empty space there is above the thread in the content
    /// (ThreadOrigin).
    var start: CGFloat = 0
    /// How far down the content the pane's top edge is, under the bars.
    var offset: CGFloat
    /// How tall the pane is between the bars and the composer.
    var pane: CGFloat
    /// How tall the content is, as far as the thread goes: without the empty
    /// space under it.
    var content: CGFloat
    /// The pane and the content as the scroll view had them when it told of
    /// the offset. It may be ahead of the rows, or behind them.
    var told = Told()

    struct Told: Equatable, Sendable {
        var pane: CGFloat = 0
        var content: CGFloat = 0
    }

    /// The offset at the end.
    var end: CGFloat { max(0, content - pane) }
    /// How much of the thread is above the pane, and how much under it.
    var above: CGFloat { offset - start }
    var below: CGFloat { end - offset }

    /// The rows on screen.
    var visible: [Row] { rows.filter { $0.bottom > offset && $0.top < offset + pane } }

    /// Less than this is no difference: a point is drawn in two or three
    /// pixels, and a scroll view rounds to one.
    static let slack: CGFloat = 0.5

    /// A length as the thread takes it, to an eighth of a point: the same
    /// place told twice may differ in its last digits.
    static func whole(_ length: CGFloat) -> CGFloat { (length * 8).rounded() / 8 }

    /// A row's height as it is laid out: whole pixels, `scale` to a point.
    static func pixels(_ height: CGFloat, scale: CGFloat) -> CGFloat { (height * scale - 0.01).rounded(.up) / scale }

    /// Whether `other` is laid out as this is, wherever the thread stands.
    func sameRoom(as other: ThreadLayout) -> Bool {
        pane == other.pane && content == other.content && rows == other.rows
    }
}
