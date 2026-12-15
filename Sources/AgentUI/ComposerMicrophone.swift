import SwiftUI

/// The microphone in the send button's place (see `Dictation`): push-to-talk,
/// hands-free, slide to cancel, the first-use download, and its progress.
struct ComposerMicrophone: View {
    let dictation: any Dictation
    @Binding var phase: DictationPhase
    /// Told the result once it's transcribed.
    let finished: (DictationResult) -> Void
    /// Told why it couldn't listen or transcribe.
    let failed: (String) -> Void

    /// When the press began, while the microphone is held.
    @State private var pressedAt: Date?
    /// Slid far enough away while holding: letting go cancels.
    @State private var cancelling = false
    @State private var askingDownload = false

    /// A press shorter than this is a tap: hands-free.
    static let tapLength: TimeInterval = 0.35
    /// How far a held finger slides before letting go cancels.
    static let cancelDistance: CGFloat = 80

    var body: some View {
        content
            .alert(alertTitle, isPresented: $askingDownload) {
                let downloads = dictation.downloads
                if let first = downloads.first {
                    Button("Download \(first.title)") { dictation.download(first) }
                }
                if downloads.count > 1 {
                    Button("Download \(downloads[1].title)") { dictation.download(downloads[1]) }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(alertMessage)
            }
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .transcribing:
            ProgressView()
                .controlSize(.small)
                .agentCircleTarget()
                .accessibilityLabel("Transcribing")
                .accessibilityIdentifier("transcribing")
        case .listening(let handsFree):
            listening(handsFree: handsFree)
        case .idle:
            switch dictation.readiness {
            case .ready:
                pushToTalk(Image(systemName: "mic.fill").agentCircleTarget())
                    .accessibilityLabel("Dictate: hold to talk, or tap")
                    .accessibilityIdentifier("dictate")
            case .downloading(let fraction):
                Text("\(Int((fraction * 100).rounded()))%")
                    .font(.caption2.monospacedDigit())
                    .agentCircleTarget()
                    .accessibilityLabel("Downloading the speech model")
                    .accessibilityIdentifier("dictation-downloading")
            case .needsDownload, .unavailable:
                Button { askingDownload = true } label: { Image(systemName: "mic.fill").agentCircleTarget() }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dictate")
                    .accessibilityIdentifier("dictate")
            }
        }
    }

    /// Listening: the waveform swells with what's heard. Held, letting go
    /// stops (an ✕ once slid away: letting go cancels); hands-free, a tap stops.
    @ViewBuilder private func listening(handsFree: Bool) -> some View {
        let icon = Image(systemName: cancelling ? "xmark" : "waveform")
            .scaleEffect(1 + 0.4 * min(1, max(0, dictation.level)))
            .agentCircleTarget(tint: AgentComposerMetrics.stopTint)
        if handsFree {
            Button(action: end) { icon }
                .buttonStyle(.plain)
                .accessibilityLabel("Stop dictating")
                .accessibilityIdentifier("dictating")
        } else {
            pushToTalk(icon)
                .accessibilityLabel("Dictating: let go to stop")
                .accessibilityIdentifier("dictating")
        }
    }

    /// `label`, pressed to talk: held, it listens until let go; a tap
    /// listens hands-free; slid away, letting go cancels.
    private func pushToTalk<Label: View>(_ label: Label) -> some View {
        label.gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    if pressedAt == nil {
                        pressedAt = Date()
                        cancelling = false
                        begin()
                    }
                    let moved = (value.translation.width * value.translation.width + value.translation.height * value.translation.height).squareRoot()
                    cancelling = moved > Self.cancelDistance
                }
                .onEnded { _ in
                    let held = Date().timeIntervalSince(pressedAt ?? Date())
                    pressedAt = nil
                    if cancelling {
                        cancelling = false
                        dictation.cancel()
                        phase = .idle
                    } else if held < Self.tapLength {
                        phase = .listening(handsFree: true)
                    } else {
                        end()
                    }
                }
        )
    }

    private func begin() {
        phase = .listening(handsFree: false)
        Task { @MainActor in
            do {
                try await dictation.start()
            } catch {
                guard phase != .idle else { return }
                phase = .idle
                failed("\(error)")
            }
        }
    }

    private func end() {
        guard case .listening = phase else { return }
        phase = .transcribing
        Task { @MainActor in
            do {
                let result = try await dictation.finish()
                phase = .idle
                finished(result)
            } catch {
                phase = .idle
                failed("\(error)")
            }
        }
    }

    private var alertTitle: String {
        if case .unavailable = dictation.readiness, dictation.downloads.isEmpty { return "Voice input isn't available" }
        return "Voice input needs a speech model"
    }

    private var alertMessage: String {
        var lines: [String] = []
        if case .unavailable(let why) = dictation.readiness { lines.append(why) }
        let downloads = dictation.downloads
        if !downloads.isEmpty {
            lines.append("It's downloaded once to this device, and what you say never leaves it.")
            lines += downloads.map { "\($0.title): \($0.detail)" }
        }
        return lines.joined(separator: "\n")
    }
}
