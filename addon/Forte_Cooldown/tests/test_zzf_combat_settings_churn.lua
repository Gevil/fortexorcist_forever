-- addon/Forte_Cooldown/tests/test_zzf_combat_settings_churn.lua
-- (File order: sorts after test_timeline.lua / test_zzc_motion.lua on purpose --
-- the Display's slot, splash and pulse pools only grow and those files pin
-- exact pool sizes from a fresh pool.)
-- Gate: settings churn on a live Cooldown bar IN COMBAT. Ten real Hunter
-- cooldowns are on the bar (real casts through the module's event frame, the
-- real beat, an injected clock) while FX.Settings:Set changes Width, Height,
-- IconSize, LaneSide, Vertical, Flip, Alpha, Scale and the rest:
--   * a 22-step walk: every change lands at once (frame size, scale), the
--     next Motion frame and the next beat place every icon on the CURRENT lane
--     table (no stale offset), the scale labels are rebuilt for the new
--     geometry, no settings listener fails; the reset keys bring every default
--     back;
--   * 60 seeded random Sets interleaved with Motion frames and beats;
--   * 150-ish Motion frames across three layouts (H, V, LaneSide 'both')
--     allocate exactly 0 bytes (GC stopped).
-- The runner shows only "expected truthy, got false" for a failed assert, so
-- loops run under `ctx` (label + the raised text). The scenario resets the
-- keys it uses and hands Settings, Engine, combat state, GetTime and C_Spell
-- back.

local FX = ForteXorcist
local Engine = FX.Cooldown.Engine
local M = FX.Cooldown.Module
local Display = FX.Cooldown.Display
local S = FX.Cooldown.TimelineSkin
local TM = FX.Cooldown.TimelineMath
local Settings = FX.Settings

FX.LoadClassAddOn("HUNTER")

local BASE = 930000

local function near(a, b, tol)
    return assertTrue(a ~= nil and b ~= nil and math.abs(a - b) <= (tol or 0.02),
        "expected " .. tostring(b) .. ", got " .. tostring(a))
end

local function ctx(label, fn)
    local ok, err = pcall(fn)
    if not ok then error(label .. ": " .. tostring(err), 0) end
end

local function allKnown() return true end

-- --------------------------------------------------------------- the rig --
local clock = BASE
local rig = {}
local castN = 0

local KEYS = { "Width", "Height", "IconSizeOn", "IconSize", "LaneSide", "Vertical", "Flip",
    "Alpha", "BarAlpha", "BarAlphaMax", "Scale", "Spark", "IconTime", "MaxTime", "PowerScale",
    "Lock" }

