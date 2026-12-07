-- Standalone reserve accounting. Demand and feed are supplied in kg of honey
-- equivalent. This module does not convert legacy nectar litres into food mass.
local WinterReserves = {}

local function quantity(name, value)
    assert(type(value) == 'number' and value >= 0 and value < math.huge,
        name .. ' must be finite and nonnegative')
    return value
end

function WinterReserves.step(reserves, demandKg, harvestRequestKg, feedAddedEquivalentKg)
    local honey = quantity('honey reserve', reserves.honeyKg)
    local feed = quantity('feed reserve', reserves.feedEquivalentKg)
    local demand = quantity('food demand', demandKg)
    local harvest = math.min(honey, quantity('harvest request', harvestRequestKg))
    honey = honey - harvest
    feed = feed + quantity('added feed', feedAddedEquivalentKg)

    -- The comparison assumes available supplemental feed offsets demand first.
    local feedUsed = math.min(feed, demand)
    local remainingDemand = demand - feedUsed
    local honeyEaten = math.min(honey, remainingDemand)
    return {
        honeyKg = honey - honeyEaten,
        feedEquivalentKg = feed - feedUsed
    }, {
        harvestedKg = harvest,
        honeyEatenKg = honeyEaten,
        feedUsedEquivalentKg = feedUsed,
        unmetDemandEquivalentKg = remainingDemand - honeyEaten
    }
end

return WinterReserves
