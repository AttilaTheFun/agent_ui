import AgentUI
import SwiftUI

/// The app: a long conversation, and the stretch of it that is held.
@MainActor @Observable
final class Conversation {
    private(set) var held = 0..<0
    private(set) var messages: [TranscriptMessage] = []
    private(set) var catchUp = false
    /// A turn is on: a line under the thread, and one above the composer.
    private(set) var works = false
    /// The threads opened so far: each a view of its own.
    private(set) var opened = 0
    var draft = ""
    /// The composer's field has the keyboard.
    var writes = false
    /// The pages asked for.
    private(set) var asked = 0
    /// A page asked for stays on its way.
    var isLate = false
    private var loading = false
    /// How many rows a page brings.
    static let page = 50

    /// Rows of every length, and runs of tool calls that go on over the
    /// border of every page (`page`). Each hundredth has the same words, so the thread
    /// ends with the same picture wherever a page of them does.
    static func message(_ index: Int) -> TranscriptMessage {
        if (46...53).contains(index % 100) {
            return TranscriptMessage(id: "row \(index)", role: .tool, text: "Looked at file \(index)", toolName: "Read")
        }
        let words = index % 100 == 99 ? "And that is where it ends, for now." : "Row \(index)" + String(repeating: ", with some words of its own to read", count: index * 7 % 23)
        return TranscriptMessage(id: "row \(index)", role: index % 5 == 3 ? .user : .assistant, text: words)
    }

    func open() {
        opened += 1
        (asked, loading, isLate, works) = (0, false, false, false)
        hold(0..<0, catchUp: true)
    }

    func hold(_ range: Range<Int>, catchUp: Bool = false, works: Bool = false) {
        held = range
        self.works = works
        self.catchUp = catchUp
        messages = range.map(Self.message)
    }

    /// A page takes a moment; asked again meanwhile, nothing more is done.
    func loadEarlier() {
        asked += 1
        guard !loading else { return }
        loading = true
        Task {
            repeat { try? await Task.sleep(for: .milliseconds(250)) } while isLate
            loading = false
            hold(max(0, held.lowerBound - Self.page)..<held.upperBound)
        }
    }
}
