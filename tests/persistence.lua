local Fixture = require('tests.hive_fixture')
local Hive = PlaceableBeehiveExtended
local Care = BeeCare

local function xmlFixture()
    local values = {}
    local xml = {}
    local function register(valueType, luaType)
        xml['set' .. valueType] = function(_, key, value)
            assert(type(value) == luaType, 'invalid XML value at ' .. key)
            values[key] = value
        end
        xml['get' .. valueType] = function(_, key, default)
            if values[key] ~= nil then return values[key] end
            return default
        end
    end
    register('Int', 'number')
    register('Float', 'number')
    register('Bool', 'boolean')
    register('Value', 'string')
    return xml
end

local function serverHive()
    local hive = Fixture.new({ bees = 15001, nectar = 2.375 })
    local care = hive.spec_beecare
    care.placedDay = 'Y1M1D0'
    care.lastOxucare = 'Y0M10D0'
    care.swarmed = true
    care.monthlyPressureCheck = true
    return hive
end

local function assertState(actual, expected)
    for _, key in ipairs({
        'bees', 'state', 'placedDay', 'lastOxucare', 'swarmed', 'swarmPressure', 'monthlyPressureCheck'
    }) do
        assert(actual.spec_beecare[key] == expected.spec_beecare[key], 'colony state differs at ' .. key)
    end
    assert(actual.spec_beehiveextended.nectar == expected.spec_beehiveextended.nectar, 'nectar differs after restore')
end

