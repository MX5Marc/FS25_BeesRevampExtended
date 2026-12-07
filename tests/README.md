# Standalone bee simulation

Run from the repository root with Lua 5.4 on your path. On systems that name the executable `lua5.4`, use that in place of `lua`.

```sh
lua tests/run.lua
lua tests/report.lua
lua tests/report.lua 5 42 wet-summer > wet-summer.csv
lua tests/compare_month_lengths.lua 42 normal > month-length-comparison.csv
lua tests/winter_report.lua 5 > winter-reserves.csv
lua tests/winter_report.lua 5 monthly > winter-reserves-monthly.csv
lua tests/winter_topups.lua 5 > winter-feed-topups.csv
lua tests/lifecycle_report.lua 5 42 > colony-lifecycle.csv
lua tests/pollination_report.lua 2 > pollination-density.csv
lua tests/annual_reserves_report.lua 5 42 normal > annual-reserve-projection.csv
lua tests/harvest_capacity_report.lua 5 42 > november-harvest-capacity.csv
```

GitHub Actions generates the nine CSV reports using their defaults, with five-day months for the winter, lifecycle and annual reserve reports. It parses each report and checks its header, column count and expected number of data rows before uploading it. On a successful run, download **standalone-simulation-reports** from the run's **Artifacts** section.

The report takes days per month (1–28), a random seed and a weather profile. Defaults are five days, seed 42 and `normal`. Other profiles are `cold-spring`, `wet-summer` and `dry-summer`. The CSV contains January through December followed by an annual row. Population and nectar are end-of-period values. Honey output and flight hours are totals for each period.

The comparison report runs 1-, 3-, 5- and 28-day months with the same temperature and one seeded rain decision per calendar month. It includes a row for each month and an annual row for each run. The normalized flight-hours column divides flight hours by days per month, so equal weather exposure shows up as equal values. Nectar and honey are still stepped hourly, so differences from callback order or depleted reserves remain visible. The standard report continues to sample rain daily for a more varied weather sequence.

The comparison also reports opening nectar, nectar collected, nectar consumed, nectar converted into honey, and unmet nectar demand. It measures actual balance changes in the same production callbacks. Unmet demand is the requested scaled consumption minus the amount actually debited. It is a diagnostic in legacy nectar litres, independent of any future nutritional or mortality rules. The annual row uses January's opening balance and sums all flows.

The `normal` comparison at seed 42 produces annual honey output of 33.033, 32.984, 32.975 and 32.963 L for 1-, 3-, 5- and 28-day months respectively. All four have 72 normalized flight hours. The spread is about 0.070 L (0.21%) in this fixture despite identical weather exposure. It measures the current standalone callback sequence, which assumes one honey conversion per hour.

The baseline calls the mod's existing weather, population, nectar and honey functions with a small FS25 adapter. It models daylight from 06:00 to 18:00, uses one seeded rain draw per day, maps March to game period 1 and calls honey conversion once per simulated hour. These are harness inputs for comparing runs. The annual report holds the colony in the established state and uses the existing seasonal population factors. Honey output is the amount returned for spawning in the current mod.

The tests cover current behaviour, including winter nectar depletion, the young-hive production gate, and monthly consumption scaling at 1, 3, 5 and 28 days. Changes to consume stored honey, starve a colony, feed or harvest it manually, validate the full lifecycle, or restore simulation state need their own tests as those mechanics are developed. FS25 scheduling, savegames and multiplayer require separate integration validation. The weather profiles are synthetic fixtures for repeatable comparisons.

## Nectar and honey calculation audit

The standalone tests supply `timeAdjustment = 1 / daysPerPeriod`. Within that model, the following results come from the production callbacks. Month-length comparisons hold weather and daylight constant. The conversion test calls the output function once per simulated hour, so its totals depend on that assumed cadence.

| Calculation | Current behaviour | Regression coverage |
| --- | --- | --- |
| Nectar collection | The effective population contributes 66% flying bees, at two flights per hour and 0.05 mL per flight. The nectar credit converts millilitres to litres and applies the time adjustment once. | B01, B11 |
| Nectar consumption | Every server-side hourly callback uses a minimum effective population of zero for demand, computes population × 0.000453 ÷ 3 ÷ 24, then scales the debit once. A winter month with 4,999.5 effective bees and sufficient reserves debits 0.7549245 L across each tested month length. With insufficient reserves it stops at zero. | B03, B06, B10, B14 |
| Honey conversion | The conversion rate uses 34% of the effective population by day and 100% at night. Each call debits the smaller of the scaled conversion capacity and the available reserve, then returns one litre of honey output for every three litres debited. Winter blocks production even with reserves present. | B04, B10, B12, B13 |

