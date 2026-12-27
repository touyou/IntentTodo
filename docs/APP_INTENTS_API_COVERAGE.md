# App Intents API 採用状況マップ

App Intents（+ 密接に絡む WidgetKit / ActivityKit / Spotlight）の API を **1 行ずつ全部並べて、
このアプリが今どう扱っているか**を書いたもの。「まだ使っていない機能を眺めて次の拡張を考える」ための地図。

- API の**出典セッションと詳しい説明**は [WWDC_APP_INTENTS_SESSIONS.md](WWDC_APP_INTENTS_SESSIONS.md)
- **採用したものの実装パターンと落とし穴**は [insights/03-app-intents-core.md](insights/03-app-intents-core.md)
- **なぜその判断になったかの経緯**は [devlog/](devlog/README.md)
- **「やる」と決めたタスク**は GitHub issue（未採用候補は、やると決めた時点で個別に立てる）

> このファイルは**状態の地図**であってタスクリストではない。チェックボックスは置かない。
> 着手すると決めた時点で issue を立て、ここの状態列を更新する。

**SDK の確認基準**: 🚫 のうち「SDK にその形が無い」を根拠にしている行は、**Xcode 27.0 RC（27A266a）/
27.1（27A9269）/ 27.2 正式版（27B52）**の swiftinterface で再確認済みで、いずれも変わっていない。
**27.0 → 27.1 は App Intents の差分 0**（`user-module-version` も同一）なので、
下の表で「27.2 追加」と書いているものは 27.1 には入っていない。**beta にあって正式版で消えた宣言もある**
（`DynamicPropertyPath.get(as:)`）ので、「27.2 追加」はすべて正式版で確認したものだけを書いている。
**27.3 beta（27C5020n）の追加分**は下の「13. Siri のツール」節にまとめた（27.2 → 27.3 beta の AppIntents は追加だけで、削除・変更は無い）。
SDK が上がったら同じ差分の取り方で棚卸しする（手順: [devlog/2026-09-25-xcode27.2-appintents-recheck.md](devlog/2026-09-25-xcode27.2-appintents-recheck.md)、
正式版の結果: [devlog/2026-11-01-xcode27.2-release-recheck.md](devlog/2026-11-01-xcode27.2-release-recheck.md)）。

## 凡例

| 記号 | 意味 |
|:--:|---|
| ✅ | 採用済み（コードにある） |
| ⬜ | **未採用だが着手すれば価値が出る** |
| ⏸ | 意図的不使用（API は把握済み・このアプリには不要と判断） |
| 🚫 | 不適合 / 対象外（題材が持っていない、または適合できない） |
| ⛔ | deprecated（採用しない） |
| ⏳ | やりたいが外部要因（SDK バグ等）でブロック中 |

---

## 1. Intent の基本

| API | 一言 | 状態 | このアプリでの扱い |
|---|---|:--:|---|
| `AppIntent` | アクションの宣言 | ✅ | Intent ファイル 25 本。全アクションがここを通る |
| `@Parameter` | Siri / Shortcuts に見せる入力 | ✅ | 22 ファイルで使用 |
| `@Parameter(requestValueDialog:)` | 値を聞くときの文言 | ⬜ | 非 optional はシステムが自動で聞き返すため未使用。文言を作り込むなら候補 |
| `ParameterSummary` / `Summary` / `When` / `Switch` | Shortcuts エディタでのパラメータ表示 | ✅ | 16 ファイル。条件分岐（`When`）まで使用。**summary は表示の allowlist**なので、Intent が変えられるパラメータは trailing ブロックまで含めて全部載せる（`AGENTS.md` 参照） |
| `IntentDescription` | 説明・カテゴリ・検索キーワード | ✅ | 24 ファイル |
| `IntentDescription.resultValueName` | 戻り値のマジック変数名 | ✅ | `TodoEntityQuery` / `CategoryEntityQuery` |
| `isAssistantOnly`（`AssistantSchemaIntent`） | Shortcuts に出さず Apple Intelligence 専用にする | ⏸ | 単に隠すだけなら `isDiscoverable = false` で足りている。**本来の用途は移行**で、公開済み Intent の形がスキーマ要求と合わないときは「別 Intent + `isAssistantOnly = true`」で旧 Intent に保存済みショートカットを担わせる（Apple の指示）。本アプリは 1.0 が公開前だったので `AddTodoIntent` / `UpdateTodoIntent` を直接作り直した（#138 / 経緯は devlog 2026-09-12） |
| `isDiscoverable = false` | 内部用 Intent を Siri / Shortcuts から隠す | ✅ | 6 本（`QuickSnooze` / `DeleteTodoImmediately` / `SetTodoCompletion` / `Reorder` / snippet 2 本） |
| `IntentResult` / `.result(value:dialog:)` | 実行結果の返却 | ✅ | 全 Intent |
| `OpensIntent` | 別 Intent を続けて開く | ⏸ | 返り値の型に現れるので、バックグラウンド実行でもアプリを開こうとする。値を返す Intent は返すだけにし、開くのはスニペットのボタン（`LaunchAppIntent`）に分けた |
| `CustomAppIntentErrorConvertible` | 自前エラーをシステムのエラー語彙へ | ✅ | `IntentError.notFound` → `entityNotFound` |
| `CustomLocalizedStringResourceConvertible` | エラー文言のローカライズ | ⏸ | 上記の `CustomAppIntentErrorConvertible` を採用したので不要 |
| `AppIntentsPackage` | Intent をパッケージに置く | ⏸ 意図的不使用 | 全パッケージが静的リンクなのでマージは宣言なしで起きる。宣言が足す `extract.packagedata`（マングル名での実行時参照）が、配布ビルドで App Intents がバンドルごと読まれない原因だったため全廃した。詳細は insights/03 |
| `PersistentlyIdentifiable.persistentIdentifier` | 型の永続 ID を型名から切り離す | ⏸ | 既定値が素の型名で、パッケージ名やモジュール名の変更では動かない。**型名を変えるときに旧名を固定する**用途なので、まだ必要になっていない |
| `openAppWhenRun` | 旧・アプリを開くフラグ | ⛔ | `supportedModes` へ移行済み |

