local WinterReserves = require('tests.winter_reserves')

local Scenarios = {}
Scenarios.cases = {
    { name = 'adequate-reserves', honeyKg = 20, harvestKg = 0, feedEquivalentKg = 0 },
    { name = 'low-reserves', honeyKg = 10, harvestKg = 0, feedEquivalentKg = 0 },
    { name = 'heavy-harvest', honeyKg = 20, harvestKg = 8, feedEquivalentKg = 0 },
    { name = 'heavy-harvest-with-feed', honeyKg = 20, harvestKg = 8, feedEquivalentKg = 6 }
}

-- Synthetic demand from December to March. Values exercise the accounting,
-- rather than setting a winter feeding rate for the mod.
local monthlyDemandKg = { 3, 4, 6, 5 }

function Scenarios.run(scenario, daysPerMonth)
    local reserves = { honeyKg = scenario.honeyKg, feedEquivalentKg = 0 }
    local totals = {
        harvestedKg = 0, honeyEatenKg = 0, feedUsedEquivalentKg = 0, unmetDemandEquivalentKg = 0
    }
    for month, monthlyDemand in ipairs(monthlyDemandKg) do
        for day = 1, daysPerMonth do
            local harvestKg = month == 1 and day == 1 and scenario.harvestKg or 0
            local feedEquivalentKg = month == 3 and day == 1 and scenario.feedEquivalentKg or 0
            local nextReserves, flow = WinterReserves.step(
                reserves, monthlyDemand / daysPerMonth, harvestKg, feedEquivalentKg
            )
            reserves = nextReserves
            for field, amount in pairs(flow) do
                totals[field] = totals[field] + amount
            end
        end
    end
    return reserves, totals
end

return Scenarios
