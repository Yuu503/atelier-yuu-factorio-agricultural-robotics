# Mod reference

> 作成日: 2026-12-30 JST
> 更新日: 2026-12-30 JST
> 作成者: Claude Code

Internal mod name: `agricultural-robotics`.

## Steps

1. Add `agricultural-robotics` to `dependencies` in `info.json`.
2. Create your entities or plants in `data.lua` or `data-updates.lua`.
3. In the same stage, add names to `data.raw["mod-data"]["agricultural-robotics"].data`.

## Registry

| Key | Names | Value | Effect |
| --- | --- | --- | --- |
| `stations` | entities of type `roboport` | `true` | tends the field in its construction area |
| `plant_sizes` | plants | 1-15 | plot side in tiles; default 2, or large enough for the collision box |
| `soils` | tiles | `true` | also plant grassland plants on this tile |
| `excluded_plants` | plants | `true` | never plant or harvest |

Invalid values (a size outside integer 1-15, a station that is not a roboport) stop loading with an error. Add entries; do not remove the tables.

Any seed with a `plant_result` is listed without registration.

## Remote interface `agricultural-robotics`

| Function | |
| --- | --- |
| `regrown(tree)` | call after shortening a plant's `tick_grown` |
| `set_plant(station, plant_name, allowed)` | choose what the station plants |
| `set_paused(station, on)` | stop planting |
| `set_circuit(station, on)` | select seeds by circuit signals |
| `denied(station)` | plants the station does not plant |
| `stats()` | totals over all forces: `planted`, `harvested`, `farms`, `plots`, `ghost`, `plant`, `empty` |

## Behaviour

- Handled plants in range, including hand-planted ones, are marked for deconstruction when grown. If the player cancels the mark, the station leaves that plant alone.
- Reservations are ghosts of `agrobot-sprout-<plant>`. A sprout built where the plant cannot grow drops its seed.
- Fields of different forces do not share plots (first come, first served).
- Seeds of any quality are used, lowest first.
