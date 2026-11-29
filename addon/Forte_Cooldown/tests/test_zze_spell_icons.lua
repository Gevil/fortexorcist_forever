-- addon/Forte_Cooldown/tests/test_zze_spell_icons.lua
-- CurseForge report (Paladin, ForteXorcist 1.0.0): "the cooldown bar works
-- but SPELL ICONS ARE MISSING: empty slots". The bar resolved icons by NAME
-- only, once, at the name's first sighting (D:BindSlot); a nil left the slot
-- blank forever. Now: the shared FX.Compat.SpellIcon chain (name, info, data
-- id), the question-mark placeholder + `_texPending` for an unanswered slot,
-- a once-per-second retry in the full 10 Hz pass, and the per-session
-- `FX.Cooldown.iconStats` that `/fx status` prints.
--
-- The sim cannot reproduce the client's name table: every test injects a
-- C_Spell stub and drives the REAL D:BindSlot / D:Update (the injected clock
-- is the pass's `now`).
--
-- FAILS-ON-THE-UNFIXED-TREE: the "id fallback" test (name lookup nil, id
-- lookup answers -> icon set) reads `slot._texPath == nil` and
-- `FX.Cooldown.iconStats == nil` on the old code.

local FX = ForteXorcist
local Display = FX.Cooldown.Display
local Engine = FX.Cooldown.Engine
local Module = FX.Cooldown.Module
local QM = FX.Compat.QUESTION_ICON

local realC, realSecret = _G.C_Spell, _G.issecretvalue
local SECRET = {}
local T0 = 90000

local texMap, infoMap, calls

local function answer(map, key)
    local v = map[key]
    if type(v) == "table" and v.raise then error("sealed read") end
    return v
end

local function stub(tex, info)
    texMap, infoMap = tex, info
    calls = { tex = 0, info = 0 }
    _G.issecretvalue = function(v)
        return v == SECRET or (realSecret ~= nil and realSecret(v)) or false
    end
    _G.C_Spell = setmetatable({
        GetSpellTexture = function(key)
            calls.tex = calls.tex + 1
            return answer(texMap, key)
        end,
        GetSpellInfo = function(key)
            calls.info = calls.info + 1
            return answer(infoMap, key)
        end,
    }, { __index = realC })
end

local stats = FX.Cooldown.iconStats

local function resetStats()
    if not stats then return end
    stats.name, stats.info, stats.id, stats.pending, stats.stuck = 0, 0, 0, 0, 0
    for i = #stats.unresolved, 1, -1 do stats.unresolved[i] = nil end
end

local function tracked(name, dataId)
    Engine.tracked[name] = { name = name, dataId = dataId, baseDuration = 60 }
end

local function entry(name)
    return { name = name, start = T0 - 5, duration = 60, endTime = T0 + 55 }
end

--- Run `body` with the stub installed; always restore the globals, the
--- tracked rows and the bar.
local created = {}
local function scenario(tex, info, body)
    Display:Init()
    Display:Update({}, T0 - 100)
    resetStats()
    stub(tex, info)
    local ok, err = pcall(body)
    _G.C_Spell, _G.issecretvalue = realC, realSecret
    for _, n in ipairs(created) do Engine.tracked[n] = nil end
    created = {}
    Display:Update({}, T0 + 10000)     -- release every slot of the scenario
    resetStats()
    assertEquals("ok", ok and "ok" or tostring(err))
end

local function track(name, id)
    tracked(name, id)
    created[#created + 1] = name
end

-- The sim normalises a texture path to its fileID on read-back: compare
-- against the placeholder as a frame itself reads it.
local probe
local function qmTexture()
    probe = probe or UIParent:CreateTexture()
    probe:SetTexture(QM)
    return probe:GetTexture()
end

local function texOf(slot)
    return slot.tex:GetTexture()
end

test("the icon stats table is published for /fx status", function()
    assertNotNil(stats, "FX.Cooldown.iconStats")
    for _, k in ipairs({ "name", "info", "id", "pending", "stuck" }) do
        assertEquals("number", type(stats[k]), k)
    end
    assertEquals("table", type(stats.unresolved))
end)

test("name lookup nil + id lookup answers -> the icon is set (the Paladin case)",
function()
    scenario({ [987001] = 4001 }, {}, function()
        track("ZzIconId", 987001)
        Display:Update({ entry("ZzIconId") }, T0)
        local slot = Display._byName["ZzIconId"]
        assertNotNil(slot)
        assertEquals(4001, slot._texPath)
        assertEquals(4001, texOf(slot))
        assertNil(slot._texPending)
        assertEquals(1, stats.id)
        assertEquals(0, stats.pending)
    end)
end)

test("the name lookup answers first (by name); the info link is counted by info",
function()
    scenario({ ZzIconName = 4002 }, { ZzIconInfo = { iconID = 4003 } }, function()
        track("ZzIconName", 987002)
        track("ZzIconInfo", 987003)
        Display:Update({ entry("ZzIconName"), entry("ZzIconInfo") }, T0)
        assertEquals(4002, Display._byName["ZzIconName"]._texPath)
        assertEquals(4003, Display._byName["ZzIconInfo"]._texPath)
        assertEquals(1, stats.name)
        assertEquals(1, stats.info)
        assertEquals(0, stats.id)
    end)
end)

test("both lookups nil -> question mark + pending; the retry replaces it after 1 s",
function()
    scenario({}, {}, function()
        track("ZzIconLate", 987004)
        Display:Update({ entry("ZzIconLate") }, T0)
        local slot = Display._byName["ZzIconLate"]
        assertEquals(QM, slot._texPath)
        assertEquals(qmTexture(), texOf(slot), "a visible slot never shows a blank texture")
        assertTrue(slot._texPending == true)
        assertEquals(1, stats.pending)
        -- The client starts answering; less than a second later nothing moves.
        texMap[987004] = 4004
        local before = calls.tex
        Display:Update({ entry("ZzIconLate") }, T0 + 0.5)
        assertEquals(before, calls.tex, "no read inside the 1 s throttle")
        assertEquals(qmTexture(), texOf(slot))
        -- One second after the last try the retry lands.
        Display:Update({ entry("ZzIconLate") }, T0 + 1)
        assertEquals(4004, slot._texPath)
        assertEquals(4004, texOf(slot))
        assertNil(slot._texPending)
        assertEquals(1, stats.id)
        -- Resolved: no further reads from this slot.
        before = calls.tex
        Display:Update({ entry("ZzIconLate") }, T0 + 5)
        assertEquals(before, calls.tex)
    end)
end)

test("a raising / secret answer falls to the next link and never raises out of the pass",
function()
    scenario({ ZzIconBad = { raise = true }, [987005] = SECRET, [987006] = 4006 },
        { ZzIconBad = SECRET, [987005] = { iconID = SECRET, originalIconID = 4005 },
          ZzIconBad2 = { raise = true } }, function()
        track("ZzIconBad", 987005)          -- raise, secret table, secret tex, then originalIconID
        track("ZzIconBad2", 987006)         -- texture raises on the name link? no: info raises, id answers
        Display:Update({ entry("ZzIconBad"), entry("ZzIconBad2") }, T0)
        assertEquals(4005, Display._byName["ZzIconBad"]._texPath)
        assertEquals(4006, Display._byName["ZzIconBad2"]._texPath)
        -- Everything raising: placeholder, no error out of the pass.
        texMap.ZzIconAll = { raise = true }
        infoMap.ZzIconAll = { raise = true }
        texMap[987007] = { raise = true }
        infoMap[987007] = { raise = true }
        track("ZzIconAll", 987007)
        Display:Update({ entry("ZzIconBad"), entry("ZzIconBad2"), entry("ZzIconAll") }, T0 + 1)
        local slot = Display._byName["ZzIconAll"]
        assertEquals(QM, slot._texPath)
        assertTrue(slot._texPending == true)
        Display:Update({ entry("ZzIconBad"), entry("ZzIconBad2"), entry("ZzIconAll") }, T0 + 2.5)
        assertTrue(slot._texPending == true, "still pending, still no raise")
    end)
end)

test("retry throttle: once per second per slot; a steady pass with pending slots allocates nothing",
function()
    scenario({}, {}, function()
        track("ZzIconThr", 987008)
        track("ZzIconThr2", 987009)
        local feed = { entry("ZzIconThr"), entry("ZzIconThr2") }
        Display:Update(feed, T0)
        local base = calls.tex
        local base2 = calls.info
        -- 3 s in quarter-second steps: retries at +1, +2, +3 (two slots, two
        -- texture reads and two info reads per lookup).
        for i = 1, 12 do Display:Update(feed, T0 + i * 0.25) end
        assertEquals(base + 3 * 2 * 2, calls.tex, "3 retries x 2 slots x (name,id)")
        assertEquals(base2 + 3 * 2 * 2, calls.info)
        -- The steady pass between retries: the same clock, pending slots,
        -- zero allocation.
        if type(collectgarbage) ~= "function" then return end
        for _ = 1, 30 do Display:Update(feed, T0 + 3.1) end   -- warm
        collectgarbage("collect")
        collectgarbage("stop")
        local before = collectgarbage("count")
        for _ = 1, 300 do Display:Update(feed, T0 + 3.1) end
        local after = collectgarbage("count")
        collectgarbage("restart")
        assertEquals(0, after - before, "no allocation in a steady pending pass")
    end)
end)

test("10 s without an answer counts stuck once and names the spell (max 5 names)",
function()
    scenario({}, {}, function()
        local feed = {}
        for i = 1, 6 do
            track("ZzIconStuck" .. i, 987100 + i)
            feed[i] = entry("ZzIconStuck" .. i)
        end
        Display:Update(feed, T0)
        for s = 1, 12 do Display:Update(feed, T0 + s) end
        assertEquals(6, stats.pending)
        assertEquals(6, stats.stuck, "each slot counts once, however many retries")
        assertEquals(5, #stats.unresolved, "the name list is capped at 5")
        -- The client answers one listed name: it leaves the list.
        texMap[987101] = 4101
        Display:Update(feed, T0 + 13)
        local listed = false
        for _, n in ipairs(stats.unresolved) do
            if n == "ZzIconStuck1" then listed = true end
        end
        assertFalse(listed, "a resolved name is no longer unresolved")
        assertEquals(1, stats.id)
    end)
end)

test("a slot reused by another name drops the pending mark",
function()
    scenario({ ZzIconNext = 4200 }, {}, function()
        track("ZzIconPend", 987201)
        track("ZzIconNext", 987202)
        Display:Update({ entry("ZzIconPend") }, T0)
        local slot = Display._byName["ZzIconPend"]
        assertTrue(slot._texPending == true)
        Display:Update({}, T0 + 0.1)                 -- the name leaves: slot released
        assertNil(slot._texPending, "release drops the mark")
        Display:Update({ entry("ZzIconNext") }, T0 + 0.2)
        local reused = Display._byName["ZzIconNext"]
        assertEquals(4200, reused._texPath)
        assertNil(reused._texPending)
        assertNil(reused._texTry)
        assertNil(reused._texSince)
        -- The old name's pending mark never retries on the reused slot.
        local before = calls.tex
        Display:Update({ entry("ZzIconNext") }, T0 + 3)
        assertEquals(before, calls.tex)
    end)
end)

test("the pulse and the splash never receive a nil texture",
function()
    scenario({}, {}, function()
        local col = { 1, 0.5, 0 }
        Display:SpawnPulse("ZzIconPulse", nil, col, T0 + 5)
        local pulse
        for _, p in ipairs(Display.pulsePool) do
            if p._endAt and p._name == "ZzIconPulse" then pulse = p end
        end
        assertNotNil(pulse)
        assertEquals(qmTexture(), pulse.tex:GetTexture())
        assertFalse(pulse.spark:IsShown(), "the m8 spark-less flash for a no-icon pulse")
        Display:SpawnSplash(0, nil, col, T0)
        local shown
        for _, s in ipairs(Display.splashPool) do
            if s._endAt then shown = s end
        end
        assertNotNil(shown)
        assertEquals(qmTexture(), shown.tex:GetTexture())
        -- The pulse of a pending slot (the live path: OnReady, then the pass).
        track("ZzIconPulse2", 987301)
        Display:Update({ entry("ZzIconPulse2") }, T0 + 6)
        Display:OnReady("ZzIconPulse2", T0 + 6.5)
        Display:Update({}, T0 + 6.6)
        local seen
        for _, p in ipairs(Display.pulsePool) do
            if p._endAt and p._name == "ZzIconPulse2" then seen = p end
        end
        assertNotNil(seen)
        assertEquals(qmTexture(), seen.tex:GetTexture())
        assertFalse(seen.spark:IsShown())
        -- A resolved slot's pulse carries the real icon and its glow.
        texMap[987302] = 4301
        track("ZzIconPulse3", 987302)
        Display:Update({ entry("ZzIconPulse3") }, T0 + 7)
        Display:OnReady("ZzIconPulse3", T0 + 7.5)
        Display:Update({}, T0 + 7.6)
        local real
        for _, p in ipairs(Display.pulsePool) do
            if p._endAt and p._name == "ZzIconPulse3" then real = p end
        end
        assertNotNil(real)
        assertEquals(4301, real.tex:GetTexture())
        assertTrue(real.spark:IsShown())
    end)
end)

test("the ready pop (Module.ProcessReadyPops) hands the Splash and the bus a non-nil icon",
function()
    scenario({ [987401] = 4401 }, {}, function()
        local seen = {}
        local savedFire = FX.Fire
        FX.Fire = function(event, name, now, texPath, category)
            seen[name] = texPath
        end
        local ok, err = pcall(function()
            track("ZzIconPopId", 987401)       -- the id answers
            track("ZzIconPopNone", 987402)     -- nothing answers
            for _, n in ipairs({ "ZzIconPopId", "ZzIconPopNone" }) do
                Engine:OnCast(n, T0 - 100)
            end
            Module:ProcessReadyPops(T0 + 1000)
        end)
        FX.Fire = savedFire
        for _, n in ipairs({ "ZzIconPopId", "ZzIconPopNone" }) do Engine.entries[n] = nil end
        assertEquals("ok", ok and "ok" or tostring(err))
        assertEquals(4401, seen["ZzIconPopId"])
        assertEquals(QM, seen["ZzIconPopNone"], "never nil")
    end)
end)

test("the /fx status Cooldown line: only non-zero parts, one line, the unresolved names",
function()
    scenario({}, {}, function()
        local line = Module.CooldownLine(2)
        assertTrue(line:find("^Cooldown: %d+ tracked, 2 active$") ~= nil,
            "all-zero stats add nothing: " .. line)
        stats.id = 2
        assertTrue(Module.CooldownLine(2):find(" | icons: by id 2", 1, true) ~= nil)
        assertNil(Module.CooldownLine(2):find("by name", 1, true))
        stats.name, stats.info, stats.pending, stats.stuck = 3, 1, 1, 1
        stats.unresolved[1], stats.unresolved[2] = "Crusader Strike", "Divine Storm"
        line = Module.CooldownLine(2)
        local tail = " | icons: by name 3, by info 1, by id 2, pending 1, stuck 10s 1"
            .. " | unresolved: Crusader Strike, Divine Storm"
        assertEquals(tail, line:sub(-#tail), line)
        assertNil(line:find("\n", 1, true), "one line")
    end)
end)
