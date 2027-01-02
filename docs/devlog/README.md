# devlog — 開発ログ（経緯の記録）

`CLAUDE.md`（実体 `AGENTS.md`）、`docs/insights/`、`docs/APP_INTENTS_CENTRIC_PLAN.md` などのドキュメントは
「現在のルール・結論」だけを載せる方針にしている。それらのルールが**どういう調査・失敗・再検証を経て
今の形になったか**という経緯（いつ・何を試した・何が間違っていた・どのコミットで直した）は、ここに集約する。

各ドキュメントの該当箇所には `経緯: [docs/devlog/...](...)` という一行ポインタが付いている。
経緯を知りたくないときは元のドキュメントだけ読めば current な話に集中でき、経緯を知りたいときはここを見る。

## 置き場は 4 つ

| 書くもの | 置き場 |
|---------|-------|
| 常に必要な地図（目次と非交渉ルールだけ） | `AGENTS.md` / 各 `README.md` |
| 現在のルール・結論（**最新の事実と why** だけ） | `docs/*.md` / `docs/insights/` / `skills/` |
| **経緯・実験の記録**（過去形・追記のみ） | **ここ（`docs/devlog/`）** |
| **残タスク**（これからやること・未検証・判断待ち） | **GitHub issue** |

詳しいルールは [AGENTS.md の「ドキュメント運用」](../../AGENTS.md#ドキュメント運用)。

## 目次

- [2027-01-02-four-languages.md](2027-01-02-four-languages.md) — スペイン語・韓国語・ブラジルポルトガル語・繁体字中国語を足した記録（`inflect` を訳で使わなかった件 / 1 つのキーを単数と複数で使い回すと訳がずれる件）
- [2026-12-31-mac-added-row-height.md](2026-12-31-mac-added-row-height.md) — Mac で足した行が低いまま下の行に重なる件を追った記録（**3 列の真ん中の `List` では、先頭に足した行の高さが測られない**件 / 画面を触らずに行の高さを比べるテストで絞った件）
- [2026-12-31-row-selection-by-id.md](2026-12-31-row-selection-by-id.md) — Mac で行をドラッグすると選択の色が消える件を追った記録（**選択を entity ごと突き合わせると、並べ替えや編集のあとにどの行とも等しくならない**件）
- [2026-12-31-mac-unfinished-input.md](2026-12-31-mac-unfinished-input.md) — Mac で、見えている名前が欠けて保存される件を追った記録（変換中の文字がクリックでは確定しない件 / **Return は、保存ボタンが登録されたときの古い Intent を実行する**件）
- [2026-12-29-spotlight-open-and-manual-selection.md](2026-12-29-spotlight-open-and-manual-selection.md) — Spotlight から todo を選ぶとスヌーズが始まる件と、手動ソートで行を選べない件を直した記録（**todo を取る App Shortcut の中に、開くものが無かった**件 / **`.reorderable()` + `.reorderContainer` の行は `List(selection:)` で選択されない**件 / シミュレータの Spotlight で、質問がシステムのボタンごと英語で出た件）
- [2026-12-29-mac-lists-sidebar.md](2026-12-29-mac-lists-sidebar.md) — Mac のリストを、押して開く画面からいちばん左の列に変えた記録
- [2026-12-29-undo-crash.md](2026-12-29-undo-crash.md) — 削除のあとに ⌘Z を押すと落ちる件を追った記録（取り消しのまとまりが 2 つ以上開いたままだと `undo()` が例外を投げる件 / **`UndoableIntent.undoManager` を読むたびに、閉じられないまとまりが 1 つ開く**件 / **渡されるものが画面のものと違う起動があり、登録しても戻らない**ので画面のものへ登録した件 / 「片付けを待つ間だけ」という推定が外れた件）
- [2026-12-27-drag-todos.md](2026-12-27-drag-todos.md) — todo をドラッグで別のリストや他のアプリへ渡せるようにした記録（**iOS は既定でアプリの外へのドラッグを許可しない**件 / ドロップ先が entity ではなくドラッグ中の id を読む理由 / **`.dragContainer` で包むと並べ替えが保存されない**件）
- [2026-12-27-skills-for-other-apps.md](2026-12-27-skills-for-other-apps.md) — スキルを別のアプリで使えるかを試して直した記録（基準を今の最新版と Apple の公式の使い方にそろえ、古い版の不具合に基づく注意を外した / 訳漏れチェックが Intento 専用で既定の実行も失敗していた件 / 購入のツール化を Apple の説明に合わせた件）
- [2026-12-24-macos-settings-tabs.md](2026-12-24-macos-settings-tabs.md) — macOS の設定を、押し込みの 1 枚の Form からタブの構成（Graphica・Patchday と同じ）に変えた記録
- [2026-11-04-siri-ai-developer-preview.md](2026-11-04-siri-ai-developer-preview.md) — Xcode 27.3 beta（27C5020n）の Siri AI Developer Preview に対応した記録（**ツールが 0 本だとアナライザは `SMA109` しか出さず何も見ない**件 / 12 本をツールにして外した Intent の理由 / **primary domain のスキーマ適合 Intent に `ToolIntent` を足すとターゲットのメタデータが丸ごと出力されない**件 / **`todo` を書きかけの目印と読む `SMA206` の誤検知**を理由つきで抑止した件 / `#if compiler` では 27.2 と区別できず `canImport(AppIntents, _version:)` ならできる件 / 同期フォルダに置くだけで app skill が入った件 / プロパティ説明は deployment target 27.0 のままでは付けられない件）
- [2026-11-01-xcode27.2-release-recheck.md](2026-11-01-xcode27.2-release-recheck.md) — Xcode 27.2 正式版（27B52）で測り直した記録（**beta にあった `DynamicPropertyPath.get(as:)` が正式版に入らなかった**件 / 代わりに `ValueRepresentation` の受け取り専用 `init(importing:)` が増えた件 / **FB24548956 は 27.2 の toolchain で直ったが、Xcode Cloud が 27.1 なので回避策は残した**件 / FB24570185 は直っていない件 / `inspect_appintents_metadata.py` が macOS の `.app` を見落としていた件 / 旧版の Xcode を消していて sort diff が取れなかった件）
- [2026-10-12-duo-toolbar-1.1.8.md](2026-10-12-duo-toolbar-1.1.8.md) — iPhone Duo の縦のバーに合わせてツールバーを揃えた記録（**`ToolbarOverflowMenu` は中の項目の accessibilityIdentifier を落とす**件 / Duo シミュレータは XCUITest からなら撮れる件）
- [2026-10-10-widget-checkbox-1.1.7.md](2026-10-10-widget-checkbox-1.1.7.md) — ウィジェットのチェックを実機で通して 1.1.7 を出した経緯（**拡張側の生き続ける `mainContext` が古い行を返す**件 / `Button(intent:)` を `Toggle(isOn:intent:)` にしてタップと同時に丸を切り替える件 / **`Link` の中身に `invalidatableContent()` を付けると URL が渡らなくなる**件 / SpringBoard を UI テストで操作してホーム画面のウィジェットをタップさせた切り分け / Xcode Cloud の書き出しが Apple 側の 502 で落ちた件）
- [2026-09-26-issues-142-onward.md](2026-09-26-issues-142-onward.md) — #142 以降の issue を片付けた記録（**`urls` が空でも Cascade への donate は成功し、FB23563297 が当たらないのは `urls` が `@DeferredProperty` で index に載らないから**だった件 / **medium の追加シートはフォーカスでシステムが `.large` まで広げるのでキーボードは隠さない**件 / 「続けて追加」をボタン 2 本ではなくトグルにした理由 / 間への挿入を作らない判断 / **`simctl spawn … defaults write` はアプリのコンテナに書かない**件 / #167 は Spotlight 索引の漏れではなかった件）
- [2026-09-25-list-ux-triage.md](2026-09-25-list-ux-triage.md) — 「スマホで快適な TODO アプリ」の 13 の論点を実装に当てて 4 件直した記録（**フィルタ中のドラッグが `sortIndex` を見えている分だけ 0..n で振り直して全体順序を壊していた**件 / 完了済みを既定で隠すのに `completionDate` を初めて UI から読んだ件と**猶予切れはストアの変化ではないので `.task(id:)` で起床が要る**件 / 既定フィルタを変えると `isNarrowed` と空状態が嘘になる件 / **iOS の行の長押しが手動ソートのときだけ並び替えに化けていた**件 / **App Intents 中心設計ではインライン編集の確定を `onSubmit` に載せられない**件）
- [2026-09-25-xcode27.2-appintents-recheck.md](2026-09-25-xcode27.2-appintents-recheck.md) — Xcode 27.2 beta（27B5019j）の SDK 差分で App Intents 周りを棚卸しした記録（**swiftinterface はソートしてから diff しないと並び替えで 2.3MB 出て読めない**件 / 増えた公開 API は 3 つだけ（`AssistantSchemaEnum.caseDisplayRepresentations` の既定実装 / `@UnionValue` の `default:`・`size:` / `DynamicPropertyPath.get(as:)`）で**いずれも `anyAppleOS 27.2` なので deployment target 27.0 では書けない**件 / RC で出した 🚫 の根拠がすべて有効だった件 / **ビルドしないと分からないもの（FB24548956 / FB24570185 / schema 要求）は測っていない**件）
- [2026-09-19-foldable-width-add-button.md](2026-09-19-foldable-width-add-button.md) — 折りたたみ iPhone / iPad 縦で追加ボタンが消えていた件を直して 1.1.4 を出した経緯（**アイコンだけのツールバーボタンはオーバーフローメニューに載らず、畳まれる代わりに消える**件 / `.bottomBar` は split view のリスト列で描画されない件 / `.visibilityPriority` はリージョン内でしか効かず `.topBarPinnedTrailing` はタイトルまで追い出す件 / **Duo シミュレータはスクショが真っ黒でタップも効かず階層ダンプしか使えない**件 / `asc versions create --copy-metadata-from` がスクショまでコピーしていて二重になった件 / **Xcode Cloud が 27.2 beta を指していて提出が toolchain で弾かれた**件）
- [2026-09-19-xcproj-conversion.md](2026-09-19-xcproj-conversion.md) — Xcode 27.2 の `-convert-project "Xcode Project"` でプロジェクトファイルを `project.xcproj` 形式に変換し、ビルド設定・4 プラットフォームのビルド・App Intents メタデータが変換前と一致することを確かめた記録
- [2026-09-17-list-tag-management-and-ui-polish.md](2026-09-17-list-tag-management-and-ui-polish.md) — リスト / タグの管理場所を作り UI のフィードバックに答えた経緯（**「リストは設定できる」の実体が「既存から選べるだけ」で、作る経路がどこにも無かった**件 / `.reminders.createList` で #139 を消化した件 / 削除系に `requestConfirmation` を付けなかった判断 / **タグ絞り込みで `@Query` の結果から `tags` を読むと削除の瞬間だけ trap する**のを fetch 越しのスナップショットで回避した件 / 詳細ヘッダの下余白が**空の `HStack` に効いた `VStack` spacing** だった件 / Siri ヒントを降ろした判断 / ツールバーの記号化で **HIG が *edit* を例外に名指ししている**件 / 診断を TestFlight でも出すようにした理由）＋追記: 1.1.2 (38) のフィードバック（**パッケージのバンドルに `en.lproj` が無いので英語では `.copy` がキーに落ち、`^[…](inflect: true)` が生で出る**件＝ウィジェットも出荷済みで踏んでいた / 検索対象を広げたら「なぜヒットしたか」を行に出す必要が出た件 / リストの**閲覧と管理を別画面に分けた**判断）
- [2026-09-15-appintentspackage-breaks-distribution.md](2026-09-15-appintentspackage-breaks-distribution.md) — 配布ビルドだけ App Intents が丸ごと読まれない件を `AppIntentsPackage` まで絞った記録
- [2026-09-12-release-1.1.0.md](2026-09-12-release-1.1.0.md) — 公開前に 1.0.0 を取り下げて 1.1.0 を出し直した経緯（**iOS / visionOS は「審査待ち」ではなく承認済みで OS 公開待ちだった**件 / in-flight なバージョンがあると次を作れないので取り下げるしかない件 / **新レコードを作らず取り下げたレコードを改名するほうが速い**件 / **`whatsNew` はリリース済みの前バージョンが無いと編集できない**件）
- [2026-09-12-create-update-schema-adoption.md](2026-09-12-create-update-schema-adoption.md) — 添付を足して `createReminder` / `updateReminder` に適合した経緯（**`IntentFile` は識別子を持たないので同じ画像の往復を filename + byte 数で見分ける**件 / **非 optional コレクションに `default: []` が無いと「やることを追加」だけで値を聞き返される**件 / **アプリを入れ替えても App Shortcuts のシステム側登録が古いまま残り `simctl erase` が要る**件 / `locationTrigger` を @Parameter に置いても FB24548956 は踏まないと測った件）
- [2026-09-12-sections.md](2026-09-12-sections.md) — カテゴリ配下のセクションを実装して `.reminders.section` / `createSection` に適合した経緯（**`Category` は entity として公開済みなのに todo へ付ける書き込み経路がどこにも無かった**と気づいた件 / list と section が食い違うときの規則を 1 か所に置いて UI もそれに従わせた件 / watch 用に別型名が必要な理由 / `createSection` の要求が初回ビルドで一致した件）
- [2026-09-12-query-call-log.md](2026-09-12-query-call-log.md) — システムが query を呼んだ記録をアプリ内（DEBUG）に残した経緯（**「呼ばれていない」と「呼ばれて 0 件返した」が既存の観測経路のどれでも区別できなかった**件 / 外部サンプルの形から `requested`/`returned` 分離・`process` 列・上限・ISO 8601 に変えた理由 / **コンテナの plist を直接読む実装を TCC と cfprefsd の遅延フラッシュで 2 回捨てて `defaults export` にした**件 / 同じサンプルから出た残りを #141 / #142 に落とした件）
- [2026-09-12-intent-schema-adoption.md](2026-09-12-intent-schema-adoption.md) — Intent 側の App Schema 適合を測り 3 本適合させた経緯（**素の `OpenIntent` 適合では `assistantDefinedSchemas` が空**でマクロと同値ではなかった件 / **スキーマ要求はライブ診断もホストの `swift build` も検証せず、明らかに誤った適合が緑になる**件 / **Intent は entity と違い `#if` をマクロ行だけに掛ければよく型名を分けなくてよい**と統合メタデータで確かめた件 / スキーマ外のパラメータは optional 必須だと分かった件 / `createReminder` / `updateReminder` の要求差分を出して #138 に残した件）
- [2026-09-11-appintents-build-metadata.md](2026-09-11-appintents-build-metadata.md) — ビルド時メタデータの仕組みを実測で突き合わせた経緯（**静的リンクなら `AppIntentsPackage` 宣言ゼロでもマージされる**と生成物で確かめた件 / `extract.packagedata` の中身が `includedPackages` のマングル名だった件 / 2026-08-12 の「件数が一致したから重複なし」の解釈を訂正 / 保存済みショートカットが迷子になるトリガは「パッケージ名」ではなく**型名**だと測った件 / **インクリメンタルビルドの古い `*.appintents` が混ざって `autoShortcuts` が追従していないように見えた**件）
- [2026-09-11-app-store-submission.md](2026-09-11-app-store-submission.md) — 1.0 を 3 プラットフォーム提出した経緯（**Xcode 27 の正式版はまだ無く RC で出すしかなかった**と確かめた過程 / `asc validate` が緑でも提出が通らない 2 項目（App プライバシーの公開・visionOS の `hasHighMotionLabel`）はどちらも公開 API の外だった件 / `asc screenshots list` の戻りを `.data[]` で読んでスクショを二重にした件 / 価格スケジュールの開始日が「今日」だと弾かれる件）
- [2026-09-10-macos-ui-shortcuts.md](2026-09-10-macos-ui-shortcuts.md) — Mac のフィードバック 3 件に答えた経緯（既定のサイドバートグルが**サイドバーの trailing 端**に居て開閉のたびに動いていた件 / `.navigation` が detail 側に載ると分かるまで / ⌫ を `keyboardShortcut` ではなく `onDeleteCommand` にした理由 / メニューの対象を `FocusedValues` に載せた理由）
- [2026-09-10-release-prep.md](2026-09-10-release-prep.md) — 1.0 提出前の下ごしらえ（privacy manifest / 輸出コンプライアンス / 4 プラットフォームの Release ビルドと実署名 archive / 提出用スクショの自動撮影で踏んだ 5 つ + **ja のスクショが全部英語で撮れていた件** / macOS だけ落とした理由は #127）
- [2026-09-10-xcode27-rc-recheck.md](2026-09-10-xcode27-rc-recheck.md) — Xcode 27 RC（27A266a）で SDK 制約を棚卸しした経緯（SSU バグ / watchOS schema / 公開 API は beta 6 から変化なし + **`CODE_SIGNING_ALLOWED=NO` を `test` に持ち込んで AppIntentsTesting を 803 で全 skip させ、SDK の退行だと 1 日誤診した件** / #119）
- [2026-09-06-keynote-deck-review.md](2026-09-06-keynote-deck-review.md) — Keynote の実物（118 面）を AppleScript で読める形にしてレビューした経緯（原稿より Keynote が先に進んでいた件 + 「Keynote のノートも更新済み」が一部事実でなかった件 + 尺の見積もりを 2 回間違えた件）
- [2026-09-05-reference-sdk-refine.md](2026-09-05-reference-sdk-refine.md) — beta 6 SDK と参照資料を照合し、skills の availability・診断手順・検証範囲を揃えた記録

- [02-swiftdata-concurrency.md](02-swiftdata-concurrency.md) — SwiftData / CloudKit 制約まわりの再検証履歴
- [03-app-intents-core.md](03-app-intents-core.md) — `AppIntentsPackage` 重複宣言・Primary/FromExtension 分離・実行プロセスの経緯（最大のログ）
- [04-ui-integration.md](04-ui-integration.md) — `onAppIntentExecution` / cold start / `UISceneAppIntent` の経緯
- [05-extensions-and-data-sharing.md](05-extensions-and-data-sharing.md) — Extension 間データ共有・WidgetReloader の経緯
- [06-control-widget-ios26.md](06-control-widget-ios26.md) — Control Widget の dialog 非表示・`ControlValueProvider` 等の経緯
- [07-platform-specific.md](07-platform-specific.md) — watchOS/macOS/visionOS/Live Activity のプラットフォーム別の経緯
- [app-intents-centric-plan.md](app-intents-centric-plan.md) — `APP_INTENTS_CENTRIC_PLAN.md` の beta 追従・SDK バグ対応の顛末 + **フェーズ別の実施記録**（Phase 0–11 を何のコミットでどう入れたか / 当時の判断。2026-08-31 に計画側から移送）
- [2026-08-11-constraint-recheck.md](2026-08-11-constraint-recheck.md) — WWDC 書き起こし全数突き合わせによる制約の再検証セッション（そのもの自体が調査ログ）
- [2026-08-25-layering-vs-clean-architecture.md](2026-08-25-layering-vs-clean-architecture.md) — 「UseCase 層は廃止」という説明をやめ、Layered / Clean Architecture との対比を明文化した経緯
- [2026-08-28-docs-role-split.md](2026-08-28-docs-role-split.md) — docs の残タスクを issue に逃がし、「現在のルール / 経緯 / 残タスク」の三分割に整理した経緯（+ そのとき見つかった古い記述の訂正一覧）
- [2026-08-28-appshortcuts-localization-reeval.md](2026-08-28-appshortcuts-localization-reeval.md) — `AppShortcuts.xcstrings` を最優先の穴から降格した経緯（「catalog 化済み」を多言語化済みと誤読していた件 + schema とフレーズの関係）
- [2026-08-28-ja-localization.md](2026-08-28-ja-localization.md) — ja 対応（#70）を通しでやった経緯（catalog の配置が「誰がリンクしているか」で決まると分かった件 + テストを重い並列実行で回して起きたこと）
- [2026-08-28-intent-copy-localization.md](2026-08-28-intent-copy-localization.md) — Intent のコピー（`title` / `IntentDescription` / `@Parameter` / `IntentDialog`）が ja 化されていなかった経緯（「`title` は複製抽出される」という前提が誤りだった件 + パッケージ catalog では引かれないと分かるまで）
- [2026-08-28-uitest-cost.md](2026-08-28-uitest-cost.md) — UI テストの実行コストを測って削った経緯（Spotlight 114 秒は並列実行のせいだった件 + 直列化して出た flake の原因がテスト間のストア共有だった件）
- [2026-08-28-xcode27-beta6-recheck.md](2026-08-28-xcode27-beta6-recheck.md) — Xcode 27 beta 6 で SDK 制約を棚卸しした経緯（SSU バグ / watchOS schema がどちらも未解消だった件 + インクリメンタルビルドの SSU ログを「直った」と読み違えかけた件 + visionOS の Spotlight 除外が SDK 制約ではなくこちらの誤りだった件）
- [2026-08-28-ssu-system-value-type-bug.md](2026-08-28-ssu-system-value-type-bug.md) — `AppIntentsSSUTraining` が system value 型で落ちる SDK バグ（FB24548956）の切り分けと、発火条件が「App Shortcut 登録済み Intent の `@Parameter` だけ」だと測り直した経緯
- [2026-08-29-entity-placedescriptor-restore.md](2026-08-29-entity-placedescriptor-restore.md) — entity の `@Property` は SSU バグを踏まないと分かり `TodoAppEntity.location` を `PlaceDescriptor` に戻した経緯
- [2026-08-29-reminder-schema-cost-remeasure.md](2026-08-29-reminder-schema-cost-remeasure.md) — `.reminders.reminder` 適合コストを probe で測り直し「SDK でブロックされている」を否定した経緯
- [2026-08-29-reminder-schema-conformance.md](2026-08-29-reminder-schema-conformance.md) — `TodoAppEntity` を `.reminders.reminder` に適合させた経緯（親の適合がサブエンティティの適合も要求する件 + `Calendar.RecurrenceRule` を SwiftData 属性にすると schema 初期化で trap する件 + 削除済みオブジェクトの配列属性が読めない件）
- [2026-08-29-attribute-write-paths.md](2026-08-29-attribute-write-paths.md) — reminders 属性（tags / urls / recurrence / locationTriggerEvent）の書き込み経路を Intent と UI に通した経緯（`parameterSummary` が Shortcuts 編集画面の allowlist だった件 + 詳細画面で同じ配列属性 trap を踏み直した件 + #83 が置いていった破損 3 件）
- [2026-08-29-schema-vs-watch-target.md](2026-08-29-schema-vs-watch-target.md) — 手書き `__appSchemaEntity` を撤去し `TodoAppEntity` を 2 系統に分けた経緯（App Schema 全 23 ドメインが watchOS / tvOS に無いと分かった件 + iOS アプリのメタデータに watchOS スライスが混ざるのをビルドログで確定した件 + const 抽出が typealias を通らない件）
- [2026-08-30-donation-observability.md](2026-08-30-donation-observability.md) — `Button(intent:)` の実行がシステムに donate されていると確かめた経緯（donation を読める経路をシミュレータの Biome ストリームに見つけた件 + 逆の結論を 2 回出した原因が mtime と書き込み遅延だった件）
- [2026-08-31-docs-refine.md](2026-08-31-docs-refine.md) — ドキュメントを 4 層（地図 / 現在のルール / 経緯 / 残タスク）に整理し、`AGENTS.md` を目次へ畳んだ経緯（+ そのとき実装と突き合わせて見つかった古い記述・矛盾の一覧）
- [2026-08-31-code-comments.md](2026-08-31-code-comments.md) — コードコメントを英語に統一し、履歴 / 将来の計画 / ドキュメントへのリンクを落とした経緯（同日に決めた「コードに `経緯:` ポインタを置く」ルールを撤回している）
- [2026-08-31-add-edit-form-parity.md](2026-08-31-add-edit-form-parity.md) — 追加画面と編集シートのフィールドを一致させた経緯（編集側が 11 フィールド中 4 つしか持っていなかった件 + `location` にそもそも更新経路が無かった件 + 場所名を変えたら座標を落とすと決めた理由 + `dismissalConfirmationDialog` が iOS のシートでは空振りすると測った件）
- [2026-08-31-skills-multi-agent-distribution.md](2026-08-31-skills-multi-agent-distribution.md) — 8 skill を Claude Code 以外（Codex / Gemini CLI / Copilot / Cursor）にも配れる形にした経緯（Agent Plugins の `$schema` を 1.0.0 で止めた理由 + `/plugin install touyou/IntentTodo` が元から成立していなかった件 + `source: "./"` で 4 GB コピーされた件）
- [2026-08-31-design-session-skill.md](2026-08-31-design-session-skill.md) — 9 本目（対話でユースケース → Intent 集合を導く進行役）を足し、`audit_intents.py` に `--gap`（実装済み Intent ↔ どの Intent も届いていないアクション）を付けた経緯（入口を厚くせず分けた理由 + マクロ宣言の entity が拾えていなかった件 + 候補側のノイズを削った過程 + そこで見つけた #113）
- [insights-changelog.md](insights-changelog.md) — `docs/INSIGHTS.md` / `insights/` 構成の再編履歴

## 運用方針

- 新しいドキュメントを書くときは、現在の結論だけを書く。調査の経緯・失敗した仮説・「以前は〜と記録していたが」
  という話は最初からここに書く（後から抜き出す二度手間を避ける）。
- **ここは過去形のログ。未来のタスクは書かない**。調査の途中で「残タスク」が出たら、その場で issue を立てて
  `残り: #NN` とポインタを添える。devlog を読み返してタスクを発掘する運用にはしない
  （実際に「残タスクとして残した」と書いたまま数週間気づかれない状態が起きていた）。
- コミットメッセージにも経緯は残るが、こちらは複数コミットにまたがる話をトピック単位で時系列にまとめてあるので、
  `git log` を掘るより早く「なぜ今の形なのか」を追える。
