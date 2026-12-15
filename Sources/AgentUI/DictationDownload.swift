import Foundation

/// A download the microphone offers: what it is, and what it costs.
public struct DictationDownload: Identifiable, Hashable, Sendable {
    public let id: String
    /// As the button says it: "Accurate".
    public let title: String
    /// Its size and what it's for: "574 MB, best for code".
    public let detail: String

    public init(id: String, title: String, detail: String) {
        self.id = id
        self.title = title
        self.detail = detail
    }
}
