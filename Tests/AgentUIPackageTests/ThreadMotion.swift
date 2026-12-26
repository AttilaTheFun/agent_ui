/// How a thread moved, frame by frame, against a picture of it at rest. A
/// thread that only scrolls is, in every frame, the resting picture moved
/// up or down whole: a row cut off, faded, squeezed or drawn over another
/// is not, however briefly.
struct ThreadMotion {
    let rest: ThreadPicture
    /// How far apart two rows may be and still be the same words, drawn a
    /// fraction of a point apart.
    var tolerance = 48

    /// Where a frame has the thread.
    struct Place: Equatable {
        /// How far up from the resting picture, in pixels.
        var up: Int
        /// How many of the frame's rows are not the resting picture's there.
        var broken: Int
    }

    /// The move that explains `frame` best, no further than `reach` either
    /// way, and how much of the frame it leaves unexplained.
    func place(of frame: ThreadPicture, reach: Int) -> Place {
        // By every seventh row first, then that move by them all.
        var best = Place(up: 0, broken: .max)
        for distance in 0...reach {
            for up in distance == 0 ? [0] : [distance, -distance] {
                let broken = broken(in: frame, up: up, every: 7, giveUpAt: best.broken)
                if broken < best.broken { best = Place(up: up, broken: broken) }
            }
            if best.broken == 0 { break }
        }
        // Rows between the ones compared may tell its neighbours apart.
        return [0, -1, 1].map { Place(up: best.up + $0, broken: broken(in: frame, up: best.up + $0, every: 1, giveUpAt: .max)) }
            .min { $0.broken < $1.broken } ?? best
    }

    private func broken(in frame: ThreadPicture, up: Int, every step: Int, giveUpAt limit: Int) -> Int {
        var count = 0
        for index in stride(from: 0, to: frame.rows.count, by: step) {
            let row = frame.rows[index]
            // The rows a move brings in from outside the resting picture
            // have nothing to be compared with.
            let from = index + up
            guard rest.rows.indices.contains(from) else { continue }
            // The row itself, or a neighbour: a frame may have the words
            // half a pixel off.
            let near = max(0, from - 1)...min(rest.rows.count - 1, from + 1)
            if !near.contains(where: { ThreadPicture.distance(row, rest.rows[$0]) <= tolerance }) {
                count += 1
                if count >= limit { return count }
            }
        }
        return count
    }

    /// What is wrong with the way the thread went through `frames`, in
    /// words, nothing if it only scrolled, one way, by `up` in all.
    func faults(in frames: [ThreadPicture], up: Int, slack: Int = 1) -> [String] {
        var faults: [String] = []
        var last = 0, before = Place(up: 0, broken: 0)
        for (index, frame) in frames.enumerated() {
            // One that stands still has the place of the one before.
            let place = index > 0 && frame.rows == frames[index - 1].rows ? before : place(of: frame, reach: abs(up) + 40)
            before = place
            if place.broken > 2 {
                faults.append("frame \(index): \(place.broken) pixel rows aren't the thread's, moved whole (best: up \(place.up))")
                continue
            }
            let back = up >= 0 ? last - place.up : place.up - last
            if back > slack { faults.append("frame \(index): the thread went back by \(back), from up \(last) to up \(place.up)") }
            last = place.up
        }
        if abs(last - up) > slack { faults.append("the thread ended up \(last), not up \(up)") }
        return faults
    }
}
