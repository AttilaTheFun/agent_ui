/// The thread's rows, each under an id that is its own for as long as any of
/// what it shows is there: a run of tool calls joined by more calls at either
/// end is the same row still, so the row the reader has in front of them is
/// one the thread can hold on to.
struct TranscriptRows {
    /// Each call's row, by the message's id.
    private var named: [String: String] = [:]
    private(set) var blocks: [TranscriptBlock] = []

    init(_ messages: [TranscriptMessage] = []) { take(messages) }

    mutating func take(_ messages: [TranscriptMessage]) {
        var now: [String: String] = [:]
        var used: Set<String> = []
        // A new run's id is none that a run before or after it has.
        let had = named, taken = Set(named.values)
        blocks = TranscriptBlock.blocks(messages) { run in
            // Two runs that became one go by the first's id, and a run cut
            // in two leaves it to its first part.
            let known = run.compactMap { had[$0.id] }.first { !used.contains($0) }
            let id = known ?? TranscriptRows.fresh(run.first?.id ?? "", beside: used.union(taken))
            used.insert(id)
            for call in run { now[call.id] = id }
            return id
        }
        named = now
    }

    /// How many rows there are after the last that `ids` has: what the pill
    /// counts. Earlier rows put in above are not new, and neither are rows
    /// that replace all there was.
    func new(since ids: Set<String>) -> Int {
        guard let last = blocks.lastIndex(where: { ids.contains($0.id) }) else { return 0 }
        return blocks.count - last - 1
    }

    private static func fresh(_ first: String, beside taken: Set<String>) -> String {
        var id = "calls-" + first
        while taken.contains(id) { id += "'" }
        return id
    }
}
