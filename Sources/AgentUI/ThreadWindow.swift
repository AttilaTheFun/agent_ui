import SwiftUI

/// Which of the thread's rows are laid out: those on screen and a few panes
/// of them either side, every one at its real height, so a thread of
/// thousands of rows costs what its window does. Empty space stands for the
/// rest, by a guess at their height that nothing read depends on. The window
/// moves on as the reader does, on the way too; to the thread (ThreadScroll)
/// that is rows coming and going like any other.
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
    /// A row's height, as a rule.
    private var typical: CGFloat = 80

    /// How many rows a thread opens with: more than a pane of them, as a
    /// rule; `fit` sees to the rest.
    static let opening = 16
    /// What is laid out on either side of the pane, in panes. Past the most,
    /// some are let go of.
    static let enough: CGFloat = 6
    static let most: CGFloat = 9
    /// With less than this the thread can't wait for more.
    static let least: CGFloat = 3
    /// How many rows go in at either end at once, so no frame takes long.
    static let step = 12
    /// The empty space above the rows stands for those before them, by the
    /// height they have as a rule, and this much more, in points: they may be
    /// taller. With less than `low` it is put right.
    static let spare: CGFloat = 10_000
    static let low: CGFloat = 6_000
    /// How near its first row, in panes, the thread ends there, with no
    /// space above: further than one finger takes it.
    static let near: CGFloat = 2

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

    /// The reader has overtaken the rows, and sees none of them in `layout`:
    /// the window goes to those that are about there, by the height they have
    /// as a rule. The one that is now at the pane's top; the rest are laid out
    /// around it.
    mutating func catchUp(_ layout: ThreadLayout) -> String? {
        guard !isWhole, layout.pane > 0, rows(in: layout), layout.visible.isEmpty, let first = layout.rows.first, let last = layout.rows.last else { return nil }
        let index = layout.offset < first.top
            ? max(0, range.lowerBound - 1 - Int((first.top - layout.offset) / typical))
            : min(ids.count - 1, range.upperBound + Int((layout.offset - last.bottom) / typical))
        range = max(0, index - Self.opening / 2)..<min(ids.count, index + Self.opening)
        return ids[index]
    }

    private func rows(in layout: ThreadLayout) -> Bool { !layout.rows.isEmpty && layout.rows.count == range.count }

    /// A step towards the window there should be around the pane in `layout`,
    /// a layout of the rows in it now. `resting`: the thread is still, and can
    /// be put right if there is no space above for the rows to go into.
    /// `urgent`: the reader may come to the window's edge before the next.
    mutating func fit(_ layout: ThreadLayout, resting: Bool) -> (changed: Bool, urgent: Bool) {
        let rows = layout.rows
        guard !isWhole, layout.pane > 0, self.rows(in: layout), let first = rows.first, let last = rows.last else { return (false, false) }
        tallest = max(tallest, layout.pane)
        typical = max(20, (last.bottom - first.top) / CGFloat(rows.count))
        let above = layout.offset - first.top, below = last.bottom - (layout.offset + layout.pane)
        let keep = tallest * (Self.enough + Self.most) / 2
        var lower = range.lowerBound, upper = range.upperBound
        if above < tallest * Self.enough {
            // No more than there is space for, were they all three times as
            // tall as most.
            lower = max(0, lower - (resting ? Self.step : min(Self.step, Int(layout.start / (typical * 3)))))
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

    /// The space there should be above the thread, which is in `layout` now:
    /// none near its very top, so that the scroll view ends there, and else
    /// room for the rows before those laid out. `more`: pages can be asked
    /// for past the first.
    private func space(_ layout: ThreadLayout?, more: Bool) -> CGFloat {
        if startsAtFirst, !more || layout.map({ $0.above < max(tallest, $0.pane) * Self.near }) ?? true { return 0 }
        return (CGFloat(range.lowerBound) * typical + Self.spare).rounded()
    }

    /// The same for those after them, under the thread.
    private var spaceAfter: CGFloat { endsAtLast ? 0 : (CGFloat(ids.count - range.upperBound) * typical + Self.spare).rounded() }

    /// The space under the rows, laid out from `origin` after `layout`. What
    /// goes from above them as the thread is moved up is under them at first:
    /// a scroll view whose content gets shorter than it is far down goes to
    /// its new end before it goes where it is sent. (`following`: it is to.)
    func spaceBelow(at origin: ThreadOrigin, after layout: ThreadLayout?, following: Bool) -> CGFloat {
        guard case .top(let space) = origin, let layout, !following else { return spaceAfter }
        return spaceAfter + max(0, layout.start - space)
    }

    /// Whether there is more than stands for rows, and can go.
    func hasLeft(_ below: CGFloat) -> Bool { below > (endsAtLast ? 0 : spaceAfter + Self.spare) }

    /// How much more space there should be above (less: negative); nil with
    /// enough there, or, for a thread that rests, about as much as there are
    /// rows.
    func spaceDue(_ layout: ThreadLayout, resting: Bool, more: Bool) -> CGFloat? {
        let space = space(layout, more: more), due = space - layout.start
        let isFar = space == 0 ? due < 0 : layout.start < Self.low || resting && abs(due) > max(Self.spare, space / 4)
        return isFar ? due : nil
    }

    /// Where the rows in the window go, after those in `layout`: what is read
    /// stays where it is in the content. Only a thread that rests has its
    /// space above put right with its rows, and is moved along with it.
    func origin(after layout: ThreadLayout?, resting: Bool, more: Bool) -> ThreadOrigin {
        guard !isWhole else { return .top(0) }
        let now = Set(ids[range])
        if let layout, !resting || spaceDue(layout, resting: true, more: more) == nil, let row = layout.visible.first(where: { now.contains($0.id) }) {
            return .row(row.id, at: row.top)
        }
        return .top(space(layout, more: more))
    }
}
