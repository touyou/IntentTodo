---
name: app-intents-entities-and-search
description: Model your app's content so the system can find it, refer to it and understand what it is. Use when turning your data into something Siri and Shortcuts can act on, when the Shortcuts app cannot filter or read your values, when a parameter picker or "Find X where…" action is empty, when you want your content to appear in Spotlight or in meaning-based search, when Siri reads a value aloud badly or fails to match what someone typed, when handling hundreds or thousands of items in one action, when Siri should build a value from what the person said (a flight search, a time window), when an entity holds data that needs Face ID or must stay hidden from Siri, when sharing content with other apps or across devices, or when you want Siri to understand your app by category — reminders, notes, mail, media and the other App Schema domains — rather than by the words you happened to choose.
license: MIT
---

# Entities and search

The noun side of intent-centric design: what the system can see of your data, and how it finds it.

Assumes the rules in `app-intents-centric-design`. The *verb* side is there too.

## Entity surface

`AppEntity` is **not** the persistence model. Keep it to:

1. `id` — stable across launches and devices. (Stability is what makes `SyncableEntity` free later.)
2. `displayRepresentation` — title, optional subtitle, optional image.
3. The few `@Property` members the system actually consumes.

**Expose queryable attributes through `@Property`, `@ComputedProperty` or `@DeferredProperty`.** A plain stored `var` does not become a queryable entity property automatically. An entity showing `0 props` has no exposed property surface; its display representation, identity and separately supplied Spotlight attributes can still exist.

```swift
public struct TodoAppEntity: AppEntity, Identifiable {
    public var id: String

    @Property(title: "Title") public var title: String
    @Property(title: "Is completed") public var isCompleted: Bool
    @Property(title: "Due date") public var dueDate: Date?

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Todo"
    public static let defaultQuery = TodoEntityQuery()

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: isCompleted ? "Done" : "Open")
    }
}
```

`id` itself is normally *not* a `@Property`. Fine at runtime, but in AppIntentsTesting the type-erased `entity.id` then fails with `castingFailed(elementType: "NSNull")` — use `entity.identifier.instanceIdentifier` there (`app-intents-testing`).

**Check for a system shape before writing your own**: `UniqueAppEntity` for a value with exactly one instance, `FileEntity` when the entity *is* a document, `TransientAppEntity` for a computed snapshot nobody queries back. Catalogue in `app-intents-system-surfaces`.

**`AppEnum` before `AppEntity`** for closed sets — cheaper, and the system renders a fixed picker. Raw values are persisted by string in people's shortcuts, so cases can be added but never renamed or reordered (`app-intents-parameters-and-prompts`).

Details, `displayRepresentation` rules and query choice: [entity-surface](references/entity-surface.md).

## Queries: pick the narrowest one that works

| Protocol | Gives you | Cost |
|---|---|---|
| `EntityQuery` | `entities(for:)` — id resolution. The minimum. | none |
| `EntityStringQuery` | `entities(matching:)` — free-text lookup from Siri/Shortcuts | you filter; the framework does **not** filter for you [Apple] |
| `EnumerableEntityQuery` | `allEntities()` — the full list in the Shortcuts picker | loads everything; wrong for large stores |
| `EntityPropertyQuery` | "Find X where…" with `properties` / `sortingOptions` / `comparators` | you execute the predicate; the framework only parses it [Apple] |
| `IndexedEntityQuery` | system-driven Spotlight reindex | [spotlight](references/spotlight.md) |
| `IntentValueQuery` | the system hands over a value to match (a camera image, a `video` request); may return a `@UnionValue`, *can* use `@Dependency` | `app-intents-system-surfaces` |

Three things that go wrong here:

- **`suggestedEntities()` is what fills parameter pickers.** The empty default means "no suggestions" — users see a blank picker and assume the app is broken.
- **`entities(for:)` is batched** — resolve the whole `[ID]` in one fetch, not in a loop.
- **`entities(matching:)` must use `localizedStandardContains(_:)`.** `lowercased().contains()` is locale-independent and treats kana/katakana, diacritics and Turkish dotless I as different characters. `audit`: `locale-insensitive-entity-match`

Queries *can* use `@Dependency`; entities cannot (`app-intents-execution-and-processes`).

## Spotlight in one paragraph

`IndexedEntity` + `@Property(title:indexingKey:)` gets you meaning-based search; a hand-written `attributeSet` gets you keywords. **Never write the same `CSSearchableItemAttributeSet` key from both** — precedence is undocumented, so a status string can quietly replace the note text you meant to make searchable. Keep `attributeSet` to keys no `indexingKey:` claims. `indexingKey:` supports iOS, macOS and visionOS; use plain properties on watchOS/tvOS. Details: [spotlight](references/spotlight.md).

## App Schema in one paragraph

