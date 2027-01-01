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
            let views = Views(), stage = views.stage
            stage.open(rows(50..<60), endsShort: false)
            views.goesUp()
            stage.moves(touched: true, moving: true)
            stage.changed(rows(40..<60), catchUp: false, sending: false)
            stage.moves(touched: false, moving: true)
            XCTAssertEqual(stage.drawn.first?.id, "row 50")
            stage.moves(touched: ends.touched, moving: ends.moving)
            let goesIn = expectation(description: "the page goes in")
            Task { @MainActor in
                while stage.drawn.first?.id != "row 40" {
                    views.lay(at: 300)
                    try? await Task.sleep(for: .milliseconds(5))
                }
                goesIn.fulfill()
            }
            wait(for: [goesIn], timeout: 0.5)
        }
    }

    /// The pill, or a message sent, as the thread coasts: it is sent to its
    /// end to stop there, not to go on as it was going.
    func testGoingToTheEndStopsAThreadThatCoasts() {
        let views = Views(), stage = views.stage
        stage.open(rows(50..<60), endsShort: false)
        views.goesUp()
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
        let views = Views(), stage = views.stage
        stage.open(rows(0..<500), endsShort: false)
        views.goesUp()
        stage.moves(touched: true, moving: true)
        let first = stage.drawn.first?.id, count = stage.drawn.count
        stage.go = { _, _, _ in XCTFail("sent somewhere as it moves") }
        views.lay(at: 200)
        XCTAssertGreaterThan(stage.drawn.count, count)
        XCTAssertNotEqual(stage.drawn.first?.id, first)
        guard case .row = stage.origin else { return XCTFail("no row held to its place") }
        views.lay(at: 200 + CGFloat(stage.drawn.count - count) * 100)
    }

    /// The pane past the thread's first row, in the space above it: it stops
    /// at the top there.
    func testCoastingPastTheTopStopsThere() {
        let views = Views(), stage = views.stage
        stage.loadEarlier = ViewAction {}
        stage.open(rows(0..<30), endsShort: false)
        views.lay(at: 0)
        for _ in 0..<4 { views.goes(to: 500) }
        guard stage.startsAtFirst, stage.origin != .top(0) else { return XCTFail("no space above the first row") }
        stage.moves(touched: false, moving: true)
        views.lay(at: -300)
        XCTAssertEqual(stage.origin, .top(0))
    }

    /// A picture comes in above what is read, as the thread coasts: its row
    /// grows into the space over it, and what is read stays, also where the
    /// row last held to its place is further up still.
    func testARowThatGrowsAboveMovesNothingOnTheWay() throws {
        let views = Views(), stage = views.stage
        stage.open(rows(0..<500), endsShort: false)
        views.goesUp()
        views.goes(to: 300)
        views.lay()
        guard case .row(let id, _) = stage.origin else { return XCTFail("no row held to its place") }
        let held = try XCTUnwrap(stage.drawn.firstIndex { $0.id == id })
        stage.moves(touched: false, moving: true)
        views.lay(at: CGFloat(held) * 100 + 420)
        XCTAssertEqual(stage.origin, .row(id, at: views.top(of: id)), "held anew before the row grows")
        for grows in [held - 2, held + 2] {
            let read = stage.drawn[held + 4].id, before = views.top(of: read)
            views.grown[stage.drawn[grows].id] = 350
            views.lay()
            views.lay()
            XCTAssertEqual(views.top(of: read), before, accuracy: 0.5)
        }
    }

    /// SwiftUI may still have the view of a row that went when the row is
    /// back, and such a view has nothing to tell: the height is still known,
    /// and the thread goes on.
    func testARowThatIsBackAtOnceKeepsItsHeight() {
        let views = Views(), stage = views.stage
        stage.open(rows(0..<500), endsShort: false)
        views.goesUp()
        let row = stage.drawn[2].id
        stage.changed(rows(0..<500).filter { $0.id != row }, catchUp: false, sending: false)
        XCTAssertFalse(stage.drawn.contains { $0.id == row })
        views.lay(at: 300)
        stage.changed(rows(0..<500), catchUp: false, sending: false)
        XCTAssertTrue(stage.drawn.contains { $0.id == row })
        let first = stage.drawn.first?.id
        for _ in 0..<4 { views.goes(to: 200) }
        XCTAssertNotEqual(stage.drawn.first?.id, first)
    }
}

/// What the thread's views tell its stage, with none there.
@MainActor
private final class Views {
    let stage = ThreadStage()
    /// The height of each row that isn't 100 points tall.
    var grown: [String: CGFloat] = [:]
    /// What the rows' views have told of their heights: once.
    private var told: [String: CGFloat] = [:]
    private var offset: CGFloat = 0

    private var heights: [(id: String?, height: CGFloat)] {
        [(nil, TranscriptMetrics.edgeRowHeight)] + stage.drawn.map { ($0.id, grown[$0.id] ?? 100) }
    }

    /// Where a row is in the content.
    func top(of id: String?) -> CGFloat {
        let rows = heights
        return stage.origin.start(rows) + rows.prefix { $0.id != id }.reduce(0) { $0 + $1.height }
    }

    /// A pass: laid out as the thread's stack does, in a pane shorter than
    /// its rows, the pane `under` the first one's top, or where it was.
    func lay(at under: CGFloat? = nil) {
        if let under { offset = top(of: stage.drawn.first?.id) + under }
        let rows = heights, end = stage.origin.start(rows) + rows.reduce(0) { $0 + $1.height } + stage.spaceBelow
        var room = ThreadRoom()
        (room.offset, room.pane, room.content) = (offset, 200, end)
        let laid = ThreadStage.Laid(drawing: stage.drawing, height: end)
        stage.shown(200)
        stage.footer(isTall: 0)
        for case (let id?, let height) in rows where told[id] != height {
            told[id] = height
            stage.row(id, isTall: height)
        }
        stage.laidOut(laid)
        stage.scrolled(room)
    }

    /// A finger takes the thread there, and lets go.
    func goes(to offset: CGFloat) {
        stage.moves(touched: true, moving: true)
        lay(at: offset)
        stage.moves(touched: false, moving: false)
    }

    /// Read from further up than its end.
    func goesUp() {
        for _ in 0..<4 { lay(at: CGFloat(stage.drawn.count) * 100 - 200) }
        goes(to: 300)
    }
}
