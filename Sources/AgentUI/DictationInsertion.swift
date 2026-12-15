import Foundation

/// Dictation's text into a draft, and back to the words as heard: what the
/// composer does with a result, apart so it can be tested.
enum DictationInsertion {
    /// `text` after `draft`, with a space between where neither has one.
    static func inserting(_ text: String, into draft: String) -> String {
        guard !text.isEmpty else { return draft }
        guard !draft.isEmpty, !draft.hasSuffix(" "), !draft.hasSuffix("\n") else { return draft + text }
        return draft + " " + text
    }

    /// `draft` with the last `result.text` in it as `result.original`; nil
    /// once it isn't there (edited away).
    static func restoringOriginal(_ result: DictationResult, in draft: String) -> String? {
        guard !result.text.isEmpty, let range = draft.range(of: result.text, options: .backwards) else { return nil }
        return draft.replacingCharacters(in: range, with: result.original)
    }
}
