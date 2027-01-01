import SwiftUI
import XCTest
@testable import AgentUI

/// Where the thread stands (ThreadScroll, ThreadWindow): whatever the rows
/// do, what is read stays where it is, the end stays the end, and a page is
/// asked for once.
final class ThreadScrollTests: XCTestCase {
    private func assertSame(_ now: [String: CGFloat], _ before: [String: CGFloat], _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        let shared = before.keys.filter { now[$0] != nil }
        XCTAssertFalse(shared.isEmpty, "\(what): nothing that was read is on screen", file: file, line: line)
        for id in shared { XCTAssertEqual(now[id]!, before[id]!, accuracy: 1, "\(what): \(id) moved", file: file, line: line) }
    }

    func testAPageOfEarlierRowsMovesNothingAndIsAskedForOnce() {
        var thread = SimulatedThread(500, held: 400..<500)
        XCTAssertEqual(thread.asked, [], "a thread on its end is far from its start")
        // To the very top in one go, the page on its way and then there.
        thread.drag(by: -100_000)
        XCTAssertEqual(thread.asked, [.askEarlier], "asked again with the page on its way")
        XCTAssertEqual(thread.offset, 0)
        let before = thread.places
        thread.hold(300..<500)
        assertSame(thread.places, before, "a page put in above")
        XCTAssertEqual(thread.asked, [.askEarlier], "the page brought another ask with it")
        XCTAssertGreaterThan(thread.offset, thread.pane, "the spinner is still in view")
    }

    func testCatchingUpAndLettingGoStayAtTheEnd() {
        var thread = SimulatedThread(3000, held: 100..<200)
        for range in [100..<300, 100..<900, 100..<3000, 500..<3000, 2900..<3000] {
            // The thread ends with what is held of it.
            thread.hold(range)
            XCTAssertEqual(thread.below, 0, accuracy: 1, "not at the end with \(range)")
        }
        XCTAssertEqual(thread.seen.filter { $0 > 1 }, [], "the thread went back up on the way")
        XCTAssertLessThan(thread.most, 120, "a thread of any length lays out a few panes")
    }

    /// The last frame of a flick, in which the scroll view also hears of other
    /// rows: where it is then counts, or what comes next moves what is read.
    func testWhereAFlickEndsCountsWhateverElseIsNew() {
        let rows = (0..<20).map { ThreadLayout.Row(id: "row \($0)", top: CGFloat($0) * 100, height: 100) }
        var layout = ThreadLayout(rows: rows, offset: 1800, pane: 200, content: 2000), scroll = ThreadScroll()
        _ = scroll.laidOut(layout, edges: ThreadEdges(), moving: true)
        layout.offset = 900
        _ = scroll.laidOut(layout, edges: ThreadEdges(), moving: true)
        (layout.offset, layout.told.content) = (870, 2400)
        XCTAssertEqual(scroll.laidOut(layout, edges: ThreadEdges(), moving: true), .rest)
        XCTAssertEqual(scroll.last?.offset, 870)
        XCTAssertEqual(scroll.hold, .row("row 8", y: -70))
    }

    /// Letting go of rows far above is nothing at all to the thread.
    func testLettingGoOfRowsFarAboveIsNotSeen() {
        var thread = SimulatedThread(3000, held: 1000..<3000)
        let before = thread.places, laid = thread.layOut().rows.map(\.id)
        thread.hold(2600..<3000)
        XCTAssertEqual(thread.layOut().rows.map(\.id), laid)
        assertSame(thread.places, before, "rows far above let go of")
        XCTAssertEqual(thread.seen, [])
    }

    func testAPageNeverAnsweredIsAskedForAgainByTheReader() {
        var thread = SimulatedThread(500, held: 400..<500)
        while thread.asked.isEmpty { thread.drag(by: -300) }
        thread.settle()
        XCTAssertEqual(thread.asked.count, 1)
        thread.drag(by: -10)
        XCTAssertEqual(thread.asked.count, 2)
    }

