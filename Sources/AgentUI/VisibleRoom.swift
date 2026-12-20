import SwiftUI

/// A scroll view's height and its insets, for how much it shows
/// (`onVisibleHeightChange`).
struct VisibleRoom: Equatable {
    var container: CGFloat
    var top: CGFloat
    var bottom: CGFloat

    /// The height the content is shown in.
    var visible: CGFloat { container - top - bottom }

    /// How much room the bottom inset took since `old`, the frame the same:
    /// the keyboard coming up, the composer growing. 0 when the frame
    /// changed (a window resized) or the bottom gave room back.
    func takenBelow(since old: VisibleRoom) -> CGFloat {
        container == old.container && bottom > old.bottom ? bottom - old.bottom : 0
    }
}
