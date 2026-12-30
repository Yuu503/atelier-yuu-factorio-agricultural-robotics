# Agricultural Robotics

> 作成日: 2026-12-30 JST
> 更新日: 2026-12-31 JST
> 作成者: Claude Code

![Plant, grow and harvest with farm stations](docs/images/hero.png)

**Construction robots plant your farms and harvest them.** A Factorio 2.1 (Space Age) mod.
**建設ロボットが畑を植えて、刈り取ります。** Factorio 2.1 (Space Age) の MOD です。

[日本語の詳しい文書](docs/ja-jp/README.md) ・ [English docs](docs/en-us/README.md)

## Plant, grow, harvest / 植えて、育てて、刈る

![One small station planting, harvesting and replanting](docs/images/farm-loop.webp)

Place a station, give it power and construction robots, and put seeds in a chest of the same logistic network. Robots plant every free plot, harvest what has grown and plant again. Harvests go to storage chests. (Growth is sped up in this animation.)

ステーションに電気と建設ロボットを入れ、同じ物流ネットワークの箱に種を入れるだけです。空いた区画に植え、育ったら刈り、また植えます。収穫物は保管チェストに入ります。(この動画は育ちを早回ししています。)

## Three sizes / 3 つの大きさ

![Small, medium and large farm stations and their areas](docs/images/stations.png)

| Station / ステーション | Size / 大きさ | Farm area / 畑 | Robots / ロボット | Charging / 充電 |
| --- | --- | --- | --- | --- |
| Small / 小型 | 2x2 | 24x24 | 100 | 200 kW |
| Medium / 中型 | 4x4 | 40x40 | 300 | 400 kW |
| Large / 大型 | 6x6 | 64x64 | 500 | 600 kW |

## What you can control / できること

- **Pick the seeds** to plant in the station window, or by circuit signals. / 植える種を画面で選ぶか、回路の信号で指定できます。
- **Stop planting** and keep harvesting, for example before building on a field. / 植え付けだけ止めて、収穫は続けられます。
- **Blueprints, copy-paste and undo** keep the station settings. / 設定は設計図、貼り付け、Undo で引き継がれます。
- **Modded crops** with a `plant_result` seed appear without any registration. / 作物を足す MOD の種も、登録なしで使えます。

## Getting started / 始め方

1. Research **Agricultural robotics** (after construction robotics and agricultural science). / 「農業ロボット工学」を研究します (建設ロボットと農業サイエンスパックが前提)。
2. Place a station, power it, insert construction robots. / ステーションを置き、電気と建設ロボットを入れます。
3. Add a chest with seeds (provider, storage or buffer) and a storage chest for the harvest. / 種を入れる箱 (供給、保管、バッファー) と、収穫を受ける保管チェストを置きます。

More robots plant faster. Plants grow only where they can grow in the base game.
ロボットが多いほど早く植え終わります。植物が育つ地面と惑星の条件は、本体と同じです。

## Side effect / 副作用

![Personal roboport robots planting and harvesting on a station farm](docs/images/personal-robots.webp)

Your personal roboport robots also work on the farm: they harvest, and may plant if you carry seeds. The Factorio mod API has no way to limit these orders to the station's robots, so this cannot be fixed. Turn off your personal roboport near farms if it gets in the way.

手持ちのロボステの建設ロボットも、畑の作業をします (収穫のほか、種を持っていれば植え付けも)。Factorio の MOD の API には、指示をステーションの建設ロボットに限定する手段が無いため、解決できません。邪魔な時は、畑の近くで手持ちのロボステを切ってください。

## Performance / 重さ

Adding 32 large stations cost under 1 ms per tick on average in peaceful mode, and about 1.5–2 ms for 100 (i7-8700K, headless benchmark, without rendering; occasional spikes at 100). See [performance data](docs/en-us/performance.md).
大型 32 台の追加は平均 1 ms 未満 (平和モード)、100 台で約 1.5〜2 ms です (i7-8700K、画面なしの計測。100 台では時々引っかかります)。詳しくは[計測データ](docs/ja-jp/performance.md)。

## Compatibility / 他の MOD

Works with Space Age. Farm stations cannot be placed on Maraxsis surfaces. See [compatibility notes](docs/ja-jp/compatibility.md).
Maraxsis の惑星には置けません。そのほかの注意は[併用と注意](docs/ja-jp/compatibility.md)。

## Repository / リポジトリ

| Folder / フォルダ | Contents / 中身 |
| --- | --- |
| `mod/` | The mod itself / 配布する MOD |
| `tests/` | Headless tests / 画面なしの試験 |
| `tools/` | Packaging and capture scenes / 配布 zip の道具と撮影の場面 |

Images are captured in game with [Factorio Studio](https://github.com/Yuu503/atelier-yuu-factorio-devtools). Labels and area outlines are added by the capture scenes.
画像は [Factorio Studio](https://github.com/Yuu503/atelier-yuu-factorio-devtools) でゲーム内を撮影しました。見出しと範囲の枠は、撮影の場面で描き足しています。

## License / ライセンス

MIT
