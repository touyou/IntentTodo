# 2026-12-24 macOS の設定をタブの構成にそろえる

- きっかけ: Mac の「このアプリについて」を画面で見比べたところ、Graphica・Patchday は設定ウィンドウの上に
  タブが並ぶのに、Intento だけ iOS と同じ 1 枚の Form を `NavigationStack` に入れていて、情報画面が
  ウィンドウの中で押し込まれ、戻るボタンが出ていた。本人の指示で 2 つに構成を合わせた
- やったこと: `MacSettingsView`（管理 / やることの状況 / このアプリについて / 診断）を足し、iOS / visionOS の
  `SettingsView` とセクションを共有した。リスト・タグの管理、新機能、Query Calls は、Mac ではシートで開く
- 同じ PR で、macOS の `Form` が `Button` と `ShareLink` を枠付きで描くのを、`Link` の行と同じ枠なしにそろえた
