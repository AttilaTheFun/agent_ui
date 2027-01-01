import SwiftUI

/// Where the thread stands and what it asks for, with nothing drawn and no
/// clock.
///
/// A layout says what happened. The same rows in the same room, somewhere
/// else: the reader moved the thread, and where it is now is where it is
/// held. Anything else (rows come, gone, grown, measured; the keyboard, the
/// window) is the same to it: the thread goes back to where it is held, in
/// one step. Nothing here asks what kind of change it was.
struct ThreadScroll: Sendable {
    private(set) var hold: ThreadHold = .end
    /// The last layout, the thread where it was sent if it was.
    private(set) var last: ThreadLayout?
    /// Where the thread was last sent, and from where, until the scroll view
    /// says it has moved: what it says till then is what it said before.
    private var sent: (from: CGFloat, to: CGFloat)?
    /// How often it then said the thread was somewhere else altogether: a
    /// scroll view whose content or room shrinks goes to its own new end
    /// first. The thread is sent again, and not for ever.
    private var strayed = 0
    private var earlier = ThreadPages()
    private var later = ThreadPages()

    /// How near the end counts as at it, for a reader on the way down.
    static let endSlack: CGFloat = 60

    /// Further than this from where it was sent, or from where it was, is not
    /// a finger's doing on the way.
    static let stray: CGFloat = 120

    var following: Bool { hold == .end }

    /// The thread has been laid out: the one step that is due. `dragged`:
    /// only for a host that guesses at heights, and so lays the thread out
    /// anew as the reader drags it.
    mutating func laidOut(_ layout: ThreadLayout, edges: ThreadEdges, dragged: Bool = false) -> ThreadStep {
        var layout = layout
        var strays = false
        if let sent {
            if abs(layout.offset - sent.from) < ThreadLayout.slack {
                layout.offset = sent.to
            } else {
                self.sent = nil
                strays = strayed < 3 && abs(layout.offset - sent.to) > Self.stray && abs(layout.offset - sent.from) > Self.stray
                strayed = strays ? strayed + 1 : 0
            }
        }
        // The same rows in the same room, but the scroll view has others, and
        // what it says of the offset goes with those: no word of the reader's.
        if let last, last.told != layout.told, last.sameRoom(as: layout) {
            self.last?.told = layout.told
            return .rest
        }
        defer { last = layout }
        var moved = false
        if let last, !strays, dragged || last.sameRoom(as: layout) {
            if let held = offset(in: layout), abs(held - layout.offset) <= ThreadLayout.slack {
                // Where it was sent, or where it was.
            } else {
                moved = true
                readerMoved(from: last, to: layout, edges: edges)
            }
        } else {
            handOver(to: layout)
            if let offset = offset(in: layout) {
                let seen = seen(at: offset, in: layout)
                if abs(offset - layout.offset) > ThreadLayout.slack {
                    send(&layout, to: offset)
                    return .move(to: offset, seen: seen)
                }
                // There already: a scroll view that has been sent to its end
                // goes with it by itself.
                if hold == .end, abs(seen) > ThreadLayout.slack { return .move(to: offset, seen: seen) }
            }
        }
        // On the end, however it came there.
        if edges.atEnd, layout.below <= ThreadLayout.slack { hold = .end }
        if let past = edges.earlier, earlier.asks(past: past, distance: layout.offset, pane: layout.pane, moved: moved) { return .askEarlier }
        if let past = edges.later, later.asks(past: past, distance: layout.below, pane: layout.pane, moved: moved) { return .askLater }
        return .rest
    }

    /// The reader takes hold of the thread.
    mutating func readerBegan() {
        earlier.readerBegan()
        later.readerBegan()
    }

    /// To the end, by the reader's word (a message sent, the pill): the step
    /// there from where the thread is.
    mutating func goToEnd() -> ThreadStep {
        hold = .end
        guard var layout = last, layout.below > ThreadLayout.slack else { return .rest }
        let seen = layout.offset - layout.end
        send(&layout, to: layout.end)
        last = layout
        return .move(to: layout.offset, seen: seen)
    }

    private mutating func send(_ layout: inout ThreadLayout, to offset: CGFloat) {
        sent = (sent?.from ?? layout.offset, offset)
        layout.offset = offset
    }

    /// The end is held only where the rows go to it, and let go of by any
    /// move up: a reader who goes up a little isn't taken back down.
    private mutating func readerMoved(from last: ThreadLayout, to layout: ThreadLayout, edges: ThreadEdges) {
        let down = layout.offset >= last.offset
        if edges.atEnd, layout.below <= (down ? Self.endSlack : ThreadLayout.slack) {
            hold = .end
        } else if let row = layout.visible.first ?? layout.rows.last {
            hold = .row(row.id, y: row.top - layout.offset)
        } else {
            hold = .host
        }
    }

    /// A held row that is gone hands over to the nearest one that was on
    /// screen and stays, where that one stood.
    private mutating func handOver(to layout: ThreadLayout) {
        guard case .row(let held, let y) = hold, let last, !layout.rows.contains(where: { $0.id == held }) else { return }
        let top = last.offset + y
        let stays = Set(layout.rows.map(\.id))
        let next = last.visible.filter { stays.contains($0.id) }.min { abs($0.top - top) < abs($1.top - top) }
        // None: the thread was replaced whole, and is read from its end.
        hold = next.map { .row($0.id, y: $0.top - last.offset) } ?? .end
    }

    /// The offset that puts the thread where it is held, in `layout`; nil
    /// where the host holds it.
    private func offset(in layout: ThreadLayout) -> CGFloat? {
        switch hold {
        case .end: layout.end
        case .row(let id, let y): layout.rows.first { $0.id == id }.map { min(max(0, $0.top - y), layout.end) }
        case .host: nil
        }
    }

    /// How far down the screen what was on it goes, with the thread at
    /// `offset` in `layout`: 0 when nothing of it is left.
    private func seen(at offset: CGFloat, in layout: ThreadLayout) -> CGFloat {
        guard let last else { return 0 }
        guard !layout.rows.isEmpty else { return last.offset - offset }
        for row in last.visible.reversed() {
            if let now = layout.rows.first(where: { $0.id == row.id }) { return (now.top - offset) - (row.top - last.offset) }
        }
        return 0
    }
}
