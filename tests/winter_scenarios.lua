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

function Scenarios.start(scenario, daysPerMonth)
    assert(type(daysPerMonth) == 'number' and daysPerMonth % 1 == 0 and daysPerMonth >= 1 and daysPerMonth <= 28,
        'days per month must be an integer from 1 to 28')
    local totals = emptyFlows()
    totals.demandKg = 0
    totals.feedAddedEquivalentKg = 0
    totals.shortfallMonths = 0
    totals.longestShortfallMonths = 0
    return {
        scenario = scenario,
        daysPerMonth = daysPerMonth,
        monthIndex = 1,
        day = 1,
        reserves = { honeyKg = scenario.honeyKg, feedEquivalentKg = 0, nectarLitres = scenario.nectarLitres or 0 },
        totals = totals,
        currentShortfallMonths = 0,
        timeline = {}
    }
end

function Scenarios.checkpoint(state)
    -- A checkpoint contains only scenario inputs and simulation data.
    local copy = {}
    for key, value in pairs(state) do
        copy[key] = type(value) == 'table' and Scenarios.checkpoint(value) or value
    end
    return copy
end

local function advanceDay(state)
    local scenario = state.scenario
    local totals = state.totals
    local month = months[state.monthIndex]
    local day = state.day
    local daysPerMonth = state.daysPerMonth
    if day == 1 then
        state.row = {
            month = month.name,
            demandKg = (scenario.demandByMonth or {})[month.name] or month.demandKg,
            opening = state.reserves,
            feedAddedEquivalentKg = (scenario.feedByMonth or {})[month.name] or 0,
            flow = emptyFlows(),
            shortfallMonths = 0
        }
    end
    local row = state.row
    local dailyDemand = row.demandKg / daysPerMonth
    local harvestKg = state.monthIndex == 1 and day == 1 and scenario.harvestKg or 0
    local feedEquivalentKg = day == 1 and row.feedAddedEquivalentKg or 0
    local nextReserves, flow = WinterReserves.step(
        state.reserves, dailyDemand, harvestKg, feedEquivalentKg, scenario.nectarValue
    )
    state.reserves = nextReserves
    for field, amount in pairs(flow) do
        row.flow[field] = row.flow[field] + amount
    end

    -- With all food available at the start and demand spread uniformly,
    -- the shortfall occupies the trailing fraction of the step.
    local fraction = dailyDemand > 0 and flow.unmetDemandEquivalentKg / dailyDemand or 0
    if fraction < 1 - 1e-10 then
        state.currentShortfallMonths = 0
    end
    if fraction > 1e-10 then
        local duration = fraction / daysPerMonth
        row.shortfallMonths = row.shortfallMonths + duration
        state.currentShortfallMonths = state.currentShortfallMonths + duration
        totals.longestShortfallMonths = math.max(totals.longestShortfallMonths, state.currentShortfallMonths)
        row.firstShortfallMonthFraction = row.firstShortfallMonthFraction or (day - fraction) / daysPerMonth
        if totals.firstShortfallMonth == nil then
            totals.firstShortfallMonth = month.name
            totals.firstShortfallMonthFraction = row.firstShortfallMonthFraction
        end
    end

    if day == daysPerMonth then
        for field, amount in pairs(row.flow) do
            totals[field] = totals[field] + amount
        end
        totals.demandKg = totals.demandKg + row.demandKg
        totals.feedAddedEquivalentKg = totals.feedAddedEquivalentKg + row.feedAddedEquivalentKg
        totals.shortfallMonths = totals.shortfallMonths + row.shortfallMonths
        row.closing = state.reserves
        state.timeline[state.monthIndex] = row
        state.row = nil
        state.monthIndex = state.monthIndex + 1
        state.day = 1
    else
        state.day = day + 1
    end
end

function Scenarios.advance(state, days)
    assert(type(days) == 'number' and days % 1 == 0 and days >= 0, 'days to advance must be a nonnegative integer')
    for _ = 1, days do
        if state.monthIndex > #months then break end
        advanceDay(state)
    end
end

function Scenarios.run(scenario, daysPerMonth)
    local state = Scenarios.start(scenario, daysPerMonth)
    Scenarios.advance(state, #months * daysPerMonth)
    return state.reserves, state.totals, state.timeline
end

function Scenarios.projectTopUps(scenario, daysPerMonth)
    local _, _, baseline = Scenarios.run(scenario, daysPerMonth)
    local adjusted = {}
    for field, value in pairs(scenario) do
        adjusted[field] = value
    end
    adjusted.feedByMonth = {}
    for _, row in ipairs(baseline) do
        -- Add food before the month's demand, where the baseline would run short.
        adjusted.feedByMonth[row.month] = row.feedAddedEquivalentKg + row.flow.unmetDemandEquivalentKg
    end
    local _, _, projected = Scenarios.run(adjusted, daysPerMonth)
    return baseline, projected
end

return Scenarios
