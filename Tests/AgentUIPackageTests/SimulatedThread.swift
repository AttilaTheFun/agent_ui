import SwiftUI
import XCTest
@testable import AgentUI

/// A thread with its app and its reader, with nothing drawn: a conversation,
/// the stretch of it the app holds, the rows of those that are laid out
/// (ThreadWindow), and a scroll view that does as ThreadScroll says. What a
/// real one does, a step at a time.
struct SimulatedThread {
    /// The conversation: every row's id and height.
    var all: [(id: String, height: CGFloat)]
    /// The rows of it the app holds.
    private(set) var held: Range<Int>
    var pane: CGFloat = 700
    var offset: CGFloat = 0
    /// The scroll view goes elsewhere before it goes where it is sent.
    var strays = false
    /// The scroll view keeps to its end by itself, as one sent there does, and
    /// says so before the rows are told (ThreadStage).
    var keepsEnd = false
    private(set) var scroll = ThreadScroll()
    private(set) var window = ThreadWindow()
    private(set) var origin = ThreadOrigin.top(0)
    private(set) var spaceBelow: CGFloat = 0
    /// On its way, with a finger or after one: the scroll view can't be sent
    /// anywhere.
    private(set) var moving = false
    /// How often the reader was past every row laid out.
    private(set) var overtaken = 0
    /// How often rows that went in above had no space there, and went again.
    private(set) var wait = 0
    /// The heights of the rows that have been laid out.
    private var heights: [String: CGFloat] = [:]
    /// How often its content got shorter than it was far down.
    private(set) var shortened = 0
    /// The pages asked for, in order.
    private(set) var asked: [ThreadStep] = []
    /// The most rows ever laid out at once, and how far the thread was seen
    /// to go by itself.
    private(set) var most = 0
    private(set) var seen: [CGFloat] = []

    static let header = TranscriptMetrics.edgeRowHeight
    static let footer: CGFloat = 50

    init(_ count: Int, held: Range<Int>, height: (Int) -> CGFloat = { CGFloat(30 + $0 * 37 % 400) }) {
        all = (0..<count).map { ("row \($0)", height($0)) }
        self.held = held
        window.take(all[held].map(\.id), following: true)
        draw()
        settle()
    }

    /// The rows laid out, from the top, as a stack does.
    func layOut() -> ThreadLayout {
        let laid = all[held][(held.lowerBound + window.range.lowerBound)..<(held.lowerBound + window.range.upperBound)]
        let start = origin.start([(nil, Self.header)] + laid.map { ($0.id, $0.height) })
        var top = start + Self.header
        let rows = laid.map { row in
            defer { top += row.height }
            return ThreadLayout.Row(id: row.id, top: top, height: row.height)
        }
        let content = top + Self.footer
        return ThreadLayout(rows: rows, start: start, offset: offset, pane: pane, content: content, told: ThreadLayout.Told(pane: pane, content: content))
    }

    private var edges: ThreadEdges {
        ThreadEdges(earlier: window.startsAtFirst && held.lowerBound > 0 ? all[held.lowerBound].id : nil,
                    later: window.endsAtLast && held.upperBound < all.count ? all[held.upperBound - 1].id : nil,
                    atEnd: window.endsAtLast && held.upperBound == all.count)
    }

    private var more: Bool { held.lowerBound > 0 }

    private mutating func known(_ layout: ThreadLayout) {
        for row in layout.rows { heights[row.id] = row.height }
    }

    private mutating func draw(at place: ThreadOrigin? = nil) {
        origin = place ?? window.origin(after: scroll.last, resting: !moving, more: more)
        spaceBelow = window.spaceBelow(at: origin, after: scroll.last, following: scroll.following)
    }

    /// Lays out and steps until the thread rests. In place from the first
    /// step: it is never drawn anywhere else on the way.
    mutating func settle(file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<80 {
            var layout = layOut()
            // No further down than its content goes, whatever it is sent to.
            let lowest = max(0, layout.content + spaceBelow - pane)
            if offset > lowest + ThreadLayout.slack { shortened += 1 }
            if !strays, offset > lowest {
                offset = lowest
                layout = layOut()
            }
            if keepsEnd, scroll.following, let last = scroll.last, !last.sameRoom(as: layout), layout.end != offset {
                offset = layout.end
                // First its own word, with the rows as they were; then theirs.
                var ahead = last
                (ahead.offset, ahead.told) = (offset, layout.told)
                XCTAssertEqual(scroll.laidOut(ahead, edges: edges), .rest, file: file, line: line)
                XCTAssertTrue(scroll.following, "taken for the reader", file: file, line: line)
                layout = layOut()
            }
            most = max(most, layout.rows.count)
            switch scroll.laidOut(layout, edges: edges) {
            case .move(let to, let by):
                // A scroll view says where it was for a pass more, and lays
                // out again meanwhile.
                switch scroll.laidOut(layout, edges: edges) {
                case .rest: break
                case .move: XCTFail("sent twice", file: file, line: line)
                case let ask: asked.append(ask)
                }
                // And one whose content got shorter than it is far down goes
                // to its own new end first.
                let lowest = layout.end + spaceBelow
                if strays, offset > lowest + ThreadLayout.slack, abs(lowest - to) > ThreadScroll.stray {
                    offset = lowest
                    guard case .move(let again, _) = scroll.laidOut(layOut(), edges: edges) else {
                        XCTFail("taken for the reader", file: file, line: line)
                        return
                    }
                    XCTAssertEqual(again, to, accuracy: 1, file: file, line: line)
                }
                offset = to
                if abs(by) > ThreadLayout.slack { seen.append(by) }
                continue
            case .rest: break
            case let ask: asked.append(ask)
            }
            known(layout)
            let fits = window.fit(layout, heights: heights, resting: true)
            guard fits.changed || window.hasLeft(spaceBelow) || window.isSpaceDue(layout, more: more) else { return }
            draw()
        }
        XCTFail("never at rest: \(scroll.hold)", file: file, line: line)
    }

