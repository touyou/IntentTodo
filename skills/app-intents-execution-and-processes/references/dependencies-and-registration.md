# Dependencies and registration

`AppDependencyManager.shared` is **per process**. Anything an intent resolves with `@Dependency` must have been registered in the process that executes it.

## Register at every entry point

An intent that cannot resolve a dependency writes `Failed to retrieve dependency of type X.` to stderr and **the run fails**. From a `Button(intent:)` that looks like a button that does nothing.

So **register everything that any intent in the linked package might need**, at every entry point: the same intents are present in every target that links it, the watch app included.

## Register synchronously

```swift
@main
struct MyApp: App {
    let modelContainer: ModelContainer
    @State private var navigation: NavigationModel

    init() {
        do {
            let container = try SharedModelContainer.createContainer()
            modelContainer = container
            AppDependencyManager.shared.add(dependency: container)

            let todoService = TodoService.swiftDataBacked(container: container)
            AppDependencyManager.shared.add(dependency: todoService)

            // Entities cannot use @Dependency — give them an ambient store instead.
            MainActor.assumeIsolated { TodoEntityStore.register(container: container) }
        } catch {
            // Log before dying: a bare `try!` turns a store or migration failure into a
            // crash report that names neither.
            logger.critical("ModelContainer init failed: \(String(reflecting: error))")
            fatalError("Could not create ModelContainer: \(String(reflecting: error))")
        }

        let navigation = NavigationModel()
        self.navigation = navigation
        AppDependencyManager.shared.add(dependency: navigation)
    }
}
```

**Pass a local rather than `self.x`.** `add(dependency:)` takes an escaping, nonisolated `@autoclosure`, so `AppDependencyManager.shared.add(dependency: self.container)` inside `App.init()` captures `self` before every stored property is set and fails to compile. Build the value into a local, assign it, then register the local, as above.

**Register directly in `init()`, not in a `Task`.** `perform()` can start before a task completes, and the dependency would then be missing on some runs.

```swift
@main
struct MyWidgetBundle: WidgetBundle {
    init() {
        AppDependencyManager.shared.add(dependency: sharedWidgetModelContainer)
        MainActor.assumeIsolated {
            AppDependencyManager.shared.add(
                dependency: TodoService.swiftDataBacked(container: sharedWidgetModelContainer)
            )
            TodoEntityStore.register(container: sharedWidgetModelContainer)   // separate registration!
        }
    }
    var body: some Widget { /* … */ }
}
```

Two details:

- **`MainActor.assumeIsolated`** — `WidgetBundle.init()` is not main-actor annotated, but `@MainActor` services must be built there.
- **`@Dependency` and the ambient store are two different registrations.** A snippet or a deferred property that reads the ambient store needs the second one.

The Live Activity extension needs no registration of its own: it renders, and intent execution hops to the app.

**Why register the service in the widget extension at all, if every writing intent is pinned to `[.main]`?** Because read-only intents, entity resolution during timeline rendering, and snippet bodies all run there.

## What can and cannot use `@Dependency`

| Type | `@Dependency` | Workaround |
|---|---|---|
| `AppIntent` (incl. `SnippetIntent`, `SetValueIntent`) | ✅ | — |
| `EntityQuery` and friends | ✅ | — |
| `IntentValueQuery` | ✅ (`_SupportsAppDependencies`) | — |
| **`AppEntity` / `TransientAppEntity`** | ❌ `Unknown attribute 'Dependency'` | ambient `@MainActor enum` store, registered per process |

Apple is explicit that dependency injection exists to pass data from the app to an **intent** [Apple]. Entity property getters (`@DeferredProperty`) therefore read an ambient store — Apple's own samples use the same ambient-`modelData` shape.

```swift
@MainActor
public enum TodoEntityStore {
    private static var container: ModelContainer?
    public static func register(container: ModelContainer) { Self.container = container }
    static func progress(for id: String) throws -> Double { /* read via container */ }
}
```

Register it **in every process**, like the dependencies.

## Service-as-dependency

One `@MainActor final class` per domain, holding the repository. Intents call it; they never touch SwiftData themselves.

```swift
@MainActor
public final class TodoService {
    private let repository: any TodoRepositoryProtocol
    public init(repository: any TodoRepositoryProtocol) { self.repository = repository }

    public static func swiftDataBacked(container: ModelContainer) -> TodoService {
        TodoService(repository: SwiftDataTodoRepository(modelContext: container.mainContext))
    }

    public func toggleCompletion(todoId: String) throws -> TodoToggleResult {
        defer { Self.dataDidChange() }     // no intent can forget it
        // …
    }
}
```

In the app, use `container.mainContext`, not a fresh `ModelContext(container)` per call — a new context does not see unsaved state from the other one. A widget extension that only reads can fetch with a fresh context, so that each timeline starts from what the app saved.

This replaces `MyRouter.shared` / `Dependencies.shared` singletons, which are a separate instance in each process and hard to substitute in tests. Service responsibilities and the post-mutation hook are in `app-intents-centric-design`.

`TodoService`, `ModelContainer` and `@Observable @MainActor` classes all satisfy the `Sendable` requirement, so they can be shared through `@Dependency` without ceremony.

## Prefer adding a service method over putting a fetch in an intent

An intent that wants "the most urgent incomplete item, toggled" should call one service method, not fetch-then-mutate inside `perform()`. Keeping SwiftData calls out of intents is what makes them retriable and testable — and `audit_intents.py` flags the violation (`swiftdata-in-intent`).
