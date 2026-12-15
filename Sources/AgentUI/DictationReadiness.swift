import Foundation

/// What the microphone can do now.
public enum DictationReadiness: Equatable, Sendable {
    /// It listens when asked.
    case ready
    /// It needs a download first: the microphone asks, offering `downloads`.
    case needsDownload
    /// A download is on its way, this far (0…1).
    case downloading(fraction: Double)
    /// It can't listen here, and says why (the download failed, no room).
    case unavailable(String)
}
