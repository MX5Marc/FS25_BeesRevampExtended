local Annual = require('tests.annual')

local seed = tonumber(arg[1] or '42')
local profile = Annual.profiles[arg[2] or 'normal']
assert(seed and seed % 1 == 0 and seed >= 1 and seed < 2147483647, 'seed must be an integer from 1 to 2147483646')
assert(profile, 'profile must be normal, cold-spring, or wet-summer')
assert(not arg[3], 'usage: lua tests/compare_month_lengths.lua [seed] [profile]')

local weather = Annual.fixedMonthlyWeather(seed, profile)
print('days_per_month,period,end_population,end_nectar_l,honey_output_l,normalized_flight_hours,' ..
    'opening_nectar_l,collected_nectar_l,consumed_nectar_l,converted_nectar_l,unmet_nectar_demand_l')

for _, days in ipairs({ 1, 3, 5, 28 }) do
    local months, year = Annual.run(days, seed, weather)
    local function printRow(period, row)
        local flow = row.flow
        print(string.format('%d,%s,%.6f,%.9f,%.9f,%.6f,%.9f,%.9f,%.9f,%.9f,%.9f',
            days, period, row.population, row.nectar, row.honey, row.flightHours / days,
            flow.opening, flow.collected, flow.consumed, flow.converted, flow.unmetDemand))
    end
    for month, row in ipairs(months) do
        printRow(string.format('%02d', month), row)
    end
    printRow('annual', year)
end
