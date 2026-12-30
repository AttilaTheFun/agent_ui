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

    // TEMPORARY: does the picture's wheel depend on what ran before it?
    func testAAAProbeBefore() async throws { try await probe("before") }
    func testZZZProbeAfter() async throws { try await probe("after") }

    private func probe(_ when: String) async throws {
        let earlier = TranscriptImages.render
        defer { TranscriptImages.render = earlier }
        TranscriptImages.render = { _, _ in
            AnyView(VStack(spacing: 0) {
                HStack(spacing: 0) { Color(red: 1, green: 0, blue: 0); Color(red: 0, green: 1, blue: 0) }
                HStack(spacing: 0) { Color(red: 0, green: 0, blue: 1); Color(red: 1, green: 1, blue: 1) }
            }.aspectRatio(4 / 3, contentMode: .fit))
        }
        var good = 0
        for run in 0..<30 {
            let window = NSWindow(contentRect: CGRect(x: 100, y: 100, width: 400, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: VStack(spacing: 0) {
                ZoomablePicture(url: "picture", zoom: 2).frame(height: 300)
                Color.black.frame(height: 100)
            }.frame(width: 400, height: 400))
            window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            let began = ContinuousClock.now
            var line = "", fine = true
            func look(_ expected: String, _ x: Int, _ y: Int) async throws {
                let from = ContinuousClock.now, limit = from + .seconds(2)
                var polls = 1
                while color(window, x, y) != expected, ContinuousClock.now < limit { polls += 1; try await Task.sleep(for: .milliseconds(50)) }
                let got = color(window, x, y), at = scroller(window.contentView)?.contentView.bounds.origin ?? .zero
                if got != expected { fine = false }
                line += " | \(expected): \(got) at \(Int(at.x)),\(Int(at.y)) polls \(polls)"
            }
            func wheel(_ down: Int32, _ right: Int32) {
                for _ in 0..<20 {
                    if let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: -down, wheel2: -right, wheel3: 0),
                       let scroll = NSEvent(cgEvent: event) { scroller(window.contentView)?.scrollWheel(with: scroll) }
                }
            }
            try await look("red", 20, 20)
            try await look("red", 300, 200)
            line += " (ready after \(ContinuousClock.now - began))"
            let view = scroller(window.contentView)
            wheel(30, 0)
            try await look("blue", 40, 200)
            wheel(0, 40)
            try await look("white", 40, 200)
            if scroller(window.contentView) !== view { line += " ANOTHER SCROLL VIEW" }
            if fine {
                good += 1
                if good > 2 { continue }
            } else {
                // Is it late, stale or lost? Then the same wheel again.
                wheel(0, 40)
                try await look("white", 40, 200)
            }
            XCTFail("PROBE \(when) \(run) \(fine ? "fine" : "WRONG")\(line)")
        }
        XCTFail("PROBE \(when) fine \(good) of 30")
    }

    private func scroller(_ view: NSView?) -> NSScrollView? {
        guard let view else { return nil }
        return view as? NSScrollView ?? view.subviews.lazy.compactMap { self.scroller($0) }.first
    }

    /// The colour drawn at a place, from the top left.
    private func color(_ window: NSWindow, _ x: Int, _ y: Int) -> String {
        guard let view = window.contentView, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return "nothing" }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let scale = bitmap.pixelsWide / 400
        guard let color = bitmap.colorAt(x: x * scale, y: y * scale)?.usingColorSpace(.sRGB) else { return "nothing" }
        switch (color.redComponent > 0.6, color.greenComponent > 0.6, color.blueComponent > 0.6) {
        case (true, true, true): return "white"
        case (true, false, false): return "red"
        case (false, true, false): return "green"
        case (false, false, true): return "blue"
        case (false, false, false): return "black"
        default: return "\(color)"
        }
    }

    private func textField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable { return field }
        for sub in view.subviews { if let found = textField(in: sub) { return found } }
        return nil
    }
}
#endif
