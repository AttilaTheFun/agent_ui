import SwiftUI

/// What the thread keeps for its own choreography that nothing draws:
/// whether it is settling on its last row, whether the row for earlier rows
/// is in view, the row kept at the top while a page goes in, and the tasks
/// that end each of these. Out of the view's state, a change to it is not a
/// change to what is drawn: each such write cost a pass of the view (on
/// Isomer, an interpreted frame of 100–150 ms) while the thread opened.
@MainActor
final class TranscriptChoreography {
    /// Just after a thread's rows are first shown: while the list is still
    /// measuring them, each change in its height takes it to the bottom
    /// again, so it lands on the last row however long the measuring takes
    /// (a Mac's list scrolls to a row before its height is known and stops
    /// short).
    var settling = false
    /// The row that asks for earlier rows is in view.
    var earlierInView = false
    /// The row kept at the top while a page of earlier rows goes in above
    /// it: a list at its top would otherwise stay there and show the page's
    /// first row. Let go once the page has settled.
    var keptAtTop: String?
    /// Where in the list it is kept: where it stood, as a scroll's anchor.
    var keptAnchor = UnitPoint.top
    /// Whether the list has laid out the change it is kept through.
    var keptLanded = false
    /// Whether the reader scrolls, or has since: the thread is theirs.
    var keptOverruled = false
    /// Scrolls to a row at once, with no animation.
    var scrollStill: ((String, UnitPoint) -> Void)?
    /// The frames of the rows on screen, by their block's id, in the window.
    var frames: [String: CGRect] = [:]
    /// When earlier rows were last asked for, and the ask put off until a
    /// page going in has settled: one page at a time, each laid out before
    /// the next is asked for, however slowly the host lays out (an
    /// interpreted one took long enough that the row asking for more stayed
    /// in view, and asked, and asked again).
    var earlierAsked: ContinuousClock.Instant?
    var earlierLater: Task<Void, Never>?
    /// The same for the rows after the last held: their row is in view, when
    /// they were last asked for, and the ask put off.
    var laterInView = false
    var laterAsked: ContinuousClock.Instant?
    var laterLater: Task<Void, Never>?
    /// The app's rows stop short of the thread's end, as it last said.
    var hasLater = false
    /// The app was asked for the newest rows: taken as the thread's end when
    /// they come, or given up on (`goingEnds`).
    var goingToEnd = false
    var goingEnds: Task<Void, Never>?
    /// The last row is in view, as the list last said.
    var atEnd = false
    /// The user is scrolling the thread: a finger or a trackpad on it, or
    /// the list coasting after one (never the thread's own scrolls).
    var userScrolling = false
    /// The user is typing (the view's `typing`, kept here where a task that
    /// waits reads it as it is now, not as it was when the task began).
    var typing = false
    /// When the room the thread has last changed: the keyboard on its way.
    var roomMoved: ContinuousClock.Instant?
    /// The app's latest rows, not taken while the user is busy with the
    /// thread (scrolling, typing, the keyboard moving): taken all at once a
    /// moment after they stop, so the thread never moves under them.
    var waiting: [TranscriptMessage]?
    /// The rows waiting include history the app caught up on: taken as
    /// such (one jump to the end), not eased in as a reply.
    var waitingCatchUp = false
    /// The rows on screen now, by their block's id (from their appearing
    /// and disappearing): where the reader is, and the row kept in place
    /// when rows above it go.
    var onScreen: Set<String> = []
    /// The viewport as last told (TranscriptViewport), not told again
    /// unchanged.
    var toldViewport: TranscriptViewport?
    /// When the hidden first rows are drawn at the latest (RevealDeadline),
    /// and the task that draws them then.
    var deadline = RevealDeadline()
    var deadlineEnds: Task<Void, Never>?
    /// For the log: when each thing told often was last told, and how many
    /// times it went untold since.
    var logged: [String: (at: ContinuousClock.Instant, untold: Int)] = [:]

    /// What ends each: one of each at a time, so a second settling or a
    /// second arrival takes over from the first instead of being cut short
    /// by it.
    var settlingEnds: Task<Void, Never>?
    var revealEnds: Task<Void, Never>?
    var keptEnds: Task<Void, Never>?
    var arrivalEnds: Task<Void, Never>?
    /// When the first change not yet scrolled to went in.
    var arrivalWaits: ContinuousClock.Instant?
    var pillEnds: Task<Void, Never>?
    var quietEnds: Task<Void, Never>?
    var viewportEnds: Task<Void, Never>?
    var liftEnds: Task<Void, Never>?

    /// Whether the rows that waited were history caught up on, let go of
    /// as they are taken.
    func takeWaitingCatchUp() -> Bool {
        defer { waitingCatchUp = false }
        return waitingCatchUp
    }
}
