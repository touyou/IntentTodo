# Service layer and side effects

Making a mutation land everywhere, survive repetition, and not lie to the user.

## The service is the only place with persistence

One `@MainActor final class` per domain, holding the repository. Intents call it; they never touch SwiftData themselves.

| Concern | Intent | Service |
|---|---|---|
| Parameter declarations, parameter summary | ✅ | — |
| Dialog / notification text | ✅ | — |
| Input-only validation | ✅ | — |
| Validation that needs stored state | — | ✅ |
| Persistence | — | ✅ |
| Surface reload (`defer`) | — | ✅ |
| Spotlight indexing | — | ✅ |
| Navigation writes via `@Dependency` | ✅ | — |

The payoff: the service is unit-testable with a mock repository and no `AppDependencyManager`, and the intent file stays short enough to read in one screen.

In the process that writes, use `container.mainContext` rather than a fresh `ModelContext(container)` per call — a new context does not see unsaved state from the other one. An extension that only reads what the app wrote is the other case: fetch with a fresh context, so each read starts from the store.

This replaces `MyRouter.shared` / `Dependencies.shared` singletons, which are a separate instance in each process and hard to substitute in tests. Registration is per process: `app-intents-execution-and-processes`.

## Surface refresh is part of the action

**Home widgets and Control Center are separate APIs.** `WidgetCenter.shared.reloadAllTimelines()` refreshes widgets; `ControlCenter` refreshes controls. A control reloads by itself after its own action; when the data changes elsewhere, your app asks for the reload [Apple: Updating controls locally and remotely].

```swift
public enum WidgetReloader {
    public static func reloadAllWidgets() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #if !os(visionOS)                       // ControlCenter is unavailable on visionOS
        ControlCenter.shared.reloadAllControls()
        #endif
        #endif
    }
}
```

Call it **once per logical mutation**, from the service's `defer`, so no intent can forget:

```swift
public func toggleCompletion(todoId: String) throws -> TodoToggleResult {
    defer { WidgetReloader.reloadAllWidgets() }
    // …
}
```

If the same `defer` also has to notify the system that App Shortcut parameter values changed (`updateAppShortcutParameters()`), put that there too — one hook, everything downstream of a mutation.

### Is the manual reload always needed?

No — an intent invoked from a widget's own `Button(intent:)` gets an automatic timeline reload when `perform()` returns, and reloads initiated by an interaction are guaranteed [Apple: wwdc2023-10028 10:02, 13:47]. It *is* needed for every non-widget path: Siri, Shortcuts, app UI, notifications. Calling it unconditionally skips the case analysis; the duplicate reload costs nothing.

Other surfaces to refresh from the same place: Live Activities (`Activity.update` / `.end`), watch complications (WidgetKit reload), and the Spotlight index — on insert, delete and changes to indexed content. Determine that content from the entity’s `indexingKey:` mappings and `attributeSet`, not just its title.

## `perform()` is retriable — order the side effects

The system may restart `perform()`. Do irreversible work **last**, and never report success before the write lands.

1. Persist (truth of record).
2. Update navigation / Activity state.
3. Reload surfaces, update the index.
4. Build the dialog / notification.
5. Return.

Reloading before persisting produces a visible stale flash; building feedback before persisting risks announcing a write that then fails.

## Idempotency

Voice, automations and double taps all repeat. Design for it.

- **Toggles** are inherently non-idempotent — usually "toggle again" is the right semantics; if not, guard on state or a timestamp. For a control, use an absolute setter (`SetValueIntent`) instead, which is idempotent by construction.
- **Creates** should not silently de-duplicate: two "add milk" commands usually mean two items.
- **Deletes** should tolerate "already gone" and return success.

```swift
public func delete(todoId: String) throws {
    defer { WidgetReloader.reloadAllWidgets() }
    do { try repository.delete(id: todoId) }
    catch RepositoryError.notFound { return }   // idempotent
}
```

Deleting an entity should also drop its donations, or the system keeps suggesting an action it cannot perform:

```swift
_ = try? await IntentDonationManager.shared.deleteDonations(
    matching: .entityIdentifiers([EntityIdentifier(for: todo)])
)
```

## Undo for destructive actions

`UndoableIntent` buys the gesture people already know ("swipe left with three fingers to undo"). The system supplies "the most relevant undo manager through this property, even when those intents are run in your extensions", which keeps UI and intent undo in one stack. [Apple: wwdc2025-275 15:19–16:06]

The two details that decide whether undo is *real*:

```swift
@MainActor
func perform() async throws -> some IntentResult {
    // 1. Snapshot BEFORE mutating — afterwards the rows are gone, and a SwiftData
    //    @Model is neither readable nor Sendable, so it cannot be captured for undo.
    let snapshots = try entities.compactMap { try model.snapshot(id: $0.id) }
    for e in entities { try model.delete(e.id) }

    // 2. Restore with the SAME id, or Spotlight / donations / widget references
    //    all point at a different object than the "restored" one.
    //    Read undoManager once: every read opens an undo group (see below).
    if let undoManager {
        while undoManager.groupingLevel > 1 { undoManager.endUndoGrouping() }
        undoManager.registerUndo(withTarget: model) { manager in
            snapshots.forEach { try? manager.restore($0) }
        }
        undoManager.setActionName(
            String(localized: "Delete ^[\(entities.count) Todo](inflect: true)")
        )
    }
    return .result()
}
```

