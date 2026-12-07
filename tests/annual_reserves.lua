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

Reserves.management = {
    { name = 'no-harvest', harvestByMonth = {}, feedByMonth = {} },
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

return Reserves