    func testAShortThreadAsksWithoutTheReader() {
        XCTAssertEqual(SimulatedThread(50, held: 48..<50).asked, [.askEarlier])
    }

    func testTheEndIsntHeldWhereTheRowsStopShortOfIt() {
        var thread = SimulatedThread(500, held: 300..<500)
        thread.drag(by: -12_000)
        thread.hold(300..<460)
        thread.drag(by: 100_000)
        XCTAssertFalse(thread.scroll.following)
        XCTAssertEqual(thread.asked.last, .askLater)
        let before = thread.places
        thread.hold(300..<490)
        assertSame(thread.places, before, "a page put in below")
        thread.goToEnd()
        thread.hold(400..<500)
        XCTAssertTrue(thread.scroll.following)
        XCTAssertEqual(thread.below, 0, accuracy: 1)
    }

    /// A reader who goes up a little isn't taken back down by the next row.
    func testASlowMoveUpLetsGoOfTheEnd() {
        var thread = SimulatedThread(500, held: 300..<499)
        thread.hold(300..<500)
        XCTAssertTrue(thread.scroll.following)
        thread.drag(by: -3, step: 1)
        XCTAssertFalse(thread.scroll.following)
        let before = thread.places
        thread.all.append(("row 500", 300))
        thread.hold(300..<501)
        assertSame(thread.places, before, "a row come in below")
        thread.drag(by: 290, step: 30)
        XCTAssertTrue(thread.scroll.following, "as near the end as makes no difference")
    }

    func testAHeldRowThatGoesHandsOverToOneBesideIt() {
        var thread = SimulatedThread(500, held: 200..<500) { _ in 100 }
        thread.drag(by: -2000)
        guard case .row(let held, _) = thread.scroll.hold else { return XCTFail("not held on a row") }
        let before = thread.places
        thread.all.removeAll { $0.id == held }
        thread.hold(200..<499)
        guard case .row(let next, _) = thread.scroll.hold else { return XCTFail("gone to the end") }
        XCTAssertNotEqual(next, held)
        XCTAssertEqual(thread.places[next]!, before[next]!, accuracy: 1)
    }

    /// The keyboard: on the end, the last rows go up with it; read further
    /// up, nothing moves.
    func testTheRoomChanging() {
        var thread = SimulatedThread(500, held: 400..<500)
        thread.pane = 400
        thread.settle()
        XCTAssertEqual(thread.below, 0, accuracy: 1)
        XCTAssertEqual(thread.seen, [-300], "the rows go up by what the keyboard takes")
        thread.drag(by: -2000)
        let before = thread.places
        thread.pane = 700
        thread.settle()
        assertSame(thread.places, before, "the keyboard gone")
    }

    /// What a reply eases in by is how far it takes the last row up.
    func testAReplyIsSeenToComeIn() {
        for keepsEnd in [false, true] {
            var thread = SimulatedThread(500, held: 300..<500)
            thread.keepsEnd = keepsEnd
            thread.all.append(("reply", 120))
            thread.hold(300..<501)
            XCTAssertEqual(thread.seen, [-120])
            thread.all[500].height += 40
            thread.settle()
            XCTAssertEqual(thread.seen, [-120, -40])
        }
    }

