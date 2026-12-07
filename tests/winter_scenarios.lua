local WinterReserves = require('tests.winter_reserves')

local Scenarios = {}
Scenarios.cases = {
    { name = 'adequate-reserves', honeyKg = 20, harvestKg = 0 },
    { name = 'low-reserves', honeyKg = 10, harvestKg = 0 },
    { name = 'heavy-harvest', honeyKg = 20, harvestKg = 8 },
    { name = 'heavy-harvest-with-feed', honeyKg = 20, harvestKg = 8, feedByMonth = { Feb = 6 } },
    { name = 'heavy-harvest-with-late-feed', honeyKg = 20, harvestKg = 8, feedByMonth = { Mar = 6 } },
    { name = 'heavy-harvest-with-split-feed', honeyKg = 20, harvestKg = 8, feedByMonth = { Feb = 1, Mar = 5 } },
    { name = 'higher-winter-demand', honeyKg = 20, harvestKg = 0, demandByMonth = { Jan = 6, Feb = 8 } },
    { name = 'heavy-harvest-with-nectar', honeyKg = 20, harvestKg = 8, nectarLitres = 8, nectarValue = 0.25 },
    {
        name = 'heavy-harvest-with-nectar-and-feed', honeyKg = 20, harvestKg = 8,
        nectarLitres = 8, nectarValue = 0.25, feedByMonth = { Feb = 4 }
    }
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
    return {
        harvestedKg = 0, honeyEatenKg = 0, feedUsedEquivalentKg = 0, unmetDemandEquivalentKg = 0,
        nectarUsedLitres = 0, nectarUsedEquivalentKg = 0
    }
end

function Scenarios.run(scenario, daysPerMonth)
    local reserves = { honeyKg = scenario.honeyKg, feedEquivalentKg = 0, nectarLitres = scenario.nectarLitres or 0 }
    local totals = emptyFlows()
    totals.demandKg = 0
    totals.feedAddedEquivalentKg = 0
    totals.shortfallMonths = 0
    totals.longestShortfallMonths = 0
    local currentShortfallMonths = 0
    local timeline = {}
    local feedByMonth = scenario.feedByMonth or {}
    local demandByMonth = scenario.demandByMonth or {}
    for index, month in ipairs(months) do
        local row = {
            month = month.name,
            demandKg = demandByMonth[month.name] or month.demandKg,
            opening = reserves,
            feedAddedEquivalentKg = feedByMonth[month.name] or 0,
            flow = emptyFlows(),
            shortfallMonths = 0
        }
        local dailyDemand = row.demandKg / daysPerMonth
        for day = 1, daysPerMonth do
            local harvestKg = index == 1 and day == 1 and scenario.harvestKg or 0
            local feedEquivalentKg = day == 1 and row.feedAddedEquivalentKg or 0
            local nextReserves, flow = WinterReserves.step(
                reserves, dailyDemand, harvestKg, feedEquivalentKg, scenario.nectarValue
            )
            reserves = nextReserves
            for field, amount in pairs(flow) do
                row.flow[field] = row.flow[field] + amount
            end

            -- With all food available at the start and demand spread uniformly,
            -- the shortfall occupies the trailing fraction of the step.
            local fraction = dailyDemand > 0 and flow.unmetDemandEquivalentKg / dailyDemand or 0
            if fraction < 1 - 1e-10 then
                currentShortfallMonths = 0
            end
            if fraction > 1e-10 then
                local duration = fraction / daysPerMonth
                row.shortfallMonths = row.shortfallMonths + duration
                currentShortfallMonths = currentShortfallMonths + duration
                totals.longestShortfallMonths = math.max(totals.longestShortfallMonths, currentShortfallMonths)
                row.firstShortfallMonthFraction = row.firstShortfallMonthFraction or (day - fraction) / daysPerMonth
                if totals.firstShortfallMonth == nil then
                    totals.firstShortfallMonth = month.name
                    totals.firstShortfallMonthFraction = row.firstShortfallMonthFraction
                end
            end
        end
        for field, amount in pairs(row.flow) do
            totals[field] = totals[field] + amount
        end
        totals.demandKg = totals.demandKg + row.demandKg
        totals.feedAddedEquivalentKg = totals.feedAddedEquivalentKg + row.feedAddedEquivalentKg
        totals.shortfallMonths = totals.shortfallMonths + row.shortfallMonths
        row.closing = reserves
        timeline[index] = row
    end
    return reserves, totals, timeline
end

return Scenarios
