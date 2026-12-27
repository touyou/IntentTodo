---
name: app-intents-system-surfaces
description: Decide where an action or piece of content should appear outside your app, and use the right API for that place. Use when you want to put a working button in a home screen or lock screen widget, add something to Control Center, show live status in the Dynamic Island or on the lock screen, support an Apple Watch complication or Smart Stack, wire up the Action button, let the camera or a screenshot find your content, change app behaviour per Focus mode, tell Siri what is currently on screen, let Siri's model call your intents as tools (ToolIntent, iOS 27.3+), decide whether a purchase, delete or send is safe to give Siri, or ship app skills (Skills.skillsbundle) for Siri, or make content findable system-wide — and when the question is "where should this action live?", "which of these places is worth it?", or "can Apple's frameworks even reach that place?".
license: MIT
---

# System surfaces

Where each intent and entity should appear, in what order to design them, and which API each surface expects.

Assumes the rules in `app-intents-centric-design`. Process and registration questions for any of these surfaces are in `app-intents-execution-and-processes`; what the person sees afterwards is in `app-intents-ui-and-feedback`.

## Design from the smallest surface outward

The tightest surface is the clarifier: it forces you to name the *essential* action.

1. **watchOS complication** — what is worth a glance?
2. **Home-screen widget** — what information is checked daily?
3. **Control Center / Action button** — what action is worth firing from anywhere?
4. **Live Activity** — what state genuinely needs continuous tracking?
5. **Shortcuts / Siri** — which verbs are valuable inside automations?
6. **Spotlight** — which entities deserve to be globally findable?
7. **visionOS** — what becomes spatial with unlimited canvas?
8. **Main app UI** — finally, compose the stable intent set into screens.

Starting at step 8 is the common failure: the intents end up mirroring the navigation tree instead of the actions.

> **This is a design order, not a build order.** "Start from the smallest surface" means *let the tightest surface tell you which action is essential*. Delivery order is the level model in `app-intents-centric-design`: one intent reachable from Shortcuts, then the one glance surface that action deserves.

## Surface matrix

| Characteristic of the action / data | Surface | Example |
|---|---|---|
| Glanced at every day | Home widget | today's list, open count |
| Changes often, at a glance | watchOS complication | next deadline, progress |
| Repeated user-initiated action | Shortcuts / Siri | "add a todo", "mark it done" |
| Continuously tracked state | Live Activity | item due within the hour |
| Quick fire-and-forget | Control Center | quick add, complete the chosen item |
| Physically natural trigger | Action button | create new item |
| Globally searchable object | Spotlight (`IndexedEntity`) | todo, category |
| Camera / screenshot context | Visual Intelligence (`IntentValueQuery`) | match a photo to stored items |
| Behaviour that should change per Focus | `SetFocusFilterIntent` | hide non-work items while Working |
| Spatial / immersive | visionOS | ornaments, spatial layout |
| Multi-action workflow | Main app UI | edit, organise, settings |

One intent appearing on many surfaces is the point. `AddTodoIntent` serves Shortcuts, the Action button, a widget button and a control from one definition.

## Per-surface API choice

The surface dictates the API even when the intent is identical.

