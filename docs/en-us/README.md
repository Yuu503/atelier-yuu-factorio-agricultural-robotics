# Agricultural Robotics

> 作成日: 2026-12-30 JST
> 更新日: 2026-12-31 JST
> 作成者: Claude Code

Farm stations for Factorio 2.1 (Space Age): construction robots plant seeds and harvest the grown plants. The mod does only this; no further features are planned.

- [Performance data](performance.md)
- [Mod reference (extending from other mods)](mod-reference.md)

## Getting started

1. Research "Agricultural robotics".
2. Place a station, power it and put construction robots in.
3. In the same logistic network, add seeds in a provider, storage or buffer chest, and storage chests for the harvest. Robots use nearby seeds first, so a buffer chest next to the field speeds up planting. Seeds in requester chests are not used.

| Station | Size | Field | Robot slots | Charging |
| --- | --- | --- | --- | --- |
| Small | 2x2 | 24x24 | 2 (100 robots) | 200 kW |
| Medium | 4x4 | 40x40 | 6 (300 robots) | 400 kW |
| Large | 6x6 | 64x64 | 10 (500 robots) | 600 kW |

## Good to know

- Your personal roboport robots also work on the farm: they harvest, and may plant if you carry seeds. The Factorio mod API has no way to limit these orders to the station's robots, so this cannot be fixed. Turn off your personal roboport near farms if it gets in the way.
- Plant ghosts never outnumber idle construction robots. With few robots, replanting waits while harvesting is busy.
- Overlapping ground belongs to the station built first. Plots it will not plant (stopped, or no matching seed selected) pass to a neighbor once empty.
- Every grown plant in range is harvested, including hand-planted or wild ones and unselected kinds.
- All seeds are selected at first; seeds and construction robots are shared with the logistic network.
- Plants are always normal quality, whatever the seed quality (same as the agricultural tower).
- When the harvest chests are full, construction in the same network stops too.
- With dozens of large stations in one network, robots may fall behind. Add robots or split into about 16 stations per network.
- Larger farms release more spores. Defend them on Gleba.
- Not placeable on Maraxsis.
