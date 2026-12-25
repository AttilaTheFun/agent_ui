import XCTest
@testable import AgentUI

/// How the thread takes rows (TranscriptView.arrival): a reply eases in
/// from below, history the app caught up on (back from the background)
/// is one jump to the end, and rows that come while the reader is further
/// up go in below them with no scroll at all.
@MainActor
final class CatchUpArrivalTests: XCTestCase {
    private func rows(_ ids: String...) -> [TranscriptMessage] {
        ids.map { TranscriptMessage(id: $0, role: .assistant, text: "row " + $0) }
    }

    /// The scrolls a following thread makes for a run of the app's
    /// changes: an eased arrival is an animated scroll and the jump the
    /// rest of the way once the rows are measured; a jump is one.
    private func scrolls(_ changes: [(rows: [TranscriptMessage], catchUp: Bool)], from start: [TranscriptMessage],
                         following: Bool = true) -> (count: Int, arrivals: [TranscriptView.Arrival]) {
        var shown = start
        var count = 0
        var arrivals: [TranscriptView.Arrival] = []
        for change in changes {
            let arrival = TranscriptView.arrival(of: change.rows, after: shown, following: following, settling: false,
                                                 catchUp: change.catchUp)
            arrivals.append(arrival)
            switch arrival {
            case .eased: count += 2
            case .jump: count += 1
            case .below, .still: break
            }
            shown = change.rows
        }
        return (count, arrivals)
    }

    func testAReplyEasesIn() {
        let result = scrolls([(rows("a", "b"), false)], from: rows("a"))
        XCTAssertEqual(result.arrivals, [.eased])
    }

    /// A session come back to from the background, its catch-up told once
    /// as history: one jump to the end, not an eased scroll that stops
    /// short of rows it has only estimated and then jumps.
    func testACatchUpIsOneJump() {
        let caughtUp = rows("a", "b", "c", "d", "e", "f", "g", "h")
        let result = scrolls([(caughtUp, true)], from: rows("a"))
        XCTAssertEqual(result.arrivals, [.jump])
        XCTAssertEqual(result.count, 1, "a catch-up made more than one scroll")
    }

    /// Read further up when the app went to the background: the catch-up
    /// goes in below what is read, for the pill, and nothing scrolls.
    func testACatchUpWhileReadFurtherUpDoesNotScroll() {
        let result = scrolls([(rows("a", "b", "c"), true)], from: rows("a"), following: false)
        XCTAssertEqual(result.arrivals, [.below])
        XCTAssertEqual(result.count, 0)
    }

    /// An agent's words come first and the call it makes after them joins
    /// the same message: the end goes down without a new last message,
    /// and the thread stood short of it until the next one came.
    func testALastMessageThatGrowsEasesIn() {
        let calling = [TranscriptMessage(id: "a", role: .assistant, text: "row a", activities: ["Bash"])]
        XCTAssertEqual(scrolls([(calling, false)], from: rows("a")).arrivals, [.eased])
        let longer = [TranscriptMessage(id: "a", role: .assistant, text: "row a, and more")]
        XCTAssertEqual(scrolls([(longer, false)], from: rows("a")).arrivals, [.eased])
        // Caught up on: one jump. Read further up: no scroll.
        XCTAssertEqual(scrolls([(calling, true)], from: rows("a")).arrivals, [.jump])
        XCTAssertEqual(scrolls([(calling, false)], from: rows("a"), following: false).arrivals, [.below])
        // While the thread settles after opening, that keeps to the end.
        XCTAssertEqual(TranscriptView.arrival(of: calling, after: rows("a"), following: true, settling: true, catchUp: false), .still)
    }

    /// A row before the last that grows moves the end down as well.
    func testARowAboveTheLastThatGrowsEasesIn() {
        let before = rows("a", "b")
        var after = before
        after[0].activities = ["Bash"]
        XCTAssertEqual(scrolls([(after, false)], from: before).arrivals, [.eased])
    }

    /// Rows put in or let go of above, with the last as it was, scroll for
    /// nothing, caught up on or not.
    func testRowsThatDoNotMoveTheEndDoNotScroll() {
        for catchUp in [true, false] {
            XCTAssertEqual(scrolls([(rows("a", "b", "c"), catchUp)], from: rows("b", "c")).arrivals, [.still])
            XCTAssertEqual(scrolls([(rows("b", "c"), catchUp)], from: rows("a", "b", "c")).arrivals, [.still])
        }
    }
}
