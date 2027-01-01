import AgentUI
import SwiftUI

// Whether AgentUI's thread stays where it is being read, on a real scroll
// view: the whole AgentView over a made-up conversation of thousands of rows,
// whose app lets go of rows and brings pages in as a real one does, and every
// frame held against the picture before. It says what moved, by how many
// points and in how many frames, then ends. Tools/thread_check.sh builds and
// runs it on a simulator.
@main
struct ThreadCheckApp: App {
    @State private var conversation = Conversation()
    @FocusState private var focus: Bool

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                AgentView(messages: conversation.messages, activity: conversation.works ? "Working" : nil, emptyBody: "", draft: $conversation.draft, busy: conversation.works, send: {}, stop: {},
                          loadEarlier: conversation.held.lowerBound > 0 ? { conversation.loadEarlier() } : nil,
                          focus: $focus, catchUp: conversation.catchUp, controls: { if conversation.works { Text("What the turn is at") } }, attachments: { EmptyView() })
                    .id(conversation.opened)
                    .onChange(of: conversation.writes) { focus = $1 }
                    .navigationTitle("Thread").navigationBarTitleDisplayMode(.inline)
            }
            .task { await ThreadCheck(conversation).run() }
        }
    }
}
