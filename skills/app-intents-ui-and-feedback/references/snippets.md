# Snippets

Two kinds, and they answer different questions:

| | Shows | Attached to | From |
|---|---|---|---|
| **`SnippetIntent`** | the outcome of one action | the intent's result (`snippetIntent:`) | iOS 26 |
| **`CardSnippet`** | one of your items, wherever the system shows it | the entity (`SnippetRepresentableEntity`) | 27.3 |

## The result of an action: `SnippetIntent`

A `SnippetIntent` returns SwiftUI; the host intent attaches it. This is how a Siri or Spotlight result becomes something the person can act on rather than just read.

```swift
public struct TodoCardSnippetIntent: SnippetIntent {
    public static let title: LocalizedStringResource = "Todo card"

    @Parameter(title: "Todo") public var todo: TodoAppEntity
    @Dependency var todoService: TodoService
    public init() {}
    public init(todo: TodoAppEntity) { self.todo = todo }

    @MainActor
    public func perform() async throws -> some IntentResult & ShowsSnippetView {
        let current = try todoService.entity(id: todo.id)     // re-read every time
        return .result(view: TodoCard(todo: current))
    }
}

// Host intent: the result type is ShowsSnippetIntent, not ShowsSnippetView.
func perform() async throws -> some IntentResult & ReturnsValue<TodoAppEntity> & ProvidesDialog & ShowsSnippetIntent {
    .result(value: todo, dialog: "Here is \(todo.title).", snippetIntent: TodoCardSnippetIntent(todo: todo))
}
```

`SnippetIntent` requires `perform()` to return a `ShowsSnippetView` result, and the intent that attaches it returns `ShowsSnippetIntent` [Apple]. Parameters are optional: a summary needs none, a card for one item takes the entity. Buttons and toggles in the view are initialized with an intent, as in a widget. A snippet intent is an intent like any other: people can use it in their own shortcuts, and you can reuse it [Apple: Displaying static and interactive snippets]. Set `isDiscoverable = false` when it only makes sense as part of another result.

Rules that decide whether it works:

- **Buttons inside a snippet run intents with `Button(intent:)`**, like a widget. A button can start an intent that asks for confirmation with a second snippet, using `requestConfirmation(…snippetIntent:)` [Apple: Displaying static and interactive snippets].
- **Every button press re-runs the whole `SnippetIntent`**, so `perform()` must re-fetch current state rather than close over a stale snapshot. 
- **Snippets appear in Siri, Spotlight and Shortcuts** [Apple]. When Siri AI runs the intent, it can answer without the snippet, so return a value as well.
- **Read shared state through what each process has registered**: the snippet can run in the widget extension too, so register its store there (`app-intents-execution-and-processes`).

## An item's own card: `SnippetRepresentableEntity` (27.3+)

By default Siri shows an entity as its `DisplayRepresentation`: a title, a subtitle and an image, in a layout you do not control. A card snippet replaces that with a SwiftUI view in Siri responses and conversation transcripts [Apple: Presenting an entity as a card snippet].

```swift
@available(iOS 27.3, macOS 27.3, watchOS 27.3, tvOS 27.3, visionOS 27.3, *)
extension RecipeEntity: SnippetRepresentableEntity {
    static var snippet: some EntitySnippetContent<RecipeEntity> {
        CardSnippet(supportedFamilies: [.standard]) { recipe, context in
            RecipeCard(recipe: recipe, family: context.family)
        }
    }
}
```

The type is new in the 27.3 SDK, so the file needs Xcode 27.3 or later.

- **The card is a picture taken in advance.** The system renders it into an archive and can show it while the app is not running. Have everything ready in the entity's properties before the closure returns; `AsyncImage`, a later `@State` change or an async fetch shows up stale or missing [Apple].
- **Keep `displayRepresentation` good.** The system falls back to it for every family you do not list. `.standard` is the full-size card on iPhone and iPad, `.compact` is for places with little room such as Apple Watch [Apple]. List a family only when the layout fits it.
- **Controls run intents**, as in a widget: `Button(intent:)` or `Toggle`. After the intent runs, the system makes a new card, so the intent updates the item and returns the updated entity [Apple]. Give an icon-only button a title anyway; VoiceOver reads it.
- **Tapping the card opens the app**, or runs your `OpenIntent` (`.system.open`) for that entity if there is one [Apple].
- **Show only what can appear outside the app.** The card can surface in a conversation transcript. Leave private values off the card (`app-intents-entities-and-search`).
- **Custom background:** `containerBackground(_:for: .cardSnippet)`. `contentMarginsDisabled(_:)` on the snippet removes the default margins [Apple].

**Which entities get it:** Apple describes cards for entities that conform to an app schema. For other entities, Siri shows cards as part of the Siri AI Developer Preview, so not in App Store builds (`app-intents-system-surfaces`) [Apple: App Intents updates, December 2026; Siri AI Developer Preview]. The API itself carries no such limit, so nothing fails; the card is simply not shown. To show your own design to App Store users, return a `SnippetIntent` from an intent such as "Show trip": it covers that action's result, not every place Siri mentions the item.

## When a snippet is the wrong answer

- The person only needs to *hear* it → dialog alone.
- The action needs a full screen → `.foreground(.immediate)` and navigate.
- The action runs from a control → the control's redraw is the feedback.
- The snippet would need to be scrollable or paginated → that is a screen.

## Design

Apple's snippet guidance [wwdc2025-281] amounts to: one clear piece of information, at most a couple of actions, and no state the person has to track across presses. Because each press re-runs the intent, a snippet is best thought of as a *view of current truth with buttons*, not a small stateful app.
