# Siri phrases

`AppShortcuts.xcstrings` is a **String Set**: one key per action, and the value is a *list* of things people might say. It is the one file in this area that is not a translation task.

## Requirements

- **Every value must contain `${applicationName}`.** Apple requires it, and phrases without it are rejected.
- Keep parameter placeholders (`${todo}`, `${filter}`) intact.
- Word order changes freely between languages; the placeholder does not have to stay where it was.

```
Add a todo in ${applicationName}          →  ${applicationName}でやることを追加
How many todos do I have in ${...}        →  ${applicationName}のやることは何件
```

## Variations must vary the vocabulary

Each phrase is a recognition path. Two phrases that differ only in grammar add one path's worth of value: none.

The English set deliberately uses **different words**: `Snooze` / `Delay`, `Star` / `Favorite`. Translating those mechanically collapses them into one word with different particles or endings, and the variation stops working.

```
❌ 「〜をスヌーズ」「〜をスヌーズする」        differs only by する
❌ 「〜を削除」「〜から削除」                  differs only by the particle
❌ 「〜をお気に入りに追加」「〜をお気に入りにする」

✅ 「〜をスヌーズ」「〜を後回しにする」「〜を先送り」
✅ 「〜を削除」「〜を消す」
✅ 「〜をお気に入りに追加」「〜にスターを付ける」
```

The same principle applies to any target language: reach for the synonyms a person would actually use, not conjugations of one verb.

Languages do not need the same number of phrases. The value is a per-language `stringSet`, so add a phrase by appending to that language's array, not by adding a key.

## When people say a different name than the display name

If the app is spoken by a name that is not its display name (an app called CheckItOut that people call 「チェケラ」), add `INAlternativeAppNames` to the app's Info.plist, each entry with `INAlternativeAppName` and `INAlternativeAppNamePronunciationHint`. Otherwise Siri cannot tell which app a phrase spoken with that name belongs to. [Apple]

## Compare like with like

Judge redundancy only **within the same parameter shape**. A pair like:

```
Show my todos in ${applicationName}
Show ${filter} todos in ${applicationName}
```

is not a duplicate even if both translate to something that starts the same way. The parameter-free phrase exists so Siri can *ask* for the value instead of failing to match — keep one per intent (`app-intents-system-surfaces`).

## Budget

- ≤ 10 `AppShortcut` entries per app; ~1,000 phrases across them.
- Adding a language multiplies the phrase count, not the entry count. The 10-entry limit is per app, not per language.

## When Xcode extracts phrases for you

Review the catalog diff before committing it, and take the full list of phrases from the built metadata.

## What phrases cannot carry

Only `AppEntity` and `AppEnum` parameters can be embedded [Apple: wwdc2022-10170 14:40–15:15]. A free-text `String` cannot appear in a phrase in any language; Siri asks for it afterwards.

And a parameterised phrase **does nothing until `updateAppShortcutParameters()` has run at least once**.

## Voice-understanding assets

Each locale gets its own trained data, at `MyApp.app/<locale>.lproj/nlu.appintents/`.  The build log says `archived N locales`.
