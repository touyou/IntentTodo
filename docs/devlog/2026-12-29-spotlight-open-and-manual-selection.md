# 2026-12-29 Spotlight から詳細が開かない件と、手動ソートで行を選べない件

どちらも 1.3.3（c68f87d）を Mac とシミュレータ（27.3）で確かめたときに見つかった。コードをたどると、どちらも
1.0 より前（2026-08）からの形で、1.3.x で入ったものではない。この環境には Xcode が無く、直しはコードと Apple の資料から決めた。
実際の動きの確認は [#30](https://github.com/touyou/IntentTodo/issues/30) に残す。

## Spotlight: todo を選ぶと、詳細ではなくスヌーズが始まる

- 見え方: iPhone の Spotlight で todo の題名を探すと、Intento の欄にはスヌーズとお気に入りの項目しか出ない
- 出ていたのは索引（`IndexedEntity`）の結果ではなく、`"Snooze \(\.$todo) in …"` のようなパラメータ入りの App Shortcut。
  候補の todo ごとに 1 つずつ作られ、todo の名前で出る。登録している 8 件のうち todo を取るのは完了・お気に入り・
  削除・スヌーズの 4 件で、開くもの（`OpenTodoIntent`）は 10 件の枠を空けておくために登録していなかった
- 同じ形の質問が Apple のフォーラムにあり（[832261](https://developer.apple.com/forums/thread/832261)）、
  Apple の担当者は、索引の結果と App Shortcut の結果が別々に出ることを認めたうえで、開くほうが大事なら App Shortcut を、
  操作のほうが大事なら索引をやめるよう勧めている
- 採った形: `OpenTodoIntent` を App Shortcut に足し、todo を取るものの先頭に置いた。Apple の見本（wwdc2025-244 の
  `OpenLandmarkIntent`）と同じ登録のしかたで、並び順が Spotlight の最初の並びになることは HIG にある
- 採らなかった形: ほかの 4 件のフレーズからパラメータを外す。Spotlight は索引の結果だけになるはずだが、
  「Intento の〇〇を完了」のような言い方が Siri で通らなくなる
- 索引の結果が欄に出ない理由は分かっていない。索引に入っていること自体は AppIntentsTesting の
  `testNewTodoIsIndexedInSpotlight` で押さえている
- Mac での確認（d89df22）で、「開く」を選ぶとアプリを終了した状態からも詳細が開いた

## 削除とスヌーズの質問が英語で出る

- 最初はスヌーズの質問だけに気づき、シミュレータの Siri の言語が英語だったためと推定した。**この推定は外れた**。
  Siri を日本語にしても、Spotlight から削除を選んだときの確認が英語（`Delete “…”?`）のままだった
- 次に、`IntentDialog("… \(値) …")` と直接書くと訳が引かれないと推定し、5 か所を `LocalizedStringResource` を渡す形に
  変えた（0c3e479）。**これも外れた**。アプリをホーム画面から開き直しても英語のままで、スヌーズの選択肢（`30 minutes` など、
  もともと `LocalizedStringResource` で訳もある）、結果に出るアクション名、システムの Cancel / Continue まで英語だった。
  5 か所は元に戻した
- システムのボタンまで英語なので、アプリの訳ではなく、Intent を動かしているあいだの言語そのものが英語になっている。別のアプリでも、
  端末をアラビア語にしたシミュレータで、結果の表示がシステムのボタンごと英語のままという報告がある
  （[iPrayer-iOS #32](https://github.com/youssefkairum/iPrayer-iOS/pull/32)）。シミュレータのふるまいと**推定**している。
  そのあとの確認で、端末も Siri も日本語なのに英語のまま、ショートカット App でも同じだった。本人の iPhone では英語の所は
  見当たらなかったので、シミュレータ側の話として終わりにした（質問まで開いたかと、Siri の言語は聞いていない）
- 途中で出た `Todo has no due date` は別の話。`IntentError` は文を `String` で持つので、どの言語でも英語のまま出る。ここでは直していない

## 手動ソートのあいだ、行を押しても選べない

- 手動ソートとそれ以外で、行に付くものの違いはドラッグだけ。手動は `.reorderable()` + `.reorderContainer`、それ以外は
  `.draggable(containerItemID:)` + `.dragContainer`。それ以外では選べるので、手動の組のほうだと絞れる。
  2 つのどちらが効いているか、SwiftUI の中で何が起きているかは分かっていない
- `.reorderable()` を付けたのは 2026-08 で、#262 の前から同じ形。#262 が変えたのは手動ではないほうだった
- 見つかったのが Mac だったので、最初は Mac だけ `.onMove(perform:)` にした（d23a8b8）。Mac での確認で、**iPhone と iPad でも同じく
  詳細が開かない**と分かった。足しておいた UI テスト `testNavigateToTodoDetailInManualOrder` も落ちた
- 全部のプラットフォームを `.onMove` にした。`List` の並べ替えの元からある API で、非推奨にもなっていない。
  分岐と、`ReorderDifference` から順番を組み直すコードが要らなくなった
- Mac での確認で、選択と並べ替えは通ったが、ドラッグのあと行の選択色が消え、続けて ↑ を押すと末尾の行が選ばれた。詳細は残る。
  手動以外の並び順で、リストへドロップしたあとも同じ。`tag` に `TodoAppEntity` ごと入れていて、`==` が `sortIndex` や所属リストまで
  比べるので、選択中の値とどの行も等しくなくなっていた。選択を id で突き合わせる形にした
- 手動ソート中にリストや他のアプリへドラッグできないのは、#262 で決めたまま
