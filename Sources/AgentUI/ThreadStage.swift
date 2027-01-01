import Observation
import SwiftUI

/// The thread as its view draws it: the app's rows come in here, their
/// layouts come back, and what `ThreadScroll` and `ThreadWindow` make of them
/// goes out to the scroll view (`go`). The rest is what moves on screen
/// though the thread already stands where it belongs (`raised`, `settled`),
/// and the pill.
@MainActor
@Observable
final class ThreadStage {
    /// The rows laid out.
    private(set) var drawn: [TranscriptBlock] = []
    /// They start at the thread's first row, and stop short of its end, as
    /// far as the app holds either.
    private(set) var startsAtFirst = true
    private(set) var endsShort = false
    private(set) var following = true
    /// Rows that came in below while the thread is read further up, for the
    /// pill (0: none).
    private(set) var unseen = 0
    /// The thread is always laid out where it belongs, at once. What was on
    /// screen and goes up or down with that is drawn where it was, and eases
    /// over: `raised` is the sum of all it has gone, `settled` the same sum,
    /// animated, so one change on top of another goes on from where the rows
    /// are, and the two are equal at rest.
    private(set) var raised: CGFloat = 0
    private(set) var settled: CGFloat = 0

    /// Puts the thread at an offset, set by the view; nil is its end, to
    /// which the scroll view then keeps by itself until the reader moves it.
    /// `eased` only where the host's list does the easing (HostedThreadList);
    /// `keepsGoing` while it coasts.
    @ObservationIgnored var go: ((_ offset: CGFloat?, _ eased: Bool, _ keepsGoing: Bool) -> Void)?
    /// Brings a row to the top, where the host's list holds the thread: it
    /// keeps what is read in place as rows go in above, but for a list at its
    /// very top, which stays there and shows the page's own first row.
    @ObservationIgnored var bringToTop: ((_ id: String) -> Void)?
    /// That row, until the page is laid out.
    @ObservationIgnored private var toTop: String?
    @ObservationIgnored var loadEarlier: ViewAction?
    @ObservationIgnored var loadLater: ViewAction?
    @ObservationIgnored var goToNewest: ViewAction?
    @ObservationIgnored var viewport: ViewportReport?
    @ObservationIgnored var pillSeconds: Double = 4

    @ObservationIgnored private var scroll = ThreadScroll()
    @ObservationIgnored private var window = ThreadWindow(isWhole: !ThreadHost.isExact)
    @ObservationIgnored private var rows = TranscriptRows()
    @ObservationIgnored private var messages: [TranscriptMessage] = []
    @ObservationIgnored private var opened = false
    /// The rows' places in the content, by their ids, that of the row under
    /// them, and the content's height; the scroll view's own account of where it is.
    @ObservationIgnored private var places: [String: (top: CGFloat, bottom: CGFloat)] = [:]
    @ObservationIgnored private var foot: (top: CGFloat, bottom: CGFloat) = (0, 0)
    @ObservationIgnored private var height: CGFloat = 0
    @ObservationIgnored private var pane: CGFloat = 0
    @ObservationIgnored private var room = ThreadRoom()
    @ObservationIgnored private var layout: ThreadLayout?
    @ObservationIgnored private var onScreen: Set<String> = []
    /// What is raised once the scroll view is at an offset: it takes a change
    /// of its insets, and the offset that goes with it, a frame after the
    /// rest of the thread hears of it. Nothing once the
    /// reader takes hold, or the thread goes elsewhere.
    @ObservationIgnored private var owed: (offset: CGFloat, by: CGFloat)?
    /// What comes at the end eases in: not history caught up on, nor the
    /// rows a thread opens with.
    @ObservationIgnored private var easing = false

    /// The reader's hand is on the thread.
    @ObservationIgnored private var touched = false
    /// The thread is on its way: with a finger that moves it, coasting after
    /// one, or on a way of the system's (to the top, by a tap on the status
    /// bar). A scroll view then shows a change of its rows and the offset that
    /// makes up for it a frame apart, or the change alone, so nothing is laid
    /// out anew until it rests, or a finger is put down on it.
    @ObservationIgnored private var moving = false
    @ObservationIgnored private var typing = false
    /// Rows that wait for the thread to rest, or those for its end for the
    /// reader to leave it alone; and whether they are history.
    @ObservationIgnored private var waiting: (messages: [TranscriptMessage], catchUp: Bool)?
    @ObservationIgnored private var quietEnds: Task<Void, Never>?
    @ObservationIgnored private var fits: Task<Void, Never>?
    @ObservationIgnored private var pillEnds: Task<Void, Never>?
    @ObservationIgnored private var viewportEnds: Task<Void, Never>?
    @ObservationIgnored private var toldViewport: TranscriptViewport?
    /// What is told next, unless the reader goes on.
    @ObservationIgnored private var nextViewport: TranscriptViewport?