local function same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local function errorCount()
    local e = FX.db and FX.db.errors
    return (e and e.list and #e.list or 0), (FX.Errors and FX.Errors.sinceLoad or 0)
end

function rig.take()
    assertNil(rig.saved, "rig.take twice without rig.drop")
    if not M._eventFrame then M:OnEnable() end
    Display:Init()
    local s = {
        time = _G.GetTime, cspell = _G.C_Spell, readAll = M.ReadAll,
        storage = Engine.learned, print = FX.Print,
        combat = InCombatLockdown() and true or false,
        settings = {},
    }
    rig.saved = s
    for _, key in ipairs(KEYS) do
        s.settings[key] = Settings:Get("Cooldown", key)
        if not same(s.settings[key], Settings:GetDefault("Cooldown", key)) then
            Settings:Reset("Cooldown", key)
        end
    end
    _G.GetTime = function() return clock end
    M.ReadAll = function() end
    rig.ids = {}
    local real = s.cspell
    _G.C_Spell = setmetatable({
        GetSpellInfo = function(x)
            if type(x) == "number" and rig.ids[x] then
                return { spellID = x, name = rig.ids[x] }
            end
            return real and real.GetSpellInfo and real.GetSpellInfo(x) or nil
        end,
    }, { __index = real })
    Engine:AttachStorage({})
    assertNotNil(Engine:Build("HUNTER", allKnown), "Hunter data is loaded")
    Engine:AddExtras(allKnown)
    wipe(Engine.entries)
    rig.printed = {}
    FX.Print = function(msg) rig.printed[#rig.printed + 1] = tostring(msg) end
    local ok, err = pcall(A_Admin.SetInCombat, true)
    assertTrue(ok, "SetInCombat raised: " .. tostring(err))
    assertTrue(InCombatLockdown(), "combat is on")
    rig.errs0 = { errorCount() }
    Display:Update({}, clock)
    Display:UpdateSplashes(clock + 1000)
    Display:UpdatePulses(clock + 1000)
end

function rig.drop()
    local s = rig.saved
    if not s then return end
    wipe(Engine.entries)
    Display:Update({}, clock + 5)
    Display:UpdateSplashes(clock + 1000)
    Display:UpdatePulses(clock + 1000)
    pcall(A_Admin.SetInCombat, s.combat)
    for _, key in ipairs(KEYS) do
        if not same(Settings:Get("Cooldown", key), s.settings[key]) then
            Settings:Set("Cooldown", key, s.settings[key])
        end
    end
    _G.GetTime, _G.C_Spell, M.ReadAll = s.time, s.cspell, s.readAll
    FX.Print = s.print
    Engine:AttachStorage(s.storage)
    wipe(Engine.entries)
    if FX._playerClass then
        Engine:Build(FX._playerClass, M.IsKnown)
        Engine:AddExtras(M.IsKnown)
    end
    rig.saved = nil
end

local function scenario(body)
    return function()
        rig.take()
        local ok, err = pcall(body)
        local e0 = rig.errs0
        local nl, ns = errorCount()
        local failed
        for _, l in ipairs(rig.printed or {}) do
            if l:find("listener failed", 1, true) or l:find("status failed", 1, true) then
                failed = failed or l
            end
        end
        rig.drop()
        if not ok then error(err, 0) end
        assertNil(failed, "a listener / status failure was printed")
        assertEquals(e0[1], nl, "the recorded-error list grew")
        assertEquals(e0[2], ns, "an error was recorded")
    end
end

local function cast(name)
    local id = FX.Data.HunterByName[name]
    assertNotNil(id, name .. " has no generated id")
    rig.ids[id] = name
    castN = castN + 1
    local f = M._eventFrame
    local ok, err = pcall(f:GetScript("OnEvent"), f, "UNIT_SPELLCAST_SUCCEEDED",
        "player", "Cast-CombatChurn-" .. castN, id, 11)
    assertTrue(ok, "the real OnEvent script raised: " .. tostring(err))
end

local TEN = { "Freezing Trap", "Feign Death", "Volley", "Aimed Shot", "Rapid Fire" }
local function startTen(at)
    wipe(Engine.entries)
    Display:Update({}, at - 1)
    clock = at
    for _, spell in ipairs(TEN) do cast(spell) end
    local n = 0
    for _ in pairs(Engine.entries) do n = n + 1 end
    assertEquals(10, n)
    clock = at + 0.1
    M:Tick(clock)
    return clock
end

local function iconSize()
    if S.IconSizeOn and type(S.IconSize) == "number" and S.IconSize > 0 then return S.IconSize end
    return S.Height
end

--- Axis = the curve, perpendicular = the CURRENT lane table, text on icon,
--- icon as wide as the setting. Returns the slot count.
local function checkDrawn()
    local ih = iconSize()
    local top = Display._laneTop or 3
    local seen = 0
    for name, slot in pairs(Display._byName) do
        seen = seen + 1
        local e = Engine.entries[name]
        assertNotNil(e, "slot without entry " .. name)
        local _, rel, _, ox, oy = slot.frame:GetPoint()
        assertTrue(rel == Display.bar, "icon rides the bar layer")
        local axis, perp = ox, oy
        if S.Vertical then axis, perp = oy, ox end
        if S.Flip then axis = -axis end
        near(axis, TM.pos(e.endTime - clock, S.Width, S.Height, S.Max, S.Loga), 0.05)
        local lane = slot._cl or 0
        assertTrue(lane >= 0 and lane <= top, name .. " lane " .. lane)
        near(perp, Display._laneMul[lane] * (ih + Display.LANE_GAP), 0.05)
        assertTrue(slot.timeFS:GetParent() == slot.frame, "text parent")
        near(slot.frame:GetWidth(), ih, 0.01)
    end
    return seen
end

local function shownTags()
    local out = {}
    for i = 1, #Display.tagFS do
        local fs = Display.tagFS[i]
        if fs:IsShown() then
            local _, _, _, ox, oy = fs:GetPoint()
            out[#out + 1] = { text = fs:GetText(), ox = ox, oy = oy }
        end
    end
    return out
end

-- ================================================================ the walk ==
local STEPS = {
    { "Width", 400 }, { "Height", 40 }, { "IconSizeOn", true }, { "IconSize", 36 },
    { "LaneSide", "both" }, { "LaneSide", "down" }, { "Vertical", true },
    { "Flip", true }, { "Alpha", 0.5 }, { "BarAlpha", 0.4 }, { "BarAlphaMax", 0.8 },
    { "Scale", 1.5 }, { "LaneSide", "up" }, { "Vertical", false }, { "IconSize", 16 },
    { "Width", 120 }, { "Flip", false }, { "IconSizeOn", false }, { "Height", 24 },
    { "Width", 250 }, { "Scale", 1 }, { "Alpha", 1 },
}

test("settings churn in combat: a 22-step walk over Width / Height / IconSize / LaneSide / Vertical / Flip / Alpha / Scale with 10 live rows -- lane tables rebuild, labels rebuild, resets restore every default",
scenario(function()
    local at = startTen(BASE + 20000) - 0.1
    local touched = {}
    for i, st in ipairs(STEPS) do
        local key, value = st[1], st[2]
        ctx("step " .. i .. " " .. key .. "=" .. tostring(value), function()
            touched[key] = true
            Settings:Set("Cooldown", key, value)
            -- (a) immediately after the Set, before any pass: frame size and scale are the new ones
            local W, H = S.Width, S.Height
            if S.Vertical then W, H = H, W end
            near(Display.anchor:GetWidth(), W)
            near(Display.anchor:GetHeight(), H)
            near(Display.anchor:GetScale(), Display.frameState.scale * Display.frameState.globalScale, 1e-3)
            near(Display.anchor:GetAlpha(), Display.frameState.alpha * Display.frameState.globalAlpha, 1e-3)
            -- (b) the next frame places every icon on the new tables
            clock = at + 0.3 + i * 0.05
            Display:Motion(clock)
            assertEquals(10, checkDrawn())
            -- (c) and the next beat too
            clock = clock + 0.1
            M:Tick(clock)
            assertEquals(10, checkDrawn())
            -- labels rebuilt for the new geometry: the origin label sits at pos(0)
            local tags = shownTags()
            assertEquals("0", tags[1].text)
            local want = S.Inset + TM.pos(0, S.Width, S.Height, S.Max, S.Loga) - S.Width * 0.5
            local got = S.Vertical and tags[1].oy or tags[1].ox
            if S.Flip then got = -got end
            near(got, want, 0.05)
        end)
    end
    for key in pairs(touched) do Settings:Reset("Cooldown", key) end
    clock = clock + 0.2
    M:Tick(clock)
    assertEquals(250, Display.anchor:GetWidth()); assertEquals(24, Display.anchor:GetHeight())
    near(Display.anchor:GetAlpha(), 1, 1e-3)
    near(Display.anchor:GetScale(), 1, 1e-3)
    assertFalse(S.Vertical); assertFalse(S.Flip); assertFalse(S.IconSizeOn)
    assertEquals("up", S.LaneSide)
    assertEquals(10, checkDrawn())
    local texts = {}
    for i, t in ipairs(shownTags()) do texts[i] = t.text end
    assertEquals("0 1s 10s 30s 60s 2m 5m", table.concat(texts, " "))
    Settings:Set("Cooldown", "Lock", false)
    assertFalse(Display.cfg.locked)
    Settings:Reset("Cooldown", "Lock")
    assertTrue(Display.cfg.locked)
end))

test("settings churn in combat: 60 seeded random Sets (14 keys) interleaved with Motion frames and beats -- no error, the final state and the final reset are consistent",
scenario(function()
    local at = startTen(BASE + 40000) - 0.1
    local seed = 12345
    local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648; return seed % n + 1 end
    local pool = {
        { "Width", { 90, 160, 250, 400 } }, { "Height", { 16, 24, 40 } },
        { "IconSize", { 12, 24, 36, 60 } }, { "IconSizeOn", { true, false } },
        { "Vertical", { true, false } }, { "Flip", { true, false } },
        { "Alpha", { 0.3, 1 } }, { "BarAlpha", { 0.1, 0.5 } }, { "Scale", { 0.8, 1, 1.4 } },
        { "LaneSide", { "up", "both", "down" } }, { "Spark", { true, false } },
        { "IconTime", { true, false } }, { "MaxTime", { 120, 300, 600 } },
        { "PowerScale", { 0.2, 0.33, 1 } },
    }
    for i = 1, 60 do
        local k = pool[rnd(#pool)]
        local v = k[2][rnd(#k[2])]
        Settings:Set("Cooldown", k[1], v)
        clock = at + 0.2 + i * 0.01
        if i % 3 == 0 then M:Tick(clock) else Display:Motion(clock) end
    end
    clock = clock + 0.2
    M:Tick(clock)
    assertEquals(10, checkDrawn())
    for _, k in ipairs(pool) do Settings:Reset("Cooldown", k[1]) end
    clock = clock + 0.2
    M:Tick(clock)
    assertEquals(10, checkDrawn())
    assertEquals(250, Display.anchor:GetWidth()); assertEquals(24, Display.anchor:GetHeight())
end))

-- ======================================================== zero allocation ==
test("allocation: Motion frames with 10 live icons allocate exactly 0 bytes (GC stopped) -- horizontal, vertical and LaneSide 'both'",
scenario(function()
    local combos = {
        { "H", {} },
        { "V", { { "Cooldown", "Vertical", true } } },
        { "both", { { "Cooldown", "LaneSide", "both" } } },
    }
    local at = BASE + 60000
    -- Built OUTSIDE the measured window: a closure made between the two counts
    -- would be the 72 bytes the check sees.
    local frameT0
    local function runFrames()
        for i = 1, 60 do
            clock = frameT0 + 1.3 + i / 1650
            Display:Motion(clock)
        end
    end
    for _, c in ipairs(combos) do
        for _, kv in ipairs(c[2]) do Settings:Set(kv[1], kv[2], kv[3]) end
        at = at + 1000
        local t0 = startTen(at) - 0.1
        frameT0 = t0
        for i = 1, 20 do clock = t0 + 0.2 + i / 165; Display:Motion(clock) end  -- warm the caches
        collectgarbage("collect")
        collectgarbage("stop")
        local before = collectgarbage("count")
        local ok, err = pcall(runFrames)
        local after = collectgarbage("count")
        collectgarbage("restart")
        for _, kv in ipairs(c[2]) do Settings:Reset(kv[1], kv[2]) end
        assertTrue(ok, tostring(err))
        assertEquals(0, after - before, c[1] .. ": a table, closure or string per Motion frame ("
            .. string.format("%.3f", (after - before) * 1024 / 60) .. " B/frame)")
    end
end))
