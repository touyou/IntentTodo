---
name: app-intents-localization
description: Translate the words an App Intent shows and speaks. Use when intent names, descriptions, parameter labels, Siri responses or entity titles stay in the original language after the rest of the app is translated, when strings never show up in the String Catalog to be translated at all, when Siri phrases need to work in another language, when views live in a Swift package and their text is not being extracted, when a translated sentence still has English words stitched into it, or when adding a language to a project that uses App Intents.
license: MIT
---

# Localizing App Intents copy

Two facts decide almost everything here:

1. **Intent copy is resolved from the *main bundle* of whichever target links it** — the compiler checks this. UI copy in a package works differently ([package-ui-copy](references/package-ui-copy.md)).
2. **Almost none of it is extracted automatically.** Only `parameterSummary` lands in a String Catalog by itself. Everything else needs manual keys.

So the words belong in the catalog of each target that links the intents, and a script checks that none is missing.

Assumes the rules in `app-intents-centric-design`.

The setup described here is an app with its intents in a Swift package; the same lookup applies to a framework, because it is the running target's main bundle that counts. Inside `perform()`, `systemContext.locale` gives the locale the action runs in [Apple: IntentSystemContext].

## What is extracted, and what is not

| Copy | Auto-extracted? | Where it resolves |
|---|---|---|
| `parameterSummary` format strings | ✅ by `appshortcutstringsprocessor`, into **every linking target's** catalog | main bundle |
| App Shortcut phrases | ✅ into `AppShortcuts.xcstrings` (a String Set) | main bundle |
| `shortTitle` | ✅ when the provider is in the app target (ordinary Swift extraction); add it by hand when it is in a package | main bundle |
| intent `title` | ❌ | main bundle |
| `IntentDescription`, `categoryName`, `searchKeywords` | ❌ | main bundle |
| `@Parameter(title:)` / `@Parameter(description:)` | ❌ | main bundle |
| entity / enum `DisplayRepresentation`, `typeDisplayRepresentation` | ❌ | main bundle |
| `IntentDialog` (built inside `perform()`) | ❌ — and invisible to the checker script too | main bundle |
| UI copy in a **view** package | ❌ unless the package has its own catalog | that package's bundle |

If the intents live in a package with no `defaultLocalization` and no resources, **string extraction never runs for that module at all** — no `.stringsdata` files are produced. The keys come from the target's catalog instead.

## Where the system looks

The built metadata stores the key, and the system looks it up in the main bundle of the target that runs the intent. The compiler checks it: a `LocalizedStringResource` with another bundle gives "AppIntents requires 'LocalizedStringResource' to use the main bundle".

A catalog in the intents package is still useful as an extraction tool: Xcode fills it with all the keys, you copy them to the targets, and then remove it ([intent-copy](references/intent-copy.md)).

## The shape that works

1. **Put manual keys in each linking target's `Localizable.xcstrings`** (`extractionState: "manual"`). Every target that links the intents needs its own copy: the app, each extension, the watch app.
2. **Keep duplicated copy identical across those catalogs.** The same `parameterSummary` key appears in every linking target's catalog; so change them together.
3. **Check for gaps mechanically.** 

   ```bash
   python3 scripts/check_intent_copy_localization.py --name MyApp --catalog MyApp/Localizable.xcstrings
   ```

   It reads the keys out of the built metadata and diffs them against that target's catalog. With several targets, list them once in a JSON file and pass `--config` (format in `--help`). For a language you have just added, add `--locale de`. `--catalogs-only` finds untranslated keys without a build, so it fits CI; details in [verifying](references/verifying.md).
4. **Mark interpolation-only keys `shouldTranslate: false`.** `DisplayRepresentation(title: "\(title)")` produces the key `%@`, which is not translatable.
5. **Set `STRING_CATALOG_GENERATE_SYMBOLS = NO`** on those targets if you hit symbol-generation collisions — intent copy routinely puts `todo` and `Todo` in one catalog, and the generated symbols are usually unused anyway.
6. **UI copy in a view package needs the package's own catalog *and* an accessor** — different problem, same file: [package-ui-copy](references/package-ui-copy.md).

## Let the translation do the grammar

```swift
// ❌ the key becomes "You have no %@s." — the "s" and the noun stay English
let noun = "incomplete todo"
IntentDialog(full: "You have no \(noun)s.")

// ❌ same problem
let verb = count == 1 ? "is" : "are"

// ✅ let inflection do it
IntentDialog(full: "You have ^[\(pending) pending todo](inflect: true).")

// ✅ or localise the fragment itself, so it is a key
let noun = String(localized: count == 1 ? "todo" : "todos")
```

A translated `"You have no %@s."` reads as "*incomplete todo*はありません。" — grammatical in neither language. Plurality and inflection belong to the translation, not to the code.

Same rule for accessibility labels: `label += ", completed"` bakes in an English separator and word order. Localise the pieces and join with `parts.formatted(.list(type:width:))`.

## Siri phrases are variations, not translations

`AppShortcuts.xcstrings` is a **String Set**: one key per action, many spoken forms. Write the forms people say in each language.

```
Add a todo in ${applicationName}     →  ${applicationName}でやることを追加
How many todos do I have in ${...}   →  ${applicationName}のやることは何件
```

- **Every value must contain `${applicationName}`** (Apple's requirement; phrases without it are rejected).
- Keep `${todo}` / `${filter}` parameter placeholders.
- **Vary the vocabulary, not the endings.** The English set uses `Snooze` / `Delay` / `Star` / `Favorite` — genuinely different words, each adding a recognition path. Mechanically translated, they collapse into one word with different particles, which adds nothing.
- Compare variations only **within the same parameter shape**. A phrase with `${filter}` and one without are deliberately different, not duplicates.

Details and examples: [siri-phrases](references/siri-phrases.md).

## References

| File | Covers |
|---|---|
| [intent-copy](references/intent-copy.md) | where each kind of copy resolves, the manual-key workflow, the temporary-extraction trick for `IntentDialog`, catalog key ordering, sharing enum labels with the UI, keys whose spelling differs from the literal, device names |
| [package-ui-copy](references/package-ui-copy.md) | why a view package needs both a catalog and an accessor, the `String`-typed-property trap, `LocalizedStringKey`-only interpolations |
| [siri-phrases](references/siri-phrases.md) | String Sets, `${applicationName}`, writing variations that add recognition paths, names people say |
| [verifying](references/verifying.md) | `-exportLocalizations`, the checker script, what unit counts do and do not mean, UI tests and host language |
