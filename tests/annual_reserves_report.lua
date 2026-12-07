local Annual = require('tests.annual')
local Reserves = require('tests.annual_reserves')

local days = tonumber(arg[1] or '5')
local seed = tonumber(arg[2] or '42')
local profile = Annual.profiles[arg[3] or 'normal']
assert(days and days % 1 == 0 and days >= 1 and days <= 28, 'days must be an integer from 1 to 28')
assert(seed and seed % 1 == 0 and seed >= 1 and seed < 2147483647, 'seed must be an integer from 1 to 2147483646')
assert(profile, 'profile must be normal, cold-spring, or wet-summer')
assert(not arg[4], 'usage: lua tests/annual_reserves_report.lua [days] [seed] [profile]')

local baseline = Annual.run(days, seed, Annual.fixedMonthlyWeather(seed, profile))
print('management,month,forage_nectar_l,consumed_nectar_l,ripened_nectar_l,end_nectar_l,' ..
    'honey_ripened_kg,honey_harvested_kg,honey_eaten_kg,end_honey_kg,' ..
    'feed_added_honey_equivalent_kg,feed_used_honey_equivalent_kg,end_feed_honey_equivalent_kg,' ..
    'demand_honey_equivalent_kg,unmet_demand_honey_equivalent_kg')
for _, management in ipairs(Reserves.management) do
    for _, row in ipairs(Reserves.run(baseline, Reserves.fixture, management)) do
        print(string.format('%s,%02d,%.9f,%.9f,%.9f,%.9f,%.9f,%.9f,%.9f,%.9f,%.9f,%.9f,%.9f,%.9f,%.9f',
            management.name, row.month, row.forageLitres, row.food.nectarUsedLitres,
            row.conversion.nectarConvertedLitres, row.closing.nectarLitres, row.conversion.honeyProducedKg,
            row.harvestedKg, row.food.honeyEatenKg, row.closing.honeyKg,
            row.feedAddedEquivalentKg, row.food.feedUsedEquivalentKg, row.closing.feedEquivalentKg,
            row.demandEquivalentKg, row.food.unmetDemandEquivalentKg))
    end
end
