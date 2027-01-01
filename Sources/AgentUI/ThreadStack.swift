#if canImport(UIKit) || canImport(AppKit)
import SwiftUI

/// The thread's rows one under the other, each at its real height, from
/// where `origin` has them begin.
struct ThreadStack: Layout {
    let origin: ThreadOrigin
    /// Empty space under them.
    let below: CGFloat
    /// The screen's pixels to a point. Every row is a whole number of them
    /// tall, so that none is rounded to another place as rows above it come
    /// and go.
    let scale: CGFloat

    /// The thread's id of a row in it.
    struct RowID: LayoutValueKey {
        static let defaultValue: String? = nil
    }

    private func heights(_ width: CGFloat?, _ subviews: Subviews) -> [(id: String?, height: CGFloat)] {
        subviews.map {
            let height = $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
            return ($0[RowID.self], (height * scale - 0.01).rounded(.up) / scale)
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let rows = heights(width, subviews)
        return CGSize(width: width, height: origin.start(rows) + rows.reduce(0) { $0 + $1.height } + below)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = heights(bounds.width, subviews)
        var top = bounds.minY + origin.start(rows)
        for (subview, row) in zip(subviews, rows) {
            subview.place(at: CGPoint(x: bounds.midX, y: top), anchor: .top, proposal: ProposedViewSize(width: bounds.width, height: nil))
            top += row.height
        }
    }
}
#endif