    /// The host has been found to have no geometry (`askUnmeasured`).
    @ObservationIgnored private var isUnmeasured = false
    @ObservationIgnored private var unmeasured: Task<Void, Never>?

    // MARK: The app's rows

    /// The rows the thread opens with, before its first pass draws any.
    func open(_ messages: [TranscriptMessage], endsShort: Bool) {
        guard !opened else { return }
        opened = true
        take(messages, endsShort: endsShort, catchUp: true)
    }

    /// The app's rows changed. While the thread is read further up they go
    /// in at once: nothing that is read moves for them. On its end it moves
    /// with them, so they wait while the reader is busy with it, and go in
    /// together a moment after: the thread never moves under them.
    func changed(_ messages: [TranscriptMessage], catchUp: Bool, sending: Bool) {
        let history = catchUp || waiting?.catchUp == true
        if !drawn.isEmpty, !sending, isBusy {
            waiting = (messages, history)
            takeWhenQuiet()
        } else {
            waiting = nil
            take(messages, endsShort: loadLater != nil, catchUp: history)
        }
    }

    /// Rows wait.
    private var isBusy: Bool { moving || following && (touched || typing) }

    private func take(_ new: [TranscriptMessage], endsShort short: Bool, catchUp: Bool) {
        let had = Set(rows.blocks.map(\.id)), first = rows.blocks.first?.id
        // Read on from a page that stopped short of the end: none is new.
        let readOn = endsShort || short
        messages = new
        rows.take(new)
        easing = !catchUp && !had.isEmpty
        window.take(rows.blocks.map(\.id), following: following)
        if !ThreadHost.isExact, !following, room.offset < TranscriptMetrics.edgeRowHeight, let first,
           rows.blocks.first?.id != first, rows.blocks.contains(where: { $0.id == first }) { toTop = first }
        if !following, !readOn { showPill(adding: rows.new(since: had)) }
        draw(endsShort: short)
        // Rows past the window change no layout, and the reader may be at
        // its edge, waiting for them.
        layout = nil
        laidOut()
        if !ThreadHost.isExact, room.pane <= 0 { askUnmeasured() }
    }

    /// For a host that says nothing of its geometry (Isomer's headless
    /// client, which has none): every row is there to be read, the ones that
    /// stand for a page too, so pages are asked for until there are no more.
    /// One that is only slow to lay out its first pass has a moment to.
    private func askUnmeasured() {
        unmeasured?.cancel()
        unmeasured = Task { @MainActor in
            if !isUnmeasured { try? await Task.sleep(for: .seconds(1)) }
            guard !Task.isCancelled, room.pane <= 0, !messages.isEmpty else { return }
            isUnmeasured = true
            if let loadEarlier { loadEarlier.run() } else { loadLater?.run() }
        }
    }

    /// The rows in the window, as of now.
    private func draw(endsShort short: Bool? = nil) {
        drawn = Array(rows.blocks[window.range])
        let kept = Set(drawn.map(\.id))
        places = places.filter { kept.contains($0.key) }
        if startsAtFirst != window.startsAtFirst { startsAtFirst = window.startsAtFirst }
        if let short, short != endsShort { endsShort = short }
    }

    // MARK: Layouts

    /// A row's place in the content.
    func placed(_ id: String, _ frame: CGRect) {
        let now = (ThreadLayout.whole(frame.minY), ThreadLayout.whole(frame.maxY))
        if let was = places[id], was == now { return }
        places[id] = now
        laidOut()
    }

    /// A row come on screen or gone from it, told only by a host whose list
    /// keeps the rows' places to itself.
    func shows(_ id: String, _ now: Bool) {
        if now { onScreen.insert(id) } else { onScreen.remove(id) }
        tellViewport()
    }

    /// The place of the row under them.
    func ended(at frame: CGRect) {
        foot = (ThreadLayout.whole(frame.minY), ThreadLayout.whole(frame.maxY))
        laidOut()
    }

