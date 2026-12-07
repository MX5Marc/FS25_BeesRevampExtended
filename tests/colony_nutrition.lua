-- Standalone prototype. Demand uses kg of honey equivalent, nectar uses litres,
-- and stored honey uses kg. Callers supply nectar's food value for the scenario.
local ColonyNutrition = {}

local function quantity(name, value)
    assert(type(value) == 'number' and value >= 0 and value < math.huge,
        name .. ' must be finite and nonnegative')
    return value
end

function ColonyNutrition.consume(reserves, demandEquivalentKg, nectarEquivalentKgPerLitre)
    local nectar = quantity('nectar reserve', reserves.nectarLitres)
    local honey = quantity('honey reserve', reserves.honeyKg)
    local feed = quantity('feed reserve', reserves.feedEquivalentKg or 0)
    local demand = quantity('food demand', demandEquivalentKg)
    local nectarValue = quantity('nectar food value', nectarEquivalentKgPerLitre)
    assert(nectarValue > 0, 'nectar food value must be positive')

    local nectarFood = math.min(demand, nectar * nectarValue)
    local nectarUsed = math.min(nectar, nectarFood / nectarValue)
    local remainingDemand = demand - nectarFood
    local feedUsed = math.min(feed, remainingDemand)
    remainingDemand = remainingDemand - feedUsed
    local honeyUsed = math.min(honey, remainingDemand)

    return {
        nectarLitres = nectar - nectarUsed,
        honeyKg = honey - honeyUsed,
        feedEquivalentKg = feed - feedUsed
    }, {
        nectarUsedLitres = nectarUsed,
        nectarUsedEquivalentKg = nectarFood,
        feedUsedEquivalentKg = feedUsed,
        honeyUsedKg = honeyUsed,
        unmetDemandEquivalentKg = remainingDemand - honeyUsed
    }
end

return ColonyNutrition
