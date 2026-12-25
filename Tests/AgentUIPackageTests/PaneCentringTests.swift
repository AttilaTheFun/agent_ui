@testable import AgentUI
import XCTest

/// The room kept on the rows' leading side (PaneCentring), from the frames a
/// list and its rows report.
@MainActor
final class PaneCentringTests: XCTestCase {
    func testAScrollersRoomIsKeptOnBothSides() {
        let centring = PaneCentring()
        centring.pane = CGRect(x: 300, y: 0, width: 700, height: 600)
        centring.row = CGRect(x: 308, y: 40, width: 669, height: 50)
        XCTAssertEqual(centring.leading, 15)
    }

    func testARowAsWideAsItsListMovesNothing() {
        let centring = PaneCentring()
        centring.pane = CGRect(x: 300, y: 0, width: 700, height: 600)
        centring.row = CGRect(x: 300, y: 40, width: 700, height: 50)
        XCTAssertEqual(centring.leading, 0)
    }

    /// Android's list beside a sidebar: its rows' frames start at the list's
    /// own edge, not the window's.
    func testARowOutsideItsListMovesNothing() {
        let centring = PaneCentring()
        centring.pane = CGRect(x: 301.5, y: 0, width: 978.5, height: 800)
        centring.row = CGRect(x: 0, y: 40, width: 978.5, height: 50)
        XCTAssertEqual(centring.leading, 0)
    }
}
