#if canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
@testable import AgentUI

/// The composer's whole box is its field's to tap: a click in the room
/// around the message (above it, below it, beside the controls) focuses
/// the field, as a click on its words does, while the box looks as it did.
/// Hosted in a window shown in front, clicked with AppKit's own events.
@MainActor
final class ComposerTapTargetTests: XCTestCase {
    struct Harness: View {
        @State private var draft = ""

        var body: some View {
            AgentComposer(draft: $draft, busy: false, send: {}, stop: {})
                .frame(width: 520)
        }
    }

    private func spin(_ seconds: Double = 0.05) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    private func textField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable { return field }
        for sub in view.subviews { if let found = textField(in: sub) { return found } }
        return nil
    }

    private func click(_ point: NSPoint, in window: NSWindow) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
            if let event { window.sendEvent(event) }
        }
        spin(0.2)
    }

    /// Whether the field has the keyboard: its field editor is the window's.
    private func isFocused(_ field: NSTextField) -> Bool { field.currentEditor() != nil }

    /// The composer hosted, its field unfocused, and the field's frame in
    /// the window (AppKit's: y up).
    private func host() throws -> (NSWindow, NSTextField, NSRect) {
        // Shown and key, in the front app: SwiftUI takes a click's gesture
        // only in a window that is.
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.regular)
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 560, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Harness())
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        addTeardownBlock { window.close() }
        window.layoutIfNeeded()
        spin(0.5)
        let field = try XCTUnwrap(textField(in: try XCTUnwrap(window.contentView)), "no text field")
        window.makeFirstResponder(nil)
        spin()
        XCTAssertFalse(isFocused(field), "unfocused to begin with")
        return (window, field, field.convert(field.bounds, to: nil))
    }

    /// The control: a click on the field itself focuses it (the clicks
    /// reach the window).
    func testAClickOnTheFieldFocusesIt() throws {
        let (window, field, frame) = try host()
        click(NSPoint(x: frame.midX, y: frame.midY), in: window)
        XCTAssertTrue(isFocused(field), "a click on the field")
    }

    /// Just above the message's first line, in the box's room around it.
    func testAClickAboveTheMessageFocusesTheField() throws {
        let (window, field, frame) = try host()
        click(NSPoint(x: frame.midX, y: frame.maxY + AgentComposerMetrics.textInset / 2), in: window)
        XCTAssertTrue(isFocused(field), "a click in the room above the message")
    }

    /// Left of the message, in the box's inset.
    func testAClickBesideTheMessageFocusesTheField() throws {
        let (window, field, frame) = try host()
        click(NSPoint(x: frame.minX - AgentComposerMetrics.textInset / 2, y: frame.midY), in: window)
        XCTAssertTrue(isFocused(field), "a click in the inset beside the message")
    }

    /// Below the message, between it and the row of controls, away from
    /// the send button.
    func testAClickBelowTheMessageFocusesTheField() throws {
        let (window, field, frame) = try host()
        click(NSPoint(x: frame.midX, y: frame.minY - 4), in: window)
        XCTAssertTrue(isFocused(field), "a click below the message")
    }
}
#endif
