local WinterReserves = require('tests.winter_reserves')

local Scenarios = {}
Scenarios.cases = {
    { name = 'adequate-reserves', honeyKg = 20, harvestKg = 0, feedEquivalentKg = 0 },
    { name = 'low-reserves', honeyKg = 10, harvestKg = 0, feedEquivalentKg = 0 },
    { name = 'heavy-harvest', honeyKg = 20, harvestKg = 8, feedEquivalentKg = 0 },
    { name = 'heavy-harvest-with-feed', honeyKg = 20, harvestKg = 8, feedEquivalentKg = 6, feedMonth = 3 },
    { name = 'heavy-harvest-with-late-feed', honeyKg = 20, harvestKg = 8, feedEquivalentKg = 6, feedMonth = 4 }
}

-- Synthetic demand from December to March. Values exercise the accounting,
-- rather than setting a winter feeding rate for the mod.
local months = {
    { name = 'Dec', demandKg = 3 },
    { name = 'Jan', demandKg = 4 },
    { name = 'Feb', demandKg = 6 },
    { name = 'Mar', demandKg = 5 }
}

local function emptyFlows()
    return { harvestedKg = 0, honeyEatenKg = 0, feedUsedEquivalentKg = 0, unmetDemandEquivalentKg = 0 }
end

function Scenarios.run(scenario, daysPerMonth)
    local reserves = { honeyKg = scenario.honeyKg, feedEquivalentKg = 0 }
    local totals = emptyFlows()
    local timeline = {}
    for index, month in ipairs(months) do
        local row = {
            month = month.name,
            demandKg = month.demandKg,
            opening = reserves,
            feedAddedEquivalentKg = index == scenario.feedMonth and scenario.feedEquivalentKg or 0,
            flow = emptyFlows()
        }
        for day = 1, daysPerMonth do
            local harvestKg = index == 1 and day == 1 and scenario.harvestKg or 0
            local feedEquivalentKg = day == 1 and row.feedAddedEquivalentKg or 0
            local nextReserves, flow = WinterReserves.step(
                reserves, month.demandKg / daysPerMonth, harvestKg, feedEquivalentKg
            )
            reserves = nextReserves
            for field, amount in pairs(flow) do
                row.flow[field] = row.flow[field] + amount
            end
        end
        for field, amount in pairs(row.flow) do
            totals[field] = totals[field] + amount
        end
        row.closing = reserves
        timeline[index] = row
    end
    return reserves, totals, timeline
end

return Scenarios