| Surface | Correct API | Notes |
|---|---|---|
| Widget / Live Activity, opens the app | `Link(destination:)` + `widgetURL(_:)` | Apple: "An interaction with a button or toggle should do more than open the app. If you want to offer an interaction that opens the app, use `Link` and `widgetURL(_:)`" [Apple] |
| Widget, performs an action | `Button(intent:)` | Widgets support **only** Button and Toggle as interactive elements [Apple: wwdc2023-10028 12:15] |
| Widget button ran an intent | nothing to do | The system reloads that widget's timeline when `perform()` returns [Apple: wwdc2023-10028 10:02, 13:47] |
| Control, fire-and-forget | `ControlWidgetButton(action:)` | "Buttons don't have state; use them for fire-and-forget actions" [Apple] |
| Control, two states | `ControlWidgetToggle(isOn:action:)` + `SetValueIntent where ValueType == Bool` | The system fills `value` with the **destination** state — "Don't set or manage the value parameter". Your intent must be an absolute setter, not a flip. |
| Control needing a target | `AppIntentControlConfiguration` + a separate `ControlConfigurationIntent`, `.promptsForUserConfiguration()` | Configuration intent and action intent are separate by design [Apple: wwdc2024-10157] |
| Control showing a value | `StaticControlConfiguration(kind:provider:)` + `ControlValueProvider` | Async fetching belongs in the provider. Throw on failure — never `try?` down to a plausible-looking `0`. |
| Live Activity button | the same intent, conformed to `LiveActivityIntent` under `#if os(iOS)` | Required to start an activity from the background, and documents `perform()` as running in the app process [Apple] |
| Spotlight | `IndexedEntity` + index on mutation | `app-intents-entities-and-search` |
| Camera / screenshot | one `IntentValueQuery` taking a `SemanticContentDescriptor` | [visual-intelligence-and-onscreen](references/visual-intelligence-and-onscreen.md) |

**A toggle needs a fixed target.** `isOn` must be a value the provider can read back on the next reload. "Complete the most urgent item" cannot be a toggle: completing it makes the provider return a *different*, incomplete item, so the on-state never persists. Either pin the target through configuration, or use a button.

**A widget row's checkbox wants `Toggle(isOn:intent:)`, not `Button(intent:)`.** The intent runs in the app process and the reload arrives later, so a button looks dead in between. A toggle's `isOn` is flipped by the system on tap; draw the circle with a custom `ToggleStyle` [measured 2026-10, iOS 27 device, Intento 1.1.7].

**Never put `invalidatableContent()` inside a widget `Link`.** The `Link` stops delivering its URL and the tap only opens the app [measured 2026-10, iOS 27 simulator home screen and device].

**In an extension, read widget timelines and control values from a fresh `ModelContext` each time**, not the container's `mainContext`. The app process writes; the extension's long-lived `mainContext` keeps returning rows it already loaded, so a widget showed a stale completion state. Switching to a fresh context made it go away, but whether that or a faster reload fixed it was not isolated [inferred 2026-10, Intento 1.1.7].

**Control `kind` strings are system-wide identifiers.** Use reverse-DNS (`com.example.MyApp.MyTarget.MyControl`) as every Apple sample does.

## Siri's model: schemas first, tools for the rest (27.3+)

From iOS / macOS / visionOS 27.3, Siri's model can call an app's own intents as **tools** in the middle of a request [Apple: Xcode 27.3 beta, `siri-app-integration` skill; measured on Xcode 27.3 beta 27C5020n]. This is the **Siri AI Developer Preview**: tools work only in development-signed builds and for internal TestFlight testers. With external TestFlight testers or on the App Store, the system ignores them and Siri understands only actions that fit a schema domain. The code itself can ship in those builds: it is additive, and Siri works with the app there as it does without it [Apple: Siri AI Developer Preview, checked 2026-12-27].

**Where the preview is active, adding any tool makes the app's App Shortcuts unavailable to Siri**; they stay in Spotlight and on the Action button [Apple: Bringing custom actions and content to Siri]. Before the first tool, list the App Shortcuts and make sure each one's action is reachable as a tool or a schema intent (for one that buys, as the tool for the step before), and keep the App Shortcuts themselves.

The surface order is:

