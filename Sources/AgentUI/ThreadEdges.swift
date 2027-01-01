/// What the thread has past the rows that are laid out, at either end: the
/// message a page would be asked for past, nil where there is none to ask
/// for (or where rows the app holds already come first).
struct ThreadEdges: Equatable, Sendable {
    var earlier: String?
    var later: String?
    /// The rows laid out go to the thread's end.
    var atEnd = true
}
