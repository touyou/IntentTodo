---
name: app-intents-centric-design
description: Design an Apple platform app (iOS/iPadOS/macOS/watchOS/visionOS) so that everything a person can do is an App Intent and everything they act on is an App Entity, then reach Siri, Shortcuts, widgets, controls, Spotlight and Apple Intelligence from that one definition. Use when you want to make your app's features usable from Siri or the Shortcuts app, are adding App Intents to an app for the first time, are moving actions out of view models or URL handlers, want a review of an existing App Intents adoption, or are deciding what should be an intent at all. Start here when you are not sure which part of App Intents your question belongs to — this skill holds the rules that apply everywhere and points at the sibling skill that covers each specific job.
license: MIT
---

# App Intent-centric design

## What this is

In the Liquid Glass era, UI chrome dissolves into the background and **content + actions become the product surface**. App Intents stopped being "the Shortcuts layer": they are the substrate that powers Siri, widgets, controls, Live Activities, Spotlight, the Action button, Visual Intelligence and visionOS ornaments from one definition.

This skill applies **App Intent-centric design**, which fuses:

- **App Intent Driven Development** (SwiftLee) — intents as the unit of code reuse and system integration.
- **Action-Centered Design** (Vidit Bhargava) — design starts from actions, not screens.
- **Model-based UI design** — the use-case sentence "*who* can *do what* to *which thing*" maps onto `AppEntity` (noun) + `AppIntent` (verb).

**Why put App Intents at the centre?** Because it is the shape Apple builds its system experiences on. An app that describes its actions and content the way Apple documents gets the most out of Siri, Spotlight, Shortcuts and Apple Intelligence, today and with each release that adds a surface. So these skills start from Apple's documented way of doing things, and when a choice is open they pick the one that lets the system do more with your app.

Intent + Entity is the **atomic design unit**. UI and platform are later layers that compose those atoms for one surface.

## Where to go for what

This skill is the entry point and the cross-cutting rules. Each job below has its own skill; invoke it directly if you already know which one you need.

| What you are doing | Skill |
|---|---|
| Working out *with someone* which intents this app should have, taking an inventory of an existing adoption, going from screens to actions | `app-intents-design-session` |
| Deciding where an action should appear — widget, Control Center, Watch, Live Activity, Action button, camera, Focus | `app-intents-system-surfaces` |
| Letting Siri's model call your intents as tools (27.3+), app skills for Siri | `app-intents-system-surfaces` |
| Choosing `supportedModes` / `allowedExecutionTargets`, registering `@Dependency`, laying out packages, platform guards | `app-intents-execution-and-processes` |
| Running intents from your own SwiftUI UI, navigation, dialogs / snippets / notifications | `app-intents-ui-and-feedback` |
| Adding parameters, parameter summaries, asking the person to confirm or choose, partial updates | `app-intents-parameters-and-prompts` |
| Modelling content as entities, Spotlight, queries, `AppEnum`, App Schema domains, scale | `app-intents-entities-and-search` |
| Proving any of it works: AppIntentsTesting, UI tests, metadata inspection, the Siri Metadata Analyzer, SiriEvaluations | `app-intents-testing` |
| Translating intent names, descriptions, Siri responses and phrases | `app-intents-localization` |

### Symptom → skill

Most of these leave the build green, so the symptom rarely names the cause.