    /// The content's height.
    func measured(_ height: CGFloat) {
        self.height = ThreadLayout.whole(height)
        laidOut()
    }

    /// The height of the pane between the bars and the composer: the scroll
    /// view's own frame, as its place among them has it. What its scroll
    /// geometry says of its container has the insets in it for one container
    /// and not for another.
    func shown(_ pane: CGFloat) {
        self.pane = pane
        laidOut()
    }

    /// Where the scroll view is.
    func scrolled(_ room: ThreadRoom) {
        if let now = owed, abs(room.offset - now.offset) < 1 {
            owed = nil
            raise(now.by, in: Self.keyboardSpring)
        }
        let grown = room.content > self.room.content
        self.room = room
        if grown, let row = toTop {
            toTop = nil
            bringToTop?(row)
        }
        laidOut()
    }

    /// The rows and the content are told one by one, as a pass lays them out:
    /// it is done when they fit together. The scroll view's own word on how
    /// tall its content is comes a frame later, which would be seen.
    private func whole() -> ThreadLayout? {
        guard ThreadHost.isExact else {
            pane = room.pane
            return pane <= 0 ? nil : ThreadLayout(rows: [], offset: room.offset, pane: room.pane, content: room.content)
        }
        guard pane > 0 else { return nil }
        var laid: [ThreadLayout.Row] = []
        laid.reserveCapacity(drawn.count)
        for block in drawn {
            guard let place = places[block.id], laid.last.map({ abs($0.bottom - place.top) < 1 }) ?? true else { return nil }
            laid.append(ThreadLayout.Row(id: block.id, top: place.top, height: place.bottom - place.top))
        }
        guard abs(foot.bottom - height) < 1, laid.last.map({ abs($0.bottom - foot.top) < 1 }) ?? true else { return nil }
        return ThreadLayout(rows: laid, offset: room.offset, pane: pane, content: height, told: ThreadLayout.Told(pane: room.pane, content: room.content))
    }

    private func laidOut() {
        guard let now = whole(), now != layout else { return }
        let taken = scroll.last.map { $0.pane - now.pane } ?? 0
        layout = now
        let edges = ThreadEdges(earlier: window.startsAtFirst && loadEarlier != nil ? messages.first?.id : nil,
                                later: window.endsAtLast && endsShort ? messages.last?.id : nil,
                                atEnd: window.endsAtLast && !endsShort)
        let step = scroll.laidOut(now, edges: edges, dragged: !ThreadHost.isExact && (touched || moving))
        switch step {
        case .rest: break
        case .move(let offset, let seen): move(to: offset, seen: seen, taken: taken)
        case .askEarlier: loadEarlier?.run()
        case .askLater: loadLater?.run()
        }
        if following != scroll.following {
            following = scroll.following
            if following { hidePill() }
            keepToEnd()
        }
        // Put right once the thread is where it belongs, not on the way.
        if case .move = step {} else { fit() }
        tellViewport()
    }

    /// The window put right around the pane, a step now if it can't wait and
    /// the rest by and by.
    private func fit() {
        guard !moving, let last = scroll.last else { return }
        var next = window
        let (changed, urgent) = next.fit(last)
        guard changed else { return }
        fits?.cancel()
        if urgent {
            window = next
            draw()
        } else {
            fits = Task { @MainActor in
                try? await Task.sleep(for: Self.breath)
                guard !Task.isCancelled, !moving, let last = scroll.last, window.fit(last).changed else { return }
                draw()
            }
        }
    }

    /// Between two steps of the window.
    static let breath: Duration = .milliseconds(50)

    /// `taken`: how much room went to the keyboard or the composer with it
    /// (given back: negative).
    private func move(to offset: CGFloat, seen: CGFloat, taken: CGFloat) {
        TranscriptLog.info("to \(Int(offset)) of \(Int(layout?.content ?? 0)), seen \(Int(seen)): \(drawn.count) of \(rows.blocks.count) rows, following \(scroll.following)")
        // A keyboard takes its room at once and comes up over a while: the
        // rows go up with it. As it goes down, the system moves the scroll
        // view with it, and a second motion would be on top of that.
        let roomChanged = abs(taken) > ThreadLayout.slack, before = owed
        if taken < 0 || abs((before?.offset ?? offset) - offset) >= 1 { owed = nil }
        let eases = roomChanged ? taken > 0 && !ThreadHost.roomChangesAtOnce && !touched : easing
        guard ThreadHost.isExact else {
            go?(nil, eases && seen != 0, moving)
            return
        }
        go?(scroll.following ? nil : offset, false, moving)
        guard eases, abs(seen) > ThreadLayout.slack else { return }
        // Nothing is laid out much further off than a pane.
        let by = min(max(-seen, -pane), pane)
        if roomChanged {
            owed = (offset, by + (before?.by ?? 0))
        } else {
            raise(by, in: Self.arrival)
        }
    }

