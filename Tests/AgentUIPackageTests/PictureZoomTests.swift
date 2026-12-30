@testable import AgentUI
import AppKit
import SwiftUI
import XCTest

/// The picture viewer zoomed into: its sizes and places, and that a wheel or
/// two fingers move it, within its own room.
@MainActor
final class PictureZoomTests: XCTestCase {
    private let tall = PictureZoom(room: CGSize(width: 800, height: 600), proportion: 0.5)

    func testAPictureFitsItsRoomAndGrows() {
        XCTAssertEqual(tall.picture(at: 1), CGSize(width: 300, height: 600))
        XCTAssertEqual(tall.content(at: 1), CGSize(width: 800, height: 600))
        // Still narrower than the room: nothing to scroll to sideways.
        XCTAssertEqual(tall.content(at: 2), CGSize(width: 800, height: 1200))
        XCTAssertEqual(tall.content(at: 4), CGSize(width: 1200, height: 2400))
        let unknown = PictureZoom(room: CGSize(width: 800, height: 600), proportion: nil)
        XCTAssertEqual(unknown.content(at: 2), CGSize(width: 1600, height: 1200))
    }

    func testWhatIsUnderThePointerStays() {
        // The middle, then a place in the picture's lower right.
        XCTAssertEqual(tall.offset(keeping: CGPoint(x: 400, y: 300), from: .zero, at: 1, to: 2), CGPoint(x: 0, y: 300))
        let kept = tall.offset(keeping: CGPoint(x: 450, y: 450), from: .zero, at: 1, to: 4)
        XCTAssertEqual(kept, CGPoint(x: 350, y: 1350))
        // (50, 150) from the room's middle, four times as far from the picture's.
        XCTAssertEqual(CGPoint(x: kept.x + 450 - 600, y: kept.y + 450 - 1200), CGPoint(x: 200, y: 600))
    }

    func testItStopsAtTheEdges() {
        XCTAssertEqual(tall.held(CGPoint(x: -50, y: 5000), at: 2), CGPoint(x: 0, y: 600))
        XCTAssertEqual(tall.offset(keeping: CGPoint(x: 400, y: 600), from: CGPoint(x: 0, y: 600), at: 2, to: 1), .zero)
    }

    /// Zoomed to twice its size and scrolled both ways: the picture moves,
    /// and nothing of it is drawn outside its room.
    func testAWheelMovesAZoomedPicture() async throws {
        let earlier = TranscriptImages.render
        defer { TranscriptImages.render = earlier }
        // Red, green over blue, white.
        TranscriptImages.render = { _, _ in
            AnyView(VStack(spacing: 0) {
                HStack(spacing: 0) { Color(red: 1, green: 0, blue: 0); Color(red: 0, green: 1, blue: 0) }
                HStack(spacing: 0) { Color(red: 0, green: 0, blue: 1); Color(red: 1, green: 1, blue: 1) }
            }.aspectRatio(4 / 3, contentMode: .fit))
        }
        let window = NSWindow(contentRect: CGRect(x: 100, y: 100, width: 400, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: VStack(spacing: 0) {
            ZoomablePicture(url: "picture", zoom: 2).frame(height: 300)
            Color.black.frame(height: 100)
        }.frame(width: 400, height: 400))
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        try await expect("red", window, 20, 20)
        try await expect("red", window, 300, 200)
        XCTAssertEqual(color(window, 200, 350), "black", "what is below the picture isn't drawn over")

        for _ in 0..<20 { wheel(window, down: 30, right: 0) }
        try await expect("blue", window, 40, 200, "scrolled down") { wheel(window, down: 30, right: 0) }
        for _ in 0..<20 { wheel(window, down: 0, right: 40) }
        try await expect("white", window, 40, 200, "scrolled right") { wheel(window, down: 0, right: 40) }
        try await stops(window)
        XCTAssertEqual(color(window, 380, 280), "white", "no further than the picture's corner")
        XCTAssertEqual(color(window, 200, 350), "black")
    }

    /// Waits for a place to show a colour, as long as a busy Mac may take,
    /// going on with `meanwhile`: AppKit now and then (once in 30 windows)
    /// keeps a burst of wheel events back until the next one, which a hand
    /// on the wheel sends and a test that only waits doesn't.
    private func expect(_ expected: String, _ window: NSWindow, _ x: Int, _ y: Int, _ why: String = "", line: UInt = #line,
                        meanwhile: () -> Void = {}) async throws {
        let limit = ContinuousClock.now + .seconds(10)
        while color(window, x, y) != expected, ContinuousClock.now < limit {
            try await Task.sleep(for: .milliseconds(50))
            meanwhile()
        }
        let at = scrollView(window.contentView)?.contentView.bounds.origin ?? .zero
        XCTAssertEqual(color(window, x, y), expected, "\(why), scrolled by \(at.x), \(at.y)", line: line)
    }

    /// Waits for the picture to stand still for a third of a second.
    private func stops(_ window: NSWindow, line: UInt = #line) async throws {
        let limit = ContinuousClock.now + .seconds(10)
        var last = scrollView(window.contentView)?.documentVisibleRect, since = ContinuousClock.now
        while ContinuousClock.now - since < .milliseconds(300) {
            guard ContinuousClock.now < limit else { return XCTFail("the picture never stops", line: line) }
            try await Task.sleep(for: .milliseconds(50))
            let now = scrollView(window.contentView)?.documentVisibleRect
            if now != last { (last, since) = (now, .now) }
        }
    }

    /// A trackpad's scroll, to the scroll view under the picture.
    private func wheel(_ window: NSWindow, down: Int32, right: Int32) {
        guard let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: -down, wheel2: -right, wheel3: 0),
              let scroll = NSEvent(cgEvent: event), let view = scrollView(window.contentView) else { return XCTFail("nothing scrolls") }
        view.scrollWheel(with: scroll)
    }

    private func scrollView(_ view: NSView?) -> NSScrollView? {
        guard let view else { return nil }
        return view as? NSScrollView ?? view.subviews.lazy.compactMap { self.scrollView($0) }.first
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
}