The consumption constant is named for honey, but the debit is applied to nectar and the 3:1 ratio is used as a divisor. The suite records that arithmetic as a legacy nectar debit. At an effective population of 5,000, it debits about 4.53 L of nectar over six months with reserves available. The inherited TODO's 16 kg over six months describes a honey benchmark, which cannot be equated to this debit without an explicit resource conversion. Only nectar is stored by this path. After depletion there is no honey fallback, unmet-demand record or starvation check. Honey output goes directly to the pallet spawner when the game runs the output callback.

### Configuration and compatibility

`config/colonySimulation.xml` sets the six values used for nectar collection, worker allocation, consumption and conversion. FS25 loads it when a mission starts. The standalone callbacks call the same calculation module and use its built-in defaults. The shipped XML matches those defaults. Missing or invalid attributes fall back individually. Worker fractions must be between zero and one, and the conversion ratio must be greater than zero. In multiplayer the mission host's configuration governs the authoritative nectar updates.

CI parses the shipped XML and compares its keys and numeric values with the defaults passed by the production Lua loader. To run the same check locally, use `python3 tests/check_simulation_config.py lua5.4` with Python 3.9 or newer and the appropriate Lua executable name. This catches drift between packaged balance and the values exercised by the standalone tests.

P01–P05 exercise the actual save, load and stream callbacks with stand-ins for FS25 XML and typed streams. They cover nectar and colony state, missing save fields, young-hive maturation on load, initial client state and later updates. P04 compares an uninterrupted five-day month to a run reloaded partway through under the same hourly weather. P05 rounds nectar to Float32 in the stream stand-in and checks that a late join and an existing client see the same balance, with the depletion update clearing both displays. These tests check field values, stream ordering and continuation. A live game is still needed to verify engine serialization, event order, dirty-mask scheduling and save migration on actual placeables.

B16 and B17 cover inspected versus neglected swarm pressure and repeat the year-change callback over several seasons. The tests supply the event sequence directly. The current swarm roll uses stock periods 2–5, which map to April–July in the harness, and applies unresolved pressure at the next period change. The inherited TODO and mod description give different dates for inspections.

The existing save layout stores colony age, population, state and swarm fields in BeeCare, and nectar separately in the beehive extension. A future honey reserve should get a separate field. Old saves contain nectar only, so reconstructing hive honey from prior spawning or sales is impossible. When a reserve is introduced, its old-save default and any player-facing migration policy need to be specified. Server-side debits should be persisted and the resulting reserve included in both initial and subsequent client updates.

### Research and design inputs

