local Fixture = require('tests.hive_fixture')

local function outputSystem(isServer, hives)
    local spawners = {}
    local base = {
        getFarmBeehivePalletSpawner = function(_, farmId) return spawners[farmId] end
    }
    local env = setmetatable({
        BeehiveSystem = base,
        Class = function(class, parent)
            class.superClass = function() return parent end
            return {}
        end
    }, { __index = _G })
    assert(loadfile('src/beehivesystemextended.lua', 't', env))()
    local system = setmetatable({
        mission = { getIsServer = function() return isServer end },
        beehivesSortedRadius = hives
    }, { __index = env.BeehiveSystemExtended })
    local function addSpawner(farmId)
        local spawner = {
            fill = 0,
            calls = 0,
            addFillLevel = function(self, amount)
                self.fill = self.fill + amount
                self.calls = self.calls + 1
            end
        }
        spawners[farmId] = spawner
        return spawner
    end
    return system, addSpawner
end

local function hiveForFarm(farmId, nectar, state, winter)
    local hive = Fixture.new({ nectar = nectar, state = state })
    hive.getOwnerFarmId = function() return farmId end
    hive.getHoneyAmountToSpawn = function(self)
        Fixture.setHour(self, 5, winter == true, true, 20, false)
        return PlaceableBeehiveExtended.getHoneyAmountToSpawn(self)
    end
    return hive
end

return function(test, near)
    test('O01 honey output routes to each owning farm and respects a farm-only update', function()
        local first = hiveForFarm(1, 0.003)
        local second = hiveForFarm(1, 0.006)
        local neighbour = hiveForFarm(2, 0.009)
        local system, addSpawner = outputSystem(true, { first, neighbour, second })
        local farmOne, farmTwo = addSpawner(1), addSpawner(2)
        system:updateBeehivesOutput(1)
        near('farm 1 receives both of its hives', farmOne.fill, 0.003)
        near('farm 2 spawner is not called by the farm 1 update', farmTwo.calls, 0)
        near('farm 2 hive retains nectar', neighbour.spec_beehiveextended.nectar, 0.009)
        near('farm 1 first hive nectar debit', first.spec_beehiveextended.nectar, 0)
        near('farm 1 second hive nectar debit', second.spec_beehiveextended.nectar, 0)

        system:updateBeehivesOutput()
        near('no duplicate output from depleted hives', farmOne.fill, 0.003)
        near('farm 2 receives its output on the full update', farmTwo.fill, 0.003)
        near('farm 2 hive nectar debit', neighbour.spec_beehiveextended.nectar, 0)
    end)

    test('O02 a missing spawner defers conversion until the next eligible update', function()
        local hive = hiveForFarm(7, 0.006)
        local system, addSpawner = outputSystem(true, { hive })
        system:updateBeehivesOutput(7)
        near('nectar retained with no destination', hive.spec_beehiveextended.nectar, 0.006)
        local spawner = addSpawner(7)
        system:updateBeehivesOutput(7)
        near('deferred nectar converts when a destination exists', spawner.fill, 0.002)
        near('deferred nectar is debited once', hive.spec_beehiveextended.nectar, 0)
    end)

    test('O03 output updates on a client do not touch honey or nectar', function()
        local hive = hiveForFarm(1, 0.006)
        local system, addSpawner = outputSystem(false, { hive })
        local spawner = addSpawner(1)
        system:updateBeehivesOutput()
        near('client did not call the spawner', spawner.calls, 0)
        near('client did not debit reserves', hive.spec_beehiveextended.nectar, 0.006)
    end)

    test('O04 winter, young and dead hives cannot create pallet output', function()
        local hives = {
            hiveForFarm(1, 0.006, BeeCare.STATES.ECONOMIC_HIVE, true),
            hiveForFarm(1, 0.006, BeeCare.STATES.YOUNG_HIVE),
            hiveForFarm(1, 0.006, BeeCare.STATES.DEAD)
        }
        local system, addSpawner = outputSystem(true, hives)
        local spawner = addSpawner(1)
        system:updateBeehivesOutput(1)
        near('no honey credited', spawner.fill, 0)
        for _, hive in ipairs(hives) do
            near('no nectar debited', hive.spec_beehiveextended.nectar, 0.006)
        end
    end)
end
