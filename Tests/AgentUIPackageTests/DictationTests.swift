@testable import AgentUI
import XCTest

/// Dictation's text into the draft, and back to the words as heard.
final class DictationTests: XCTestCase {
    func testTheTextFollowsTheDraftWithASpace() {
        XCTAssertEqual(DictationInsertion.inserting("Hello there.", into: ""), "Hello there.")
        XCTAssertEqual(DictationInsertion.inserting("and this", into: "First"), "First and this")
        XCTAssertEqual(DictationInsertion.inserting("and this", into: "First "), "First and this")
        XCTAssertEqual(DictationInsertion.inserting("next line", into: "First\n"), "First\nnext line")
        XCTAssertEqual(DictationInsertion.inserting("", into: "First"), "First", "nothing heard: the draft as it was")
    }

    func testTheOriginalReplacesTheLastCleanedText() {
        let result = DictationResult(text: "Check the admin container.", original: "um check the uh admin container")
        XCTAssertEqual(DictationInsertion.restoringOriginal(result, in: "Before. Check the admin container."),
                       "Before. um check the uh admin container")
        XCTAssertEqual(DictationInsertion.restoringOriginal(result, in: "Check the admin container. Check the admin container."),
                       "Check the admin container. um check the uh admin container", "the last one: the one just dictated")
        XCTAssertNil(DictationInsertion.restoringOriginal(result, in: "edited away"))
    }
}
