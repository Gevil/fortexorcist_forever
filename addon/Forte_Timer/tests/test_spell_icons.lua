-- addon/Forte_Timer/tests/test_spell_icons.lua
-- CurseForge report (Paladin, ForteXorcist 1.0.0): spell icons missing. The
-- Spell Timer row icon was a name-only C_Spell.GetSpellTexture read cached
-- as `false` for the row's lifetime, leaving the base slot empty. Now the
-- shared FX.Compat.SpellIcon chain (name, info, the Registry row's data id),
-- the question-mark placeholder for an unanswered row, and a retry at most
-- once per second per row. Driven through the real Module:Draw with an
-- injected C_Spell stub and an injected clock.

local FX = ForteXorcist
local M = FX.Timer.Module
local Rows = FX.Timer.Rows
local Casts = FX.Timer.Casts
local D = FX.Timer.Display
local Registry = FX.Timer.Registry
local QM = FX.Compat.QUESTION_ICON

local realC, realSecret = _G.C_Spell, _G.issecretvalue
local realGetTime = _G.GetTime
local SECRET = {}

local function slotOf(row)
    for s = 1, #D.rows do
        if D.rows[s]._row == row then return D.rows[s] end
    end
end

local function scenario(tex, info, body)
    if not M.options then M:OnEnable() end
    local o = M.options
    o.enable, o.hide = true, false
    if not D.anchor:IsShown() then D.anchor:Show() end
    local savedRows, savedCasts = Rows.options, Casts.options
    Rows.options, Casts.options = o, o
    local calls = { tex = 0, info = 0 }
    _G.issecretvalue = function(v)
        return v == SECRET or (realSecret ~= nil and realSecret(v)) or false
    end
    _G.C_Spell = setmetatable({
        GetSpellTexture = function(key)
            calls.tex = calls.tex + 1
            local v = tex[key]
            if type(v) == "table" and v.raise then error("sealed") end
            return v
        end,
        GetSpellInfo = function(key)
            calls.info = calls.info + 1
            local v = info[key]
            if type(v) == "table" and v.raise then error("sealed") end
            return v
        end,
    }, { __index = realC })
    local now = realGetTime()
    local function at(t)
        now = t
        _G.GetTime = function() return now end
        Casts.now = function() return now end
    end
    -- An INTEGER base: `base + 1 - base` is exactly 1.0 in floating point. With
    -- the raw (fractional, ~1e6) GetTime() the difference can come out
    -- 0.9999999 and fall under the 1 s retry throttle (seen once in the gate).
    local base = math.floor(realGetTime())
    at(base)
    Rows:Clear()
    local ok, err = pcall(body, at, calls, base)
    Rows:Clear()
    _G.C_Spell, _G.issecretvalue, _G.GetTime = realC, realSecret, realGetTime
    Casts.now = nil
    Rows.options, Casts.options = savedRows, savedCasts
    assertEquals("ok", ok and "ok" or tostring(err))
end

local ENTRY = "ZzTimerIcon"
local ID = 987500
local function withEntry(body)
    local saved = Registry.entries[ENTRY]
    Registry.entries[ENTRY] = { name = ENTRY, kind = "TargetDebuff", duration = 30,
        dataId = ID }
    local ok, err = pcall(body)
    Registry.entries[ENTRY] = saved
    assertEquals("ok", ok and "ok" or tostring(err))
end

local rawScenario = scenario
scenario = function(tex, info, body)
    withEntry(function() rawScenario(tex, info, body) end)
end

-- The sim normalises a texture path to its fileID on read-back: compare
-- against the placeholder as the frame itself reads it.
local probe
local function qmTexture()
    probe = probe or UIParent:CreateTexture()
    probe:SetTexture(QM)
    return probe:GetTexture()
end

local function seed(base, name)
    local started = base - 0.75
    local row = Rows:InsertFromCast(name, "Dummy-1", 30, started, started, 1,
        "TargetDebuff")
    assertNotNil(row)
    return row
end

test("a row whose name lookup is nil takes the Registry data id's icon", function()
    local id = ID
    scenario({ [id] = 5001 }, {}, function(at, calls, base)
        local row = seed(base, ENTRY)
        M:Draw()
        local r = slotOf(row)
        assertNotNil(r)
        assertEquals(5001, r.icon._tex:GetTexture())
        assertEquals(5001, row._iconTex)
    end)
end)

test("an unanswered row shows the question mark and retries once per second", function()
    local id = ID
    local tex = {}
    scenario(tex, {}, function(at, calls, base)
        local row = seed(base, ENTRY)
        M:Draw()
        local r = slotOf(row)
        assertEquals(qmTexture(), r.icon._tex:GetTexture(), "never an empty base slot")
        assertFalse(row._iconTex and true or false)
        local reads = calls.tex
        at(base + 0.4)
        M:Draw()
        assertEquals(reads, calls.tex, "no read inside the throttle")
        tex[id] = 5002
        at(base + 1)
        M:Draw()
        assertEquals(5002, r.icon._tex:GetTexture(), "the retry swapped the real icon in")
        assertEquals(5002, row._iconTex)
        reads = calls.tex
        at(base + 3)
        M:Draw()
        assertEquals(reads, calls.tex, "an answered row is never read again")
    end)
end)

test("a hawk slot row (`Summon Hawk 2`) takes the base spell's icon", function()
    -- Owner report 2026-12-06: the Summon Hawk rows are named `<spell> <slot>`,
    -- which is no spell, so the icon stayed a question mark / empty.
    scenario({ ["Summon Hawk"] = 5003 }, {}, function(at, calls, base)
        local row = Rows:InsertFromCast("Summon Hawk 2", "none", 18, base - 0.75,
            base - 0.75, 1, "SelfBuff")
        assertNotNil(row)
        M:Draw()
        local r = slotOf(row)
        assertNotNil(r)
        assertEquals(5003, r.icon._tex:GetTexture())
        assertEquals(5003, row._iconTex)
    end)
end)

test("a raising or secret answer falls through and the draw never raises", function()
    local id = ID
    scenario({ [ENTRY] = { raise = true }, [id] = SECRET },
        { [ENTRY] = SECRET, [id] = { iconID = SECRET, originalIconID = 5003 } },
        function(at, calls, base)
            local row = seed(base, ENTRY)
            M:Draw()
            assertEquals(5003, slotOf(row).icon._tex:GetTexture())
        end)
end)