    /// Draws what is on screen `by` further down than it is, and eases over.
    private func raise(_ by: CGFloat, in animation: Animation) {
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { raised += by }
        withAnimation(animation) { settled += by }
    }

    /// Rows come in from below in this.
    static let arrival = Animation.smooth(duration: 0.3)
    /// A keyboard's own rise, as near as a spring has it, for rows that
    /// start a frame after the keyboard: on the iOS 27 simulator, the
    /// keyboard is nine tenths of the way up in about 200 ms.
    static let keyboardSpring = Animation.smooth(duration: 0.2)

    // MARK: The reader

    /// To the thread's end, by the reader's word: a message sent, the pill.
    func goToEnd() {
        hidePill()
        if endsShort { goToNewest?.run() }
        easing = true
        if !window.endsAtLast {
            window.goToEnd()
            draw()
        }
        following = true
        if case .move(let offset, let seen) = scroll.goToEnd() { move(to: offset, seen: seen, taken: 0) }
        if let held = waiting {
            waiting = nil
            take(held.messages, endsShort: loadLater != nil, catchUp: held.catchUp)
        }
    }

    /// The scroll view's own word on who moves the thread.
    func moves(touched now: Bool, moving on: Bool) {
        guard now != touched || on != moving else { return }
        let came = now && !touched, rested = moving && !on
        (touched, moving) = (now, on)
        if came {
            scroll.readerBegan()
            owed = nil
        }
        keepToEnd()
        if rested { fit() }
        takeWhenQuiet()
    }

    /// The reader has come to the thread's end, and lets go of it there: the
    /// scroll view is sent to it, so that it keeps to it from here on.
    private func keepToEnd() {
        if ThreadHost.isExact, following, !touched, !moving { go?(nil, false, false) }
    }

    func types(_ now: Bool) {
        typing = now
        if !now { takeWhenQuiet() }
    }

    /// How long the reader leaves the thread's end alone before what waited
    /// goes in there.
    static let quiet: Duration = .milliseconds(600)

    private func takeWhenQuiet() {
        quietEnds?.cancel()
        guard waiting != nil, !isBusy else { return }
        quietEnds = Task { @MainActor in
            if following { try? await Task.sleep(for: Self.quiet) }
            guard !Task.isCancelled, !isBusy, let held = waiting else { return }
            waiting = nil
            take(held.messages, endsShort: loadLater != nil, catchUp: held.catchUp)
        }
    }

    // MARK: The pill, and the viewport

    /// Rows came in below while the thread is read further up: counted on
    /// the pill, which goes a while after the last of them.
    func showPill(adding count: Int) {
        guard count > 0, !following else { return }
        withAnimation(.smooth(duration: 0.25)) { unseen += count }
        pillEnds?.cancel()
        pillEnds = Task { @MainActor in
            try? await Task.sleep(for: .seconds(max(0, pillSeconds)))
            guard !Task.isCancelled else { return }
            hidePill()
        }
    }

    private func hidePill() {
        pillEnds?.cancel()
        pillEnds = nil
        guard unseen > 0 else { return }
        withAnimation(.smooth(duration: 0.25)) { unseen = 0 }
    }

    /// Tells where the reader is, once they have been there a moment: a pass
    /// that leaves them on the same rows (the window's) doesn't start it over.
    private func tellViewport() {
        guard viewport != nil else { return }
        let seen = ThreadHost.isExact ? Set(scroll.last?.visible.map(\.id) ?? []) : onScreen
        let read = drawn.filter { seen.contains($0.id) }
        let now = TranscriptViewport(topID: read.first?.firstMessage, bottomID: read.last?.lastMessage, followingEnd: following)
        guard now != nextViewport else { return }
        nextViewport = now
        viewportEnds?.cancel()
        viewportEnds = Task { @MainActor in
            repeat {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
            } while touched || moving || typing
            guard now != toldViewport else { return }
            toldViewport = now
            viewport?(now)
        }
    }
}
