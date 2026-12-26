import XCTest
@testable import AgentUI

/// The judge of a thread's motion (ThreadMotion), on made-up pictures: it
/// passes a thread that scrolls and fails one that doesn't stay whole.
final class ThreadMotionTests: XCTestCase {
    /// A thread of messages, ten pixels each and four apart, every pixel row
    /// of words different.
    private let thread: [[UInt8]] = (0..<30).flatMap { message -> [[UInt8]] in
        let words = (0..<10).map { line in (0..<16).map { UInt8(60 + (message * 37 + line * 53 + $0 * 71) % 190) } }
        return words + Array(repeating: Array(repeating: 0, count: 16), count: 4)
    }

    private func picture(up: Int) -> ThreadPicture { ThreadPicture(rows: Array(thread[(100 + up)..<(300 + up)])) }
    private var motion: ThreadMotion { ThreadMotion(rest: picture(up: 0)) }

    func testAScrollIsRight() {
        XCTAssertEqual(motion.faults(in: [0, 0, 4, 9, 14, 16, 16].map(picture), up: 16), [])
        XCTAssertEqual(motion.faults(in: [0, 0, -7, -16].map(picture), up: -16), [])
        XCTAssertEqual(motion.faults(in: [0, 0].map(picture), up: 0), [])
    }

    /// The bug this was made for: rows drawn higher than their places, each
    /// cut off at its own top.
    func testRowsCutOffAreAFault() {
        var cut = picture(up: 5)
        for index in cut.rows.indices where (100 + 5 + index) % 14 < 5 { cut.rows[index] = Array(repeating: 0, count: 16) }
        let faults = motion.faults(in: [picture(up: 0), cut, picture(up: 16)], up: 16)
        XCTAssertEqual(faults.count, 1, "\(faults)")
        XCTAssertTrue(faults.first?.contains("frame 1") ?? false, "\(faults)")
    }

    func testAFadeIsAFault() {
        let faded = ThreadPicture(rows: picture(up: 0).rows.map { $0.map { $0 / 2 } })
        XCTAssertFalse(motion.faults(in: [faded, picture(up: 16)], up: 16).isEmpty)
    }

    func testGoingBackIsAFault() {
        XCTAssertFalse(motion.faults(in: [0, 16, 6, 16].map(picture), up: 16).isEmpty)
    }

    func testStoppingShortIsAFault() {
        XCTAssertFalse(motion.faults(in: [0, 4, 9].map(picture), up: 16).isEmpty)
    }
}
