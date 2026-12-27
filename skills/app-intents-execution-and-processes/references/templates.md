# Templates — entry points and packaging

## App entry point

```swift
@main
struct MyApp: App {
    #if os(iOS) || os(visionOS)
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    #elseif os(macOS)
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) var appDelegate
    #endif

    let modelContainer: ModelContainer
    @State private var navigationModel: NavigationModel

    init() {
        do {
            // `createContainer(migrationPlan:)` is the App Group container template at the
            // bottom of this file. Only the APP passes a plan — an extension that also
            // carries one can start migrating the shared store concurrently (see packaging.md).
            let container = try SharedModelContainer.createContainer(
                migrationPlan: TodoMigrationPlan.self)
            modelContainer = container
            AppDependencyManager.shared.add(dependency: container)

            // Entities can't use @Dependency — ambient store, registered per process.
            MainActor.assumeIsolated { TodoEntityStore.register(container: container) }

            let todoService = TodoService.swiftDataBacked(container: container)
            AppDependencyManager.shared.add(dependency: todoService)

            Task(priority: .utility) { await todoService.indexAllForSpotlight() }
        } catch {
            // There is no usable app without a store, so this does end the process — but
            // log the real error first. A bare `try!` gives you a crash report that says
            // only "unexpectedly found nil", which is the least useful possible signal
            // for a store or migration failure.
            logger.critical("ModelContainer init failed: \(String(reflecting: error))")
            fatalError("Could not create ModelContainer: \(String(reflecting: error))")
        }

        let navigation = NavigationModel()
        self.navigationModel = navigation
        AppDependencyManager.shared.add(dependency: navigation)   // intents
        #if os(iOS) || os(visionOS) || os(macOS)
        MainActor.assumeIsolated { NotificationHandler.shared.navigationModel = navigation }
        #endif

        // Parameterised App Shortcut phrases do nothing until this has run once.
        AppShortcutParameterUpdater.registerAndPrime {
            MyAppShortcuts.updateAppShortcutParameters()
        }
    }

    var body: some Scene {
        WindowGroup { RootView().environment(navigationModel) }
            .modelContainer(modelContainer)
    }
}
```

Everything in `init()` is synchronous on purpose. Wrapping registration in `Task { @MainActor in … }` lets `perform()` start first and resolution fail intermittently.

The service tells the system when the entities behind a phrase change. If the service and the provider are in one module, call `MyAppShortcuts.updateAppShortcutParameters()` directly; otherwise this small type connects them:

```swift
// In the shared module. A service there cannot name the app's provider, so the app hands it in.
@MainActor
public enum AppShortcutParameterUpdater {
    private static var update: (() -> Void)?
    public static func registerAndPrime(_ update: @escaping () -> Void) {
        Self.update = update
        update()
    }
    /// Does nothing in a process that registered no provider, such as the widget extension.
    public static func notifyEntitiesChanged() { update?() }
}
```

## Widget bundle entry point

```swift
@main
struct MyWidgetBundle: WidgetBundle {
    init() {
        AppDependencyManager.shared.add(dependency: sharedWidgetModelContainer)
        MainActor.assumeIsolated {
            AppDependencyManager.shared.add(
                dependency: TodoService.swiftDataBacked(container: sharedWidgetModelContainer))
            TodoEntityStore.register(container: sharedWidgetModelContainer)
        }
    }

    var body: some Widget {
        MyHomeWidget()
        #if !os(visionOS)
        QuickAddControl()
        TodoCountControl()
        ToggleTodoControl()
        #endif
    }
}
```

Registered here for read-only intents, entity resolution during timeline rendering, and snippet bodies — writing intents are pinned to `[.main]` and never run in this process.

## `AppShortcutsProvider` — next to its intents, one per app

```swift
// MyAppShortcuts.swift, in the app, or `public` in the package that holds these intents
import AppIntents
import TodoAppIntents

struct MyAppShortcuts: AppShortcutsProvider {
    static var shortcutTileColor: ShortcutTileColor { .orange }

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddTodoIntent(),
            phrases: ["Add a todo in \(.applicationName)",
                      "Create a new todo in \(.applicationName)"],   // distinct verbs, not endings
            shortTitle: "Add Todo",
            systemImageName: "plus.circle"
        )
        AppShortcut(
            intent: ShowTodosIntent(),
            phrases: ["Show my todos in \(.applicationName)",        // keep one parameter-free phrase
                      "Show \(\.$filter) todos in \(.applicationName)"],   // AppEntity / AppEnum only
            shortTitle: "Show Todos",
            systemImageName: "list.bullet"
        )
    }
}
```

## App Group container

```swift
public enum SharedModelContainer {
    public static let appGroupIdentifier = "group.com.example.MyApp"

    /// The app passes a migration plan; extensions open the store without one.
    public static func createContainer(
        migrationPlan: (any SchemaMigrationPlan.Type)? = nil
    ) throws -> ModelContainer {
        // Do NOT fall back to a process-local store here. A container that "works" on a
        // different file is the worst outcome available: the widget renders and mutates
        // data the app never sees, and nothing reports a problem.
        guard let url = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) else {
            throw ConfigurationError.appGroupUnavailable(appGroupIdentifier)
        }
        let config = ModelConfiguration(schema: schema, url: url.appending(path: "MyApp.store"))
        return try ModelContainer(for: schema, migrationPlan: migrationPlan, configurations: [config])
    }

    /// Tests and previews ask for an ephemeral store explicitly, rather than getting one
    /// by accident from a missing entitlement.
    public static func createInMemoryContainer() throws -> ModelContainer {
        try ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
    }
}
```

Two caveats on the `nil` check:

- **`nil` is not a reliable "App Group is unavailable" signal.** On iOS a missing entitlement returns `nil`, but **on macOS a process without the entitlement still gets a path back** (`~/Library/Group Containers/<id>`) — it just cannot write there. So a non-`nil` URL does not prove the capability is configured; the failure surfaces later, at open time. Let that error propagate rather than catching it into a local store.
- Add the App Group capability to **every** target by hand in Xcode. watchOS is a different device and App Groups do not reach it at all — use CloudKit or Watch Connectivity.
