// Guards for what the thread and the composer looked like when they were
// right: laid out by SwiftUI itself (ImageRenderer), so a change that
// brings a regression back fails here rather than on someone's phone.

import SwiftUI
import XCTest
@testable import AgentUI
@testable import MarkdownViews

@MainActor
final class LayoutRegressionTests: XCTestCase {
    /// The size `view` takes when offered `width` and `height` (nil: as
    /// much as it wants).
    private func size(of view: some View, width: CGFloat? = nil, height: CGFloat? = nil) -> CGSize {
        let renderer = ImageRenderer(content: view.frame(width: width))
        renderer.proposedSize = ProposedViewSize(width: width, height: height)
        guard let image = renderer.cgImage else {
            XCTFail("nothing rendered")
            return .zero
        }
        return CGSize(width: CGFloat(image.width) / renderer.scale, height: CGFloat(image.height) / renderer.scale)
    }

    /// A list item longer than its line wraps onto every line it needs,
    /// even offered less height — as a list cell offers a row by its
    /// estimate — rather than stopping at "…".
    func testAListItemWraps() {
        let words = "**keep the order rows were written in**, so a row edited twice while offline reaches the server as its last edit, not its first"
        let oneLine = size(of: MarkdownText("- short"), width: 300).height
        let paragraph = size(of: Text(words), width: 300).height
        XCTAssertGreaterThan(paragraph, oneLine * 2.5, "the words need several lines")
        let item = size(of: MarkdownText("- " + words), width: 300, height: oneLine).height
        XCTAssertGreaterThanOrEqual(item, paragraph - 1, "the item takes them all, offered one line")
    }

    /// A paragraph longer than its line wraps onto every line it needs,
    /// offered less height (a list cell's estimate), as a list item does.
    func testAParagraphWraps() {
        let words = "I've written the fork handoff to the downloads folder: what was found, where the evidence is, and what is still refused."
        let oneLine = size(of: MarkdownText("short"), width: 300).height
        let paragraph = size(of: Text(words), width: 300).height
        XCTAssertGreaterThan(paragraph, oneLine * 2.5, "the words need several lines")
        let offered = size(of: MarkdownText(words), width: 300, height: oneLine).height
        XCTAssertGreaterThanOrEqual(offered, paragraph - 1, "the paragraph takes them all, offered one line")
    }

    /// A message's paragraphs around a table keep their lines too: the
    /// table's cells hold their height, so offered less, the paragraphs
    /// were what gave way, each cut to one line at "…".
    func testParagraphsAroundATableKeepTheirLines() {
        let words = "Each item says what was found and where the evidence is, so the fork can be checked against it later."
        let table = "| Area | Exact | Rejected |\n|---|---|---|\n| Asset catalogs | App icons, image sets, colour and data sets | Some edge features |"
        let message = words + "\n\n" + table + "\n\n" + words
        let whole = size(of: MarkdownText(message), width: 300).height
        let oneLine = size(of: MarkdownText("short"), width: 300).height
        let offered = size(of: MarkdownText(message), width: 300, height: oneLine * 4).height
        XCTAssertGreaterThanOrEqual(offered, whole - 1, "offered less, the message keeps every line")
    }

    /// A table is as tall when offered the height it was measured at as it
    /// said it was. A list measures a row offered no height and then lays
    /// it out in the height it got; the grid, offered a height, wrapped a
    /// cell onto more lines than it was measured with, and on a Mac, between
    /// some widths, the message drew over the rows above and below it
    /// (Visor 0.49.2, 11 Nov 2026).
    func testATableIsTheHeightItWasMeasuredAt() {
        let table = """
        | Area | Before | After |
        |---|---|---|
        | Mailbox | visor_server, beside the records | visor_agent, with its tests |
        | Session records | one file per topic in the server | the same files, moved whole |
        | Usage tally | computed on every poll | kept as the events arrive |
        """
        var differing: [String] = []
        for width in stride(from: CGFloat(300), through: 700, by: 4) {
            let measured = size(of: MarkdownText(table), width: width).height
            let placed = size(of: MarkdownText(table), width: width, height: measured).height
            if abs(placed - measured) > 0.5 { differing.append("\(Int(width)): \(measured) → \(placed)") }
        }
        XCTAssertEqual(differing, [], "offered its own height, the table is that tall at every width")
    }

