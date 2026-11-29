-- addon/Forte_Hunter/tests/test_rapid_killing.lua
-- The Marksmanship talent proc Rapid Killing (2026-11-29): a kill grants a 20 s
-- self buff with ONE charge that the next Aimed Shot / Arcane Shot / Serpent
-- Sting spends. It is a `buffs`-group row of tools/spell_lists/hunter.json,
-- pinned to the duration-carrying buff row (the name is also the bare talent
-- row and a value-less Family-3 aura), fed `noTarget` (a self window).
--
-- Data law only (the generated file is the subject; nothing here hand-types a
-- spell the data does not hold). The Timer side -- registry kind, aura
-- adoption, the display filters, the retire-on-spend -- is
-- Forte_Timer/tests/test_rapid_killing.lua.
--
-- Hunter.lua is loaded by test_00_class_data.lua's LoadClassAddOn.

local FX = ForteXorcist

local function dataRow(name)
    for _, sp in pairs(FX.Data.Hunter) do
        if type(sp) == "table" and sp.name == name then return sp end
    end
    return nil
end

test("Rapid Killing is a generated Hunter row: 20 s, self window", function()
    local row = dataRow("Rapid Killing")
    assertNotNil(row, "no Rapid Killing row in the generated Hunter data")
    assertEquals(20000, row.durationMs)
    assertEquals(true, row.noTarget, "a self buff: one row keyed 'none'")
    -- No cooldown: the proc is a window, never a Cooldown-panel bar.
    assertNil(row.cooldownMs)
    assertNil(row.gcdMs)
    -- One charge, not a stack cap: the data states no maxStack (a cap of 1
    -- is "does not stack"; the Timer's stack tag wants a number above 1).
    assertNil(row.maxStack)
    assertEquals(row.id, FX.Data.HunterByName["Rapid Killing"])
end)

test("the pin lands on the 20 s buff row, not a shadow row of the name", function()
    -- The name has three mythicsim rows: the talent (no duration), the buff
    -- (20 s) and a value-less Family-3 aura. The pick is the buff row.
    local row = dataRow("Rapid Killing")
    assertNotNil(row)
    assertEquals(415407, row.id)
    local same = 0
    for _, sp in pairs(FX.Data.Hunter) do
        if type(sp) == "table" and sp.name == "Rapid Killing" then
            same = same + 1
        end
    end
    assertEquals(1, same, "exactly one row carries the name")
end)

test("the new row does not leak into the Cooldown list", function()
    -- Forte_Cooldown tracks rows with a cooldown; a pure window has none.
    local E = FX.Cooldown and FX.Cooldown.Engine
    if E and E.entries then
        assertNil(E.entries["Rapid Killing"])
    end
    assertNil(dataRow("Rapid Killing").cooldownMs)
end)
