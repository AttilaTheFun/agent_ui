#if canImport(UIKit) || canImport(AppKit)
import SwiftUI

/// The scroll view the thread's rows are laid out in, telling the stage where
/// everything is and putting the thread where the stage says.
///
/// On Apple's platforms it is a plain stack (ThreadStack), every row of it laid out at its
/// real height, so any place in it can be worked out to the point and gone to
/// in the frame that changes it; its end it keeps to by itself. A `List` guesses at the rows it hasn't laid
/// out, and a `LazyVStack` does too: a scroll to a row lands where the guess
/// had it, and the thread jumps as the guesses are put right. The stack is
/// cheap since only the rows near the reader are in it (ThreadWindow).
/// Elsewhere it is HostedThreadList.
struct ThreadList<Rows: View>: View {
    /// What the rows' places are measured in.
    static var space: String { "thread" }

    let stage: ThreadStage
    let centring: PaneCentring
    @ViewBuilder let rows: Rows
    @Environment(\.displayScale) private var scale
    @State private var position = ScrollPosition(edge: .bottom)

    var body: some View {
        ScrollView {
            ThreadStack(origin: stage.origin, below: stage.spaceBelow, scale: scale) { rows }
                .coordinateSpace(.named(Self.space))
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { stage.measured($0) }
                .onGeometryChange(for: CGRect.self) { $0.across } action: { centring.row = $0 }
                .offset(y: stage.raised)
                .offset(y: -stage.settled)
        }
        .scrollPosition($position)
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .defaultScrollAnchor(.top, for: .sizeChanges)
        .onGeometryChange(for: CGRect.self) { $0.across } action: { centring.pane = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { stage.shown($0) }
        .onScrollGeometryChange(for: ThreadRoom.self) { ThreadRoom($0) } action: { _, now in stage.scrolled(now) }
        .onAppear {
            stage.go = { offset, _, keepsGoing in
                var still = Transaction()
                still.disablesAnimations = true
                // Coasting, the thread goes on as it was going. Asked for
                // that, a scroll view goes there a frame after the one that
                // changes its rows, which is seen, so at no other time.
                still.scrollPositionUpdatePreservesVelocity = keepsGoing
                withTransaction(still) {
                    if let offset { position.scrollTo(y: offset) } else { position.scrollTo(edge: .bottom) }
                }
            }
        }
    }
}

extension GeometryProxy {
    /// Where a view is from side to side, whatever it is scrolled to.
    fileprivate var across: CGRect {
        let frame = frame(in: .global)
        return CGRect(x: frame.minX, y: 0, width: frame.width, height: 0)
    }
}

extension View {
    /// A row of the thread's: its place told to the stage.
    func threadRow(_ id: String, _ stage: ThreadStage, _ centring: PaneCentring) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .named("thread")) } action: { stage.placed(id, $0) }
            .layoutValue(key: ThreadStack.RowID.self, value: id)
    }

    /// The row under them.
    func threadEnd(_ stage: ThreadStage) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .named("thread")) } action: { stage.ended(at: $0) }
    }
}
#endif
