# Actions and intents

Picking the smallest useful set of `AppIntent` types, and knowing when *not* to split one. For the *noun* side — entities, queries, `AppEnum` — see `app-intents-entities-and-search`.

## The verb–noun rule

Write every use case as a sentence: **"*\<who\>* can *\<verb\>* *\<noun\>*"**.

- The verb is an `AppIntent` candidate.
- The noun is an `AppEntity` candidate.
- "*who*" is rarely system-facing — usually the signed-in user, implicit.

| Use-case sentence | Intent | Entity |
|---|---|---|
| User can **add** a **todo** | `AddTodoIntent` | none needed (input is `String`) |
| User can **toggle completion** on a **todo** | `ToggleTodoCompletionIntent` | `TodoAppEntity` |
| User can **filter** todos by **category** | `ShowTodosIntent(filter:)` | `CategoryAppEntity` |

If a sentence has no clear verb, it is a screen, not an action. Drop it from the first pass.

## One action, one intent

**The same action uses the same intent no matter who calls it.** A Live Activity button and Siri both call `ToggleTodoCompletionIntent(todo:)`. If the caller only holds an id and a title, build a partial entity and pass it — the system re-resolves it from the id through `EntityQuery.entities(for:)` before `perform()` runs. [Apple: wwdc2026-345 7:37 — entity resolution happens before execution]

```swift
// Live Activity view — the activity only knows id + title, and that is enough.
let entity = TodoAppEntity(id: context.attributes.todoId, title: context.state.title)
Button(intent: ToggleTodoCompletionIntent(todo: entity)) {
    Label("Complete", systemImage: "checkmark.circle.fill")
}
```

It works from a cold start too: a Live Activity button runs its `LiveActivityIntent` in the app's process [Apple: LiveActivityIntent], and the entity is resolved there.

### When two intents are right

Split on **behaviour**, not on which surface calls you.

| Pair | Why they are different actions |
|---|---|
| `SnoozeTodoIntent` / `QuickSnoozeTodoIntent` | The first asks how long with `requestChoice`. The second applies a fixed 30 minutes, for a one-tap button on a Live Activity. |
| `DeleteTodoIntent` / `DeleteTodoImmediatelyIntent` | The first confirms with `requestConfirmation`. The second runs after the app's own `.confirmationDialog`, so the person is asked once. |
| `ToggleTodoCompletionIntent` / `SetTodoCompletionIntent` | Toggle vs absolute set. `ControlWidgetToggle` hands you the destination state via `SetValueIntent`. |

An intent that exists only for one button gets `isDiscoverable = false` and stays out of App Shortcuts. The asking half is in `app-intents-parameters-and-prompts`.

### Merge intents that differ only by a value

Prefer a parameter over a new type: `ShowTodosIntent(filter: TodoFilterType)` beats four `ShowXTodosIntent` types, and it protects the 10-slot App Shortcut budget (`app-intents-system-surfaces`).

The merged parameter must then appear in `parameterSummary`, so that Shortcuts users can choose the value (`app-intents-parameters-and-prompts`).

## Retiring an intent

A shortcut someone built keeps a reference to your intent **type**, so deleting the type breaks their automation silently. `DeprecatedAppIntent` marks the action as retired and names its `ReplacementIntent`, so the system can tell them what to use instead. [Apple: app-intent-types]

Same discipline as `AppEnum` raw values (`app-intents-entities-and-search`): the public surface is a contract with the user's automations, not just with the compiler.

## Naming

- Intents: imperative verb + object + `Intent` — `AddTodoIntent`, `ToggleFavoriteIntent`, `SnoozeTodoIntent`.
- Entities: noun + `AppEntity` — `TodoAppEntity`, `CategoryAppEntity`.
- Enums: domain noun — `TodoSortOrder`, `AppScreenTarget`.
- One-tap versions: name the behaviour, not the caller — `QuickSnoozeTodoIntent`, `DeleteTodoImmediatelyIntent`. The caller is not the difference, so a name like `…FromWidgetIntent` says too little.

Consistent naming makes the Shortcuts gallery and Siri training data legible without extra annotation.
