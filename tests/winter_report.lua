local Scenarios = require('tests.winter_scenarios')

local days = tonumber(arg[1] or '5')
assert(days and days % 1 == 0 and days >= 1 and days <= 28, 'days must be an integer from 1 to 28')
assert(not arg[2], 'usage: lua tests/winter_report.lua [days]')

print('scenario,days_per_month,opening_honey_kg,harvested_kg,consumed_honey_kg,closing_honey_kg,' ..
    'feed_added_honey_equivalent_kg,feed_used_honey_equivalent_kg,closing_feed_honey_equivalent_kg,unmet_demand_honey_equivalent_kg')
for _, scenario in ipairs(Scenarios.cases) do
    local reserves, totals = Scenarios.run(scenario, days)
    print(string.format('%s,%d,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f',
        scenario.name, days, scenario.honeyKg, totals.harvestedKg, totals.honeyEatenKg, reserves.honeyKg,
        scenario.feedEquivalentKg, totals.feedUsedEquivalentKg, reserves.feedEquivalentKg, totals.unmetDemandEquivalentKg))
end
