local Annual = require('tests.annual')

local days = tonumber(arg[1] or '5')
local seed = tonumber(arg[2] or '42')
local profile = Annual.profiles[arg[3] or 'normal']
assert(days and days % 1 == 0 and days >= 1 and days <= 28, 'days must be an integer from 1 to 28')
assert(seed and seed % 1 == 0 and seed >= 1 and seed < 2147483647, 'seed must be an integer from 1 to 2147483646')
assert(profile, 'profile must be normal, cold-spring, or wet-summer')
assert(not arg[4], 'usage: lua tests/report.lua [days] [seed] [profile]')

local months, year = Annual.run(days, seed, profile)
local function printRow(period, row)
    print(string.format('%s,%.6f,%.9f,%.9f,%d', period, row.population, row.nectar, row.honey, row.flightHours))
end

print('period,end_population,end_nectar_l,honey_output_l,flight_hours')
for month, row in ipairs(months) do
    printRow(string.format('%02d', month), row)
end
printRow('annual', year)
