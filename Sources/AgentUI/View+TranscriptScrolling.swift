import SwiftUI

extension View {
    /// Runs `action` when the height the scroll view shows its content in
    /// changes (its frame, or its insets from the keyboard and the bars),
    /// with how much of it the bottom inset took: the room the keyboard
    /// or the composer took from below, its frame the same (0 otherwise).
    func onVisibleHeightChange(_ action: @escaping (_ takenBelow: CGFloat) -> Void) -> some View {
        onScrollGeometryChange(for: VisibleRoom.self) { geometry in
            VisibleRoom(container: geometry.containerSize.height, top: geometry.contentInsets.top,
                        bottom: geometry.contentInsets.bottom)
        } action: { old, new in
            guard old.visible != new.visible else { return }
            action(new.takenBelow(since: old))
        }
    }

    /// Told when the scrolled content's height changes: rows measured,
    /// added or grown.
    func onContentHeightChange(_ action: @escaping () -> Void) -> some View {
        onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentSize.height
        } action: { old, new in
            if old != new { action() }
        }
    }

    /// The bottom stays put when the list or its content changes size;
    /// with `false`, the top. The portable SwiftUI keeps the offset.
    func bottomAnchoredOnResize(_ bottom: Bool = true) -> some View {
        defaultScrollAnchor(bottom ? .bottom : .top, for: .sizeChanges)
    }
}
