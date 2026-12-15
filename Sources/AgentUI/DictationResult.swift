import Foundation

/// What was heard: the text put in the draft (cleaned where the app can),
/// and the words as heard.
public struct DictationResult: Equatable, Sendable {
    public var text: String
    public var original: String

    public init(text: String, original: String) {
        self.text = text
        self.original = original
    }
}
