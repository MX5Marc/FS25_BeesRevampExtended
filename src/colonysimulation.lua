-- Shared nectar and honey calculations. Rates are unscaled until the engine
-- adapter applies its time adjustment to the nectar balance.
ColonySimulation = {}

local defaults = {
    nectarPerFlightMl = 0.05,
    flightsPerHour = 2.0,
    flyingBeeFraction = 0.66,
    daytimeHouseBeeFraction = 0.34,
    legacyConsumptionPerBeePerMonth = 0.000453,
    nectarLitresPerHoneyLitre = 3.0
}

local settings = defaults

local function configure(readNumber)
    settings = {}
    for name, default in pairs(defaults) do
        local value = readNumber(name, default)
        local valid = type(value) == 'number' and value >= 0 and value < math.huge
        if name == 'nectarLitresPerHoneyLitre' then
            valid = valid and value > 0
        elseif name == 'flyingBeeFraction' or name == 'daytimeHouseBeeFraction' then
            valid = valid and value <= 1
        end
        settings[name] = valid and value or default
    end
end

function ColonySimulation.loadConfig(filename)
    local schema = XMLSchema.new('colonySimulation')
    for name in pairs(defaults) do
        schema:register(XMLValueType.FLOAT, 'colonySimulation#' .. name, name)
    end
    local xml = XMLFile.load('colonySimulation', filename, schema)
    if xml == nil then
        settings = defaults
        return
    end
    configure(function(name, default)
        return xml:getValue('colonySimulation#' .. name, default)
    end)
    xml:delete()
end

function ColonySimulation.collectionRate(population)
    return (population * settings.flyingBeeFraction * settings.nectarPerFlightMl * settings.flightsPerHour) / 1000
end

function ColonySimulation.consumptionRate(population)
    return ((math.max(0, population) * settings.legacyConsumptionPerBeePerMonth) / settings.nectarLitresPerHoneyLitre) / 24
end

function ColonySimulation.convert(population, reserveLitres, timeAdjustment, isSunOn)
    local houseBees = population
    if isSunOn ~= false then
        houseBees = population * settings.daytimeHouseBeeFraction
    end
    local capacity = (houseBees * settings.nectarPerFlightMl) / 1000
    local rate = math.min(capacity, reserveLitres / timeAdjustment)
    local honeyLitres = (rate * timeAdjustment) / settings.nectarLitresPerHoneyLitre
    return rate, honeyLitres
end
