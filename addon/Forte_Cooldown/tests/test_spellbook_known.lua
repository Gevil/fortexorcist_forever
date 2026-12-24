-- addon/Forte_Cooldown/tests/test_spellbook_known.lua
-- GitHub issue #5 ("Priest cooldown", build 71542): "0 spells known", a Priest's
-- cooldown bar empty although the Spell Timer saw his casts. The generated data
-- carries only the TOP rank of each spell (Fade 10942, the level-60 rank), so
-- below it every id test answers no; the name test did not save him either.
-- The spellbook lists the rank the character HAS, and now decides.
--
-- The stubbed client is the reporter's shape: IsPlayerSpell says no to every
-- data id and a by-name spell lookup answers nothing; only the spellbook (and
-- the by-id lookup of the cast rank) knows Fade.
local FX = ForteXorcist
local M = FX.Cooldown.Module
local Engine = FX.Cooldown.Engine

FX.LoadClassAddOn("PRIEST")

local FADE_R2 = 9579 -- a lower Fade rank, deliberately absent from the data

local function item(name, id, kind, offSpec)
    return { itemType = kind or Enum.SpellBookItemType.Spell, name = name,
        spellID = id, isOffSpec = offSpec or false }
end

--- One skill line holding `items`, the shape of C_SpellBook's enumeration.
local function book(items)
    return {
        GetNumSpellBookSkillLines = function() return 1 end,
        GetSpellBookSkillLineInfo = function()
            return { itemIndexOffset = 0, numSpellBookItems = #items }
        end,
        GetSpellBookItemInfo = function(slot) return items[slot] end,
    }
end

--- Run `body` against the reporter's client; every global is handed back.
local function reporterClient(items, body)
    local savedBook, savedIPS = _G.C_SpellBook, _G.IsPlayerSpell
    local savedInfo, savedClass = C_Spell.GetSpellInfo, FX._playerClass
    local savedCharges = FX.Compat.GetSpellCharges
    local keys = {}
    _G.C_SpellBook = book(items)
    _G.IsPlayerSpell = function() return false end
    C_Spell.GetSpellInfo = function(spell)
        if spell == FADE_R2 then return { name = "Fade", spellID = FADE_R2 } end
        return nil
    end
    FX.Compat.GetSpellCharges = function(key) keys[#keys + 1] = key end
    FX._playerClass = "PRIEST"
    FX.Compat.ForgetSpellBook()
    local ok, err = pcall(body, keys)
    _G.C_SpellBook, _G.IsPlayerSpell = savedBook, savedIPS
    C_Spell.GetSpellInfo, FX._playerClass = savedInfo, savedClass
    FX.Compat.GetSpellCharges = savedCharges
    FX.Compat.ForgetSpellBook()
    M:Rebuild()
    if not ok then error(err, 0) end
end

local ITEMS = {
    item("Fade", FADE_R2),
    item("Psychic Scream", 8122, Enum.SpellBookItemType.FutureSpell),
    item("Mind Blast", 8092, nil, true),
}

test("issue #5: a lower rank in the spellbook is a known spell and tracks its cooldown", function()
    reporterClient(ITEMS, function(keys)
        M:Rebuild()
        assertNotNil(Engine.tracked["Fade"], "Fade is learned (rank 2), so tracked")
        assertNil(Engine.tracked["Psychic Scream"], "a greyed future spell is not learned")
        assertNil(Engine.tracked["Mind Blast"], "an off-spec entry is not learned")
        -- the reads use the learned rank's id when the name resolves to nothing
        local sawID = false
        for i = 1, #keys do if keys[i] == FADE_R2 then sawID = true end end
        assertTrue(sawID, "the charge sweep read Fade by the book's id")
        M:RecordCastEvent(FADE_R2, true)
        assertNotNil(Engine.entries["Fade"], "casting rank 2 puts Fade on the bar")
    end)
end)

test("SPELLS_CHANGED drops the cached spellbook", function()
    local items = { item("Fade", FADE_R2) }
    reporterClient(items, function()
        assertEquals(FADE_R2, FX.Compat.SpellBookID("Fade"))
        items[1] = item("Fade", 9592)
        assertEquals(FADE_R2, FX.Compat.SpellBookID("Fade"), "cached between events")
        local handler = FX._bootstrapFrame:GetScript("OnEvent")
        handler(FX._bootstrapFrame, "SPELLS_CHANGED")
        assertEquals(9592, FX.Compat.SpellBookID("Fade"), "a fresh scan after the event")
    end)
end)

test("an empty spellbook (login) is not cached and knows nothing", function()
    local items = {}
    reporterClient(items, function()
        assertNil(FX.Compat.SpellBookID("Fade"))
        items[1] = item("Fade", FADE_R2)
        assertEquals(FADE_R2, FX.Compat.SpellBookID("Fade"), "filled later without an event")
    end)
end)
