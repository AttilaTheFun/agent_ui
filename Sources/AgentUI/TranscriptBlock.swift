/// What the transcript draws in one slot: a message, or a run of tool
/// calls folded into one row. A run is consecutive messages that are only
/// tool calls and their results — an assistant row with activities and no
/// words, a tool row with no picture — and is folded into one row however
/// many calls it holds. The row keeps one identity as the run grows, at its
/// end (the agent goes on) and at its start (a page of earlier rows goes in
/// above): `TranscriptRows` gives it.
public enum TranscriptBlock: Identifiable {
    case message(TranscriptMessage)
    /// `id`: the row's, whichever call is the run's first now.
    case calls([TranscriptMessage], id: String)

    public var id: String {
        switch self {
        case .message(let message): message.id
        case .calls(_, let id): id
        }
    }

    /// The first and the last of the app's messages in it, by their ids.
    var firstMessage: String? {
        switch self {
        case .message(let message): message.id
        case .calls(let run, _): run.first.map(Self.appID)
        }
    }
    var lastMessage: String? {
        switch self {
        case .message(let message): message.id
        case .calls(let run, _): run.last.map(Self.appID)
        }
    }

    /// What follows a message's id where its calls are a row of their own.
    private static let callsOf = "#calls"
    private static func appID(_ message: TranscriptMessage) -> String {
        message.id.hasSuffix(callsOf) ? String(message.id.dropLast(callsOf.count)) : message.id
    }

    /// Whether a message is a tool call or a tool result and nothing else.
    static func isCall(_ message: TranscriptMessage) -> Bool {
        switch message.role {
        case .assistant: message.text.isEmpty && !message.activities.isEmpty
        case .tool: message.imageURLs.isEmpty && !GoalRow.shows(message) && !MailRow.shows(message)
        case .user: false
        }
    }

    /// The number of calls in a run: one per activity label.
    public static func callCount(_ run: [TranscriptMessage]) -> Int {
        run.reduce(0) { $0 + $1.activities.count }
    }

    public static func blocks(_ messages: [TranscriptMessage]) -> [TranscriptBlock] {
        blocks(messages) { "calls-" + ($0.first?.id ?? "") }
    }

    /// `name`: the id a run's row goes by.
    static func blocks(_ messages: [TranscriptMessage], name: ([TranscriptMessage]) -> String) -> [TranscriptBlock] {
        var out: [TranscriptBlock] = []
        var run: [TranscriptMessage] = []
        func flush() {
            guard !run.isEmpty else { return }
            // A run is one row from its first call, however many follow:
            // the row counts up in place rather than a lone call's row
            // giving way to a group's.
            out.append(.calls(run, id: name(run)))
            run = []
        }
        for message in messages {
            if isCall(message) {
                run.append(message)
            } else if message.role == .assistant, !message.text.isEmpty, !message.activities.isEmpty {
                // Words and then calls in one message: the words are a row
                // of their own and the calls start (or join) a run, so a
                // turn that speaks and then works reads as one run of work.
                flush()
                var words = message
                words.activities = []
                out.append(.message(words))
                var calls = message
                calls.id = message.id + callsOf
                calls.text = ""
                run.append(calls)
            } else {
                flush()
                out.append(.message(message))
            }
        }
        flush()
        return out
    }
}
