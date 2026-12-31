// The agent's transcript: user/assistant bubbles, tool activity rows, the
// streaming reply, and an empty state — the same rows in both Playgrounds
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
/// The status row is what the thread scrolls to: on opening, when a
/// message arrives, and with the keyboard.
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
    /// when the row standing for the earlier rows comes into view (and
    /// again while it stays in view after a page goes in), so the app
    /// ignores a call while a page is on its way. Held, not a closure, so
    /// the view compares equal across its parent's passes (AgentView keeps
    /// one; the public initialiser makes one each time, as before).
    let loadEarlier: ViewAction?
    /// Asks for the rows after the last held, and for the newest: nil while
    /// the rows held go to the thread's end.
    let loadLater: ViewAction?
    let goToEnd: ViewAction?
    /// Rows that came in past the end held, so far: for the pill.
    let newBelow: Int
    /// A message is being sent this moment: the composer gives up its
    /// lines as the message goes into the thread, and the list keeps its
    /// top still through both, then eases to its bottom — rather than
    /// dropping with the composer and coming back up.
    let sending: Bool
    /// How tall the composer below the thread is: when it grows or shrinks
    /// (lines typed, a draft sent), the thread keeps its bottom in view.
    let composerHeight: CGFloat
    /// The user is typing in the composer: the thread's new rows wait until
    /// they pause, as they do while the user scrolls.
    let typing: Bool
    /// Where the reader is, told once they stop (TranscriptViewport).
    let viewport: ViewportReport?
    /// The rows the app's latest change brought are history it caught up
    /// on (the app back from the background, a session taken up again),
    /// not a reply arriving: the thread goes to its end in one jump, kept
    /// there while the rows are laid out, rather than easing them in from
    /// below, which with many rows of estimated heights stopped short and
    /// jumped the rest of the way.
    let catchUp: Bool

    public init(messages: [TranscriptMessage], busy: Bool = false, status: [ActivityItem] = [], activity: String? = nil,
                error: String? = nil, emptyTitle: String = "What should we build?", emptyBody: String, emptyFootnote: String? = nil,
                loadEarlier: (() -> Void)? = nil, sending: Bool = false, composerHeight: CGFloat = 0, typing: Bool = false,
                catchUp: Bool = false) {
        self.init(messages: messages, busy: busy, status: status, activity: activity, error: error, emptyTitle: emptyTitle,
                  emptyBody: emptyBody, emptyFootnote: emptyFootnote, earlier: loadEarlier.map { ViewAction(run: $0) },
                  sending: sending, composerHeight: composerHeight, typing: typing, catchUp: catchUp)
    }

    /// With the call for earlier rows held by the caller, kept across its
    /// passes.
    init(messages: [TranscriptMessage], busy: Bool, status: [ActivityItem], activity: String?, error: String?,
         emptyTitle: String, emptyBody: String, emptyFootnote: String?, earlier loadEarlier: ViewAction?,
         later loadLater: ViewAction? = nil, goToEnd: ViewAction? = nil, newBelow: Int = 0, sending: Bool, composerHeight: CGFloat, typing: Bool = false,
         viewport: ViewportReport? = nil, catchUp: Bool = false) {
        self.viewport = viewport
        self.catchUp = catchUp
        self.sending = sending
        self.composerHeight = composerHeight
        self.typing = typing
        self.messages = messages
        self._shown = State(initialValue: messages)
        self._revealed = State(initialValue: !messages.isEmpty)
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
        self._endsShort = State(initialValue: loadLater != nil)
    }

    /// The picture and the run of tool calls open over the thread, if any.
    /// Kept here and lent to the rows through the environment: a row is
    /// rebuilt on every delta that arrives, and state inside one goes
    /// with it.
    /// The attachment a row asked to see whole: a picture, a video, a
    /// file. Set while its bytes are fetched (the tile shows that), then
    /// shown by the system's preview where there is one, else the viewer.
    @State private var openedImage: String?
    @State private var openedCalls: [TranscriptMessage]?
    #if canImport(QuickLook) && (canImport(AppKit) || canImport(UIKit))
    /// The attachment as a file, for the system's preview (Quick Look).
    @State private var previewFile: URL?
    #endif

    static let bottom = "status"
    /// The row standing for earlier rows: one height whether it spins or
    /// not, as little as a small spinner needs (it is there in every thread).
    static let earlierRowHeight: CGFloat = 24

    /// Rows are being put in at the end: the list keeps its top still.
    @State private var holdTop = false
    /// What the thread keeps for its choreography that nothing draws.
    @State private var stage = TranscriptChoreography()
    /// The rows' leading room, so their column is centred in the pane as the
    /// composer is (PaneCentring).
    @State private var centring = PaneCentring()

    /// The rows drawn: the app's, as of its last change.
    @State private var shown: [TranscriptMessage]
    /// Those rows stop short of the thread's end (`loadLater`), as of the
    /// same change: rows that wait for the reader and what follows them are
    /// taken together.
    @State private var endsShort: Bool
    /// The rows are drawn. Rows that come after the thread has opened (its
    /// first sync, with nothing cached) are laid out from the top and
    /// scrolled to their end a frame later, and the thread's top showed
    /// for that frame: they stay invisible until the list stands at its
    /// end. Rows the thread opens with are drawn at once, as before.
    @State private var revealed: Bool
    /// The empty state last shown ("Loading…"), kept on screen while the
    /// first rows are hidden, so opening is one change — from it to the
    /// thread at its end — rather than a blank between the two (the app
    /// changes the empty state's words in the same update the rows come).
    @State private var heldEmpty: (title: String, body: String)?

    /// The thread follows its end: rows that come in are scrolled to, and
    /// the end stays in view as the keyboard or the composer change. Not
    /// once the user has scrolled up to read: what they read stays where
    /// it is and a pill says how many rows came in below. Following again
    /// as soon as the end is in view, by their scroll or the pill's.
    @State private var following = true
    /// Rows that came in below while not following, for the pill (0: none).
    @State private var unseen = 0
    /// How far the rows are drawn above where the list has them, while the
    /// room below them grows (`rise`).
    @State private var lift: CGFloat = 0
    /// How long the pill stays after the last rows it counts came in
    /// (`EnvironmentValues.newRowsPillSeconds`).
    @Environment(\.newRowsPillSeconds) private var pillSeconds
    /// How near the end counts as at it: the status row, the last, in view.
    static let endSlack: CGFloat = 60


    /// Keeps the thread on its last row while the list lays out its first
    /// rows: every height change in the next moment scrolls again, and a
    /// last scroll when the moment is over. `why` is for the log.
    private func settle(_ toBottom: @escaping () -> Void, why: String) {
        stage.settling = true
        stage.settlingEnds?.cancel()
        // Each settle starts the moment again, so rows hidden until one
        // runs its course are drawn by their deadline instead, armed by
        // the first and left alone by the rest.
        if !revealed { armDeadline() }
        TranscriptLog.info("settle (\(why)): \(shown.count) rows, revealed \(revealed), settle \(stage.deadline.settles) "
                           + "since the first, deadline in \(stage.deadline.remaining(at: .now).map(RevealDeadline.milliseconds) ?? 0) ms")
        stage.settlingEnds = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            toBottom()
            // Drawn by now whatever the layout did.
            reveal(after: 0, why: "settled")
            try? await Task.sleep(nanoseconds: 900_000_000)
            guard !Task.isCancelled else { return }
            toBottom()
            stage.settling = false
            // Asked for now that the thread has stood still on its end.
            askEarlier()
        }
    }

    /// Draws the rows once the scroll to their end has landed: a frame or
    /// two after the list laid them out (`after` nanoseconds).
    private func reveal(after delay: UInt64 = 34_000_000, why: String) {
        guard !revealed, stage.revealEnds == nil else { return }
        stage.revealEnds = Task { @MainActor in
            if delay > 0 { try? await Task.sleep(nanoseconds: delay) }
            guard !Task.isCancelled else { return }
            revealNow(why: why)
        }
    }

    /// Arms the hidden rows' deadline at the first settle; a later one
    /// leaves it, or draws the rows at once if it has passed and its task
    /// has not run (settles coming faster than the main actor gets to it).
    private func armDeadline() {
        guard let wait = stage.deadline.settle(at: .now) else { return }
        if wait == .zero { return revealNow(why: "deadline, overdue") }
        guard stage.deadlineEnds == nil else { return }
        stage.deadlineEnds = Task { @MainActor in
            try? await Task.sleep(for: wait)
            guard !Task.isCancelled else { return }
            revealNow(why: "deadline")
        }
    }

    /// Draws the hidden rows if their deadline has passed and its task has
    /// not run. Asked by what comes often (a settle, the content's height,
    /// the app's rows), so whatever keeps the thread busy draws them too,
    /// even while the main actor's timers lag behind.
    private func revealIfOverdue() {
        if !revealed, stage.deadline.isDue(at: .now) { revealNow(why: "deadline, overdue") }
    }

    /// Draws the rows now, still: no fade over the empty state.
    private func revealNow(why: String) {
        stage.revealEnds?.cancel()
        stage.revealEnds = nil
        stage.deadlineEnds?.cancel()
        stage.deadlineEnds = nil
        guard !revealed else { return }
        let since = stage.deadline.armed.map { "\(RevealDeadline.milliseconds(ContinuousClock.now - $0)) ms after the first settle" }
        TranscriptLog.info("reveal (\(why)): \(shown.count) rows, \(since ?? "no settle"), \(stage.deadline.settles) settles")
        stage.deadline.revealed()
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { revealed = true }
    }

    /// Tells the log `line` under `key` at most every `logGap`, saying how
    /// many times it went untold since: what fires in a loop shows as one
    /// line with a count, not a flood.
    private func logOften(_ key: String, _ line: @autoclosure () -> String) {
        let now = ContinuousClock.now
        if let last = stage.logged[key], now - last.at < Self.logGap {
            stage.logged[key]?.untold += 1
            return
        }
        let untold = stage.logged[key]?.untold ?? 0
        stage.logged[key] = (now, 0)
        TranscriptLog.info("\(line()) (\(untold) untold since the last)")
    }

    static let logGap: Duration = .milliseconds(250)

    /// Keeps `row` at the top while the page going in above it is laid out.
    /// A row come on screen or gone from it: the viewport told once the
    /// reader stops.
    private func onScreen(_ block: String, _ shown: Bool) {
        if shown { stage.onScreen.insert(block) } else { stage.onScreen.remove(block) }
        tellViewport()
    }

    /// The first row on screen, by its block's id, among `rows`.
    private func topOnScreen(of rows: [TranscriptMessage]) -> TranscriptBlock? {
        TranscriptBlock.blocks(rows).first { stage.onScreen.contains($0.id) }
    }

    /// Tells where the reader is, a moment after the rows on screen last
    /// changed and once the reader is not busy with the thread: not while
    /// they scroll, and only when it changed.
    private func tellViewport() {
        guard viewport != nil else { return }
        stage.viewportEnds?.cancel()
        stage.viewportEnds = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled else { return }
            guard !userBusy else { return tellViewport() }
            let top = topOnScreen(of: shown).map { block -> String in
                switch block {
                case .message(let message): message.id
                case .calls(let run): run.first?.id ?? ""
                }
            }
            let bottom = TranscriptBlock.blocks(shown).last { stage.onScreen.contains($0.id) }.map { block -> String in
                switch block {
                case .message(let message): message.id
                case .calls(let run): run.last?.id ?? ""
                }
            }
            let now = TranscriptViewport(topID: top, bottomID: bottom, followingEnd: following)
            guard now != stage.toldViewport else { return }
            stage.toldViewport = now
            viewport?(now)
        }
    }

    /// Asks for the rows after the last held while the row that stands for
    /// them is in view, a page at a time, as `askEarlier` does.
    private func askLater() {
        guard stage.laterInView, endsShort, !stage.goingToEnd, !stage.settling, let loadLater else { return }
        let now = ContinuousClock.now
        let since = stage.laterAsked.map { now - $0 } ?? .seconds(60)
        guard since >= Self.earlierBreath else {
            stage.laterLater?.cancel()
            stage.laterLater = Task { @MainActor in
                try? await Task.sleep(for: max(Self.earlierBreath - since, .milliseconds(150)))
                guard !Task.isCancelled else { return }
                askLater()
            }
            return
        }
        stage.laterAsked = now
        loadLater.run()
    }

    /// The thread's end, which isn't held: the app is asked for the newest
    /// rows, and the thread follows them once they are in.
    private func goToNewest() {
        guard let goToEnd else { return }
        following = true
        stage.goingToEnd = true
        stage.goingEnds?.cancel()
        stage.goingEnds = Task { @MainActor in
            // Never came: read on from where it is.
            try? await Task.sleep(for: Self.newestWait)
            guard !Task.isCancelled else { return }
            stage.goingToEnd = false
            if endsShort { following = false }
            askLater()
        }
        goToEnd.run()
    }

    /// The longest the newest rows are waited for.
    static let newestWait: Duration = .seconds(10)

    /// Whether the rows held stop short of the end, as of the rows shown now;
    /// `grown`: with rows just put in after the last, so that what was in
    /// view at the end isn't the end any more.
    private func takeEnd(grown: Bool) {
        let short = stage.hasLater
        guard short != endsShort else { return }
        endsShort = short
        if short {
            if following, !stage.goingToEnd { following = false }
        } else {
            stage.goingToEnd = false
            stage.goingEnds?.cancel()
            // The end was in view already, and nothing scrolls to say so.
            if stage.atEnd, !grown, !following { following = true }
        }
    }

    private func keep(_ row: String, among new: [TranscriptMessage]) {
        // On screen alone: a list may have measured rows off it too.
        let rows = TranscriptBlock.blocks(new).filter { stage.onScreen.contains($0.id) }
            .compactMap { block in stage.frames[block.id].map { (id: block.id, frame: $0) } }
        (stage.keptAtTop, stage.keptAnchor) = Self.still(rows, in: centring.pane, exactly: Self.scrollsExactly) ?? (row, .top)
        // Until the list has laid the rows out, not for a moment from now: a
        // busy list may take longer than that.
        stage.keptLanded = false
        stage.keptOverruled = stage.userScrolling
        endKeeping(after: 3_000_000_000)
    }

    /// Lets go of the row kept in place, `delay` nanoseconds from now. Off
    /// the screen by then, with nobody having scrolled or gone to the end:
    /// the list lost the scroll that kept it (seen once: the reader was left
    /// hundreds of rows further down), and goes back to it.
    private func endKeeping(after delay: UInt64) {
        stage.keptEnds?.cancel()
        stage.keptEnds = Task { @MainActor in
            try? await Task.sleep(nanoseconds: delay)
            guard !Task.isCancelled, let kept = stage.keptAtTop else { return }
            if !stage.keptOverruled, !following, !stage.goingToEnd, !stage.onScreen.contains(kept) {
                TranscriptLog.info("keep: \(kept) had left the screen")
                stage.scrollStill?(kept, stage.keptAnchor)
            }
            stage.keptAtTop = nil
        }
    }

    /// The row on screen, and the scroll to it, that leave what is read where
    /// it is. `exactly`: the first row, at the point of it, as a share of its
    /// height, that is as far down the list as that share of the list's. Else
    /// (or for a row about as tall as the list, which has no such point) the
    /// row whose top is nearest the list's top, or its end the list's end.
    static func still(_ rows: [(id: String, frame: CGRect)], in pane: CGRect, exactly: Bool) -> (String, UnitPoint)? {
        let rows = rows.filter { $0.frame.maxY > pane.minY && $0.frame.minY < pane.maxY }
        guard let first = rows.first, pane.height > 0 else { return nil }
        if exactly, abs(pane.height - first.frame.height) > 40 {
            return (first.id, UnitPoint(x: 0.5, y: (first.frame.minY - pane.minY) / (pane.height - first.frame.height)))
        }
        let edges = rows.flatMap { row in
            [(row.id, UnitPoint.top, abs(row.frame.minY - pane.minY)), (row.id, UnitPoint.bottom, abs(row.frame.maxY - pane.maxY))]
        }
        return edges.min { $0.2 < $1.2 }.map { ($0.0, $0.1) }
    }

    /// Whether a list scrolls a row to any point it's asked: a Mac's does; an
    /// iPhone's takes one that isn't an edge for the middle.
    #if os(macOS)
    static let scrollsExactly = true
    #else
    static let scrollsExactly = false
    #endif

    /// Asks for the rows before the first shown while the row that stands
    /// for them is in view — not while the thread is settling on its last
    /// row, when the list may lay its top out on the way down. Asked again
    /// when the settling ends, and when a page has gone in and the row is
    /// still in view (a short page).
    private func askEarlier() {
        guard stage.earlierInView, !stage.settling, let loadEarlier else { return }
        // A page still going in, or one asked for a moment ago: asked again
        // once it has settled, if the row is still in view then.
        let now = ContinuousClock.now
        let since = stage.earlierAsked.map { now - $0 } ?? .seconds(60)
        if stage.keptAtTop != nil || since < Self.earlierBreath {
            stage.earlierLater?.cancel()
            let wait = max(Self.earlierBreath - since, .milliseconds(150))
            stage.earlierLater = Task { @MainActor in
                try? await Task.sleep(for: wait)
                guard !Task.isCancelled else { return }
                askEarlier()
            }
            return
        }
        stage.earlierAsked = now
        loadEarlier.run()
    }

    /// The least time between two pages of earlier rows.
    static let earlierBreath: Duration = .milliseconds(600)

    /// Whether `new` is `old` with rows put in before its first, and maybe
    /// some let go of at its end.
    static func prepends(_ new: [TranscriptMessage], to old: [TranscriptMessage]) -> Bool {
        guard let first = old.first, let last = new.last, new.first?.id != first.id else { return false }
        return new.contains { $0.id == first.id } && old.contains { $0.id == last.id }
    }

    /// The first of `old`'s rows that is still a row of its own in `new`:
    /// a run of tool calls at the top of `old` may have joined one at the
    /// end of the rows put in before it.
    static func firstKept(of old: [TranscriptMessage], in new: [TranscriptMessage]) -> String? {
        let rows = Set(TranscriptBlock.blocks(new).map(\.id))
        return TranscriptBlock.blocks(Array(old.prefix(8))).map(\.id).first { rows.contains($0) }
    }

    /// Whether `new` is `old` with rows taken away from its start, and maybe
    /// from its end.
    static func trims(_ new: [TranscriptMessage], from old: [TranscriptMessage]) -> Bool {
        guard let first = new.first, let last = new.last, old.first?.id != first.id else { return false }
        return old.contains { $0.id == first.id } && old.contains { $0.id == last.id }
    }

    /// Whether `new` is `old` with rows added after its last.
    static func appends(_ new: [TranscriptMessage], to old: [TranscriptMessage]) -> Bool {
        guard let last = old.last, new.last?.id != last.id else { return false }
        return new.contains { $0.id == last.id }
    }

    /// Whether `new` is `old` with its last rows changed in place: more
    /// words, or the calls an agent makes after them, which join the
    /// message already there (and are drawn as a row of their own). The
    /// end goes down as far as with a new message, whose id would say so.
    static func grows(_ new: [TranscriptMessage], from old: [TranscriptMessage]) -> Bool {
        guard let last = new.last, let was = old.last, last.id == was.id else { return false }
        return last != was || (new.count == old.count && new != old)
    }

    /// Whether an attachment is a picture, by its name: one the
    /// transcript's own viewer shows, rather than the system's preview.
    static func isPicture(_ reference: String) -> Bool {
        guard let dot = reference.lastIndex(of: "."), !reference[dot...].contains("/") else { return false }
        return ["png", "jpg", "jpeg", "gif", "heic", "heif", "webp", "tif", "tiff", "bmp"]
            .contains(reference[reference.index(after: dot)...].lowercased())
    }

    /// How many rows, as the thread draws them (a run of tool calls is
    /// one), `new` has after the last of `old`'s: what the pill counts.
    /// Earlier rows put in above are not new, and rows that replace all
    /// the old are not counted.
    static func newRows(in new: [TranscriptMessage], after old: [TranscriptMessage]) -> Int {
        let had = Set(TranscriptBlock.blocks(old).map(\.id))
        let blocks = TranscriptBlock.blocks(new)
        guard let last = blocks.lastIndex(where: { had.contains($0.id) }) else { return 0 }
        return blocks.count - last - 1
    }

    /// Where the list stands against its end, for following it: its offset,
    /// and whether the end is in view.
    struct EndState: Equatable {
        var offset: CGFloat
        var atEnd: Bool
    }

    /// Rows came in below while the thread is read further up: counted on
    /// the pill, which goes a while after the last of them.
    private func showPill(adding count: Int) {
        guard count > 0 else { return }
        withAnimation(.smooth(duration: 0.25)) { unseen += count }
        stage.pillEnds?.cancel()
        stage.pillEnds = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(max(0, pillSeconds) * 1_000_000_000))
            guard !Task.isCancelled else { return }
            hidePill()
        }
    }

    private func hidePill() {
        stage.pillEnds?.cancel()
        stage.pillEnds = nil
        guard unseen > 0 else { return }
        withAnimation(.smooth(duration: 0.25)) { unseen = 0 }
    }

    public var body: some View {
        // In steps, each a small expression: one long chain of modifiers
        // was more than some SwiftUIs' type checker would take in time.
        ScrollViewReader { proxy in
            let toBottom = {
                land(proxy)
                proxy.scrollTo(Self.bottom, anchor: .bottom)
            }
            presenting(room(arrivals(opening(following(framed(rows), toBottom: toBottom), proxy: proxy, toBottom: toBottom),
                                     toBottom: toBottom), toBottom: toBottom))
        }
    }

    /// The thread's rows: the one for earlier rows, the rows, the status row.
    private var rows: some View {
        List {
            Group {
                if !shown.isEmpty {
                    // The rows before these: coming into view asks for
                    // them, and the row spins until they are in. Always
                    // there, empty when there is nothing before, like
                    // the status row: put in when the app learns there
                    // are earlier rows (its first answer after a
                    // launch, often the one to a send), it moved every
                    // row under it down.
                    ZStack {
                        if loadEarlier != nil { ProgressView().controlSize(.small) }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: Self.earlierRowHeight)
                    .onAppear {
                        stage.earlierInView = true
                        askEarlier()
                    }
                    .onDisappear { stage.earlierInView = false }
                }
                // In the column, at the rows' left edge, as they will be.
                if shown.isEmpty { measured(emptyState.transcriptCell(leading: centring.leading)) }
                ForEach(TranscriptBlock.blocks(shown)) { block in
                    measured(Group {
                        switch block {
                        case .message(let message): TranscriptRow(message: message).transcriptCell(leading: centring.leading)
                        case .calls(let run): ToolCallsRow(run: run).transcriptCell(leading: centring.leading)
                        }
                    })
                    // Where the reader is (the viewport, and the row kept in
                    // place when rows above it go).
                    .onAppear { onScreen(block.id, true) }
                    .onDisappear {
                        onScreen(block.id, false)
                        stage.frames[block.id] = nil
                    }
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { stage.frames[block.id] = $0 }
                }
                Group {
                    if endsShort {
                        // The rows after these: in view, it asks for them.
                        // What the turn is doing stands under its last row,
                        // which isn't here.
                        ProgressView().controlSize(.small)
                            .frame(maxWidth: .infinity)
                            .frame(height: Self.earlierRowHeight)
                            .onAppear {
                                stage.laterInView = true
                                askLater()
                            }
                            .onDisappear { stage.laterInView = false }
                    } else {
                        measured(StatusRow(busy: busy, status: status, activity: activity, error: error)
                            .transcriptCell(leading: centring.leading))
                    }
                }
                .id(Self.bottom)
            }
            // The rows, not the list: a list drawn raised lost its insets
            // under the bars (`rise`).
            .drawnRaised(by: lift)
            .listRowSeparator(.hidden)
            .plainListRow()
        }
        .listStyle(.plain)
        // The pane's frame, against a row's (`measured`).
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { centring.pane = $0 }
    }

    /// A row's frame as the list lays it out, against the list's own
    /// (PaneCentring). Every row reports, so any row on screen keeps it
    /// current.
    private func measured(_ row: some View) -> some View {
        row.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { centring.row = $0 }
    }

    /// Drawn once its first rows have landed, over the held empty state.
    private func framed(_ list: some View) -> some View {
        list
        // Invisible while rows laid out from the top are on their way
        // to their end; the empty state is always drawn, and stays
        // over the hidden rows until they are shown.
        .opacity(shown.isEmpty || revealed ? 1 : 0)
        .overlay(alignment: .top) { heldEmptyList }
        .onChange(of: emptyWords, initial: true) { _, _ in
            // Only while the thread is empty: the words that change with
            // the rows' coming are not the ones that were on screen.
            if messages.isEmpty, heldEmpty?.title != emptyTitle || heldEmpty?.body != emptyBody {
                heldEmpty = (emptyTitle, emptyBody)
            }
        }
        // A plain list's own edge is a hard band under the bar.
        .softTopEdge()
        .noMinimumRowHeight()
    }

    /// Following the end, and the pill while it is not followed.
    private func following(_ content: some View, toBottom: @escaping () -> Void) -> some View {
        content
        // The bottom stays put as the list or its rows change size —
        // while following the end; read further up, what is read does.
        .bottomAnchoredOnResize(following && !(holdTop || sending))
        // Following the end, or not: the user going up stops it; the
        // end coming into view, however it does, starts it again.
        .onScrollGeometryChange(for: EndState.self) { geometry in
            let seen = geometry.contentOffset.y + geometry.containerSize.height - geometry.contentInsets.bottom
            return EndState(offset: geometry.contentOffset.y, atEnd: geometry.contentSize.height - seen <= Self.endSlack)
        } action: { old, new in
            stage.atEnd = new.atEnd
            if new.atEnd, !endsShort {
                if !following { following = true }
                hidePill()
            } else if following, !stage.goingToEnd, stage.userScrolling ? new.offset < old.offset : (new.offset < old.offset - 1 && !stage.settling && !holdTop) {
                // Gone up — by the user, not by the list laying out what
                // the thread is settling on or bringing in (rows measured,
                // or taken off the top as a catch-up replaces them). The
                // user's own scroll counts whatever the thread was doing,
                // and however slowly: a slow drag on a 120 Hz screen moves
                // the list less than a point a frame, and the thread kept
                // following, then took the user back down when they let go.
                following = false
            }
        }
        .overlay(alignment: .bottom) {
            if unseen > 0 {
                NewRowsPill(count: unseen) {
                    if endsShort { goToNewest() } else { withAnimation(.smooth(duration: 0.35)) { toBottom() } }
                    hidePill()
                }
                .padding(.bottom, 10)
                .transition(.opacity)
            }
        }
    }

    /// Opening, a send, and the list measuring its rows.
    private func opening(_ content: some View, proxy: ScrollViewProxy, toBottom: @escaping () -> Void) -> some View {
        content
        .onChange(of: sending) { _, now in
            guard now else { return }
            // What waited for the user goes in with what they send.
            if let rows = stage.waiting {
                stage.quietEnds?.cancel()
                stage.waiting = nil
                took(rows, catchUp: stage.takeWaitingCatchUp(), toBottom: toBottom)
            }
            // What the user sends, they go down to, wherever they were.
            if endsShort {
                hidePill()
                return goToNewest()
            }
            if !following { following = true }
            hidePill()
            // Whether or not a row goes in (a message that waits for
            // the turn to end does not): the room the composer gave up
            // is taken in one eased motion.
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 60_000_000)
                withAnimation(.smooth(duration: 0.3)) { toBottom() }
            }
        }
        .onAppear {
            TranscriptLog.info("appear: \(shown.count) rows, revealed \(revealed)")
            stage.hasLater = loadLater != nil
            toBottom()
            if !shown.isEmpty { settle(toBottom, why: "onAppear") }
        }
        .onDisappear { TranscriptLog.info("disappear: \(shown.count) rows, revealed \(revealed)") }
        .onContentHeightChange {
            revealIfOverdue()
            if stage.settling {
                logOften("height", "content height changed while settling: \(shown.count) rows, revealed \(revealed)")
                toBottom()
                // The first rows are laid out: drawn once the scroll
                // to their end has landed.
                if !shown.isEmpty { reveal(why: "laid out") }
            } else if let keptAtTop = stage.keptAtTop {
                // As the list lays out the page: before the frame that
                // would show the page's top.
                stage.scrollStill?(keptAtTop, stage.keptAnchor)
                // A moment more, for the rows it measures on the way.
                if !stage.keptLanded {
                    stage.keptLanded = true
                    endKeeping(after: 400_000_000)
                }
            }
        }
        .onAppear {
            stage.scrollStill = { row, anchor in
                var still = Transaction()
                still.disablesAnimations = true
                withTransaction(still) { proxy.scrollTo(row, anchor: anchor) }
            }
        }
        // Earlier rows learned of while their row is already in view.
        .onChange(of: loadEarlier != nil) { _, _ in askEarlier() }
        .onChange(of: shown.first?.id) { _, _ in askEarlier() }
        .onChange(of: shown.last?.id) { _, _ in askLater() }
    }

        // The rows drawn are this view's copy of the app's, changed as
        // the app's change. Rows arriving at the end are put in below
        // what is seen — the list holding its top still for that one
        // change, rather than its bottom — and the thread then scrolls
        // up to them, so every row comes in from the bottom. (The
        // list's own insert animation fades a row in where it will sit
        // and slides the rows under it down.) Anything else (the rows
        // replaced whole, earlier ones loaded) is not animated.
    private func arrivals(_ content: some View, toBottom: @escaping () -> Void) -> some View {
        content
        // Before the rows, which may be taken with it.
        .onChange(of: loadLater != nil) { _, now in
            stage.hasLater = now
            // With rows of its own on their way in, or waiting: with them.
            if messages == shown { takeEnd(grown: false) }
        }
        .onChange(of: newBelow) { old, now in
            if endsShort, now > old { showPill(adding: now - old) }
        }
        .onChange(of: messages) { _, new in
            stage.hasLater = loadLater != nil
            logOften("messages", "messages changed: \(new.count) rows, last \(new.last?.id ?? "none"), moved "
                     + "\(new.last?.id != shown.last?.id), following \(following), settling \(stage.settling), "
                     + "revealed \(revealed), user busy \(userBusy) (\(busyParts))")
            revealIfOverdue()
            // While the user scrolls, types or the keyboard moves, the rows
            // wait (the latest of them) and go in all at once a moment after
            // they stop: the thread never moves under the user. Not with a
            // send: what the user sends goes in at once, before the agent's
            // reply has begun — the draft that just emptied, or the
            // composer giving up its lines, is no reason to hold it.
            if Self.waits(busy: userBusy, sending: sending, shown: shown, revealed: revealed) {
                stage.waiting = new
                // History caught up on stays history while it waits.
                if catchUp { stage.waitingCatchUp = true }
                takeWhenQuiet(toBottom)
            } else {
                stage.quietEnds?.cancel()
                stage.waiting = nil
                took(new, catchUp: stage.takeWaitingCatchUp() || catchUp, toBottom: toBottom)
            }
        }
        .onChange(of: typing, initial: true) { _, now in
            stage.typing = now
            logOften("typing", "typing \(now)")
            if !now { takeWhenQuiet(toBottom) }
        }
        .onChange(of: following) { _, now in
            logOften("following", "following \(now): settling \(stage.settling), held top \(holdTop)")
            tellViewport()
        }
        .onScrollPhaseChange { _, phase in
            logOften("phase", "scroll phase \(phase): \(shown.count) rows, revealed \(revealed)")
            // The user's: a finger or a trackpad on the list, or its
            // coasting after; the thread's own scrolls animate.
            let user = phase == .tracking || phase == .interacting || phase == .decelerating
            guard user != stage.userScrolling else { return }
            stage.userScrolling = user
            if user { stage.keptOverruled = true }
            if user { yieldToUser() } else { takeWhenQuiet(toBottom) }
        }
    }

    /// The user is busy with the thread: scrolling it, typing, or the
    /// keyboard on its way (its room changed a moment ago).
    private var userBusy: Bool {
        stage.userScrolling || stage.typing || stage.roomMoved.map { ContinuousClock.now - $0 < .milliseconds(400) } ?? false
    }

    /// What makes the user busy, for the log.
    private var busyParts: String {
        let room = stage.roomMoved.map { "\(RevealDeadline.milliseconds(ContinuousClock.now - $0)) ms ago" } ?? "never"
        return "scrolling \(stage.userScrolling), typing \(stage.typing), room moved \(room)"
    }

    /// Whether the app's rows wait for the user to leave the thread alone
    /// (`busy`), rather than going in now. Never with a send, and never
    /// while the thread shows no rows of its own (its first, or none, or
    /// still hidden under the empty state): what they can't see can't move
    /// under them. The first rows waited while the user was busy, which
    /// they were from the moment a thread opened (Visor on a slow
    /// simulator): nothing settled, so nothing armed the reveal's deadline,
    /// and the rows stayed hidden for good.
    static func waits(busy: Bool, sending: Bool, shown: [TranscriptMessage], revealed: Bool) -> Bool {
        busy && !sending && revealed && !shown.isEmpty
    }

    /// How long the user leaves the thread alone before what waited goes in.
    static let quiet: UInt64 = 600_000_000

    /// The user takes the thread: what it was doing on its own (scrolling
    /// to rows that came in, settling on its end) stops where it is.
    private func yieldToUser() {
        stage.arrivalEnds?.cancel()
        stage.arrivalWaits = nil
        if holdTop { holdTop = false }
        if stage.settling {
            stage.settlingEnds?.cancel()
            stage.settling = false
            reveal(after: 0, why: "user scrolled")
        }
    }

    /// Takes the rows that waited, once the user has left the thread alone
    /// for a moment: asked again as each thing they were doing ends.
    private func takeWhenQuiet(_ toBottom: @escaping () -> Void) {
        guard stage.waiting != nil else { return }
        stage.quietEnds?.cancel()
        stage.quietEnds = Task { @MainActor in
            try? await Task.sleep(nanoseconds: Self.quiet)
            guard !Task.isCancelled, !userBusy, let rows = stage.waiting else { return }
            stage.waiting = nil
            took(rows, catchUp: stage.takeWaitingCatchUp(), toBottom: toBottom)
        }
    }

    /// How the thread takes the app's new rows (`took`), and whether it
    /// scrolls for them.
    enum Arrival: Equatable {
        /// Read further up: the rows go in below what is read, counted on
        /// the pill. No scroll.
        case below
        /// A reply, or more of one: the rows go in under what is seen, and
        /// the thread eases down to them. One animated scroll.
        case eased
        /// The end moved by more than an arrival (the first rows, history
        /// caught up on): one jump to the end, kept there while the rows
        /// are laid out.
        case jump
        /// The end did not move (earlier rows put in, rows let go of
        /// above): no scroll.
        case still
    }

    /// How rows `new` go in after `shown`: with the thread following its
    /// end or not, settling on it (just opened) or not, and the rows
    /// history caught up on (`catchUp`) or not.
    static func arrival(of new: [TranscriptMessage], after shown: [TranscriptMessage], following: Bool, settling: Bool,
                        catchUp: Bool) -> Arrival {
        // Not the first rows: there was nothing to read further up, and
        // only the settling draws them (its deadline included).
        if !following, !settling, !shown.isEmpty { return .below }
        // Rows after the last while the thread is still settling after it
        // opened are history catching up (the whole transcript arriving
        // after the cached rows), and so are rows the app says it caught
        // up on: not a reply, they go in with the thread kept at its
        // bottom, not brought in from below.
        let grown = grows(new, from: shown)
        if appends(new, to: shown) || grown, !settling, !catchUp { return .eased }
        // Grown while settling: the settling keeps to the end by itself.
        return new.last?.id != shown.last?.id || (grown && catchUp && !settling) ? .jump : .still
    }

    /// How long the list takes to have rows put in, before the scroll to them.
    static let arrivalLands: Duration = .milliseconds(60)
    /// The longest a scroll waits for changes that keep coming.
    static let arrivalWait: Duration = .milliseconds(120)

    private func took(_ new: [TranscriptMessage], catchUp: Bool, toBottom: @escaping () -> Void) {
        // Rows of a thread that stopped short of its end, or still does, are
        // read on from: none is new, and nothing scrolls to them.
        let readOn = (endsShort || stage.hasLater) && !stage.goingToEnd
        let arrival = Self.arrival(of: new, after: shown, following: following && !readOn, settling: stage.settling, catchUp: catchUp)
        let last = shown.last?.id
        defer { takeEnd(grown: shown.last?.id != last) }
        if arrival == .below {
            // Read further up: the rows go in below, what is read
            // stays still (the list holds its top), and the pill
            // counts them.
            let added = readOn ? 0 : Self.newRows(in: new, after: shown)
            if stage.earlierInView, Self.prepends(new, to: shown), let kept = Self.firstKept(of: shown, in: new) {
                keep(kept, among: new)
            }
            // Rows let go of above what is read (the app keeps only so
            // many): what is read stays where it is.
            if Self.trims(new, from: shown), let top = topOnScreen(of: new) {
                keep(top.id, among: new)
            }
            shown = new
            showPill(adding: added)
        } else if arrival == .eased {
            holdTop = true
            shown = new
            // The scroll once the list has the rows and the box its
            // new height (the words sent leave it in the same
            // change): a scroll made before either has landed
            // measures against the old and goes nowhere.
            stage.arrivalEnds?.cancel()
            // Changes that keep coming (words as they are written) each
            // put the scroll off, but never past `arrivalWait` from the
            // first it is for: the end would run away until they stopped.
            let now = ContinuousClock.now
            let since = stage.arrivalWaits ?? now
            stage.arrivalWaits = since
            let wait = min(Self.arrivalLands, Self.arrivalWait - (now - since))
            stage.arrivalEnds = Task { @MainActor in
                if wait > .zero { try? await Task.sleep(for: wait) }
                guard !Task.isCancelled else { return }
                stage.arrivalWaits = nil
                withAnimation(.smooth(duration: 0.3)) { toBottom() }
                try? await Task.sleep(nanoseconds: 350_000_000)
                guard !Task.isCancelled else { return }
                holdTop = false
                // Rows measured taller than the list guessed while the top
                // was held: the end went further down than the scroll did.
                if following { toBottom() }
            }
        } else {
            let first = shown.isEmpty
            let moved = arrival == .jump
            // History caught up on while a reply's rows were easing in:
            // the jump takes over, with the bottom held from now.
            if moved, catchUp {
                stage.arrivalEnds?.cancel()
                stage.arrivalWaits = nil
                if holdTop { holdTop = false }
            }
            // A page of earlier rows put in above while the top is
            // in view: the row that was first stays where it was,
            // rather than the list showing the page's own first.
            if stage.earlierInView, Self.prepends(new, to: shown), let kept = Self.firstKept(of: shown, in: new) {
                keep(kept, among: new)
            }
            // Rows let go of above, following the end: the list's offset goes
            // back by their height, which isn't the reader going up.
            let trimmed = following && !moved && Self.trims(new, from: shown)
            shown = new
            if trimmed { settle(toBottom, why: "rows let go of above") }
            // Once the layout pass that takes the rows has been
            // applied.
            if moved {
                Task { @MainActor in
                    // Where the main actor is not a queue of its
                    // own, one more turn lets the layout land.
                    #if !canImport(Dispatch)
                    await Task.yield()
                    #endif
                    toBottom()
                }
            }
            // The first rows of a thread opened before they had
            // come — or the end moved by more than an arrival (a thread
            // taken up again, caught up with what came while it was let
            // go of): the list's scroll measures rows it has only
            // estimated and stops short, so it goes again as they are
            // laid out.
            if !new.isEmpty, first || (moved && following) { settle(toBottom, why: first ? "first rows" : "moved while following") }
        }
    }

    /// The room the thread has changed.
    private func room(_ content: some View, toBottom: @escaping () -> Void) -> some View {
        content
        // The room the thread has changed — the keyboard coming or
        // going, the composer growing: the thread eases to the bottom
        // over about the time the keyboard takes, rather than jumping
        // there while the keyboard is still on its way.
        // While rows arrive, their own scroll takes the thread to the
        // bottom: a second scroll in the middle of it (the composer
        // shrinking as the words sent leave it) fought it. Only while
        // following: read further up, the thread stays where it is.
        // The keyboard dragged away with the list (dismissed interactively)
        // is the user's scroll: the thread is not taken to the bottom then.
        .onVisibleHeightChange { takenBelow in
            stage.roomMoved = .now
            logOften("room", "room changed: \(shown.count) rows, revealed \(revealed), following \(following)")
            if following && !holdTop && !sending && !stage.userScrolling {
                if takenBelow > 0 && drawsRaised {
                    rise(by: takenBelow, toBottom: toBottom)
                } else if roomChangesAtOnce {
                    toBottom()
                } else {
                    withAnimation(.smooth(duration: 0.35)) { toBottom() }
                }
            }
            takeWhenQuiet(toBottom)
        }
        // On a Mac the composer bar's growth may reach the list as an
        // inset its scroll geometry does not report, so the change
        // above never fired and the last rows went under the box: the
        // composer's own height is watched instead, and the thread
        // scrolled once the new inset has landed — at once, as the box
        // pushes it, not eased.
        .onComposerHeightChange(composerHeight) {
            guard following && !holdTop && !sending && !stage.userScrolling else { return }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 30_000_000)
                toBottom()
            }
        }
    }

    /// The keyboard coming up (or the composer growing) takes room from
    /// below the rows all at once, while the keyboard itself takes about a
    /// quarter of a second to get there. The list's own animated scroll
    /// has a curve of its own whatever animation it is asked for, and it
    /// fell behind the keyboard by as much as half its height: the rows
    /// are drawn raised instead, with the keyboard's spring, and the list
    /// scrolled to its end, still, once they are there.
    private func rise(by height: CGFloat, toBottom: @escaping () -> Void) {
        withAnimation(Self.keyboardSpring) { lift += height }
        stage.liftEnds?.cancel()
        stage.liftEnds = Task { @MainActor in
            try? await Task.sleep(nanoseconds: Self.keyboardSettles)
            guard !Task.isCancelled else { return }
            if following && !stage.userScrolling {
                toBottom()
            } else {
                stage.liftEnds = nil
                var still = Transaction()
                still.disablesAnimations = true
                withTransaction(still) { lift = 0 }
            }
        }
    }

    /// Ends a rise: the rows drawn where the list has them, and the list
    /// at its end, still — one change, so nothing moves on screen. Before
    /// every scroll to the end, so one asked for while the rows are drawn
    /// raised (rows coming in as the keyboard comes up) does not take
    /// them higher still.
    private func land(_ proxy: ScrollViewProxy) {
        stage.liftEnds?.cancel()
        stage.liftEnds = nil
        guard lift != 0 else { return }
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            lift = 0
            proxy.scrollTo(Self.bottom, anchor: .bottom)
        }
    }

    /// A keyboard's own rise, as near as a spring has it, for rows that
    /// start a frame after the keyboard: on the iOS 27 simulator, the
    /// keyboard is nine tenths of the way up in about 200 ms.
    static let keyboardSpring = Animation.smooth(duration: 0.2)
    /// Long enough for `keyboardSpring` to be still.
    static let keyboardSettles: UInt64 = 450_000_000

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

    private var emptyState: some View { emptyState(title: emptyTitle, body: emptyBody) }

    private var emptyWords: String { emptyTitle + "\n" + emptyBody }

    /// Over the hidden first rows: the same list with the same row as the
    /// empty state just shown, so it lines up exactly.
    @ViewBuilder private var heldEmptyList: some View {
        if !shown.isEmpty, !revealed, let heldEmpty {
            List {
                emptyState(title: heldEmpty.title, body: heldEmpty.body)
                    .transcriptCell(leading: centring.leading)
                    .listRowSeparator(.hidden)
                    .plainListRow()
            }
            .listStyle(.plain)
            .noMinimumRowHeight()
            .scrollDisabled(true)
            .allowsHitTesting(false)
        }
    }

    private func emptyState(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.title3.bold())
            Text(body).foregroundColor(.secondary)
            if let emptyFootnote {
                Text(emptyFootnote).font(.caption).foregroundColor(.secondary)
            }
        }
        // The rows' own inset, so its words start where theirs will.
        .padding(.horizontal, TranscriptMetrics.edgeInset)
        .padding(.top, 10)
    }
}
