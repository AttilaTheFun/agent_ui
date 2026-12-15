import SwiftUI

/// Speech into the draft, as the app provides it (push-to-talk): the
/// composer's microphone, shown in the send button's place while nothing is
/// written. Hold it to talk and let go, or tap it to talk hands-free and tap
/// again; slide away while holding to cancel. What was heard is transcribed
/// once the person stops, then put into the draft, cleaned (fillers dropped,
/// spoken corrections applied) where the app can, with the words as heard a
/// tap away. Nothing is sent without the person sending it.
///
/// The app's object does the listening and the transcribing, and says what
/// it needs first: a model to download, the first time, after asking. The
/// composer reads `readiness` and `level` in its body: an `@Observable`
/// implementation redraws it as they change.
@MainActor
public protocol Dictation: AnyObject {
    /// What the microphone can do now.
    var readiness: DictationReadiness { get }
    /// How loud what's heard is while listening, 0…1: the microphone's meter.
    var level: Double { get }
    /// What can be downloaded so it can listen, offered when it needs one,
    /// the one it suggests first.
    var downloads: [DictationDownload] { get }
    /// Downloads `choice`; `readiness` says how it goes.
    func download(_ choice: DictationDownload)
    /// Starts listening. Throws when the system refuses (no microphone, no
    /// permission) or it isn't ready.
    func start() async throws
    /// Stops listening and transcribes what was heard. Throws when it can't.
    func finish() async throws -> DictationResult
    /// Stops listening and drops what was heard.
    func cancel()
}
