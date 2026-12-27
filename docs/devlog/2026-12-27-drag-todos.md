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
