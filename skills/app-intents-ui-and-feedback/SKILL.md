---
name: app-intents-ui-and-feedback
description: Run App Intents from your own app's UI and tell the person what happened. Use when wiring a SwiftUI button to an intent, when tapping a button does nothing at all and no error appears, when a confirmation prompt never shows up, when you want an intent to navigate somewhere or open a specific screen (including from a cold launch), when you need Siri to say something back or read a result aloud, when you want to show a small interactive result view (a snippet), when you want to design the card Siri shows for one of your items (CardSnippet, 27.3+), when a notification never arrives, or when an action clearly succeeded but nothing visible changed on screen or in Control Center.
license: MIT
---

# UI integration and feedback

How the app's own UI triggers intents, how intents drive navigation, and how the person finds out what happened.

Assumes the rules in `app-intents-centric-design`.

## `Button(intent:)` is the execution path

```swift
import AppIntents   // required for Button(intent:)

Button(intent: ToggleTodoCompletionIntent(todo: entity)) {
    Label("Complete", systemImage: "checkmark.circle")
}

Button(role: .destructive, intent: DeleteTodoImmediatelyIntent(todo: entity)) {
    Label("Delete", systemImage: "trash")
}
```

Same execution path as Siri and Shortcuts, no boilerplate, no duplicated logic.

**Argument order: `role` comes first**: `Button(role:intent:)`.

## Diagnose a button that silently does nothing

Start with these; then look at entity resolution, thrown errors and the process that ran it.

| Check | Symptom | Fix |
|---|---|---|
| Are you calling `perform()` yourself? | crash or trap, sometimes swallowed by `try?` | use `Button(intent:)`, which injects `@Dependency` |
| Does the intent wait for an answer from the person? | — | your UI already has the person's attention: ask there, then run the intent — see below |
| Is the dependency registered in the process that ran it? | nothing; `Failed to retrieve dependency of type X.` on stderr | `app-intents-execution-and-processes` |

### Running an intent from code

```swift
// In a view: the system dispatches it and injects @Dependency
Button(intent: AddTodoIntent(title: t)) { … }

// Where there is no button: runs it after resolving its parameters, and can donate it
try await AddTodoIntent(title: t)(donate: true)
```

[Apple: `callAsFunction(donate:)`, "Runs the intent's action after resolving any parameters"]. A direct `perform()` call skips both, so `@Dependency` has no value there; `audit_intents.py` points it out (`manual-perform`).

If two callers need the same logic and only one of them is an intent, **both call the service** — that is what the service layer is for.

### Confirm where the person is

When Siri or Shortcuts runs the action, the intent asks with `requestConfirmation` or `requestChoice`. When the action starts from a button in your own UI, SwiftUI asks and the button runs an intent that goes straight ahead, so the person is asked once.

```swift
// Siri / Shortcuts: the intent asks.
public struct DeleteTodoIntent: AppIntent {
    public func perform() async throws -> some IntentResult {
        try await requestConfirmation(dialog: IntentDialog("Delete “\(todo.title)”?"))
        try todoService.delete(todoId: todo.id)
        return .result()
    }
}

// Your UI: SwiftUI asks, then runs the version that acts at once (isDiscoverable = false).
.confirmationDialog("Delete this todo?", isPresented: $showingDelete) {
    Button(role: .destructive, intent: DeleteTodoImmediatelyIntent(todo: entity)) {
        Text("Delete")
    }
}
```

Details of the interactive APIs themselves are in `app-intents-parameters-and-prompts`.

## Feedback: each surface has its own

Return everything useful from `perform()`, and let the surface use the part it is made for.

| Caller | `.result(dialog:)` | `snippetIntent:` | What else the person sees |
|---|---|---|---|
| Siri | spoken / shown | shown | — |
| Spotlight, Shortcuts | shown | shown | — |
| App UI `Button(intent:)` | — | — | your screen updates |
| Widget `Button(intent:)` / `Toggle` | — | — | the timeline reloads after the action |
| Control Center | — | — | the control redraws, plus status text |
| Live Activity button | — | — | the activity updates |

[Apple: Visual presentation; Displaying static and interactive snippets; Adding interactivity to widgets and Live Activities]. When Siri AI runs your intent, it can answer in its own words instead of showing the dialog or snippet [Apple: Displaying static and interactive snippets], so return a value it can read too (`ReturnsValue`).

Routing rules:

- **Siri / Shortcuts is the primary surface** → return a dialog, optionally a snippet. Write it as a sentence someone is happy to hear aloud.
- **Control Center is the primary surface** → the feedback is the **control redrawing itself** when `perform()` returns [Apple]. An intent that also returns a dialog for Siri can stay as it is. Send a notification when the action fails (`app-intents-system-surfaces`).
- **Widget / app button** → the surface already updates. Nothing extra.
- **Live Activity** → update or end the activity itself; notify only on terminal states.

`perform()` does not know its caller, so one result serves them all. Make sure a failure reaches the person on every surface: throw a readable error, and add a notification where a control or widget is the only thing on screen.

Dialog writing, control status text and notification context: [feedback-channels](references/feedback-channels.md).

## Fast decisions

| Goal | Use | Instead of |
|---|---|---|
| Element that only opens the app (widget, Live Activity) | `Link(destination:)` / `widgetURL(_:)` | `Button(intent:)` — Apple: an interaction "should do more than open the app" |
| Element that acts | `Button(intent:)` | calling `perform()` |
| Confirm before a destructive action, in the app | SwiftUI `.confirmationDialog`, then an intent that acts at once | asking twice |
| Confirm before a destructive action, via Siri | `requestConfirmation` inside `perform()` | a SwiftUI sheet |
| Navigate somewhere after an intent runs | `onAppIntentExecution` (iOS, visionOS), or `@Dependency` on a navigation model (every platform) | a custom notification or URL |
| Show a result the person can act on | `snippetIntent:` returning a `SnippetIntent` | a dialog with a long sentence |
| Design how one of your items looks wherever Siri shows it (27.3+) | `SnippetRepresentableEntity` + `CardSnippet` on the entity. App Store users see it for schema entities; for others, also return a `SnippetIntent` from a "Show …" intent | a `SnippetIntent` alone, which covers one action's result |
| Open an entity from anywhere | `OpenIntent` | a custom URL scheme |
| Close the sheet an intent was submitted from | write dismissal state in `perform()` | `dismiss()` in the button action — it fires even when the intent fails |

## References

| File | Covers |
|---|---|
| [ui-integration](references/ui-integration.md) | `Button(intent:)` rules, intent → UI navigation, the pending-value handshake, `onAppIntentExecution` vs `@Dependency`, view structure |
| [feedback-channels](references/feedback-channels.md) | routing, control status text, writing dialogs, notifications that carry context |
| [snippets](references/snippets.md) | `SnippetIntent` vs an entity's `CardSnippet`, buttons inside a snippet, re-running on every press, where snippets appear |
| [templates](references/templates.md) | navigation intent (cold-start safe), confirmation pair, snippet |
