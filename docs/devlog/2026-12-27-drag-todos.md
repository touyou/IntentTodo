# 2026-12-27 todo をドラッグで別のリストや他のアプリへ渡せるようにする（#247）

現在の結論は [docs/insights/04-ui-integration.md](../insights/04-ui-integration.md#行のドラッグは-entity-をそのまま運び移す先は-id-で決める) にある。

- きっかけ: `TodoAppEntity` は `Transferable` なのに、行がドラッグできなかった
- 調べたもの: Apple の SwiftUI「Drag and drop」の各ページと「Reordering items in lists, stacks, grids, and
  custom layouts」。並べ替えと外へのドラッグは `.reorderContainer` + `.dragContainer` で両立する、と書かれている
- 対象: `IntentTodoApp` は iOS / macOS / visionOS とも `TodoListView` を出しているので、直したのはこの 1 つ。
  `VisionOSTodoListView` はどこからも使われておらず、触っていない
- ドロップ先に `TodoAppEntity` を直接受け取らせる案は採らなかった。`Transferable` に読み込み側と独自の UTType を
  足すことになり、`transferRepresentation` は const 抽出の対象でもある。アプリ内なら `draggedItemIDs(for:)` で足りる
- ドラッグ中だけリストの一覧を画面の下に出す案も採らなかった。フォルダボタンの spring loading なら
  Apple のドキュメントの例と同じ形で、画面を増やさない
- この環境には Xcode が無く、ビルドと操作は確かめずに PR にした

## 1 回目の Mac 確認（63b33a2）: 行に色は付くのに、落としても移らない

- ビルド（iOS / visionOS、macOS は署名なし）とテストは通り、iPad でフォルダボタンからリスト画面も開いた。
  落とす先の行に色も付いたので、重なっている間は id が取れていた
- ドロップの処理の中で `session` から id を読み直していた。そのときにはドラッグが終わっていて空になる、というのが
  **推定**の原因（ログは取れていない）。重なっている間に控えた id を使う形に変えた
- 併せて、`.move` が提案に無いときは `.copy` で受けるようにした（Apple の `dropConfiguration(_:)` の例と同じ形）。
  次も移らなければ、`ListDrop` カテゴリのログで「処理が呼ばれたか・id があったか・何で終わったか」を見分ける
