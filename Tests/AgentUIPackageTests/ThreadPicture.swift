/// One frame of the thread, for telling how it moved (ThreadMotion): each
/// of its pixel rows as the brightness of a few dozen stretches across it.
struct ThreadPicture {
    var rows: [[UInt8]]

    /// Without the empty room under the last of its words, where a new
    /// message goes in.
    var toItsEnd: ThreadPicture {
        let end = rows.lastIndex { Self.distance($0, rows[rows.count - 1]) > 0 } ?? rows.count - 1
        return ThreadPicture(rows: Array(rows[...end]))
    }

    /// How far apart two rows are: the most any stretch differs.
    static func distance(_ a: [UInt8], _ b: [UInt8]) -> Int {
        guard a.count == b.count else { return 255 }
        if a == b { return 0 }
        var most = 0
        for index in a.indices { most = max(most, abs(Int(a[index]) - Int(b[index]))) }
        return most
    }
}
