-- addon/Forte_Core/tests/test_spell_icon.lua
-- FX.Compat.SpellIcon(name, dataId): the shared spell-icon chain.
-- CurseForge report (Paladin, ForteXorcist 1.0.0): the bar resolved icons by
-- NAME only and left blank slots. The chain: (a) GetSpellTexture(name),
-- (b) GetSpellInfo(name).iconID/.originalIconID, (c) GetSpellTexture(dataId)
-- then GetSpellInfo(dataId), (d) nil. Every client read is pcall'd and runs
-- PlainOrNil; a raising / secret / empty answer is "no answer".

local FX = ForteXorcist
local Compat = FX.Compat

local realC, realSecret = _G.C_Spell, _G.issecretvalue
local SECRET = {}                       -- the secret sentinel of this file

local calls
--- Install a C_Spell stub. `tex[id]` / `info[id]` hold an answer, a table
--- `{ raise = true }` (the read raises) or SECRET.
local function stub(tex, info)
    calls = {}
    local function note(kind, key) calls[#calls + 1] = kind .. ":" .. tostring(key) end
    local function answer(map, key)
        local v = map[key]
        if type(v) == "table" and v.raise then error("sealed read") end
        return v
    end
    _G.issecretvalue = function(v)
        return v == SECRET or (realSecret ~= nil and realSecret(v)) or false
    end
    _G.C_Spell = setmetatable({
        GetSpellTexture = function(key)
            note("tex", key)
            local v = answer(tex, key)
            if type(v) == "table" and v.second then return nil, v.second end
            return v
        end,
        GetSpellInfo = function(key)
            note("info", key)
            return answer(info, key)
        end,
    }, { __index = realC })
end

local function restore()
    _G.C_Spell, _G.issecretvalue = realC, realSecret
end

local function run(body)
    local ok, err = pcall(body)
    restore()
    assertEquals("ok", ok and "ok" or tostring(err))
end

test("SpellIcon is a Compat function and the placeholder constant exists", function()
    assertEquals("function", type(Compat.SpellIcon))
    assertEquals("Interface\\Icons\\INV_Misc_QuestionMark", Compat.QUESTION_ICON)
end)

test("SpellIcon: the name texture wins and stops the chain", function()
    run(function()
        stub({ Smite = 111, [5] = 222 }, { Smite = { iconID = 333 } })
        local tex, how = Compat.SpellIcon("Smite", 5)
        assertEquals(111, tex)
        assertEquals("name", how)
        assertEquals(1, #calls, "one read, the chain stopped")
    end)
end)

test("SpellIcon: name texture nil -> GetSpellInfo(name).iconID, then originalIconID",
function()
    run(function()
        stub({}, { Smite = { iconID = 333, originalIconID = 444 } })
        local tex, how = Compat.SpellIcon("Smite", 5)
        assertEquals(333, tex)
        assertEquals("info", how)
        stub({}, { Smite = { originalIconID = 444 } })
        tex, how = Compat.SpellIcon("Smite", 5)
        assertEquals(444, tex, "originalIconID answers when iconID is absent")
        assertEquals("info", how)
    end)
end)

test("SpellIcon: the second GetSpellTexture return (originalIconID) answers", function()
    run(function()
        stub({ Smite = { second = 555 } }, {})
        local tex, how = Compat.SpellIcon("Smite")
        assertEquals(555, tex)
        assertEquals("name", how)
    end)
end)

test("SpellIcon: both name links nil -> the data id answers (texture, then info)",
function()
    run(function()
        stub({ [5] = 222 }, {})
        local tex, how = Compat.SpellIcon("Crusader Strike", 5)
        assertEquals(222, tex)
        assertEquals("id", how)
        stub({}, { [5] = { iconID = 666 } })
        tex, how = Compat.SpellIcon("Crusader Strike", 5)
        assertEquals(666, tex)
        assertEquals("id", how)
    end)
end)

test("SpellIcon: raising and secret answers fall through, never raise", function()
    run(function()
        -- name texture raises, name info is secret (the table), the id
        -- texture is a secret, the id info carries a secret iconID and a
        -- plain originalIconID: the last field answers.
        stub({ Smite = { raise = true }, [5] = SECRET },
            { Smite = SECRET, [5] = { iconID = SECRET, originalIconID = 777 } })
        local tex, how = Compat.SpellIcon("Smite", 5)
        assertEquals(777, tex)
        assertEquals("id", how)
        -- Everything raises: nil, no error.
        stub({ Smite = { raise = true }, [5] = { raise = true } },
            { Smite = { raise = true }, [5] = { raise = true } })
        tex, how = Compat.SpellIcon("Smite", 5)
        assertNil(tex)
        assertNil(how)
    end)
end)

test("SpellIcon: junk answers (0, empty string, boolean) are no answer", function()
    run(function()
        stub({ Smite = 0, [5] = "" }, { Smite = { iconID = false }, [5] = { iconID = 0 } })
        assertNil((Compat.SpellIcon("Smite", 5)))
        stub({ Smite = "Interface\\Icons\\X" }, {})
        assertEquals("Interface\\Icons\\X", (Compat.SpellIcon("Smite", 5)))
    end)
end)

test("SpellIcon: the id equal to the name is not read twice; no ids -> nil", function()
    run(function()
        stub({}, {})
        assertNil((Compat.SpellIcon(5, 5)))
        assertEquals(2, #calls, "texture + info for the one identifier")
        stub({}, {})
        assertNil((Compat.SpellIcon(nil, nil)))
        assertEquals(0, #calls)
    end)
end)

test("SpellIcon: a client without C_Spell answers nil", function()
    local saved = _G.C_Spell
    _G.C_Spell = nil
    local ok, tex = pcall(Compat.SpellIcon, "Smite", 5)
    _G.C_Spell = saved
    assertTrue(ok)
    assertNil(tex)
end)
