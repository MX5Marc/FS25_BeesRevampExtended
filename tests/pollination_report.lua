local Pollination = require('tests.pollination')

local area = tonumber(arg[1] or '2')
assert(area and area > 0 and area < math.huge, 'area must be a finite positive number of hectares')
assert(not arg[2], 'usage: lua tests/pollination_report.lua [area_in_hectares]')

print('crop,fixture_area_ha,eligible_hive_units,target_hive_units_per_ha,influence_factor,displayed_yield_bonus_pct,excess_density_factor')
for index, name in ipairs(Pollination.cropNames) do
    for _, units in ipairs({ 0, 1, 3, 4, 6, 8, 12, 24 }) do
        local fixture = Pollination.new({
            field = { areaInHa = area },
            hives = units > 0 and { Pollination.hive(units, 20000, BeeCare.STATES.ECONOMIC_HIVE, 1) } or {}
        })
        fixture.recordHarvest(index, 1)
        local system = fixture.system
        local factor = system:getBeehiveInfluenceFactorAt(0, 0)
        local bonus = fixture.hudBonus(index)
        local target = system:getYieldBonusByFruitName(name).hivesPerHa
        print(string.format('%s,%.6f,%d,%.6f,%.6f,%.6f,%.6f',
            name, area, system:getBeehiveInfluenceHiveCountAt(0, 0), target, factor, bonus * 100,
            system.OVER_POPULATION_INDEX_BY_FIELDID[1] or 0))
    end
end
