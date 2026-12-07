-- Load the real crop settings through the mission entry point in a Lua environment
-- that supplies only the engine interfaces the pollination callbacks use.
require('tests.hive_fixture')

local Pollination = { cropNames = { 'CANOLA', 'SUNFLOWER', 'POTATO', 'WHEAT' } }
local function noop() end

function Pollination.hive(units, population, state, influence)
    return {
        getBeehiveHiveCount = function() return units end,
        getBeePopulation = function() return population end,
        getHiveState = function() return state end,
        getBeehiveInfluenceFactor = function() return influence end
    }
end

function Pollination.new(options)
    local field = options.field or { areaInHa = 2 }
    local indexed, byName = {}, {}
    for index, name in ipairs(Pollination.cropNames) do
        local fruit = { name = name, beeYieldBonusPercentage = 0 }
        indexed[index], byName[name] = fruit, fruit
    end
    local env = setmetatable({
        source = noop, print = noop, Class = function() return {} end,
        Mission00 = {}, FSBaseMission = {}, HelpLineManager = {}, FSDensityMapUtil = {},
        FruitType = { UNKNOWN = 0 }, KeyValueInfoHUDBox = { COLOR = { TEXT_DEFAULT = 1 } },
        g_farmlandManager = {
            getFarmlandIdAtWorldPosition = function() return not options.offField and 1 or nil end,
            getFarmlandById = function() return field end,
            getOwnerIdAtWorldPosition = function() return 1 end
        },
        g_fruitTypeManager = {
            getFruitTypeByName = function(_, name) return byName[name] end,
            getFruitTypeByIndex = function(_, index) return indexed[index] end
        },
        Utils = {
            prependedFunction = function(_, callback) return callback end,
            appendedFunction = noop, overwrittenFunction = noop
        },
        ColonySimulation = { loadConfig = noop },
        FillTypePatcher = { patchBasePrice = noop },
        StoreItemPatcher = { patchItems = noop },
        SpecializationPatcher = { patchPlacablesWithNewSpec = noop, installSpecializations = noop }
    }, { __index = _G })
    for _, sourceFile in ipairs({ 'beehivesystemextended', 'fruittypepatcher', 'harvest' }) do
        assert(loadfile('src/' .. sourceFile .. '.lua', 't', env))()
    end
    env.BeehiveSystemExtended.new = function(mission, patchMeta)
        return setmetatable({
            mission = mission,
            beehivePatchMeta = patchMeta,
            beehivesSortedRadius = options.hives or {},
            LAST_FRUIT_INDEX_BY_FIELDID = {},
            OVER_POPULATION_INDEX_BY_FIELDID = {},
            lastFieldUpdateCache = 0
        }, { __index = env.BeehiveSystemExtended })
    end
    assert(loadfile('src/main.lua', 't', env))()
    local mission = {
        player = { farmId = 1, baseInformation = { lastPositionX = 0, lastPositionZ = 0 } },
        environment = { timeUpdateTime = 0 }
    }
    env.g_currentMission = mission
    env.Mission00.load(mission)

    return {
        system = mission.beehiveSystem,
        recordHarvest = function(fruitIndex, pixels)
            return env.Harvest.cutFruitArea(fruitIndex, function() return pixels, 12 end, 0, 0)
        end,
        hudBonus = function(fruitIndex)
            local info = {}
            mission.beehiveSystem.fieldUpdateCache = fruitIndex
            mission.beehiveSystem:updateFieldInfoDisplayBeeBonus(info, 0, 0)
            return info.beeHiveYieldBonusAtPlayerPosition
        end
    }
end

return Pollination
