import UIKit

/// Where the thread's words stand, a frame at a time, as each is committed:
/// what the screen shows, not what is on its way.
@MainActor
final class FrameWatch {
    /// What is looked at.
    enum Part {
        /// The words that were on screen as it began.
        case shown
        /// The thread's last words, which are the same whatever page it ends
        /// with: where they stood first, where they stand at last, or on the
        /// way from one to the other.
        case last
    }

    struct Seen: CustomStringConvertible {
        var frames = 0
        /// Frames without the words looked for, after the first with them.
        var without = 0
        /// How far they are from their place, in points, in each frame where
        /// that is more than one.
        var moved: [Int] = []
        /// With fewer frames nothing was seen.
        static let least = 20
        var isStill: Bool { frames > Self.least && without == 0 && moved.isEmpty }

        var description: String {
            guard !isStill else { return "still in \(frames) frames" }
            let most = moved.map(abs).max() ?? 0
            return "of \(frames) frames, moved in \(moved.count) by up to \(most) points (\(moved.prefix(8).map(String.init).joined(separator: " "))), gone in \(without)"
        }
    }

    /// Some words as they are drawn: known by their size.
    private struct Words: Hashable {
        var width: Int
        var height: Int
    }

    let window: UIWindow
    private var link: UIUpdateLink?
    private var part = Part.shown
    private var frames: [[Words: CGFloat]] = []

    init(_ window: UIWindow) {
        self.window = window
        let link = UIUpdateLink(view: window)
        link.addAction(to: .afterCATransactionCommit) { [weak self] _, _ in self?.take() }
        link.requiresContinuousUpdates = true
        self.link = link
    }

    /// The thread's own scroll view.
    var scroller: UIScrollView? {
        func find(_ view: UIView) -> UIScrollView? {
            if let scroll = view as? UIScrollView, scroll.bounds.height > 300 { return scroll }
            return view.subviews.lazy.compactMap(find).first
        }
        return find(window)
    }

    /// Something spins in the thread's pane.
    var spins: Bool {
        guard let scroller else { return false }
        let pane = scroller.convert(scroller.bounds.inset(by: scroller.adjustedContentInset), to: nil)
        func finds(_ view: UIView) -> Bool {
            if view is UIActivityIndicatorView, view.window != nil, !view.isHidden, view.convert(view.bounds, to: nil).intersects(pane) { return true }
            return view.subviews.contains(where: finds)
        }
        return finds(scroller)
    }

    func begin(_ part: Part) {
        self.part = part
        frames = part == .last ? [] : [words()]
        link?.isEnabled = true
    }

    var count: Int { frames.count }

    func end() -> Seen {
        link?.isEnabled = false
        var seen = Seen(frames: frames.count)
        var place = (part == .last ? frames.last : frames.first) ?? [:]
        if part == .last, let first = frames.first(where: { !$0.isEmpty }),
           let lowest = place.filter({ first[$0.key] != nil }).max(by: { $0.value < $1.value }) { place = [lowest.key: lowest.value] }
        var found = part == .shown
        // As far as they were from where they end, before anything changed.
        let way = part == .last ? frames.lazy.compactMap { frame in place.compactMap { words, y in frame[words].map { $0 - y } }.first }.first ?? 0 : 0
        for frame in frames {
            let by = place.compactMap { words, y in frame[words].map { $0 - y } }.sorted()
            guard !by.isEmpty else {
                if found { seen.without += 1 }
                continue
            }
            found = true
            let middle = by[by.count / 2]
            if middle < min(way, 0) - 1 || middle > max(way, 0) + 1 { seen.moved.append(Int(middle.rounded())) }
        }
        return seen
    }

    private func take() { frames.append(words()) }

    /// Every layer with something drawn in it, and where its top is in the
    /// window; of two alike, neither.
    private func words() -> [Words: CGFloat] {
        guard let scroller else { return [:] }
        var all: [Words: CGFloat] = [:], twice: Set<Words> = []
        let height = window.bounds.height
        func walk(_ layer: CALayer, _ x: CGFloat, _ y: CGFloat) {
            guard !layer.isHidden, layer.opacity > 0 else { return }
            let frame = layer.frame.offsetBy(dx: x, dy: y)
            if let inside = layer.sublayers, !inside.isEmpty {
                for next in inside { walk(next, frame.minX - layer.bounds.minX, frame.minY - layer.bounds.minY) }
            } else if frame.width > 60, frame.height > 10, frame.width < 380, frame.maxY > 0, frame.minY < height {
                let words = Words(width: Int(frame.width.rounded()), height: Int(frame.height.rounded()))
                if all.updateValue(frame.minY, forKey: words) != nil { twice.insert(words) }
            }
        }
        // As deep as the window: a scroll view's own frame is in its parent's.
        let top = scroller.superview?.convert(CGPoint.zero, to: window) ?? .zero
        walk(scroller.layer.presentation() ?? scroller.layer, top.x, top.y)
        return all.filter { !twice.contains($0.key) }
    }
}
