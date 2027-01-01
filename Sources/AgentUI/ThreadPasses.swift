import Observation

/// Counts the thread's own passes, those for a change of its own (its rows,
/// the pill, a page that opens over it) and not of what it is given. The
/// count is one of the things it is given (AgentView), so that a build of it
/// kept from before such a change is never taken for the thread as it is now.
///
/// For Isomer's SwiftUI alone. That keeps a view's last build, and hands it
/// back while the view is given the same. But a build it can't keep (one
/// with a menu in it, or with pictures that fit in one of two ways) leaves
/// the one before it in place: a conversation with pictures came back as it
/// was before its messages went in, with the words for an empty one.
@MainActor
@Observable
final class ThreadPasses {
    @ObservationIgnored private(set) var count = 0
    @ObservationIgnored private var last: Int?

    /// The thread is built, given `count` as it was then. Built before, given
    /// the same, it changed by itself: what was kept is out of date.
    func passes(given: Int) {
        if given == last || given < count { count += 1 }
        last = given
    }
}
