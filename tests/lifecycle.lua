local Fixture = require('tests.hive_fixture')

local Lifecycle = {}
local temperatures = { 9, 13, 17, 20, 23, 22, 18, 14, 9, 6, 5, 6 }

local function nextSeed(seed)
    return (seed * 16807.0) % 2147483647
end

function Lifecycle.run(days, seed, inspect)
    local hive = Fixture.new({ days = days, state = BeeCare.STATES.YOUNG_HIVE, bees = 10000 })
    local care = hive.spec_beecare
    care.placedDay = 'Y1M1D0'
    local rows = {}
    local originalRandom = math.random
    local randomSeed
    math.random = function(min, max)
        randomSeed = nextSeed(randomSeed)
        local sample = randomSeed / 2147483647
        if min then
            return min + math.floor(sample * (max - min + 1))
        end
        return sample
    end

    local ok, message = xpcall(function()
        for year = 1, 3 do
            care.environment.currentYear = year
            for period, temperature in ipairs(temperatures) do
                -- Both management cases receive the same draws at the start of
                -- each period, even when earlier inspections changed draw counts.
                seed = nextSeed(seed)
                randomSeed = seed
                local winter = period >= 10
                Fixture.setHour(hive, period, winter, false, temperature, false)
                if period == 1 and year > 1 then
                    BeeCare.onYearChanged(hive)
                end
                BeeCare.onPeriodChanged(hive)

                local honey, inspections = 0, 0
                for hour = 0, days * 24 - 1 do
                    local time = hour % 24
                    Fixture.setHour(hive, period, winter, time >= 6 and time < 18, temperature, false)
                    care.environment.currentHour = time
                    BeeCare.onHourChanged(hive)
                    if inspect and care.swarmPressure then
                        BeeCare.doSwarmControl(hive)
                        inspections = inspections + 1
                    end
                    PlaceableBeehiveExtended.onHourChanged(hive)
                    honey = honey + PlaceableBeehiveExtended.getHoneyAmountToSpawn(hive)
                end
                rows[#rows + 1] = {
                    year = year, period = period, state = care.state, bees = care.bees,
                    effectiveBees = BeeCare.getBeePopulation(hive), inspections = inspections,
                    swarmed = care.swarmed, swarmPressure = care.swarmPressure,
                    nectar = hive.spec_beehiveextended.nectar, honey = honey
                }
            end
        end
    end, debug.traceback)
    math.random = originalRandom
    if not ok then error(message, 0) end
    return rows
end

return Lifecycle
