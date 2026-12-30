# 開発と試験

> 作成日: 2026-12-30 JST
> 更新日: 2026-12-30 JST
> 作成者: Claude Code

PowerShell 7、Python 3、Steam 版の Factorio 2.1 (Space Age) を使います。Factorio は `C:\Program Files (x86)\Steam` の標準の場所にある前提です。違う場合は、各スクリプトの先頭の指定を直してください。試験は画面なしで動き、書き込み先は `tests/` の下の作業フォルダです。Factorio の起動中は中止します。

| 実行するもの | 確かめること |
| --- | --- |
| `tests/Test-Farm.ps1` | 植え付けと収穫の基本 |
| `tests/Test-Regress.ps1` | 過去に見つかった不具合の再発 |
| `tests/Test-Ext.ps1` | 別の MOD から作物や建物を足す |
| `tests/Test-Charge.ps1` | 充電の速さの計測 (合否は出さず、値を目で確かめる) |
| `tests/Test-Life.ps1` | セーブと読み込み、版上げ、MOD の除去、壊された後の再建 |
| `python -I tools/package.py` | 配布 zip を `dist/` に作り、zip だけで動くことを見る |

`Test-Life.ps1` は、手元だけ (127.0.0.1) のサーバーを起動して保存します。版上げの確認には、前の版の MOD のフォルダを `-OldMods` で指定します。指定しなければ省きます。

## 負荷の表示

`tools/profile/stations.lua` は、[devtools](https://github.com/Yuu503/atelier-yuu-factorio-devtools) の `factorio-profiler` に足す定義です。`Profile.ps1 -Addon` で渡します。

## GitHub で配布 zip を作る

`.github/workflows/package.yml` が、ゲームを使わずに `mod/` を固めます。

- `info.json` の版と同じ `v<版>` のタグを push すると、zip を付けたリリースができます。
- Actions の画面から手動で動かすと、zip は実行結果の成果物になります。成果物は包み直されず、`名前_版.zip` がそのまま落ちてくるので、mods フォルダに置けます。

画像の参照の漏れと、ゲームで動くことは確かめません。タグを打つ前に、手元で `python -I tools/package.py` を実行してください。