A schema is how you stop relying on your own wording: Siri knows the action *is* "create a reminder" and can route sentences you never thought of. Three tiers (full Siri understanding / Shortcuts-only / single-purpose), use-case groups that have to be adopted whole, and one hard platform fact: **App Schema does not exist on watchOS in any domain** (on tvOS only `video`, from 27.3), and the watch workaround has a trap that silently deletes properties from your iOS metadata. Details: [schema-domains](references/schema-domains.md).

## What Siri's model reads from an entity (27.3+)

When an entity is a tool's parameter or result, Siri's model reads its `displayRepresentation` and every exposed property's title and description, and uses them to pick an entity, answer questions and pass values on [Apple: Xcode 27.3 beta, `siri-app-integration` skill].

- **`@Property(title:description:authenticationPolicy:visibility:)`** (and the same on `@ComputedProperty` / `@DeferredProperty`) arrive in 27.3 on every platform. `visibility: .internal` keeps a property for the app and its extensions only; never combine it with `indexingKey:`.
- **None of these arguments build on an entity that also ships before 27.3**, because a stored property cannot be marked newer than its type: `'init(title:description:authenticationPolicy:visibility:)' is only available in iOS 27.3 or newer`. Until the deployment target reaches 27.3, make titles carry the meaning ("Closing Time (Local)"), spell formats out in the tool parameter's description, and do not expose a sensitive property you cannot yet hide. The analyzer keeps reporting `SMA203` for these; that is expected, not a regression.
- **`@AppEntity(.generable)`** (`GenerableEntity: TransientAppEntity`) is for a plain value the model writes from the request and a tool acts on, such as a plan, a draft or a time window. Every property must be a value type, an `AppEnum` or another generable entity; an app-owned entity inside one is a build error that stops the target's metadata export. Move it to its own intent parameter. Apple's own example is search criteria: a `FlightSearch` with origin, destination, date and cabin, passed to a tool that queries the airline's server [Apple: GenerableEntity]. Code and gating: [templates](references/templates.md). For an item the app already stores, use the entity itself and let Siri find it.
- **Private data** can ask for authentication before Siri shows it: `static let authenticationPolicy` on the entity, or `authenticationPolicy:` on one property (both 27.3). Whether an entity that also ships before 27.3 can carry the static one has not been built here; until you have, keep the value off the entity and return it from an intent of its own. `.requiresAuthentication` asks that the person is authenticated and `.requiresLocalDeviceAuthentication` that this device is unlocked, so neither promises a fresh Face ID scan on an unlocked phone; a value that needs one belongs in the app behind LocalAuthentication [inferred]. The property's policy covers Siri's own responses only; an intent that returns the value sets its own `authenticationPolicy`, which works on every release [Apple: Bringing custom actions and content to Siri].
- **How the item looks** when Siri shows it is a card snippet on the entity (`SnippetRepresentableEntity`): `app-intents-ui-and-feedback`, snippets.

## Fast decisions

| Goal | Use | Not |
|---|---|---|
| Let Shortcuts filter and read a value | `@Property` | a plain `var` |
| A value derived from the snapshot | `@ComputedProperty` | recomputing in every call site |
| A value that needs a fetch | `@DeferredProperty` (not indexed, not sent automatically) | a stored property you have to populate eagerly |
| Reach the store from an entity | an ambient `@MainActor` store registered per process | `@Dependency` — entities cannot use it |
| A closed set | `AppEnum` | an entity with a fake query |
| A computed summary | `TransientAppEntity` | an `AppEntity` with a query that cannot really resolve |
| Hundreds of items in one action | `EntityCollection<T>` + `LongRunningIntent` | `[MyEntity]` and hope |
| Export to other apps | `Transferable` + `ProxyRepresentation` / `ValueRepresentation` | a custom pasteboard type |
| The same object across devices | `SyncableEntity` | nothing — it is nearly free if `id` is stable |
| Siri to understand the *category* of your app | a genuinely matching schema domain | an adjacent domain "for the plumbing" |

## References

| File | Covers |
|---|---|
| [entity-surface](references/entity-surface.md) | minimal surface, `displayRepresentation` as display + speech + match input, `AppEnum`, queries in full, naming |
| [property-macros](references/property-macros.md) | `@Property` / `@ComputedProperty` / `@DeferredProperty`, the `Hashable` breakage, the ambient store |
| [spotlight](references/spotlight.md) | `IndexedEntity`, `indexingKey:` vs `attributeSet` and the collision, incremental indexing, client-state batching, forcing a reindex |
| [schema-domains](references/schema-domains.md) | the three tiers, use-case groups, adoption procedure, the watchOS absence and the type-name collision that deletes metadata |
| [entity-shapes-and-scale](references/entity-shapes-and-scale.md) | `TransientAppEntity`, `SyncableEntity`, `@UnionValue`, `Transferable`, `EntityCollection` / `LongRunningIntent` / `CancellableIntent` |
| [templates](references/templates.md) | entity + query, transient entity, union value, bulk intent |