    /// Whatever comes, in any order: nobody has to have thought of it.
    func testNothingMovesWhatIsReadWhateverTheRowsDo() {
        for seed in 1...300 {
            var random = Seeded(state: UInt64(seed))
            var thread = SimulatedThread(2000, held: 1900..<2000) { CGFloat(24 + ($0 * 7919 + seed * 31) % 900) }
            thread.strays = seed % 3 == 0
            thread.keepsEnd = seed % 2 == 0
            for step in 0..<40 {
                let was = thread.held, before = thread.places, short = thread.below, following = thread.scroll.following, asked = thread.asked.count
                let layout = thread.layOut()
                var now = was, what = ""
                switch Int.random(in: 0..<7, using: &random) {
                case 0:
                    thread.drag(by: CGFloat.random(in: -6000...6000, using: &random), step: CGFloat.random(in: 1...400, using: &random))
                    continue
                case 6:
                    let speed = CGFloat.random(in: -150...150, using: &random)
                    let stood = thread.flick(Int.random(in: 1...6, using: &random), speed: speed, pages: Bool.random(using: &random))
                    XCTAssertEqual(stood, 0, "seed \(seed), step \(step), flicked \(speed) a frame: an edge that isn't the thread's own")
                    continue
                case 1:
                    now = max(0, was.lowerBound - Int.random(in: 1...200, using: &random))..<was.upperBound
                    what = "rows put in above"
                case 2:
                    now = was.lowerBound..<min(2000, was.upperBound + Int.random(in: 1...200, using: &random))
                    what = "rows put in below"
                case 3:
                    // The app lets go of what is far from the screen, either
                    // side; below, only where the end isn't followed.
                    guard let first = layout.visible.first, let last = layout.visible.last,
                          let top = thread.all.firstIndex(where: { $0.id == first.id }), let bottom = thread.all.firstIndex(where: { $0.id == last.id }) else { continue }
                    now = max(was.lowerBound, top - 20)..<(following ? was.upperBound : min(was.upperBound, bottom + 20))
                    what = "rows let go of"
                case 4:
                    thread.pane = following ? thread.pane : CGFloat.random(in: 300...900, using: &random)
                    what = "the room changed"
                default:
                    // A row off the screen grows or shrinks: a picture comes.
                    let index = Int.random(in: was, using: &random)
                    guard before["row \(index)"] == nil else { continue }
                    thread.all[index].height = CGFloat.random(in: 24...900, using: &random)
                    what = "a row measured anew"
                }
                thread.hold(now)
                let saying = "seed \(seed), step \(step), \(what)"
                if following {
                    XCTAssertTrue(thread.scroll.following, saying)
                    // A reader may have stopped a little short of it.
                    XCTAssertLessThanOrEqual(thread.below, max(1, short), "\(saying): not at the end")
                } else if thread.offset > 0, thread.layOut().below > 1 {
                    assertSame(thread.places, before, saying)
                }
                XCTAssertLessThanOrEqual(thread.asked.count - asked, 1, "\(saying): one page at most")
                if !before.isEmpty { XCTAssertFalse(thread.places.isEmpty, "\(saying): nothing on screen") }
            }
            XCTAssertLessThan(thread.most, 160, "seed \(seed): most of the thread laid out")
        }
    }

    private struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    /// Ten fast flicks one after the other, up and then down: rows go in on
    /// the way, nothing that is read moves for them, and the reader never
    /// comes to where they end for now. So fast that they are overtaken, they
    /// find the rows that are about there.
    func testFlickAfterFlickNeverComesToAnEdge() {
        for height in [44.0, 90, 400] as [CGFloat] {
            for (speed, late) in [(60, 0), (130, 0), (200, 1), (900, 5)] as [(CGFloat, Int)] {
                var thread = SimulatedThread(4000, held: 0..<4000) { height + CGFloat($0 % 7) }
                let saying = "rows of \(height), \(speed) points a frame"
                XCTAssertEqual(thread.flick(10, speed: -speed, late: late), 0, "up, \(saying)")
                let before = thread.places
                thread.settle()
                assertSame(thread.places, before, "at rest, \(saying)")
                XCTAssertEqual(thread.flick(10, speed: speed, late: late), 0, "down, \(saying)")
                XCTAssertEqual(thread.overtaken > 0, late == 5 && height < 400, saying)
                XCTAssertLessThan(thread.most, 500, saying)
            }
        }
    }

    /// From short rows into ones many times as tall: as many go in at once as
    /// there is space for, and nothing that is read moves for the rest.
    func testFlickingIntoRowsFarTallerThanMost() {
        var waited = 0
        for height in [700, 2000, 9000] as [CGFloat] {
            for speed in [60, 130, 200] as [CGFloat] {
                var thread = SimulatedThread(1000, held: 700..<1000) { $0 < 880 ? height + CGFloat($0 % 50) : 72 }
                XCTAssertEqual(thread.flick(10, speed: -speed), 0, "rows of \(height), \(speed) points a frame")
                let before = thread.places
                thread.settle()
                assertSame(thread.places, before, "at rest, rows of \(height)")
                waited += thread.wait
            }
        }
        XCTAssertGreaterThan(waited, 0, "every row had its space: nothing was tried")
    }

