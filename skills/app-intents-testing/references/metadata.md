# Rung 0 — the built metadata

App Intents are not the Swift types you wrote — they are the `Metadata.appintents` bundle the build produced. Reading it directly catches things nothing else reports.

```bash
python3 scripts/inspect_appintents_metadata.py --find MyProject -v
python3 scripts/inspect_appintents_metadata.py path/to/MyApp.app -v

# or, by hand:
python3 -c "import json;d=json.load(open('<…>/MyApp.app/Metadata.appintents/extract.actionsdata'));\
print({k:len(v) for k,v in d.items() if isinstance(v,(list,dict))})"
```

`actions` describes ordinary intents; `autoShortcuts` describes the preconfigured App Shortcuts supplied by `AppShortcutsProvider`. Zero App Shortcuts is valid if none are declared. Verify the expected type and parameters, not only a nonzero count.

**Read it from a clean build.** An incremental build can leave a package's `*.appintents` unregenerated after its dependency changed, and the app's merged metadata then mixes stale entries with fresh ones — a type rename showed up as *both* identifiers present with `autoShortcuts` naming the old one, which is indistinguishable from a genuine failure. Deleting the output does not force regeneration; build into a fresh `-derivedDataPath`. Check mtimes before trusting a reading.

## What each anomaly means

| Reading | Means |
|---|---|
| `autoShortcuts: 0` while the package's own bundle shows the expected entries | the `AppShortcutsProvider` is in a package. It must be in the app target (`app-intents-execution-and-processes`) |
| an entity with `0 props` | no queryable property surface; inspect property macros. Identity, display representation and separately supplied Spotlight attributes are distinct |
| no `assistantDefinedSchemas` entry on a type annotated `@AppEntity(schema:)` | the schema conformance did not land, even though `displayTypeName` shows the macro ran |
| **two distinct types** claiming the same schema | inspect duplicate schema adoption; this is separate from a same-named cross-platform type collision |
| an entity's schema/properties disappeared after adding a platform | compare per-target inputs: a same-named fallback can replace the earlier entry wholesale, leaving only one merged type (`app-intents-entities-and-search`) |
| `actionSummary.wrapper.otherParameterIdentifiers` shorter than the `@Parameter` list | inspect the full summary, including inline parameters and conditional branches; the trailing-block count alone is not the full allowlist (`app-intents-parameters-and-prompts`) |
| an action present in the package bundle but missing from the app bundle | target membership, or the dependency is linked dynamically without an `includedPackages` entry. A statically linked dependency merges with no declaration at all, so adding `includedPackages` is not the fix by itself (`app-intents-execution-and-processes`) |
| `extract.packagedata` with a non-empty `includes` in an app whose packages are linked statically | an `AppIntentsPackage` declaration that can hide the whole app from Shortcuts and Siri once it is distributed (`app-intents-execution-and-processes`, packaging) |
| a value type printed as a dotted system entity name (`GeoToolbox.PlaceDescriptorEntity`) | fine on an entity `@Property`; on an App-Shortcut-registered intent's `@Parameter` it breaks SSU training |
| `com.apple.appintents.entity.Syncable` next to an entity | `SyncableEntity` landed |

**Correct metadata in a local build is not proof for the distributed one.** Repeat the reading, and open the Shortcuts app, on a TestFlight install.

None of these break the build, produce a warning, or show up in `XcodeRefreshCodeIssuesInFile`.

## Where the files are

| Path | Contents |
|---|---|
| `MyApp.app/Metadata.appintents/extract.actionsdata` | the unified metadata the system reads |
| `MyApp.app/Metadata.appintents/root.ssu.yaml` | Siri understanding source, including the parameter `variables` |
| `MyApp.app/Metadata.appintents/nlu/` | voice-understanding assets — **single-locale apps only** |
| `MyApp.app/<locale>.lproj/nlu.appintents/` | the same assets in a **localised** app |
| `<Pkg>.appintents/Metadata.appintents/extract.actionsdata` | one per package / target, before aggregation |

The `nlu` split matters: looking only inside `Metadata.appintents` in a localised app makes it look as though the assets were never generated. Success in the build log reads `Archiving all locales` → `archived N locales`.

## Judge SSU questions only on a clean build

`AppIntentsSSUTraining` does not re-run when `Metadata.appintents` is unchanged, and the incremental log **replays the previous output**. Use a throwaway derived-data path so you do not disturb the shared one:

```bash
xcodebuild -project MyApp.xcodeproj -scheme MyApp \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max,OS=27.0' \
  -derivedDataPath /tmp/CleanDD CODE_SIGNING_ALLOWED=NO build
```

Then check for `must match regular expression`, `Could not archive SSU` and `emitted errors` — the tool exits 0 either way, so `BUILD SUCCEEDED` proves nothing here.

> **Do not carry `CODE_SIGNING_ALLOWED=NO` over to `test`.** It is correct for `build` — metadata
> extraction and SSU training do not need a signature — but it also skips re-signing the UI test
> runner, which then keeps the `com.apple.XCTRunner` template identity instead of
> `<app-bundle-id>.xctrunner`. AppIntentsTesting checks that binding and rejects the run with
> `AppIntentsServicesSecurityErrorDomain Code=803 "Unable to run internal tests on a Customer build"`,
> and none of the bundle's checks can run.

## Comparing before and after

The metadata is the right place to verify most structural changes, because the diff is mechanical: property counts per entity, schema claims per type, parameter identifiers per action. When a change is supposed to alter one of those and does not, that is the finding.

If you need to isolate the merge behaviour itself, `appintentsmetadataprocessor` can be invoked directly with the real build's arguments and only the input list changed — that is how the input-order rule was established (`app-intents-entities-and-search`).
