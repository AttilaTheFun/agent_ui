#if canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
@testable import AgentUI

/// The thread over the composer on a Mac, watched frame by frame while it
/// moves: the whole AgentView in a window, keys sent to it, and every frame
/// held against the picture before (ThreadMotion). Whatever the composer
/// does, the thread only scrolls: no row is cut off, fades or goes back,
/// and it stops with its end above the box.
@MainActor
final class ThreadStillnessTests: XCTestCase {
    @MainActor @Observable final class Page {
        var draft: String
        var messages: [TranscriptMessage]
        init(draft: String, messages: [TranscriptMessage]) {
            self.draft = draft
            self.messages = messages
        }
    }

    struct Harness: View {
        @Bindable var page: Page

        var body: some View {
            AgentView(messages: page.messages, emptyBody: "", draft: $page.draft, busy: false, send: {
                page.messages.append(TranscriptMessage(id: "sent", role: .user, text: page.draft))
                page.draft = ""
            }, stop: {}, controls: { EmptyView() }, attachments: { EmptyView() })
        }
    }

    private static let size = CGSize(width: 760, height: 700)
    /// Pixels a point in the pictures, and stretches across them.
    private static let scale = 2, stretches = 48
    /// The top of the pane, where the thread fades under the bar.
    private static let fade: CGFloat = 60
    /// The box around the draft: its padding, its controls and the room
    /// under it, with some to spare.
    private static let around: CGFloat = 110

    private struct Shown {
        let window: NSWindow
        let page: Page
        /// The draft's own scroll view, as tall as its lines.
        let draft: NSScrollView
        var draftHeight: CGFloat { draft.frame.height }
    }

    /// The longest a busy Mac is waited for, and how long the thread stands
    /// still before its motion is over, in seconds.
    private static let patience = 10.0, still = 0.4

    /// Runs the window until `done`, or the patience ends.
    private func wait(until done: () -> Bool) {
        let limit = Date().addingTimeInterval(Self.patience)
        while !done(), Date() < limit { spin(0.05) }
    }

    /// Whether two frames have the same thread, above `under` points.
    private func same(_ a: [UInt8], _ b: [UInt8], under: CGFloat) -> Bool {
        let count = Int(Self.size.height - under) * Self.scale * Int(Self.size.width) * Self.scale
        return a.withUnsafeBytes { a in b.withUnsafeBytes { b in memcmp(a.baseAddress!, b.baseAddress!, count) == 0 } }
    }

    private func spin(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    private func textField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable { return field }
        for sub in view.subviews { if let found = textField(in: sub) { return found } }
        return nil
    }

    /// The recording's: a thread longer than the window, words of its own
    /// in every row, and a draft of a few lines.
    private func show(draft: String) throws -> Shown {
        let words = ["indexer", "SwiftUI", "a path in the rule", "the Safari retry", "until a Mac is free", "Combine", "the running builds"]
        let messages = (0..<14).map { index in
            TranscriptMessage(id: "row \(index)", role: index % 3 == 1 ? .user : .assistant,
                              text: (0...(index % 4 * 9 + 3)).map { "\(words[($0 * 5 + index) % words.count]) \(index)\($0)" }.joined(separator: ", "))
        }
        let page = Page(draft: draft, messages: messages)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = NSHostingView(rootView: Harness(page: page))
        window.orderFrontRegardless()
        addTeardownBlock { @MainActor in window.close() }
        let content = try XCTUnwrap(window.contentView)
        wait { textField(in: content) != nil }
        let field = try XCTUnwrap(textField(in: content), "no text field")
        XCTAssertTrue(window.makeFirstResponder(field))
        let editor = try XCTUnwrap(field.currentEditor() as? NSTextView, "no field editor")
        editor.setSelectedRange(NSRange(location: (draft as NSString).length, length: 0))
        let shown = Shown(window: window, page: page, draft: try XCTUnwrap(field.enclosingScrollView, "no scroll view around the draft"))
        // Opened and settled on its end (TranscriptView.settle: 1.2 s of
        // timers), and drawn there.
        spin(1.6)
        var last = try frame(of: shown), since = Date()
        let limit = Date().addingTimeInterval(Self.patience)
        while Date().timeIntervalSince(since) < Self.still, Date() < limit {
            spin(0.05)
            let now = try frame(of: shown)
            if !same(now, last, under: shown.draftHeight + Self.around) { (last, since) = (now, Date()) }
        }
        return shown
    }

