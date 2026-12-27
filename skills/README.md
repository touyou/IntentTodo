# App Intents 中心設計 skills

Apple プラットフォーム向けの **App Intent 中心設計** を、別プロジェクトでも再現できる形にまとめた
Agent Skills 群。**場面ごとに 9 本**に分かれていて、やりたいことに応じて自動発火する。
Claude Code / Codex / Gemini CLI / GitHub Copilot / Cursor で同じファイルが使える（[INSTALL.md](INSTALL.md)）。

このリポジトリ ([IntentTodo](https://github.com/touyou/IntentTodo)) はサンプル実装であり、skill 自体は
他のプロジェクトでも独立して使える。

## 9 本の分担

`app-intents-centric-design` が入口で、残り 8 本が場面ごとの詳細。**どれを呼ぶか分からないときは
入口に投げれば振り分けられる**（症状 → skill の対応表を持っている）。

| skill | 発火する「やりたいこと / 症状」 |
|---|---|
| **app-intents-centric-design** | アプリの機能を Siri / ショートカットから使えるようにしたい。既存アプリに後付けしたい。何を Intent にすべきか。設計をレビューしてほしい |
| **app-intents-design-session** | 何を Intent にすべきか一緒に考えてほしい / 既存の App Intents を棚卸ししたい / 画面ベースの機能一覧をアクションに落としたい / どのアクションにウィジェットやコントロールを与えるか / 名前と Siri の言い回しを決めたい |
| **app-intents-system-surfaces** | ウィジェットにボタンを付けたい / コントロールセンターに出したい / Dynamic Island / Apple Watch / Action ボタン / カメラで検索 / 集中モード。「どこに出すべき？」 / Siri に自前の操作を呼ばせたい（`ToolIntent`）/ 購入や削除を Siri に任せてよいか / アプリの Siri 用スキル（`Skills.skillsbundle`） |
| **app-intents-execution-and-processes** | ウィジェットのボタンが動かない / `Failed to retrieve dependency` / アプリが勝手に開く・開かない / パッケージに置いたら Shortcuts に出ない / TestFlight・App Store で入れたときだけ Shortcuts から消える / 複数プラットフォーム対応 |
| **app-intents-ui-and-feedback** | アプリ内ボタンから実行したい / 押しても何も起きない / 確認ダイアログが出ない / 実行後に画面遷移したい / Siri に喋らせたい / Siri が見せるカードを自分のデザインにしたい（`CardSnippet`）/ 通知が来ない |
| **app-intents-parameters-and-prompts** | パラメータを追加したい / Shortcuts の編集画面にパラメータが出ない / ユーザーに選ばせたい・確認を取りたい / 値を空にできない / 場所や写真をパラメータにしたい |
| **app-intents-entities-and-search** | データを Entity にしたい / Shortcuts が値を読めない・絞り込めない / Spotlight に出したい / Siri の読み上げが変 / 大量データ / App Schema（reminders 等）に適合したい / Siri に見せる前に認証を求めたい |
| **app-intents-testing** | ちゃんと動いているか確かめたい / ビルドは緑なのに機能が存在しない / テストを書きたい / テストは緑なのに壊れている |
| **app-intents-localization** | 多言語対応したい / Intent の文言だけ英語のまま / String Catalog に出てこない / Siri のフレーズを訳したい / 訳文に英語が混じる |

横断ルール（11 の非交渉ルール・既知のダメな回避策・根拠ラベル運用）は**複製せず入口だけに置いて
ある**。同じ情報を 2 箇所に書かない、という [docs/devlog/README.md](../docs/devlog/README.md) の
方針をそのまま適用している。

検証ベースは **iOS 27 / Xcode 27 RC（27A266a）で実行して測ったもの**。
宣言（`[Apple SDK]`）については **Xcode 27.2 正式版（27B52）の swiftinterface まで再確認済み**で、
27.2 で増えたもの（`caseDisplayRepresentations` の既定実装 / `@UnionValue` の `default:`・`size:` /
`ValueRepresentation` の `init(importing:)`）は該当箇所に注記してある。
**Siri のツール（27.3）は Xcode 27.3 beta（27C5020n）と RC（27C47）でビルド・メタデータ・アナライザまで測った**
（実機の Siri から呼ばれるところは未確認）。`CardSnippet` と App Schema の領域の表は Apple の資料を
2026-12-27 に読んだもので、実行はしていない。記述には根拠ラベル
（`[Apple]` / `[Apple SDK]` / `[measured]` / `[inferred]`）が付いているので、SDK が上がったら `[measured]` を
優先的に再確認すればよい。

資料と SDK が食い違う場合の手順: [source-verification](app-intents-centric-design/references/source-verification.md)。
宣言の確認と実行時の検証を分けて記録する。

## 構成

```
skills/
├── app-intents-centric-design/          # 入口: 11 ルール・レベル判定・症状の振り分け
│   ├── SKILL.md
│   ├── scripts/audit_intents.py         # 24 ルールの静的監査 + サーフェス到達状況
│   └── references/{adoption-levels, actions-and-intents, service-and-side-effects,
│                   source-verification, templates}.md
├── app-intents-design-session/             # 対話でユースケース → Intent 集合を導く進行役
│   └── references/{interview, gap-analysis, artifacts}.md
├── app-intents-system-surfaces/
│   └── references/{surface-catalog, controls,
│                   visual-intelligence-and-onscreen, siri-tools-and-app-skills}.md
├── app-intents-execution-and-processes/
│   └── references/{execution-modes, dependencies-and-registration,
│                   packaging, platform-availability, templates}.md
├── app-intents-ui-and-feedback/
│   └── references/{ui-integration, feedback-channels, snippets, templates}.md
├── app-intents-parameters-and-prompts/
│   └── references/{parameter-summaries, asking-and-updating}.md
├── app-intents-entities-and-search/
│   └── references/{entity-surface, property-macros, spotlight,
│                   schema-domains, entity-shapes-and-scale, templates}.md
├── app-intents-testing/
│   ├── scripts/inspect_appintents_metadata.py   # ビルド成果物のメタデータ検査
│   ├── scripts/dump_query_call_log.py           # システムが query を呼んだ記録を読む
│   ├── scripts/inspect_donation_stream.py       # donation 観測（検証専用・非公開パス）
│   └── references/{metadata, query-call-log, appintents-testing,
│                   siri-metadata-analyzer, tests-that-lie, templates}.md
└── app-intents-localization/
    ├── scripts/check_intent_copy_localization.py  # Intent コピーの訳漏れ検出
    └── references/{intent-copy, package-ui-copy, siri-phrases, verifying}.md
```

各 skill には `SKILL.md` のほかに `agents/openai.yaml`（Codex / ChatGPT アプリ向けの表示名・
短い説明・既定プロンプト）が入っている。他のエージェントはこのファイルを無視する。

## スクリプト

skill を入れていなくても単体で使える。すべて標準ライブラリのみ・`--help` あり。

```bash
# 静的監査（ビルド不要）— 24 ルール
python3 app-intents-centric-design/scripts/audit_intents.py . --fail-on error
python3 app-intents-centric-design/scripts/audit_intents.py . --list-rules
python3 app-intents-centric-design/scripts/audit_intents.py . --json

# いま到達しているシステムサーフェスと、未到達のものに何が必要か（ビルド不要）
python3 app-intents-centric-design/scripts/audit_intents.py . --coverage

# 実装済みの Intent / Entity / App Shortcut 枠と、どの Intent も届いていないアクション（ビルド不要）
python3 app-intents-centric-design/scripts/audit_intents.py . --gap

# ビルド成果物の Metadata.appintents を読む（ビルド後）
python3 app-intents-testing/scripts/inspect_appintents_metadata.py --find MyProject
python3 app-intents-testing/scripts/inspect_appintents_metadata.py path/to/MyApp.app -v

# Intent コピーが catalog から漏れていないか（ビルド後）
python3 app-intents-localization/scripts/check_intent_copy_localization.py --name MyApp --catalog ../MyApp/Localizable.xcstrings

# システムが query を呼んだ記録（アプリ側に QueryCallLog 相当を入れてから。DEBUG 限定）
python3 app-intents-testing/scripts/dump_query_call_log.py --group group.com.example.App --empty-only

# donation の観測（シミュレータ限定・検証専用。出荷コードで依存しない）
python3 app-intents-testing/scripts/inspect_donation_stream.py --snapshot /tmp/donations-before
python3 app-intents-testing/scripts/inspect_donation_stream.py --diff /tmp/donations-before
```

`inspect_appintents_metadata.py` は「ビルドは緑なのに機能が存在しない」タイプの失敗を唯一可視化できる:
`autoShortcuts: 0`（`AppShortcutsProvider` がパッケージにある）、プロパティ 0 件の entity、
Shortcuts 編集画面に出ていないパラメータ、登録されなかった schema 適合、**同じ schema を主張する型が 2 つ**。

## インストール

[Agent Skills 仕様](https://agentskills.io/specification)に沿っているので、**Claude Code だけでなく
Codex / Gemini CLI / GitHub Copilot / Cursor でも同じファイルが動く**。エージェント別の手順・
パッケージ用ファイルの役割・公開手順は [INSTALL.md](INSTALL.md)。

```bash
# Claude Code（セッション内なら /plugin marketplace add … / /plugin install … でも同じ）
claude plugin marketplace add touyou/IntentTodo
claude plugin install app-intents-centric-design@intenttodo

# Codex（この後 plugin 一覧から選ぶ）
codex plugin marketplace add touyou/IntentTodo

# Copilot / Cursor / Gemini CLI / その他（置き場は gh が振り分ける）
gh skill install touyou/IntentTodo --all --agent github-copilot
```

`marketplace add` は登録だけ、`gh skill install` は `--all` が無いと列挙だけで終わる。

skill 同士は名前で相互参照している（「詳細は `app-intents-testing` を見よ」など）うえ、
スクリプトを相対パスで参照している箇所もあるので、**9 本まとめて入れるのが想定構成**。
入口 1 本だけを入れると参照先が無い状態になる。

## 発火タイミング

各 `SKILL.md` の `description` を見て自動発火する。**用語を知らなくても発火する**ように、
「やりたいこと」と「症状」で書いてある（「押しても何も起きない」「ウィジェットにボタンを付けたい」
「訳が反映されない」など）。明示的に呼ぶなら `/app-intents-<name>`。

## 経緯はここには書かない

skill 本体（`SKILL.md` / `references/`）は**現在のルールとその根拠だけ**を載せる。
「以前はこう書いていた」「どの仮説が外れた」「どのバグに何ヶ月気づかなかった」といった経緯は、
他プロジェクトにコピーされた先では解決しないパスになるので、ファイル内にポインタも置かない。

追いたい場合の入口は 2 つ:

- **根拠ラベル**（`[measured 2026-08-29, iOS 27 / Xcode 27 beta 6]`）— SDK が上がったとき何を
  再確認すべきかは、これだけで足りる
- 上流リポジトリ [touyou/IntentTodo](https://github.com/touyou/IntentTodo) の `docs/devlog/`
  （トピック別・時系列の調査ログ）と `docs/insights/`（各知見の詳細）

## 関連ドキュメント

- [Liquid Glass と App Intents 中心設計](https://goodpatch-tech.hatenablog.com/entry/liquid_glass_and_app_intents) — 設計思想の背景記事
- [Apple Developer: App Intents](https://developer.apple.com/documentation/appintents)

## ライセンス

MIT License — 親リポジトリの [LICENSE](../LICENSE) を継承。
