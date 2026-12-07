local Nutrition = require('tests.colony_nutrition')
local WinterReserves = require('tests.winter_reserves')

local Reserves = {}

-- Synthetic parameters for comparing management choices, not balance defaults.
Reserves.fixture = {
    opening = { nectarLitres = 0, honeyKg = 2, feedEquivalentKg = 0 },
    nectarValue = 0.25,
    honeyYield = 0.5,
    demandValue = 0.5,
    monthlyRipeningCapacityLitres = 12
}

local noHarvest = { name = 'no-harvest', harvestByMonth = {}, feedByMonth = {} }

Reserves.management = {
    noHarvest,
    { name = 'heavy-harvest', harvestByMonth = { [11] = 32.5 }, feedByMonth = {} },
    { name = 'heavy-harvest-with-feed', harvestByMonth = { [11] = 32.5 }, feedByMonth = { [12] = 1 } }
}

function Reserves.run(baseline, parameters, management)
    local reserves = parameters.opening
    local timeline = {}
    for step = 1, 12 do
        local month = (step + 1) % 12 + 1
        local input = baseline[month].flow
        local winter = month == 12 or month <= 2
        local demand = (input.consumed + input.unmetDemand) * parameters.demandValue
        local addedFeed = management.feedByMonth[month] or 0
        local afterFeeding, food = WinterReserves.step({
            nectarLitres = reserves.nectarLitres + input.collected,
            honeyKg = reserves.honeyKg,
            feedEquivalentKg = reserves.feedEquivalentKg
        }, demand, 0, addedFeed, parameters.nectarValue)
        local afterRipening, conversion = Nutrition.ripen(
            afterFeeding, winter and 0 or parameters.monthlyRipeningCapacityLitres, parameters.honeyYield
        )
        local closing, harvest = WinterReserves.step(
            afterRipening, 0, management.harvestByMonth[month] or 0, 0, parameters.nectarValue
        )
        timeline[step] = {
            month = month, opening = reserves, closing = closing, forageLitres = input.collected,
            demandEquivalentKg = demand, feedAddedEquivalentKg = addedFeed,
            food = food, conversion = conversion, harvestedKg = harvest.harvestedKg
        }
        reserves = closing
    end
    return timeline
end

function Reserves.novemberHarvestCapacity(baseline, parameters)
    local timeline = Reserves.run(baseline, parameters, noHarvest)
    local honeyAvailableKg
    local winterHoneyEatenKg, winterShortfallEquivalentKg = 0, 0
    for _, row in ipairs(timeline) do
        if row.month == 11 then
            honeyAvailableKg = row.closing.honeyKg
        elseif row.month == 12 or row.month <= 2 then
            winterHoneyEatenKg = winterHoneyEatenKg + row.food.honeyEatenKg
            winterShortfallEquivalentKg = winterShortfallEquivalentKg + row.food.unmetDemandEquivalentKg
        end
    end
    -- From December to February the projection adds no honey. The honey left at
    -- the end is the amount a November harvest could remove without a new deficit.
    return {
        novemberHoneyKg = honeyAvailableKg,
        winterHoneyEatenKg = winterHoneyEatenKg,
        winterShortfallEquivalentKg = winterShortfallEquivalentKg,
        harvestCapacityKg = timeline[#timeline].closing.honeyKg
    }
end

return Reserves
