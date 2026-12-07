local Annual = require('tests.annual')
local Fixture = require('tests.hive_fixture')
local Hive = PlaceableBeehiveExtended
local monthLengths = { 1, 3, 5, 28 }

local passed, failed = 0, 0
local function test(name, run)
    local ok, message = xpcall(run, debug.traceback)
    if ok then
        passed = passed + 1
        print('PASS ' .. name)
    else
        failed = failed + 1
        print('FAIL ' .. name .. '\n' .. message)
    end
end

local function near(label, actual, expected)
    assert(math.abs(actual - expected) <= 1e-9,
        string.format('%s: expected %.12g, got %.12g', label, expected, actual))
end

local function nectar(hive)
    return hive.spec_beehiveextended.nectar
end

test('B01 hourly collection and consumption at five-day scaling', function()
    local hive = Fixture.new({ bees = 10001, nectar = 1 })
    Fixture.setHour(hive, 7, false, true, 20, false)
    near('population', BeeCare.getBeePopulation(hive), 15000.5)
    Hive.onHourChanged(hive)
    near('nectar after foraging and consumption', nectar(hive), 1.1791309708333333)
end)

test('B02 young hives consume nectar without foraging or producing honey', function()
    local hive = Fixture.new({ bees = 10001, nectar = 1, state = BeeCare.STATES.YOUNG_HIVE })
    Fixture.setHour(hive, 1, false, true, 20, false)
    Hive.onHourChanged(hive)
    near('nectar after consumption', nectar(hive), 0.9905628145833333)
    near('honey output', Hive.getHoneyAmountToSpawn(hive), 0)
end)

test('B03 winter depletion clamps nectar to zero', function()
    local hive = Fixture.new({ nectar = 0.001 })
    Fixture.setHour(hive, 12, true, true, 20, false)
    Hive.onHourChanged(hive)
    near('depleted nectar', nectar(hive), 0)
    near('winter honey output', Hive.getHoneyAmountToSpawn(hive), 0)
end)

test('B04 daylight and night conversion conserve nectar at the current ratio', function()
    local hive = Fixture.new({ bees = 10001, nectar = 3 })
    for _, sun in ipairs({ true, false }) do
        Fixture.setHour(hive, 1, false, sun, 20, false)
        local before = nectar(hive)
        local honey = Hive.getHoneyAmountToSpawn(hive)
        near('honey per call', honey, sun and 0.008499716666666667 or 0.024999166666666667)
        near('nectar removed for returned honey', before - nectar(hive), 3 * honey)
    end
end)

test('B05 dead hive returns zero honey even with nectar present', function()
    local hive = Fixture.new({ nectar = 3, state = BeeCare.STATES.DEAD })
    Fixture.setHour(hive, 1, false, true, 20, false)
    near('dead hive honey output', Hive.getHoneyAmountToSpawn(hive), 0)
    near('nectar after conversion call', nectar(hive), 3)
end)

test('B06 monthly consumption scales across 1, 3, 5 and 28-day months', function()
    for _, days in ipairs(monthLengths) do
        local hive = Fixture.new({ days = days, bees = 10001, nectar = 10 })
        Fixture.setHour(hive, 12, true, false, 5, false)
        for _ = 1, 24 * days do
            Hive.onHourChanged(hive)
        end
        near(days .. '-day month nectar', nectar(hive), 9.2450755)
    end
end)

test('B07 client hourly callbacks cannot mutate nectar', function()
    local hive = Fixture.new({ isServer = false, nectar = 3 })
    Fixture.setHour(hive, 1, false, true, 20, false)
    Hive.onHourChanged(hive)
    near('client nectar', nectar(hive), 3)
end)