    /// The pill as the thread coasts: a scroll view that coasts on all the
    /// same is sent to the end again, until it rests there.
    func testGoingToTheEndOfAThreadThatCoastsOn() {
        var thread = SimulatedThread(1000, held: 0..<1000) { _ in 60 }
        _ = thread.flick(4, speed: -130)
        thread.coastsOnToTheEnd(frames: 30, speed: -40)
        XCTAssertTrue(thread.scroll.following)
        XCTAssertEqual(thread.below, 0, accuracy: 1)
    }

    /// The same with the app holding a page or two: pages come in on the way
    /// too.
    func testFlickingThroughPages() {
        var thread = SimulatedThread(2000, held: 1900..<2000) { _ in 60 }
        XCTAssertEqual(thread.flick(10, speed: -130, pages: true), 0)
        XCTAssertLessThan(thread.held.lowerBound, 1700)
    }

    /// The thread's first row in reach, the scroll view ends there, however
    /// wrong the rows' heights were guessed: no empty space is over it.
    func testNoSpaceIsLeftOverTheFirstRow() {
        for (first, rest) in [(24, 500), (500, 24)] as [(CGFloat, CGFloat)] {
            for page in [false, true] {
                var thread = SimulatedThread(700, held: (page ? 200 : 0)..<700) { $0 < 400 ? first : rest }
                for _ in 0..<80 where thread.offset > 0 {
                    _ = thread.flick(3, speed: -150)
                    XCTAssertGreaterThanOrEqual(thread.offset, thread.layOut().start)
                }
                XCTAssertEqual(thread.layOut().start, 0)
                XCTAssertEqual(thread.offset, 0)
                XCTAssertEqual(thread.asked.isEmpty, !page)
                guard page else { continue }
                // At the spinner, its page late.
                let before = thread.places
                thread.hold(100..<700)
                assertSame(thread.places, before, "the page that was late")
            }
        }
    }

    /// All rows other heights at once: the text's size, the window's width.
    func testEveryRowMeasuredAnew() {
        for times in [0.3, 0.6, 1.7, 4] as [CGFloat] {
            var thread = SimulatedThread(1000, held: 0..<1000) { CGFloat(40 + $0 * 37 % 200) }
            thread.strays = true
            _ = thread.flick(6, speed: -130)
            guard case .row(let read, let y) = thread.scroll.hold else { return XCTFail("nothing read") }
            for index in thread.all.indices { thread.all[index].height *= times }
            thread.settle()
            let layout = thread.layOut()
            XCTAssertEqual(layout.rows.first { $0.id == read }.map { $0.top - layout.offset } ?? .infinity, y, accuracy: 1)
            XCTAssertEqual(thread.shortened, 0, "a scroll view goes to its own new end then")
            XCTAssertEqual(thread.flick(6, speed: -130), 0)
        }
    }

    /// What is over and under the rows stands for those that aren't laid
    /// out: the scroll bar is where the reader is among all the app holds.
    func testTheSpaceStandsForTheRowsNotLaidOut() {
        var thread = SimulatedThread(3000, held: 0..<3000) { _ in 60 }
        thread.goTo(row: 1500)
        let layout = thread.layOut()
        XCTAssertEqual(layout.offset / (layout.content + thread.spaceBelow), 0.5, accuracy: 0.05)
    }

    /// A thread shorter than the pane has none, and doesn't scroll.
    func testAShortThreadHasNoSpace() {
        let short = SimulatedThread(5, held: 0..<5) { _ in 60 }, layout = short.layOut()
        XCTAssertEqual(layout.start, 0)
        XCTAssertEqual(short.spaceBelow, 0)
        XCTAssertLessThan(layout.content, layout.pane)
    }
}
