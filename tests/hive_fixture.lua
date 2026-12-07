-- Supply only the engine interfaces used by the callbacks under test.
g_brUtils = {
    logDebug = function() end,
    logInfo = function() end,
    getModText = function() return '%s' end,
    getStockPeriod = function()
        return g_currentMission.environment.currentPeriod
    end
}
g_i18n = {
    formatNumber = function(_, value, decimals)
        return string.format('%.' .. decimals .. 'f', value)
    end
}
Season = { WINTER = 4 }
Class = function() return {} end

dofile('src/colonysimulation.lua')
dofile('src/beehivesystemextended.lua')
dofile('src/beecare.lua')
dofile('src/placeablebeehiveextended.lua')

local Fixture = {}

function Fixture.new(options)
    local environment = {
        currentPeriod = 1,
        currentYear = 1,
        daysPerPeriod = options.days or 5,
        timeAdjustment = 1 / (options.days or 5),
        weather = {
            getIsRaining = function(weather) return weather.raining end,
            getCurrentTemperature = function(weather) return weather.temperature end
        }
    }
    local system = setmetatable({ mission = { environment = environment } }, { __index = BeehiveSystemExtended })
    local hive
    hive = {
        isServer = options.isServer ~= false,
        spec_beehive = system,
        spec_beecare = {
            environment = environment,
            bees = options.bees or BeeCare.DEFAULT_BEE_VALUE,
            state = options.state or BeeCare.STATES.ECONOMIC_HIVE,
            lastOxucare = '',
            placedDay = '',
            swarmed = false,
            swarmPressure = false,
            monthlyPressureCheck = false,
            updateInfoTables = function() end,
            getBeePopulation = function()
                return BeeCare.getBeePopulation(hive)
            end
        },
        spec_beehiveextended = {
            environment = environment,
            nectar = options.nectar or 0,
            hiveCount = options.hiveCount or 1,
            infoTableNectar = {},
            dirtyFlag = 1
        },
        raiseDirtyFlags = function() end,
        raiseActive = function() end
    }
    hive.decideToSwarm = BeeCare.decideToSwarm
    hive.spec_beecare.decideToSwarm = function()
        BeeCare.decideToSwarm(hive)
    end
    local nectar = hive.spec_beehiveextended
    nectar.getBeehiveHiveCount = function()
        return PlaceableBeehiveExtended.getBeehiveHiveCount(hive)
    end
    nectar.updateNectar = function(_, amount)
        PlaceableBeehiveExtended.updateNectar(hive, amount)
    end
    nectar.updateNectarInfoTable = function()
        PlaceableBeehiveExtended.updateNectarInfoTable(hive)
    end
    return hive
end

function Fixture.setHour(hive, period, winter, sun, temperature, raining)
    local system = hive.spec_beehive
    local environment = system.mission.environment
    -- The game owns these globals. Bind the current fixture before calling production Lua.
    g_currentMission = { environment = environment, beehiveSystem = system }
    environment.currentPeriod = period
    environment.currentSeason = winter and Season.WINTER or 1
    environment.isSunOn = sun
    environment.weather.temperature = temperature
    environment.weather.raining = raining
    system:updateState()
end

return Fixture
