# 開発ログ: SwiftData と Concurrency

`docs/insights/02-swiftdata-concurrency.md` の現在のルールが、どういう経緯で今の形になったかを記録する。

## 2026-04-15: CloudKit 制約表を iOS 26 ドキュメントで再検証

Apple 公式 [Syncing model data across a person's devices / Define a CloudKit compatible schema](https://developer.apple.com/documentation/swiftdata/syncing-model-data-across-a-persons-devices#Define-a-CloudKit-compatible-schema) に記載の CloudKit 制約表（`@Attribute(.unique)` が enforce されない、リレーションシップが全て optional 必須）が、2026-04-15 時点の iOS 26 ドキュメントでも変わらず維持されていることを確認した。

`@Attribute(.unique)` については実機でも一意制約が破られるケースを経験しており、公式記述と実際の挙動が一致することを確かめた。`#Unique<T>` マクロの CloudKit 互換性について Apple 公式 API リファレンスに直接の記述は無いが、同じ一意性メカニズムに依拠するため同じ制約が及ぶと判断した。

DeleteRule の `.deny` が CloudKit で未サポートである点も、同じ制約表（同じく 2026-04-15 時点のドキュメント）で確認済み。

## 2026-12-28: 失敗した変更が次の保存に混ざらないようにした

- きっかけ: ドラッグ（#262）のレビューで、`save()` が失敗しても `rollback()` していないと分かった
- 混ざる経路はコードから 2 種類見つかった。保存そのものの失敗（作成・更新・削除の全部）と、保存の前に断られた
  `TodoService.update`。後者は、消えたリストを指定した更新が「リストが見つからない」で失敗しても、先に代入した
  タイトルなどがモデルに残り、`mainContext` の自動保存で書かれうる
- `setCompletion` は今の値と同じなら何もしないので、変更が残ったままだと、やり直しが保存なしで成功になる
- `rollback()` を足すだけでは済まなかった。todo は `attachments` と `subTasks` を連鎖で消すので、削除の失敗を
  戻すと落ちるという Apple 開発者フォーラムの報告（FB22325366、iOS 26.4 で Apple が再現）の形にそのまま当たる。
  27.3 で直ったかを書いた公式の資料は見つからず、回避策として載っている「子から消す」にした
- 別の `ModelContext` で書く案は採らなかった。`@Query` や Intent が返すモデルと別のコンテキストになり、
  保存のたびに読み直しが要る
- SwiftData の保存をテストから確実に失敗させる公式の方法は見つからず、保存の呼び出しをテストで差し替えた
- Mac（Xcode 27.3）で確かめた結果: `rollback()` の 1 行を外すと `FailedSaveTests` は 5 件中 4 件が落ち、戻すと全部通った。
  本物の失敗も、読み取り専用（`allowsSave: false`）で開いたストアに保存して見た。`save()` は throw し
  （`NSCocoaErrorDomain` 513）、`hasChanges` は `true` のままで、`rollback()` で元の値に戻った
- 同じ確認で、削除のあとに ⌘Z を押すと落ちる不具合が見つかった（`undo was called with too many nested undo groups`）。
  この変更の前の版でも落ちるので、ここでは直していない
