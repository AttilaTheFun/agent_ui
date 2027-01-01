import SwiftUI

/// Where in the scroll view's content the rows are laid out. There is empty
/// space above the first of them, which rows that come above go into: what
/// is read stays where it is in the content, so the scroll view has nothing
/// to make up for, whatever moves it just then.
enum ThreadOrigin: Equatable, Sendable {
    /// The thread begins this far down.
    case top(CGFloat)
    /// This row's top is here, whatever is above it: the rows before it grow
    /// into the space, as far as there is any.
    case row(String, at: CGFloat)

    /// So much further down.
    func lower(by: CGFloat) -> ThreadOrigin {
        switch self {
        case .top(let space): .top(space + by)
        case .row(let id, let at): .row(id, at: at + by)
        }
    }

    /// How far down the first row begins, with rows of these heights.
    func start(_ rows: [(id: String?, height: CGFloat)]) -> CGFloat {
        switch self {
        case .top(let space): return space
        case .row(let id, let at):
            guard let index = rows.firstIndex(where: { $0.id == id }) else { return 0 }
            return max(0, at - rows[..<index].reduce(0) { $0 + $1.height })
        }
    }
}
