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

## Nectar and honey calculation audit

The standalone tests supply `timeAdjustment = 1 / daysPerPeriod`. Within that model, the following results come from the production callbacks. Month-length comparisons hold weather and daylight constant. The conversion test calls the output function once per simulated hour, so its totals depend on that assumed cadence.

| Calculation | Current behaviour | Regression coverage |
| --- | --- | --- |
| Nectar collection | The effective population contributes 66% flying bees, at two flights per hour and 0.05 mL per flight. The nectar credit converts millilitres to litres and applies the time adjustment once. | B01, B11 |
| Nectar consumption | Every server-side hourly callback computes demand from effective population × 0.000453 ÷ 3 ÷ 24, then scales the debit once. A winter month with 4,999.5 effective bees and sufficient reserves debits 0.7549245 L across each tested month length. With insufficient reserves it stops at zero. | B03, B06, B10 |
| Honey conversion | The conversion rate uses 34% of the effective population by day and 100% at night. Each call caps the unscaled nectar rate at the available reserve, scales the debit once, and returns one litre of honey output for every three litres debited. Winter blocks production even with reserves present. | B04, B10, B12, B13 |

Two tests deliberately record current defects and should be updated alongside their eventual fixes:

- **B14 covers negative winter demand.** The winter growth factor is converted to an absolute value, so a positive winter population consumes nectar. A hive with zero stored bees instead gets an effective population of −1 after the queen deduction. The hourly consumption then credits nectar, even for a dead hive.
- **B13 covers limited-reserve scaling.** The cap compares an unscaled hourly rate to stored litres. With 0.03 L in reserve, a single conversion leaves 0 L on a one-day month and 0.024 L on a five-day month, although the scaled capacity in that five-day case exceeds the amount actually debited. Output still matches the nectar debited at the 3:1 ratio. The difference is in how quickly the reserve is converted.

The consumption constant is named for honey, but the debit is applied to nectar and the 3:1 ratio is used as a divisor. The suite records that arithmetic without assigning a biological unit to the constant. Only nectar is stored by this path. After depletion there is no honey fallback, unmet-demand record or starvation check. Honey output goes directly to the pallet spawner when the game runs the output callback.
