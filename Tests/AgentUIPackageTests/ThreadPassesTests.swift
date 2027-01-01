import XCTest
@testable import AgentUI

/// A kept build of the thread is handed back while the count it was given is
/// the count there is: only ever its last one.
@MainActor
final class ThreadPassesTests: XCTestCase {
    /// Built once, and its parent again and again: the same is kept.
    func testBuiltOnceIsKept() {
        let passes = ThreadPasses()
        let given = passes.count
        passes.passes(given: given)
        XCTAssertEqual(passes.count, given)
    }

    /// Given its messages, and built again as they go in, in the same frame:
    /// the build without them isn't the one handed back.
    func testAChangeOfItsOwnIsNotKept() {
        let passes = ThreadPasses(), kept = passes.count
        passes.passes(given: kept)
        passes.passes(given: kept)
        XCTAssertNotEqual(passes.count, kept)
        // And from then on it is kept as it is.
        let now = passes.count
        passes.passes(given: now)
        XCTAssertEqual(passes.count, now)
    }

    /// Built alone, with what it was given some time ago.
    func testBuiltAloneLaterIsNotKept() {
        let passes = ThreadPasses(), first = passes.count
        passes.passes(given: first)
        passes.passes(given: first)
        let second = passes.count
        passes.passes(given: second)
        passes.passes(given: first)
        XCTAssertFalse([first, second].contains(passes.count))
    }
}
