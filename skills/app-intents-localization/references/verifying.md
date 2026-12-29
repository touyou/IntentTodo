# Verifying localization

The build does not check translations, so run these.

## The checker script

```bash
python3 scripts/check_intent_copy_localization.py --name MyApp --catalog MyApp/Localizable.xcstrings
```

Reads the keys the system will look up out of the built `Metadata.appintents` and diffs them against each linking target's `Localizable.xcstrings`. `--name` is the product name, `--app` takes a path instead. List all targets once in a JSON file and pass `--config` to check them together (format in `--help`). Reports missing keys and, for each language in the catalog, values that are empty or still marked `new`. A `needs_review` value ships as it is, so it is not listed.

It exits non-zero for missing keys only, so read the `UNTRANSLATED` rows too, or pass `--fail-on untranslated` in CI. Right after you add a language, name it with `--locale de`: a catalog that has no German yet does not reveal that you want it. After a clean build into your own `-derivedDataPath`, pass the bundle with `--app` instead of `--name`.

`--catalogs-only` needs no build: it checks that every String Catalog in the repository has a value in every language that any of them uses, so it can run on every pull request on a Linux runner. For a repository with several apps, run it once per app with `--root`. It cannot tell that a key is missing from a catalog; that takes the metadata, so keep the run above for after a build.

What it **cannot** see: `IntentDialog` strings, which are built inside `perform()` and never reach the metadata, and the text Xcode extracts by itself: `parameterSummary` sentences and Siri phrases are never *missing*, but can still be untranslated, so look at those in the catalogs. For dialogs, take stock of those with a temporary package catalog ([intent-copy](intent-copy.md)).

## Exporting

```sh
xcodebuild -exportLocalizations -project MyApp.xcodeproj -scheme MyApp \
  -localizationPath /tmp/loc -exportLanguage en -destination 'generic/platform=iOS'
```

- Swap `-exportLanguage ja` to inspect the translation side.
- **This command also updates the catalogs in your source tree**, so the extraction result is directly committable.
- Compare counts in `/tmp/loc/en.xcloc/Source Contents/Packages/<pkg>/…/Localizable.xcstrings` before and after a change to confirm a package's strings are now being picked up.

## Do not judge by unit counts

`ja.xliff` unit counts do **not** match catalog key counts:

- a String Set is **one** unit (the values are `<mrk>` children),
- a device variation is **two**.

So "the xliff has fewer units than the catalog has keys" is not evidence of missing translations.

## Machine checks that builds do not do

The ways translations break are all invisible to the compiler:

- a dropped `${applicationName}` or `${todo}` placeholder,
- a lost `%@` or a changed positional order,
- `&amp;` and friends leaking in from a tool,
- full-width Latin characters or half-width katakana,
- an English fragment left inside a `%@` because the sentence was assembled in Swift.

Read the catalogs directly and compare the placeholder *sets* between the source language and each translation before exporting. This is a few lines of script and it catches the whole class.

## UI tests: pin the app's language

Once a second language exists, the simulator launches the app in **the host machine's** preferred language. Every UI test that finds an element by an English accessibility label breaks at that moment.

```swift
app.launchArguments = [
    "--uitesting",
    "-AppleLanguages", "(en)",
    "-AppleLocale", "en_US",
]
```

And note that this breakage is **half silent**: any assertion written as `if element.waitForExistence(…) { XCTAssert… }` does not fail — it simply never runs (`app-intents-testing`). If you want to test the translated UI, add a separate test class that pins that language deliberately.

Comparing against a resource in a test has the same hazard: pin its locale explicitly (`resource.locale = Locale(identifier: "en")`) or the same test passes under `swift test` and fails through Xcode's test action.

## What still needs a device

- **How the words read in the Shortcuts app** in that language.
- **How Siri pronounces things.** A dialog can be grammatical and still be read badly (`app-intents-entities-and-search`).
- **Whether the translated phrases route.** Phrase routing is not automatable at all (`app-intents-testing`).