test('B08 seeded annual reports repeat and respond to weather', function()
    local months, year = Annual.run(5, 42, Annual.profiles.normal)
    local repeated = Annual.run(5, 42, Annual.profiles.normal)
    local cold = Annual.run(5, 42, Annual.profiles['cold-spring'])
    local wet = Annual.run(5, 42, Annual.profiles['wet-summer'])
    near('calendar months', #months, 12)
    local totalHoney, totalHours = 0, 0
    for month, row in ipairs(months) do
        near('monthly nectar for same seed', row.nectar, repeated[month].nectar)
        near('monthly honey for same seed', row.honey, repeated[month].honey)
        near('monthly flight hours for same seed', row.flightHours, repeated[month].flightHours)
        totalHoney = totalHoney + row.honey
        totalHours = totalHours + row.flightHours
    end
    near('annual honey total', year.honey, totalHoney)
    near('annual flight hours', year.flightHours, totalHours)
    assert(year.honey > 0, 'normal weather should yield honey')
    assert(cold[4].flightHours < months[4].flightHours, 'cold April should reduce flight hours')
    assert(wet[7].flightHours < months[7].flightHours, 'wet July should reduce flight hours')
end)

test('B09 interleaved colonies keep separate nectar and population', function()
    local first = Fixture.new({ bees = 10001, nectar = 1 })
    local second = Fixture.new({ bees = 10001, hiveCount = 2, nectar = 2 })
    Fixture.setHour(second, 1, false, true, 20, true)
    Hive.onHourChanged(second)
    near('two-hive population', BeeCare.getBeePopulation(second), 15000.5)
    near('two-hive nectar after rain', nectar(second), 1.9811243708333333)
    near('untouched nectar', nectar(first), 1)
    Fixture.setHour(first, 1, false, true, 20, false)
    Hive.onHourChanged(first)
    near('single-hive population', BeeCare.getBeePopulation(first), 7499.75)
    assert(nectar(first) > 1, 'the first hive should forage in dry weather')
    near('second hive nectar after first hive update', nectar(second), 1.9811243708333333)
end)

test('B10 winter consumes reserves over time and stays at zero after depletion', function()
    local monthlyDemand = 0.7549245
    for _, days in ipairs(monthLengths) do
        local hive = Fixture.new({ days = days, bees = 10001, nectar = monthlyDemand / 2 })
        local label = days .. '-day winter month: '
        -- Warm and sunny deliberately: winter itself must disable collection and conversion.
        Fixture.setHour(hive, 12, true, true, 20, false)
        near(label .. 'honey with reserves present', Hive.getHoneyAmountToSpawn(hive), 0)
        for _ = 1, 6 * days do
            Hive.onHourChanged(hive)
        end
        near(label .. 'remaining nectar after a quarter month', nectar(hive), monthlyDemand / 4)
        for _ = 1, 18 * days do
            Hive.onHourChanged(hive)
            assert(nectar(hive) >= 0, label .. 'nectar fell below zero')
        end
        near(label .. 'remaining nectar at month end', nectar(hive), 0)
        Hive.onHourChanged(hive)
        near(label .. 'nectar after another hour without food', nectar(hive), 0)
    end
end)

test('B11 dry-month nectar collection and feeding scale across month lengths', function()
    for _, days in ipairs(monthLengths) do
        local dry = Fixture.new({ days = days, bees = 10001, nectar = 10 })
        local wet = Fixture.new({ days = days, bees = 10001, nectar = 10 })
        for hour = 0, 24 * days - 1 do
            local sun = hour % 24 < 12
            Fixture.setHour(dry, 7, false, sun, 20, false)
            Hive.onHourChanged(dry)
            Fixture.setHour(wet, 7, false, sun, 20, true)
            Hive.onHourChanged(wet)
        end
        near(days .. '-day feeding debit', 10 - nectar(wet), 2.2650755)
        near(days .. '-day gross collection', nectar(dry) - nectar(wet), 11.880396)
    end
end)

test('B12 abundant-reserve honey output scales across month lengths', function()
    for _, days in ipairs(monthLengths) do
        local hive = Fixture.new({ days = days, bees = 10001, nectar = 10 })
        local honey = 0
        for hour = 0, 24 * days - 1 do
            Fixture.setHour(hive, 1, false, hour % 24 < 12, 20, false)
            honey = honey + Hive.getHoneyAmountToSpawn(hive)
        end
        near(days .. '-day conversion nectar debit', 10 - nectar(hive), 6.029799)
        near(days .. '-day honey output', honey, 2.009933)
    end
end)

test('B13 low-reserve conversion caps the scaled debit at the available nectar', function()
    for _, days in ipairs(monthLengths) do
        local startingNectar = 0.003
        local hive = Fixture.new({ days = days, bees = 10001, nectar = startingNectar })
        Fixture.setHour(hive, 1, false, true, 20, false)
        local label = days .. '-day low-reserve conversion: '
        near(label .. 'first honey output', Hive.getHoneyAmountToSpawn(hive), 0.001)
        near(label .. 'remaining nectar', nectar(hive), 0)
        near(label .. 'honey output after depletion', Hive.getHoneyAmountToSpawn(hive), 0)
    end

    -- The reserve is below the unscaled rate but above one five-day-month debit.
    local hive = Fixture.new({ days = 5, bees = 10001, nectar = 0.03 })
    Fixture.setHour(hive, 1, false, true, 20, false)
    local firstHoney = Hive.getHoneyAmountToSpawn(hive)
    near('rate-limited conversion', firstHoney, 0.008499716666666667)
    near('nectar after the rate-limited conversion', nectar(hive), 0.00450085)
    local secondHoney = Hive.getHoneyAmountToSpawn(hive)
    near('total honey after the reserve-limited conversion', firstHoney + secondHoney, 0.01)
    near('nectar after both conversions', nectar(hive), 0)
end)

test('B14 zero bees neither consume nor generate nectar in winter', function()
    for _, days in ipairs(monthLengths) do
        for _, startingNectar in ipairs({ 0, 0.1 }) do
            local hive = Fixture.new({
                days = days, bees = 0, nectar = startingNectar, state = BeeCare.STATES.DEAD
            })
            Fixture.setHour(hive, 12, true, false, 5, false)
            for _ = 1, 24 * days do
                Hive.onHourChanged(hive)
            end
            local label = string.format('%d-day winter, starting reserve %.1f L: ', days, startingNectar)
            near(label .. 'ending reserve', nectar(hive), startingNectar)
            near(label .. 'honey output', Hive.getHoneyAmountToSpawn(hive), 0)
        end
    end
end)

test('B15 XML simulation settings apply safely and reset when the file is absent', function()
    local originalSchema, originalFile, originalTypes = XMLSchema, XMLFile, XMLValueType
    local registered, closed = {}, false
    local values = {
        ['colonySimulation#nectarPerFlightMl'] = 0.1,
        ['colonySimulation#flyingBeeFraction'] = 2,
        ['colonySimulation#nectarLitresPerHoneyLitre'] = 0,
        ['colonySimulation#legacyConsumptionPerBeePerMonth'] = 0
    }
    XMLValueType = { FLOAT = 'float' }
    XMLSchema = {
        new = function()
            return { register = function(_, valueType, key) registered[key] = valueType end }
        end
    }
    XMLFile = {
        load = function(_, filename)
            if filename == 'missing.xml' then return nil end
            return {
                getValue = function(_, key, default)
                    assert(registered[key] == 'float', 'unregistered XML key ' .. key)
                    return values[key] or default
                end,
                delete = function() closed = true end
            }
        end
    }
    local ok, message = xpcall(function()
        ColonySimulation.loadConfig('colonySimulation.xml')
        assert(closed, 'configuration XML was not closed')
        near('custom nectar per flight with invalid fraction discarded', ColonySimulation.collectionRate(1000), 0.132)
        near('configured zero demand', ColonySimulation.consumptionRate(1000), 0)
        local _, honey = ColonySimulation.convert(1000, 0.002, 0.2, true)
        near('fallback for a zero conversion ratio', honey, 0.002 / 3)
        ColonySimulation.loadConfig('missing.xml')
        near('default collection after reload without XML', ColonySimulation.collectionRate(1000), 0.066)
        near('default demand after reload without XML', ColonySimulation.consumptionRate(1000), 0.006291666666666667)
    end, debug.traceback)
    ColonySimulation.loadConfig('missing.xml')
    XMLSchema, XMLFile, XMLValueType = originalSchema, originalFile, originalTypes
    if not ok then error(message, 0) end
end)

require('tests.persistence')(test)

test('B16 swarm control preserves the population through the next period', function()
    local inspected = Fixture.new({ bees = 16000 })
    local neglected = Fixture.new({ bees = 16000 })
    for _, hive in ipairs({ inspected, neglected }) do
        local spec = hive.spec_beecare
        spec.swarmPressure = true
        Fixture.setHour(hive, 4, false, true, 20, false)
        if hive == inspected then
            BeeCare.doSwarmControl(hive)
        end
        Fixture.setHour(hive, 5, false, true, 20, false)
        BeeCare.onPeriodChanged(hive)
        assert(not spec.swarmPressure, 'period change retained the resolved pressure')
    end
    near('inspected colony population before seasonal weighting', inspected.spec_beecare.bees, 16000)
    near('neglected colony population before seasonal weighting', neglected.spec_beecare.bees, 8000)
    assert(not inspected.spec_beecare.swarmed and neglected.spec_beecare.swarmed, 'unexpected swarm outcome')
end)

test('B17 year transitions mature young colonies and clear last season swarm state', function()
    local hive = Fixture.new({ state = BeeCare.STATES.YOUNG_HIVE, bees = 9000, nectar = 4 })
    local care = hive.spec_beecare
    care.placedDay = 'Y1M5D0'
    for year = 2, 4 do
        Fixture.setHour(hive, 1, false, true, 15, false)
        care.environment.currentYear = year
        care.swarmed, care.swarmPressure = true, true
        BeeCare.onYearChanged(hive)
        assert(care.state == BeeCare.STATES.ECONOMIC_HIVE, 'colony state after year ' .. year)
        assert(care.lastOxucare == 'Y' .. (year - 1) .. 'M10D0', 'annual treatment marker was not refreshed')
        assert(care.bees >= BeeCare.DEFAULT_BEE_VALUE and care.bees <= BeeCare.DEFAULT_BEE_VALUE_MAX,
            'annual population outside the configured range')
        assert(not care.swarmed and not care.swarmPressure, 'annual transition retained swarm state')
        near('nectar retained through annual transition', nectar(hive), 4)
    end
end)

test('B18 controlled weather gives equal normalized flight hours across month lengths', function()
    for name, profile in pairs(Annual.profiles) do
        local weather = Annual.fixedMonthlyWeather(42, profile)
        local reference = Annual.run(1, 42, weather)
        for _, days in ipairs({ 3, 5, 28 }) do
            local months = Annual.run(days, 42, weather)
            for month, row in ipairs(months) do
                local label = string.format('%s profile, %d-day month, calendar month %d', name, days, month)
                near(label .. ' normalized flight hours', row.flightHours / days, reference[month].flightHours)
                near(label .. ' seasonal population', row.population, reference[month].population)
            end
        end
    end
end)

test('B19 monthly and annual nectar flows account for reserves, conversion, and shortfalls', function()
    local weather = Annual.fixedMonthlyWeather(42, Annual.profiles.normal)
    for _, days in ipairs(monthLengths) do
        local months, year = Annual.run(days, 42, weather)
        local function checkBalance(row, period)
            local label = string.format('%d-day month, %s', days, period)
            local flow = row.flow
            near(label .. ' closing nectar', row.nectar, flow.opening + flow.collected - flow.consumed - flow.converted)
            near(label .. ' nectar used for honey', flow.converted, 3 * row.honey)
        end
        for month, row in ipairs(months) do
            checkBalance(row, 'calendar month ' .. month)
        end
        checkBalance(year, 'annual totals')
        near('empty January opening reserve', months[1].flow.opening, 0)
        near('January foraging', months[1].flow.collected, 0)
        near('January consumption with empty reserves', months[1].flow.consumed, 0)
        near('January unmet demand for 6,999 bees', months[1].flow.unmetDemand, 1.056849)
        assert(year.flow.collected > 0 and year.flow.consumed > 0 and year.flow.converted > 0,
            'annual scenario must exercise collection, feeding and conversion')
        near('annual demand split', year.flow.consumed + year.flow.unmetDemand, 35.407688)
    end
end)

test('W01 winter reserve scenarios conserve food at all tested month lengths', function()
    local Scenarios = require('tests.winter_scenarios')
    local outcomes = {
        ['adequate-reserves'] = { honey = 2, deficit = 0 },
        ['low-reserves'] = { honey = 0, deficit = 8 },
        ['heavy-harvest'] = { honey = 0, deficit = 6 },
        ['heavy-harvest-with-feed'] = { honey = 0, deficit = 0 },
        ['heavy-harvest-with-late-feed'] = { honey = 0, deficit = 1 },
        ['heavy-harvest-with-split-feed'] = { honey = 0, deficit = 0 },
        ['higher-winter-demand'] = { honey = 0, deficit = 2, demand = 22 },
        ['heavy-harvest-with-nectar'] = { honey = 0, deficit = 4 },
        ['heavy-harvest-with-nectar-and-feed'] = { honey = 0, deficit = 0 }
    }
    for _, days in ipairs(monthLengths) do
        for _, scenario in ipairs(Scenarios.cases) do
            local label = string.format('%s at %d days per month', scenario.name, days)
            local reserves, flow = Scenarios.run(scenario, days)
            local expected = outcomes[scenario.name]
            near(label .. ' harvested honey', flow.harvestedKg, scenario.harvestKg)
            near(label .. ' closing honey', reserves.honeyKg, expected.honey)
            near(label .. ' unmet demand', flow.unmetDemandEquivalentKg, expected.deficit)
            near(label .. ' honey balance', flow.harvestedKg + flow.honeyEatenKg + reserves.honeyKg, scenario.honeyKg)
            near(label .. ' feed balance', flow.feedUsedEquivalentKg + reserves.feedEquivalentKg, flow.feedAddedEquivalentKg)
            near(label .. ' nectar balance', flow.nectarUsedLitres + reserves.nectarLitres, scenario.nectarLitres or 0)
            near(label .. ' demand balance',
                flow.nectarUsedEquivalentKg + flow.honeyEatenKg + flow.feedUsedEquivalentKg + flow.unmetDemandEquivalentKg,
                expected.demand or 18)
        end
    end
end)

test('W02 a harvest is capped by available honey and surplus feed carries forward', function()
    local WinterReserves = require('tests.winter_reserves')
    local opening = { honeyKg = 2, feedEquivalentKg = 0 }
    local closing, flow = WinterReserves.step(opening, 1, 10, 4)
    near('actual harvest', flow.harvestedKg, 2)
    near('honey reserve after harvest', closing.honeyKg, 0)
    near('feed reserve after meeting current demand', closing.feedEquivalentKg, 3)
    near('opening state is reusable', opening.honeyKg, 2)
    local later, laterFlow = WinterReserves.step(closing, 5, 0, 0)
    near('stored feed used in the next step', laterFlow.feedUsedEquivalentKg, 3)
    near('feed reserve after depletion', later.feedEquivalentKg, 0)
    near('unmet demand after depletion', laterFlow.unmetDemandEquivalentKg, 2)
end)

test('W03 the same feed delivered in March leaves a February shortfall', function()
    local Scenarios = require('tests.winter_scenarios')
    local scenariosByName = {}
    for _, scenario in ipairs(Scenarios.cases) do
        scenariosByName[scenario.name] = scenario
    end
    for _, days in ipairs(monthLengths) do
        local _, _, timely = Scenarios.run(scenariosByName['heavy-harvest-with-feed'], days)
        local _, _, late = Scenarios.run(scenariosByName['heavy-harvest-with-late-feed'], days)
        local label = days .. '-day month: '
        near(label .. 'same amount of feed', timely[3].feedAddedEquivalentKg, late[4].feedAddedEquivalentKg)
        near(label .. 'February shortfall with timely feed', timely[3].flow.unmetDemandEquivalentKg, 0)
        near(label .. 'February shortfall before late delivery', late[3].flow.unmetDemandEquivalentKg, 1)
        near(label .. 'March shortfall after late delivery', late[4].flow.unmetDemandEquivalentKg, 0)
        near(label .. 'unused feed after March', late[4].closing.feedEquivalentKg, 1)
        for index, row in ipairs(late) do
            near(label .. row.month .. ' demand balance',
                row.flow.honeyEatenKg + row.flow.feedUsedEquivalentKg + row.flow.unmetDemandEquivalentKg, row.demandKg)
            if index > 1 then
                near(label .. row.month .. ' carried honey', row.opening.honeyKg, late[index - 1].closing.honeyKg)
                near(label .. row.month .. ' carried feed',
                    row.opening.feedEquivalentKg, late[index - 1].closing.feedEquivalentKg)
            end
        end
    end
end)

test('W04 split feed deliveries cover each shortfall without carrying unused feed', function()
    local Scenarios = require('tests.winter_scenarios')
    local split = {
        honeyKg = 20, harvestKg = 8, feedByMonth = { Feb = 1, Mar = 5 }
    }
    for _, days in ipairs(monthLengths) do
        local reserves, totals, timeline = Scenarios.run(split, days)
        local label = days .. '-day month: '
        near(label .. 'February feed used', timeline[3].flow.feedUsedEquivalentKg, 1)
        near(label .. 'March feed used', timeline[4].flow.feedUsedEquivalentKg, 5)
        near(label .. 'feed delivered across both months', totals.feedAddedEquivalentKg, 6)
        near(label .. 'unused feed', reserves.feedEquivalentKg, 0)
        near(label .. 'total shortfall', totals.unmetDemandEquivalentKg, 0)
    end
end)

test('W05 nectar, feed, and stored honey cover demand in sequence', function()
    local WinterReserves = require('tests.winter_reserves')
    local opening = { nectarLitres = 4, honeyKg = 4, feedEquivalentKg = 0 }
    local closing, flow = WinterReserves.step(opening, 3, 1, 0.5, 0.25)
    near('nectar reserve used first', flow.nectarUsedLitres, 4)
    near('demand covered by nectar', flow.nectarUsedEquivalentKg, 1)
    near('demand covered by feed', flow.feedUsedEquivalentKg, 0.5)
    near('honey covers only the remaining demand', flow.honeyEatenKg, 1.5)
    near('remaining honey after harvest and feeding', closing.honeyKg, 1.5)
    near('unmet demand', flow.unmetDemandEquivalentKg, 0)

    local _, nectarOnly = WinterReserves.step(opening, 0.5, 0, 1, 0.25)
    near('supplement unused while nectar is sufficient', nectarOnly.feedUsedEquivalentKg, 0)
    near('honey unused while nectar is sufficient', nectarOnly.honeyEatenKg, 0)
end)

test('W06 shortfall onset and duration hold across month lengths and reset when food returns', function()
    local Scenarios = require('tests.winter_scenarios')
    local lateFeed = { honeyKg = 20, harvestKg = 8, feedByMonth = { Mar = 6 } }
    local lowStores = { honeyKg = 10, harvestKg = 0 }
    local interrupted = { honeyKg = 0, harvestKg = 0, feedByMonth = { Feb = 6 } }
    for _, days in ipairs(monthLengths) do
        local _, late, timeline = Scenarios.run(lateFeed, days)
        local _, low = Scenarios.run(lowStores, days)
        local _, interruptedFlow = Scenarios.run(interrupted, days)
        local label = days .. '-day month: '
        assert(late.firstShortfallMonth == 'Feb' and low.firstShortfallMonth == 'Feb',
            label .. 'incorrect first shortfall month')
        near(label .. 'late-feed onset within February', late.firstShortfallMonthFraction, 5 / 6)
        near(label .. 'late-feed shortfall duration', late.shortfallMonths, 1 / 6)
        near(label .. 'March duration after feed arrives', timeline[4].shortfallMonths, 0)
        near(label .. 'low-store onset within February', low.firstShortfallMonthFraction, 0.5)
        near(label .. 'shortfall carried across the month boundary', low.longestShortfallMonths, 1.5)
        near(label .. 'total time in shortfall across the interrupted winter', interruptedFlow.shortfallMonths, 3)
        near(label .. 'longest uninterrupted shortfall', interruptedFlow.longestShortfallMonths, 2)
    end
end)

test('W07 winter checkpoints replay harvest, deliveries, and partial shortfalls exactly once', function()
    local Scenarios = require('tests.winter_scenarios')
    local function same(actual, expected, path)
        if type(expected) ~= 'table' then
            assert(actual == expected, path .. ' differs after restore')
            return
        end
        assert(type(actual) == 'table', path .. ' missing after restore')
        for key, value in pairs(expected) do
            same(actual[key], value, path .. '.' .. key)
        end
        for key in pairs(actual) do
            assert(expected[key] ~= nil, path .. '.' .. key .. ' unexpectedly present after restore')
        end
    end
    local cases = {
        { honeyKg = 20, harvestKg = 8, nectarLitres = 4, nectarValue = 0.25, feedByMonth = { Mar = 6 } },
        { honeyKg = 10, harvestKg = 0 }
    }
    for _, days in ipairs(monthLengths) do
        for _, scenario in ipairs(cases) do
            local expectedReserves, expectedTotals, expectedTimeline = Scenarios.run(scenario, days)
            for _, cut in ipairs({ 1, 3 * days, 3 * days + 1 }) do
                local original = Scenarios.start(scenario, days)
                Scenarios.advance(original, cut)
                local saved = Scenarios.checkpoint(original)
                Scenarios.advance(original, 4 * days)
                local restored = Scenarios.checkpoint(saved)
                Scenarios.advance(restored, 4 * days)
                local label = string.format('%d days per month, stopped after day %d', days, cut)
                same(restored.reserves, expectedReserves, label .. ' reserves')
                same(restored.totals, expectedTotals, label .. ' totals')
                same(restored.timeline, expectedTimeline, label .. ' timeline')
                Scenarios.advance(restored, 1)
                same(restored.totals, expectedTotals, label .. ' totals after the end of winter')
            end
        end
    end
end)

test('W08 projected feed top-ups close shortfalls without cancelling scheduled deliveries', function()
    local Scenarios = require('tests.winter_scenarios')
    for _, days in ipairs(monthLengths) do
        for _, scenario in ipairs(Scenarios.cases) do
            local baseline, projected = Scenarios.projectTopUps(scenario, days)
            for month, row in ipairs(baseline) do
                local revised = projected[month]
                local label = scenario.name .. ' ' .. row.month .. ' at ' .. days .. ' days: '
                near(label .. 'top-up matches the uncovered demand',
                    revised.feedAddedEquivalentKg - row.feedAddedEquivalentKg, row.flow.unmetDemandEquivalentKg)
                near(label .. 'revised shortfall', revised.flow.unmetDemandEquivalentKg, 0)
                near(label .. 'harvest preserved', revised.flow.harvestedKg, row.flow.harvestedKg)
            end
        end
        local scenario = { honeyKg = 20, harvestKg = 8, feedByMonth = { Mar = 6 } }
        local _, projected = Scenarios.projectTopUps(scenario, days)
        near('projected February delivery', projected[3].feedAddedEquivalentKg, 1)
        near('original March delivery remains scheduled', projected[4].feedAddedEquivalentKg, 6)
        near('original input stays unchanged', scenario.feedByMonth.Mar, 6)
        assert(scenario.feedByMonth.Feb == nil, 'projection overwrote the original schedule')
    end
end)

require('tests.nutrition_cases')(test, near, monthLengths)

test('L01 multi-year cohorts mature, swarm if neglected, and reset on the same draw', function()
    local Lifecycle = require('tests.lifecycle')
    for _, days in ipairs({ 1, 5 }) do
        local inspected = Lifecycle.run(days, 42, true)
        local neglected = Lifecycle.run(days, 42, false)
        local repeated = Lifecycle.run(days, 42, false)
        near('three years of period-end observations', #neglected, 36)
        for index = 1, 6 do
            assert(neglected[index].state == BeeCare.STATES.YOUNG_HIVE, 'young colony matured before six periods')
            near('young colony honey output', neglected[index].honey, 0)
        end
        assert(neglected[7].state == BeeCare.STATES.ECONOMIC_HIVE, 'six-period maturation did not run')
        local inspectedCount, neglectedSwarmed = 0, false
        for index = 13, 24 do
            local row = neglected[index]
            inspectedCount = inspectedCount + inspected[index].inspections
            assert(not inspected[index].swarmed, 'the inspected colony swarmed')
            if row.swarmed then
                neglectedSwarmed = true
                near('neglected colony lost half the annual population', row.bees, neglected[13].bees / 2)
            end
            near('seeded nectar replay', row.nectar, repeated[index].nectar)
            near('seeded honey replay', row.honey, repeated[index].honey)
            assert(row.swarmed == repeated[index].swarmed, 'seeded swarm replay differed')
        end
        assert(inspectedCount > 0 and neglectedSwarmed, 'scenario failed to exercise swarm management')
        assert(not neglected[25].swarmed and not neglected[25].swarmPressure, 'new year did not clear swarm state')
        near('third-year population matches after the annual reset', neglected[25].bees, inspected[25].bees)
    end
end)

require('tests.pollination_cases')(test, near)
require('tests.honey_output_cases')(test, near)

test('R01 annual reserve projection reconciles forage, food, ripening and harvest', function()
    local Reserves = require('tests.annual_reserves')
    local expected
    local weather = Annual.fixedMonthlyWeather(42, Annual.profiles.normal)
    for _, days in ipairs(monthLengths) do
        local baseline = Annual.run(days, 42, weather)
        local unmet = {}
        for _, management in ipairs(Reserves.management) do
            local timeline = Reserves.run(baseline, Reserves.fixture, management)
            near('full March to February projection', #timeline, 12)
            near('projection starts in March', timeline[1].month, 3)
            near('projection ends in February', timeline[12].month, 2)
            local shortfall = 0
            for _, row in ipairs(timeline) do
                local label = string.format('%s, %d-day months, month %d: ', management.name, days, row.month)
                near(label .. 'nectar balance', row.opening.nectarLitres + row.forageLitres,
                    row.closing.nectarLitres + row.food.nectarUsedLitres + row.conversion.nectarConvertedLitres)
                near(label .. 'honey balance', row.opening.honeyKg + row.conversion.honeyProducedKg,
                    row.closing.honeyKg + row.harvestedKg + row.food.honeyEatenKg)
                near(label .. 'supplemental feed balance', row.opening.feedEquivalentKg + row.feedAddedEquivalentKg,
                    row.closing.feedEquivalentKg + row.food.feedUsedEquivalentKg)
                near(label .. 'demand balance', row.demandEquivalentKg, row.food.nectarUsedEquivalentKg +
                    row.food.honeyEatenKg + row.food.feedUsedEquivalentKg + row.food.unmetDemandEquivalentKg)
                if row.month == 12 or row.month <= 2 then
                    near(label .. 'no winter ripening', row.conversion.honeyProducedKg, 0)
                end
                shortfall = shortfall + row.food.unmetDemandEquivalentKg
            end
            unmet[management.name] = shortfall
            if expected then near('matched-weather month-length comparison', shortfall, expected[management.name]) end
        end
        expected = expected or unmet
        near('unharvested colony meets the full simulated annual demand', unmet['no-harvest'], 0)
        assert(unmet['heavy-harvest'] > unmet['no-harvest'], 'heavy harvest should worsen the fixture shortfall')
        assert(unmet['heavy-harvest-with-feed'] < unmet['heavy-harvest'], 'feeding should relieve the fixture shortfall')
    end
end)

test('R02 the projected November harvest capacity leaves exactly the simulated winter requirement', function()
    local Reserves = require('tests.annual_reserves')
    local function winterWithHarvest(baseline, requestedKg)
        local timeline = Reserves.run(baseline, Reserves.fixture, { harvestByMonth = { [11] = requestedKg }, feedByMonth = {} })
        return timeline[10].food.unmetDemandEquivalentKg + timeline[11].food.unmetDemandEquivalentKg +
            timeline[12].food.unmetDemandEquivalentKg, timeline[12].closing.honeyKg
    end
    for name, profile in pairs(Annual.profiles) do
        local baseline = Annual.run(5, 42, Annual.fixedMonthlyWeather(42, profile))
        local result = Reserves.novemberHarvestCapacity(baseline, Reserves.fixture)
        near(name .. ' November honey split', result.novemberHoneyKg, result.harvestCapacityKg + result.winterHoneyEatenKg)
        assert(result.winterHoneyEatenKg >= 0.1, name .. ' fixture needs a nonzero winter draw')
        local shortfall, remaining = winterWithHarvest(baseline, result.harvestCapacityKg)
        near(name .. ' unmet demand at capacity', shortfall, 0)
        near(name .. ' reserve remaining at capacity', remaining, 0)
        local beyondCapacity = winterWithHarvest(baseline, result.harvestCapacityKg + 0.1)
        near(name .. ' incremental shortfall beyond capacity', beyondCapacity, 0.1)
    end

    local poorForage = Annual.run(5, 42, function(_, temperature) return temperature, 1 end)
    local result = Reserves.novemberHarvestCapacity(poorForage, Reserves.fixture)
    near('no simulated harvest capacity after a year without forage', result.harvestCapacityKg, 0)
    assert(result.winterShortfallEquivalentKg > 0, 'a no-forage year already has a winter shortfall')
end)

test('B20 exceptionally dry summer raises collection and honey output without changing demand', function()
    local normal, normalYear = Annual.run(5, 42, Annual.profiles.normal)
    local dry, dryYear = Annual.run(5, 42, Annual.profiles['dry-summer'])
    near('July reaches the daylight limit', dry[7].flightHours, 5 * 12)
    assert(dry[7].flow.collected > normal[7].flow.collected, 'dry July did not increase gross nectar collection')
    assert(dry[7].honey > normal[7].honey, 'dry July did not increase honey output')
    assert(dryYear.honey > normalYear.honey, 'extra summer flight did not increase annual honey output')
    for month, row in ipairs(dry) do
        near('weather does not change this fixture population', row.population, normal[month].population)
        near('food demand is unchanged by the summer rain fixture',
            row.flow.consumed + row.flow.unmetDemand, normal[month].flow.consumed + normal[month].flow.unmetDemand)
    end
end)

test('W09 interleaving two winters preserves each colony balance and delivery schedule', function()
    local Scenarios = require('tests.winter_scenarios')
    local fed = { honeyKg = 20, harvestKg = 8, feedByMonth = { Feb = 6 } }
    local unfed = { honeyKg = 10, harvestKg = 0 }
    for _, days in ipairs(monthLengths) do
        local first = Scenarios.start(fed, days)
        local second = Scenarios.start(unfed, days)
        for _ = 1, 4 * days do
            Scenarios.advance(first, 1)
            Scenarios.advance(second, 1)
        end
        for _, state in ipairs({ first, second }) do
            local reserves, totals, timeline = Scenarios.run(state.scenario, days)
            near('interleaved closing honey', state.reserves.honeyKg, reserves.honeyKg)
            near('interleaved closing feed', state.reserves.feedEquivalentKg, reserves.feedEquivalentKg)
            near('interleaved season unmet demand', state.totals.unmetDemandEquivalentKg, totals.unmetDemandEquivalentKg)
            for index, row in ipairs(state.timeline) do
                near('interleaved monthly feed delivery', row.feedAddedEquivalentKg, timeline[index].feedAddedEquivalentKg)
                near('interleaved monthly shortfall', row.flow.unmetDemandEquivalentKg, timeline[index].flow.unmetDemandEquivalentKg)
            end
        end
        near('fed colony meets winter demand', first.totals.unmetDemandEquivalentKg, 0)
        near('unfed colony keeps its own shortfall', second.totals.unmetDemandEquivalentKg, 8)
    end
end)

print(string.format('%d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
