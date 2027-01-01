import XCTest
@testable import AgentUI

/// The thread's rows keep their ids (TranscriptRows): what is read is held by
/// one, and a page of earlier rows must not give it another.
final class TranscriptRowsTests: XCTestCase {
    private func words(_ id: String) -> TranscriptMessage { TranscriptMessage(id: id, role: .assistant, text: id) }
    private func call(_ id: String) -> TranscriptMessage { TranscriptMessage(id: id, role: .assistant, text: "", activities: ["Bash: ls"]) }
    private func ids(_ rows: TranscriptRows) -> [String] { rows.blocks.map(\.id) }

    /// A page that ends with calls joins the run the thread began with: it
    /// is that run's row still, with more in it.
    func testARunJoinedAtItsStartIsTheSameRow() {
        var rows = TranscriptRows([call("c3"), call("c4"), words("d")])
        XCTAssertEqual(ids(rows), ["calls-c3", "d"])
        rows.take([words("a"), call("c1"), call("c2"), call("c3"), call("c4"), words("d")])
        XCTAssertEqual(ids(rows), ["a", "calls-c3", "d"])
        XCTAssertEqual(rows.blocks[1].firstMessage, "c1")
        XCTAssertEqual(rows.blocks[1].lastMessage, "c4")
    }

    func testARunJoinedAtItsEndIsTheSameRow() {
        var rows = TranscriptRows([words("a"), call("c1")])
        rows.take([words("a"), call("c1"), call("c2")])
        XCTAssertEqual(ids(rows), ["a", "calls-c1"])
        // Its first calls let go of.
        rows.take([call("c2"), call("c3")])
        XCTAssertEqual(ids(rows), ["calls-c1"])
    }

    /// Two runs that become one (the words between them gone), and one cut in
    /// two: never two rows with one id.
    func testRunsThatJoinAndPart() {
        var rows = TranscriptRows([call("c1"), words("a"), call("c2")])
        XCTAssertEqual(ids(rows), ["calls-c1", "a", "calls-c2"])
        rows.take([call("c1"), call("c2")])
        XCTAssertEqual(ids(rows), ["calls-c1"])
        rows.take([call("c1"), words("a"), call("c2")])
        XCTAssertEqual(ids(rows), ["calls-c1", "a", "calls-c2"])
        rows.take([call("c0"), words("b"), call("c1"), words("a"), call("c2")])
        XCTAssertEqual(ids(rows), ["calls-c0", "b", "calls-c1", "a", "calls-c2"])
    }

    /// A message's calls are a row of their own, under an id of AgentUI's;
    /// the app is told of the message.
    func testAMessagesOwnCallsAreNamedByTheMessage() {
        var message = words("a")
        message.activities = ["Bash: ls"]
        let rows = TranscriptRows([message])
        XCTAssertEqual(rows.blocks.map(\.firstMessage), ["a", "a"])
        XCTAssertEqual(rows.blocks.map(\.lastMessage), ["a", "a"])
    }
}
