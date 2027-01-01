import SwiftUI

/// What a scroll view says of itself: how far down its content the top of
/// its pane is, and, where its host measures the rest (ThreadList), the
/// height of the pane between the bars and the composer and of the content.
struct ThreadRoom: Equatable, Sendable {
    var offset: CGFloat = 0
    var pane: CGFloat = 0
    var content: CGFloat = 0

    init() {}

    init(_ geometry: ScrollGeometry) {
        offset = geometry.contentOffset.y + geometry.contentInsets.top
        pane = geometry.containerSize.height - geometry.contentInsets.top - geometry.contentInsets.bottom
        content = geometry.contentSize.height
    }
}
