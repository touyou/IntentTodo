// Registers user-facing intents as App Shortcuts so they appear in Siri,
// Shortcuts, and Spotlight. Intents marked `isDiscoverable = false` are not registered.
//
// Phrases embed a parameter where they can ("Complete \(\.$todo) in ..."), with the values
// coming from `TodoEntityQuery.suggestedEntities()`. Each shortcut also keeps one
// parameter-free phrase so Siri can ask which todo was meant.
//
// Parameterised phrases do not work until `updateAppShortcutParameters()` has run at least
// once; that call is wired to app launch and to `TodoService.dataDidChange()`.
//
// One provider per app, at most 10 shortcuts. A shortcut that is missing from Siri or the
// Shortcuts app does not fail the build: count `autoShortcuts` in the built app's
// `Metadata.appintents`.

import AppIntents
import TodoAppIntents

struct TodoAppShortcuts: AppShortcutsProvider {
    /// Background colour of the tiles in the Shortcuts app.
    static let shortcutTileColor: ShortcutTileColor = .teal

    static var appShortcuts: [AppShortcut] {
        // Create
        AppShortcut(
            intent: AddTodoIntent(),
            phrases: [
                "Add a todo in \(.applicationName)",
                "Create a new todo in \(.applicationName)",
                "New todo in \(.applicationName)"
            ],
            shortTitle: LocalizedStringResource("Add Todo"),
            systemImageName: "plus.circle"
        )

        // One shortcut rather than several, to stay well inside the ten-shortcut limit: the
        // filter is an `AppEnum`, so its values can be embedded in the phrases.
        //
        // No "Open <app>" phrase: this intent shows the list without opening the app, and
        // Siri opens an app by name on its own.
        AppShortcut(
            intent: ShowTodosIntent(),
            phrases: [
                "Show my \(\.$filter) todos in \(.applicationName)",
                "Show \(\.$filter) todos in \(.applicationName)",
                "Show my todos in \(.applicationName)",
                "List todos in \(.applicationName)",
                "What are my todos in \(.applicationName)"
            ],
            shortTitle: LocalizedStringResource("Show Todos"),
            systemImageName: "list.bullet"
        )

        // Open a todo. Ahead of the other shortcuts that take a todo: Spotlight lists one per
        // suggested todo and starts from this order, and opening is what tapping a search
        // result is expected to do. [Apple: HIG App Shortcuts, "Order shortcuts based on importance"]
        AppShortcut(
            intent: OpenTodoIntent(),
            phrases: [
                "Open \(\.$target) in \(.applicationName)",
                "Open a todo in \(.applicationName)"
            ],
            shortTitle: LocalizedStringResource("Open Todo"),
            systemImageName: "arrow.up.forward.app"
        )

        // Toggle completion
        AppShortcut(
            intent: ToggleTodoCompletionIntent(),
            phrases: [
                "Complete \(\.$todo) in \(.applicationName)",
                "Mark \(\.$todo) as done in \(.applicationName)",
                "Toggle \(\.$todo) in \(.applicationName)",
                "Toggle todo completion in \(.applicationName)"
            ],
            shortTitle: LocalizedStringResource("Toggle Completion"),
            systemImageName: "checkmark.circle"
        )

        // Toggle favorite
        AppShortcut(
            intent: ToggleFavoriteIntent(),
            phrases: [
                "Star \(\.$todo) in \(.applicationName)",
                "Favorite \(\.$todo) in \(.applicationName)",
                "Toggle favorite in \(.applicationName)"
            ],
            shortTitle: LocalizedStringResource("Toggle Favorite"),
            systemImageName: "star.circle"
        )

        // Delete
        AppShortcut(
            intent: DeleteTodoIntent(),
            phrases: [
                "Delete \(\.$todo) in \(.applicationName)",
                "Remove \(\.$todo) in \(.applicationName)",
                "Delete todo in \(.applicationName)"
            ],
            shortTitle: LocalizedStringResource("Delete Todo"),
            systemImageName: "trash"
        )

        // Snooze
        AppShortcut(
            intent: SnoozeTodoIntent(),
            phrases: [
                "Snooze \(\.$todo) in \(.applicationName)",
                "Delay \(\.$todo) in \(.applicationName)",
                "Snooze todo in \(.applicationName)"
            ],
            shortTitle: LocalizedStringResource("Snooze Todo"),
            systemImageName: "clock.arrow.circlepath"
        )

        // Toggle urgent todo (no parameter — auto-selects)
        AppShortcut(
            intent: ToggleUrgentTodoIntent(),
            phrases: [
                "Toggle urgent todo in \(.applicationName)",
                "Complete my most urgent todo in \(.applicationName)"
            ],
            shortTitle: LocalizedStringResource("Toggle Urgent Todo"),
            systemImageName: "clock.badge.exclamationmark"
        )

        // Todo count summary
        AppShortcut(
            intent: ShowTodoCountIntent(),
            phrases: [
                "Show todo count in \(.applicationName)",
                "How many todos do I have in \(.applicationName)"
            ],
            shortTitle: LocalizedStringResource("Show Todo Count"),
            systemImageName: "number.circle"
        )

        // Note: `LaunchAppIntent` is used by widgets / control widgets for navigation.
        // Not registered as an App Shortcut because Apple limits AppShortcuts to 10, and
        // Siri already opens the app by name.
    }
}
