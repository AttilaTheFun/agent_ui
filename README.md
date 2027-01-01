# AgentUI

Chat interfaces as SwiftUI packages: Messages.app's inbox and thread, an
agent's transcript and composer in the Claude app's shape, and the container
views that hold them — with the data and the navigation left to the app.

Every product imports SwiftUI and nothing else. On Apple platforms that is
the system framework; elsewhere (wasm, Linux, Android, Windows) it is a
reimplementation of the same API, so one source builds everywhere.

## Products

- **InboxUI** — `InboxView`, the conversation list from
  `[ConversationSummary]` with a selection binding, mimicking Messages.app's
  inbox page; `InboxCell` on its own.
- **MessagesUI** — `ThreadView`, Messages.app's thread page: the messages
  (`MessageView`, one per `MessageItem` — text, image, video, album, or
  `custom(kind:payload:)` drawn by your `messageContentRenderer`), the
  `MessageComposer` with `ComposerAccessories`, the `ConversationTitle`;
  `MacConversationTitlebar` puts the title in the Mac's titlebar.
- **AgentUI** — `AgentView`, the agent's chat page: the `TranscriptView`
  (user and assistant bubbles, tool-call rows, an empty state, and one
  status row at the bottom that is always there) over the `AgentComposer`
  (attachments, a growing field, the app's pills and buttons, send or stop,
  and a spinner while a message is sending). Ported from Shaker,
  Isomer's example app; Visor drives it from a remote Claude Code or Codex session.
- **MarkdownViews** — `MarkdownText`, Markdown as SwiftUI text:
  paragraphs with inline styles, headings, bulleted and numbered lists,
  quotes, fenced code that wraps, and tables. AgentUI's messages use it,
  and any app can (a pull request's description, release notes);
  AgentUI re-exports it. Selecting its words is the caller's
  (`.textSelection`). `MarkdownPreview` is the same reading as one
  text for a list's row: inline styles kept, blocks flattened to their
  words a line each, links plain.
- **NavigationUI** — `SplitView` (sidebar, detail, inspector; the app's
  column bindings), `InspectorView` (a pane's frame with the X),
  `adaptiveInspector(isPresented:compact:)` (an inspector, or a sheet on a
  phone), `EmptyDetail`, and the app's Settings: `SettingsInspectorButton`
  (a navigation-bar "Settings" with a gear, toggling `isPresented`) and
  `settingsInspector` (the trailing inspector in two columns, a sheet with
  Done in one), at one of two places on a Mac:
  `settingsInspector(isPresented:attachedTo:settings:)`, attached on the
  detail column and on the whole split view, takes the detail column on a
  Mac and the split view elsewhere (0.48's rule, restored in 0.50); and
  `settingsInspector(isPresented:settings:)`, attached once, takes the whole
  split view everywhere: the one for a detail whose stack's root changes
  with the selection, which an inspector in the detail column can loop on a
  Mac (Applications), though on the whole split view a window must hold
  the sidebar's ideal width, the detail's minimum and the inspector's 320
  or the columns clip (Issues, 9 Nov 2026). `SettingsInspectorPlacement`
  says which fits when.
  The standalone tab apps (Visor, Issues,
  Reviews, Applications, Monitor) each take `settingsPresented:
  Binding<Bool>` on their top-level view and show Settings this way, the
  view Shireworks embeds as one tab. The button is the only way to Settings:
  no shortcut, here or in Shireworks (Logan, 9 Nov 2026).

InboxUI and MessagesUI re-export **MessagesCore**: the model values
(`ConversationSummary`, `MessageItem`, `MessageContent`), `MessagesTheme`
(`.messagesTheme(_:)`), `Avatar`, `MessagesTime`, and the native styles.

## Examples

`Examples/AgentUIExamples.xcodeproj` has four examples, each for iOS and macOS:
StackExample (a NavigationStack: inbox pushes thread), SplitExample
(Messages' split view with the inspector and the Mac's titlebar title),
TabbedExample (messages as one tab, a stack on a phone and a split view
wider), and AgentExample (`AgentView` on a fake agent). ThreadCheck, on iOS
alone, checks that AgentUI's thread stays where it is being read. See
Examples/README.md.

## Platforms

iOS 18 and macOS 15 are built and tested here. tvOS and watchOS are not
supported: the layout leans on NavigationSplitView, inspectors and
keyboard-driven composers that do not exist there. Non-Apple platforms
build when a `SwiftUI` module of the same API is on the search path.

## Consumers

[Visor](https://github.com/AttilaTheFun/visor) uses AgentUI and
NavigationUI, pinning this repo by version through
rules_swift_package_manager. InboxUI and MessagesUI serve messaging apps;
any SwiftPM or Bazel project can depend on the products it needs.

## License

Apache 2.0; see LICENSE.
