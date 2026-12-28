#if canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
@testable import AgentUI

/// The composer keeps the keyboard after a send on a Mac: the field is made
/// anew then (AgentComposer.settle), and the new one was left without it, so
/// the next message needed a click first.
@MainActor
final class ComposerFocusTests: XCTestCase {
    @MainActor @Observable final class Model {
        var draft = ""
        var sent: [String] = []
        /// What `send` leaves in the draft: nothing where it was sent.
        var keeps = false
    }

    struct Harness: View {
        @Bindable var model: Model
        let ownFocus: Bool
        @FocusState private var focused: Bool

        var body: some View {
            VStack {
                Spacer()
                AgentComposer(draft: $model.draft, busy: false, send: {
                    model.sent.append(model.draft)
                    if !model.keeps { model.draft = "" }
                }, stop: {}, focus: ownFocus ? nil : $focused, controls: { EmptyView() }, attachments: { EmptyView() })
            }
            .frame(width: 560, height: 400)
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

    private func host(_ model: Model, ownFocus: Bool) throws -> NSWindow {
        let window = KeyWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Harness(model: model, ownFocus: ownFocus))
        window.makeKeyAndOrderFront(nil)
        spin(0.3)
        let field = try XCTUnwrap(textField(in: try XCTUnwrap(window.contentView)), "no text field")
        XCTAssertTrue(window.makeFirstResponder(field))
        spin(0.2)
        return window
    }

    /// A borderless window that takes the keyboard.
    private final class KeyWindow: NSWindow {
        override var canBecomeKey: Bool { true }
    }

    /// Keys as the window gives them to whatever has the keyboard.
    private func type(_ text: String, in window: NSWindow) {
        for character in text {
            let code: UInt16 = character == "\r" ? 36 : 0
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                if let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                windowNumber: window.windowNumber, context: nil, characters: String(character),
                                                charactersIgnoringModifiers: String(character), isARepeat: false, keyCode: code) {
                    window.sendEvent(event)
                }
            }
            spin()
        }
    }

    /// Two messages and the start of a third, with nothing but the keys.
    private func messagesInARow(ownFocus: Bool) throws {
        let model = Model()
        let window = try host(model, ownFocus: ownFocus)
        defer { window.close() }
        type("one\r", in: window)
        XCTAssertEqual(model.sent, ["one"])
        spin(0.3)
        XCTAssertTrue(window.firstResponder is NSTextView, "the field has the keyboard after a send: \(String(describing: window.firstResponder))")
        type("two\r", in: window)
        XCTAssertEqual(model.sent, ["one", "two"])
        spin(0.3)
        type("thr", in: window)
        XCTAssertEqual(model.draft, "thr")
        let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
        XCTAssertEqual(editor.string, "thr", "none of what was sent is left in the field")
    }

    func testTheNextMessageIsTypedWithoutAClick() throws { try messagesInARow(ownFocus: true) }

    /// With the app's own focus state, as Visor's.
    func testTheNextMessageIsTypedWithoutAClickInAnAppsFocus() throws { try messagesInARow(ownFocus: false) }

    /// Typed at once after Return, before the new field is there.
    func testLettersTypedStraightAfterASend() throws {
        let model = Model()
        let window = try host(model, ownFocus: false)
        defer { window.close() }
        type("one\r", in: window)
        type("two", in: window)
        XCTAssertEqual(model.draft, "two")
    }

    /// A send the app refused leaves the words, and the keyboard, there.
    func testARefusedSendKeepsTheKeyboard() throws {
        let model = Model()
        model.keeps = true
        let window = try host(model, ownFocus: false)
        defer { window.close() }
        type("one\r", in: window)
        type("s", in: window)
        XCTAssertEqual(model.sent, ["one"])
        XCTAssertEqual(model.draft.count, 4, model.draft)
    }
}
#endif
