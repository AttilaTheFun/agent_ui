#if !(canImport(UIKit) || canImport(AppKit))
import SwiftUI

/// The thread's scroll view where there is no `ScrollPosition` to go to a
/// point with (the other SwiftUIs; on Apple's platforms, ThreadList). Their
/// lists lay out the rows on screen alone, and keep the row being read in
/// place themselves as rows come in above, so the stage only follows the end
/// and asks for pages.
typealias ThreadList = HostedThreadList

struct HostedThreadList<Rows: View>: View {
    let stage: ThreadStage
    let centring: PaneCentring
    @ViewBuilder let rows: Rows

    var body: some View {
        ScrollViewReader { proxy in
            List {
                rows.listRowSeparator(.hidden).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .environment(\.defaultMinListRowHeight, 0)
            .defaultScrollAnchor(stage.following ? .bottom : .top, for: .sizeChanges)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { centring.pane = $0 }
            .onScrollGeometryChange(for: ThreadRoom.self) { ThreadRoom($0) } action: { _, now in stage.scrolled(now) }
            .onAppear {
                stage.go = { _, eased, _ in
                    withAnimation(eased ? ThreadStage.arrival : nil) { proxy.scrollTo("end", anchor: .bottom) }
                }
                stage.bringToTop = { proxy.scrollTo($0, anchor: .top) }
                proxy.scrollTo("end", anchor: .bottom)
            }
        }
    }
}

extension View {
    func threadRow(_ id: String, _ stage: ThreadStage, _ centring: PaneCentring) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { centring.row = $0 }
            .onAppear { stage.shows(id, true) }
            .onDisappear { stage.shows(id, false) }
    }

    /// The one the host's list goes to.
    func threadEnd(_ stage: ThreadStage) -> some View { id("end") }
}
#endif
