# Adoption levels

The expensive rules exist because of a *second process* or a *second platform*. A one-target app owes none of those. This file says what is live at which level, so a small project can adopt intent-centric design in an afternoon and a large one knows what it already owes.

Start at the bottom: each level is shippable on its own and each one earns the constraints of the next.

| Level | You have | New constraints | Verify with |
|---|---|---|---|
| **0** | one app target, no packages | rules 1, 2, 3, 5, 7, 8, 9, 11 | Shortcuts app |
| **1** | + widget / control / Live Activity | + rules 4, 6, 10 — packaging, per-process registration, reload fan-out | + metadata inspector, AppIntentsTesting |
| **2** | + a second platform | availability guards (`app-intents-execution-and-processes`) | + one build per destination |
| **3** | + system understanding (Spotlight, schemas, Visual Intelligence) | entity surface quality (`app-intents-entities-and-search`) | + Spotlight, Siri by hand |

Rule numbers refer to the core rules in `SKILL.md`. Level 0 already owes eight of the eleven, but most of them are free if the first intent is written the way this file shows — the three that arrive with the first extension are the ones that take real work.

## Level 0 — one action, reachable from outside the app

The goal is not coverage. It is to move **one real action** out of the view layer and prove it runs from Shortcuts.

What you write, in one file if you like:

```swift
import AppIntents

// 1. The logic, in a type that is not a View and not an intent.
@MainActor
final class TodoService {
    func create(title: String) throws -> String { /* persist, return id */ }
}

// 2. The intent: parameters, dialog, and a call into the service. Nothing else.
struct AddTodoIntent: AppIntent {
    static var title: LocalizedStringResource { "Add Todo" }
    static var supportedModes: IntentModes { .background }

    // Every parameter you expect Shortcuts to let people edit must appear here.
    // See app-intents-parameters-and-prompts — this is an allowlist, not decoration.
    static var parameterSummary: some ParameterSummary { Summary("Add todo titled \(\.$title)") }

    @Parameter(title: "Title") var title: String
    @Dependency var todoService: TodoService

    init() {}
    init(title: String) { self.title = title }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        _ = try todoService.create(title: title)
        return .result(dialog: "Added \(title).")
    }
}

// 3. Registration, synchronously, at the one entry point that exists.
@main
struct MyApp: App {
    init() {
        AppDependencyManager.shared.add(dependency: TodoService())
    }
    var body: some Scene { WindowGroup { RootView() } }
}

// 4. A phrase, next to the intent it runs (rule 5).
struct MyAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AddTodoIntent(),
                    phrases: ["Add a todo in \(.applicationName)"],
                    shortTitle: "Add Todo", systemImageName: "plus.circle")
    }
}

// 5. The app's own UI uses the same path.
Button(intent: AddTodoIntent(title: draft)) { Text("Add") }
```

**Live at this level:** every action is an intent (1), one action = one intent (2), logic in a service (3), one `AppShortcutsProvider` next to its intents (5), the system runs the intent (7), and because buttons use `Button(intent:)`, the system records what people do (11, [service-and-side-effects](service-and-side-effects.md)).

Two more shape how the app talks to the person:

- **(8)** confirm in your own UI with `.confirmationDialog`, and let `requestConfirmation` ask when Siri or Shortcuts runs the action (`app-intents-parameters-and-prompts`).
- **(9)** return the dialog anyway: Siri speaks it, while in your app the screen itself shows the result (`app-intents-ui-and-feedback`).

**Not yet your problem:** `AppIntentsPackage`, per-process registration, `allowedExecutionTargets`, App Groups, widget/control reloads, `#if os(...)` guards, assistant schemas. Adding them now is cost without benefit.

**An entity is optional here.** `AddTodoIntent(title: String)` needs none. Add `AppEntity` at the moment an intent needs to *refer to* an existing object ("complete **this** todo") — that is the trigger, not a checklist item.

**Exit criterion:** the action appears in the Shortcuts app, runs from there, **its parameters are editable there**, and the app's own button runs the same intent. If it does not appear, go to the metadata rung in `app-intents-testing` before changing anything.

### Retrofitting an existing app

Do not rewrite. Inventory where actions already live, then invert the dependency:

