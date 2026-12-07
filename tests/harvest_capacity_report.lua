local Annual = require('tests.annual')
local Reserves = require('tests.annual_reserves')

local days = tonumber(arg[1] or '5')
local seed = tonumber(arg[2] or '42')
assert(days and days % 1 == 0 and days >= 1 and days <= 28, 'days must be an integer from 1 to 28')
assert(seed and seed % 1 == 0 and seed >= 1 and seed < 2147483647, 'seed must be an integer from 1 to 2147483646')
assert(not arg[3], 'usage: lua tests/harvest_capacity_report.lua [days] [seed]')

print('weather_profile,days_per_month,seed,november_honey_kg,winter_honey_eaten_kg,' ..
    'winter_shortfall_honey_equivalent_kg,november_harvest_capacity_kg')
for _, profile in ipairs({ 'normal', 'cold-spring', 'wet-summer', 'dry-summer' }) do
    local baseline = Annual.run(days, seed, Annual.fixedMonthlyWeather(seed, Annual.profiles[profile]))
    local projection = Reserves.novemberHarvestCapacity(baseline, Reserves.fixture)
    print(string.format('%s,%d,%d,%.9f,%.9f,%.9f,%.9f', profile, days, seed, projection.novemberHoneyKg,
        projection.winterHoneyEatenKg, projection.winterShortfallEquivalentKg, projection.harvestCapacityKg))
end
