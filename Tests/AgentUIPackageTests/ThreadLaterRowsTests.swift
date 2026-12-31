#if canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
@testable import AgentUI

/// A thread whose app lets go of rows far below the reader (AgentView's
/// `loadLater`), in a window on a Mac: rows go and come at its end with
/// nothing moving above them, and a send goes to the newest.
@MainActor
final class ThreadLaterRowsTests: XCTestCase {
    /// An app that holds a stretch of a long conversation.
    @MainActor @Observable final class Page {
        var all: [TranscriptMessage] = (0..<300).map {
            TranscriptMessage(id: "row \($0)", role: $0 % 3 == 1 ? .user : .assistant, text: "Row \($0) of the conversation, with words of its own")
        }
        var held = 200..<300
        var draft = ""
        var newBelow = 0
        var viewport: TranscriptViewport?
        var pages = 0
        var newest = 0
        /// How many rows a page brings.
        var size = 50

        var endsShort: Bool { held.upperBound < all.count }

        func later() {
            pages += 1
            held = held.lowerBound..<min(all.count, held.upperBound + size)
        }

        func end() {
            newest += 1
            held = max(0, all.count - 100)..<all.count
        }

        func send() {
            all.append(TranscriptMessage(id: "sent", role: .user, text: draft))
            if held.upperBound == all.count - 1 { held = held.lowerBound..<all.count }
            draft = ""
        }
    }

    struct Harness: View {
        @Bindable var page: Page

        var body: some View {
            AgentView(messages: Array(page.all[page.held]), activity: "Thinking", emptyBody: "", draft: $page.draft, busy: true, send: { page.send() },
                      stop: {}, loadLater: page.endsShort ? { page.later() } : nil, goToEnd: { page.end() }, newBelow: page.newBelow,
                      viewport: { page.viewport = $0 }, controls: { EmptyView() }, attachments: { EmptyView() })
        }
    }

    @MainActor private struct Shown {
        let page: Page
        let window: NSWindow
        let list: NSScrollView
        var top: CGFloat { list.contentView.bounds.minY }
        var end: CGFloat { (list.documentView?.frame.height ?? 0) - list.contentView.bounds.height + list.contentInsets.bottom }

        func scroll(to y: CGFloat) {
            list.contentView.scroll(to: NSPoint(x: list.contentView.bounds.minX, y: y))
            list.reflectScrolledClipView(list.contentView)
        }
    }