- `setActionName` is what the undo affordance says out loud; without it the gesture is unlabelled.
- Restore must be **idempotent** — the system may replay it.
- Undoing a *completion* is "set the previous value absolutely", not "toggle back".
- **`undoManager` is `nil` when the caller did not supply one** (a widget `Button(intent:)`, for instance). The registration becoming a no-op there is expected, not a bug to work around.
- If more than one code path deletes, put the registration in **one** registrar type. Then every delete path gets the same undo.
- **Close the group that reading `undoManager` opens.** On an iOS 27.3 simulator (measured 2026-12-29; Apple's documentation does not mention it) each read opened an undo group that nothing closed. `UndoManager.undo()` raises while more than one is open, so ⌘Z took the app down. Leave the outermost group alone: it is normally the one `groupsByEvent` opened, and the run loop raises at the end of the event if it is already gone. The loop above assumes your app holds no group of its own open; if it does, end one group per read instead. Check it again when the OS changes: once App Intents closes the group itself, ending it twice raises too. A UI test that runs the intent twice and undoes twice covers both, which a unit test cannot, because it never gets the system's undo manager.

Hard-deleting rows makes `UndoableIntent` a design change rather than a conformance: something has to be able to reconstruct the row under its original id.

## Donate what people do in your app

Donations teach the system which actions someone repeats, so that it can suggest them on the Lock Screen, in Siri Suggestions and in Search. Apple asks for one whenever someone performs an action in your app's interface: "Any time someone interacts with your app's interface, donate app intents for the actions they perform" [Apple: Donating your app's data and actions to the system].

The system already donates what Siri, Shortcuts and other system features run, so your donation covers the interface: "Restrict your donations to direct interactions with your app's interface, and not to interactions started by Siri or the Shortcuts app" [Apple: Donations and discovery].

| Where the action happens | How to donate |
|---|---|
| `Button(intent:)` in your app | nothing to add: the system runs the intent and records the tap itself [measured on iOS 27: one record per tap, with no `donate()` in the app] |
| code runs the intent, for example from a gesture | `try await intent(donate: true)`: runs it and donates it |
| a UI path calls the service directly, or only changes the view (a filter, a selection) | build the matching intent and call `donate()` next to the service call |
| you want the result included, or to know that it worked | `donate(result:)` or `IntentDonationManager.shared` |

Donate from the UI code rather than inside `perform()`: `perform()` runs for Siri and Shortcuts too, and `systemContext` does not name the caller. `audit`: `donate-inside-perform`

Fill in as many parameters as make sense and leave out private content: for a message, the recipients but not the text [Apple]. Custom wording for suggestions comes from `PredictableIntent`. A tap in a widget or control is run by the system, so leave donating it to the system.

When a donated action stops making sense, for example because the item was deleted, remove it with `deleteDonations(matching:)`, as in the delete example above.

## SwiftData + CloudKit constraints

[Apple: "Define a CloudKit compatible schema"]

- **`@Attribute(.unique)` is not enforced** — "CloudKit is unable to enforce the unique property option". `#Unique<T>` relies on the same mechanism. Enforce uniqueness in the service if you need it.
- **All relationships must be optional**; `.deny` delete rules are unsupported.
- **Every property needs a default or must be optional** (sync conflict handling). A new property with a default value also gets you a lightweight migration without a `VersionedSchema`.

Consequences at the intent boundary: do not expose a non-optional relationship on an entity when the model's is optional, and synthesise sane defaults rather than crashing on `nil`.

Two more SwiftData rules worth carrying:

- **No `didSet` on `@Model` properties.** Set derived values such as `modifiedAt` explicitly in the service, where every write passes.
- **`@Model` classes are not `Sendable`** (the macro adds an unavailable conformance). Keep the repository `@MainActor` rather than trying to cross actor boundaries with models.
### Migration belongs to the app

Several processes share the App Group store, and after an update a widget can run before the app does. Give the `SchemaMigrationPlan` to the app's container; extensions open the store without one, and show "open the app" if it is not ready yet [inferred].

## The `@Query` + `.onChange` foot-gun

Tempting, and broken:

```swift
// ❌ silently goes stale
.onChange(of: todoItems, initial: true) { viewModel.update(from: todoItems) }
```

`@Query` returns `[PersistentModel]` — an array of **classes**. Array equality is identity-based, so an in-place attribute change (toggling `isCompleted`, editing a title) leaves the array "equal", `.onChange` never fires, and the cached projection goes stale. Insertions and deletions *do* change identities, which is why the bug hides until someone edits in place.

Map in `body` instead — SwiftUI's dependency tracking re-evaluates on tracked-attribute changes, and mapping a few hundred items is cheap:

```swift
private var todos: [TodoAppEntity] {
    viewModel.filtered(todoItems.map(TodoAppEntity.init))
}
```

With thousands of rows, fix it properly: filter and sort in `@Query(filter:sort:)`, fetch a lightweight `struct` projection, or paginate. Do not reach for `.onChange` caching.
