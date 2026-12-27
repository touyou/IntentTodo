# App Schema domains

A schema is how you stop relying on your own wording. Without one, Siri reaches your action because a phrase matched. With one, the system knows the action *is* "create a reminder" and can route the sentences you never thought of.

Three macros apply them: `@AppIntent(schema:)`, `@AppEntity(schema:)`, `@AppEnum(schema:)`. [Apple: app-schema-domains]

> **Naming.** The current framework namespace is `AppSchema` (`AppSchema.RemindersIntent`, `AppSchemaIntent`); `AssistantSchemas` is the earlier name for the same idea and still appears in older sessions and code. The macro spelling — `.reminders.createReminder` — is the same either way, so prefer the macro and don't hand-write the protocol name. [Apple]

## The three tiers, and why the tier matters

Not every domain buys Siri understanding. Check the tier before promising anything.

| Tier | What adoption buys | Domains |
|---|---|---|
| **Primary** (Apple Intelligence + Siri) | Siri understands the concept; phrases are the system's, not yours | audio, calendar, camera, clock, mail, maps, messages, notes, phone, photos, reminders, system (open / search / searchInApp), video (27.3+) |
| **Shortcuts only** | actions appear in the Shortcuts app with a standard shape — **not** discoverable by Apple Intelligence and Siri. `@AppIntent(.tool, schema:)` adds Siri from 27.3 (`app-intents-system-surfaces`) | books, browser, files, journaling, presentation, reader, spreadsheet, whiteboard, word processor |
| **Single-purpose** | integrates one specific system surface outside Siri | visual intelligence (camera results), assistant (Japan side-button conversational apps) |

[Apple: app-schema-domains — the Shortcuts-only tier is stated explicitly: "Schemas in these domains work with the Shortcuts app but don't make your conforming types discoverable by Apple Intelligence and Siri"]

Domains are added every cycle, and one can move between tiers. **Re-derive the table with `DocumentationSearch` on `app-schema-domains` before telling anyone a domain does not exist.** `video` is documented for iOS, tvOS and visionOS on its API pages, while the iOS 27.3 release notes also name macOS; build for macOS before promising it there.

## Use-case groups: adopt the whole group

Some schemas form a **use-case group**, and Siri needs every schema in the group: "To integrate your app with Apple Intelligence and bring it to Siri AI, adopt all the schemas in a group." Xcode reports a build **warning** for each one missing [Apple]. The group is the unit, not the domain:

| Domain | Groups |
|---|---|
| mail | composing, forwarding, replying — three separate groups |
| messages | sending: `draftMessage` + `sendMessage` |
| clock | alarms: `updateAlarm` + `dismissAlarm` |
| video | playback: `playContent` + an `IntentValueQuery` that finds the content (the same protocol as the camera query, with a different input) |
| audio, maps | listed by Apple as having groups; read the domain page |

So `.messages.sendMessage` on its own "to try it" is not enough for Siri, but composing mail can ship without replying. Schemas outside a group can be adopted one at a time.

## Procedure

1. **Name your app's category in the system's words.** Not "a todo app with projects" — "reminders, plus a bit of notes". An app can adopt several domains.
2. **Read the domain page's example phrases.** `DocumentationSearch` for `app-schema-domain-<name>`. The phrase table is the real specification: if the phrases are not things your users would say about your app, the domain is wrong regardless of how well the properties line up.
3. **Adopt only genuine matches.** [Apple, emphatic: "Only apply schemas for actions and content that genuinely match the domain's intended purpose."] A forced fit makes Siri confidently wrong, which is worse than not being there.
4. **Start with the smallest entity in the domain**, not the headline one. A list / folder / album schema is a few properties; the central object usually drags in nested sub-entities.
5. **Let the macro generate.** In Xcode, typing `<domain>_` offers a template with the required members. The macro also infers `@Property` for members that are part of the schema, so don't add it yourself. [Apple]
6. **Verify it landed** with the metadata inspector (`app-intents-testing`) — look for the `assistantDefinedSchemas` entry. A failed conformance still leaves the macro-generated display name in place, so the source looks fine.

