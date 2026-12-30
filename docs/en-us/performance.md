# Performance data

> 作成日: 2026-12-30 JST
> 更新日: 2026-12-30 JST
> 作成者: Claude Code

Factorio 2.1.28, headless `--benchmark`, i7-8700K. Rendering is not included. Measured with a pre-release build (0.1.14). One tick at 60 UPS is 16.7 ms.

## Farms added to an existing mid-game save

Yumako fields on Gleba, 200 robots per large station, high robot speed research. One run per case, so expect some noise.

| Large stations | Added per tick (peaceful) | Added per tick (not peaceful) | Harvest |
| --- | --- | --- | --- |
| 8-16 | within noise | - | keeps up |
| 32 | about 0.2-0.5 ms | about 1.5 ms | keeps up |
| 50 | about 1 ms | - | keeps up |
| 100 | about 1.2-1.7 ms | about 2.1 ms | keeps up |

At around 100 stations, an occasional hitch of 40-50 ms appears, mainly Lua garbage collection.

## Empty map (steady state average)

| Case | Lua | Whole tick |
| --- | --- | --- |
| 1 large | 0.03 ms | 0.24 ms |
| 16 large | 0.04 ms | 0.29 ms |
| 64 large | 0.05 ms | 0.55 ms |
| 256 large, one network | 0.08 ms | 1.36 ms |

## Ghosts capped to idle robots

16 large stations: with 200 robots each, planting speed matched the uncapped build. With 50 each, replanting waited while harvesting was busy and caught up afterwards. The limits below were measured before the cap.

## Limits in one network (200 robots per station, all research done once)

| Stations | Harvested share |
| --- | --- |
| up to 16 | nearly all |
| 64 | about 80% |
| 256 | about 30% (nearly all when split into small networks) |