## 2. Intent の種別（プロトコル）

| API | 一言 | 状態 | このアプリでの扱い |
|---|---|:--:|---|
| `OpenIntent` | 「〇〇を開く」の system intent | ✅ | `OpenTodoIntent` / `OpenCategoryIntent` |
| `DeleteIntent` | 「削除する」の system intent | ✅ | `DeleteTodosIntent`（バルク） |
| `SetValueIntent` | 絶対値セット（トグル UI 用） | ✅ | `SetTodoCompletionIntent` |
| `ShowInAppSearchResultsIntent` | アプリ内検索へ橋渡し | ✅ | `ShowTodoSearchResultsIntent`（`#if !os(watchOS)`） |
| `SnippetIntent` | Siri 応答に SwiftUI を埋める | ✅ | `TodoSnippetIntent` / `TodoSummarySnippetIntent` / `ShowTodosSnippetIntent` |
| `SnippetIntent.reload()` | snippet を外から更新 | ⬜ | データが外から変わったときに Siri の表示を追随させられる |
| `LiveActivityIntent` | Live Activity の状態を触れる | ✅ | `ToggleTodoCompletionIntent` / `QuickSnoozeTodoIntent`（`#if os(iOS)`） |
| `UndoableIntent` | 取り消し可能な操作 | ✅ | 削除 3 本 + 完了トグル。登録は `TodoUndoRegistrar` に集約 |
| `LongRunningIntent` | 30 秒制限を超える処理 | ✅ | `CompleteTodosIntent` |
| `CancellableIntent` | グレースフルキャンセル | ✅ | 同上（`performBackgroundTask(operation:onCancel:)`） |
| `ProgressReportingIntent` | 進捗を Siri UI に出す | ✅ | `LongRunningIntent` 経由で自動的に準拠。`progress` を更新している |
| `SetFocusFilterIntent` | 集中モード連携 | ✅ | `TodoFocusFilterIntent`（カテゴリ / 急ぎのみ / 完了を隠す） |
| `WidgetConfigurationIntent` | ウィジェットの設定 Intent | ✅ | `TodoWidgetConfiguration` |
| `ControlConfigurationIntent` | コントロールの設定 Intent | ✅ | `SelectTodoConfigurationIntent` |
| `TargetContentProvidingIntent` | シーンへのコンテンツ遷移 | ✅ | `LaunchAppIntent`（iOS / visionOS のみ準拠。macOS / watchOS は SDK で unavailable） |
| `UISceneAppIntent` + `AppIntentSceneDelegate` | cold start でシーンに Intent を届ける | ✅ | `LaunchAppIntent` / `OpenTodoIntent` + `SceneDelegate.applyNavigation()` |
| `URLRepresentableIntent` | Intent を URL で表現 | ✅ | `OpenTodoIntent`（`OpenIntent` との組み合わせで無償） |
| `AudioPlaybackIntent` | 再生系 | 🚫 | 再生機能がない |
| `RunSystemShortcutIntent` / `SystemShortcut` | システム側ショートカットの実行（iOS 27, iOS 限定） | 🚫 | `SystemShortcut` に公開イニシャライザが無く、アプリから値を作れない（RC 27A266a / 27.1 / 27.2 の swiftinterface で確認） |
| `_ModelDelegationIntent` / `IntentResponseStream` | 応答をストリームで返す（iOS 27） | 🚫 | 下線付き + `@_documentation(visibility: internal)`。公開 API として使えない（27.1 / 27.2 でも同じ） |
| `CustomIntentMigratedAppIntent` | SiriKit からの移行 | 🚫 | SiriKit 資産がない |
| `LiveActivityStartingIntent` | 旧・LA 開始専用 | ⛔ | iOS 17 で deprecated。`LiveActivityIntent` が後継 |
| `PredictableIntent` | 実行タイミングを予測して提案 | ⬜ | 前提の donation はシステムが記録している（2026-08-30 実測）ので、**不可能ではなく未着手** |
| `ForegroundContinuableIntent` | 旧・動的 foreground 化 | ⛔ | `.foreground(.dynamic)` が後継 |

## 3. 実行制御

