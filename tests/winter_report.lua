local Scenarios = require('tests.winter_scenarios')

local days = tonumber(arg[1] or '5')
local monthly = arg[2] == 'monthly'
assert(days and days % 1 == 0 and days >= 1 and days <= 28, 'days must be an integer from 1 to 28')
assert((not arg[2] or monthly) and not arg[3], 'usage: lua tests/winter_report.lua [days] [monthly]')

if monthly then
    print('scenario,days_per_month,month,demand_honey_equivalent_kg,opening_honey_kg,harvested_kg,consumed_honey_kg,closing_honey_kg,' ..
        'opening_feed_honey_equivalent_kg,feed_added_honey_equivalent_kg,feed_used_honey_equivalent_kg,closing_feed_honey_equivalent_kg,unmet_demand_honey_equivalent_kg')
else
    print('scenario,days_per_month,opening_honey_kg,harvested_kg,consumed_honey_kg,closing_honey_kg,' ..
        'feed_added_honey_equivalent_kg,feed_used_honey_equivalent_kg,closing_feed_honey_equivalent_kg,unmet_demand_honey_equivalent_kg,demand_honey_equivalent_kg')
end

for _, scenario in ipairs(Scenarios.cases) do
    local reserves, totals, timeline = Scenarios.run(scenario, days)
    if monthly then
        for _, row in ipairs(timeline) do
            print(string.format('%s,%d,%s,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f',
                scenario.name, days, row.month, row.demandKg, row.opening.honeyKg, row.flow.harvestedKg,
                row.flow.honeyEatenKg, row.closing.honeyKg, row.opening.feedEquivalentKg, row.feedAddedEquivalentKg,
                row.flow.feedUsedEquivalentKg, row.closing.feedEquivalentKg, row.flow.unmetDemandEquivalentKg))
        end
    else
        print(string.format('%s,%d,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f',
            scenario.name, days, scenario.honeyKg, totals.harvestedKg, totals.honeyEatenKg,
            reserves.honeyKg, totals.feedAddedEquivalentKg, totals.feedUsedEquivalentKg, reserves.feedEquivalentKg,
            totals.unmetDemandEquivalentKg, totals.demandKg))
    end
end
