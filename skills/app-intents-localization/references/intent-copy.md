# Intent copy: extraction and resolution

Extraction (which words Xcode collects) and resolution (where the system looks them up) are **two separate questions**.

## Resolution: the linking target's main bundle, enforced

`Metadata.appintents/extract.actionsdata` stores each string as `{"alternatives": [], "key": "Add Todo"}` — **no bundle, no table**. The system looks the key up in the main bundle of whichever target is running.

The compiler enforces the same thing:

```swift
// ❌ AppIntents requires 'LocalizedStringResource' to use the main bundle
public static var title: LocalizedStringResource {
    LocalizedStringResource("Complete Todos", bundle: .atURL(Bundle.module.bundleURL))
}
```

So intent copy goes in the app's / extension's / watch app's own `Localizable.xcstrings`.

Where the built app actually keeps it:

```
MyApp.app/ja.lproj/Localizable.strings                   intent copy (manual keys + parameterSummary)
MyApp.app/ja.lproj/AppShortcuts.strings                  Siri phrases (String Set)
MyApp.app/ja.lproj/nlu.appintents                        ja voice-understanding data
MyApp.app/ja.lproj/InfoPlist.strings                     CFBundleDisplayName etc.
MyApp.app/UI_UI.bundle/ja.lproj/…                        view-package UI copy
MyApp.app/PlugIns/*.appex/ja.lproj/…                     each extension's own intent copy
MyApp.app/Watch/MyWatchApp.app/ja.lproj/…                the watch app's
```

## Extraction: only `parameterSummary`, and only because of AppShortcuts

If the intents package has no `defaultLocalization` and no resources, **string extraction does not run for that module** — no `.stringsdata` files at all. The intent-related keys that do reach a catalog come from exactly two places:

| Source | Contents |
|---|---|
| `appshortcutstringsprocessor` | every intent's `parameterSummary` format strings, plus the `AppShortcuts` table |
| ordinary Swift extraction in the app target | anything literally written there, e.g. `shortTitle` in `AppShortcutsProvider` |

Everything else — `title`, `IntentDescription`, `categoryName`, `searchKeywords`, `@Parameter(title:/description:)`, entity and enum `DisplayRepresentation`, `IntentDialog` — is in **neither**.

**`parameterSummary` is duplicated into every linking target's catalog** with the same key. Change the wording in all of them together.

## The workflow

1. Add the keys to each linking target's `Localizable.xcstrings` with `extractionState: "manual"`.
2. Mark pure-interpolation keys (`%@`, from `DisplayRepresentation(title: "\(title)")`) `shouldTranslate: false`.
3. Run the checker after any intent-copy change:

   ```bash
   python3 scripts/check_intent_copy_localization.py --name MyApp --catalog MyApp/Localizable.xcstrings
   ```

   It reads the keys the system will look up out of the built metadata and diffs them against the catalog; `--config` covers every target in one run.
4. If symbol generation collides — intent copy commonly puts `todo` and `Todo`, or `category` and `Category`, in one catalog — set `STRING_CATALOG_GENERATE_SYMBOLS = NO` on those targets. The generated symbols are usually referenced nowhere.
5. **Fill in every linking target's catalog.**

### `IntentDialog` needs a different inventory method

Dialogs are built inside `perform()`, so they never appear in the metadata and the checker cannot see them. To take stock:

1. Temporarily add `defaultLocalization: "en"` + `resources: [.process("Resources")]` + an empty `Localizable.xcstrings` to the intents package.
2. Build. Xcode extracts everything, including the runtime dialog strings.
3. Read the key list; add the ones you need as manual keys in the real targets.
4. **Remove the package catalog again** once you have copied the keys.

### Keys to read from the build

- **Write the source copy in the source language.** With a `ja` source catalog, `TypeDisplayRepresentation(name: "Work")` shows English on Japanese devices until you add a `ja` value.
- **A numeric-format key is stored in its metadata spelling.** `TypeDisplayRepresentation(numericFormat: "\(placeholder: .int) 件の作品")` is looked up as `${int} 件の作品`, not as the Swift literal. Build, read the key out of `extract.actionsdata`, and only then add it to the catalog.

### Device names

Leave device names such as "iPhone" out of titles and descriptions ("Open on iPhone"): the same words are shown and read out on every device, and App Store Connect can reject an Apple trademark there (ITMS-90626).

## Sharing enum labels with your own UI

`AppEnum` inherits `CaseDisplayRepresentable`, which supplies `localizedStringResource` by default:

```swift
public protocol CaseDisplayRepresentable: CustomLocalizedStringResourceConvertible, CaseIterable, Hashable {
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] { get }
}
extension CaseDisplayRepresentable {
    public var localizedStringResource: LocalizedStringResource { get }
}
```

So `Text(option.localizedStringResource)` renders the `caseDisplayRepresentations` string — resolved from the app target's main bundle, i.e. **the manual key you already added**. Keeping a second copy of those words in a UI package's catalog is how Siri and the app end up saying different things.

(`CaseIterable` is transitively required too, so `allCases` works without adding the conformance.)

## Catalog key ordering

Xcode writes keys in `String.localizedStandardCompare` order — case-insensitive, lowercase first on ties — **not** codepoint order:

```
Xcode:  ["Delete", "Delete “%@”?", "Delete ${entities}", …]
sorted: ["Delete", "Delete ${entities}", "Delete “%@”?", …]     # $ (0x24) < “ (0x201C)
```

Python cannot reproduce ICU collation, so if you need to sort, pass the key list through Swift.

But catalogs written by a *script* are usually in codepoint order already, so a project can have both conventions in different files. **Match each file's existing order**; the check is that the diff contains no deleted lines (`git diff --numstat`, second column 0). Format as `json.dumps(..., indent=2, separators=(",", " : "))` with no trailing newline to match Xcode byte-for-byte.

## Adding a language

Adding to `knownRegions` and attaching catalogs to targets both modify the project file (`project.pbxproj`, or `project.xcproj` in the Xcode 27.2+ format). **Let Xcode make the change** (the localisation planner via `xcode-integration:translation-coordinator`).

Note also that **an extension's catalog may not live in its own folder.** Xcode's planner sometimes attaches one catalog to several targets via `membershipExceptions`, so a widget's strings can live in the watch app's file. Follow the target membership, not the directory name.