1. **An action that matches a schema in a primary domain** (`reminders`, `messages`, `notes`, `system`, …) adopts the schema with `@AppIntent(schema:)`. Siri already handles it. **Adding `ToolIntent` to it is a build error that stops the whole target's App Intents metadata export**: `'ToolIntent' can't be adopted by an intent that conforms to '.reminders.createReminder' because the schema is in a primary domain`, followed by "no AppIntents metadata have been exported".
2. **Every other action a person would ask Siri for** becomes a tool, except the ones the person has to start (see purchases below). A new intent that only runs on 27.3 and later takes the macro, `@AppIntent(.tool)`, and an intent that adopts a Shortcuts-only schema takes `@AppIntent(.tool, schema: …)` [Apple]. For an intent that already ships on earlier releases, add the conformance in a gated extension and leave the type alone:

   ```swift
   #if !os(watchOS) && !os(tvOS)
   @available(iOS 27.3, macOS 27.3, visionOS 27.3, *)
   extension ToggleTodoCompletionIntent: ToolIntent {}
   #endif
   ```

   `@available(..., *)` alone is not enough: `ToolIntent` is unavailable on watchOS and tvOS. The only change in the built metadata is `com.apple.link.systemProtocol.ToolIntent` in that action's `systemProtocols` [measured].

Choosing tools:

- **Tools are callable whenever Siri can reach the app**: when the request names it, while it is in the foreground, **while one of its Live Activities is running**, or after Siri retrieved one of its entities from search [Apple]. So leave out anything that only works on one screen or while the app is open.
- **Finding the app's own items needs no tool.** Siri finds entities through Spotlight (`IndexedEntity`) and `EnumerableEntityQuery`; it does not call `suggestedEntities()`, `EntityStringQuery` or `EntityPropertyQuery` for tools. Write tools that **act on** an entity. A search over content you cannot index, such as a server-side catalogue, is an action and does make a good tool: Apple's example is a flight search that takes a `GenerableEntity` of origin, destination and date [Apple: GenerableEntity].
- **For an action with effects, ask who has to start it.** Siri, not the person, decides which tool a request calls.
  - **Buying stays with the person.** Apple lists "placing an order and paying for it" among the intents that don't make good tools, because a person needs to start it explicitly [Apple: ToolIntent]. Give Siri the steps before it (add to cart, read out the total, open the checkout) and keep the step that charges in your own UI. The same reasoning fits transfers and bookings with a fee [inferred].
  - **Deleting, editing and sending can be tools**, and Siri already runs them through schemas such as `.messages.sendMessage`. Confirm the ones that lose data or reach another person with `requestConfirmation`. If a button in the app or a widget already runs that intent, keep a non-confirming twin for it, because the button would otherwise do nothing (`app-intents-parameters-and-prompts`). Also adopt `OwnershipProvidingEntity` on shared or public content so the system adds that context when it asks [Apple: OwnershipProvidingEntity].
- **An intent that returns private data sets its own `authenticationPolicy`.** The default is `.alwaysAllowed`, which includes a locked device [Apple]. Use `.requiresAuthentication` or `.requiresLocalDeviceAuthentication`; both work on any intent, tool or not.
- **Leave out duplicates** of a schema intent or of another tool. One clear tool beats two overlapping ones; the analyzer does not detect overlap between your own tools.
- **The metadata Shortcuts shows is the metadata Siri reads.** There is no model-only description. Every tool parameter needs a description that says what the value means (`SMA202`), and `IntentDescription(_:searchKeywords:)` helps Siri retrieve the tool by words the title does not contain.
- **A tool should return something useful and throw readable errors** (`CustomLocalizedStringResourceConvertible`): Siri reads both to decide the next step.
- **The SDK symbol does not exist before 27.3.** `@available` cannot guard a type the SDK lacks: the same file fails on Xcode 27.2 with `cannot find type 'ToolIntent' in scope`. `#if compiler(...)` cannot tell 27.2 and 27.3 apart (both ship Swift 6.4.2); `#if canImport(AppIntents, _version: 301.2)` can [measured].

Then check it with the analyzer and SiriEvaluations (`app-intents-testing`). For values the model should write itself (`@AppEntity(.generable)`) and property descriptions, see `app-intents-entities-and-search`. To design how one of your items looks when Siri shows it, give the entity a `CardSnippet` (`app-intents-ui-and-feedback`, snippets). For task-level guidance Siri reads at runtime, an app can ship a `Skills.skillsbundle`: [siri-tools-and-app-skills](references/siri-tools-and-app-skills.md).

## App Shortcuts budget