| Symptom | Usually | Skill |
|---|---|---|
| Tapping a button does nothing at all, no error | a dependency missing in that process, or a manual `perform()` | `app-intents-ui-and-feedback` |
| A widget or control button does nothing | dependency not registered in that process | `app-intents-execution-and-processes` |
| `Failed to retrieve dependency of type X` in the log | same | `app-intents-execution-and-processes` |
| The action never appears in the Shortcuts app | inspect `actions`, discoverability and target membership; for intents in a framework, `includedPackages`; for a preconfigured App Shortcut, `autoShortcuts` | `app-intents-execution-and-processes`, then `app-intents-testing` |
| Parameters exist in code but cannot be edited in Shortcuts | missing from `parameterSummary` | `app-intents-parameters-and-prompts` |
| Shortcuts cannot filter or read a value | the member is not a `@Property` | `app-intents-entities-and-search` |
| A parameter picker is empty | no `suggestedEntities()` | `app-intents-entities-and-search` |
| Content is missing from Spotlight or Siri only | index or schema conformance did not land | `app-intents-entities-and-search`, `app-intents-testing` |
| The app opens when it should not, or does not open when it should | `supportedModes` | `app-intents-execution-and-processes` |
| An action worked but a control or widget still shows the old value | reload fan-out | this skill, [side-effects](references/service-and-side-effects.md) |
| Nothing was said or shown after the action | that surface has its own way to give feedback | `app-intents-ui-and-feedback` |
| Everything is translated except the intent's own words | intent copy needs its keys in the app's catalog | `app-intents-localization` |
| Siri never calls an action it should (27.3+) | not yet a tool or a primary-domain schema intent, or metadata the model cannot read. If both are fine, check how the build was installed: Siri calls tools in development and internal TestFlight builds, and App Store installs are to follow (as of 2026-12-27, [Apple](https://developer.apple.com/documentation/appintents/siri-ai-developer-preview)) <!-- delete the install check once App Store installs call tools --> | `app-intents-system-surfaces`, then `app-intents-testing` (analyzer) |
| Siri shows an item with only a title and subtitle, and you want your own design | no snippet: `SnippetIntent` for an action's result, `CardSnippet` on the entity for the item itself (27.3+) | `app-intents-ui-and-feedback` (snippets) |
| Build is green, feature does not exist | any of the above | `app-intents-testing` |

## Start at the smallest level that is true for this project

Three of the eleven rules below exist only because of a second *process*; a one-target app owes the other eight. Find the level, apply that level's rules, and stop.

| Level | The project has | Rules that apply |
|---|---|---|
| **0** | one app target | all but 4, 6, 10 |
| **1** | + widget / control / Live Activity | + 4, 6, 10 |
| **2** | + a second platform | + availability guards (`app-intents-execution-and-processes`) |
| **3** | + Spotlight / schemas / Visual Intelligence | + entity-surface quality (`app-intents-entities-and-search`) |

A minimum viable adoption is one service, one intent, one `AppShortcutsProvider` and one `Button(intent:)` — a single file's worth, shown in [adoption-levels](references/adoption-levels.md). Retrofitting an existing app starts there too, by inventorying where actions live today (view models, URL handlers, menu commands) rather than by designing a new surface.

## Core rules

Eleven rules that let the system do the most with your intents. **From** is the level at which each starts to apply; **audit** names the `audit_intents.py` rule that checks it, where one can.

| # | From | Rule | Why | Detail |
|---|---|---|---|---|
| 1 | 0 | Every user-visible action is an `AppIntent`; UI triggers it with `Button(intent:)` | One definition then serves the app, Siri, Shortcuts, widgets, controls and AppIntentsTesting | [actions-and-intents](references/actions-and-intents.md) |
| 2 | 0 | One action = one intent, whichever surface calls it | The system resolves the entity from its `id` before `perform()`, so every caller can use the same type | [actions-and-intents](references/actions-and-intents.md) |
| 3 | 0 | Intents stay thin; a `@MainActor` service owns persistence + side effects | `perform()` can be retried, and the logic is testable by itself | [side-effects](references/service-and-side-effects.md) · audit `swiftdata-in-intent` |
| 4 | 1 | Register `@Dependency` in **every** process that may execute the intent | The system chooses the process, and each process has its own `AppDependencyManager` | `app-intents-execution-and-processes` |
| 5 | 0 | One `AppShortcutsProvider` per app, next to the intents its shortcuts use | Shortcuts are then ready as soon as the app is installed [Apple: App Shortcuts] | `app-intents-execution-and-processes` · audit `app-shortcuts-limits` |
| 6 | 1 | Share intents the way Apple packages them: a static Swift package as it is, a framework with `AppIntentsPackage` and `includedPackages` | The app, its extensions and your other apps all use one definition | `app-intents-execution-and-processes` (packaging) · audit `app-intents-package-included` |
| 7 | 0 | Let the system run the intent: `Button(intent:)` in UI, `try await intent(donate:)` from code | Parameters are resolved first, and `Button(intent:)` gives the intent its `@Dependency`; a direct `perform()` call skips both | `app-intents-ui-and-feedback` · audit `manual-perform` |
| 8 | 0 | Ask for confirmation where the person is: `requestConfirmation` for Siri and Shortcuts, `.confirmationDialog` in your own UI | People are asked once, in the place they are looking at | `app-intents-parameters-and-prompts` |
| 9 | 0 | Return a dialog, a value and (where it helps) a snippet; let widgets and controls answer with their own redraw | Each surface shows the feedback it is designed for, from one intent | `app-intents-ui-and-feedback` |
| 10 | 1 | A data mutation reloads timelines **and** controls | They are separate APIs, and the system reloads only the widget or control that ran the intent | [side-effects](references/service-and-side-effects.md) · audit `widget-reload-coverage` |
| 11 | 0 | Donate the actions people take in your app's UI | Donations are what the system predicts from; it records Siri and Shortcuts runs itself [Apple: Donations and discovery], and `Button(intent:)` taps too, so this is about UI that bypasses an intent | [side-effects](references/service-and-side-effects.md) · audit `donate-inside-perform` |

Rules 1, 2 and 4 are design decisions that no linter can check, and the ones that are most work to change later.

## Workflow

1. **Find the actions, not the screens.** Write use cases as "*who* can *do what* to *which thing*". Verbs are intent candidates, nouns are entity candidates. Drop anything whose only value is "navigate here". ([actions-and-intents](references/actions-and-intents.md); to do this *with* the person — question sets, gap triage, artifact templates — use `app-intents-design-session`)
2. **Design from the smallest surface outward** — complication → widget → control → Live Activity → Shortcuts/Siri → Spotlight → visionOS → main app UI. Constraint is the clarifier; the main app is the most permissive surface and therefore the least informative one to start from. (`app-intents-system-surfaces`)
3. **Define the minimal entity surface.** `id` + `displayRepresentation` + the few `@Property` members the system actually reads. (`app-intents-entities-and-search`)
4. **Put the logic in a service, inject it with `@Dependency`.** Register it synchronously at each process entry point. ([side-effects](references/service-and-side-effects.md), `app-intents-execution-and-processes`)
5. **Choose mode and process per intent** — `supportedModes` decides foregrounding, `allowedExecutionTargets` decides the process. They are different questions. (`app-intents-execution-and-processes`)
6. **Claim the semantics the system already knows** — `OpenIntent`, `DeleteIntent`, `SetValueIntent`, media/camera conformances, a schema domain if one genuinely matches. Reach is usually a new conformance on an intent you already have, not a new intent. (`app-intents-system-surfaces`, `app-intents-entities-and-search`)
7. **Compose the app UI last**, out of the now-stable intent set. (`app-intents-ui-and-feedback`)
8. **Climb the verification ladder** to see that the system picked it up. (`app-intents-testing`)
9. **Every later feature starts again at step 1.** Write its use-case row first, then the intent, then the UI that runs it (state that only the screen holds, such as a sheet or a text field, stays in the view). Keep the triage in a baseline and check it before each PR (`audit_intents.py --gap --check`, `app-intents-design-session` → gap-analysis).

## Use the API made for the job

When you are about to write something by hand, check here first: the framework usually has a type for it.

| You want to | Use | Because |
|---|---|---|
| run an intent's logic from other code | call the service both share, or `try await intent(donate:)` | the system fills in `@Dependency` on dispatch, not on a direct `perform()` (`app-intents-ui-and-feedback`) |
| call one action from a widget that knows only an id | the same intent with a partial entity | the system re-resolves it from the id ([actions-and-intents](references/actions-and-intents.md)) |
| share state between intents and views | `@Dependency`, registered at each entry point | a `shared` singleton is a different instance in each process (`app-intents-execution-and-processes`) |
| show that a control's value could not be read | `throw` in the value provider | the system knows how to show that; `?? 0` reads as "all done" (`app-intents-system-surfaces`) |
| limit code to platforms that have an API | `#if canImport(X) && os(…)` | a framework can be present without the type you need (`app-intents-execution-and-processes`) |
| open one of your items from anywhere | `OpenIntent` | Spotlight, Siri and Shortcuts understand it; a custom URL scheme they do not (`app-intents-system-surfaces`) |
| open the app from a widget | `Link` / `widgetURL(_:)` | what Apple recommends for that (`app-intents-system-surfaces`) |
| let the system suggest an action | `donate()` where the UI action happens | the system donates Siri and Shortcuts runs itself ([side-effects](references/service-and-side-effects.md)) |
| let people set a parameter in Shortcuts | list it in `parameterSummary` | the editor shows what the summary mentions (`app-intents-parameters-and-prompts`) |
| show a runtime value as a title | `"\(entity.title)"` | `stringLiteral:` makes it a localization key (`app-intents-entities-and-search`) |
| have Siri understand an app that fits no schema domain | tools (`ToolIntent`, 27.3+), good entities, `.system.searchInApp` | a schema only helps when it describes what your app does (`app-intents-entities-and-search`) |
| build one schema type for iOS and watchOS | a plain entity with its own name on watchOS | schemas are not available there (`app-intents-entities-and-search`) |
| add keywords beside `@Property(indexingKey:)` | `attributeSet` keys that no `indexingKey:` maps | each key then has one source (`app-intents-entities-and-search`) |
| match what someone typed in `entities(matching:)` | `localizedStandardContains(_:)` | it handles case, diacritics and kana (`app-intents-entities-and-search`) |
| tell Siri what is on screen | `.appEntityIdentifier(forSelectionType:)` on a `List`, `.appEntityIdentifier(_:)` on other views | the collection form reads the `List`'s selection type (`app-intents-system-surfaces`) |
| translate intent copy | keys in each linking target's catalog | intents look their words up in the main bundle (`app-intents-localization`) |

## Finding the right answer instead of inventing one

App Intents grows every cycle, so look at Apple's current material before relying on what you remember. Order of resort:

1. **Apple's own documentation search, scoped to `AppIntents`**, by the noun you want ("focus", "undo", "camera", "ownership", "schema domains"). In Xcode that is the `DocumentationSearch` MCP tool — fast, local, and newer than any model's training data; otherwise developer.apple.com. There is often already an API for what you want.
2. **The framework's own catalogue pages** — `app-intent-types`, `app-entities`, `app-schema-domains` — when you need to know what *exists* rather than how one symbol works. New reach is usually a conformance on an intent you already have.
3. **Apple's sample code**, when the question is "what does a correct adoption look like end to end". Prose documents one symbol at a time; the samples are the only place the *composition* is written down. Find them from the sample's documentation page; the downloadable archive URL lives in that page's JSON (`https://developer.apple.com/tutorials/data/<path>.json` → `sampleCodeDownload.action.identifier`, fetched from `https://docs-assets.developer.apple.com/published/<id>`). Keep them **outside** the project directory: an Xcode synchronized folder will pull a sample's `.xcodeproj` into your tracked project file (`project.pbxproj` / `project.xcproj`), which `.gitignore` cannot prevent.
4. **The WWDC transcripts** for behaviour that only a session states (execution process, reload guarantees, limits). Cite session + timestamp.
5. **The build**, per destination, when the question is availability. `XcodeRefreshCodeIssuesInFile` sees one context only.
6. **The built metadata** (`inspect_appintents_metadata.py` in `app-intents-testing`), when the question is "did the system actually get it".
7. **A small probe on the current release**, when nothing above answers it: run the same intent and change one thing.

A sample can be older than the documentation (some still use `openAppWhenRun` where `supportedModes` is now the documented spelling). Read samples for composition, and take each call's current spelling from its own page.

For a new SDK or a conflict between a sample and its declaration, use [source verification](references/source-verification.md). It covers local Xcode documentation, availability checks and the limits of each evidence type.

## Scripts

Five scripts across these skills. All are standard-library Python and work in any project, whether or not the skills are installed. Commands are written relative to the skill's own directory: run them from your project root with the script's full path, so that `.` means your project.

| Script | Lives in | Answers |
|---|---|---|
| `audit_intents.py` | this skill (`scripts/`) | 21 static rules, which system surfaces the project reaches, and which of the app's actions no intent reaches |
| `inspect_appintents_metadata.py` | `app-intents-testing` | what the build actually told the system |
| `dump_query_call_log.py` | `app-intents-testing` | which queries the system called, once the app records them |
| `inspect_donation_stream.py` | `app-intents-testing` | did a run get donated (simulator only, verification only) |
| `check_intent_copy_localization.py` | `app-intents-localization` | which intent copy is missing from the String Catalogs |

```bash
# 21 static rules: App Shortcut limits, framework packages, manual perform(), reload
# coverage, donation placement, Spotlight keys, localization keys, locale-sensitive
# matching, platform guards, test shape…
python3 scripts/audit_intents.py . --fail-on error
python3 scripts/audit_intents.py . --list-rules      # rule catalogue
python3 scripts/audit_intents.py . --json            # machine-readable

# Which system surfaces this project reaches today, and what each missing one needs.
python3 scripts/audit_intents.py . --coverage

# What exists (intents / entities / App Shortcut slots) vs the actions in the app
# that no intent reaches. Material for a design session, not a defect list.
python3 scripts/audit_intents.py . --gap

# Record the triaged rows, then fill in a reason for each row the baseline keeps;
# --check fails on a new row and on a kept row with an empty reason.
python3 scripts/audit_intents.py . --gap --write-baseline intents-gap.json
python3 scripts/audit_intents.py . --gap --check intents-gap.json
```

## Where the statements come from

The baseline is **the current release: Xcode 27.3 and Apple's documentation for it**. Statements carry a source where you may want to check one:

- **[Apple]**: Apple documentation, release notes or a WWDC session.
- **[Apple SDK]**: a public declaration or availability attribute in the 27.3 SDK. It shows the API's shape, not its runtime behaviour.
- **[measured]**: observed on Xcode 27.3 with a shipping to-do app.
- **[inferred]**: reasoning, marked so that you can check it before building on it.

When you update these skills for a new release, go back to Apple's pages and drop what no longer holds. A problem seen only on an older release or a beta does not belong here, and neither does a warning about something nobody has seen on the current one: it would keep people away from an API that works. When Apple documents a limit that is about to lift, lead with what to build now. Keep the limit only where someone tests or debugs, with the date you checked and a note to delete it.

Two habits when you settle a question yourself:

- **Try the documented way first.** If a feature does not show up, read the built metadata and the documentation page before designing around it.
- **Change one thing at a time.** Run the same intent from two callers, or the same caller with one difference, so the result has one explanation.

Suggestions from other reviewers (performance, Liquid Glass, SwiftUI patterns) are candidates: check them against Apple's guidance on where an API is meant to be used, and against platform availability in `app-intents-execution-and-processes`.

## References

| File | Covers |
|---|---|
| [source-verification](references/source-verification.md) | pin the SDK, reconcile bundled examples with public declarations, distinguish declaration checks from runtime evidence |
| [adoption-levels](references/adoption-levels.md) | minimum viable adoption in one file, what each level adds, retrofitting an existing app, exit criteria |
| [actions-and-intents](references/actions-and-intents.md) | verb/noun rule, one-action-one-intent and the three legitimate splits, merging by parameter, naming |
| [service-and-side-effects](references/service-and-side-effects.md) | the service layer, surface reload fan-out, retriable `perform()`, idempotency, donations, SwiftData + CloudKit, the `@Query` + `onChange` foot-gun |
| [templates](references/templates.md) | service, reload helper, background intent, one-intent-all-callers |
