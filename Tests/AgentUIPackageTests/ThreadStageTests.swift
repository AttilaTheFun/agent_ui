import XCTest
@testable import AgentUI

/// What waits for the thread to rest (ThreadStage), with no view.
@MainActor
final class ThreadStageTests: XCTestCase {
    private func rows(_ range: Range<Int>) -> [TranscriptMessage] {
        range.map { TranscriptMessage(id: "row \($0)", role: .assistant, text: "Row \($0)") }
    }

    /// A page that comes as a finger moves the thread, or as it coasts after
    /// one: what the scroll view would be told to make up for it is lost, and
    /// the reader, still at the top, would be brought the next page too. It
    /// goes in once the thread rests, or as a finger is put down on it.
    func testAPageWaitsForTheThreadToRest() {
        for ends in [(touched: false, moving: false), (touched: true, moving: false)] {
            let stage = ThreadStage()
            stage.open(rows(50..<60), endsShort: false)
            stage.goesUp()
            stage.moves(touched: true, moving: true)
            stage.changed(rows(40..<60), catchUp: false, sending: false)
            stage.moves(touched: false, moving: true)
            XCTAssertEqual(stage.drawn.first?.id, "row 50")
            stage.moves(touched: ends.touched, moving: ends.moving)
            let goesIn = expectation(description: "the page goes in")
            Task { @MainActor in
                while stage.drawn.first?.id != "row 40" { try? await Task.sleep(for: .milliseconds(5)) }
                goesIn.fulfill()
            }
            wait(for: [goesIn], timeout: 0.5)
        }
    }

    /// The pill, or a message sent, as the thread coasts: it is sent to its
    /// end to stop there, not to go on as it was going.
    func testGoingToTheEndStopsAThreadThatCoasts() {
        let stage = ThreadStage()
        stage.open(rows(50..<60), endsShort: false)
        stage.goesUp()
        stage.moves(touched: true, moving: true)
        stage.moves(touched: false, moving: true)
        var sent: [(offset: CGFloat?, keepsGoing: Bool)] = []
        stage.go = { offset, _, keepsGoing in sent.append((offset, keepsGoing)) }
        stage.goToEnd()
        XCTAssertEqual(sent.count, 1)
        XCTAssertNil(sent.first?.offset)
        XCTAssertEqual(sent.first?.keepsGoing, false)
    }

    /// Flick after flick: the rows for the next go in on the way, and the
    /// row being read is held to its place in the content as they do.
    func testRowsGoInAboveAsTheThreadMoves() {
        let stage = ThreadStage()
        stage.open(rows(0..<500), endsShort: false)
        stage.goesUp()
        stage.moves(touched: true, moving: true)
        let first = stage.drawn.first?.id, count = stage.drawn.count
        stage.go = { _, _, _ in XCTFail("sent somewhere as it moves") }
        stage.lay(at: 200)
        XCTAssertGreaterThan(stage.drawn.count, count)
        XCTAssertNotEqual(stage.drawn.first?.id, first)
        guard case .row = stage.origin else { return XCTFail("no row held to its place") }
        stage.lay(at: 200 + CGFloat(stage.drawn.count - count) * 100)
    }

    /// The pane past the thread's first row, in the space above it: it stops
    /// at the top there.
    func testCoastingPastTheTopStopsThere() {
        let stage = ThreadStage()
        stage.loadEarlier = ViewAction {}
        stage.open(rows(0..<30), endsShort: false)
        for _ in 0..<4 { stage.lay(at: 800) }
        guard stage.startsAtFirst, stage.origin != .top(0) else { return XCTFail("no space above the first row") }
        stage.moves(touched: false, moving: true)
        stage.lay(at: -300)
        XCTAssertEqual(stage.origin, .top(0))
    }
}

private extension ThreadStage {
    /// Laid out as the thread's stack does, in a pane shorter than its rows:
    /// 100 points each, the pane `offset` under the first one's top.
    func lay(at offset: CGFloat) {
        let rows = drawn, header = TranscriptMetrics.edgeRowHeight
        let top = origin.start([(nil, header)] + rows.map { ($0.id, 100) }) + header
        var room = ThreadRoom()
        (room.offset, room.pane, room.content) = (top + offset, 200, top + CGFloat(rows.count) * 100)
        shown(200)
        for (at, block) in rows.enumerated() { placed(block.id, CGRect(x: 0, y: top + CGFloat(at) * 100, width: 300, height: 100)) }
        ended(at: CGRect(x: 0, y: room.content, width: 300, height: 0))
        measured(room.content)
        scrolled(room)
    }

    /// Read from further up than its end.
    func goesUp() {
        lay(at: CGFloat(drawn.count) * 100 - 200)
        lay(at: 300)
    }
}