| API | 一言 | 状態 | このアプリでの扱い |
|---|---|:--:|---|
| `supportedModes` `.background` | アプリを開かない | ✅ | 変更系のほぼ全部 |
| `.foreground(.immediate)` | すぐ前面 | ✅ | `LaunchAppIntent` / `Open*Intent` |
| `.foreground(.deferred)` | 背景で始めて必要なら前面 | ✅ | `AddTodoIntent` |
| `.foreground(.dynamic)` / `continueInForeground()` | `perform()` 内で前面化を判断 | ⏸ | Siri からは `canContinueInForeground` が常に真なので、「開けるなら開く」は Siri から呼ぶたびにアプリを開く。値を返す Intent は `.background` 専用、開くのは `LaunchAppIntent` / `OpenTodoIntent` と役割で分ける（`ShowTodosIntent` で一度採用して戻した） |
| `systemContext.currentMode` / `canContinueInForeground` | 実行モードの参照 | ⏸ | 上と同じ理由で参照する必要がない |
| `systemContext.locale` / `isVoiceOnly` | 実行文脈の言語・音声のみかの参照 | ⏸ | RC 27A266a / 27.1 / 27.2 の公開 SDK に存在（`preciseTimestamp` / `isVoiceOnly` / `locale` の 3 つのまま）。現行は返却する値と dialog に表示を任せるため直接参照しない。呼出元の識別には使えない |
| `allowedExecutionTargets` | 実行プロセスを固定 | ✅ | **書き込み系は全部 `[.main]`**。読み取り系は固定しない。宣言漏れは `IntentExecutionTargetsTests` が検出 |
| `performBackgroundTask` | 長時間処理の入れ物 | ✅ | `CompleteTodosIntent` |
| `performBackgroundTask(options:)` / `LongRunningTaskOptions` | `.requiresGPU` の宣言（iOS 27） | 🚫 | GPU を使う処理がない。バルク完了は SwiftData の書き込みだけ |

## 4. 対話・応答

| API | 一言 | 状態 | このアプリでの扱い |
|---|---|:--:|---|
| `IntentDialog` | Siri が読む / 表示する文言 | ✅ | 9 ファイル |
| `IntentDialog(full:supporting:)` | 音声専用と視覚併用を分ける | ✅ | `ShowTodosIntent` ほか |
| `ShowsSnippetView` / `.result(view:)` | 応答に View を添える | ✅ | snippet 2 本 |
| snippet 内 `Button(intent:)` | 応答から次のアクション | ✅ | `TodoSnippetView` |
| `requestConfirmation` | 実行前の確認 | ✅ | `DeleteTodoIntent` / `DeleteTodosIntent`。**UI からは呼べない**ので確認なし版を用意 |
| `requestConfirmation(actionName:snippetIntent:)` | 確認に snippet を添える | ⏸ | 確認は UI 側の `.confirmationDialog` に寄せているので出番がない |
| `requestChoice` / `IntentChoiceOption` | 選択肢を出す | ✅ | `SnoozeTodoIntent`（スヌーズ期間） |
| `requestValue` | 不足パラメータを能動的に聞く | ⏸ | 非 optional はシステムが自動で聞き返す。着手するときに再評価 |
| `requestDisambiguation` | 候補から選ばせる | ⏸ | Entity は Query が解決するため出番がない |
| `ContainerRelativeShape` | snippet 背景の角丸 | ⏸ | snippet は標準レイアウトのまま。作り込むなら候補 |

## 5. Entity とプロパティ

| API | 一言 | 状態 | このアプリでの扱い |
|---|---|:--:|---|
| `AppEntity` | 名詞モデル | ✅ | `TodoAppEntity` / `CategoryAppEntity` / `SubTaskAppEntity` / `TodoSectionAppEntity` |
| `TransientAppEntity` | クエリ不要の一時 Entity | ✅ | `TodoListSummaryEntity`（`GetTodoSummaryIntent` の戻り値） |
| `AppEnum` | パラメータ用の列挙 | ✅ | `TodoFilterType` / `AppScreenTarget` / `TodoListType` |
| `@UnionValue` | 複数 Entity 型を 1 つの値に | ✅ | `TodoOrCategory`（検索 / Visual Intelligence）。**`@Parameter` の `default:` と、コレクション用の `size:` は 27.2 SDK 追加**（`anyAppleOS 27.2`）なので deployment target 27.0 の現状では書けない |
| `@Property` | システムに見せる属性 | ✅ | 4 Entity |
| `@ComputedProperty` | 同期 getter の派生属性 | ✅ | `TodoAppEntity.isOverdue` ほか |
| `@DeferredProperty` | 非同期の遅延取得属性 | ✅ | `TodoAppEntity.subtaskProgress` |
| `@Property(indexingKey:)` | Spotlight キーへの宣言的マッピング | ✅ | title → `\.title` / description → `\.contentDescription`。iOS / macOS / **visionOS**（watchOS / tvOS は SDK で unavailable なので素の `@Property`） |
| `DisplayRepresentation` | 表示表現 | ✅ | 全 Entity。実行時値は `"\(value)"` 補間で渡す |
| `DisplayRepresentation` の `synonyms:` | 同義語で認識精度を上げる | ✅ | Todo / Category / SubTask |
| `DisplayRepresentation` の画像 | サムネイル | ✅ | 遅延クロージャで指定 |
| `DisplayRepresentation.Components` | 要求される表示要素の指定 | ⏸ | 現状は text / image で十分 |
| `SyncableEntity` | デバイス間 ID 一貫性 | ✅ | `TodoAppEntity`（String UUID id でそのまま適合） |
| `SyncableEntityIdentifier` | ローカル ID と安定 ID のペア | ⏸ | id が最初から安定なのでペアにする必要がない |
| `OwnershipProvidingEntity` / `EntityOwnership` | public / shared の宣言 | ⏸ | 共有機能がない（個人利用主体）。CloudKit 共有を入れるなら候補 |
| `IntentPerson` / `PlaceDescriptor` への `ValueRepresentation` | システム値型へ bridge | ✅ | 担当者 → `IntentPerson` / 場所 → `PlaceDescriptor`。`TodoAppEntity.location` は `PlaceDescriptor?`（`@Property` は SSU バグを踏まない、2026-08-29 実測）。退避が必要なのは **App Shortcut 登録済み Intent の `@Parameter`** だけで、`AddTodoIntent.location` は `String` のまま（FB24548956 → #57。27.2 toolchain で直ったが、戻す条件は insights 03 の `ValueRepresentation` 節）。**受け取るだけの `init(importing:)` が 27.2 SDK で追加**（`anyAppleOS 27.2`）。export も持つ本アプリには不要 |
| `Transferable` + `ProxyRepresentation` | 共有・ドラッグ&ドロップ | ✅ | `TodoAppEntity` |
| `DataRepresentation` / `FileRepresentation` | バイト列 / ファイルでの転送 | 🚫 | Todo はファイルベースのコンテンツを持たない |
| `URLRepresentableEntity` | URL で Identity を表現 | ✅ | `TodoAppEntity` + `TodoDeepLink` |
| `IntentFile` / `FileEntity` / `FileEntityIdentifier` | ファイルの受け渡し | 🚫 | 同上 |
| `EntityCollection` | バルクパラメータ | ✅ | `CompleteTodosIntent` |
| `IntentParameter.valueState` | 新値 / 明示クリア / 据え置きの区別 | ✅ | `UpdateTodoIntent` + `TodoService.FieldUpdate` |
| `Duration` / `PersonNameComponents` | ネイティブ型パラメータ | ✅ | 所要時間 / 担当者名 |

