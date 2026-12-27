---
name: app-intents-testing
description: Find out whether App Intents actually work, and see what the system read from the build. Use when the build succeeds but a feature never appears in Shortcuts, Siri or Spotlight, when an action shows up but its parameters or values are missing, when you want automated tests for intents instead of checking by hand, when writing AppIntentsTesting or XCUITest cases for intents, when a test passes but the feature is visibly broken, when you need to see what the build actually told the system, when running the Siri Metadata Analyzer (sirimetadataanalyzer) or SiriEvaluations, or when you are trying to settle a question like "does that surface support this?" without guessing.
license: MIT
---

# Verifying App Intents

A green build says that the code compiles. This skill shows how to see what the system made of it.

Assumes the rules in `app-intents-centric-design`.

## The ladder

[Apple: wwdc2026-240 24:13–25:57, "progressive validation"]

| Rung | Tool | Proves |
|---|---|---|
| **0** | the built metadata | that the system was told about it at all |
| 0.5 | **`xcrun sirimetadataanalyzer`** (27.3+) | that Siri's model can read the tools' metadata: titles, descriptions, entity properties, overlap with system schemas |
| 1 | **AppIntentsTesting** | intent execution and entity/query integration in a live app process; no Siri language routing |
| 2 | **Shortcuts app** | the shape of the intent: parameters, parameter summary, action list |
| 3 | **Spotlight** | that content is indexed and findable |
| 4 | **Siri**, scripted with **SiriEvaluations** (27.3+, device only) | natural language, entity resolution, onscreen references, cross-app — end to end |

**AppIntentsTesting does not exercise rung 4.** "Be sure to test your intents **manually** with Siri and the Shortcuts app" [Apple: wwdc2026-295 24:46]. AppIntentsTesting's public API contains no phrase / utterance / shortcut symbol at all, and it looks intents up by **type name** — the `AppShortcutsProvider` phrase path is structurally out of reach.

**Rung 0.5 and rung 4 have their own tools from 27.3**:

- **`xcrun sirimetadataanalyzer <App>.app`** reads the *built* metadata, needs no device, and exits `0` whenever it could run, so count the findings in its JSON. It only looks at intents that are tools (`ToolIntent`, `app-intents-system-surfaces`): with zero tools it reports a single `SMA109` and checks nothing else. Run it in the development language too — with `--language ja` the English-only rules are skipped. A finding you decide to keep goes in a `--config` file with a reason, not in a different description. Details: [references/siri-metadata-analyzer.md](references/siri-metadata-analyzer.md).
- **SiriEvaluations** drives the real Siri on a device (not the simulator) from a Swift Testing target whose deployment target is 27.3: scenarios of `UserTurn`s with `Calls` / `Finds` / `OnScreen` / `Loads` / `SiriResponse` expectations, graded into an evaluation report. It is the first automated route to rung 4. Siri is nondeterministic, so treat one failing paraphrase as a signal, not a verdict [Apple: Xcode 27.3, `siri-evaluations` skill].

Below the ladder sit two static checks that cost nothing (paths are relative to this skill's directory; run from your project root with the script's full path, so that `.` is your project):

```bash
python3 ../app-intents-centric-design/scripts/audit_intents.py .              # architectural rules
python3 ../app-intents-centric-design/scripts/audit_intents.py . --coverage   # which surfaces exist at all
python3 scripts/inspect_appintents_metadata.py --find MyProject               # what the system will read
```

`--coverage` answers a different question from the rest of the ladder: not "does this work" but "does this exist". A declaration it reports as reached has still proved nothing about runtime behaviour.

**Cover every intent at rung 1.** For each intent, `run()` it and assert on what the system can now see: `result.value`, `entities(identifiers:)`, `suggestedEntities()`, `spotlightQuery(_:)`, and the screen through `XCUIApplication` where navigation is the point. When every action is an intent, the intent list is the app's whole public action surface — the one Siri, Shortcuts, widgets and agents use — so a suite that runs each intent covers what they can do. It is not the in-app `Button(intent:)` path; that one stays a UI test. Service logic and its edge cases stay in fast unit tests.

