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
}

private extension ThreadStage {
    /// Laid out in a pane shorter than its rows, and read from further up.
    func goesUp() {
        func lay(at offset: CGFloat) {
            var room = ThreadRoom()
            (room.offset, room.pane, room.content) = (offset, 200, CGFloat(drawn.count) * 100)
            shown(200)
            for (at, block) in drawn.enumerated() { placed(block.id, CGRect(x: 0, y: CGFloat(at) * 100, width: 300, height: 100)) }
            ended(at: CGRect(x: 0, y: room.content, width: 300, height: 0))
            measured(room.content)
            scrolled(room)
        }
        lay(at: 800)
        lay(at: 300)
    }
}
