import SwiftUI

extension View {
    /// One transcript row: the stack's 12pt spacing as 6pt above and
    /// below, and the reading width kept on a wide display. `leading`: the
    /// room the thread keeps on the rows' trailing side (a Mac's scroller),
    /// kept on their leading side too, so the column is centred in the pane
    /// as the composer is (PaneCentring).
    func transcriptCell(leading: CGFloat = 0) -> some View {
        self
            .padding(.vertical, 6)
            // Two frames with different jobs. The inner one holds the row
            // to the column's width, leading, so a row narrower than the
            // column (an activity line, a lone tool call) sits at the left
            // edge with the rest, not centred in the slack. The outer one
            // centres that column in a window wider than it, so the thread
            // sits in the middle, over the composer, which centres the
            // same way in a narrower column.
            .frame(maxWidth: TranscriptMetrics.maxTranscriptWidth, alignment: .leading)
            .padding(.leading, leading)
            .frame(maxWidth: .infinity)
    }
}