## What the macro does and does not give you

| | |
|---|---|
| generates | the schema conformance, required properties' `@Property`, `typeDisplayRepresentation` (delete your hand-written one) |
| does **not** generate | `Hashable` / `Equatable`, your query, your `perform()`, an initialiser |
| `#if` around the macro line | works for an **intent**: `#if !os(watchOS)` / `@AppIntent(schema: …)` / `#endif` above one `struct` [measured]; add `&& !os(tvOS)` when the target also builds for tvOS and the domain is not `video`. An **entity or enum** gets a plain counterpart with its own name on watchOS, see below |

## Platforms without App Schema

"The new Siri AI is available on iPhone, iPad, Mac, and visionOS" [Apple: WWDC 2026 Apple Intelligence Group Lab 35:34], and schemas follow it: every domain is unavailable on watchOS, and on tvOS only `video` is available, from 27.3 [Apple SDK]. `.assistant` is iOS-only and `.visualIntelligence` excludes visionOS.

On watchOS, declare the entity without a schema and give it its own type name:

```swift
// iOS, macOS, visionOS
@AppEntity(schema: .reminders.reminder)
public struct TodoAppEntity: Hashable { … }

// watchOS
public struct WatchTodoAppEntity: AppEntity, Hashable { … }
public typealias TodoAppEntity = WatchTodoAppEntity     // call sites stay the same
```

The separate name matters when the iOS app embeds the watch app: App Intents metadata lists types by name, so each version keeps its own entry.

For the watch version:

- **Spell out `@Property(title:)` and `typeDisplayRepresentation`**, which the schema macro supplies on the other platforms.
- **Keep the properties the watch uses.** Members that exist for the schema can stay out.
- **Leave out types and intents that only make sense with a schema**, such as an in-app search intent, with `#if !os(watchOS)`.
- **Share the rest.** Display, queries, equality and deferred loaders go in one `+Shared.swift` reached through the `typealias`. Declare `Transferable` and `URLRepresentableEntity` on each concrete type, because they are read at build time from the type itself.

To check the result, run the metadata inspector and confirm that one type claims each schema (`app-intents-testing`).

## The system domain is the cheap one

`.system.open`, `.system.search` / `.system.searchInApp` apply to almost any app with a search field and openable content, and they need no domain match at all.

`.system.searchInApp` is the current name of the search schema introduced in iOS 17 as `.system.search` — a rename, not a deprecation of the capability. [Apple: wwdc2026-343 14:50] It lets people search in your app through Siri "no matter which other domains you adopt, and even if you don't index your entities" — which makes it the highest-leverage single schema for an app that fits no domain.

```swift
@AppIntent(schema: .system.searchInApp)
struct SearchInAppIntent: ShowInAppSearchResultsIntent {
    static var searchScopes: [StringSearchScope] = [.general]
    var criteria: StringSearchCriteria

    func perform() async throws -> some IntentResult {
        // navigate to your own search UI with criteria.term
    }
}
```

`.system.open` and a plain `OpenIntent` do the same job of opening an item. Write the `OpenIntent` first: Spotlight results and card taps use it. Add the `.system.open` schema when you also want Siri to recognise the action as "open" by its schema.

## Deployment target

Check the domain's availability against your deployment target: `.reminders`, for example, is iOS 27+.

## If no domain fits

That is normal, and Siri, Shortcuts and Spotlight still have plenty to work with:

1. Well-named discoverable intents with real `IntentDescription` search keywords.
2. `@Property` coverage so Shortcuts can filter and Siri can read values.
3. `IndexedEntity` + `indexingKey:` for meaning-based Spotlight search ([spotlight](spotlight.md)).
4. `OpenIntent` / `DeleteIntent` so the standard verbs work.
5. `.system.searchInApp`.

6. Tools, for the actions people would ask Siri for (27.3+, `app-intents-system-surfaces`).

You can also adopt a schema for one part of the app that does match, such as its lists, and leave the rest as it is.
