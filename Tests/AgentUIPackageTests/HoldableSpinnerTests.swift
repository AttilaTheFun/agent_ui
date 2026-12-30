// The working spinner, held still: where `holdAnimationsStill` is set it
// draws one fixed frame, so a screenshot proof catches the same picture
// every time rather than the turning spinner at a different phase. Rendered
// by SwiftUI itself (ImageRenderer), as the layout guards are.

import Foundation
import SwiftUI
import XCTest
@testable import AgentUI

@MainActor
final class HoldableSpinnerTests: XCTestCase {
    private func size(of view: some View) -> CGSize {
        let renderer = ImageRenderer(content: view)
        guard let image = renderer.cgImage else {
            XCTFail("nothing rendered")
            return .zero
        }
        return CGSize(width: CGFloat(image.width) / renderer.scale, height: CGFloat(image.height) / renderer.scale)
    }

    private func pixels(of view: some View) -> Data? {
        let renderer = ImageRenderer(content: view)
        guard let image = renderer.cgImage, let data = image.dataProvider?.data else { return nil }
        return data as Data
    }

    private func held(_ controlSize: ControlSize) -> some View {
        HoldableSpinner(controlSize: controlSize).environment(\.holdAnimationsStill, true)
    }

    /// The whole point: held still, it is the same picture each time, so a
    /// proof differs only when the interface really did.
    func testTheHeldSpinnerRendersTheSameEveryTime() {
        let first = pixels(of: held(.small))
        let again = pixels(of: held(.small))
        XCTAssertNotNil(first, "it renders")
        XCTAssertEqual(first, again, "held still, the same picture each time")
    }

    /// It takes about what the system's spinner does, so holding it still
    /// doesn't move the words beside it.
    func testTheHeldSpinnerKeepsASpinnersFootprint() {
        let small = size(of: held(.small))
        XCTAssertEqual(small.width, HoldableSpinner.diameter(.small), accuracy: 1)
        XCTAssertEqual(small.height, HoldableSpinner.diameter(.small), accuracy: 1)
    }

    /// A smaller control size is a smaller spinner, as the live one is.
    func testASmallerControlSizeIsSmaller() {
        XCTAssertLessThan(size(of: held(.mini)).width, size(of: held(.small)).width)
    }

    /// Off by default, it is the live, turning spinner (which still
    /// renders a frame).
    func testWithoutHoldingItStillRenders() {
        XCTAssertNotNil(pixels(of: HoldableSpinner(controlSize: .small)))
    }
}
