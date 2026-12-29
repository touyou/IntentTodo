# 2026-12-29 Spotlight から詳細が開かない件と、Mac の手動ソートで行を選べない件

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
- 質問が英語だった件: `Snooze “%@” for how long?` の訳はアプリの catalog にある。Siri の言語が英語のときに App Shortcut が
  英語で処理されることは [2026-09-26](2026-09-26-issues-142-onward.md) に実機のログで見ているので、シミュレータの Siri の言語が
  英語だった、というのが**推定**。コードは変えていない

## Mac: 手動ソートのあいだ、行を押しても選べない

- 手動ソートとそれ以外で、行に付くものの違いはドラッグだけ。手動は `.reorderable()` + `.reorderContainer`、それ以外は
  `.draggable(containerItemID:)` + `.dragContainer`。それ以外では選べるので、手動の組のほうだと絞れる。
  2 つのどちらが効いているか、SwiftUI の中で何が起きているかは分かっていない
- `.reorderable()` を付けたのは 2026-08 で、#262 の前から同じ形。#262 が変えたのは手動ではないほうだった
- Mac だけ `.onMove(perform:)` にした。`List` の並べ替えの元からある API で、非推奨にもなっていない。
  iPhone・iPad・Vision Pro の並べ替えは #262 で確かめた形のまま変えていない
- 手動ソート中にリストや他のアプリへドラッグできないのは、#262 で決めたまま
