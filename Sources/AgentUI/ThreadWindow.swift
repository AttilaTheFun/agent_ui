import SwiftUI

/// Which of the thread's rows are laid out: those on screen and a few panes
/// of them either side, every one at its real height. Nothing stands in for
/// the rest, so no height is ever guessed at, and a thread of thousands of
/// rows costs what its window does. The window moves on as the reader does;
/// to the thread (ThreadScroll) that is rows coming and going like any other.
struct ThreadWindow: Equatable, Sendable {
    /// Every row, always: for a host that lays out only those on screen
    /// itself (ThreadList).
    var isWhole = false
    /// The app's rows, and the stretch of them laid out.
    private(set) var ids: [String] = []
    private(set) var range = 0..<0
    /// The tallest the pane has been, which the window is measured by: a
    /// keyboard that comes up is no reason to lay out fewer rows.
    private var tallest: CGFloat = 0

    /// How many rows a thread opens with: more than a pane of them, as a
    /// rule; `fit` sees to the rest.
    static let opening = 16
    /// What is laid out on either side of the pane, in panes: more than a
    /// fling goes through, since nothing is laid out anew while the thread
    /// coasts (ThreadStage). Past the most, some are let go of.
    static let enough: CGFloat = 6
    static let most: CGFloat = 9
    /// With less than this the thread can't wait for more.
    static let least: CGFloat = 1.5
    /// How many rows go in at either end at once, so no frame takes long.
    static let step = 12

    var startsAtFirst: Bool { range.lowerBound == 0 }
    var endsAtLast: Bool { range.upperBound == ids.count }

    /// The app's rows are now `new`. Those laid out stay so, with any that
    /// came among them; following the end, so are the new ones at it.
    mutating func take(_ new: [String], following: Bool) {
        let had = Set(ids[range])
        ids = new
        guard !isWhole else {
            range = 0..<new.count
            return
        }
        guard !following else {
            let first = new.firstIndex { had.contains($0) } ?? 0
            range = max(first, new.count - max(Self.opening, had.count))..<new.count
            return
        }
        if let first = new.firstIndex(where: { had.contains($0) }), let last = new.lastIndex(where: { had.contains($0) }) {
            range = first..<(last + 1)
        } else {
            range = max(0, new.count - Self.opening)..<new.count
        }
    }

    /// To the thread's last rows, wherever the window was.
    mutating func goToEnd() {
        if !endsAtLast { range = max(0, ids.count - Self.opening)..<ids.count }
    }

    /// A step towards the window there should be around the pane in `layout`,
    /// a layout of the rows in it now. `urgent`: the
    /// reader may come to the window's edge before the next.
    mutating func fit(_ layout: ThreadLayout) -> (changed: Bool, urgent: Bool) {
        let rows = layout.rows
        guard !isWhole, layout.pane > 0, rows.count == range.count, let first = rows.first, let last = rows.last else { return (false, false) }
        tallest = max(tallest, layout.pane)
        let above = layout.offset - first.top, below = last.bottom - (layout.offset + layout.pane)
        let keep = tallest * (Self.enough + Self.most) / 2
        var lower = range.lowerBound, upper = range.upperBound
        if above < tallest * Self.enough {
            lower = max(0, lower - Self.step)
        } else if above > tallest * Self.most {
            lower += rows.prefix { layout.offset - $0.bottom > keep }.count
        }
        if below < tallest * Self.enough {
            upper = min(ids.count, upper + Self.step)
        } else if below > tallest * Self.most {
            upper -= rows.reversed().prefix { $0.top - layout.offset - layout.pane > keep }.count
        }
        guard lower..<upper != range else { return (false, false) }
        let urgent = (above < tallest * Self.least && lower < range.lowerBound) || (below < tallest * Self.least && upper > range.upperBound)
        range = lower..<upper
        return (true, urgent)
    }
}
