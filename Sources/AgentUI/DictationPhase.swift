import Foundation

/// Where dictation is, as the composer shows it.
enum DictationPhase: Equatable {
    case idle
    /// Listening: held (let go to stop), or hands-free (tap to stop).
    case listening(handsFree: Bool)
    /// What was heard is being transcribed.
    case transcribing
}