**Try tools with Siri on a device from the first one you add**: run the app from Xcode, or install it as an internal TestFlight tester, on 27.3 or later with Apple Intelligence. In these builds Siri uses the tools in place of your App Shortcut phrases, so try the phrases in an external TestFlight install. External TestFlight and App Store installs do not call tools yet: Apple opens App Store submissions for that in spring 2027 and has not said whether a version released earlier needs a new submission (checked 2026-12-27: [Siri AI Developer Preview](https://developer.apple.com/documentation/appintents/siri-ai-developer-preview), [Apple News, 2026-11-03](https://developer.apple.com/news/?id=gdk2umrf)). <!-- Delete the external / App Store sentences once those installs call tools. --> Ship the tools meanwhile (`app-intents-system-surfaces`), and run the scenarios again after an OS update, since Apple may still adjust Siri's behaviour.

**Before doing anything by hand, ask what could be a test instead.** Manual checks do not catch regressions; tests do. A surprising amount of what looks like it needs a device — entity id resolution, suggestions, Spotlight indexing, transient entity values, onscreen annotations, tri-state parameter clearing — is reachable from AppIntentsTesting.

## Symptom → rung

| Symptom | Start at |
|---|---|
| Ordinary action absent from the Shortcuts action list | rung 0 — check `actions`, discoverability, and `includedPackages` for a framework |
| Preconfigured App Shortcut or its phrases absent | rung 0 — check `autoShortcuts`, then phrase routing |
| Action present, fields missing | rung 0 — `actionSummary.wrapper` (`app-intents-parameters-and-prompts`) |
| Shortcuts cannot filter on a value | rung 0 — the entity's property count |
| Schema conformance seems not to apply | rung 0 — `assistantDefinedSchemas`, and check for two types claiming one schema |
| Widget/Live Activity button does nothing | rung 1 — `entities(identifiers:)` |
| Parameter picker blank | rung 1 — `suggestedEntities()` |
| Content missing from search only | rung 1 — `spotlightQuery(_:)`, polled |
| Button in the app does nothing, Siri works | **UI test** — AppIntentsTesting cannot see this |
| **Empty picker / no results / an entity that will not resolve, on a real surface** | the [query call log](references/query-call-log.md) — separate "never called" from "returned nothing" before anything else |
| A test is green but the feature is broken | [tests-that-lie](references/tests-that-lie.md) |

**Before debugging why a query returned the wrong thing, establish that it was called.** Those two failures look identical from every surface and have opposite fixes. Recording each call in the app (DEBUG only, `UserDefaults` + `#function`) settles it in one read, including when the caller was an extension process — which the metadata cannot tell you and the donation stream does not cover, since it records intent execution rather than query calls.

## What stays manual

After automated checks, keep manual coverage for these system experiences; this list is not a claim that all other paths are automatable:

1. **App Shortcut phrase routing** — say one phrase to Siri (on 27.3+, a SiriEvaluations scenario on a device can script this).
2. **How system UI actually looks** — dialog read aloud, snippet rendering, control appearance.
3. **Anything the simulator lacks** — Visual Intelligence, and the real Control Center gesture path.

Record the remaining checks by caller and destination. Passing `run()` does not verify a widget, control or Live Activity button’s actual invocation path.

## Method for settling "does surface X do Y?"

1. Build the smallest probe that isolates **one** variable.
2. Run the *same* intent from two callers, changing nothing else.
3. Run it on the current release, and note the version with the result.

Three things that keep the answer clean:

- **Start from the documentation**, and use the probe for what it leaves open.
- **Vary one thing.** Observing *that* something happens and concluding *why* are two experiments.
- **Keep your own command line the same as Xcode's.** Test runs need code signing: leave `CODE_SIGNING_ALLOWED=NO` to plain builds.

And when a measurement comes back empty, check whether the thing you are reading is even written yet. A memory-mapped file's `mtime` does not follow its writes, and some system streams are generated minutes later. A **positive control** — run the thing that definitely should appear — only helps if it is also given time to appear.

## Scripts

| Script | Answers |
|---|---|
| `scripts/inspect_appintents_metadata.py` | what the build actually told the system: counts, schema conformances, entity properties, parameter summaries, App Shortcut phrases, per-target aggregation |
| `scripts/dump_query_call_log.py` | which query methods the system actually called, from which process, and how many values came back. Needs the app to record them ([query-call-log](references/query-call-log.md)) |
| `scripts/inspect_donation_stream.py` | whether a run was recorded as a donation. **Simulator, verification only** — it reads a private path that can vanish on any OS update. Keep it out of shipping code |
| `../app-intents-centric-design/scripts/audit_intents.py` | 21 static rules, and surface coverage |

```bash
python3 scripts/inspect_appintents_metadata.py --find MyProject
python3 scripts/inspect_appintents_metadata.py path/to/MyApp.app -v

python3 scripts/dump_query_call_log.py --group group.com.example.App --empty-only

python3 scripts/inspect_donation_stream.py --snapshot /tmp/donations-before
# … perform exactly one action …
python3 scripts/inspect_donation_stream.py --diff /tmp/donations-before
```

`inspect_appintents_metadata.py` shows what a green build does not: App Shortcuts that did not reach the app, an entity that exposes zero properties, a parameter absent from the Shortcuts editor, a schema conformance that did not land, two types claiming the same schema.

## References

| File | Covers |
|---|---|
| [metadata](references/metadata.md) | rung 0 in full: what to read, what each anomaly means, doing it without the script |
| [query-call-log](references/query-call-log.md) | recording the system's calls into your queries, so "never called" and "returned nothing" stop looking alike |
| [appintents-testing](references/appintents-testing.md) | setup, the string-keyed API, common pitfalls, what to cover, getting to a known state, platform limits |
| [siri-metadata-analyzer](references/siri-metadata-analyzer.md) | rung 0.5: running `sirimetadataanalyzer`, what it does not check, suppressing a finding with a reason, the `todo` placeholder false positive |
| [tests-that-lie](references/tests-that-lie.md) | conditional assertions, fixed sleeps, localised labels, missing scheme entries, parallelisation, a test that reached the network |
| [templates](references/templates.md) | an AppIntentsTesting base class and a representative case |