    private func spin(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    private func wait(_ what: String, line: UInt = #line, until done: () -> Bool) {
        let limit = Date().addingTimeInterval(10)
        while !done(), Date() < limit { spin(0.02) }
        XCTAssertTrue(done(), what, line: line)
    }

    /// Scrolls to the end as a reader does, on and on: a list knows how tall
    /// its rows are only once they are drawn, so its end moves away.
    private func readToTheEnd(_ shown: Shown, seconds: Double = 2, until done: () -> Bool = { false }) {
        for _ in 0..<Int(seconds / 0.05) {
            if done() { return }
            if abs(shown.top - shown.end) > 1 { shown.scroll(to: shown.end) }
            spin(0.05)
        }
    }

    private func table(in view: NSView) -> NSTableView? {
        if let table = view as? NSTableView { return table }
        for sub in view.subviews { if let found = table(in: sub) { return found } }
        return nil
    }

    /// Opened on its end, which it holds, and settled there.
    private func show() throws -> Shown {
        let page = Page()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 600), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Harness(page: page))
        window.orderFrontRegardless()
        addTeardownBlock { @MainActor in window.close() }
        let content = try XCTUnwrap(window.contentView)
        wait("no list") { table(in: content) != nil }
        let list = try XCTUnwrap(table(in: content)?.enclosingScrollView)
        spin(1.8)
        let shown = Shown(page: page, window: window, list: list)
        wait("not told where the reader is") { page.viewport?.followingEnd == true }
        XCTAssertEqual(page.viewport?.bottomID, "row 299")
        XCTAssertEqual(page.pages, 0, "a thread that holds its end asks for nothing")
        return shown
    }

    /// Reads further up, and has the app let go of the last rows: nothing
    /// that is read moves.
    private func readFurtherUp() throws -> Shown {
        let shown = try show()
        shown.scroll(to: 200)
        wait("still following") { shown.page.viewport?.followingEnd == false }
        let top = shown.top
        shown.page.held = 200..<250
        for _ in 0..<50 {
            spin(0.02)
            XCTAssertEqual(shown.top, top, accuracy: 1, "letting go of rows below moved what is read")
        }
        XCTAssertEqual(shown.page.pages, 0, "out of view, the row for later rows asks for nothing")
        return shown
    }

    func testReadingOnBringsTheRowsBackWithoutAJump() throws {
        let shown = try readFurtherUp()
        readToTheEnd(shown) { shown.page.pages > 0 }
        XCTAssertEqual(shown.page.pages, 1, "no page asked for: at \(shown.top) of \(shown.end), \(String(describing: shown.page.viewport))")
        let top = shown.top
        for _ in 0..<60 {
            spin(0.02)
            XCTAssertEqual(shown.top, top, accuracy: 1, "the thread went on by itself")
        }
        XCTAssertEqual(shown.page.pages, 1, "one page, and the next when it is read to")
        XCTAssertEqual(shown.page.held, 200..<300)
        XCTAssertNotEqual(shown.page.viewport?.followingEnd, true, "it only follows once its real end is in view")
        readToTheEnd(shown)
        wait("not following at the end") { shown.page.viewport?.followingEnd == true }
        XCTAssertEqual(shown.page.pages, 1)
    }

    /// Read on and on, page after page goes in, up to the thread's end.
    func testReadingOnGoesThroughEveryPage() throws {
        let shown = try readFurtherUp()
        shown.page.size = 10
        readToTheEnd(shown, seconds: 15) { shown.page.held.upperBound == 300 }
        XCTAssertEqual(shown.page.held, 200..<300)
        XCTAssertEqual(shown.page.pages, 5)
        readToTheEnd(shown)
        wait("not following at the end") { shown.page.viewport?.followingEnd == true && shown.page.viewport?.bottomID == "row 299" }
    }

    /// Rows let go of far above what is read: nothing on screen moves, a first
    /// row half out of sight among them (it went to the list's top, down by
    /// as much of it as was hidden).
    func testLettingGoOfRowsAboveMovesNothing() throws {
        let shown = try show()
        let table = try XCTUnwrap(table(in: try XCTUnwrap(shown.window.contentView)))
        shown.scroll(to: shown.end - 700)
        wait("still following") { shown.page.viewport?.followingEnd == false }
        spin(1.2)
        let first = table.rows(in: table.visibleRect).location
        shown.scroll(to: table.rect(ofRow: first + 1).minY + table.rect(ofRow: first + 1).height / 2 - shown.list.contentInsets.top)
        spin(1.2)
        let read = first + 3
        let before = table.rect(ofRow: read).minY - shown.top, end = shown.end
        shown.page.held = 240..<300
        wait("the rows never went") { shown.end < end - 40 * 10 }
        spin(0.6)
        XCTAssertEqual(table.rect(ofRow: read - 40).minY - shown.top, before, accuracy: 1.5, "what is read moved")
    }

    /// Following the end with rows let go of above: the list gets shorter,
    /// its offset goes back, and that isn't the reader going up.
    func testLettingGoOfRowsAboveKeepsFollowing() throws {
        let shown = try show()
        for start in [220, 250, 280] {
            shown.page.held = start..<300
            for _ in 0..<75 {
                spin(0.02)
                XCTAssertNotEqual(shown.page.viewport?.followingEnd, false, "stopped following at \(shown.top) of \(shown.end)")
            }
            XCTAssertEqual(shown.top, shown.end, accuracy: 1, "not at the end with \(300 - start) rows held")
            XCTAssertEqual(shown.page.viewport?.bottomID, "row 299")
        }
    }

    func testASendGoesToTheNewest() throws {
        let shown = try readFurtherUp()
        shown.page.draft = "Go on"
        spin(0.2)
        let field = try XCTUnwrap(textField(in: try XCTUnwrap(shown.window.contentView)))
        XCTAssertTrue(shown.window.makeFirstResponder(field))
        let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: shown.window.windowNumber,
                                                   context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
        shown.window.sendEvent(event)
        wait("the newest not asked for") { shown.page.newest == 1 }
        wait("not at the end") { shown.page.viewport?.followingEnd == true && shown.page.viewport?.bottomID == "sent" }
        XCTAssertEqual(shown.top, shown.end, accuracy: 2)
        XCTAssertEqual(shown.page.pages, 0, "the pages between are not read through")
    }

    private func textField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable { return field }
        for sub in view.subviews { if let found = textField(in: sub) { return found } }
        return nil
    }
}
#endif
