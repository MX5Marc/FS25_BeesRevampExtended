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

print(string.format('%d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
