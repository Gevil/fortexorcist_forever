-- addon/Forte_Cooldown/tests/test_zzf_combat_flows.lua
-- (File order: sorts after test_timeline.lua / test_zzc_motion.lua on purpose --
-- the Display's slot, splash and pulse pools only grow and those files pin
-- exact pool sizes from a fresh pool.)
-- Gate: the Cooldown module's in-combat flows, driven through the REAL paths
-- (the module's own UNIT_SPELLCAST_SUCCEEDED frame script, the 10 Hz beat
-- M:Tick, scripted cooldown reads through the real Module:ReadAll) with the
-- shipped Hunter data and an injected clock:
--   * the cast spine: durations, the category-2 group (Strider Kick joined it
--     in the 1.0.8 data on purpose), the Summon Hawk <-> Arcane Shot pair,
--     the four-trap group, Volley (a tracked row since 1.0.8);
--   * the ready edge: a plain ready read after the prediction grace pops ONCE
--     (bar pulse + Secondary Splash + bus), counted as ready-from-read /
--     predictions-dropped (1.0.4); nothing pops right after a cast (issue #1);
--     a wand / GCD 'active' flag creates no bar (1.0.2);
--   * the recorded-error list does not grow and `/fx status` prints.
-- The runner shows only "expected truthy, got false" for a failed assert, so
-- loop bodies run under `ctx` (label + the raised text) and every test name
-- carries its context. Every scenario builds its own state and hands the
-- Engine, the Settings, the Splash, the combat state, GetTime and C_Spell back.

local FX = ForteXorcist
local Engine = FX.Cooldown.Engine
local M = FX.Cooldown.Module
local Display = FX.Cooldown.Display
local Splash = FX.Cooldown.Splash
local Settings = FX.Settings

FX.LoadClassAddOn("HUNTER")

local BASE = 910000
local SECRET = "COMBAT-FLOWS-SECRET"

local function near(a, b, tol)
    return assertTrue(a ~= nil and b ~= nil and math.abs(a - b) <= (tol or 1e-6),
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

-- The Cooldown keys a scenario may touch; each is read, reset to its default
-- for the scenario and put back on exit (only the ones that differ).
local KEYS = { "Enable", "HideCombat", "HideZero", "SplashOnCast" }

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
    assertNotNil(M._eventFrame, "the module's event frame is bound")
    Display:Init()
    local s = {
        time = _G.GetTime, cspell = _G.C_Spell, readAll = M.ReadAll,
        storage = Engine.learned, plain = FX.Compat.PlainOrNil,
        print = FX.Print, fire = FX.Fire,
        combat = InCombatLockdown() and true or false,
        splash = FX.Cooldown.SplashSkin.Enable,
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
    M.ReadAll = function() end           -- the 1 Hz net: scripted per scenario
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
    local okC, errC = pcall(A_Admin.SetInCombat, true)   -- combat ON
    assertTrue(okC, "SetInCombat raised: " .. tostring(errC))
    assertTrue(InCombatLockdown(), "combat is on")
    -- The error baseline is taken AFTER the combat flip: other modules'
    -- own REGEN handlers are not this file's business.
    rig.errs0 = { errorCount() }
    Display:Update({}, clock)            -- release every slot of an earlier file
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
    -- Leave combat while the stubs still stand: the REGEN_ENABLED handler
    -- runs the (stubbed) read pass, never a real one on a scratch bar.
    pcall(A_Admin.SetInCombat, s.combat)
    _G.GetTime, _G.C_Spell, M.ReadAll = s.time, s.cspell, s.readAll
    FX.Compat.PlainOrNil = s.plain
    FX.Print, FX.Fire = s.print, s.fire
    for _, key in ipairs(KEYS) do
        if not same(Settings:Get("Cooldown", key), s.settings[key]) then
            Settings:Set("Cooldown", key, s.settings[key])
        end
    end
    Splash:SetEnabled(s.splash)
    Engine:AttachStorage(s.storage)
    wipe(Engine.entries)
    if FX._playerClass then
        Engine:Build(FX._playerClass, M.IsKnown)
        Engine:AddExtras(M.IsKnown)
    end
    rig.saved = nil
end

--- One scenario body in the rig; always dropped, errors re-raised.
local function scenario(body)
    return function()
        rig.take()
        local ok, err = pcall(body)
        local e0 = rig.errs0
        local nl, ns = errorCount()
        rig.drop()
        if not ok then error(err, 0) end
        assertEquals(e0[1], nl, "the recorded-error list grew during the scenario")
        assertEquals(e0[2], ns, "an error was recorded during the scenario")
    end
end

--- One real cast: (unit, castGUID, spellID, castBarID) through the module's
--- own OnEvent script at `clock`.
local function cast(name)
    local id = FX.Data.HunterByName[name]
    assertNotNil(id, name .. " has no generated id")
    rig.ids[id] = name
    castN = castN + 1
    local f = M._eventFrame
    local h = f:GetScript("OnEvent")
    assertNotNil(h, "the frame carries its OnEvent script")
    local ok, err = pcall(h, f, "UNIT_SPELLCAST_SUCCEEDED", "player",
        "Cast-CombatFlows-" .. castN, id, 11)
    assertTrue(ok, "the real OnEvent script raised: " .. tostring(err))
end

local function names()
    local out = {}
    for name in pairs(Engine.entries) do out[#out + 1] = name end
    table.sort(out)
    return out
end

--- The `/fx status` text (the real slash path), captured; fails on a Cooldown
--- or Splash status failure line.
local function statusLines()
    local before = #rig.printed
    local ok, err = pcall(FX.OnSlash, "status")
    assertTrue(ok, "/fx status raised: " .. tostring(err))
    local out = {}
    for i = before + 1, #rig.printed do
        local l = rig.printed[i]
        out[#out + 1] = l
        assertNil(l:find("Cooldown status failed", 1, true))
        assertNil(l:find("Splash status failed", 1, true))
    end
    return out
end

local function hasLine(lines, needle)
    for _, l in ipairs(lines) do
        if l:find(needle, 1, true) then return true end
    end
    return false
end

-- ============================================================ cast spine ==
-- The pinned data of the Hunter spine (build 71309): name -> cooldown seconds.
local COOLDOWN = {
    ["Aimed Shot"] = 6, ["Multi-Shot"] = 6, ["Strider Kick"] = 8,
    ["Arcane Shot"] = 6, ["Summon Hawk"] = 6,
    ["Rapid Fire"] = 300, ["Bestial Wrath"] = 120,
    ["Freezing Trap"] = 30, ["Frost Trap"] = 30, ["Immolation Trap"] = 30,
    ["Explosive Trap"] = 30, ["Feign Death"] = 30, ["Volley"] = 30,
}
local GROUPS = {
    { "Aimed Shot", "Multi-Shot", "Strider Kick" },               -- category 2
    { "Arcane Shot", "Summon Hawk" },                             -- 1173 / shares
    { "Freezing Trap", "Frost Trap", "Immolation Trap", "Explosive Trap" },  -- 411
}
local function groupOf(name)
    for _, g in ipairs(GROUPS) do
        for _, n in ipairs(g) do
            if n == name then return g end
        end
    end
    return { name }
end

test("cast spine: the pinned Hunter durations, categories and the Summon Hawk pair are the data's (a refresh must be deliberate)",
scenario(function()
    for name, secs in pairs(COOLDOWN) do
        assertNotNil(Engine.tracked[name], name .. " is not tracked")
        ctx(name, function() near(Engine:BestDuration(name), secs) end)
    end
    assertEquals(2, Engine.tracked["Aimed Shot"].category)
    assertEquals(2, Engine.tracked["Strider Kick"].category)
    assertTrue(Engine.tracked["Volley"].category ~= 2)
    assertEquals("Arcane Shot", Engine.tracked["Summon Hawk"].shares)
end))

test("cast spine in combat: nine real casts -- durations, category 2, Summon Hawk pair, trap group, Volley; one slot per entry, sorted feed",
scenario(function()
    local model = {}                                  -- name -> endTime (independent model)
    local t = BASE
    local order = { "Aimed Shot", "Multi-Shot", "Arcane Shot", "Rapid Fire",
        "Bestial Wrath", "Freezing Trap", "Feign Death", "Volley", "Strider Kick" }
    for _, spell in ipairs(order) do
        clock = t
        cast(spell)
        -- Every group partner restarts unless it is already running longer
        -- (the one-hop rule).
        for _, member in ipairs(groupOf(spell)) do
            local want = t + COOLDOWN[member]
            if member == spell or not model[member] or model[member] <= want then
                model[member] = want
            end
        end
        ctx("after " .. spell, function()
            for name, endT in pairs(model) do
                local e = Engine.entries[name]
                assertNotNil(e, name .. " has no entry")
                near(e.endTime, endT)
                assertEquals(true, e.predicted)
                assertEquals("cast", e.source)
                near(e.start + e.duration, e.endTime)
            end
            for name in pairs(Engine.entries) do
                assertNotNil(model[name], "unexpected entry " .. name)
            end
        end)
        t = t + 1.5                                  -- the global cooldown
    end
    clock = t
    M:Tick(t)
    local feed = Engine:Sorted({})
    assertEquals(#names(), #feed)
    local n = 0
    for _ in pairs(Display._byName) do n = n + 1 end
    assertEquals(#feed, n, "one slot per entry on the bar")
    for i = 2, #feed do
        assertTrue(feed[i - 1].endTime <= feed[i].endTime, "the feed is sorted by end time")
    end
    -- A partner keeps ITS OWN duration (the documented 1.0.8 limit: the game
    -- holds Aimed Shot / Multi-Shot 8 s after a Strider Kick, the bar 6 s).
    near(Engine.entries["Aimed Shot"].duration, 6)
    near(Engine.entries["Strider Kick"].duration, 8)
end))

test("cast spine: Strider Kick starts Aimed Shot + Multi-Shot only; Aimed Shot / Multi-Shot start the Kick (1.0.8 category 2)",
scenario(function()
    clock = BASE
    cast("Strider Kick")
    assertNotNil(Engine.entries["Aimed Shot"], "Strider Kick did not start Aimed Shot")
    assertNotNil(Engine.entries["Multi-Shot"], "Strider Kick did not start Multi-Shot")
    assertNil(Engine.entries["Arcane Shot"], "category 1173 is a different group")
    assertEquals(3, #names())
    wipe(Engine.entries)
    cast("Aimed Shot")
    assertNotNil(Engine.entries["Strider Kick"], "Aimed Shot did not start Strider Kick")
    near(Engine.entries["Strider Kick"].endTime - clock, 8)
    wipe(Engine.entries)
    cast("Multi-Shot")
    assertNotNil(Engine.entries["Strider Kick"], "Multi-Shot did not start Strider Kick")
end))

test("cast spine: Volley is tracked (30 s), starts nothing else; a repeat SUCCEEDED restarts the window (channel risk pinned)",
scenario(function()
    clock = BASE
    cast("Volley")
    assertEquals(1, #names(), "Volley starts only itself")
    near(Engine.entries["Volley"].endTime - clock, 30)
    M:Tick(clock + 0.1)
    assertNotNil(Display._byName["Volley"], "Volley is on the bar")
    -- RISK (real client, not provable in the sim): Volley is a channel. One
    -- UNIT_SPELLCAST_SUCCEEDED at the channel start is right; a second one at
    -- the channel's end (6 s later) restarts the 30 s window. Pinned as observed.
    clock = BASE + 6
    cast("Volley")
    near(Engine.entries["Volley"].endTime - clock, 30)
end))

test("cast spine: Feign Death, Rapid Fire and Bestial Wrath start nothing but themselves",
scenario(function()
    for _, spell in ipairs({ "Feign Death", "Rapid Fire", "Bestial Wrath" }) do
        clock = clock + 2
        wipe(Engine.entries)
        cast(spell)
        ctx(spell, function()
            assertEquals(1, #names())
            near(Engine.entries[spell].endTime - clock, COOLDOWN[spell])
        end)
    end
end))

test("cast spine: a cast in combat counts as an in-combat resolved cast; /fx status lists the live prediction",
scenario(function()
    local d = M:InitCastDiag()
    local seen, inSeen, resolved = d.seen, d.inSeen, d.resolved
    clock = BASE + 3
    cast("Aimed Shot")
    assertEquals(seen + 1, d.seen)
    assertEquals(inSeen + 1, d.inSeen, "InCombatLockdown() was sampled true")
    assertEquals(resolved + 1, d.resolved)
    local lines = statusLines()
    assertTrue(hasLine(lines, "Cooldown:"))
    assertTrue(hasLine(lines, "readTiers:"))
    assertTrue(hasLine(lines, "Aimed Shot"))
    assertTrue(hasLine(lines, "(predicted)"))
end))

-- ============================================================ ready edge ==
local function readAllScripted(now, script)
    local saved = {
        info = FX.Compat.GetSpellCooldownInfo, charges = FX.Compat.GetSpellCharges,
        dur = FX.Compat.GetSpellCooldownDurationObject,
        secretMode = FX.SecretState and FX.SecretState.cooldownsSecret,
    }
    FX.Compat.GetSpellCooldownInfo = function(key)
        return script[key] or { startTime = 0, duration = 0, isActive = false, isOnGCD = false }
    end
    FX.Compat.GetSpellCharges = function() return nil end
    FX.Compat.GetSpellCooldownDurationObject = function() return nil end
    if FX.SecretState then FX.SecretState.cooldownsSecret = nil end
    local ok, err = pcall(rig.saved.readAll, M)
    FX.Compat.GetSpellCooldownInfo = saved.info
    FX.Compat.GetSpellCharges = saved.charges
    FX.Compat.GetSpellCooldownDurationObject = saved.dur
    if FX.SecretState then FX.SecretState.cooldownsSecret = saved.secretMode end
    if not ok then error(err, 0) end
end

local spy
local function spyOn()
    spy = { display = {}, splash = {}, bus = {}, restore = {} }
    local function wrap(owner, key, bucket)
        local real = owner[key]
        owner[key] = function(self, name, ...)
            bucket[name] = (bucket[name] or 0) + 1
            return real(self, name, ...)
        end
        spy.restore[#spy.restore + 1] = function() owner[key] = real end
    end
    wrap(Display, "OnReady", spy.display)
    wrap(Splash, "OnReady", spy.splash)
    local fireBefore = FX.Fire
    FX.Fire = function(event, name, ...)
        if event == "FX_COOLDOWN_READY" then spy.bus[name] = (spy.bus[name] or 0) + 1 end
        if fireBefore then return fireBefore(event, name, ...) end
    end
    spy.restore[#spy.restore + 1] = function() FX.Fire = fireBefore end
end
local function spyOff()
    for _, r in ipairs(spy.restore) do r() end
end
local function pops(name)
    return spy.display[name] or 0, spy.splash[name] or 0, spy.bus[name] or 0
end

local function activeSplashIcons()
    local n = 0
    for _, slot in ipairs(Splash._icons or {}) do
        if slot.active and not slot.placeholder then n = n + 1 end
    end
    return n
end
local function activePulses()
    local n = 0
    for _, p in ipairs(Display.pulsePool or {}) do
        if p._endAt and p._endAt > clock then n = n + 1 end
    end
    return n
end
local function activeCastSplashes()
    local n = 0
    for _, s in ipairs(Display.splashPool or {}) do
        if s._endAt and s._endAt > clock then n = n + 1 end
    end
    return n
end

--- A scenario body with the Secondary Splash enabled and the ready spies on.
local function withSplash(body)
    return scenario(function()
        Splash:OnEnable()
        Splash:SetEnabled(false)
        Splash:SetEnabled(true)
        spyOn()
        local ok, err = pcall(body)
        spyOff()
        Splash:SetEnabled(false)
        Splash:Update(clock + 1000)
        if not ok then error(err, 0) end
    end)
end

local SPELL = "Bestial Wrath"

test("ready edge: a cast pops NOTHING for the whole grace (no pulse, no Secondary Splash, no bus); the cast splash is opt-in and never the ready splash -- issue #1",
withSplash(function()
    assertFalse(Display.frameState.hideCombat, "Hide-out-of-combat is off by default")
    clock = BASE + 100
    local t0 = clock
    cast(SPELL)
    for i = 0, 16 do                                  -- 4 s of beats, 0.25 s apart
        clock = t0 + i * 0.25
        M:Tick(clock)
        -- A ready read inside the grace proves nothing either.
        if i % 2 == 0 and i * 0.25 < 1.5 then readAllScripted(clock, {}) end
    end
    local d, s, b = pops(SPELL)
    assertEquals(0, d, "no bar pulse request")
    assertEquals(0, s, "no Secondary Splash pop")
    assertEquals(0, b, "no FX_COOLDOWN_READY")
    assertEquals(0, activePulses())
    assertEquals(0, activeSplashIcons())
    assertEquals(0, activeCastSplashes(), "SplashOnCast defaults off: no splash at the cast")
    assertNotNil(Engine.entries[SPELL], "the bar keeps the row")
    assertNotNil(Display._byName[SPELL])
    -- Opt-in: the cast splash plays on the BAR at the first sighting and
    -- still nothing of the ready side.
    Settings:Set("Cooldown", "SplashOnCast", true)
    wipe(Engine.entries)
    Display:Update({}, clock)
    clock = clock + 1
    cast(SPELL)
    M:Tick(clock + 0.1)
    assertEquals(1, activeCastSplashes(), "SplashOnCast on: the cast splash plays on the icon")
    assertEquals(0, activeSplashIcons(), "the Secondary Splash is a READY effect only")
    assertEquals(0, (select(3, pops(SPELL))))
end))

test("ready edge: ready read after the grace, inside the skew -> exactly ONE pop to bar pulse, Secondary Splash and bus; counted ready-from-read",
withSplash(function()
    clock = BASE + 200
    local t0 = clock
    local dur = Engine:BestDuration(SPELL)
    local m0 = Engine.stats.readyFromRead
    cast(SPELL)
    M:Tick(t0 + 0.1)                                   -- slot bound
    clock = t0 + dur - 0.4
    readAllScripted(clock, {})                         -- the game says READY, 0.4 s early
    local e = Engine.entries[SPELL]
    assertNotNil(e, "landed, not deleted")
    near(e.endTime, clock)
    assertEquals(m0 + 1, Engine.stats.readyFromRead)
    clock = clock + 0.1
    M:Tick(clock)                                       -- the next beat: the NORMAL pop
    local d, s, b = pops(SPELL)
    assertEquals(1, d); assertEquals(1, s); assertEquals(1, b)
    assertEquals(1, activePulses(), "the pulse plays on the bar")
    assertEquals(1, activeSplashIcons(), "the Secondary Splash window shows the icon")
    assertNil(Engine.entries[SPELL])
    -- Sound / message gates default OFF: nothing was printed by the pop.
    for _, l in ipairs(rig.printed) do
        assertNil(l:find("ready", 1, true), "a ready pop must not print: " .. l)
    end
    if Settings:IsRegistered("Sound") then
        assertEquals(false, Settings:GetDefault("Sound", "CooldownReadyEnable"))
    end
    if Settings:IsRegistered("SelfMsg") then
        assertEquals(false, Settings:GetDefault("SelfMsg", "ReadyChat"))
        assertEquals(false, Settings:GetDefault("SelfMsg", "ReadyBanner"))
    end
    for _ = 1, 10 do                                    -- later beats pop nothing more
        clock = clock + 0.3
        M:Tick(clock)
    end
    clock = t0 + dur + 1
    M:Tick(clock)
    d, s, b = pops(SPELL)
    assertEquals(1, d); assertEquals(1, s); assertEquals(1, b)
    assertTrue(hasLine(statusLines(), "ready-from-read " .. (m0 + 1)),
        "/fx status shows the ready-from-read counter")
end))

test("ready edge: ready read FAR before the predicted end -> the prediction is dropped silently (predictions-dropped), no pop",
withSplash(function()
    clock = BASE + 300
    local t0 = clock
    local p0 = Engine.stats.predictionsDropped
    cast(SPELL)
    M:Tick(t0 + 0.1)
    clock = t0 + 3                                      -- past the 1.6 s grace, 117 s early
    readAllScripted(clock, {})
    assertNil(Engine.entries[SPELL], "dropped")
    assertEquals(p0 + 1, Engine.stats.predictionsDropped)
    clock = clock + 0.1
    M:Tick(clock)
    local d, s, b = pops(SPELL)
    assertEquals(0, d); assertEquals(0, s); assertEquals(0, b)
    assertEquals(0, activePulses())
    assertEquals(0, activeSplashIcons())
    assertNil(Display._byName[SPELL], "the slot left the bar")
    assertTrue(hasLine(statusLines(), "predictions-dropped " .. (p0 + 1)),
        "/fx status shows the predictions-dropped counter")
end))

test("ready edge: an anchored window that the game ends early (a reset) pops once through the same path",
withSplash(function()
    clock = BASE + 400
    local t0 = clock
    local dur = Engine:BestDuration(SPELL)
    readAllScripted(t0 + 1, { [SPELL] = { startTime = t0, duration = dur,
        isActive = true, isOnGCD = false } })
    local e = Engine.entries[SPELL]
    assertNotNil(e); assertTrue(e.anchored)
    M:Tick(t0 + 1.1)
    clock = t0 + 50
    readAllScripted(clock, {})                          -- reset: ready at +50 s
    clock = clock + 0.1
    M:Tick(clock)
    local d, s, b = pops(SPELL)
    assertEquals(1, d); assertEquals(1, s); assertEquals(1, b)
    clock = t0 + dur + 1
    M:Tick(clock)
    assertEquals(1, (select(3, pops(SPELL))), "and only once")
end))

test("ready edge: a natural expiry pops once; a re-cast at the pop starts a fresh window that does not pop",
withSplash(function()
    clock = BASE + 500
    local t0 = clock
    local dur = Engine:BestDuration(SPELL)
    cast(SPELL)
    M:Tick(t0 + 0.1)
    clock = t0 + dur + 0.05
    M:Tick(clock)                                       -- Sweep pops at the end
    local d, s, b = pops(SPELL)
    assertEquals(1, d); assertEquals(1, s); assertEquals(1, b)
    cast(SPELL)                                         -- cast again right at the pop
    for _ = 1, 8 do
        clock = clock + 0.3
        M:Tick(clock)
    end
    d, s, b = pops(SPELL)
    assertEquals(1, d); assertEquals(1, s); assertEquals(1, b)
    assertNotNil(Engine.entries[SPELL], "the new window runs")
end))

test("wand / GCD 'active' flag creates no bar (1.0.2): GCD reads, plain zero numbers, a 3 s shared lockout, a 1.5 s secret-number flag; a 4 s one is the designed edge",
scenario(function()
    clock = BASE + 600
    local now = clock
    local st = Engine.stats
    local e0 = { st.edgesCreated, st.lockoutsSkipped, st.edgesPlainGuard, st.edgesNotPersistent }
    -- (a) a wand volley: EVERY tracked spell reads the 1.5 s GCD window.
    local gcd = {}
    for name in pairs(Engine.tracked) do
        gcd[name] = { startTime = now - 0.4, duration = 1.5, isActive = true, isOnGCD = true }
    end
    for i = 1, 4 do
        clock = now + i * 0.25
        readAllScripted(clock, gcd)
        M:Tick(clock)
    end
    assertEquals(0, #names(), "GCD reads made no entry")
    -- (b) the plain active bit with plain zero numbers (lockout noise).
    local noise = {}
    for name in pairs(Engine.tracked) do
        noise[name] = { startTime = 0, duration = 0, isActive = true, isOnGCD = false }
    end
    for i = 1, 8 do
        clock = now + 2 + i * 0.25
        readAllScripted(clock, noise)
    end
    assertEquals(0, #names(), "an active bit over plain zero numbers made no entry")
    assertTrue(st.edgesPlainGuard > e0[3], "the plain-number guard counted it")
    -- (c) a 3 s shared lockout on every spell (the wand's shared recovery).
    local lock = {}
    for name in pairs(Engine.tracked) do
        lock[name] = { startTime = now + 8, duration = 3, isActive = true, isOnGCD = false }
    end
    clock = now + 9
    readAllScripted(clock, lock)
    assertEquals(0, #names(), "the shared lockout anchored nothing")
    assertTrue(st.lockoutsSkipped > e0[2], "lockout reads are counted")
    -- (d) secret numbers + an active bit that lasts a wand's 1.5 s only: the
    -- edge fallback needs MIN_COOLDOWN of persistence, so no bar.
    FX.Compat.PlainOrNil = function(v)
        if v == SECRET then return nil end
        return rig.saved.plain(v)
    end
    local secretActive, secretIdle = {}, {}
    for name in pairs(Engine.tracked) do
        secretActive[name] = { startTime = SECRET, duration = SECRET, isActive = true, isOnGCD = false }
        secretIdle[name] = { startTime = SECRET, duration = SECRET, isActive = false, isOnGCD = false }
    end
    for i = 0, 3 do
        clock = now + 20 + i * 0.5                      -- active for 1.5 s ...
        readAllScripted(clock, secretActive)
    end
    clock = now + 21.6
    readAllScripted(clock, secretIdle)                   -- ... then over
    assertEquals(0, #names(), "a 1.5 s active flag with secret numbers made no bar")
    assertTrue(st.edgesNotPersistent > e0[4], "episodes shorter than a cooldown are counted")
    assertEquals(e0[1], st.edgesCreated, "no edge entry")
    -- (e) a flag that DOES persist >= MIN_COOLDOWN is the designed edge: the
    -- guards are not simply dead.
    for i = 0, 8 do
        clock = now + 30 + i * 0.5
        readAllScripted(clock, { ["Feign Death"] = secretActive["Feign Death"] })
    end
    assertNotNil(Engine.entries["Feign Death"], "a 4 s active, number-less cooldown is an edge entry")
    assertEquals("edge", Engine.entries["Feign Death"].source)
end))

test("ready edge: an 'edge' entry that no plain read anchored dies in silence (no pop, no splash, no bus)",
withSplash(function()
    clock = BASE + 700
    local e = Engine:OnActiveEdge("Feign Death", clock)
    assertNotNil(e)
    M:Tick(clock + 0.1)
    clock = clock + e.duration + 0.5
    M:Tick(clock)
    local d, s, b = pops("Feign Death")
    assertEquals(0, d); assertEquals(0, s); assertEquals(0, b)
    assertNil(Engine.entries["Feign Death"])
end))

-- ================================================================= status ==
test("status: the Cooldown module's /fx status lines print without error with live and with empty bars",
scenario(function()
    clock = BASE + 800
    assertTrue(hasLine(statusLines(), "Cooldown:"))
    cast("Aimed Shot"); cast("Freezing Trap")
    M:Tick(clock + 0.1)
    local lines = statusLines()
    assertTrue(hasLine(lines, "Freezing Trap"))
    assertTrue(hasLine(lines, "Multi-Shot"))
    local direct = {}
    FX.Print = function(msg) direct[#direct + 1] = tostring(msg) end
    local ok, err = pcall(M.Status, M)
    assertTrue(ok, tostring(err))
    assertTrue(#direct >= 3, "Module:Status prints its block")
    for _, l in ipairs(direct) do assertNil(l:find("ff5555", 1, true)) end
end))
