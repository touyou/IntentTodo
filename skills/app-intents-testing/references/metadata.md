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

**Read it from a clean build.** An incremental build can leave a package's `*.appintents` unregenerated after its dependency changed, and the app's merged metadata then mixes stale entries with fresh ones; build into a fresh `-derivedDataPath`.

## What each anomaly means

| Reading | Means |
|---|---|
| `autoShortcuts: 0` while the package's own bundle shows the expected entries | the app is not picking up the package's App Shortcuts. Check that the app links the package, or for a framework that its package is in `includedPackages` (`app-intents-execution-and-processes`) |
| an entity with `0 props` | no queryable property surface; inspect property macros. Identity, display representation and separately supplied Spotlight attributes are distinct |
| no `assistantDefinedSchemas` entry on a type annotated `@AppEntity(schema:)` | the schema conformance did not land, even though `displayTypeName` shows the macro ran |
| **two distinct types** claiming the same schema | keep the schema on one of them |
| an entity's schema/properties disappeared after adding a platform | two platforms declare the type under one name; give the counterpart its own name (`app-intents-entities-and-search`) |
| `actionSummary.wrapper.otherParameterIdentifiers` shorter than the `@Parameter` list | inspect the full summary, including inline parameters and conditional branches; the trailing-block count alone is not the full allowlist (`app-intents-parameters-and-prompts`) |
| an action present in the package bundle but missing from the app bundle | for a framework, add its package to the app's `includedPackages`; for a static package, check target membership and linking (`app-intents-execution-and-processes`) |
| `extract.packagedata` in the app | the packages the app lists in `includedPackages` |
| `com.apple.appintents.entity.Syncable` next to an entity | `SyncableEntity` landed |

## Where the files are

| Path | Contents |
|---|---|
| `MyApp.app/Metadata.appintents/extract.actionsdata` | the unified metadata the system reads |
| `MyApp.app/Metadata.appintents/root.ssu.yaml` | Siri understanding source, including the parameter `variables` |
| `MyApp.app/Metadata.appintents/nlu/` | voice-understanding assets — **single-locale apps only** |
| `MyApp.app/<locale>.lproj/nlu.appintents/` | the same assets in a **localised** app |
| `<Pkg>.appintents/Metadata.appintents/extract.actionsdata` | one per package / target, before aggregation |

The `nlu` split: in a localised app, look in the `.lproj` folders. Success in the build log reads `Archiving all locales` → `archived N locales`.

## Comparing before and after

The metadata is the right place to verify most structural changes, because the diff is mechanical: property counts per entity, schema claims per type, parameter identifiers per action. When a change is supposed to alter one of those and does not, that is the finding.
