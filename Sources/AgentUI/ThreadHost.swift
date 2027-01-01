/// What the scroll view the thread is in can do, and what its platform does
/// with it.
enum ThreadHost {
    /// Every row of the thread's stack has its real height and place, and the
    /// thread goes to any point of it (ThreadList). Else the host's own list
    /// keeps the thread where it is read (HostedThreadList).
    #if canImport(UIKit) || canImport(AppKit)
    static let isExact = true
    #else
    static let isExact = false
    #endif

    /// A finger that moves the thread says where it is, whatever else the
    /// scroll view is told: what it would take to make up for a change of the
    /// rows is lost. On a Mac the fingers on a trackpad only add to it.
    #if os(iOS)
    static let isHeldByFinger = true
    #else
    static let isHeldByFinger = false
    #endif

    /// The thread's room changes in one step, which the thread then takes in
    /// one step too: on a Mac, where it is the composer growing by a line (or
    /// the window). Elsewhere it is mostly a keyboard, which takes its time,
    /// and the thread eases with it.
    #if os(macOS)
    static let roomChangesAtOnce = true
    #else
    static let roomChangesAtOnce = false
    #endif
}
