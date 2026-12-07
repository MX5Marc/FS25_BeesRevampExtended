local Scenarios = require('tests.winter_scenarios')

local days = tonumber(arg[1] or '5')
assert(days and days % 1 == 0 and days >= 1 and days <= 28, 'days must be an integer from 1 to 28')
assert(not arg[2], 'usage: lua tests/winter_topups.lua [days]')

print('scenario,days_per_month,month,planned_feed_honey_equivalent_kg,baseline_shortfall_honey_equivalent_kg,' ..
    'additional_feed_honey_equivalent_kg,projected_shortfall_honey_equivalent_kg,projected_closing_feed_honey_equivalent_kg')
for _, scenario in ipairs(Scenarios.cases) do
    local baseline, projected = Scenarios.projectTopUps(scenario, days)
    for index, row in ipairs(baseline) do
        local revised = projected[index]
        print(string.format('%s,%d,%s,%.6f,%.6f,%.6f,%.6f,%.6f',
            scenario.name, days, row.month, row.feedAddedEquivalentKg, row.flow.unmetDemandEquivalentKg,
            revised.feedAddedEquivalentKg - row.feedAddedEquivalentKg, revised.flow.unmetDemandEquivalentKg,
            revised.closing.feedEquivalentKg))
    end
end