## 6. Query

| API | 一言 | 状態 | このアプリでの扱い |
|---|---|:--:|---|
| `EntityQuery` | id からの解決 | ✅ | Todo / Category / SubTask の 3 本 |
| `EntityStringQuery` | 文字列検索（自分でフィルタする） | ✅ | 3 本。比較は `localizedStandardContains` |
| `EnumerableEntityQuery` | 全件返す。Shortcuts の Find が自動生成される | ✅ | `TodoEntityQuery` / `CategoryEntityQuery` |
| `EnumerableEntityQuery.findIntentDescription` | Find アクションの説明文 | ✅ | 同上 |
| `EntityQuery.displayRepresentations(for:)` | entity を作らず表示だけ返す | ✅ | 3 本 |
| `suggestedEntities()` | 候補の提案 | ✅ | `TodoEntityQuery` |
| `IndexedEntityQuery` | システム主導の Spotlight 再インデックス | ✅ | `TodoEntityQuery` |
| `IntentValueQuery` | Visual Intelligence の検索結果 | ✅ | `TodoVisualIntelligenceQuery`（`#if canImport(VisualIntelligence)`） |
| `EntityPropertyQuery` + `QueryProperties` / `SortingOptions` | Find を自前実装 | ⏸ | **不要**。`EnumerableEntityQuery` が Find と絞り込みを自動生成する。必要になるのは "many thousands of entities" 規模 |
| `DynamicOptionsProvider` | パラメータの動的選択肢 | ⏸ | 選択肢は `AppEnum` の静的リストで足りる |
| `IntentParameterDependency` | パラメータ間の動的依存 | ⏸ | そういうユースケースがない |

## 7. Spotlight / 検索

| API | 一言 | 状態 | このアプリでの扱い |
|---|---|:--:|---|
| `IndexedEntity` | Spotlight セマンティックインデックス | ✅ | `TodoAppEntity`（iOS / macOS / visionOS。watchOS は対象外） |
| `attributeSet` | 追加の Spotlight 属性 | ✅ | `indexingKey` で書けないものだけ。**二重書きは静かに壊れる** |
| `CSSearchableIndex.indexAppEntities(_:)` | entity の一括登録 | ✅ | `TodoSpotlightIndex`（名前付き index） |
| client state バッチ | 差分インデックスの整合 | ✅ | `clientState(for:)`（SHA-256）+ `beginBatch` / `endBatch` |
| `@AppIntent(schema: .system.searchInApp)` | Siri からアプリ内検索へ | ✅ | `ShowTodoSearchResultsIntent` |
| `associateAppEntity(_:)` / `relatedAppEntityIdentifier` | 既存の searchable item に entity を紐付け | 🚫 | 子アイテム（添付等）がないので対象なし |
| `SpotlightSearchTool` + `LanguageModelSession` | Spotlight を LLM の tool にする | 🚫 | **#52 でスコープ外決着**。残りが FoundationModels 側の作業になる |

## 8. App Shortcuts / Siri フレーズ

