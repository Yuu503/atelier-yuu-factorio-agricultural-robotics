# MOD リファレンス (別の MOD から足す)

> 作成日: 2026-12-30 JST
> 更新日: 2026-12-30 JST
> 作成者: Claude Code

MOD の内部名は `agricultural-robotics` です。

## 手順

1. `info.json` の `dependencies` に `agricultural-robotics` を入れる。
2. `data.lua` か `data-updates.lua` で建物や作物を作る。
3. 同じ段階で、登録表 `data.raw["mod-data"]["agricultural-robotics"].data` に名前を載せる。

## 登録表

| キー | 載せる名前 | 値 | 効果 |
| --- | --- | --- | --- |
| `stations` | `roboport` 型の建物 | `true` | 建設範囲の畑を世話する |
| `plant_sizes` | 植物 | 数 (1〜15) | 区画の一辺のマス数。載せなければ 2。当たり判定が 2 マスを超える植物は、収まる大きさ |
| `soils` | タイル | `true` | そのタイルに草地の植物も植える |
| `excluded_plants` | 植物 | `true` | 植えも刈りもしない |

正しくない値 (1〜15 の整数でない大きさ、roboport でないステーション) は、読み込みでエラーになります。表そのものは消さず、項目を足してください。

本体の木、ユマコ、ゼリーナッツは 3x3 で登録してあります。

## 足す例

```lua
local registry = data.raw["mod-data"]["agricultural-robotics"].data
local station = table.deepcopy(data.raw.roboport["agrobot-station-medium"])
station.name, station.fast_replaceable_group = "my-station", "my-station"
station.minable.result = station.name
station.construction_radius, station.logistics_radius = 24, 24
local item = table.deepcopy(data.raw.item["agrobot-station-medium"])
item.name, item.place_result = station.name, station.name
data:extend{station, item}
registry.stations[station.name] = true
registry.plant_sizes["my-herb"] = 1
```

建物を複製した場合、絵と回路線の接続点 (`circuit_connector`) は差し替えてください。

## remote インターフェース `agricultural-robotics`

| 関数 | 内容 |
| --- | --- |
| `regrown(tree)` | 植物の `tick_grown` を早めた時に呼ぶ。刈る予定を入れ直す |
| `set_plant(station, plant_name, allowed)` | その台で植える植物を指定する |
| `set_paused(station, on)` | 植え付けの停止 |
| `set_circuit(station, on)` | 回路の信号での指定 |
| `denied(station)` | 植えない指定の植物の表を返す |
| `stats()` | `planted`、`harvested` (累計) と、`farms`、`plots`、`ghost`、`plant`、`empty` の数を返す。全勢力の合計 |

## 動き方の約束と制限

- 範囲内の扱う植物は、区画に合わない物や手で植えた物も、育つと解体の印を付けます。利用者が印を取り消した植物は、そのステーションがある間は刈りません。
- 予約は `agrobot-sprout-<植物名>` という実体の ghost です。設計図で畑を囲むと予約も入ります。条件に合わない所に建った苗は、植えずに種として落ちます。
- 畑が重なる別の勢力どうしは対象外です (先に建てた方が区画を持つ)。
- 種はどの品質も使い、品質の低いものから使います。
- 区画は 1 tick に少しずつ切り出し、ステーションは 30 tick に 1 台ずつ見回ります。台数が多いほど、回路や地面の変更の反映は遅くなります。
