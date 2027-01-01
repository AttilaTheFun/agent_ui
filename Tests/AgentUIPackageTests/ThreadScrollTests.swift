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

    /// Letting go of rows far above is nothing at all to the thread.
    func testLettingGoOfRowsFarAboveIsNotSeen() {
        var thread = SimulatedThread(3000, held: 1000..<3000)
        let before = thread.layOut()
        thread.hold(2600..<3000)
        XCTAssertEqual(thread.layOut(), before)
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
                switch Int.random(in: 0..<6, using: &random) {
                case 0:
                    thread.drag(by: CGFloat.random(in: -6000...6000, using: &random), step: CGFloat.random(in: 1...400, using: &random))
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
}
