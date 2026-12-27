# 2026-12-27 スキルを別のアプリで使えるようにする

`skills/` を IntentTodo 以外のアプリで使う前に、Apple の最新資料との突き合わせと、別アプリを想定した試用をした。
ビルドはしていない（Linux で作業したので Xcode が無い）。

## 見つけたこと

- **訳漏れチェックが Intento 専用だった。** ターゲットの一覧がスクリプトに書かれていて、探すアプリ名も
  `IntentTodo.app`（実際の製品名は `Intento.app`）だったので、このリポジトリの既定の実行も失敗していた。
  対象は `scripts/intent-copy-targets.json` に出した
- **購入をツールにしてよいと読めた。** Apple の `ToolIntent` のページは、注文と支払いを「人が自分で始めるべき操作」
  としてツールに向かない例に挙げている。削除と送信は Apple のスキーマにもあるので、確認つきで残した
- **`GenerableEntity` を「検索条件には使わない」と書いていた。** Apple の例はフライトの検索条件そのもの
- **版が 0.6.0 のまま 11 コミット進んでいた。** Claude Code は `version` が変わるまで入れ済みの版に固定するので、
  8 月末以降の中身は届いていなかった


## 基準を「今の最新版」と「Apple の公式の使い方」にした

最初の直しでは、2026-09-15 の件（`AppIntentsPackage` を宣言したビルドが、配布版で App Intents を読まれなくなった）を
スキルの警告として大きく書いた。起きたのは Xcode 27.0 のときで、27.2 以降では確かめていない。
古い版の不具合を理由に公式の API を避けさせるのは、「Apple の公式に乗って Siri などの恩恵を最大限に受ける」という
中心設計の狙いと逆になるので、方針を変えた。

- スキルの基準は Xcode 27.3 と、その Apple の資料だけ。古い版やベータでだけ見た不具合と、27.3 で確かめていない注意は外す。
  記録はこの devlog の各日付に残っている
- `AppIntentsPackage` は公式の説明どおり、framework で Intent を共有するときの使い方として書いた。
  監査スクリプトは、動的ライブラリの宣言漏れだけを知らせる
- Apple の資料と食い違っていた書き方を直した: `AppShortcutsProvider` はパッケージにも置ける、アプリの画面での操作は
  donate する、`SnippetIntent` は普通の Intent としても使える、コードからは `intent(donate:)` で実行できる、
  `Button(role:intent:)` は watchOS にもある、`AudioContext` にはワークアウトもある
- 「やってはいけない」の一覧を「やりたいこと → 使う API」の表に変えた

このリポジトリの `AGENTS.md` のルールは変えていない（Intento 自身の運用なので、27.3 で測り直してから決める）。

## 試し方

スキルだけを読めるエージェントに、作った依頼を渡した（通販の Siri 対応 / TestFlight でだけ消える習慣アプリ /
旅行アプリのカードと認証）。結論はどれも資料どおりに出た。足りなかったのは完成形のコードと、文書どうしの食い違い
（未登録の `@Dependency` が「落ちる」か「黙って失敗する」か、など）で、同じ PR で直した。

基準を変えたあと、「2 つのアプリと拡張で Intent を framework から共有する」依頼を足した 4 つで試し直した。
4 つとも `AppIntentsPackage` + `includedPackages`、パッケージに置く `AppShortcutsProvider`、`PlaceDescriptor`、donate など
Apple の使い方で答えた。直したのは次のとおり。

- `snippetIntent:` を返す Intent の型が `ShowsSnippetView` になっていた。正しくは `ShowsSnippetIntent`（Apple の資料と
  このリポジトリの実装で確認）
- 監査が、1 つのプロジェクトにアプリが 2 つある構成をエラーにしていた。`App` の数だけ provider を認める
- 「ウィジェットから届くなら App Shortcut の枠を使わない」が、Siri で言えるフレーズまで削らせる書き方だった
- 購入の Intent は tool にしないだけで、確認を挟む App Shortcut としては残せると書いた
- Spotlight の索引・場所のパラメータ・provider への通知の見本を足した

訳漏れチェックに「`needs_review` も未訳」と判定させたら、このリポジトリの日本語がほぼ全部引っかかった。
`needs_review` の訳はそのまま出荷されるので、未訳に数えるのは空と `new` だけにした。

## AGENTS.md のルールも同じ基準にした

上で「変えていない」と書いた `AGENTS.md` のルールを、そのあとスキルと同じ基準（Xcode 27.3 と Apple の今の資料）で直した。
コードは変えていない。

- 5（`AppShortcutsProvider` の置き場）: 「アプリターゲット直下だけ」をやめ、アプリに 1 つ・10 個までとした。Apple は
  パッケージに置く形も案内している。8 月にパッケージへ置いたときは `autoShortcuts` が 0 件だった（2026-08-11 の記録）。27.3 では測り直して
  いないので、移すときに件数を見る
- 8（system value 型）: 「置かない」を「使う」に反転した。避けていた理由の FB24548956 は 27.2 で直っている
- 13（`AppIntentsPackage`）: 「宣言しない」を、framework で共有するときの公式の形の説明に変えた
- 3・6・9・14 は、結論はそのままで、古い不具合の説明を理由と使う場面に言い換えた

見直しの途中で、#261 のスキルに自分たちの実測と食い違う書き方が見つかった。`Button(intent:)` のタップはシステムが
記録するので（insights 03）、donate のために `Button { Task { try await intent(donate: true) } }` へ書き換える必要は無い。
スキルを直して 0.7.1 にした。

## 場所を `PlaceDescriptor` でも受けるようにした

ルール 8 に合わせて、`AddTodoIntent` / `UpdateTodoIntent` に `place: PlaceDescriptor?` を足した。文字の `location` /
`locationName` を置き換えずに並べたのは、公開済みのパラメータの型を変えると保存済みショートカットの結び付きが
外れるため。更新では、これまで `locationTrigger` の座標を捨てて名前だけ保存していたので、座標も書くようにした。
