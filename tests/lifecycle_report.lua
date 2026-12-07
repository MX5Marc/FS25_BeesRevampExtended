local Lifecycle = require('tests.lifecycle')

local days = tonumber(arg[1] or '5')
local seed = tonumber(arg[2] or '42')
assert(days and days % 1 == 0 and days >= 1 and days <= 28, 'days must be an integer from 1 to 28')
assert(seed and seed % 1 == 0 and seed >= 1 and seed < 2147483647, 'seed must be an integer from 1 to 2147483646')
assert(not arg[3], 'usage: lua tests/lifecycle_report.lua [days] [seed]')

local states = { [BeeCare.STATES.YOUNG_HIVE] = 'young', [BeeCare.STATES.ECONOMIC_HIVE] = 'established', [BeeCare.STATES.DEAD] = 'dead' }
print('management,year,stock_period,state,base_bees,effective_bees,inspections,swarmed,swarm_pressure,end_nectar_l,honey_output_l')
for _, management in ipairs({ 'inspected', 'neglected' }) do
    for _, row in ipairs(Lifecycle.run(days, seed, management == 'inspected')) do
        print(string.format('%s,%d,%d,%s,%.6f,%.6f,%d,%s,%s,%.9f,%.9f',
            management, row.year, row.period, states[row.state], row.bees, row.effectiveBees,
            row.inspections, tostring(row.swarmed), tostring(row.swarmPressure), row.nectar, row.honey))
    end
end
