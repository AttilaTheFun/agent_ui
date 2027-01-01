/// What the app gives the thread to show: its rows, and whether there are
/// more before the first of them and after the last. A change in any of it
/// is one the stage looks at anew.
struct ThreadRows: Equatable {
    let messages: [TranscriptMessage]
    let startsShort: Bool
    let endsShort: Bool
}