    /// A code block's line longer than the width wraps within it (a
    /// connection code is one long word), rather than running off the side
    /// to be scrolled to.
    func testACodeBlockWraps() {
        let code = String(repeating: "eyJhZGRyZXNzZXMiOlsiaHR0cHM6", count: 12)
        let block = size(of: MarkdownText("```\n" + code + "\n```"), width: 300)
        let oneLine = size(of: MarkdownText("```\nshort\n```"), width: 300).height
        XCTAssertLessThanOrEqual(block.width, 300.5, "the block stays within the width")
        XCTAssertGreaterThan(block.height, oneLine * 3, "the line wraps onto several")
    }

    /// A message's pictures wider than the message become a carousel
    /// within its width: four phone screenshots side by side ran off the
    /// screen and took the message's words with them. Two that fit stay a
    /// row as wide as they are.
    func testPicturesTooWideBecomeACarousel() {
        func width(_ count: Int) -> CGFloat {
            let urls = (0..<count).map { "https://example.invalid/image-\($0).png" }
            let strip = ImageStrip(urls: urls, sizes: Array(repeating: CGSize(width: 1179, height: 2556), count: count), alignment: .trailing)
            let renderer = ImageRenderer(content: strip)
            renderer.proposedSize = ProposedViewSize(width: 300, height: nil)
            guard let image = renderer.cgImage else { return .infinity }
            return CGFloat(image.width) / renderer.scale
        }
        XCTAssertLessThanOrEqual(width(4), 300.5, "four screenshots stay within the message")
        XCTAssertLessThanOrEqual(width(2), 300.5)
    }

    /// Your message's carousel is as wide as the thread, not cut off at
    /// the margin your words keep on the left: its pictures scroll to the
    /// screen's edge.
    func testYourCarouselIsAsWideAsTheThread() {
        let urls = (0..<4).map { "https://example.invalid/image-\($0).png" }
        let message = TranscriptMessage(id: "m", role: .user, text: "Four screenshots",
                                        imageURLs: urls, imageSizes: Array(repeating: CGSize(width: 1179, height: 2556), count: 4))
        let row = TranscriptRow(message: message)
        let renderer = ImageRenderer(content: row)
        renderer.proposedSize = ProposedViewSize(width: 300, height: nil)
        let width = renderer.cgImage.map { CGFloat($0.width) / renderer.scale } ?? 0
        XCTAssertEqual(width, 300, accuracy: 0.5, "the row takes the thread's width, and no more")
    }

    /// The send button's target is the circle and the room around it: taps
    /// beside the circle land on it.
    func testTheSendTargetIsLargerThanItsCircle() {
        let circle = AgentComposerMetrics.controlHeight
        let target = size(of: Image(systemName: "arrow.up").agentCircleTarget())
        XCTAssertGreaterThanOrEqual(target.width, circle + 2 * AgentComposerMetrics.gap)
        XCTAssertGreaterThanOrEqual(target.height, circle + AgentComposerMetrics.gap + AgentComposerMetrics.textInset)
    }

    /// While the agent works with something written, the button is a menu
    /// (send now, queue, stop): its target is the stop and send buttons'
    /// own, never just the circle, and at least 44 points each way.
    func testTheBusyMenuTargetIsTheSendButtonsTarget() {
        let send = size(of: Image(systemName: "arrow.up").agentCircleTarget())
        let menu = size(of: ComposerSendButton.busyActionsLabel)
        XCTAssertEqual(menu.width, send.width, accuracy: 0.5)
        XCTAssertEqual(menu.height, send.height, accuracy: 0.5)
        XCTAssertGreaterThanOrEqual(menu.width, 44)
        XCTAssertGreaterThanOrEqual(menu.height, 44)
    }
}

/// Earlier rows put in above the thread: what keeps the row that was first
/// at the top, rather than the list showing the page's own first row.
@MainActor
final class EarlierRowsTests: XCTestCase {
    private func row(_ id: String, _ text: String = "words") -> TranscriptMessage {
        TranscriptMessage(id: id, role: .assistant, text: text)
    }

    private func call(_ id: String) -> TranscriptMessage {
        TranscriptMessage(id: id, role: .assistant, text: "", activities: ["Bash: ls"])
    }