    private func press(_ characters: String, _ code: UInt16, shift: Bool = false, in shown: Shown) {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: shift ? .shift : [], timestamp: 0,
                                     windowNumber: shown.window.windowNumber, context: nil, characters: characters,
                                     charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)
        if let event { shown.window.sendEvent(event) }
    }

    /// The window's content as it is drawn this moment, a byte a pixel: the
    /// layers where their animations have them.
    private func frame(of shown: Shown) throws -> [UInt8] {
        let view = try XCTUnwrap(shown.window.contentView)
        let layer = try XCTUnwrap(view.layer, "no layer")
        let width = Int(Self.size.width) * Self.scale, height = Int(Self.size.height) * Self.scale
        var pixels = [UInt8](repeating: 0, count: width * height)
        try pixels.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
            context.scaleBy(x: CGFloat(Self.scale), y: CGFloat(Self.scale))
            // First row at the top.
            if view.isFlipped {
                context.translateBy(x: 0, y: Self.size.height)
                context.scaleBy(x: 1, y: -1)
            }
            (layer.presentation() ?? layer).render(in: context)
        }
        return pixels
    }

    /// The thread in a frame, above a composer `under` points tall.
    private func picture(_ pixels: [UInt8], under: CGFloat) -> ThreadPicture {
        let width = Int(Self.size.width) * Self.scale
        // Not the scroller, at the right edge.
        let across = (width - 40 * Self.scale) / Self.stretches
        let rows = Int(Self.fade) * Self.scale..<Int(Self.size.height - under) * Self.scale
        return ThreadPicture(rows: rows.map { row in
            (0..<Self.stretches).map { stretch in
                let start = row * width + stretch * across
                var sum = 0
                for index in start..<(start + across) { sum += Int(pixels[index]) }
                return UInt8(sum / across)
            }
        })
    }

    /// What was seen of a motion: the picture before it, and every frame
    /// of it, as pixels too.
    private struct Seen {
        let motion: ThreadMotion
        let frames: [ThreadPicture]
        let pixels: [[UInt8]]
    }

    /// Fails unless the thread only scrolled, by `up` pixels in all, and
    /// then keeps the frames.
    private func assertScrolled(_ seen: Seen, against motion: ThreadMotion? = nil, up: Int, line: UInt = #line) throws {
        let faults = (motion ?? seen.motion).faults(in: seen.frames, up: up)
        XCTAssertEqual(faults, [], line: line)
        if !faults.isEmpty { try keep(seen.pixels) }
    }

    /// The frames as pictures (PGM, 2 MB each), where THREAD_FRAMES names a
    /// folder.
    private func keep(_ frames: [[UInt8]]) throws {
        guard let folder = ProcessInfo.processInfo.environment["THREAD_FRAMES"] else { return }
        let test = URL(fileURLWithPath: folder).appendingPathComponent(name.filter { $0.isLetter })
        try FileManager.default.createDirectory(at: test, withIntermediateDirectories: true)
        let head = Data("P5 \(Int(Self.size.width) * Self.scale) \(Int(Self.size.height) * Self.scale) 255\n".utf8)
        for (index, pixels) in frames.enumerated() {
            try (head + Data(pixels)).write(to: test.appendingPathComponent("\(1000 + index).pgm"))
        }
    }

    /// Does `act`, and watches the thread: for a second at least, until
    /// what was to come of it (`done`) has, and the thread stands still.
    private func watch(_ shown: Shown, tallest: CGFloat, until done: () -> Bool, _ act: () -> Void) throws -> Seen {
        let under = tallest + Self.around
        let still = try frame(of: shown)
        let rest = picture(still, under: under)
        let words = rest.rows.filter { ($0.max() ?? 0) - ($0.min() ?? 0) > 60 }.count
        XCTAssertGreaterThan(words, rest.rows.count / 5, "the picture has no words in it")
        act()
        var frames: [[UInt8]] = []
        var pictures: [ThreadPicture] = []
        let begun = Date()
        var moved = begun
        while Date().timeIntervalSince(begun) < 1 || frames.count <= 10 || !done() || Date().timeIntervalSince(moved) < Self.still {
            guard Date().timeIntervalSince(begun) < Self.patience else { break }
            spin(1.0 / 120)
            let now = try frame(of: shown)
            let last = frames.last ?? still
            let standing = same(now, last, under: under)
            if !standing { moved = Date() }
            // Standing still takes no more memory.
            frames.append(standing ? last : now)
        }
        XCTAssertTrue(done(), "what was to come of it never did")
        // A frame the same as the one before has its picture.
        for (index, pixels) in frames.enumerated() {
            pictures.append(index > 0 && same(pixels, frames[index - 1], under: under) ? pictures[index - 1] : picture(pixels, under: under))
        }
        XCTAssertGreaterThan(frames.count, 10, "too few frames to see a motion in")
        return Seen(motion: ThreadMotion(rest: rest), frames: pictures, pixels: [still] + frames)
    }

    private let lines = "Also I was browsing the repository, and can you get rid of the projects checked in? It should build as the others do. "
        + "The site should be drawn as the pages are, with the graphics embedded in it, wherever that can be done, and with the least there is to load. "
        + "In practice the other way only makes sense for something drawn whole (straight into the graphics API)"

    /// The recording of 26 December: a draft of several lines, Shift-Return
    /// at its end. The box grows by a line, and the thread goes up by it.
    func testShiftReturnMovesTheThreadUpWhole() throws {
        let shown = try show(draft: lines)
        let before = shown.draftHeight
        let seen = try watch(shown, tallest: before + 40, until: { shown.draftHeight > before }) { press("\r", 36, shift: true, in: shown) }
        let grown = shown.draftHeight - before
        XCTAssertGreaterThan(grown, 8, "the box didn't grow")
        try assertScrolled(seen, up: Int((grown * CGFloat(Self.scale)).rounded()))
    }

    /// The new line deleted again: the box shrinks, and the thread comes
    /// down with it.
    func testDeletingALineMovesTheThreadDownWhole() throws {
        let shown = try show(draft: lines + "\n")
        let before = shown.draftHeight
        let seen = try watch(shown, tallest: before, until: { shown.draftHeight < before }) { press("\u{7F}", 51, in: shown) }
        let shrunk = before - shown.draftHeight
        XCTAssertGreaterThan(shrunk, 8, "the box didn't shrink")
        try assertScrolled(seen, up: -Int((shrunk * CGFloat(Self.scale)).rounded()))
    }

    /// Letters that fit on the line move nothing.
    func testALetterMovesNothing() throws {
        let shown = try show(draft: "One line")
        let seen = try watch(shown, tallest: shown.draftHeight, until: { shown.page.draft == "One linex" }) { press("x", 7, in: shown) }
        XCTAssertEqual(shown.page.draft, "One linex")
        try assertScrolled(seen, up: 0)
    }

    /// Return: the words leave the box, which gives up its lines, and go in
    /// at the thread's end, all in one motion.
    func testSendingMovesTheThreadWhole() throws {
        let shown = try show(draft: lines)
        let seen = try watch(shown, tallest: shown.draftHeight, until: { shown.page.messages.last?.id == "sent" }) { press("\r", 36, in: shown) }
        XCTAssertEqual(shown.page.messages.last?.id, "sent")
        // The rows that were there: the new one comes in under them.
        let motion = ThreadMotion(rest: seen.motion.rest.toItsEnd)
        let last = motion.place(of: try XCTUnwrap(seen.frames.last), reach: 400)
        try assertScrolled(seen, against: motion, up: last.up)
    }
}
#endif