| API | 一言 | 状態 | このアプリでの扱い |
|---|---|:--:|---|
| `AppShortcutsProvider` | フレーズの宣言的登録 | ✅ | `TodoAppShortcuts`（**アプリターゲット直下必須**）。8 件 |
| フレーズへの `AppEntity` / `AppEnum` 埋め込み | `Complete <todo> in <app>` の形 | ✅ | 8 件中 5 件がパラメータ入り |
| `updateAppShortcutParameters()` | 候補の再取得 | ✅ | `App.init()` + `TodoService.dataDidChange()` から |
| `shortTitle` / `systemImageName` | iOS 17 以降必須 | ✅ | 全件 |
| `AppShortcutsProvider.shortcutTileColor` | Shortcuts タイルの色 | ✅ | 設定済み |
| `AppShortcuts.xcstrings` | フレーズのローカライズ | ✅ | ja 対応（#70）の最終工程として実施。8 キーすべて String Set で、訳ではなく発話バリエーションを並べる（全値に `${applicationName}` 必須）。schema 適合した Intent はフレーズも訓練も Apple 側が持つので対象外（wwdc2026-8011 `59:03`）。詳細: [docs/insights/04-ui-integration.md](insights/04-ui-integration.md#ja-を入れて分かった-catalog-の配置) |
| negative phrases API | 特定フレーズに反応させない | ⏸ | 誤爆の報告がないので未着手 |
| `SiriTipView` | アプリ内でフレーズを見せる | ⏸ | ガイダンスどおり文脈のある瞬間（3 回目の追加直後）に出していたが、**一覧に割り込んで高さを変える / 出る条件が外から推測できない**ため降ろした。理由は [docs/insights/04-ui-integration.md](insights/04-ui-integration.md#siritipview-は--意図的不使用) |
| `ShortcutsLink` | Shortcuts アプリへの導線 | ✅ | `SettingsView` の「Siri & Shortcuts」（探索の導線なので一覧の一等地には置かない。macOS / watchOS は SDK に型が無い） |

## 9. App Schema（意味ドメイン適合）

| API | 一言 | 状態 | このアプリでの扱い |
|---|---|:--:|---|
| `@AppEnum(schema: .reminders.listType)` | リスト種別の適合 | ✅ | `TodoListType`（watchOS は素の `AppEnum` にフォールバック）。**27.2 SDK で `AssistantSchemaEnum` に `caseDisplayRepresentations` の既定実装が入った**（`anyAppleOS 27.2`）が、deployment target が 27.0 なので宣言は依然必須。文言が何になるかも未確認 |
| `@AppEntity(schema: .reminders.list)` | リストの適合 | ✅ | `CategoryAppEntity`（同上。型名も `WatchCategoryAppEntity` に分ける必要がある） |
| `@AppEntity(schema: .reminders.reminder)` | Todo 本体の適合 | ✅ | `TodoAppEntity`（#56）。モデルに `completionDate` / `tags` / `urls` / `recurrenceFrequency` + `recurrenceInterval` / `locationTriggerEvent` を追加し（`Calendar.RecurrenceRule` は SwiftData 属性にできないので primitive で持つ）、スキーマ要求名は `@ComputedProperty` の別名で満たす。`dueDate` のみ型が衝突するので stored を `dueDateValue` に改名。**親の適合はサブエンティティの適合も要求する**。App Schema は watchOS / tvOS に存在しないので、watch には適合を持たない別型（`WatchTodoAppEntity`）を置く（#87） |
| `@AppEntity(schema: .reminders.locationTrigger)` | 場所トリガー | ✅ | `TodoLocationTriggerAppEntity`（`place: PlaceDescriptor` + `event`） |
| `@AppEnum(schema: .reminders.locationTriggerEvent)` | arrive / depart | ✅ | `TodoLocationTriggerEvent` |
| `@AppIntent(schema: .system.searchInApp)` | アプリ内検索 | ✅ | `ShowTodoSearchResultsIntent` |
| `@AppIntent(schema: .system.open)` | 「開く」の適合 | ✅ | `OpenTodoIntent` / `OpenCategoryIntent`。`OpenIntent` の形がそのまま要求を満たすのでマクロ 1 行（`#if !os(watchOS)`）。**素のプロトコル適合では `assistantDefinedSchemas` が空**で Siri 実行の宣言が付かないので、適合は上乗せではなく必須 |
| `@AppIntent(schema: .reminders.deleteReminders)` | 削除の適合 | ✅ | `DeleteTodosIntent`（`entities: [TodoAppEntity]` が要求と一致。マクロ 1 行） |
| `@AppIntent(schema: .reminders.createReminder)` | 作成の適合 | ✅ | `AddTodoIntent`（#138）。`todoDescription` → `note: AttributedString?` / `isFavorite` → `isFlagged: Bool?` / `dueDate: DateComponents?` / `tags: Set<String>` / `urls: [URL]` / 頻度+間隔 → `recurrence: Calendar.RecurrenceRule?` / `locationTrigger` entity。**非 optional コレクションには `default: []` が必須**（無いと値を聞かれて「やることを追加」だけで動かなくなる）。`images` は `public.image` の**サブタイプ**を `supportedTypeIdentifiers` に列挙する |
| `@AppIntent(schema: .reminders.updateReminder)` | 更新の適合 | ✅ | `UpdateTodoIntent`（#138）。`todo` → `target` リネーム + 上と同じ型変更 + `isCompleted` 追加。アプリ固有のパラメータ（`estimatedDuration` / `assigneeName` / `locationName` / `locationTriggerEvent` / `section` / `images`）は optional のまま残せる |
| `@AppIntent(schema: .reminders.createList)` | リスト作成 | ✅ | `CreateListIntent`。要求は `name` + `type` → `ListEntity` で、`type` は唯一のケースなので `default: .standard` を付けて聞かれないようにしている。**同名を渡すと既存のリストを返す**（リストは名前でしか識別されない面が多いので、2 本目を作ると Todo が静かに分かれる） |
| `@AppIntent(schema: .reminders.createSection)` | セクション作成 | ✅ | `CreateSectionIntent`。要求は `name` + `list` → `SectionEntity` を返す形で、初回ビルドで一致した |
| `@AppEntity(schema: .reminders.section)` | セクション | ✅ | `TodoSectionAppEntity`（watch 用は `WatchTodoSectionAppEntity`）。`TodoSection` をモデルに足してカテゴリ配下のセクションを実装した |
| `@AppEntity(schema: .reminders.group)` | リストのグループ | ⏸ | 適合するにはリストの上にもう 1 階層（モデル + 管理画面 + 作成 Intent）が要る。「リスト → セクション」の 2 階層で足りており、Todo アプリとして階層を深くしない（#139） |
| `@AppIntent(schema: .visualIntelligence.semanticContentSearch)` | Visual Intelligence の「もっと見る」 | ✅ | `TodoSemanticContentSearchIntent` |
| `.system.search`（旧名） | — | ⛔ | `.system.searchInApp` にリネーム |
| `@AppIntent(schema: .camera.openInCaptureMode)` + `@AppEnum(schema: .camera.captureMode)` | カメラを撮影モード付きで開く | 🚫 | 題材にカメラが無い。なお**外部で「Siri から呼ぶと動かない」報告**がある（[FB23562640](https://github.com/kntkymt/ios-app-intents-sample/tree/main/broken-open-camera-intent)。Siri が "something wrong" を返す）ので、採用を検討する日が来たら先に再現を確認する |

Intent 側の適合は**要求がビルドでしか出ない**（ライブ診断・`swift build` は形を検証しない）。
測り方と要求一覧: [docs/insights/03-app-intents-core.md](insights/03-app-intents-core.md#intent-スキーマ適合appintentschema)

## 10. Onscreen / 通知 / 他フレームワーク統合

| API | 一言 | 状態 | このアプリでの扱い |
|---|---|:--:|---|
| `NSUserActivity.appEntityIdentifier` | 表示中の単一 entity を提供 | ✅ | `TodoDetailView` ほか |
| `.appEntityIdentifier(forSelectionType:)` | 一覧の各行を提供 | ✅ | `TodoListView` / `VisionOSTodoView`。**`List` の selection 型が手がかり**なので selection の無い watchOS は行ごとの単一 annotation |
| `.appEntityUIElements` | bounds を推測できない描画に明示 | 🚫 | `Canvas` 等を使っていない |
| `UNMutableNotificationContent.appEntityIdentifiers` | 通知に entity を紐付け | ✅ | Control のエラー通知 |
| `AppEntityAnnotatable` / `UICollectionViewAppIntentsDataSource` | UIKit 側の onscreen 提供 | 🚫 | SwiftUI アプリなので対象外 |
| `MusicContent.appEntityIdentifiers` / `AlarmConfiguration.appEntityIdentifier` | Now Playing / AlarmKit との紐付け | 🚫 | 該当機能がない |
| `RelevantEntities` + `AppEntityContext` | 文脈に応じた entity 寄付 | 🚫 | **todo / reminders 向けの `AppEntityContext` が存在しない**ため適合不能（RC 27A266a / 27.1 / 27.2 でもファクトリは `.audio(_:)` の 1 つだけ） |
| `RelevantIntent` / `RelevantIntentManager` | Smart Stack への Intent 提案 | ⬜ | `WidgetConfigurationIntent` があるので donation なしで成立する経路 |
| `IntentDonationManager.donate(_:)` / `AppIntent.donate()` | 実行履歴の寄付 | ✅ | **Intent を通らない UI 操作だけ**（フィルタ選択 → `ShowTodosIntent` / 行の選択 → `OpenTodoIntent`、`UIActionDonation`）。`perform()` 内では donate しない（#53）。`Button(intent:)` の実行はシステムが既に donation として記録する |
| `AppIntent.callAsFunction(donate:)` | Intent を直接実行し、任意で donate する | ⏸ | **#99 で不採用決着**。アプリ内 UI を `Button(intent:)` からこれに載せ替える案。donate は既にシステムが記録しているので動機が消え、残る利点（戻り値 / エラー / 対話 API）は `@Dependency` + `NavigationModel` と Intent の 2 本立てで足りている。別プロセスでは使えないので、載せ替えると呼び出し形が 2 種類に増える |
| `deleteDonations(matching:)` | 消えた entity の提案を消す | ✅ | 削除 3 経路すべて（呼出元に関係なく正しい後片付け） |
| EventKit / Contacts 連携 | 期限 → カレンダー等 | 🚫 | 別フレームワーク軸。記録のみ |

## 11. ウィジェット / コントロール / ライブアクティビティ

| API | 一言 | 状態 | このアプリでの扱い |
|---|---|:--:|---|
| `Button(intent:)`（ウィジェット） | ウィジェットからアクション | ✅ | Live Activity の完了ボタン。`ToggleTodoCompletionIntent`（`.main` 固定）で、書き込みはアプリのプロセスで起きる |
| `Toggle(isOn:intent:)`（ウィジェット） | ウィジェット内のトグル | ✅ | ホーム画面ウィジェットの行のチェック（`TodoWidgetRow`）。Intent はアプリ内のチェック（`TodoCheckbox`）/ Live Activity と同じ `ToggleTodoCompletionIntent`。書き込みがアプリのプロセスで起きてからリロードが届くまで間があるので、タップ時にシステムが `isOn` を先に反転するトグルにして、丸がその場で切り替わるようにした |
| `Link(destination:)` / `widgetURL(_:)` | アプリを開くだけの導線 | ✅ | 行のタイトル部分（公式推奨）。チェックの `Toggle` とは入れ子にせず横に並べる |
| `invalidatableContent()` | 無効化中の見た目 | ⏸ | 行のタイトル（`Link` の中身）に付けると、その `Link` が URL を渡さなくなり、タップしてもアプリが開くだけになる（iOS 27 シミュレータのホーム画面で実測）。チェックはトグルが先に反転するので、無効化表示は足さない |
| `AppIntentConfiguration` | 設定可能ウィジェット | ✅ | `IntentTodoWidget` |
| `supportedFamilies` | サイズ対応 | ✅ | Small / Medium / Large / ExtraLargePortrait |
| `widgetAccentedRenderingMode` / `widgetAccentable()` | ティント表示時の制御 | ⏸ | SF Symbols のみなので実害が薄い |
| `levelOfDetail` | visionOS で離れて見たときの表示 | ✅ | `.simplified` のときは件数と数件のタイトルだけを大きく出す（`SimplifiedTodoWidgetView`）。macOS / watchOS の SDK には無いので `#if os(iOS) \|\| os(visionOS)` |
| `supportedMountingStyles` | visionOS の壁埋め込み / 置き型 | ⏸ | 既定（両方）のまま。一覧は机にも壁にも置けてよく、片方に絞る理由が無い |
| `widgetTexture` | visionOS の表面素材 | ⏸ | 既定の `.glass` のまま。システムの見た目に揃える |
| `ControlWidget` + `StaticControlConfiguration` | 設定なしコントロール | ✅ | `QuickAddTodoControl` / `TodoCountControl` |
| `AppIntentControlConfiguration` | 設定可能コントロール | ✅ | `ToggleTodoControl`（対象 todo を固定） |
| `ControlWidgetButton` / `ControlWidgetToggle` | 単発 / 2 状態 | ✅ | 用途で使い分け |
| `ControlValueProvider` / `AppIntentControlValueProvider` | 現在値の供給 | ✅ | 2 コントロール（body 直 fetch より推奨） |
| `.controlWidgetActionHint(_:)` | Action ボタン用ヒント | ✅ | 2 コントロール |
| `.controlWidgetStatus(_:)` | 一時的なステータス表示 | ⬜ | Control は dialog も snippet も出ないので、通知に頼らない伝達経路になり得る（まず実機で出るか確認） |
| `.promptsForUserConfiguration()` | 未設定のまま置かせない | ✅ | `ToggleTodoControl`（2026-08-12 に設定シートを確認） |
| `ControlCenter.shared.reloadAllControls()` | コントロールのリロード | ✅ | `WidgetReloader`（`WidgetCenter` だけではコントロールは更新されない） |
| `reloadControls(ofKind:)` | 特定 kind だけ | ⏸ | 全リロードのコストが無視できる規模 |
| `ActivityConfiguration` / Live Activity | ロック画面 + Dynamic Island | ✅ | 期限 1 時間以内で自動表示 |

## 12. テスト

| API | 一言 | 状態 | このアプリでの扱い |
|---|---|:--:|---|
| `AppIntentsTesting` + `IntentDefinitions` | Intent を実経路で実行テスト | ✅ | `IntentTodoUITest/AppIntents/` に 23 テスト（UI テストバンドル必須） |
| `makeIntent(...).run()` | Intent 実行 | ✅ | 追加 / トグル / スヌーズ / サマリ / 連鎖 |
| `entities(matching:)` / `allEntities()` / `suggestedEntities()` | Query の検証 | ✅ | `TodoEntityQueryTests` |
| `spotlightQuery(_:)` | Spotlight 登録の検証 | ✅ | 追加で載る / 削除で消える |
| `viewAnnotations()` | onscreen annotation の検証 | ✅ | 一覧の全行 + 詳細画面 |
| `values(for:)`（valueQueries） | `IntentValueQuery` の検証 | 🚫 | `VisualIntelligence.framework` が Simulator SDK に無く、ビルドから除外される |
| watchOS での `run()` | — | 🚫 | `LNPerformActionPrebuiltErrorCodeActionNotAllowed` で落ちる。watchOS は手動確認（#30） |
| フレーズ（Siri）のルーティング | — | ⏳ | `AppIntentsTesting` に phrase / siri 相当の API は無い。**27.3 beta（27C5020n）で `SiriEvaluations` が入り、実機で Siri を自動で走らせられる**（下の 13 節）。27.3 正式版待ち。それまでは手動（#30） |
| `SiriEvaluations` | Siri に発話させ、呼んだ Intent / 見つけた entity / 読んだ app skill / 返答を採点 | ⏳ | **実機のみ**（シミュレータ不可）・テストターゲットの deployment target 27.3 以上。テストターゲットの追加はプロジェクトファイルの編集になるので 27.3 正式版で Xcode から足す（#30） |
| `xcrun sirimetadataanalyzer` | ビルド済みメタデータを Siri のモデルが読める形か静的に検査 | ✅ | 27.3 のツールチェーンにだけある（27.2 には無い）。**ツールが 0 本だと `SMA109` しか出さず他のルールは何も見ない**。抑止の判断は `scripts/sirimetadataanalyzer-config.json`（理由つき） |
| 非同期に解決する属性の読み出し | `@DeferredProperty`（`subtaskProgress`）の検証 | 🚫 | 読み出しは同期の `as(_:)` / 添字だけで、27.2 正式版（27B52）にも async の読み出しは無い（beta の `get(as:)` は出荷されなかった） |

## 13. Siri のツール（27.3 beta 27C5020n）

Siri AI Developer Preview（iOS / macOS / visionOS 27.3）で、**スキーマに当てはまらない自前の Intent も Siri のモデルが「ツール」として呼べる**ようになった。`ToolIntent` をはじめ、この節で新しく入った型は **27.2 の SDK に無い**ので、`@available` だけでは 27.2 でビルドが通らない（`cannot find type 'ToolIntent' in scope`）。実装形と落とし穴: [insights/03-app-intents-core.md](insights/03-app-intents-core.md#siri-のツールtoolintent)

| API | 一言 | 状態 | このアプリでの扱い |
|---|---|:--:|---|
| `ToolIntent` / `@AppIntent(.tool)` | Intent を Siri のツールにする | ✅ | **12 本**（`ToolIntentConformances.swift`。既存 Intent なので `@available(27.3) extension X: ToolIntent {}` + `#if !os(watchOS) && !os(tvOS)`）。外した Intent と理由はファイル冒頭のコメントと insights |
| `ToolIntent` + primary domain の schema | — | 🚫 | **ビルドエラーで、ターゲットの App Intents メタデータが 1 つも出力されなくなる**（`AddTodoIntent` で実測）。reminders / system の schema 適合 Intent は Siri が既に扱う |
| `@AppEntity(.generable)` / `GenerableEntity` | モデルが値を自分で書く transient entity | ⏸ | ツールが受け取る「プレーンな値」（計画・下書き・時間枠）が無い。スヌーズの長さは `requestChoice` の 4 択で足りている |
| `@Property(description:)`（`@ComputedProperty` / `@DeferredProperty` も） | モデルが読むプロパティの説明 | ⏳ | **27.0 からも出す entity に付けるとビルドできない**。deployment target を 27.3 に上げるまで使えない（上げない判断。`SMA203` が 13 件残る） |
| `@Property(visibility: .internal)` / `IntentVisibility` | Siri / Shortcuts から隠す | ⏸ | 隠すべき機微な値を持っていない。使う場合も上と同じく 27.3 の deployment target が要る |
| `@Property(authenticationPolicy:)` / `AppEntity.authenticationPolicy` | プロパティ / entity 単位の認証 | ⏸ | 認証が要るデータが無い |
| `IntentDescription(_:searchKeywords:)` | ツール検索に使われるキーワード | ✅ | 既存（iOS 16 からある）。ツールの多くが既に持っている |
| `Skills.skillsbundle`（app skills） | Siri が実行時に読むタスクの手引き | ✅ | `IntentTodo/Skills.skillsbundle`（同期フォルダなのでプロジェクトファイルの編集は不要） |
| `SnippetRepresentableEntity` / `CardSnippet` / `EntitySnippetContent` | entity 単位のカード。Siri の返答や会話の履歴で既定の表示の代わりに出る | ⬜ | Apple の説明が出た（[Presenting an entity as a card snippet](https://developer.apple.com/documentation/appintents/presenting-an-entity-as-a-card-snippet)、2026-12-27 確認）。**スキーマ適合の `TodoAppEntity` なら App Store 版の Siri でも対象**。事前に描画される静止画なので中身は entity のプロパティだけで作る。未実装・未計測 |
| `DeleteIntent.Target`（`AppEntityCollectionValue`） | 削除対象を `EntityCollection` / `Set` でも受ける | ⏸ | `DeleteTodosIntent` は `[TodoAppEntity]` のままで要求を満たす（既定の `Target = [Entity]`） |
| `EntityCollectionSearchCriteria` | `EntityCollection` を検索条件に | ⏸ | 宣言は 27.3 SDK から、可用性は anyAppleOS 27.0。使い道が見えるまで据え置き |
| `@AppIntent(schema: .video.*)` ほか video ドメイン | 動画の再生・ウォッチリスト | 🚫 | 題材に動画が無い。API のページは iOS / tvOS / visionOS（iOS 27.3 のリリースノートは macOS も挙げている） |

---

## いま空いている穴（優先度つき）

着手すると決めたら個別の issue を立てる。理由と前提は各行の「このアプリでの扱い」列に書いてある。

1. `.controlWidgetStatus(_:)` — Control のフィードバック経路がもう 1 本増える可能性
2. `SnippetIntent.reload()` — 表示の追随
3. `RelevantIntent` — donation なしで成立する提案経路。**設定の連携セクションに on/off の置き場ができた**
4. visionOS ウィジェット強化（`supportedMountingStyles` / `widgetTexture` / `levelOfDetail`）
5. `AudioPlaybackIntent` — 「この Todo をやる間これを流す」。未採用の Intent 種別

ブロック中のものは #57（GM SDK 棚卸し）。App Schema と watch ターゲットの両立は Apple 報告済みで
#57 にぶら下げた（FB24570185 / `docs/feedback/2026-08-30-app-schema-watch-metadata-merge.md`。Xcode 27.2 でも再現）。

> このリストから外れたもの（`ShortcutsLink` / `AppShortcuts.xcstrings` など）が、いつ・どの判断で
> 外れたかは [docs/devlog/](devlog/README.md) にある。ここには**現在の状態だけ**を置く。
