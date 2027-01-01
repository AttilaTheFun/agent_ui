// The agent's transcript: user/assistant bubbles, tool activity rows, the
// streaming reply, and an empty state — the same rows in both Shakers
// and in Visor. Each app maps its chat model to `TranscriptMessage`.

import SwiftUI
// Quick Look on Apple's platforms alone, as the files it opens
// (TranscriptFiles, TranscriptImages) are: from isomer 0.72 the web and
// Android import a QuickLook of Isomer's too, so canImport(QuickLook) alone
// no longer means Apple.
#if canImport(QuickLook) && (canImport(AppKit) || canImport(UIKit))
import QuickLook
#endif

/// The transcript: the record's messages, and under them one status row
/// that is always there. The rows change only when the record does; what
/// the turn is doing changes the status row's words, never its height.
/// Where the thread stands is ThreadScroll's to say, and nothing else's: on
/// its end until the reader leaves it, and from then on the rows they read
/// stay where they are, whatever comes or goes around them.
public struct TranscriptView: View {
    let messages: [TranscriptMessage]
    /// The agent is working: the status row shows its spinner.
    let busy: Bool
    /// What the turn is doing now (tool calls, subagents, the task list).
    let status: [ActivityItem]
    /// A label for the status row when nothing in `status` is running
    /// ("Thinking…", or the road to the computer while it is down).
    let activity: String?
    /// The last failure, in the status row while the agent is idle.
    let error: String?
    let emptyTitle: String
    let emptyBody: String
    let emptyFootnote: String?
    /// Given when the thread goes back further than what is shown: called
    /// as the reader comes near the first row, once for each page
    /// (ThreadPages), and again when they come back to it; the app ignores
    /// a call while a page is on its way. Held, not a closure, so the view
    /// compares equal across its parent's passes (AgentView keeps one; the
    /// public initialiser makes one each time).
    let loadEarlier: ViewAction?
    /// Asks for the rows after the last held, and for the newest: nil while
    /// the rows held go to the thread's end.
    let loadLater: ViewAction?
    let goToEnd: ViewAction?
    /// Rows that came in past the end held, so far: for the pill.
    let newBelow: Int
    /// A message is being sent this moment: the thread goes to its end,
    /// wherever it was read, and the message goes in there at once.
    let sending: Bool
    /// The reader is typing in the composer: rows for the thread's end wait
    /// until they pause, as they do while it is scrolled.
    let typing: Bool
    /// Where the reader is, told once they stop (TranscriptViewport).
    let viewport: ViewportReport?
    /// The rows the app's latest change brought are history it caught up
    /// on (the app back from the background, a session taken up again),
    /// not a reply arriving: they are there at once, not eased in from
    /// below.
    let catchUp: Bool
    /// What AgentView counts this thread's own passes with, and how many
    /// there were as it gave it (nil on Apple's SwiftUI, and for the public
    /// initialiser).
    let passes: ThreadPasses?
    let pass: Int

    public init(messages: [TranscriptMessage], busy: Bool = false, status: [ActivityItem] = [], activity: String? = nil,
                error: String? = nil, emptyTitle: String = "What should we build?", emptyBody: String, emptyFootnote: String? = nil,
                loadEarlier: (() -> Void)? = nil, sending: Bool = false, typing: Bool = false,
                catchUp: Bool = false) {
        self.init(messages: messages, busy: busy, status: status, activity: activity, error: error, emptyTitle: emptyTitle,
                  emptyBody: emptyBody, emptyFootnote: emptyFootnote, earlier: loadEarlier.map { ViewAction(run: $0) },
                  sending: sending, typing: typing, catchUp: catchUp)
    }

    /// With the call for earlier rows held by the caller, kept across its
    /// passes.
    init(messages: [TranscriptMessage], busy: Bool, status: [ActivityItem], activity: String?, error: String?,
         emptyTitle: String, emptyBody: String, emptyFootnote: String?, earlier loadEarlier: ViewAction?,
         later loadLater: ViewAction? = nil, goToEnd: ViewAction? = nil, newBelow: Int = 0, sending: Bool, typing: Bool = false,
         viewport: ViewportReport? = nil, catchUp: Bool = false, passes: ThreadPasses? = nil) {
        self.passes = passes
        pass = passes?.count ?? 0
        self.viewport = viewport
        self.catchUp = catchUp
        self.sending = sending
        self.typing = typing
        self.messages = messages
        self.busy = busy
        self.status = status
        self.activity = activity
        self.error = error
        self.emptyTitle = emptyTitle
        self.emptyBody = emptyBody
        self.emptyFootnote = emptyFootnote
        self.loadEarlier = loadEarlier
        self.loadLater = loadLater
        self.goToEnd = goToEnd
        self.newBelow = newBelow
    }

    /// Where the thread stands, which of its rows are laid out, and what
    /// moves as they change.
    @State private var stage = ThreadStage()
    /// The rows' leading room, so their column is centred in the pane as the
    /// composer is (PaneCentring).
    @State private var centring = PaneCentring()
    /// How long the pill stays after the last rows it counts came in
    /// (`EnvironmentValues.newRowsPillSeconds`).
    @Environment(\.newRowsPillSeconds) private var pillSeconds

    /// The attachment a row asked to see whole: a picture, a video, a
    /// file. Set while its bytes are fetched (the tile shows that), then
    /// shown by the system's preview where there is one, else the viewer.
    /// Kept here, as the open run of tool calls is, and lent to the rows
    /// through the environment: a row is rebuilt on every delta that
    /// arrives, and state inside one goes with it.
    @State private var openedImage: String?
    @State private var openedCalls: [TranscriptMessage]?
    #if canImport(QuickLook) && (canImport(AppKit) || canImport(UIKit))
    /// The attachment as a file, for the system's preview (Quick Look).
    @State private var previewFile: URL?
    #endif

