local Fixture = require('tests.hive_fixture')
local Annual = {}

local temperatures = { 5, 6, 9, 13, 17, 20, 23, 22, 18, 14, 9, 6 }
Annual.profiles = {
    normal = function(_, temperature) return temperature, 0.20 end,
    ['cold-spring'] = function(month, temperature)
        return month >= 3 and month <= 5 and temperature - 7 or temperature, 0.20
    end,
    ['wet-summer'] = function(month, temperature)
        return temperature, month >= 6 and month <= 8 and 0.85 or 0.20
    end
}

local function nextSeed(seed)
    return (seed * 16807.0) % 2147483647
end

-- Hold each month's weather constant so every month length sees the same
-- fraction of flying hours, including a one-day month.
function Annual.fixedMonthlyWeather(seed, profile)
    local monthlyWeather = {}
    for month, temperature in ipairs(temperatures) do
        local adjustedTemperature, chance = profile(month, temperature)
        seed = nextSeed(seed)
        monthlyWeather[month] = { adjustedTemperature, seed / 2147483647 < chance and 1 or 0 }
    end
    return function(month)
        return monthlyWeather[month][1], monthlyWeather[month][2]
    end
end

function Annual.run(days, seed, profile)
    local hive = Fixture.new({ days = days })
    local rows = {}
    local annualHoney = 0
    local annualFlightHours = 0
    for month, temperature in ipairs(temperatures) do
        local period = (month - 3) % 12 + 1
        local winter = month == 12 or month <= 2
        local honey = 0
        local flightHours = 0
        local dailyTemperature, rainChance = profile(month, temperature)
        for day = 1, days do
            -- Sample one weather value per day, independently of Lua's global RNG.
            seed = nextSeed(seed)
            local raining = seed / 2147483647 < rainChance
            for hour = 0, 23 do
                Fixture.setHour(hive, period, winter, hour >= 6 and hour < 18, dailyTemperature, raining)
                if hive.spec_beehive.isFxActive then
                    flightHours = flightHours + 1
                end
                PlaceableBeehiveExtended.onHourChanged(hive)
                -- One conversion call per simulated hour is a harness scheduling assumption.
                honey = honey + PlaceableBeehiveExtended.getHoneyAmountToSpawn(hive)
            end
        end
        annualHoney = annualHoney + honey
        annualFlightHours = annualFlightHours + flightHours
        rows[month] = {
            population = BeeCare.getBeePopulation(hive),
            nectar = hive.spec_beehiveextended.nectar,
            honey = honey,
            flightHours = flightHours
        }
    end
    local lastMonth = rows[12]
    return rows, {
        population = lastMonth.population, nectar = lastMonth.nectar,
        honey = annualHoney, flightHours = annualFlightHours
    }
end

return Annual
