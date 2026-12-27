---
name: app-intents-execution-and-processes
description: Work out where an App Intent actually runs, what it can reach there, and whether the app comes to the foreground. Use when a button in a widget, Control Center or a Live Activity does nothing, when an intent crashes or logs "Failed to retrieve dependency of type X", when the app opens on an action that should have stayed silent (or stays closed when it should open), when sharing intents through a Swift package or a framework (AppIntentsPackage, includedPackages), when an intent you moved there is missing from Shortcuts or Siri, when choosing supportedModes or allowedExecutionTargets, when sharing a database or shared state between an app and its extensions, or when adding a second platform and needing to know which APIs exist where.
license: MIT
---

# Execution, processes and packaging

Two questions that look like one and are not:

| Question | Answered by |
|---|---|
| Does the app come to the foreground? | `supportedModes` |
| Which **process** runs `perform()`? | `allowedExecutionTargets`, or a heuristic if you leave it unset |

`.background` says that the app stays closed, not that the work happens in the extension.

Assumes the rules in `app-intents-centric-design`.

## Symptoms this skill covers

| Symptom | Cause |
|---|---|
| Widget / control / watch button does nothing, no error UI | the dependency it needs is not registered in the process that ran it |
| `Failed to retrieve dependency of type X.` on stderr | same: the run fails and nothing crashes |
| Preconfigured App Shortcut never appears | look for it under `autoShortcuts` in the app's built metadata; ordinary actions are under `actions` |
| Intent exists in the package bundle but not the app bundle | target membership, or a framework that the app's `includedPackages` does not list yet ([packaging](references/packaging.md)) |
| An existing shortcut or donation stops resolving after a refactor | the type was renamed. `persistentIdentifier` defaults to the bare type name; a package or module rename does not affect it |
| Snippet renders empty when resolved from a widget | the ambient entity store was registered in only one process |
| Widget shows different data than the app | two containers, no App Group |
| App opens for a silent action, or does not open for a navigation | `supportedModes` |
| Simulator build green, device or Xcode Cloud build red | `canImport` used as an availability check |

## Which process runs it

When intents live in a package linked by several targets, **the system picks the process by heuristics** — it prefers the app if the app is already running, otherwise it launches an extension. [Apple: wwdc2026-345 15:59–16:55]

Pin it when you care:

```swift
public static var allowedExecutionTargets: IntentExecutionTargets { [.main] }
```

`.main` / `.appIntentsExtension` / `.widgetKitExtension` are the three options [Apple: wwdc2026-345 16:55]. It controls **who performs**, not whether entity resolution happens — resolution runs regardless.

**Pin intents that write to the store to `[.main]`; leave read-only ones open.** With a package linked into a widget extension, an unpinned write can run in the extension while the app is closed, which gives the store a second writer — the configuration wwdc2026-345 16:30 advises against. Read-only intents gain from staying open: an extension that is already running answers faster than launching the app.

### Registration matrix

`AppDependencyManager.shared` is **per process**. Anything resolved with `@Dependency` must be registered in the process that executes.

| Caller | Executes in | Register in |
|---|---|---|
| Siri / Shortcuts | main app for app-only or `[.main]` intents; otherwise an extension can run it when the app is not running | each eligible process |
| App UI `Button(intent:)` | main app | `App.init()` |
| Widget `Button(intent:)`, `.foreground(.immediate)` | main app | `App.init()` |
| Live Activity button | main app [Apple: LiveActivityIntent] | `App.init()` |
| Widget timeline rendering (`entities(for:)`) | **widget extension** [Apple: widget code runs in the extension] | `WidgetBundle.init()` |
| Widget / control `.background`, no `allowedExecutionTargets` | either; the system chooses | **both** |
| …with a single `allowedExecutionTargets` value | `perform()` pinned | that process for execution; retain registrations required by queries/rendering elsewhere |

While any intent leaves `allowedExecutionTargets` unset, keep both registrations.

> Apple's line "If you adopt the `AppIntent` protocol, add your custom app intent to your widget extension target and your app target" is about **target membership at build time**, not a promise about the runtime process. [Apple]

**Register everything the linked package can need.** The same intents are present in every target that links it, on every platform.

## `supportedModes`

| Mode | Behaviour | Replaces |
|---|---|---|
| `.background` | runs without opening the app | `openAppWhenRun = false` |
| `.foreground` / `.foreground(.immediate)` | foreground right after parameter resolution | `openAppWhenRun = true` |
| `.foreground(.dynamic)` | `perform()` decides at runtime | **`ForegroundContinuableIntent`**, now deprecated |
| `.foreground(.deferred)` | starts in background, system foregrounds during or after `perform()` | new in iOS 26 |

[Apple: `supportedModes` documentation; wwdc2025-275 19:31–20:14]

| Situation | Mode |
|---|---|
| Silent data action (add / toggle / delete / favourite) | `.background` |
| "Open the editor", "show this detail" | `.foreground(.immediate)` |
| Usually silent, occasionally needs the user | `[.background, .foreground(.dynamic)]` |
| Optimistically background, escalate on the way out | `[.background, .foreground(.deferred)]` |

Details, escalation from inside `perform()`, and why `OpensIntent` conflicts with dynamic mode: [execution-modes](references/execution-modes.md).

## Fast decisions

**Where does this go?**

| Thing | Placement |
|---|---|
| Intents, entities, enums, queries, the service | one shared module: a Swift package, or the framework you already share |
| `AppIntentsPackage` | the framework that holds intents, plus one in each app or extension that lists it in `includedPackages`. A static Swift package needs none |
| `AppShortcutsProvider` | next to the intents its shortcuts use: the app, an app extension, a Swift package or a library [Apple: App Shortcuts]. One per app; when several apps share the intents, each app has its own |
| `ControlConfigurationIntent` the app never references | the widget extension target |
| Views, view models | packages, so they stay previewable and testable |
| Extension targets | `@main` declaration, Info.plist, entitlements, a registration shim — nothing else |

**Which guard?**

| Condition | Use for |
|---|---|
| `#if os(iOS) \|\| os(visionOS)` | UIKit-dependent code, `.topBarTrailing`, scene delegates |
| `#if os(macOS)` | AppKit-dependent code |
| `#if os(iOS)` | ActivityKit / Live Activities |
| `#if !os(visionOS)` | controls |
| `#if os(watchOS)` | complication views; App Schema absence |
| `#if canImport(X) && os(...)` | anything whose API support is narrower than its framework |

`canImport` answers "is the framework there", so pair it with `os()` — examples in [platform-availability](references/platform-availability.md).

## References

| File | Covers |
|---|---|
| [execution-modes](references/execution-modes.md) | the four modes, choosing, `continueInForeground()`, `systemContext`, deprecations, control caveat |
| [dependencies-and-registration](references/dependencies-and-registration.md) | registering synchronously per process, what can and cannot use `@Dependency`, the ambient store for entities, service-as-dependency |
| [packaging](references/packaging.md) | sharing intents through a package or a framework, `AppIntentsPackage` and `includedPackages`, `persistentIdentifier` and type identity, where App Shortcuts go, thin extension targets, package graph, App Groups |
| [platform-availability](references/platform-availability.md) | availability matrix, `canImport` vs `os()`, watchOS / macOS / visionOS specifics, Liquid Glass placement |
| [templates](references/templates.md) | app entry point, widget bundle entry point, `AppShortcutsProvider` |
