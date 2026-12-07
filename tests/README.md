# Standalone bee simulation

Run from the repository root with Lua 5.4 on your path. On systems that name the executable `lua5.4`, use that in place of `lua`.

```sh
lua tests/run.lua
lua tests/report.lua
lua tests/report.lua 5 42 wet-summer > wet-summer.csv
```

The report takes days per month (1–28), a random seed and a weather profile. Defaults are five days, seed 42 and `normal`. Other profiles are `cold-spring` and `wet-summer`. The CSV contains January through December followed by an annual row. Population and nectar are end-of-period values. Honey output and flight hours are totals for each period.

The baseline calls the mod's existing weather, population, nectar and honey functions with a small FS25 adapter. It models daylight from 06:00 to 18:00, uses one seeded rain draw per day, maps March to game period 1 and calls honey conversion once per simulated hour. These are harness inputs for comparing runs. The annual report holds the colony in the established state and uses the existing seasonal population factors. Honey output is the amount returned for spawning in the current mod.

The tests cover current behaviour, including winter nectar depletion, the young-hive production gate, and monthly consumption scaling at 1, 3, 5 and 28 days. Changes to consume stored honey, starve a colony, feed or harvest it manually, validate the full lifecycle, or restore simulation state need their own tests as those mechanics are developed. FS25 scheduling, savegames and multiplayer require separate integration validation. The weather profiles are synthetic fixtures for repeatable comparisons.