    /// What is read stays where it stands as rows above it change: exactly,
    /// where a list scrolls a row to any point; else by the row nearest an edge.
    func testWhatIsReadIsKeptWhereItStands() throws {
        let pane = CGRect(x: 0, y: 100, width: 400, height: 600)
        func row(_ id: String, _ top: CGFloat, _ height: CGFloat) -> (id: String, frame: CGRect) { (id, CGRect(x: 0, y: top, width: 400, height: height)) }
        for (top, height) in [(CGFloat(-120), CGFloat(300)), (100, 40), (124, 200), (90, 900)] {
            let kept = try XCTUnwrap(TranscriptView.still([row("a", top, height), row("b", top + height, 50)], in: pane, exactly: true))
            XCTAssertEqual(kept.0, "a")
            XCTAssertEqual(pane.minY + kept.1.y * (pane.height - height), top, accuracy: 0.01)
        }
        let read = [row("a", -300, 420), row("b", 120, 90), row("c", 210, 485), row("d", 695, 200)]
        let kept = try XCTUnwrap(TranscriptView.still(read, in: pane, exactly: false))
        XCTAssertTrue(kept == ("c", .bottom), "its end is 5 points from the list's, b's top 20 from the top: \(kept)")
        XCTAssertTrue(try XCTUnwrap(TranscriptView.still([row("a", 92, 590)], in: pane, exactly: true)) == ("a", .top), "as tall as the list")
        // Rows measured off the screen, one with its end exactly at the list's top, are not what is read.
        let strays = [row("far", -400, 500)] + read + [row("below", 700, 40)]
        XCTAssertTrue(try XCTUnwrap(TranscriptView.still(strays, in: pane, exactly: false)) == ("c", .bottom))
        XCTAssertTrue(try XCTUnwrap(TranscriptView.still(strays, in: pane, exactly: true)).0 == "a")
        XCTAssertNil(TranscriptView.still([], in: pane, exactly: true))
    }

    func testAPageInFrontIsAPrepend() {
        let old = [row("a"), row("b")]
        XCTAssertTrue(TranscriptView.prepends([row("x"), row("y")] + old, to: old))
        XCTAssertFalse(TranscriptView.prepends(old + [row("c")], to: old), "rows after the last are an append")
        XCTAssertFalse(TranscriptView.prepends([row("x"), row("b")], to: old), "the first row gone is a replacement")
        XCTAssertFalse(TranscriptView.prepends(old, to: old))
        XCTAssertFalse(TranscriptView.prepends([row("x")], to: []))
        XCTAssertTrue(TranscriptView.prepends([row("x"), row("a")], to: old), "with rows let go of at the end")
    }

    /// Rows let go of above what is read (the app keeps only so many): the
    /// row on screen at the top is kept in place, as it is when a page goes
    /// in above it.
    func testRowsTakenFromTheStartAreATrim() {
        let old = [row("a"), row("b"), row("c"), row("d")]
        XCTAssertTrue(TranscriptView.trims([row("c"), row("d")], from: old))
        XCTAssertFalse(TranscriptView.trims(old, from: old))
        XCTAssertTrue(TranscriptView.trims([row("b"), row("c")], from: old), "from its end too")
        XCTAssertFalse(TranscriptView.trims([row("a"), row("b")], from: old), "from its end alone moves nothing above what is read")
        XCTAssertFalse(TranscriptView.trims([row("x"), row("d")], from: old), "a first row it never had is a replacement")
        XCTAssertFalse(TranscriptView.trims([row("c"), row("d"), row("e")], from: old), "rows after the last too: not a trim alone")
    }

    func testTheRowKeptIsTheOldFirst() {
        let old = [row("a"), row("b")]
        XCTAssertEqual(TranscriptView.firstKept(of: old, in: [row("x")] + old), "a")
    }

    /// Tool calls at the top of the thread join the run of calls the page
    /// ends with, under the page's id: the next row of the old ones is kept.
    func testARunJoinedAcrossThePageKeepsTheNextRow() {
        let old = [call("c2"), row("b")]
        let new = [row("x"), call("c1")] + old
        XCTAssertEqual(TranscriptBlock.blocks(new).map(\.id), ["x", "calls-c1", "b"])
        XCTAssertEqual(TranscriptView.firstKept(of: old, in: new), "b")
    }
}
