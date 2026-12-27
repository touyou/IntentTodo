# Feedback channels

Which surface shows what is in the table in `SKILL.md`. The short version: return a dialog, a value and (where it helps) a snippet for Siri, Spotlight and Shortcuts; widgets, controls and Live Activities answer by updating themselves [Apple: Displaying static and interactive snippets].

## Routing rules

- **Siri / Shortcuts is the primary surface** → return a dialog, optionally a snippet. Write it as a sentence someone is happy to hear aloud.
- **Control Center is the primary surface** → the feedback is the **control redrawing itself** when `perform()` returns [Apple]. 
- **Widget / app button** → the surface already updates. Nothing extra.
- **Live Activity** → update or end the activity itself; notify only on terminal states.

`perform()` cannot see the caller (`systemContext` has `currentMode`, `isVoiceOnly`, `locale` and `preciseTimestamp`, no invocation source), so decide this when you design the intent.

### What a control offers

1. **Automatic reload after `perform()` returns** — "the system automatically reloads it when the control's app intent's `perform()` function returns" [Apple].
2. **`controlWidgetStatus(_:)`** — transient status text in Control Center. Apple: "Use status text sparingly and only in situations where important information isn't conveyed by the control." If the toggle state or the count already says it, this is noise.
3. **`controlWidgetActionHint(_:)`** — the Action button hint. Verb-first ("Complete Todo").

**Notify on failure only.** A failed control action redraws in the previous state, which is indistinguishable from "nothing happened". Success needs no notification: it would double up with the redraw and linger in Notification Center.

```swift
do {
    try todoService.setCompletion(todoId: todoId, isCompleted: value)
} catch {
    ControlNotificationHelper.sendErrorNotification(
        message: "Couldn't update the todo. Open the app to retry.",
        todoId: todoId          // attaches appEntityIdentifiers — see below
    )
    throw error
}
```

In a `ControlValueProvider`, **throw** rather than notify: "You can also throw an error to tell the system that the state couldn't be computed" [Apple: wwdc2024-10157 10:26]. Collapsing an error to `try? … ?? 0` reads as "all done" or "nothing due".

If the point is to *read* something, Siri, Spotlight or a widget fits better than a control. Send the person to the right screen with a `.foreground(.immediate)` launch intent.

## When a notification is the only channel

When a notification is the *sole* feedback path (as it is for controls), a person who declined notifications gets nothing at all — and `UNUserNotificationCenter.add` **returns no error** when authorisation is missing. Two halves to the fix:

1. Check `authorizationStatus` before sending.
2. If you could not send, **record the miss** somewhere durable, and have the app surface it later ("Notifications are off, so Control Center actions can't report failures") with a link to Settings. Clear the record once shown.

The same applies to a Live Activity that is disabled in Settings: the code path succeeds, the person sees nothing.

## Writing dialogs

```swift
return .result(value: entity, dialog: "Added \(title).")
```

`IntentDialog(full:supporting:)` splits voice-only from visual-accompanied [Apple: wwdc2026-343 2:45]:

- `full` — self-contained, for a screenless context. "You have 4 pending todos."
- `supporting` — a short line next to the returned value on screen. "4 pending."

```swift
return .result(
    value: entities,
    dialog: IntentDialog(
        full: "You have \(entities.count) incomplete todos.",
        supporting: "Here are your incomplete todos."
    )
)
```

Avoid: `"Success"` (says nothing), error text with implementation detail, and multi-paragraph dialogs (Siri trails off, Shortcuts truncates).

**Let the translation do the grammar.** `"\(noun)s"`, `count == 1 ? "is" : "are"` and the like put English into a `%@` that translators cannot reach — the translated sentence keeps an English fragment. Let inflection do it: `"You have ^[\(pending) pending todo](inflect: true)."` See `app-intents-localization`.

Return `ReturnsValue<T>` alongside the dialog so the next Shortcuts step can chain on it.

## Notifications that carry context

Attach the entity so Siri understands what a notification is about even off-screen:

```swift
let content = UNMutableNotificationContent()
content.title = "Couldn't update the todo"
content.appEntityIdentifiers = [EntityIdentifier(for: TodoAppEntity.self, identifier: todoId)]
```

[Apple: wwdc2026-343, iOS 27, `import AppIntents`]. **Persistent `AppEntity` only** — `TransientAppEntity` is not allowed here [Apple: wwdc2026-343 21:38].

## Rule of thumb

- If the action visibly changes a surface the person is already looking at, **that is the feedback**.
- If it was fired from a glance surface, the surface's own update is the feedback.
- If it was purely spoken, the dialog is the entire experience. Make it short and grammatical.