    /// The app holds these rows now.
    mutating func hold(_ range: Range<Int>, file: StaticString = #filePath, line: UInt = #line) {
        held = range
        window.take(all[range].map(\.id), following: scroll.following)
        draw()
        settle(file: file, line: line)
    }

    /// Flicks, one begun before the last has run out, in the frames a screen
    /// draws: the thread is never at rest, and can't be sent anywhere. Each
    /// goes `speed` points a frame at first. How many frames it stood at an
    /// edge that isn't the thread's own, as far as the app holds it.
    /// `late`: so many frames pass before rows that are due are there.
    mutating func flick(_ times: Int, speed: CGFloat, frames: Int = 18, late: Int = 0, pages: Bool = false, file: StaticString = #filePath, line: UInt = #line) -> Int {
        moving = true
        var stood = 0
        for frame in 0..<(times * frames) {
            if frame % frames == 0 { scroll.readerBegan() }
            var layout = layOut()
            let now = speed * pow(0.985, CGFloat(frame % frames))
            // Where the rows end, whatever empty space there is above them.
            offset = min(max(window.startsAtFirst ? layout.start : 0, offset + now), layout.end + spaceBelow)
            if window.startsAtFirst ? false : offset <= 0 { stood += 1 }
            if !window.endsAtLast, offset >= layout.end + spaceBelow { stood += 1 }
            layout = layOut()
            switch scroll.laidOut(layout, edges: edges, moving: true) {
            case .move: XCTFail("sent somewhere on the way", file: file, line: line)
            case .rest: break
            case let ask:
                asked.append(ask)
                // Where there is no space above, a page waits for the thread to rest.
                if pages, ask == .askEarlier, layout.start >= ThreadWindow.low {
                    held = max(0, held.lowerBound - 100)..<held.upperBound
                    window.take(all[held].map(\.id), following: false)
                    draw()
                    continue
                }
            }
            guard late == 0 || frame % (late + 1) == 0 else { continue }
            var next = window
            if let row = next.catchUp(layout) {
                window = next
                let y = window.ids.first == row ? Self.header : 0
                scroll.readsOn(at: row, y: y)
                draw(at: .row(row, at: offset + y))
                XCTAssertFalse(layOut().visible.isEmpty, "nothing there", file: file, line: line)
                overtaken += 1
                continue
            }
            known(layout)
            let fits = next.fit(layout, heights: heights, resting: false)
            // What can wait goes in every third frame.
            if fits.changed, fits.urgent || frame % 3 == 0 {
                let before = places
                window = next
                draw()
                // Taller than the space above, some go again.
                let laid = layOut()
                known(laid)
                if let row = layout.visible.first, let now = laid.rows.first(where: { $0.id == row.id }), abs(now.top - row.top) > ThreadLayout.slack {
                    XCTAssertTrue(window.keeps(row.id, at: row.top, in: laid), "no space left", file: file, line: line)
                    draw(at: .row(row.id, at: row.top))
                    wait += 1
                }
                for (id, y) in places { if let was = before[id] { XCTAssertEqual(y, was, accuracy: 0.01, "\(id) moved on the way", file: file, line: line) } }
            }
            most = max(most, window.range.count)
            if late == 0 { XCTAssertGreaterThanOrEqual(offset, layOut().start, "the empty space is seen", file: file, line: line) }
        }
        moving = false
        settle(file: file, line: line)
        return stood
    }

    /// The reader's finger, in the steps a screen draws: as far as there are
    /// rows to go through.
    mutating func drag(by points: CGFloat, step: CGFloat = 120, file: StaticString = #filePath, line: UInt = #line) {
        scroll.readerBegan()
        var left = abs(points)
        while left > 0 {
            let layout = layOut()
            let to = min(max(layout.start, offset + (points < 0 ? -min(step, left) : min(step, left))), layout.end)
            guard to != offset else { return }
            offset = to
            left -= step
            settle(file: file, line: line)
        }
    }

    /// To about a row, as the scroll bar is dragged: in steps, each past all
    /// that is laid out.
    mutating func goTo(row index: Int) {
        for _ in 0..<2000 {
            guard let at = all.firstIndex(where: { $0.id == scroll.last?.visible.first?.id }), at > index else { return }
            drag(by: -400)
        }
    }

    /// Sent to its end as it coasts, it goes on for a while as it was going.
    mutating func coastsOnToTheEnd(frames: Int, speed: CGFloat, file: StaticString = #filePath, line: UInt = #line) {
        moving = true
        window.goToEnd()
        draw()
        if case .move(let to, _) = scroll.goToEnd(coasting: true) { offset = to }
        for frame in 0..<frames {
            offset += speed * pow(0.97, CGFloat(frame))
            guard case .move(let to, _) = scroll.laidOut(layOut(), edges: edges, moving: true) else {
                XCTFail("let go on", file: file, line: line)
                return
            }
            offset = to
        }
        moving = false
        scroll.rests()
        settle(file: file, line: line)
    }

    mutating func goToEnd() {
        window.goToEnd()
        draw()
        if case .move(let to, _) = scroll.goToEnd() { offset = to }
        settle()
    }

    /// Where each row on screen is.
    var places: [String: CGFloat] {
        let layout = layOut()
        return Dictionary(uniqueKeysWithValues: layout.visible.map { ($0.id, $0.top - layout.offset) })
    }

    /// How far the thread is from its end, of all the app holds.
    var below: CGFloat { window.endsAtLast ? layOut().below : .infinity }
}
