#if canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
@testable import AgentUI

/// A thread whose app holds a stretch of a long conversation (AgentView's
/// `loadEarlier` and `loadLater`), in a window on a Mac: pages come and rows
/// go at either end, and nothing that is read moves, in any frame.
@MainActor
final class ThreadPagesTests: XCTestCase {
    /// The app.
    @MainActor @Observable final class Page {
        var all: [TranscriptMessage] = (0..<300).map {
            TranscriptMessage(id: "row \($0)", role: $0 % 3 == 1 ? .user : .assistant,
                              text: "Row \($0) of the conversation" + String(repeating: ", with words of its own", count: $0 % 7 * 3))
        }
        var held = 200..<300
        var draft = ""
        var newBelow = 0
        var catchUp = false
        var viewport: TranscriptViewport?
        /// The pages asked for, at either end, and the newest rows.
        var earlier = 0
        var later = 0
        var newest = 0
        /// How many rows a page brings.
        var size = 50
        /// A page asked for stays on its way.
        var isLate = false
        private var loading = false

        var endsShort: Bool { held.upperBound < all.count }

        /// A page takes a moment; asked again meanwhile, the app does nothing.
        func loadEarlier() {
            guard !loading else { return }
            earlier += 1
            loading = true
            Task { @MainActor in
                repeat { try? await Task.sleep(for: .milliseconds(300)) } while isLate
                loading = false
                held = max(0, held.lowerBound - size)..<held.upperBound
            }
        }

        func loadLater() {
            later += 1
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
            AgentView(messages: Array(page.all[page.held]), activity: nil, emptyBody: "", draft: $page.draft, busy: false, send: { page.send() },
                      stop: {}, loadEarlier: page.held.lowerBound > 0 ? { page.loadEarlier() } : nil, loadLater: page.endsShort ? { page.loadLater() } : nil,
                      goToEnd: { page.end() }, newBelow: page.newBelow, viewport: { page.viewport = $0 }, catchUp: page.catchUp,
                      controls: { EmptyView() }, attachments: { EmptyView() })
        }
    }

    private static let size = CGSize(width: 700, height: 600)

    @MainActor private struct Shown {
        let page: Page
        let window: NSWindow
        let thread: NSScrollView
        var top: CGFloat { thread.contentView.bounds.minY }
        var end: CGFloat { (thread.documentView?.frame.height ?? 0) - thread.contentView.bounds.height + thread.contentInsets.bottom }

        func scroll(to y: CGFloat) {
            thread.contentView.scroll(to: NSPoint(x: thread.contentView.bounds.minX, y: y))
            thread.reflectScrolledClipView(thread.contentView)
        }
    }

    private func spin(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    private func wait(_ what: String, line: UInt = #line, until done: () -> Bool) {
        let limit = Date().addingTimeInterval(10)
        while !done(), Date() < limit { spin(0.02) }
        XCTAssertTrue(done(), what, line: line)
    }

    /// Reads on as a reader does, `step` points at a time, until `done` or
    /// there is nothing further.
    private func read(_ shown: Shown, by step: CGFloat, until done: () -> Bool = { false }) {
        var stood = 0
        while !done(), stood < 30 {
            let top = shown.top
            shown.scroll(to: min(max(-shown.thread.contentInsets.top, top + step), shown.end))
            spin(0.02)
            stood = shown.top == top ? stood + 1 : 0
        }
    }

    /// The thread's scroll view: the composer's fields have small ones.
    private func thread(in view: NSView) -> NSScrollView? {
        if let scroll = view as? NSScrollView, scroll.frame.height > 300 { return scroll }
        for sub in view.subviews { if let found = thread(in: sub) { return found } }
        return nil
    }

    private func textField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable { return field }
        for sub in view.subviews { if let found = textField(in: sub) { return found } }
        return nil
    }

