import SwiftUI

/// The sizes and places of a picture that is zoomed into: as large as the
/// room allows at its own proportions, that many times over, and what of it
/// is in sight.
struct PictureZoom: Equatable {
    static let limits: ClosedRange<CGFloat> = 1...8

    /// What the picture is shown in.
    var room: CGSize
    /// The picture's width for a height of 1; nil until it is known, when it
    /// takes the whole room.
    var proportion: CGFloat?

    /// The picture at `scale`.
    func picture(at scale: CGFloat) -> CGSize {
        guard let proportion, proportion > 0, room.width > 0, room.height > 0 else {
            return CGSize(width: room.width * scale, height: room.height * scale)
        }
        let width = min(room.width, room.height * proportion)
        return CGSize(width: width * scale, height: width / proportion * scale)
    }

    /// What scrolls at `scale`: the picture, and beside it no more than the
    /// room needs to be full.
    func content(at scale: CGFloat) -> CGSize {
        let picture = picture(at: scale)
        return CGSize(width: max(room.width, picture.width), height: max(room.height, picture.height))
    }

    /// Where the content is scrolled to so that what was under `point` (of
    /// the room) at `scale`, scrolled to `offset`, is still under it at
    /// `newScale`.
    func offset(keeping point: CGPoint, from offset: CGPoint, at scale: CGFloat, to newScale: CGFloat) -> CGPoint {
        let before = content(at: scale), after = content(at: newScale)
        let grown = newScale / scale
        // Of the picture, which stands in the middle of the content: only
        // the picture grows, not what is beside it.
        let across = (offset.x + point.x - before.width / 2) * grown + after.width / 2 - point.x
        let down = (offset.y + point.y - before.height / 2) * grown + after.height / 2 - point.y
        return held(CGPoint(x: across, y: down), at: newScale)
    }

    /// `offset`, no further than the content's edges.
    func held(_ offset: CGPoint, at scale: CGFloat) -> CGPoint {
        let content = content(at: scale)
        return CGPoint(x: min(max(0, offset.x), content.width - room.width),
                       y: min(max(0, offset.y), content.height - room.height))
    }
}
