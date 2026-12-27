# UI integration

## Intent → UI navigation

Two patterns. Pick by platform and by where you want the navigation code to live.

| Pattern | Who knows whom | Notes |
|---|---|---|
| `@Dependency var navigationModel` written in `perform()` | the intent knows app state | works on every platform |
| `.onAppIntentExecution(MyIntent.self)` on a `Scene` | the app knows the intent | declarative, iOS/visionOS only |

### `@Dependency` + a navigation model

```swift
@MainActor @Observable
public final class NavigationModel {
    public var showingAddTodo = false
    public var pendingFilter: TodoFilterType?
    public var pendingSearchText: String?
    public init() {}
}

struct LaunchAppIntent: AppIntent {
    static let supportedModes: IntentModes = [.foreground(.immediate)]
    @Dependency var navigationModel: NavigationModel

    @MainActor
    func perform() async throws -> some IntentResult {
        navigationModel.showAddTodo()
        return .result()
    }
}
```

`perform()` runs in the intent's own context, so it can write before any scene exists; the `@Observable` change is picked up when the scene appears. Register the *same* instance in `AppDependencyManager` and pass it to views via `.environment()`.

#### Pending-value handshake

For "open **in this state**", write a `pending…` value, let the view transfer it into its own state, then clear it. Handling both `.onChange` and `.onAppear` is what makes cold start reliable — the intent may run before the view exists.

```swift
.onChange(of: navigationModel.pendingFilter) { _, new in applyPendingFilter(new) }
.onAppear { applyPendingFilter(navigationModel.pendingFilter) }

private func applyPendingFilter(_ filter: TodoFilterType?) {
    guard let filter else { return }
    viewModel.filter = TodoFilter(filter)
    navigationModel.pendingFilter = nil      // always clear, or it reapplies
}
```

> Adding a case to the target enum is only half the work. Write the matching state in `perform()`'s `switch` too, so that "show my favourites" opens the filtered list.

#### Dismissal belongs to `perform()` too

A sheet whose submit button runs `AddTodoIntent` should be closed by the intent (`navigationModel.dismissAddSheet()`), not by a `dismiss()` in the button's action. A `dismiss()` alongside `Button(intent:)` runs whether the intent succeeded or not, so a validation failure closes the sheet and looks like a successful save.

One rule to keep: **intent completion is what closes the sheet**, one-to-one.

### `onAppIntentExecution` — iOS/visionOS only

```swift
struct ShowTodoDetailIntent: TargetContentProvidingIntent {   // already an AppIntent
    @Parameter(title: "Todo") var todo: TodoAppEntity
    func perform() async throws -> some IntentResult { .result() }
}

WindowGroup { RootView() }
    .onAppIntentExecution(ShowTodoDetailIntent.self) { intent in
        navigation.path.append(.todo(intent.todo.id))
    }
```

Worth knowing:

- **The closure runs *before* `perform()`.** "If the app intent implements a `perform()` method, it will be called after the action closure." [Apple] So navigate in one of the two places.
- **It is for iOS, iPadOS, tvOS and visionOS** [Apple: TargetContentProvidingIntent]. In shared code, guard with `os()`, as below; macOS and watchOS use the navigation model.

```swift
#if os(iOS) || os(visionOS)
extension LaunchAppIntent: TargetContentProvidingIntent {}
#endif
```

`AppIntentSceneDelegate` gives the same hook at scene level, which is the right place when you need to pick *which window* handles the intent.

### `UISceneAppIntent` (multi-window)

`UISceneAppIntent` is for iOS, tvOS and visionOS [Apple] and can live in a Swift package. Guard it like this in shared code:

```swift
#if canImport(_AppIntents_UIKit) && !os(watchOS)
```

## Telling the person the shortcuts exist

Two system views, and neither belongs everywhere:

- **`SiriTipView`** — a dismissible tip for one shortcut. Show it contextually and let it stay dismissed; a permanently mounted tip is chrome the person cannot remove.
- **`ShortcutsLink`** — sends the person to your shortcuts in the Shortcuts app. This belongs in settings or an "about" area, not in the main flow.

## Destructive commands that cannot take an intent

macOS `.onDeleteCommand` (and any other closure-only hook) cannot be a `Button(intent:)`. Store the target in `@State`, present `.confirmationDialog(_:item:)`, and let the dialog's `Button(role: .destructive, intent: DeleteIntent(...))` perform it. The Delete key, the row's context menu and the menu command then converge on one confirmation and one intent.

## View structure

- Extract sections into `private struct: View`, not computed `some View` properties. A computed property is not a diffing unit, so the parent `body` re-evaluates wholesale.
- Use `@Observable` classes on `@MainActor`.
- Business logic (CRUD, search execution) belongs to intents/service. View models hold **UI** state only: filter, sort order, search text.
- Share derived domain logic (a "due soon / overdue" rule, say) as a `Domain` value type rather than reimplementing thresholds per platform.
- UI copy in a Swift package needs the package's own catalog and accessor, or it is never extracted (`app-intents-localization`).