| Where actions hide today | What it becomes |
|---|---|
| `ViewModel.toggleFavourite()` and friends | move the body to a service; the view model calls the service or the intent |
| a URL-scheme / universal-link handler with a `switch` | each case is an intent; the handler calls the **service**, never `perform()` |
| `NotificationCenter` names used as an action bus | the intent replaces the bus for user-visible actions |
| `Commands` / menu items on macOS | `Button(intent:)` in the menu, same intent |
| a "quick actions" sheet | already an action list — the closest thing you have to an intent catalogue |

Two things that make retrofitting smooth:

- **Reach data through a service, not a view model.** The intent must reach the data through something the intent's process can build (`@Dependency` on a service). A view model owned by a scene does not exist in a widget process.
- **Have the old handler call the service** that the intent also calls, so that both paths share the logic.

## Level 1 — the action reaches a glance surface

Adding one widget, control or Live Activity changes the architecture, because a second **process** appears.

What you now owe:

1. **Move intents, entities and the service into a shared module** so the app and the extension use one definition. A static Swift package, the default, works as it is. If you already share a framework, keep it: declare `AppIntentsPackage` in it and list that in each target's `includedPackages` — rule 6.
2. **Register dependencies in the extension's entry point too** (`WidgetBundle.init()`) — rule 4. The system chooses the process, and entity lookup, timelines and read-only intents run in the extension. Pin intents that write with `allowedExecutionTargets = [.main]`, so that one process owns the store.
3. **Reload timelines *and* controls from the service's `defer`** — rule 10 ([service-and-side-effects](service-and-side-effects.md)).
4. **One App Group store**, or the widget renders a different database than the app.
5. **Decide what a failed control action looks like**: the control redraws in its old state, so a notification is what tells the person it failed — rule 9.
6. **`Link` for "just open the app", `Button(intent:)` for acting.**

Items 1, 2 and 4 are in `app-intents-execution-and-processes`; 5 and 6 in `app-intents-ui-and-feedback` and `app-intents-system-surfaces`.

Pick the *one* surface where your action is genuinely wanted — `app-intents-system-surfaces` maps action shapes to surfaces. Shipping one good control beats three widgets nobody adds.

**Exit criterion:** the metadata inspector shows the intent in both bundles, the surface updates after a mutation from a *different* caller, and an AppIntentsTesting case covers id resolution.

## Level 2 — a second platform

The intents already work; what breaks is availability. Read the availability matrix in `app-intents-execution-and-processes` *before* writing guards, and build every destination — the device SDK can differ from the simulator's.

Sequence that stays cheap: pick the platform whose surface you actually want (a complication, a Mac menu bar, a spatial ornament), guard only the declarations that are missing there, and keep one public type with internal branches instead of per-platform twins.

**The one exception to "one type with internal branches" is App Schema.** Schemas are not available on watchOS, so a schema entity gets a plain counterpart there with its own name — see `app-intents-entities-and-search`.

## Level 3 — the system understands your content

Now the entity surface matters more than the intent count. In rough order of payoff:

1. **`@Property` on the members the system should read** — an entity with zero properties is invisible to Shortcuts filters, Siri and Spotlight.
2. **`OpenIntent`** for your main entity. Cheap, and it is the prerequisite for Spotlight results and Visual Intelligence.
3. **Spotlight**: `IndexedEntity` + `indexingKey:` for semantic search.
4. **A schema domain**, if one genuinely matches your app. This is what turns "runs when asked by name" into "Siri understands the concept".
5. **`ToolIntent`** on the actions people would ask Siri for that no primary-domain schema covers (27.3+). One line per existing intent, and it ships with the current version.
6. **Onscreen entities**, snippets, Visual Intelligence, scale APIs — as the need appears.

These are in `app-intents-entities-and-search`, except tools, onscreen entities and Visual Intelligence (`app-intents-system-surfaces`).

At this level, check with the verification ladder that schema conformances and index entries landed (`app-intents-testing`).

## How far to go

Follow the actions people repeat rather than a full grid of intents × surfaces. An intent you publish is one that people build automations on, so add the next one when there is a use for it.

`python3 scripts/audit_intents.py . --coverage` prints which surfaces the project reaches today and what each missing one would take — a level check you can run rather than guess.
