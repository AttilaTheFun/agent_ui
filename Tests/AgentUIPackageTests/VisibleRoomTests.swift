@testable import AgentUI
import XCTest

/// The room a keyboard takes from under the rows (VisibleRoom), with the
/// numbers an iPhone 17's list had: 874 points high, the composer's inset
/// 271 and the keyboard's 294 more.
final class VisibleRoomTests: XCTestCase {
    private let closed = VisibleRoom(container: 874, top: 116, bottom: 270.67)

    func testTheKeyboardComingUpTakesItsHeight() {
        let open = VisibleRoom(container: 874, top: 116, bottom: 564.67)
        XCTAssertEqual(open.takenBelow(since: closed), 294, accuracy: 0.01)
        XCTAssertEqual(open.visible, 193.33, accuracy: 0.01)
    }

    func testTheKeyboardGoingTakesNothing() {
        let open = VisibleRoom(container: 874, top: 116, bottom: 564.67)
        XCTAssertEqual(closed.takenBelow(since: open), 0)
    }

    func testAWindowResizedTakesNothing() {
        // A Mac's window made shorter: the frame changed, and the list's own
        // anchor keeps its end; nothing is drawn raised.
        let shorter = VisibleRoom(container: 700, top: 116, bottom: 300)
        XCTAssertEqual(shorter.takenBelow(since: closed), 0)
    }
}