    /// Whether an attachment is a picture, by its name: one the
    /// transcript's own viewer shows, rather than the system's preview.
    static func isPicture(_ reference: String) -> Bool {
        guard let dot = reference.lastIndex(of: "."), !reference[dot...].contains("/") else { return false }
        return ["png", "jpg", "jpeg", "gif", "heic", "heif", "webp", "tif", "tiff", "bmp"]
            .contains(reference[reference.index(after: dot)...].lowercased())
    }

    public var body: some View {
        passes?.passes(given: pass)
        stage.loadEarlier = loadEarlier
        stage.loadLater = loadLater
        stage.goToNewest = goToEnd
        stage.viewport = viewport
        stage.pillSeconds = pillSeconds
        stage.open(messages, endsShort: loadLater != nil)
        return presenting(changes(thread))
    }

    /// The rows, and the pill over them.
    private var thread: some View {
        ThreadList(stage: stage, centring: centring) { rows }
            // A plain scroll view's own edge is a hard band under the bar.
            .softTopEdge()
            .onScrollPhaseChange { _, phase in
                let touched = phase == .tracking || phase == .interacting
                // A host's own list animates on its way to the thread's end.
                let moving = phase == .decelerating || phase == .interacting && ThreadHost.isHeldByFinger || phase == .animating && ThreadHost.isExact
                stage.moves(touched: touched, moving: moving)
            }
            .overlay(alignment: .bottom) {
                if stage.unseen > 0 {
                    NewRowsPill(count: stage.unseen) { stage.goToEnd() }
                        .padding(.bottom, 10)
                        .transition(.opacity)
                }
            }
    }

    /// The one for earlier rows, the rows, the status row.
    @ViewBuilder private var rows: some View {
        if stage.drawn.isEmpty {
            // In the column, at the rows' left edge, as they will be.
            emptyState.transcriptCell(leading: centring.leading)
        } else {
            // Always there, empty when there is nothing before, like the
            // status row.
            edgeRow(spins: loadEarlier != nil && stage.startsAtFirst)
        }
        ForEach(stage.drawn) { block in
            Group {
                switch block {
                case .message(let message): TranscriptRow(message: message)
                case .calls(let run, _): ToolCallsRow(run: run)
                }
            }
            .transcriptCell(leading: centring.leading)
            .threadRow(block.id, stage, centring)
        }
        Group {
            if stage.endsShort {
                // What the turn is doing stands under its last row, which
                // isn't here.
                edgeRow(spins: true)
            } else {
                StatusRow(busy: busy, status: status, activity: activity, error: error)
                    .transcriptCell(leading: centring.leading)
            }
        }
        .threadEnd(stage)
    }

    /// Stands for rows past the first or the last, on their way.
    private func edgeRow(spins: Bool) -> some View {
        ZStack {
            if spins { ProgressView().controlSize(.small) }
        }
        .frame(maxWidth: .infinity)
        .frame(height: TranscriptMetrics.edgeRowHeight)
    }

    /// What the app and the reader do, told to the stage.
    private func changes(_ content: some View) -> some View {
        content
            .onChange(of: ThreadRows(messages: messages, startsShort: loadEarlier != nil, endsShort: loadLater != nil)) { _, _ in
                stage.changed(messages, catchUp: catchUp, sending: sending)
            }
            .onChange(of: newBelow) { old, now in
                if stage.endsShort { stage.showPill(adding: now - old) }
            }
            // What the reader sends, they go down to, wherever they were.
            .onChange(of: sending) { _, now in
                if now { stage.goToEnd() }
            }
            .onChange(of: typing, initial: true) { _, now in stage.types(now) }
    }

    /// What opens over the thread: an attachment, a run of tool calls.
    private func presenting(_ content: some View) -> some View {
        content
        .environment(\.openedTranscriptImage, $openedImage)
        .environment(\.openedToolCalls, $openedCalls)
        #if canImport(QuickLook) && (canImport(AppKit) || canImport(UIKit))
        // A picture in the transcript's own viewer, whose bar has its own
        // backing and reads over any picture (the system's preview draws
        // its title and buttons straight over a light one). Anything else
        // in the system's preview: videos play, documents open, with its
        // own share. Its bytes are fetched first (a video's take a moment,
        // the tile spinning meanwhile), then handed over as a file.
        .quickLookPreview($previewFile)
        .onChange(of: openedImage) { _, reference in
            guard let reference, !Self.isPicture(reference) else { return }
            Task { @MainActor in
                let file = await TranscriptFiles.local(for: reference)
                guard openedImage == reference else { return }
                openedImage = nil
                previewFile = file
            }
        }
        .sheet(isPresented: Binding(get: { openedImage.map(Self.isPicture) == true },
                                    set: { if !$0 { openedImage = nil } })) {
            if let url = openedImage { ImageViewer(url: url) }
        }
        #else
        .sheet(isPresented: Binding(get: { openedImage != nil },
                                    set: { if !$0 { openedImage = nil } })) {
            if let url = openedImage { ImageViewer(url: url) }
        }
        #endif
        .sheet(isPresented: Binding(get: { openedCalls != nil },
                                    set: { if !$0 { openedCalls = nil } })) {
            if let run = openedCalls { ToolCallsSheet(run: run) }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(emptyTitle).font(.title3.bold())
            Text(emptyBody).foregroundColor(.secondary)
            if let emptyFootnote {
                Text(emptyFootnote).font(.caption).foregroundColor(.secondary)
            }
        }
        // The rows' own inset, so its words start where theirs will.
        .padding(.horizontal, TranscriptMetrics.edgeInset)
        .padding(.top, 10)
    }
}