- **Maximum 10 `AppShortcut` entries per app** [Apple: wwdc2022-10169 4:02, wwdc2023-10102 20:58]. Aim to leave slack.
- **Maximum ~1,000 phrases** across them [Apple].
- **Exactly one `AppShortcutsProvider` per app** [Apple: wwdc2023-10102 3:44, wwdc2025-244 9:22]; a second one is a build error. It must live in the app target — see `app-intents-execution-and-processes`.
- **Only `AppEntity` and `AppEnum` parameters can be embedded in a phrase.** A free-text `String` parameter cannot [Apple: wwdc2022-10170 14:40–15:15]; Siri asks for it afterwards instead.

```swift
// One slot, many phrasings, one AppEnum parameter — instead of four separate shortcuts.
AppShortcut(
    intent: ShowTodosIntent(),
    phrases: [
        "Show my todos in \(.applicationName)",
        "Show \(\.$filter) todos in \(.applicationName)",
    ],
    shortTitle: "Show todos",
    systemImageName: "list.bullet"
)
```

A parameterised phrase **does nothing until `updateAppShortcutParameters()` has been called at least once** — wire it at launch and again from the service's post-mutation hook (`app-intents-centric-design`) [Apple: wwdc2023-10102 9:24].

Keep one parameter-free phrase per intent so Siri can ask for the value instead of failing to match.

**Phrase variations should vary the vocabulary, not the grammar.** `Snooze` / `Delay` add a recognition path; "snooze it" / "snooze this" do not. Translating them mechanically collapses the variations into one — see `app-intents-localization`.

Skip a shortcut slot for anything a widget or control already reaches (a pure "open the app" intent, for instance). System intents (`OpenIntent`, `DeleteIntent`) are understood semantically without a shortcut entry too.

`AppShortcutsProvider` also carries `static let shortcutTileColor: ShortcutTileColor`, which sets the background of every tile the Shortcuts app draws for the app. One line, and the default is a colour nobody chose.

## Reuse rules

- **Same intent, different surfaces.** Reuse before inventing. A different caller is not a different action.
- **Same parameter shape everywhere.** Complication, widget and Siri all pass the entity.
- **Only the output forks.** Dialog, snippet, notification, redraw — feedback is per-caller (`app-intents-ui-and-feedback`); input and logic are not.

## Before adding a surface

Four questions, in order. A no at any point means stop.

1. **Is the action repeated?** A surface for a once-a-month action is maintenance, not reach.
2. **Can the surface show the truth?** A control needs a fixed target whose state the provider can read back; a widget needs data available in the extension's process.
3. **Is failure distinguishable from nothing happening?** If not, you owe an error path (`app-intents-ui-and-feedback`).
4. **Which existing intent does it reuse?** If the answer is "a new one", check it is a genuinely different behaviour and not a per-caller clone.

## A useful first pass

Roughly a level-1 project — not a level-0 one, which is a single intent and no extension at all.

- 1 open-app intent (`.foreground(.immediate)`).
- 2–3 background action intents (add / toggle / delete).
- 1–2 entity types with one query each.
- 1 `AppShortcutsProvider` in the app target with 3–5 entries.
- 1 widget configuration intent if the widget is configurable.
- 1 control if there is a single high-frequency action.

Skip on the first pass: settings-as-intents, "open tab N", bulk operations that need heavy UI, and anything whose value is "the user can navigate here from Shortcuts". Navigation is not a feature.

Run `python3 ../app-intents-centric-design/scripts/audit_intents.py . --coverage` from the project root (with the script's full path) to see which surfaces the project already reaches and what each missing one would take.

## References

| File | Covers |
|---|---|
| [surface-catalog](references/surface-catalog.md) | every surface an intent can reach, the conformance each needs, action semantics the system already knows, choosing by app kind |
| [controls](references/controls.md) | Control Center specifics: buttons vs toggles, configuration, value providers, templates |
| [visual-intelligence-and-onscreen](references/visual-intelligence-and-onscreen.md) | camera / screenshot search, telling Siri what is on screen, the `List`-only annotation trap |
| [siri-tools-and-app-skills](references/siri-tools-and-app-skills.md) | choosing which intents become tools, the exclusion list from a real app, `Skills.skillsbundle` rules and the ways it ships nothing |