local function withTypedStreams(run)
    local original = {}
    for _, valueType in ipairs({ 'UInt16', 'UInt8', 'String', 'Bool', 'Float32' }) do
        local writeName, readName = 'streamWrite' .. valueType, 'streamRead' .. valueType
        original[writeName] = rawget(_G, writeName) or false
        original[readName] = rawget(_G, readName) or false
        _G[writeName] = function(stream, value)
            if valueType == 'Float32' then
                value = string.unpack('<f', string.pack('<f', value))
            end
            stream[#stream + 1] = { type = valueType, value = value }
        end
        _G[readName] = function(stream)
            stream.readCount = (stream.readCount or 0) + 1
            local item = stream[stream.readCount]
            assert(item and item.type == valueType, 'wrong stream type at position ' .. stream.readCount)
            return item.value
        end
    end
    local ok, message = xpcall(run, debug.traceback)
    for name, value in pairs(original) do
        _G[name] = value or nil
    end
    if not ok then error(message, 0) end
end

return function(test)
    test('P01 save and reload preserve existing nectar and colony fields', function()
        local source = serverHive()
        local target = Fixture.new({})
        local xml = xmlFixture()
        Care.saveToXMLFile(source, xml, 'care')
        Hive.saveToXMLFile(source, xml, 'nectar')
        Care.loadFromXMLFile(target, xml, 'care')
        Hive.loadFromXMLFile(target, xml, 'nectar')
        assertState(target, source)
        assert(target.spec_beehiveextended.infoTableNectar.text == '2.38', 'nectar display was not refreshed')
    end)

    test('P02 old saves keep defaults for missing fields and repair overdue young hives', function()
        local hive = Fixture.new({ state = Care.STATES.YOUNG_HIVE })
        local xml = xmlFixture()
        xml:setValue('care#placedDay', 'Y1M1D0')
        xml:setBool('care#swarmPressure', true)
        Fixture.setHour(hive, 6, false, true, 20, false)
        Care.loadFromXMLFile(hive, xml, 'care')
        Hive.loadFromXMLFile(hive, xml, 'nectar')
        local care = hive.spec_beecare
        assert(care.state == Care.STATES.YOUNG_HIVE, 'a five-period-old hive matured early')
        assert(care.bees == Care.DEFAULT_BEE_VALUE and not care.monthlyPressureCheck, 'missing fields lost defaults')
        assert(hive.spec_beehiveextended.nectar == 0, 'missing nectar changed the initial balance')

        Fixture.setHour(hive, 7, false, true, 20, false)
        Care.loadFromXMLFile(hive, xml, 'care')
        assert(care.state == Care.STATES.ECONOMIC_HIVE, 'the overdue young hive was not repaired')
        assert(care.bees >= Care.DEFAULT_BEE_VALUE and care.bees <= Care.DEFAULT_BEE_VALUE_MAX, 'repaired population is outside the existing range')
        assert(not care.swarmPressure, 'maturation retained stale swarm pressure')
    end)

    test('P03 initial and update streams preserve client nectar and colony state', function()
        local source = serverHive()
        local target = Fixture.new({ isServer = false })
        local sender = { getIsServer = function() return true end }
        local receiver = { getIsServer = function() return false end }
        withTypedStreams(function()
            local initial = {}
            Care.onWriteStream(source, initial, receiver)
            Hive.onWriteStream(source, initial, receiver)
            Care.onReadStream(target, initial, sender)
            Hive.onReadStream(target, initial, sender)
            assert(initial.readCount == #initial and #initial == 8, 'unexpected initial stream field count')
            assertState(target, source)

            source.spec_beecare.bees = 7500
            source.spec_beecare.swarmPressure = true
            source.spec_beehiveextended.nectar = 0.0625
            local update = {}
            Care.onWriteUpdateStream(source, update, receiver, 1)
            Hive.onWriteUpdateStream(source, update, receiver, 1)
            Care.onReadUpdateStream(target, update, 0, sender)
            Hive.onReadUpdateStream(target, update, sender)
            assert(update.readCount == #update and #update == 8, 'unexpected update stream field count')
            assertState(target, source)
        end)
    end)

    test('P04 saving and reloading mid-period reproduces the rest of the simulation', function()
        local uninterrupted = serverHive()
        local resumed = Fixture.new({})
        local honeyAfterSave = 0
        local resumedHoney = 0
        local function tick(hive, hour)
            local hourOfDay = hour % 24
            local daylight = hourOfDay >= 6 and hourOfDay < 18
            Fixture.setHour(hive, 5, false, daylight, 20, hour >= 48 and hour < 72)
            Hive.onHourChanged(hive)
            return Hive.getHoneyAmountToSpawn(hive)
        end

        for hour = 0, 58 do
            tick(uninterrupted, hour)
        end
        local xml = xmlFixture()
        Care.saveToXMLFile(uninterrupted, xml, 'care')
        Hive.saveToXMLFile(uninterrupted, xml, 'nectar')
        Fixture.setHour(resumed, 5, false, true, 20, true)
        Care.loadFromXMLFile(resumed, xml, 'care')
        Hive.loadFromXMLFile(resumed, xml, 'nectar')
        for hour = 59, 119 do
            honeyAfterSave = honeyAfterSave + tick(uninterrupted, hour)
            resumedHoney = resumedHoney + tick(resumed, hour)
        end
        assert(honeyAfterSave > 0, 'scenario must exercise honey output after reload')
        assert(honeyAfterSave == resumedHoney, 'honey output differed after reload')
        assertState(resumed, uninterrupted)
    end)

    test('P05 a late join and an existing client converge on the same rounded nectar balance', function()
        local source = serverHive()
        local existing = Fixture.new({ isServer = false })
        local lateJoin = Fixture.new({ isServer = false })
        local sender = { getIsServer = function() return true end }
        local receiver = { getIsServer = function() return false end }

        local function initialSnapshot(target)
            local stream = {}
            Care.onWriteStream(source, stream, receiver)
            Hive.onWriteStream(source, stream, receiver)
            Care.onReadStream(target, stream, sender)
            Hive.onReadStream(target, stream, sender)
        end

        local function updateSnapshot(target)
            local stream = {}
            Care.onWriteUpdateStream(source, stream, receiver, 1)
            Hive.onWriteUpdateStream(source, stream, receiver, 1)
            Care.onReadUpdateStream(target, stream, 0, sender)
            Hive.onReadUpdateStream(target, stream, sender)
        end

        withTypedStreams(function()
            initialSnapshot(existing)
            assertState(existing, source)
            source.spec_beehiveextended.nectar = 0.1
            source.spec_beecare.swarmPressure = true
            updateSnapshot(existing)
            initialSnapshot(lateJoin)
            assertState(lateJoin, existing)
            local rounded = existing.spec_beehiveextended.nectar
            assert(rounded == 0.10000000149011612, 'expected the Float32 representation of 0.1 L')
            assert(source.spec_beehiveextended.nectar == 0.1, 'sending the state changed the server reserve')
            assert(lateJoin.spec_beehiveextended.infoTableNectar.text == '0.10', 'late-join nectar display differs')

            source.spec_beehiveextended.nectar = 0
            source.spec_beecare.bees = 0
            source.spec_beecare.state = Care.STATES.DEAD
            source.spec_beecare.swarmPressure = false
            for _, target in ipairs({ existing, lateJoin }) do
                updateSnapshot(target)
                assertState(target, source)
                assert(target.spec_beehiveextended.infoTableNectar.text == '0.00', 'depleted nectar display was not refreshed')
            end
        end)
    end)
end
