local Nutrition = require('tests.colony_nutrition')

-- Synthetic value for repeatable unit tests, not a biological calibration.
local nectarValue = 0.25

return function(test, near, monthLengths)
    test('N01 sufficient nectar covers all demand and preserves stored honey', function()
        local opening = { nectarLitres = 6, honeyKg = 3 }
        local closing, flow = Nutrition.consume(opening, 1, nectarValue)
        near('nectar debit', flow.nectarUsedLitres, 4)
        near('nectar remaining', closing.nectarLitres, 2)
        near('honey debit', flow.honeyUsedKg, 0)
        near('honey remaining', closing.honeyKg, 3)
        near('unmet demand', flow.unmetDemandEquivalentKg, 0)
        near('opening nectar left intact for replay', opening.nectarLitres, 6)

        local idle, idleFlow = Nutrition.consume(closing, 0, nectarValue)
        near('nectar with no demand', idle.nectarLitres, 2)
        near('honey with no demand', idle.honeyKg, 3)
        near('unmet demand with no demand', idleFlow.unmetDemandEquivalentKg, 0)
    end)

    test('N02 honey covers the partial demand left when nectar runs out in the same step', function()
        local closing, flow = Nutrition.consume({ nectarLitres = 2, honeyKg = 3 }, 1.25, nectarValue)
        near('nectar depleted', closing.nectarLitres, 0)
        near('demand covered by nectar', flow.nectarUsedEquivalentKg, 0.5)
        near('demand covered by honey', flow.honeyUsedKg, 0.75)
        near('remaining honey', closing.honeyKg, 2.25)
        near('unmet demand', flow.unmetDemandEquivalentKg, 0)
    end)

    test('N03 empty nectar and limited honey leave only the residual demand unmet', function()
        local closing, flow = Nutrition.consume({ nectarLitres = 0, honeyKg = 0.5 }, 1.5, nectarValue)
        near('nectar debit', flow.nectarUsedLitres, 0)
        near('honey debit', flow.honeyUsedKg, 0.5)
        near('remaining honey', closing.honeyKg, 0)
        near('unmet demand', flow.unmetDemandEquivalentKg, 1)

        local _, emptyFlow = Nutrition.consume(closing, 1.5, nectarValue)
        near('entire demand unmet once both stores are empty', emptyFlow.unmetDemandEquivalentKg, 1.5)
    end)

    test('N04 nectar and honey fallback reconcile across all tested month lengths', function()
        for _, days in ipairs(monthLengths) do
            local reserves = { nectarLitres = 4, honeyKg = 2 }
            local usedNectar, usedHoney, unmet = 0, 0, 0
            local stepDemand = 4 / days
            local label = days .. '-day month: '
            for _ = 1, days do
                local nextReserves, flow = Nutrition.consume(reserves, stepDemand, nectarValue)
                near(label .. 'nectar balance', nextReserves.nectarLitres + flow.nectarUsedLitres, reserves.nectarLitres)
                near(label .. 'honey balance', nextReserves.honeyKg + flow.honeyUsedKg, reserves.honeyKg)
                near(label .. 'step demand balance',
                    flow.nectarUsedEquivalentKg + flow.honeyUsedKg + flow.unmetDemandEquivalentKg, stepDemand)
                usedNectar = usedNectar + flow.nectarUsedLitres
                usedHoney = usedHoney + flow.honeyUsedKg
                unmet = unmet + flow.unmetDemandEquivalentKg
                reserves = nextReserves
            end
            near(label .. 'total nectar used in litres', usedNectar, 4)
            near(label .. 'total honey used in kg', usedHoney, 2)
            near(label .. 'total unmet demand in kg equivalent', unmet, 1)
        end
    end)
end
