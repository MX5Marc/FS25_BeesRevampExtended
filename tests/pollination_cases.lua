local Pollination = require('tests.pollination')

return function(test, near)
    local states = BeeCare.STATES
    local hive = Pollination.hive

    test('F01 crop bonuses scale by eligible hive units and cap at saturation', function()
        local fixture = Pollination.new({ hives = {
            hive(3, 20000, states.ECONOMIC_HIVE, 1),
            hive(9, 20000, states.YOUNG_HIVE, 1),
            hive(9, 20000, states.DEAD, 1),
            hive(9, 0, states.ECONOMIC_HIVE, 1),
            hive(9, 20000, states.ECONOMIC_HIVE, 0)
        } })
        local system = fixture.system
        near('eligible hive units', system:getBeehiveInfluenceHiveCountAt(0, 0), 3)
        fixture.recordHarvest(1, 1)
        near('canola at half the target density', fixture.hudBonus(1), 0.15)
        fixture.recordHarvest(2, 1)
        near('sunflowers at three eighths of target density', fixture.hudBonus(2), 0.30)

        system.beehivesSortedRadius[1] = hive(24, 20000, states.ECONOMIC_HIVE, 1)
        near('sunflower maximum bonus at high density', fixture.hudBonus(2), 0.8)
        near('diagnostic excess above the 125 percent marker', system.OVER_POPULATION_INDEX_BY_FIELDID[1], 1.75)
        fixture.recordHarvest(1, 1)
        near('canola maximum bonus at high density', fixture.hudBonus(1), 0.3)
    end)

    test('F02 harvest tracking only records positive-area harvests at a known field', function()
        local fixture = Pollination.new({ hives = { hive(3, 20000, states.ECONOMIC_HIVE, 1) } })
        near('no cached crop before harvest', fixture.system:getBeehiveInfluenceFactorAt(0, 0), 0)
        local pixels, total = fixture.recordHarvest(1, 4)
        near('harvest result is returned to the caller', pixels, 4)
        near('secondary harvest result is returned', total, 12)
        fixture.recordHarvest(2, 0)
        near('empty harvest retained the previous crop', fixture.system.LAST_FRUIT_INDEX_BY_FIELDID[1], 1)
        fixture.recordHarvest(3, 1)
        near('potato has no bonus', fixture.hudBonus(3), 0)
        fixture.recordHarvest(4, 1)
        near('unconfigured crop has no bonus', fixture.hudBonus(4), 0)
        local offField = Pollination.new({ offField = true })
        offField.recordHarvest(1, 1)
        assert(next(offField.system.LAST_FRUIT_INDEX_BY_FIELDID) == nil, 'off-field harvest was cached')
    end)

    test('F03 hectare area takes precedence over the large-value fallback', function()
        for _, case in ipairs({
            { field = { areaInHa = 2, totalFieldArea = 50000 }, expected = 0.5 },
            { field = { totalFieldArea = 20000 }, expected = 0.5 },
            { field = { totalFieldArea = 2 }, expected = 0.5 },
            { field = { areaInHa = 0, totalFieldArea = 20000 }, expected = 0 },
            { field = {}, expected = 0 }
        }) do
            local fixture = Pollination.new({
                field = case.field, hives = { hive(3, 20000, states.ECONOMIC_HIVE, 1) }
            })
            fixture.recordHarvest(1, 1)
            near('canola influence factor', fixture.system:getBeehiveInfluenceFactorAt(0, 0), case.expected)
        end
    end)

    test('F04 the current area heuristic also rescales explicit hectares above the threshold', function()
        for _, case in ipairs({
            { field = { areaInHa = 1000 }, expected = 1 / 3000 },
            { field = { areaInHa = 2000 }, expected = 1 },
            { field = { totalFieldArea = 2000 }, expected = 1 }
        }) do
            local fixture = Pollination.new({
                field = case.field, hives = { hive(1, 20000, states.ECONOMIC_HIVE, 1) }
            })
            fixture.recordHarvest(1, 1)
            near('current large-field influence', fixture.system:getBeehiveInfluenceFactorAt(0, 0), case.expected)
        end
    end)
end
