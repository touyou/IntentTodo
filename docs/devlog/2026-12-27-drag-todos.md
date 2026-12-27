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

## 2 回目の Mac 確認（be1b4ed）: 落とす処理が呼ばれず、cancel で終わる

- iPad のログは、リストでも「未分類」でも `Drag ended on a list: cancel` の 1 行だけ。1 回目の推定
  （処理の中で id が空になる）は外れで、処理はそもそも呼ばれていなかった
- Apple の資料で cancel になると書かれているのは、`UIDropOperation.move` の「セッションの `allowsMoveOperation` が
  false なら `.cancel` として扱う」。cancel のときは `performDrop` を呼ばない、とも書かれていて、症状と合う。
  1 回目も 2 回目も `.move` を返していた（2 回目は、提案に `.move` があるとき）
- リストへ入れるのに、元の行の側で消すものは無い。`.move` をやめて、ドラッグ元が必ず許す `.copy` で受け、
  ドラッグ元の `allowMove` も外した。`.forbidden` で断る条件も「id が空」から「他のアプリから来た」に変えた
  （落とす瞬間に id が空と見えても断らない）
- `List` の行へのドロップが iOS で届かないという報告は Apple の開発者フォーラムに複数ある（FB24490454 など。
  解決の返答は無い）。こちらが原因の場合に備えて、行に入ったときに id の数・提案された操作・アプリ内の
  ドラッグかを、終わったときに操作と id の数をログに出すようにした

## 3 回目の Mac 確認（dd9f701）: ドロップは移った。手動ソートの並べ替えが効かなくなった

- iPad で、リストにも「未分類」にも移り、件数が変わった。手動ソート中に一覧の外へ出しても移った。
  ログは `copy true, move false` で入り、`Drop on a list` が出て、`copy` で終わった。`List` の行の側の問題ではなかった
- 手動ソートの並べ替えは、main と be1b4ed では効いていて、この版で効かなくなった。2 つの版で一覧の側の違いは
  `.dragConfiguration` から `allowMove: true` を外したことだけだった。並べ替えには move の許可が要る、と判断した
- 手動ソート中だけ `allowMove: true` を戻した。ドロップを受ける側は `.copy` のまま

## 4 回目の Mac 確認（c63eedc）: 並べ替えもドロップも動く。ただし並べ替えた順番が保存されない

- 手動ソートで行を動かすと順番が変わり、どのソートでもドロップが移った。ところが Title A-Z に切り替えて Manual に
  戻すと、並べ替える前の順番に戻った（2 回とも）。main では残る。be1b4ed までの確認ではソートを切り替えていないので、
  いつから起きていたかは分かっていない
- 保存の処理（`persistReorder` → `TodoService.reorderTodos`）は main から変えていない。画面の順番だけが変わるので、
  `.reorderContainer` の処理が呼ばれていないか、動かした行が空で渡っているかのどちらか、というのが**推定**
- main との違いは一覧に足した `.dragContainer` と `.dragConfiguration` の 2 つ。Apple の記事とサンプルが
  `.reorderContainer` と組み合わせているのは id を 1 つ受け取る `.dragContainer` で、配列の形は複数選択用だった。
  1 つの形に変えた
- 保存の失敗を `try?` で捨てていたのをやめ、`ManualOrder` カテゴリのログに、動いた行の数・順番が変わったか・
  保存できたかを出すようにした

## 5 回目の Mac 確認（912b7b5）: `.dragContainer` で包むと、並べ替えの結果が動かす前と同じ順番になる

- ログは並べ替えのたびに `Reordered 1 todo(s), order changed false` と `Order saved`。処理は呼ばれ、動かした行も
  1 件渡っていて、保存も失敗していない。`ReorderDifference` を当てた順番が元と同じだった。4 回目の推定
  （呼ばれていないか、行が空）は外れ
- 手元で外して切り分けた結果、`.dragConfiguration` だけを外しても変わらず、`.dragContainer` も外すと
  `order changed true` になり、ソートを切り替えても、アプリを開き直しても順番が残った
- Apple の記事にある組み合わせ（`.reorderContainer` の外側に `.dragContainer`）は、id の配列を受け取る形でも
  1 つ受け取る形でも、この `List` では並べ替えが保存されなかった。両立する別の書き方は資料に見つからなかった
- 手動ソート中は並べ替えだけ、ほかのソートではリストと他のアプリへのドラッグ、に分けた。3 回目で必要になった
  `allowMove` は、手動ソート中に `.dragConfiguration` を付けなくなったので外した。切り分け用のログも外した

## 6 回目の Mac 確認（729c0ac）: 合格

- 3 OS のビルドが通り、手動ソートで並べ替えた順番は、ソートを切り替えても、アプリを開き直しても残った。
  手動以外のソートでは、リストにも「未分類」にもドロップで移り、ソートを行き来したあとも動いた
- Apple の記事と同じ `itemID:` なしの形（`.reorderContainer(for:)` と `.dragContainer(for:)`）も手元で試したが、
  並べ替えた順番は残らなかった。手動ソート中は並べ替えだけ、の形をそのまま採用した
- 他のアプリへのドロップと Mac での操作は、画面操作の許可が無く試していない（#30）
