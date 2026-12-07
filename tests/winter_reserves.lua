-- Standalone reserve accounting. Demand and feed are supplied in kg of honey
-- equivalent. This module does not convert legacy nectar litres into food mass.
local WinterReserves = {}
local Nutrition = require('tests.colony_nutrition')

local function quantity(name, value)
    assert(type(value) == 'number' and value >= 0 and value < math.huge,
        name .. ' must be finite and nonnegative')
    return value
end

function WinterReserves.step(reserves, demandKg, harvestRequestKg, feedAddedEquivalentKg, nectarValue)
    local nectar = quantity('nectar reserve', reserves.nectarLitres or 0)
    local honey = quantity('honey reserve', reserves.honeyKg)
    local feed = quantity('feed reserve', reserves.feedEquivalentKg)
    local harvest = math.min(honey, quantity('harvest request', harvestRequestKg))
    assert(nectar == 0 or nectarValue ~= nil, 'nectar food value is required when nectar is present')

    local closing, consumption = Nutrition.consume({
        nectarLitres = nectar,
        honeyKg = honey - harvest,
        feedEquivalentKg = feed + quantity('added feed', feedAddedEquivalentKg)
    }, demandKg, nectarValue or 1)
    return closing, {
        harvestedKg = harvest,
        nectarUsedLitres = consumption.nectarUsedLitres,
        nectarUsedEquivalentKg = consumption.nectarUsedEquivalentKg,
        honeyEatenKg = consumption.honeyUsedKg,
        feedUsedEquivalentKg = consumption.feedUsedEquivalentKg,
        unmetDemandEquivalentKg = consumption.unmetDemandEquivalentKg
    }
end

return WinterReserves
