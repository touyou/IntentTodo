# Packaging and target layout

## Sharing intents between targets

"By default, your app intents are part of your application bundle. However, you may want to reuse app intents across apps or app extensions; for example, by bundling them with a framework you use across apps or Xcode targets." [Apple: AppIntentsPackage]

| Your intents live in | What to do |
|---|---|
| the app target | nothing |
| a Swift package or static library linked into the app and its extensions | link it into each target. Xcode merges its metadata into the target that links it |
| a framework or dynamic library | declare an `AppIntentsPackage` in it, and list it in `includedPackages` in each app or extension that uses it |

> "You should use App Intents Package when referencing code not compiled into a static library." [Apple: wwdc2025-244 24:00]

### A framework with intents

```swift
// In the framework
public struct SharedIntentsPackage: AppIntentsPackage {}

// In the app, and in each extension that uses the framework's intents
struct MyAppPackage: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] {
        [SharedIntentsPackage.self]
    }
}
```

- Make the intents, entities, enums and queries you share `public`.
- Embed the framework in the app; its extensions link it without embedding a second copy.
- A package can include others: if `SharedIntentsPackage` builds on a second framework, it lists that framework's package in its own `includedPackages` [Apple: AppIntentsPackage].
- Two apps that share the framework each declare their own `AppIntentsPackage` with the same entry.
- `@Dependency` values are registered by each app and extension, not by the framework (`dependencies-and-registration`).

`audit_intents.py` checks that a dynamic package with intents declares a package type and that some target includes it (`app-intents-package-included`). It reads `Package.swift`, so for an Xcode framework target check the two declarations yourself.

**If a shared intent is missing**, compare the framework's or package's metadata with the app's using the inspector in `app-intents-testing`. Present in the first and absent from the second means the app does not include it yet: check `includedPackages` for a framework, and target membership and linking for a static package.

## Type names are identities (`persistentIdentifier`)

Shortcuts and donations refer to an intent or entity by its `persistentIdentifier`, whose default is the type name.

| What you change | Already-saved shortcuts |
|---|---|
| move a type from the app target into a package or framework | keep working |
| rename the package or module | keep working |
| rename the type | need the old name pinned |

```swift
public struct ShowTodoCountIntent: AppIntent {
    // Keeps the identity of the previous type name for already-saved shortcuts.
    public static let persistentIdentifier = "TodoCountIntent"
```

That is what the protocol is for: "useful for maintaining the identity of a type, even when its type name is changed" [Apple: PersistentlyIdentifiable]. Like `title`, it is read at build time, so it is a constant.

Give each intent, entity and query its own type name across the modules you link together: the built metadata lists them by that name. An `AppEntity` reference also stores the instance's id, so keep the id scheme stable too.

> **Read metadata from a clean build** when you compare before and after: build into a fresh `-derivedDataPath`.

## `AppShortcutsProvider` goes with the intents it uses

"Include this type in your app, app extension, Swift package, or library that you use to manage your intents-related code. […] Define your shortcuts in the same place you define the app intents that those shortcuts use." [Apple: App Shortcuts]

An app has one provider. When several apps share the intents, put each app's provider in that app, because the phrases and the choice of shortcuts are its own.

To see what the system will read, look at `autoShortcuts` in the app's metadata:

```bash
python3 ../app-intents-testing/scripts/inspect_appintents_metadata.py --find MyProject
```

## Extension targets stay thin

Each extension target holds only:

- the `@main` bundle declaration,
- `Info.plist` / entitlements,
- a dependency-registration shim.

Views, view models and intents live in packages (or a framework you already share) so they stay previewable, reusable and testable.

A `ControlConfigurationIntent` that the app never references can stay in the widget extension — putting it in a package compiles it for watchOS and visionOS too. Types defined in an extension target are a separate module and are **not** importable from the app; if you need to share one, move it into a package [Apple: wwdc2025-244 22:34].

## Package graph

```
Domain/          # models, shared value types — no dependencies
Repository/      # protocol + SwiftData implementation
AppIntents/      # ★ intents + entities + queries + Service — the core
UI/              # main app views
WidgetUI/ WatchUI/ LiveActivity/   # leaf presentation packages, one per extension
```

Rules: single direction, `Domain` depends on nothing, the intents package is the only home for business logic, and platform-specific packages declare only their platform (`.watchOS(.v27)`) so a wrong import fails at compile time.

Independent `Package.swift` files with relative-path dependencies (`.package(path: "../Domain")`) let each package build and test on its own and need no `xcworkspace` — drag the folder into the Xcode project.

**Packages that own user-facing text need `defaultLocalization` and a String Catalog resource**, or their literals are extracted nowhere. Intent copy is a different case again — `app-intents-localization`.

## An embedded watch app

An iOS app that embeds a watch app builds one set of intent types for both. Where a type has to differ per platform, as a schema entity does, give the watch version its own name (`app-intents-entities-and-search`).

## Tests must be in the scheme

A package test target runs under `xcodebuild test` or ⌘U when the scheme's `TestAction` lists it. For a local package, the `TestableReference` needs `ReferencedContainer = "container:Packages/<name>"` and a `BuildableName` that is the target name without `.xctest`.

Add every new test target to the scheme in the same change that creates it.

## App Group data sharing

Extensions are separate processes with separate containers. Point every target at one App Group store, so that the widget shows the same data as the app.

```swift
public enum SharedModelContainer {
    public static let appGroupIdentifier = "group.com.example.MyApp"

    public static func createContainer() throws -> ModelContainer {
        guard let url = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) else {
            throw ConfigurationError.appGroupUnavailable(appGroupIdentifier)
        }
        let config = ModelConfiguration(schema: schema, url: url.appending(path: "MyApp.store"))
        return try ModelContainer(for: schema, configurations: [config])
    }
}
```

Throw when the container is missing rather than opening a default store: that way every target works on the same file ([templates](templates.md)).

Shared preferences use `UserDefaults(suiteName:)`. The App Group capability must be added to every target by hand in Xcode. **watchOS is a different device — App Groups do not reach it**; use CloudKit or Watch Connectivity.

Migration ownership matters here too: give the `SchemaMigrationPlan` only to the app's container (`app-intents-centric-design`).

## Keeping iOS-only extensions out of a Mac build

Restrict the embed build phase entry to iOS: `platformFilter = ios;` on the `PBXBuildFile` in `project.pbxproj`, or `"platforms": [ "ios" ]` on the product's `target-membership` in the Xcode 27.2+ `project.xcproj` format. Make the change in Xcode or with a tool that edits the project file for you.