- Use roughly 20 kg of autumn stores per established colony as a UK comparison point when reviewing future reports. It is a husbandry target and varies by winter and colony, so it should not be treated as a fixed consumption rate or an automatic death threshold. [National Bee Unit winter preparation](https://www.nationalbeeunit.com/assets/PDFs/3_Resources_for_beekeepers/Fact_Sheets/Fact_19_Preparing_your_hives_for_winter.pdf#page=2)
- Adult populations vary by season, queen condition and forage. Oregon State's extension notes use roughly 10,000–15,000 workers in midwinter and 50,000–60,000 at midsummer as examples. They also describe light, temperature and colony strength interacting in foraging. These are comparison ranges, with local conditions and hive type important when choosing tuning values. [Oregon State University Extension](https://extension.oregonstate.edu/catalog/pnw-623-evaluating-honey-bee-colonies-pollination)
- The UK husbandry calendar links late-summer harvest decisions to winter stores and calls for inspections and feeding when conditions warrant it. The simulation can expose reserve levels and estimated shortfalls for those decisions. [British Beekeepers Association](https://www.bbka.org.uk/the-beekeeping-year)

For the proposed nutrition model, keep nectar volume, stored honey mass and any supplementary feed distinct unless they have explicit conversion factors. Apply the elapsed fraction of a month to rates once, before limiting transfers by the amount available. Track closing nectar as opening nectar plus forage minus conversion and feeding. Track closing honey as opening honey plus conversion yield minus feeding and harvest. Record unmet nutritional demand in the same units as demand, so it can be carried forward if the chosen starvation model needs it. Test the individual transfers as well as annual totals.

The legacy demand coefficient lacks the units required for a biological mass or energy budget. Harvest rules, feed equivalence, the duration of a food deficit before mortality and the seasonal population response are gameplay design inputs. When those are defined, the most direct regression scenarios are a normal winter, a reserve shortfall, the same colony after excessive harvest, and the same shortfall with supplementary feed.

### Standalone winter reserve scenarios

The winter report exercises those four scenarios plus late feeding, split feeding and a higher-demand winter. The default demand is a synthetic 18 kg of honey equivalent spread across December to March. The higher-demand case adds 2 kg each in January and February. It tracks stored honey in kg and supplementary feed separately in kg of honey equivalent. The fixtures in `tests/winter_scenarios.lua` supply the feed equivalent directly and schedule deliveries with `feedByMonth`. They can also replace individual months' demand with `demandByMonth`. The accounting deducts the requested harvest from available honey, then satisfies demand from available supplementary feed followed by stored honey. Unused feed carries forward and each step records unmet demand. The model is for comparison outside FS25 and has no mortality rule or conversion from the legacy nectar-litre demand.

| Scenario | Opening honey | Harvest | Supplementary feed, honey equivalent | Unmet demand, honey equivalent |
| --- | ---: | ---: | ---: | ---: |
| Adequate reserves | 20 kg | 0 kg | 0 kg | 0 kg |
| Low reserves | 10 kg | 0 kg | 0 kg | 8 kg |
| Heavy harvest | 20 kg | 8 kg | 0 kg | 6 kg |
| Heavy harvest with feed available from February | 20 kg | 8 kg | 6 kg | 0 kg |
| Heavy harvest with the same feed available from March | 20 kg | 8 kg | 6 kg | 1 kg |
| Heavy harvest with feed split between February and March | 20 kg | 8 kg | 6 kg | 0 kg |
| Higher winter demand (22 kg) | 20 kg | 0 kg | 0 kg | 2 kg |
| Heavy harvest with 8 L of opening nectar | 20 kg | 8 kg | 0 kg | 4 kg |
| Heavy harvest with 8 L of nectar and February feeding | 20 kg | 8 kg | 4 kg | 0 kg |

The optional monthly CSV shows demand, opening and closing reserves, harvest, and feed and honey use for each month. In the late-feeding case February has a 1 kg deficit before the March delivery. March demand is fully met and 1 kg of the supplement remains unused at the end of winter. Splitting the same amount into 1 kg in February and 5 kg in March covers both shortfalls.

W01 checks the reserve and demand balances across 1-, 3-, 5- and 28-day months. W02 checks that a harvest is limited to the available honey, and that supplementary feed can carry forward to later steps. W03 checks when the late-feeding deficit occurs and reconciles the monthly demand and carried reserves. W04 checks that both scheduled deliveries meet demand in their respective months. W05 checks how nectar, supplementary feed and stored honey share demand in the same step.

### Nectar-first feeding and stored honey

`tests/colony_nutrition.lua` is a standalone feeding step for colonies with both nectar and honey in store. It debits nectar first, draws only the remaining demand from stored honey in the same step, and records a shortfall if both reserves are insufficient. It returns new balances and separate debits so the caller can reconcile each store and the entire food demand.

The caller supplies the demand for the elapsed step in kg of honey equivalent and the nectar food value in kg of honey equivalent per litre. The test fixture uses a synthetic value of 0.25 kg equivalent per litre. This parameter represents the food value of nectar in the scenario. The existing 3:1 nectar-to-honey production ratio describes processing volume and is independent of this parameter.

N01–N04 check a surplus of nectar, a mid-step switch to honey, exhaustion of both stores, and conservation across all four month lengths. The winter reports also exercise this feeding step. For scenarios with all three resources, the fixture uses nectar, then available supplementary feed, then stored honey. This preserves the earlier feed-before-honey comparison when nectar is absent. The report displays the nectar debit in litres and its contribution to demand in kg of honey equivalent. The scenario priority and food value apply only to the standalone model.

### From nectar to harvestable stores

The standalone ripening step caps conversion at the smaller of the caller's conversion capacity and available nectar. It debits litres of nectar and credits kilograms of stored honey at a separately supplied yield. The feeding model still uses its own nectar food value. The fixture's 0.5 kg of honey per litre of nectar is synthetic and is independent of both the 0.25 kg-equivalent food value and the live mod's legacy volume ratio.

N05 covers capacity-limited, reserve-limited and empty conversion. N06 follows a season from collected nectar through two ripening steps and an autumn feed debit. It starts winter with 9 kg of honey and no nectar. A 1 kg harvest leaves exactly enough for the synthetic 8 kg winter demand, while a 3 kg harvest leaves a 2 kg shortfall. The test checks that all nectar and honey debits and credits reconcile in both cases.

### Food shortfall timing

The winter reports include time spent short of food in simulated months. The seasonal report also records the first shortfall month and the longest continuous shortfall. The first shortfall fraction measures elapsed time within the named month, from 0 at its start to 1 at its end. Empty onset fields indicate that demand was met throughout the period.

The harness assumes uniform demand within each step and makes scheduled feed available at the start of the step. A partially met step therefore spends only its trailing fraction in shortfall. W06 checks that changing the month length preserves this timing. The late-feeding fixture first runs short five-sixths of the way through February and recovers in March. The low-store fixture starts running short halfway through February and remains short for 1.5 simulated months. These are diagnostics for comparing possible starvation rules. They have no effect on colony state.

W07 stops and resumes the winter prototype from a plain Lua data checkpoint. The checkpoint carries the scenario inputs, next day, reserves, partial month's flows, completed monthly rows, and current shortfall duration. The test resumes after the harvest and on both sides of the March feed delivery. It compares every final field with an uninterrupted run across all four month lengths. This exercises replay of the proposed reserves and diagnostics in memory, independently of FS25 save and multiplayer formats.

### Feed top-up projection

The top-up report reruns each winter scenario with an extra delivery at the start of each month that would otherwise run short. The additional amount matches the baseline shortfall in kg of honey equivalent. Existing deliveries and harvest remain scheduled. In the late-feeding fixture, the projected plan adds 1 kg equivalent in February and retains the original 6 kg delivery in March. The report shows any stored feed left at the end of each month, including surplus from deliveries that the projection leaves in place. W08 checks that the adjusted plans meet demand across all four month lengths. These amounts are estimates for the synthetic fixtures rather than feeding prescriptions or gameplay defaults.

### Multi-year colony lifecycle

The lifecycle CSV follows the same newly placed colony through three years under two management cases. The inspected case responds immediately when swarm pressure appears. The neglected case leaves it unresolved. Both use the same seeded draws at the start of each stock period. The fixture starts in March, dispatches the year change before the period change at each March rollover, and uses fixed hourly daylight and monthly temperatures with no rain. It calls the current lifecycle and nectar callbacks and assumes one honey conversion call per hour. These schedules are fixture inputs for comparing the callbacks.

L01 checks both the one-day and five-day paths for swarm checks, maturation after six periods, the untreated swarm population loss, and the following year's reset. In the five-day fixture with seed 42, the neglected colony has 8,356 base bees in July of year two, versus 16,712 for the inspected colony. Both reset to 14,786 base bees at the start of year three. Honey output here is the legacy amount returned for spawning, independent of the separate winter reserve prototype.

### Pollination calculation audit

F01–F04 load the crop table through the production mission entry point and exercise crop patching, harvest tracking, hive counting, and the field HUD through stand-ins for FS25. The current table configures canola at up to 30% and three eligible hive units per hectare, sunflower at up to 80% and four per hectare, and potato at zero. A crop outside the table returns zero influence in this path. The production counter sums hive units from established colonies with positive population and positive influence at the queried point. The benefit is proportional to the qualifying unit count until capped at the crop maximum. The excess above 125% of target density is recorded separately as a diagnostic.

The influence calculation uses the last fruit index cached by a positive-area harvest at a known field. It prefers `areaInHa` to `totalFieldArea`, then divides the selected value by 10,000 if it exceeds 1,000, even when it came from `areaInHa`. The heuristic cannot determine the units of every map's area value. These tests confirm the Lua calculation and displayed bonus under controlled inputs. Actual crop rotation, engine harvest output, multiplayer field caches, and map-specific area units remain FS25 integration checks.

The pollination CSV compares zero to 24 eligible hive units against a two-hectare field by default. It records the crop target, the influence factor, the displayed percentage, and the diagnostic excess. On that field, six units reach canola's 30% cap and eight reach sunflower's 80% cap. Potato and wheat remain at zero in this fixture.

### Honey output routing

O01–O04 exercise the current `updateBeehivesOutput` callback with real hive conversion logic and stand-ins for each farm's pallet spawner. A farm-only update credits only that farm's hives. A full server update routes each hive to its owner. If the farm has no spawner, the callback skips conversion and retains the nectar for a later update. The client path skips the entire update. Winter, young and dead hives contribute zero and retain their nectar.

The harness verifies how much honey is handed to the pallet spawner, including that a hive with an empty reserve cannot credit the farm twice. FS25 still controls pallet creation, capacity, and the timing of output callbacks. The standalone winter reserve model does not alter this routing.

### Annual reserve projection

The annual report replays March through February using the production harness's measured monthly forage and requested legacy nectar demand. The projection uses synthetic factors for the conversion from legacy demand to food-equivalent mass, nectar food value, and ripening yield. Each month credits forage, applies feeding, ripens available nectar up to a synthetic capacity outside December–February, and applies the requested harvest. It starts with 2 kg of honey. The legacy honey output is independent of the projection and adds nothing to the projected reserves.

The default report compares no harvest, a request to harvest 32.5 kg in November, and the same harvest with 1 kg of honey-equivalent feed in December. In the normal-weather fixture, the harvest alone leaves about 0.695 kg of unmet winter demand, while the feed covers it. R01 checks all resource balances under the same weather across 1-, 3-, 5- and 28-day months. This is a comparison at monthly resolution with synthetic values. Hourly event order and gameplay calibration require separate validation.

The November harvest-capacity CSV compares all four weather profiles using the no-harvest, no-feed projection. No honey ripens in December–February in this fixture. Its closing February honey balance is therefore the amount that could have been taken in November without increasing the projected shortfall. The CSV also shows any pre-existing winter shortage, which can occur even with zero harvest. R02 verifies the boundary by rerunning at the projected capacity and with another 0.1 kg removed. This is a zero-buffer result for the synthetic scenario.

B20 exercises the exceptionally productive summer case using the same temperatures and seed as the normal fixture, with rain suppressed only in June–August. On five-day months at seed 42, July increases from 36 to 60 flight hours and ends with higher honey output. W09 interleaves fed and unfed winter colonies and checks each against an isolated replay, including the timing of feed deliveries and the ending shortfall.

## Original standalone scenario catalogue

All 18 scenarios from the standalone handoff have automated coverage. The IDs on the right are printed by `lua tests/run.lua`.

| Handoff scenario | Coverage |
| --- | --- |
| T001 Healthy colony over 12 months | B08, R01 |
| T002 Newly established colony | B02, L01 |
| T003 Winter with insufficient reserves | B10, W01, W06 |
| T004 Winter with sufficient reserves | W01, R01 |
| T005 Excessive honey harvesting | W01, N06, R02 |
| T006 Supplementary feeding | W01–W05, W08 |
| T007 Prolonged cold spring | B08 |
| T008 Prolonged wet summer | B08 |
| T009 Exceptionally productive summer | B20 |
| T010 Nectar depletion and honey consumption | N01–N04, W05 |
| T011 Neglected swarm control | B16, L01 |
| T012 Successful swarm control | B16, L01 |
| T013 Consistency across 1-, 3-, 5- and 28-day months | B06, B11–B13, B18, R01, W01, N04 |
| T014 Save and restore simulation state | P01–P05, W07 |
| T015 Multi-year colony lifecycle | B17, L01 |
| T016 Dead colony cannot produce honey | B05, O04 |
| T017 Conservation of food and honey | B19, W01, N04–N06, R01 |
| T018 Multiple independent colonies | B09, W09, O01 |

The standalone work now covers the calculation audit, configuration checks for the shipped simulation coefficients, research references, the proposed nutrition and reserve model, and save and multiplayer callback tests. For changes to gameplay, the outstanding work is to choose balance values and rules for reserve migration, harvest, feeding, starvation and population response, then validate their engine integration. The prototypes and synthetic values in the harness do not supply those decisions.
