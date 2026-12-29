# UI層とIntent統合

## Button(intent:) が唯一の実行経路

```swift
import AppIntents  // ← Button(intent:) を使用するために必須

Button(intent: ToggleTodoCompletionIntent(todo: entity)) {
    Label("Complete", systemImage: "checkmark.circle")
}

// 破壊的操作。role: を先に書く（下記注記）。呼ぶのは確認なし版の Intent
Button(role: .destructive, intent: DeleteTodoImmediatelyIntent(todo: entity)) {
    Label("Delete", systemImage: "trash")
}
```

**メリット**:
- 宣言的でシンプル
- Siri/Shortcuts と同じ実行経路
- ボイラープレートが不要

### Button(intent:) の使い分け

| ケース | 方式 | 備考 |
|--------|------|------|
| チェックボックス、お気に入り | `Button(intent:)` | パラメータが既知 |
| 削除ボタン | `Button(role:intent:)` + 確認なし版 Intent | **`role:` を先に書く**（下記注記）。`requestConfirmation` 付きの Intent は UI から呼べない（下節） |
| 作成フォーム | `Button(intent:)` + Computed Property | 動的にIntent生成、dismissは`onChange`で |
| macOS のメニューバー / コンテキストメニュー | `Button(intent:)`（`Commands` の中でも使える） | 対象の Entity は `@FocusedValue` から取る（capture すると古い選択に効く）。詳細: [07-platform-specific.md](07-platform-specific.md#macos-の操作導線ツールバー--キーボード--コンテキストメニュー) |

> **引数順の罠**: `Button(role:intent:)` は `role:` を**先に**書く。`Button(intent: X, role: .destructive)` の順だと別 init に解決されて `"extraneous argument label 'intent:'"` エラーになる（visionOS ビルドで実際に発生、詳細は `07-platform-specific.md` の「Button(intent:role:) の引数順」）。

### 確認を伴う削除は SwiftUI 側で確認して、確認なし版の Intent を呼ぶ

`requestConfirmation` を含む Intent はアプリ内 `Button(intent:)` から呼べない（提示する面が無く `LNPerformActionErrorCodeUnsupportedValueType` で失敗し、**エラー表示も出ずに何も起きない**）。そのため確認は **SwiftUI 側で取り、実行は確認なし版の Intent** に渡す形へ移行済み。

| 経路 | 確認の取り方 | 実行する Intent |
|------|------------|----------------|
| 詳細画面の削除ボタン（`TodoDetailView`） | `.confirmationDialog` + `@State var isConfirmingDelete` | `DeleteTodoImmediatelyIntent` |
| リストのスワイプ削除（`DeleteButton`） | スワイプして Delete を押す操作自体が確認 | `DeleteTodoImmediatelyIntent` |
| macOS の一覧（⌫ / 行の右クリック / やること ▸ 削除） | `.confirmationDialog(_:item:)` + `@State var todoPendingDeletion`（3 経路とも同じダイアログ） | `DeleteTodoImmediatelyIntent` |
| Siri / Shortcuts | Intent 内の `requestConfirmation` | `DeleteTodoIntent` |

`DeleteTodoIntent`（確認付き）は Siri / Shortcuts 専用と考える。**AppIntentsTesting では検出できない**（Siri/Shortcuts 経路では成功するため）ので、UI 経路は UI テストで押さえる。経緯: [docs/devlog/06-control-widget-ios26.md](../devlog/06-control-widget-ios26.md)、詳細: [03-app-intents-core.md](03-app-intents-core.md)。

**⏸ `MergeListsIntent` には確認を付けない。** 統合元のリストは消えるが、やることは統合先へ移るので失われない。
確認を付けるのは「データが失われる操作」（やること / リスト / タグの削除）に限る。

### 添付リンクは web リンクだけ開く

やることの `urls` は Siri / ショートカットからも入り、iCloud で同期されるので、スキームはアプリが選んだものではない。
`TodoLinkRow` は `TodoAttributes.isOpenable(_:)`（`http` / `https`）のときだけ `Link` にし、それ以外（`tel:` や
他アプリのスキーム）は文字として表示する。保存はそのまま行う（書き込み時に捨てると「入れたリンクが消えた」になる）。

### 直接 `perform()` を呼ばない

Intent の `@Dependency` はシステムが `Button(intent:)` 経由で dispatch した時にのみ `AppDependencyManager` から解決される。`Task { try? await intent.perform() }` のように手動で呼ぶと `@Dependency` がゼロ初期化状態になり、ModelContainer 利用時点でクラッシュする。

```swift
// ❌ watchOS などで @Dependency 未解決のまま実行→クラッシュ
Button {
    Task { try? await AddTodoIntent(title: title).perform() }
} label: { Label("Add", systemImage: "plus") }

// ✅ Button(intent:) でシステム dispatch 経由にする
Button(intent: AddTodoIntent(title: title)) {
    Label("Add", systemImage: "plus.circle.fill")
}
```

アプリを開くだけの導線は **`Link(destination:)` を優先**する（Apple 公式推奨、詳細は「Widget への Button(intent:) 統合」節参照）。

watchOS でも同じ規則が適用される（`role:` を外した `Button(intent:)` を使えば watchOS でも動く）。

経緯: [docs/devlog/04-ui-integration.md](../devlog/04-ui-integration.md)

---

## onAppIntentExecution は使わない（`@Dependency` + `perform()` に寄せる）

`onAppIntentExecution(_:perform:)` は `TargetContentProvidingIntent` な Intent の実行をシーン側で
受ける View modifier（iOS 26+）。**本プロジェクトは採用していない。**

| パターン | 知識の向き | 判断 |
|---------|-----------|------|
| `@Dependency` + `perform()` | Intent がアプリ状態を知っている | ✅ 採用。cold start でも確実に目的の画面へ行ける / macOS・watchOS でも同じ形が書ける |
| `onAppIntentExecution` | App（View）が Intent を知っている | ⏸ 宣言的で View 側に集約できるが、**cold start で完走しないことがある**（実機で経験）。macOS / watchOS では型自体が使えない |

`perform()` が実装されていると**アクションクロージャの後に** `perform()` が呼ばれるため
（[公式](https://developer.apple.com/documentation/SwiftUI/View/onAppIntentExecution(_:perform:))）、
仮に併用するならナビゲーションはどちらか一方に寄せる必要がある。これも「1 か所に集約」を崩す。

### macOS / watchOS で使えない理由は availability（`canImport` では判定できない）

フレームワークの有無ではなく API の availability（Xcode 27 beta 5 / macOS 27 SDK で実測）:

- `_AppIntents_SwiftUI.framework` は **ネイティブ macOS SDK にも存在する**。`My Mac` destination で `#if canImport(_AppIntents_SwiftUI)` は `true` になる。
- ただし macOS スライスの `.swiftinterface` に `onAppIntentExecution` の宣言は**無い**（iOS スライスにはある）。
- 前提となる `TargetContentProvidingIntent` 自体が `@available(macOS, unavailable)` / `@available(watchOS, unavailable)` で、iOS / tvOS / visionOS / macCatalyst 26.0+ のみ。macOS 向けに準拠を書くと `'TargetContentProvidingIntent' is unavailable in macOS` でコンパイルエラーになる。

つまり `canImport` を根拠にしてはいけないケースで、正しい判定軸は `os(...)`。準拠のガードも `#if os(iOS) || os(visionOS)`（macOS と watchOS を外す）が正となる。

`TargetContentProvidingIntent` への準拠自体も同じ条件で切る（`LaunchAppIntent` が該当）:

```swift
#if os(iOS) || os(visionOS)
extension LaunchAppIntent: TargetContentProvidingIntent {}
#endif
```

経緯: [docs/devlog/04-ui-integration.md](../devlog/04-ui-integration.md)

### 代わりに使っている関連 API

- **`AppIntentSceneDelegate`**: シーンレベルで Intent を受けるプロトコル（`scene(_:willPerformAppIntent:)`）。
  `SceneDelegate` で採用済み
- **`UISceneAppIntent`**: `LaunchAppIntent` / `OpenTodoIntent` が準拠（下記「UISceneAppIntent は
  Swift Package 内でも定義できる」）。狙いはマルチウィンドウではなく **cold start**

---

## AppDependencyManager + perform() による安定したナビゲーション

ナビゲーション状態を `AppDependencyManager` に同期登録し、Intent の `perform()` で書き込む。`perform()` は Intent 実行コンテキストで呼ばれるため、SwiftUI シーンの準備完了を待たずに書き込める。シーンが表示されたときに `@Observable` の変化を受けて自動反映される。

```swift
// ナビゲーション状態
@MainActor
@Observable
public final class NavigationModel {
    public var showingAddTodo: Bool = false
    public init() {}
}

// App.init で同期登録
@main
struct IntentTodoApp: App {
    @State private var navigation: NavigationModel

    init() {
        let navigation = NavigationModel()
        self.navigation = navigation
        AppDependencyManager.shared.add(dependency: navigation)
    }

    var body: some Scene {
        WindowGroup {
            TodoListView().environment(navigation)
        }
    }
}

// Intent は @Dependency で取得
struct LaunchAppIntent: AppIntent {
    static let supportedModes: IntentModes = [.foreground(.immediate)]

    @Dependency
    var navigationModel: NavigationModel

    @MainActor
    func perform() async throws -> some IntentResult {
        navigationModel.showingAddTodo = true
        return .result()
    }
}
```

### 遷移先の「状態」は pending 値で受け渡す

「開く」だけでなく「**どういう状態で**開くか」を Intent が指定する場合、`NavigationModel` に `pending〜` を置き、View が `.onChange` / `.onAppear` で自分の state に転写してから nil に戻す、というハンドシェイクに統一している。`.onAppear` 側があることで cold start（Intent が先に走り、View が後から現れる）でも取りこぼさない。

| pending 値 | 書き込む Intent | 転写先 |
|-----------|----------------|--------|
| `pendingSearchText: String?` | `ShowTodoSearchResultsIntent`（`.system.searchInApp`）| `viewModel.searchText` |
| `pendingFilter: TodoFilterType?` | `LaunchAppIntent`（`.incompleteTodos` / `.favoriteTodos` / `.todoList`）| `viewModel.filter` |

```swift
// View 側 (TodoListView)
.onChange(of: navigationModel.pendingFilter) { _, newValue in applyPendingFilter(newValue) }
.onAppear { applyPendingFilter(navigationModel.pendingFilter) }

private func applyPendingFilter(_ filterType: TodoFilterType?) {
    guard let filterType else { return }
    viewModel.filter = TodoFilter(filterType)
    navigationModel.pendingFilter = nil   // 再適用されないよう必ず nil に戻す
}
```

> **注意**: 画面ターゲットの `AppEnum`（`AppScreenTarget`）に case を足しただけでは何も起きない。`perform()` の `switch` で対応する状態を書き込むところまでやって初めて意味を持つ。実際 `.incompleteTodos` / `.favoriteTodos` は長い間 `switch` の `break` に落ちており、Todo Count コントロールや Siri の「お気に入りの Todo を見せて」が**絞り込まれずにアプリを開くだけ**になっていた（経緯: [docs/devlog/04-ui-integration.md](../devlog/04-ui-integration.md)）。列挙が約束した遷移先は、必ず対応する状態書き込みとセットで実装する。

### supportedModes の選択

ナビゲーション目的の Intent には `.foreground(.immediate)` が適切。アプリを即座にフォアグラウンドに持ってきてから `perform()` が実行される。

```swift
static let supportedModes: IntentModes = [.foreground(.immediate)]
```

> この方式のコストは**実行プロセスごとに依存登録が必要**なこと（`App.init()` だけでなく、
> Widget 経由で読み取り系 Intent を走らせるなら `WidgetBundle.init()` にも）。
> 登録漏れは無音の失敗になる: [03-app-intents-core.md](03-app-intents-core.md#実行プロセスごとに登録が必要)

---

### UISceneAppIntent は Swift Package 内でも定義できる（ガードは `canImport` だけでは足りない）

`UISceneAppIntent` は独立した `_AppIntents_UIKit` フレームワークに属する。**Swift Package スコープであることは障壁ではない** — `TodoAppIntents` パッケージ内に `UISceneAppIntent` 準拠の Intent を置いて iOS シミュレータ / My Mac / visionOS シミュレータの 3 destination すべてでビルド成功することを実測で確認済み（Xcode 27 beta 5）。

ただし**ガードの書き方を間違えると watchOS で落ちる**:

| プラットフォーム | `_AppIntents_UIKit.framework` | `UISceneAppIntent` |
|---|---|---|
| iOS / visionOS | あり | 使える |
| watchOS | **あり**（= `canImport` は true） | **無い**（`UIScene` も unavailable） |
| macOS | 無し | — |

`UISceneAppIntent` は `TargetContentProvidingIntent` を継承するため、その `@available(macOS, unavailable)` / `@available(watchOS, unavailable)` をそのまま引き継ぐ。watchOS は「フレームワークは import できるが型が無い」という組み合わせなので、`#if canImport(_AppIntents_UIKit)` 単独では watchOS ターゲットのビルドが `Cannot find type 'UISceneAppIntent' in scope` / `'UIScene' is unavailable in watchOS` で落ちる（実測）。これは本プロジェクトの「[`#if canImport(X)` だけに頼らない](07-platform-specific.md)」と同じ罠。

```swift
// ✅ watchOS を明示的に外す
#if canImport(_AppIntents_UIKit) && !os(watchOS)
```

本プロジェクトは `#if os(iOS) || os(visionOS)` でガードして採用している（`canImport` を使わないので watchOS の罠を踏まない）。適用先は `LaunchAppIntent` と `OpenTodoIntent`。

**採用の理由はマルチウィンドウではなく cold start**。`SceneDelegate` を `AppIntentSceneDelegate` に準拠させ、2 経路をシーンに向ける:

```swift
// 起動済みのシーンに対する実行
func scene(_ scene: UIScene, willPerformAppIntent appIntent: any UISceneAppIntent) {
    appIntent.performNavigation(forScene: scene)
}

// cold start: Intent がきっかけでシーンが作られた場合はここに渡ってくる
func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
           options connectionOptions: UIScene.ConnectionOptions) {
    connectionOptions.appIntent?.performNavigation(forScene: scene)
}
```

`connectionOptions.appIntent` は `willPerformAppIntent` では来ない。**この 1 行を落とすと「アプリは開くが目的の画面に行かない」**が cold start だけで起きる（上の「cold start ナビゲーションは不安定」と同じ症状の別経路）。

**遷移の実装は 1 か所に集約する**。`perform()` と `performNavigation(forScene:)` の両方から同じ `applyNavigation()` を呼ぶ（冪等）。別々に書くと片方だけ直す事故になり、しかも cold start しか壊れないので気づけない。ソースを真とした検出は `NavigationIntentsTests` の `SceneNavigationWiringTests`。

`performNavigation(forScene:)` はプロトコル要件が nonisolated なので、`@MainActor` を付けずに実装して中で `MainActor.assumeIsolated` する。呼び出し元をシーンデリゲート（＝メインスレッド）に限っているから成立する形。

SwiftUI 側の代替は `contentIdentifier` + `handlesExternalEvents` で「どのシーンが処理するか」を宣言する形（wwdc2025-275 23:12–23:26）。本アプリは `WindowGroup` が 1 つで宛先の選択が要らないため、cold start を確定させられる delegate 側を採った。`OpenIntent` と `UISceneAppIntent` を両方満たす Intent は `contentIdentifier` が自動で得られるので、将来ウィンドウを選ばせたくなったらそのまま活性化条件に使える。

経緯: [docs/devlog/04-ui-integration.md](../devlog/04-ui-integration.md)

---

## View は struct 抽出、computed-property View は避ける

[CODING_GUIDELINES.md](../CODING_GUIDELINES.md#swiftui-のベストプラクティス) で規約化しているが、実装では崩れやすい。本プロジェクトでは `TodoListView` / `TodoDetailView` の各セクションを以下のような粒度で `private struct: View` に分割している。computed-property や method-returning `some View` は差分追跡単位にならず、親 `body` 全体が再評価されるため、メンテナンス時の体感パフォーマンスが落ちやすい。

```swift
// ✅ 実例: TodoDetailView の分割
TodoDetailContent(todo: item)      // 全体
  TodoDetailHeaderSection(todo:)   // チェックボックス + タイトル + ステータスバッジ
  TodoDetailDueDateSection(...)    // 期限
  TodoDetailTimeRemainingLabel(...) // TimelineView でライブ更新
  TodoDetailSubtasksSection(...)
  TodoDetailMetadataSection(...)
  TodoDetailActionsSection(...)
```

ポイント:

- **DueDateStatus を切り出し直す**: 複数セクションで "overdue / dueSoon" 判定が必要なら、`Domain.DueDateStatus.evaluate(date:isCompleted:)` を共通で呼ぶ。
- **`TimelineView(.periodic(from:by:))`** で時間経過を受ける View は struct 化しておくと `context.date` を閉じ込められてテストもしやすい。
- **Formatter は `static let` で共有**: `DateComponentsFormatter` などはインスタンス化コストが高いので、struct 内に `static let` で 1 度だけ生成する。

---

## @Observable + @MainActor

Observation frameworkを使用する際は、必ず `@MainActor` を付与する。

```swift
@MainActor
@Observable
public final class TodoListViewModel {
    public private(set) var todos: [TodoAppEntity] = []
    public private(set) var isLoading = false
    public var errorMessage: String?
}
```

### App Intents vs ViewModel の役割分担

- **App Intents** = ビジネスロジック（CRUD、Siri/Shortcutsからも使用、検索クエリ実行含む）
- **ViewModel** = UI状態管理（フィルター状態、ソート順、検索テキスト）

---

## プラットフォーム条件分岐

iOS専用APIは `#if os(iOS)` で分岐する。

```swift
TextField(.copy("Title"), text: $title)
#if os(iOS)
    .textInputAutocapitalization(.sentences)
#endif
```

---

## App Shortcut をアプリ内で知らせる面は `ShortcutsLink` だけにする

App Shortcut は Spotlight / Siri / Shortcuts から自動で見つかるが、**ユーザーが「言えること」を
知らない**限り使われない。SDK 27 でこの教育に使える API は 2 つ。

| API | 役割 | 本アプリ | 可用性（SDK 27 実測） |
|---|---|---|---|
| `ShortcutsLink` | App Shortcut を**一覧して探索**させる | ✅ 設定「Siri & Shortcuts」（`SettingsView`） | iOS / visionOS。**macOS / watchOS は SDK に型が無い**（`#if` が必要、`@available` では足りない） |
| `SiriTipView` | **今やった操作**のフレーズを教える | ⏸ 意図的不使用 | iOS / tvOS / watchOS / visionOS。**macOS unavailable**（macCatalyst も） |

どちらも SDK 27 で deprecated ではない。ただし **Apple が最後にこの 2 つに触れたのは
wwdc2022-10169 / 10170 と wwdc2023-10102** で、2024 以降のセッションには一度も出てこない
（WWDC26 の公式 App Intents サンプル 4 本も両方 0 件使用）。discoverability の主題は Spotlight
インデックスと schema 側に移っている。

### `SiriTipView` は ⏸ 意図的不使用

公式ガイダンスは場所ではなく**タイミング**を指定している。

> "It's important that you **carefully select moments** within your app to surface these tips, at a
> time when people are likely to benefit from the education, such as **immediately before or after
> completing an action that they may want to repeat** in the future." — wwdc2022-10169 `18:58`

このガイダンスどおりに置いた（アプリの追加シートで 3 回目の追加をした直後、通算 2 回まで）が、
**出方そのものが作り物に見える**という判断で降ろした。理由は 3 つで、どれもタイミング調整では
解決しない:

- バナーが**一覧の上端に割り込んで高さを変える**。`FocusFilterBanner` /
  `MissedFeedbackBanner` と違い「今そういう状態だから出ている」わけではないので、レイアウトが
  動く理由がユーザーから見て存在しない
- 出る条件が**確率的に見える**。3 回目の追加という内部カウンタは外から推測できないので、
  同じ操作をしたのに出る / 出ないが説明できない
- 教育したい相手（フレーズを知らない人）と、出る相手（アプリ UI で追加を繰り返す人）は
  **ほぼ同じ人**で、その人はすでにアプリ内で目的を達している

`ShortcutsLink` の側は残っている。**探しに来た人に一覧を見せる**のは、割り込まないぶん
コストが無い。

経緯: [docs/devlog/2026-09-17-list-tag-management-and-ui-polish.md](../devlog/2026-09-17-list-tag-management-and-ui-polish.md)
（降ろした判断）/ [docs/devlog/04-ui-integration.md](../devlog/04-ui-integration.md)（置いていた頃）

### `ShortcutsLink` は設定に置く

> "we've also included a new `ShortcutsLink` that will launch to a list of Shortcuts from your app.
> This new element is **great if your app has a lot of App Shortcuts and you want to let users
> explore all of them**." — wwdc2022-10170 `20:19`

探索の導線であって主要動線ではないので、一覧の一等地ではなく設定画面に置く。macOS には型自体が
無いため、Mac の設定（`MacSettingsView`）にはこのセクションが無い。
Mac の導線は Shortcuts アプリ側の一覧。

置き場を動かしても**アプリ内では何も壊れて見えない**経路なので、到達可能性は UI テストで押さえる
（`IntentTodoUITest.testSettingsShowsShortcutsLink`）。

---

## 「管理」と「閲覧」を別の画面に置く

リストは 2 つの画面に出るが、**別のことをする画面**なので分けてある。

| | 画面 | 置き場 | できること |
|---|---|---|---|
| 閲覧 | `TodoListsBrowseView` | 一覧のツールバー（`folder`）。Mac は左端の列（`TodoListsSidebar`）にいつも出す | どのリストを見るか選ぶ。選ぶと一覧に戻り、**ナビゲーションタイトルがそのリスト名になる** |
| 管理 | `ListManagementView` / `TagManagementView` | 設定の「管理」 | 作成 / 名称変更 / 色 / 統合 / 削除 |

同じ画面に両方を載せると、**ふだんの閲覧の動線上に破壊的な操作が並ぶ**。リストを選ぶのは
「やることを読む」作業の一部で、リストの名前を変えるのは稀な設定作業なので、頻度と可逆性が
違うものを 1 か所に混ぜない。

リストの絞り込みは**フィルタメニューから外した**。フィルタ（状態）とタグは「同じものをどれだけ
絞るか」だが、リストは「何を見ているか」を変える軸で、タイトルが変わるものをメニューの 1 行に
畳むと変化の理由が見えない。

## 設定画面が持つもの（管理 / 連携 / 情報 / 診断）

`SettingsView` は 4 セクション。順番は「使う頻度が高いものから」。

| セクション | 中身 | なぜ設定にあるか |
|---|---|---|
| Manage | リスト / タグの管理画面への行（`SettingsSubscreenLink`） | 上記のとおり閲覧と分ける |
| Siri & Shortcuts | `ShortcutsLink` | 上記のとおり探索の導線 |
| About | バージョン (ビルド) | 「動かない」の切り分けが、配布経路を通ったビルドかどうかで変わる |
| Diagnostics | Query Calls / 各種再読み込み / App Group パス | 下記のとおり debug と TestFlight だけ |

**macOS は同じセクションをタブに分けて出す**（`MacSettingsView`。Graphica・Patchday と同じ構成）。
設定ウィンドウは画面を積む場所ではないので、押し込みは使わず、奥の画面は自分の
`NavigationStack` を持つシートで開く（`SettingsSubscreenLink`。iOS / visionOS では `NavigationLink`）。
ウィンドウはペインの中身ぴったりの大きさになる。

`Settings` シーンとして宣言するので ⌘, で開く。シーンは
`WindowGroup` の environment を継承しないので、**`.modelContainer(modelContainer)` を明示的に
付け直す**（付け忘れると管理画面の `@Query` に store が無く、リストが 0 件に見える）。

### 診断は debug と TestFlight で出す（App Store 版では出さない）

`DiagnosticsAvailability.isEnabled` が 1 か所で決めている。`#if DEBUG` だけにしていたときの
問題は単純で、**ここで見たい壊れ方は App Store Connect を通った後にしか起きない**
（App Intents のメタデータが配布で読まれない、システムがどのクエリを呼んだか）。debug ビルド
でしか存在しない診断は、そのために書いた失敗を見られない。

TestFlight の判定はレシートのファイル名（`sandboxReceipt`）で、**TestFlight 配布で実際に出ることを
確認済み**（1.1.2 / 2026-09-18）。ローカルビルドでは検証できない類なので、ここは推論ではなく実測。

結果として `QueryCallLogView` は release にもコンパイルされる。文言は `Text(verbatim:)` のまま
（読者は開発者で、App Store 版からは到達できない）。`QueryCallLog.record` も同じフラグで黙る。

---

## ツールバーは文字ではなく記号（ただし HIG が名指しした例外がある）

> "Prefer simple, recognizable symbols for items instead of text, **except for actions like *edit*
> that aren't well-represented by symbols**." — Apple: HIG, Toolbars

> "Use the standard Back and Close buttons. … Prefer the standard symbols for each, and **don't use
> a text label that says *Back* or *Close***." — 同

適用した結果:

| 場所 | 変更後 | 根拠 |
|---|---|---|
| 追加 / 編集シートの Cancel | `xmark` | Close は標準記号にする、と HIG が名指し |
| 追加シートの Add / 編集シートの Save / リスト詳細の Save | `checkmark` | 確定操作は記号で伝わる |
| 設定シートの Done | `xmark`（`.cancellationAction`。確定するものが無いので閉じる側の席） | 同（モーダルを閉じる） |
| 詳細画面の Edit | **文字のまま** | HIG が *edit* を例外として名指ししている |

**macOS だけ文字を残す。** `ToolbarActionLabel` が `#if os(macOS)` で分けており、Mac ではこれらが
ウィンドウのツールバーに並ぶ（フォームの上のダイアログという扱いで、タイトル付きプッシュボタンが
期待される面）。分岐を 1 つの型に閉じてあるので、追加シートと編集シートが別々に変わることはない。

一覧画面のツールバーは元から全部アイコン。

### 項目にはタイトル・placement・role を必ず付ける（iPhone Duo の縦のバー）

iPhone Duo ではツールバーの項目が画面端の縦のバーへ自動で移り、シートのツールバーも同じバーに入る。
入りきらない項目はシステムのオーバーフロー（⋯）へ回る。そのときに使われるのがタイトルと placement / role。

| ルール | 書き方 | 守らないと |
|---|---|---|
| 画像だけの項目にもタイトル | `Label(…, systemImage:)` + `.labelStyle(.iconOnly)`（素の `Image` + `accessibilityLabel` は不可） | オーバーフローに載れず、畳まれる代わりに**消える** |
| 閉じる / キャンセルは `.cancellationAction` | `Button(role: .close)` / `Button(role: .cancel)` | 確定の席に並んでしまう |
| 確定は `.confirmationAction` | `Button(role: .confirm, intent:)`（`Button(intent:)` にも role を渡せる） | 目立つ扱いにならない |
| 「その他」は自前の ellipsis メニューにしない | iOS は `ToolbarOverflowMenu { … }` | ⋯ がシステムのものと 2 つ並びうる |

`ToolbarOverflowMenu` は iOS / visionOS 27 のみ（macOS には無い）。このアプリは **iOS だけ**置き換え、
macOS / visionOS は自前の `Menu` のまま。引き換えにしたものが 2 つある:

- **⋯ のアイコンは変えられない。** 絞り込み中にアイコンを `.fill` にする表示は iOS では出せない
  （macOS / visionOS には残してある）
- **メニュー内の項目から `accessibilityIdentifier` が落ちる。** ボタン自体はシステムの識別子
  （`OverflowBarButtonItem`、Duo の縦のバーでは `BottomOverflowBarButtonItem`）になる。
  UI テストは `IntentTodoUITest/ToolbarMenus.swift` を通し、行は記号（`gearshape` など）で引く。
  split view では列ごとに ⋯ が 1 つずつ出る

経緯: [docs/devlog/2026-10-12-duo-toolbar-1.1.8.md](../devlog/2026-10-12-duo-toolbar-1.1.8.md)

---

## リスト / タグで絞り込む: タグは必ず fetch 越しに読む

一覧の絞り込みは 2 軸ある（`TodoFilter` は状態、`TodoListFilter` はリスト）。リストは
`TodoAppEntity.category` に載っているので同期的に読めるが、**タグは載っていない**
（`@DeferredProperty`。`TodoItem.tags` を直接読むと削除済みオブジェクトで trap するため）。

そこで `TodoOrganizeSnapshot` を **`fetchAll()` 越しに 1 回作る**。fetch は削除済みを返さないので、
ここでだけ `item.tags` を触ってよい。`@Query` の結果は**変更検知の合図としてだけ**使う
（`TodoStoreDigest.make(todos:categories:)` — スカラーしか読まないので、削除済みが 1 フレーム
混ざっても安全）。

```swift
.task(id: TodoStoreDigest.make(todos: todoItems, categories: categories)) {
    organize = (try? service.organizeSnapshot()) ?? .empty
}
```

- digest は **件数 + 最新 `modifiedAt` + リスト名と色**。リスト名の変更は Todo を 1 件も触らない
  ので、名前を入れておかないと管理画面が更新されない
- スナップショットが `nil`（初回読み込み前）のときは**タグ絞り込みを無効にする**。全件を隠すと
  「そのタグの Todo が無い」と見分けが付かない
- 検索もこのスナップショットを使い、タイトル / 説明 / リスト名 / タグを見る。タイトルだけだと
  「リスト名で検索したのに 0 件」が起きて、検索が壊れているように見える

### 検索対象を広げたら「なぜヒットしたか」を行に出す

4 か所（タイトル / 説明 / リスト名 / タグ）を見るようにすると、**タグで当たった行が何も
当たっていない行と見分けが付かない**。行が自分の理由を説明する必要がある。

- **タイトルは一致部分を強調する**（`AttributedString.highlighting(_:in:)` で
  `inlinePresentationIntent = .stronglyEmphasized`）。理由がその場に見えるので説明文は要らない
- **タイトル以外で当たったときだけ** `TodoSearchReason` をキャプションに出す。タグはチップ、
  リストはフォルダ記号付き、説明は「説明に一致」。チップは 2 つまで + `+N`
- 判定は `TodoSearchMatch.make(for:term:organize:)` に閉じてあり、**絞り込みと同じ
  `localizedStandardContains(_:)`** を使う。行が「フィルタが使っていない理由」を主張しないため

---

## パッケージの UI コピーに `^[…](inflect: true)` を書かない

**パッケージのバンドルは、カタログが列挙しているロケールしか同梱しない。** カタログの
`sourceLanguage` が `en` でも、`en` の localization を持つキーが 1 つも無ければ
`UI_UI.bundle` に `en.lproj` は作られない。つまりソース言語では `.copy("…")` が
**キーそのもの**に落ちる。

素のコピーならキー = 英語なので無害だが、自動文法一致のマークアップだと**そのまま画面に出る**。

```
リストの一覧に「^[0 todo](inflect: true)」と表示される
```

アプリターゲット側は `en.lproj/Localizable.strings` を持つので同じキーでも動く（マークアップの
展開は実行時）。**パッケージだけが踏む**。ウィジェットの「残り n 件」は 2026-09-17 に気づくまで
英語環境でこの状態で出荷されていた。

**複数形はカタログに持たせる。** キーは素の `%lld todos` にして、`en` に
`plural.one` / `plural.other`（必要なら `plural.zero`）を入れる。ビルド後に
`UI_UI.bundle/en.lproj/Localizable.stringsdict` ができることで確認できる。
`%lld remaining` のように単複で形が変わらないものは `en` を足す必要すら無い（キーが正しい英語）。

守り方: `PackageCopyKeyTests`（4 パッケージのカタログにマークアップ入りキーが無いことを見る）。

---

## SPM パッケージの UI コピーと String Catalog

View を SPM パッケージに置くと、UI コピーのローカライズで**2 つの独立した罠**を踏む。どちらも
**アプリ内では正常に見える**（en しか無い間は key がそのまま表示される）ため、翻訳に着手した
時点で初めて「一部の文言だけ英語のまま残る」形で顕在化する。

### 罠 1: パッケージ自身に catalog が無いと、文言はどこにも抽出されない

`xcodebuild -exportLocalizations` で確認できる。`UI` パッケージに String Catalog を置く前は、
`Text("Todos")` のようなリテラルが **1 件も** xcloc に現れない（アプリターゲット側の catalog にも
入らない）。抽出は**ターゲット単位**で、受け皿の catalog を持つターゲットの分しか出てこない。

必要なのは 2 つ:

```swift
// Package.swift
let package = Package(
    name: "UI",
    defaultLocalization: "en",   // これが無いと catalog がローカライズ資源として扱われない
    ...
    targets: [
        .target(
            name: "UI",
            resources: [.process("Resources")]   // Sources/UI/Resources/Localizable.xcstrings
        )
    ]
)
```

`AppIntents` の `LocalizedStringResource`（Intent の title 等）だけは例外で、catalog が無くても
アプリの統合メタデータ経由でアプリターゲットの catalog に出てくる。これがあるため
「パッケージの文言も抽出されている」と誤読しやすい。

### 罠 2: `Text("...")` は実行時に `Bundle.main` を引く

`LocalizedStringKey` の既定 bundle はメインバンドル。パッケージ同梱の catalog（
`Bundle.module` = `UI_UI.bundle`）には**当たらない**。つまり catalog に翻訳を入れても
引かれない。各パッケージに次の口を 1 つ置き、UI コピーは必ずここを通す。

```swift
extension LocalizedStringResource {
    static func copy(_ key: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, bundle: .atURL(Bundle.module.bundleURL))
    }
}

Text(.copy("Cancel"))
Label(.copy("Completed"), systemImage: "checkmark.circle.fill")
Section(.copy("Due Date")) { ... }
```

SwiftUI 側は `Text` / `Label` / `Button` / `Toggle` / `Section` / `Picker` / `TextField` /
`LabeledContent` / `ContentUnavailableView` / `DatePicker` / `navigationTitle` /
`accessibilityLabel` / `confirmationDialog` / `alert` / `searchable(prompt:)` に
`LocalizedStringResource` オーバーロードが揃っているので、ViewBuilder 版に書き換える必要はない。

- 宣言は **internal**（`public` にしない）。`UI` は `LiveActivity` を import するため、両方が
  `public static func copy` を持つと同名メンバで曖昧になる。パッケージ内専用にすれば衝突しない
- `.swiftlint.yml` の `ui_copy_needs_module_bundle` が `Text("...")` 形の直書きを検出する

### 例外: `LocalizedStringKey` 専用の補間

`\(date, style: .relative)` / `\(timerInterval:)` / `\(Image)` は `LocalizedStringKey` だけが
持つ補間で、`String.LocalizationValue`（= `.copy`）では組めない。この場合だけ
`Text("...", bundle: .module)` と bundle を明示する（引き先は `.copy` と同じ）。
lint は行単位で `// swiftlint:disable:next ui_copy_needs_module_bundle` を添えて抑止する。

数値だけを見せる `Text("\(count)")` は `.copy` に通さない。キーが `"%lld"` という翻訳不能な
エントリになるので `Text(count, format: .number)` を使う。

### 型で守る: UI コピーを `String` で運ばない

`Text` / `Label` は `String` を渡すと **verbatim 初期化子**が選ばれる。コンパイルは通り表示も
変わらないが、リテラルは catalog に載らない。UI コピーを運ぶプロパティ / パラメータ /
`displayName` の型は `LocalizedStringResource` にする（`todo.title` のような**データ**の
verbatim 表示は対象外）。

```swift
// ❌ 呼出側のリテラルが抽出されない
StatusBadge(title: "Completed", ...)   // private let title: String

// ✅
StatusBadge(title: .copy("Completed"), ...)   // private let title: LocalizedStringResource
```

読み上げ用ラベルを `label += ", completed"` のように連結するのも同じ理由で不可（区切りと語順が
ロケール依存）。要素ごとに `String(localized:)` してから `parts.formatted(.list(type:width:))`
で並べる。

### 抽出できたかの確認方法

```sh
xcodebuild -exportLocalizations -project IntentTodo.xcodeproj -scheme IntentTodo \
  -localizationPath /tmp/loc -exportLanguage en -destination 'generic/platform=iOS'
```

`/tmp/loc/en.xcloc/Source Contents/Packages/<pkg>/.../Localizable.xcstrings` の件数を前後で
比較する。**このコマンドはソースツリー側の catalog も更新する**ので、抽出結果をそのまま
コミットできる。

翻訳が 1 つも無い言語には `.strings` が生成されない。ソース言語しか無かった頃は
`UI_UI.bundle` に `en.lproj/Localizable.strings` が**入らなかった**のはこのため。ja を入れた
今は `ja.lproj/Localizable.strings` が生成される（下記「ja を入れて分かった catalog の配置」）。

経緯: [docs/devlog/04-ui-integration.md](../devlog/04-ui-integration.md)（2026-08-27 の #50 対応）

---

## ja を入れて分かった catalog の配置

ソース言語は **en のまま**、`ja` を訳として足す構成（`knownRegions = en, Base, ja`）。
catalog は 12 本あり、**どのターゲットに何が入るかは「誰がその文言をリンクしているか」で決まる**。

### 抽出はターゲット単位。ただし Intent コピーは `parameterSummary` しか自動で載らない

`parameterSummary` は AppShortcuts の抽出器が**リンク先ターゲットそれぞれの catalog に同じキーで**
吐く。`Add todo titled ${title}` のような 14 キーは 7 catalog に重複して現れる。

**重複しているコピーは全部同じ訳にする**。1 箇所だけ直すと、呼出元によって言い回しが変わる
という形で壊れる（ビルドは通る）。訳を変えるときは全 catalog を横断して直す。

一方 `title` / `IntentDescription` / `@Parameter(title:/description:)` /
`DisplayRepresentation` / `searchKeywords` / `IntentDialog` は**どこにも抽出されない**ので、
各ターゲットの catalog に手動キーとして持つ。仕組みと落とし穴:
[03-app-intents-core.md](03-app-intents-core.md#intent-のコピーはどこから引かれるか)

### `TodoAppIntents` に catalog を置いても引かれない（`.copy(_:)` の対象外）

Intent コピーは**リンク先ターゲットの main bundle** から引かれる。パッケージに catalog を
置くと Xcode は抽出してくれるが、実行時には参照されない（`bundle:` を明示しようとすると
コンパイルエラーになる）。ビルド成果物で確認できる:

```
IntentTodo.app/ja.lproj/Localizable.strings              Intent のコピー（手動キー + parameterSummary）
IntentTodo.app/ja.lproj/AppShortcuts.strings             Siri フレーズ（String Set）
IntentTodo.app/ja.lproj/nlu.appintents                   ja の NLU 学習データ
IntentTodo.app/ja.lproj/InfoPlist.strings                CFBundleDisplayName 等
IntentTodo.app/UI_UI.bundle/ja.lproj/…                   .copy(_:) 経由の UI コピー
IntentTodo.app/PlugIns/*.appex/ja.lproj/…                Extension 自身の Intent コピー
IntentTodo.app/PlugIns/*.appex/WidgetUI_WidgetUI.bundle/ja.lproj/…
IntentTodo.app/Watch/IntentTodoWatchApp.app/ja.lproj/…
```

つまり **`.copy(_:)` が要るのは View を持つ 4 パッケージだけ**（`UI` / `WatchUI` / `WidgetUI` /
`LiveActivity`）。Intent 側は素の `LocalizedStringResource` のままでよい。

### Extension ターゲットの catalog は 1 本を共有していることがある

Widget Extension は自前の catalog を持たず、`IntentTodoWatchApp/Localizable.xcstrings` を
`membershipExceptions` 経由で共有している（Xcode の Localization Planner がこの形にした）。
**ファイルの置き場とターゲットの対応が 1:1 ではない**ので、widget の文言を探すときは
`IntentTodoWidget/` ではなくそちらを見る。

### `AppShortcuts.xcstrings` は String Set。訳ではなく「言い方」を並べる

1 キー = 1 アクションで、値は複数の発話バリエーション。1:1 の訳ではなく**その言語で実際に
言う言い方**を入れる。語順も変わる:

```
Add a todo in ${applicationName}     →  ${applicationName}でやることを追加
How many todos do I have in ${...}   →  ${applicationName}のやることは何件
```

**すべての値に `${applicationName}` が必要**（Apple の要件。欠けたフレーズは弾かれる）。
`${todo}` / `${filter}` のパラメータプレースホルダもそのまま残す。

#### バリエーションは語彙を変える。助詞や語尾だけ違うものを並べても増えない

en の `Snooze` / `Delay` / `Star` / `Favorite` のように、**元は別語彙で経路を増やしている**。
これを機械的に訳すと日本語では同じ語彙に寄ってしまい、バリエーションとして機能しない。

```
❌ 「〜をスヌーズ」「〜をスヌーズする」        する の有無しか違わない
❌ 「〜を削除」「〜から削除」                 助詞しか違わない
❌ 「〜をお気に入りに追加」「〜をお気に入りにする」

✅ 「〜をスヌーズ」「〜を後回しにする」「〜を先送り」
✅ 「〜を削除」「〜を消す」
✅ 「〜をお気に入りに追加」「〜にスターを付ける」
```

判定するときは**パラメータ構成が同じものだけを比べる**。`${filter}` 入りと無しで
どちらも「やることを表示」なのは意図的（パラメータ無しのフレーズを 1 つ残して Siri が
聞き返せるようにする）。

### プロジェクトファイルに触る操作は Localization Planner に任せる

`knownRegions` への言語追加とアプリ / Extension ターゲットへの catalog 追加は
プロジェクトファイル（`project.xcproj`）の変更を伴う。**Xcode を開いたままプロジェクトファイルを書き換えるとクラッシュしうる**
ので、`xcode-integration:translation-coordinator` スキル経由の `LocalizationPlanner` に
やらせる（`git checkout` で戻すのも直接編集に当たる）。

### UI テストはテスト対象アプリの言語を en に固定する

UI テストには accessibility label で要素を引いている箇所が 7 つある（`Delete todo` /
`Mark as complete` / `Add to favorites` など、identifier を持たない汎用コンポーネント）。
**ホストの macOS が ja だとシミュレータのアプリも ja で起動する**ので、ja を足した瞬間に
これらが全部外れる。`setUpWithError()` で言語を固定して防ぐ。

```swift
app.launchArguments = [
    "--uitesting",
    "-AppleLanguages", "(en)",
    "-AppleLocale", "en_US"
]
```

この壊れ方は**半分が無言**だった。条件付き assert で書かれていた 2 件は失敗せず、
中身を一度も実行しないまま緑になった（[TESTING.md](../TESTING.md#緑になる嘘テストを書かない) の
「条件付き assert を書かない」が効いてくるのはこういうとき）。ja UI そのものを検証したくなったら、言語を固定した別の
テストクラスを足す形にする。

### 検査は機械でやる

翻訳の壊れ方（プレースホルダの脱落、`%@` の消失、`&amp;` の混入、全角英数字、半角カナ）は
ビルドでは出ない。catalog を直接読んで en と ja のプレースホルダ集合を突き合わせる検査を
かけてから export する。

```sh
xcodebuild -exportLocalizations -project IntentTodo.xcodeproj -scheme IntentTodo \
  -localizationPath /tmp/loc -exportLanguage ja -destination 'generic/platform=iOS'
```

`ja.xliff` の unit 数は catalog のキー数と一致しない。String Set は 1 unit（値は `<mrk>` の
子要素）、device variation は 2 unit に数えられる。**件数だけを見て「未翻訳が残っている」と
判断しない**。

経緯: [docs/devlog/2026-08-28-ja-localization.md](../devlog/2026-08-28-ja-localization.md)

### `AppEnum` の表示名は UI からも引ける（文言を 2 箇所に持たない）

`AppEnum` の祖先 `CaseDisplayRepresentable` が `localizedStringResource` を default 実装で
生やしているので、`Text(option.localizedStringResource)` で `caseDisplayRepresentations` の
文言がそのまま出る。**同じ文言を UI パッケージの catalog にもう 1 組持つ必要はない**
（持つと Siri とアプリ UI で言い回しが分かれる形で腐る）。

解決先は `TodoAppIntents` ではなく**アプリターゲットの main bundle**（パッケージは catalog を
持たない）。つまり Intent コピーとして手動キーで入れているものが使われる。

`CaseIterable` も `AppEnum` が transitively 要求しているので、`allCases` を使うだけなら
明示適合を足す必要はない。

### catalog にキーを足すときは既存の並び順に合わせる（ファイル全体が差分になる）

Xcode が書くキー順は **codepoint 順ではない**。`String.localizedStandardCompare(_:)` の順序
（大文字小文字を無視し、同一視されたら小文字が先）で、`$` と `“` の並びも codepoint とは逆になる。

```text
Xcode:  ["Delete", "Delete “%@”?", "Delete ${entities}", …]
sorted: ["Delete", "Delete ${entities}", "Delete “%@”?", …]
```

Python から ICU 照合は再現できないので、並べ替えが必要ならキー列だけを Swift に渡す。

ただし**このリポジトリの catalog は 2 系統ある**。Xcode が書いたパッケージ側（`UI` など）は
上記の照合順、スクリプトで手動キーを入れたアプリターゲット側（`IntentTodo` /
`IntentTodoWatchApp` / `IntentTodoLiveActivity`）は codepoint 順。**ファイルごとに既存の並びへ
合わせる**のが正で、判定は「diff に削除行が出ないこと」（`git diff --numstat` の 2 列目が 0）。

書式は `json.dumps(..., indent=2, separators=(",", " : "))` + 末尾改行なし（Xcode の出力と
バイト一致することを往復で確認済み）。

経緯: [docs/devlog/2026-08-29-attribute-write-paths.md](../devlog/2026-08-29-attribute-write-paths.md)

---

## 完了済みは既定で隠し、チェック直後だけ猶予で残す

一覧の既定フィルタは `TodoListViewModel.defaultFilter`（`.incomplete`）。完了済みを `.all` で
出しっぱなしにすると、もう手を出す用事の無い行が積もって一覧が履歴になる。

ただし**チェックした行をその場で消してはいけない**。チェックの手応えはチェックボックスが
埋まって取り消し線が入ることだけなので、同じフレームで行が居なくなると「何が起きたか」が
残らない。`TodoListViewModel.completionGracePeriod`（3 秒）だけ残す。

- 判定に使うのは `TodoItem.completionDate`。`.reminders.reminder` スキーマ用に既に保存していて、
  完了を書く全経路が `TodoService` の中で更新している
- **完了済みなのに `completionDate` が無いものは「ずっと前に完了した」扱い**（スナップショット
  復元で戻ってきた行など）。逆にすると復元のたびに古い行が湧く
- **猶予切れはストアの変化ではない**ので、放っておくと次の編集まで行が残る。最も早い期限に
  `.task(id:)` で起床して `graceNow`（`@State`）を打ち直し、それが再評価を起こす。待っている
  行が無ければ id は `nil` で何もスケジュールしない。`graceNow` が古い方向にズレても行が
  1 フレーム長く残るだけで、過ぎた期限はその場で補正される

既定を `.incomplete` にすると 2 箇所が連動する:

- `isNarrowed` は `.all` ではなく `defaultFilter` と比べる。でないと起動するたびオプション
  ボタンが `ellipsis.circle.fill`（絞り込み中）の見た目になる
- 空の一覧は**フィルタより先に「ストアが空か」で分岐**する。でないと新規インストールが
  「All Done!」で迎える

## 絞り込み中のドラッグは全体の順序に差し込む

`TodoService.reorderTodos(orderedIDs:)` は**渡された配列を 0 から振り直す**。ドラッグは
見えている行しか報告しないので、その結果をそのまま渡すとフィルタが隠していた todo の
`sortIndex` と衝突する（「Work だけ表示して並び替え → 絞り込みを外すと順序が混ざる」が
単一端末で再現する）。

`TodoListViewModel.manualOrder(applying:to:)` で、**隠れていた行は今のスロットに固定したまま**
見えていたスロットだけをドラッグ結果で埋め直してから渡す。

## 行のドラッグは entity をそのまま運び、移す先は id で決める

一覧の行は、手動ソート以外のときに `.draggable(containerItemID:)` +
`.dragContainer(for: TodoAppEntity.self, itemID:)` でドラッグできる。運ぶ中身は `TodoAppEntity` の `Transferable` がそのまま使われるので、他のアプリには
タイトルの文字（受け取れる相手には担当者 / 場所）が渡る。

- **`.dragConfiguration` を省くと iOS では他のアプリに落とせない**。Apple の `OperationsOutsideApp` は
  既定を「iOS ではアプリの外へのドラッグを許可しない」としている。アプリ内は既定でコピーだけが許される
- **手動ソート中は `.draggable` も `.dragContainer` も付けず、ドラッグは並べ替えだけにする**。Apple の記事は
  `.reorderContainer` の外側に `.dragContainer` を置く形を示しているが、27.3 の `List` では
  `ReorderDifference` を当てても順番が動かす前と同じになり、画面だけ動いて保存されない。代わりに、手動ソート中は
  リストや他のアプリへドラッグできない（`ListDragBehavior`）
- **アプリ内の移動は id で決める**。`TodoAppEntity` の `Transferable` は書き出し専用で、ドロップ先が
  entity として受け取る形は無い。`DropSession.localSession?.draggedItemIDs(for:)` から id を取れば、
  独自の UTType を宣言せずに済む。他のアプリから来た文字は id を持たないので `.forbidden` で断る
- **id は重なっている間に `onDropSessionUpdated` で控え、ドロップの処理では控えた id を使う**。
  `draggedItemIDs(for:)` が返すのは「いまドラッグ中のもの」で、ドロップの処理が走る時点でも取れるとは書かれていない
- **ドロップは `.copy` で受ける**。UIKit は、ドラッグ元が許していない `.move` を `.cancel` として扱い、
  ドロップの処理を呼ばない（Apple の `UIDropOperation.move`）。リストへ入れるだけなら元の側で消すものも無い
- **`.draggable(_:)` が id を運ぶのは 27.3 から**（`Identifiable` 版）。deployment target 27.0 では
  `containerItemID:` + `dragContainer` の組を使う
- **移す先はリストの行**（「すべて」以外。iOS は `TodoListsBrowseView`、Mac は `TodoListsSidebar`）。iOS では一覧とリストが同時に出ていないことがあるので、
  フォルダボタンに `.springLoadingBehavior(.enabled)` を付け、ドラッグしたまま重ねると開くようにする。
  行のほうは `.disabled`（重ねただけでリストが選ばれないように）
- ドロップは `Button(intent:)` に載らないので、並べ替えと同じく `TodoService.move(todoIDs:toListID:)` を
  直接呼び、Siri の同じ操作に当たる `UpdateTodoIntent(todo:list:)` を donate する

経緯: [docs/devlog/2026-12-27-drag-todos.md](../devlog/2026-12-27-drag-todos.md)

## 行の長押しは 1 つの意味しか持てない

行のコンテキストメニューは macOS では常に出す（右クリックなので競合しない）。**iOS では
手動ソート中だけ出さない** — その状態の長押しは `.reorderable()` のドラッグであり、同じ
ジェスチャに 2 つの意味を持たせられない（手動ソート以外の `.draggable` は、止めればメニュー、動かせば
ドラッグとシステムが見分けるので両立する）。`contextMenu` は中身が空でも空のメニューを開くので、
出し分けは modifier を当てるかどうかで決める（`RowMenu`）。

## 一覧行のタイトルは 3 行で止める

タイトルは貼り付けられた文字列そのものなので、`lineLimit` を付けないと長文 1 件で行が
数画面ぶんに伸び、後続の行が届かなくなる。全文は行がタップして開く詳細画面にある。
watch（2）/ ウィジェット（1）/ ライブアクティビティ（2）にも同じ理由で入っている。

---

## WWDC 2026 / SDK 27 の SwiftUI 新 API

> **現在の deployment target は全ターゲット 27.0**（`.reminders` 系 assistant schema が 27+ 限定のため）。
> 下記のコードに残っている `#available(iOS 27, …)` ガードは 26 世代ベースラインだった時期のもので、
> 今は常に真になる。**新しく書くときは付けない**（26 へ戻す判断をしたときに必要になる形として残してある）。

### ドラッグ並べ替え（`reorderable()` / `reorderContainer(for:itemID:)`）

`List`（や任意コンテナ）の `ForEach` に `.reorderable()`、コンテナに
`.reorderContainer(for:itemID:)` を付けるとドラッグ並べ替えになる（iOS/macOS/visionOS/
watchOS 27+、tvOS 不可）。本アプリは **手動ソート時のみ**有効化する。

- **Mac だけは `ForEach` の `.onMove(perform:)` を使う**。`.reorderable()` を付けた `List` の行は、27.3 の Mac では
  押しても選択されず、詳細が開かない（同じ行でも `.reorderable()` の無い並び順では選べる）。`.onMove` は `List` の
  並べ替えの元からある API で、`.reorderContainer` も要らない。経緯:
  [docs/devlog/2026-12-29-spotlight-open-and-manual-selection.md](../devlog/2026-12-29-spotlight-open-and-manual-selection.md)

- **永続化**: `TodoItem.sortIndex: Int = 0`（デフォルト値付き＝CloudKit 安全 + SwiftData
  軽量マイグレーション、`VersionedSchema` 不要）を追加。`TodoAppEntity.sortIndex` に写像し、
  `TodoSortOrder.manual`（新規 case）が `sortIndex` 昇順で並べる（同値は createdAt 新しい順で tie-break）。
- **アクションは Intent**: 並べ替えは `ReorderTodosIntent`（`.background` / `isDiscoverable=false`）
  として定義し、ロジックは `TodoService.reorderTodos(orderedIDs:)` に集約。ただし**ドラッグ確定は
  `Button(intent:)` に載せられない**ため、View 側は同じ `TodoService` を直接呼ぶ（`modelContext.container`
  から生成 → `@Query` と同一 context に書く）。Intent と UI がロジックを共有するので二重実装にならない。
- **`ReorderDifference` の適用**: 単一コレクションは
  `ReorderDifference<String, ReorderableSingleCollectionIdentifier>` を受け、`sources` を抜いて
  `destination.position`（`.before(id)` / `.end`）へ差し込む拡張（`@available(iOS 27,…)` で
  ガード）で新 id 順を算出 → 上記 Intent 経路へ。
- **渡すのは全体の順序**: ドラッグは見えている行しか報告しないので、`manualOrder(applying:to:)`
  で全体の順序に差し込んでから `TodoService` へ渡す（→ 絞り込み中のドラッグは全体の順序に差し込む）
- **条件分岐の当て方**: `.reorderable()` は `ForEach` の型を変えるので、`List` builder の中で `ForEach` ごと分ける。
  `.reorderContainer` は `ViewModifier`（`ListDragBehavior`）に切り出し、`body` を読みやすく保つ。

### ツールバー最小化（`toolbarMinimizeBehavior(_:for:)`）

スクロールでナビゲーションバーを最小化。`.onScrollDown` は **iOS 限定**なので `#if os(iOS)` +
`if #available(iOS 27, *)` の二重ガードを `ViewModifier` に閉じ込めて適用。macOS/visionOS は
`.automatic` しか無いため、本アプリでは iOS のみ採用。

### 該当なしだった新 API（調査記録）

- **`AsyncImage(request:)` / `asyncImageURLSession`**: プロジェクトに `AsyncImage` 使用箇所ゼロ
  （リモート画像を扱わない）→ 採用対象なし。
- **`confirmationDialog`/`alert` の `item:` オーバーロード**: 調査時点では使用箇所ゼロだったが、
  **2026-08-12 に削除確認が SwiftUI 側へ移った**ため現状は当て先がある（下記「削除確認の現状」）。
  ただし現在の 2 箇所はいずれも「詳細画面が対象 entity を 1 つだけ持つ」形で `isPresented:` +
  `@State var isConfirmingDelete` で足りている。`item:` が効くのは「リストのどの行か」を
  ダイアログ側に運ぶ必要があるケースなので、スワイプ削除に確認を足す等の変更が入ったら再検討する。
- **`swipeActionsContainer()`**: メインリストは既に `List` で `.swipeActions` が動作済み。新 API は
  `List` 以外（`LazyVStack` 等）向けなので不要。
- **`dismissalConfirmationDialog(_:shouldPresent:)`**: 「編集途中のシートを閉じる前に確認」に
  まさに当たる API だが、**iOS のシートでは発火しない**（`shouldPresent: true` 固定 / シート content
  の根に配置 / キャンセルの `dismiss()` まで潰して測った）。ビルドは通るので、入れたつもりで
  何も起きない形になる。採用せず、下記の 2 段構えにしている。
  経緯: [docs/devlog/2026-08-31-add-edit-form-parity.md](../devlog/2026-08-31-add-edit-form-parity.md)

### 編集途中のシートを閉じる前に確認する

SwiftUI に「dismiss しようとした」を観測する公開 API は無い（`dismissalConfirmationDialog` は
上記のとおり iOS では空振り）。そのため `View.confirmDiscardingForm(hasChanges:isConfirming:onDiscard:)`
で 2 段構えにしている:

- `interactiveDismissDisabled(hasChanges)` — 変更があるときだけスワイプ下げ / 外側タップを塞ぐ
  （detent 間のリサイズは残る）。スワイプそのものに確認は出せないので、塞ぐのが限界
- 「キャンセル」は dirty なら `confirmationDialog`、clean ならそのまま閉じる
- dirty 判定は `TodoFormDraft: Equatable` を「開いた時点の値」と比較する。両方を**同じ値から**
  `init` で初期化すること（`TodoFormDraft()` は `dueDate` に現在時刻を入れるので、別々に作ると
  常に dirty になる）
- **保存経路は塞がらない**: Intent は `NavigationModel` のフラグを倒して閉じており、これは
  presenter 側の状態なので `interactiveDismissDisabled` の対象外

### 追加シートの「続けて追加」は閉じるか空にするかを NavigationModel で分ける

`AddTodoIntent.perform()` は成功時に `NavigationModel.didAddTodo()` を呼ぶだけで、**閉じるか・
空にして開いたままにするかは `NavigationModel.keepsAddingTodos`（シートのトグル、UserDefaults に保持）
で決まる**。「Intent 成功 = シートが次の状態へ進む」の 1 対 1 は崩さない。

- 開いたままにするときは `addTodoResetCount` を進め、`AddTodoView` が `.onChange` でフォームを
  作り直してタイトル欄にフォーカスを戻す（Intent からシートの `@State` には触れないので、カウンタで渡す）。
  リスト / セクションは次の 1 件に引き継ぐ
- **確定は `Button(intent:)` 1 本のまま**。ボタンを「追加」「追加して次へ」の 2 本に分けると、
  どちらが押されたかを `perform()` に渡すには公開 Intent に UI 専用のパラメータを足すことになる。
  トグルなら状態が先に `NavigationModel` に載っている
- シートが開いていなければ何もしない（Siri / Shortcuts / ウィジェット経由の追加）
- **タイトル欄の初期フォーカスは入れていない**。入れると開いた瞬間にキーボードが出て、システムが
  シートを `.large` まで広げるので、「半分の高さで開く」が無くなる（フォーカスしたときに広がるのは
  システムの挙動。キーボードがフォームを隠すことはない）。フォーカスを戻すのは続けて追加するときだけ

**⏸ 既存の todo どうしの間に挿入する導線は作らない**。位置に意味があるのは手動ソートのときだけで、
その場合は追加してからドラッグすれば足りる。挿入位置を `AddTodoIntent` に持たせると、
Siri / Shortcuts からは意味の無い公開パラメータが 1 つ増える。
経緯: [docs/devlog/2026-09-26-issues-142-onward.md](../devlog/2026-09-26-issues-142-onward.md)

### 落とし穴

- **`@State` のマクロ化（SDK 27）**: 今回の変更では未遭遇だが、`@State` 絡みで
  "used before being initialized" 等が出たら **init 代入順の入れ替えは誤り**。`swiftui-whats-new-27`
  skill の `state-macro.md` を参照。
- **`TodoSortOrder` に case 追加 → allCases 前提のテストが赤**: `TodoSortOrderTests.allCases()` の
  期待値（6→7）と displayName テストを更新。enum の網羅 switch（ViewModel の `sortTodos`）も要追随。