    /// What is drawn this moment between `from` points from the top and the
    /// composer, a byte a point.
    private func picture(_ shown: Shown, from: CGFloat = 60) throws -> [UInt8] {
        let view = try XCTUnwrap(shown.window.contentView), layer = try XCTUnwrap(view.layer, "no layer")
        let width = Int(Self.size.width), height = Int(Self.size.height)
        var pixels = [UInt8](repeating: 0, count: width * height)
        try pixels.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
            if view.isFlipped {
                context.translateBy(x: 0, y: Self.size.height)
                context.scaleBy(x: 1, y: -1)
            }
            (layer.presentation() ?? layer).render(in: context)
        }
        return Array(pixels[(Int(from) * width)..<((height - 120) * width)])
    }

    /// Nothing that is read moves for `seconds`: every frame is the picture
    /// there was.
    private func assertStill(_ shown: Shown, as before: [UInt8], _ what: String, from: CGFloat = 60, seconds: Double = 1, line: UInt = #line) throws {
        XCTAssertGreaterThan(Set(before).count, 10, "the picture has no words in it", line: line)
        let limit = Date().addingTimeInterval(seconds)
        var frame = 0
        while Date() < limit {
            spin(0.01)
            let now = try picture(shown, from: from)
            // The scroller's column may fade.
            var differ = 0
            if now != before {
                for index in now.indices where index % Int(Self.size.width) < Int(Self.size.width) - 30 && abs(Int(now[index]) - Int(before[index])) > 40 { differ += 1 }
            }
            guard differ <= before.count / 2000 else { return XCTFail("\(what): frame \(frame), \(differ) points are not as they were", line: line) }
            frame += 1
        }
    }

    /// Opened on its end, which it holds.
    private func show(held: Range<Int> = 200..<300) throws -> Shown {
        let page = Page()
        page.all.removeLast(300 - held.upperBound)
        page.held = held
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        // Light words on nothing: the window has no ground of its own.
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = NSHostingView(rootView: Harness(page: page))
        window.orderFrontRegardless()
        addTeardownBlock { @MainActor in window.close() }
        let content = try XCTUnwrap(window.contentView)
        wait("no thread") { thread(in: content) != nil }
        let shown = Shown(page: page, window: window, thread: try XCTUnwrap(thread(in: content)))
        wait("not told where the reader is") { page.viewport?.followingEnd == true }
        XCTAssertEqual(page.viewport?.bottomID, "row \(held.upperBound - 1)")
        XCTAssertEqual(shown.top, shown.end, accuracy: 1)
        XCTAssertEqual(page.earlier + page.later, 0, "a thread that holds its end asks for nothing")
        return shown
    }

    /// The index of a row on screen, as the app is told.
    private func index(_ id: String?) throws -> Int { try XCTUnwrap(id.flatMap { Int($0.dropFirst(4)) }, "no row") }

    /// Reads further up, and has the app let go of the rows far below:
    /// nothing that is read moves.
    private func readFurtherUp() throws -> (Shown, held: Range<Int>) {
        let shown = try show(held: 100..<300)
        var go = 60
        read(shown, by: -80) { go -= 1; return go < 0 }
        // Told where the reader is once they have been there a second.
        spin(1.2)
        wait("still following") { shown.page.viewport?.followingEnd == false }
        let held = 100..<min(290, try index(shown.page.viewport?.bottomID) + 50)
        let before = try picture(shown)
        shown.page.held = held
        try assertStill(shown, as: before, "letting go of rows below")
        XCTAssertEqual(shown.page.later, 0, "far off, the rows after them aren't asked for")
        return (shown, held)
    }

    /// The reader gets to the very top before the page does. It goes in
    /// above, with what is read where it was, and no other is asked for.
    func testAPageOfEarlierRowsMovesNothing() throws {
        let shown = try show()
        shown.page.isLate = true
        read(shown, by: -100) { shown.page.earlier > 0 && shown.top <= 0 }
        XCTAssertEqual(shown.page.earlier, 1)
        XCTAssertEqual(shown.top, 0, accuracy: 1)
        let before = try picture(shown, from: 60)
        shown.page.isLate = false
        try assertStill(shown, as: before, "a page put in above", from: 60, seconds: 1.5)
        XCTAssertEqual(shown.page.held, 150..<300)
        XCTAssertGreaterThan(shown.top, 300, "the spinner is still in view")
        XCTAssertEqual(shown.page.earlier, 1, "the page brought another with it")
    }

    /// Read on up, page after page, to the conversation's start.
    func testReadingUpGoesThroughEveryPage() throws {
        let shown = try show()
        read(shown, by: -100) { shown.page.held.lowerBound == 0 }
        XCTAssertEqual(shown.page.earlier, 4)
        read(shown, by: -100)
        wait("not at the start") { shown.page.viewport?.topID == "row 0" }
    }

    func testReadingOnBringsTheRowsBackWithoutAJump() throws {
        let (shown, held) = try readFurtherUp()
        read(shown, by: 60) { shown.page.later > 0 }
        let before = try picture(shown)
        try assertStill(shown, as: before, "a page put in below")
        XCTAssertEqual(shown.page.later, 1, "one page, and the next when it is read to")
        XCTAssertEqual(shown.page.held, 100..<min(300, held.upperBound + 50))
        XCTAssertNotEqual(shown.page.viewport?.followingEnd, true, "it only follows at its real end")
        read(shown, by: 100)
        wait("not following at the end") { shown.page.viewport?.followingEnd == true && shown.page.viewport?.bottomID == "row 299" }
    }

    /// Rows let go of far above what is read: nothing on screen moves.
    func testLettingGoOfRowsAboveMovesNothing() throws {
        let shown = try show(held: 100..<300)
        var go = 20
        read(shown, by: -77) { go -= 1; return go < 0 }
        spin(1.2)
        wait("still following") { shown.page.viewport?.followingEnd == false }
        let before = try picture(shown)
        shown.page.held = (try index(shown.page.viewport?.topID) - 10)..<300
        try assertStill(shown, as: before, "letting go of rows above")
    }

    /// The app back from the background: pages of what it missed, then the
    /// old rows let go of. On the end all along, never short of it.
    func testCatchingUpStaysOnTheEnd() throws {
        let shown = try show(held: 50..<100)
        shown.page.catchUp = true
        for count in [150, 250, 300] {
            shown.page.all += (shown.page.all.count..<count).map { TranscriptMessage(id: "row \($0)", role: .assistant, text: "Row \($0), caught up on") }
            shown.page.held = 50..<count
            spin(0.05)
            for _ in 0..<30 {
                spin(0.02)
                XCTAssertEqual(shown.top, shown.end, accuracy: 1, "not at the end with \(count) rows")
            }
        }
        wait("not told of the end") { shown.page.viewport?.bottomID == "row 299" }
        let before = try picture(shown)
        shown.page.held = 250..<300
        try assertStill(shown, as: before, "the old rows let go of", seconds: 1.5)
        XCTAssertEqual(shown.page.viewport?.followingEnd, true)
    }

    func testASendGoesToTheNewest() throws {
        let (shown, _) = try readFurtherUp()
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
        XCTAssertEqual(shown.page.later, 0, "the pages between are not read through")
    }
}
#endif
