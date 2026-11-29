-- addon/Forte_Timer/tests/test_rapid_killing.lua
-- The Hunter proc Rapid Killing on the Spell Timer (2026-11-29). The proc is
-- NOT a cast: nothing the player presses starts it, so no cast row is ever
-- predicted. It reaches the panel the only way a no-cast aura does -- the
-- player aura sweep (`Reconcile:SweepBulk("player", "HELPFUL")`, the pass
-- UNIT_AURA's out-of-combat bulk leg and PLAYER_REGEN_ENABLED's `SweepAll`
-- both run) finds a HELPFUL aura whose NAME the registry tracks and inserts a
-- self row (targetKey "none") from the aura's own window. So the registry
-- entry (data row -> `Registry:Build`) and its kind band are the whole
-- registration; there is no allow-list.
--
-- The charge is spent by the next Aimed / Arcane / Serpent shot, which ends
-- the buff long before 20 s: the row retires through the same absence fact
-- every consumed aura uses (`SweepUnit` -> `Rows:OnAuraAbsent`), once the
-- BUFF_DELAY grace is over and more than MAXLAG of the window is left.
--
-- Real paths throughout: the generated Hunter data, `Registry:Build`, the real
-- Reconcile sweeps over injected readers (the Arcane Blast test's idiom in
-- test_rows.lua), the settings store -> Module options -> `Rows:Sorted` for
-- the two display filters. Name-keyed except the one pin assertion.

local FX = ForteXorcist
local M = FX.Timer.Module
local Rows = FX.Timer.Rows
local Laws = FX.Timer.Laws
local Casts = FX.Timer.Casts
local Registry = FX.Timer.Registry
local Reconcile = FX.Timer.Reconcile
local ST = FX.Settings

FX.LoadClassAddOn("HUNTER")

local NAME = "Rapid Killing"
local MOD = "SpellTimer"
local BASE = 31000

local function near(actual, expected)
    assertTrue(math.abs(actual - expected) < 1e-6,
        tostring(actual) .. " ~= " .. tostring(expected))
end

local function buildHunter()
    Registry:AttachStorage({})
    local n = Registry:Build("HUNTER")
    assertTrue(n and n > 0)
    return n
end

--- One rig: a controllable player aura list behind the Reconcile readers, an
--- injected clock, no combat. `held` maps aura name -> AuraData; `byIndex`
--- enumerates it for the bulk leg, `byName` answers the per-row leg
--- (`false` = "I looked, no such aura").
local function withRig(fn)
    local saved = {
        readers = Reconcile.readers, inCombat = Reconcile.inCombat,
        liveness = Reconcile.liveness, rowsLiveness = Rows.liveness,
        now = Casts.now, getTime = _G.GetTime, options = Rows.options,
    }
    local clock = { BASE }
    local held, order = {}, {}
    Casts.now = function() return clock[1] end
    _G.GetTime = function() return clock[1] end
    buildHunter()
    if not M.options then M:OnEnable() end
    Rows.options = M.options
    Rows:Clear()
    Reconcile.inCombat = function() return false end
    Reconcile:Init(Rows, M.options)
    Reconcile.readers = {
        byName = function(_, name) return held[name] or false end,
        byIndex = function(_, i)
            local n = 0
            for _, k in ipairs(order) do
                if held[k] then
                    n = n + 1
                    if n == i then return held[k] end
                end
            end
            return nil
        end,
    }
    local rig = { clock = clock }
    --- The buff lands on the player now: one charge, 20 s window.
    function rig.proc()
        local a = { name = NAME, spellId = 415407, duration = 20,
            expirationTime = clock[1] + 20, applications = 1 }
        if not held[NAME] then order[#order + 1] = NAME end
        held[NAME] = a
        return a
    end
    --- The next shot spent the charge: the aura is gone.
    function rig.spend() held[NAME] = nil end
    local ok, err = pcall(fn, rig)
    ST:Set(MOD, "ShowSelf", true)
    ST:Set(MOD, "ExcludeSpells", "")
    Rows:Clear()
    Reconcile.readers, Reconcile.inCombat = saved.readers, saved.inCombat
    Reconcile.liveness, Rows.liveness = saved.liveness, saved.rowsLiveness
    Casts.now, _G.GetTime, Rows.options = saved.now, saved.getTime, saved.options
    Registry:AttachStorage(FX.db and FX.db.timer and FX.db.timer.learned or {})
    Registry:Build(FX._playerClass)
    if not ok then error(err, 0) end
end

--- Rows of the name still drawn as a live window (NORMAL). A row the sweep has
--- retired sits in REMOVE (fading out, still in the array) and is not live.
local function liveRows()
    local n = 0
    for i = 1, Rows.rows_n do
        local r = Rows.rows[i]
        if r and r.name == NAME and r.state == Laws.NORMAL then n = n + 1 end
    end
    return n
end

-- ----------------------------------------------------------------- registry --

test("the registry carries Rapid Killing: SelfBuff, 20 s, self window", function()
    withRig(function()
        local e = Registry.entries[NAME]
        assertNotNil(e, "the Hunter registry has no Rapid Killing entry")
        assertEquals("SelfBuff", e.kind)
        near(e.duration, 20)
        assertTrue(Registry.IsNoTarget(NAME), "a self buff keys 'none'")
        assertTrue(Registry.IsTracked(NAME), "the sweep adopts only tracked names")
        assertEquals("SelfBuff", Registry.KindFor(NAME))
        assertEquals(415407, e.dataId, "the pin: the 20 s buff row")
    end)
end)

test("the kind band reads the name shape, not a registry entry", function()
    -- `^Rapid Fire` / `^Rapid Regeneration` do not reach this name; before the
    -- `^Rapid Killing` term it fell through to Default (the neutral colour).
    assertEquals("SelfBuff", Registry._kindFor(NAME))
    assertEquals("SelfBuff", Registry._kindFor("Rapid Fire"))
end)

-- ------------------------------------------------------------------ adoption --

test("the player aura sweep creates ONE self row with the 20 s window", function()
    withRig(function(rig)
        local aura = rig.proc()
        assertEquals(0, liveRows())
        local touched, added = Reconcile:SweepBulk("player", "HELPFUL", BASE)
        assertEquals(1, touched)
        assertEquals(1, added, "adopted as a NEW row")
        local row = Rows:Find(NAME, "none")
        assertNotNil(row, "the player aura drew no Timer row")
        assertEquals("none", row.targetKey, "a self row is keyed 'none'")
        assertEquals("SelfBuff", row.kind)
        near(row.total, 20)
        near(row.expireAt, aura.expirationTime)
        assertEquals(Laws.NORMAL, row.state)
        assertEquals(1, liveRows())
        -- A second sweep of the SAME aura changes nothing: still one row.
        Reconcile:SweepBulk("player", "HELPFUL", BASE + 0.5)
        Reconcile:SweepUnit("player", "HELPFUL", BASE + 0.5)
        assertEquals(1, liveRows())
        assertEquals(1, Rows:Count())
    end)
end)

test("the PLAYER_REGEN_ENABLED sweep adopts a proc seen out of combat", function()
    withRig(function(rig)
        rig.proc()
        local f = M._eventFrame
        local h = f and f:GetScript("OnEvent")
        assertNotNil(h, "the Timer's event script")
        h(f, "PLAYER_REGEN_ENABLED")
        assertEquals(1, liveRows(), "the full sweep is the adoption path")
        assertNotNil(Rows:Find(NAME, "none"))
    end)
end)

test("no aura, no row: a proc nobody saw is never invented", function()
    withRig(function()
        Reconcile:SweepBulk("player", "HELPFUL", BASE)
        Reconcile:SweepUnit("player", "HELPFUL", BASE)
        assertEquals(0, Rows:Count())
    end)
end)

-- ---------------------------------------------------------- display filters --

test("'Show timers on yourself' off hides the row; on shows it", function()
    withRig(function(rig)
        rig.proc()
        Reconcile:SweepBulk("player", "HELPFUL", BASE)
        local _, n = Rows:Sorted({}, BASE + 1)
        assertEquals(1, n, "shown by default")
        ST:Set(MOD, "ShowSelf", false)
        assertFalse(M.options.showSelf)
        _, n = Rows:Sorted({}, BASE + 1)
        assertEquals(0, n, "a self row is hidden with the option off")
        assertEquals(1, Rows:Count(), "hidden, not deleted")
        ST:Set(MOD, "ShowSelf", true)
        _, n = Rows:Sorted({}, BASE + 1)
        assertEquals(1, n)
    end)
end)

test("the Excluded-spells list hides the row", function()
    withRig(function(rig)
        rig.proc()
        Reconcile:SweepBulk("player", "HELPFUL", BASE)
        ST:Set(MOD, "ExcludeSpells", NAME)
        local _, n = Rows:Sorted({}, BASE + 1)
        assertEquals(0, n, "excluded by name")
        assertEquals(1, Rows:Count(), "hidden, not deleted")
        ST:Set(MOD, "ExcludeSpells", "")
        _, n = Rows:Sorted({}, BASE + 1)
        assertEquals(1, n)
    end)
end)

-- --------------------------------------------------------------- retirement --

test("a spent charge retires the row once the grace is over, long before 20 s", function()
    withRig(function(rig)
        rig.proc()
        Reconcile:SweepBulk("player", "HELPFUL", BASE)
        local row = Rows:Find(NAME, "none")
        assertNotNil(row)
        rig.spend()                                   -- the next shot ate it
        -- Inside BUFF_DELAY the row is not yet judgeable (the grace every
        -- aura row rides: a fresh window may not be visible to the read yet).
        Reconcile:SweepUnit("player", "HELPFUL", BASE + Laws.BUFF_DELAY - 1)
        assertEquals(Laws.NORMAL, row.state, "inside the grace")
        local before = Reconcile.counts.removed
        -- Past the grace, 14 s of the window left: the absence fact retires it.
        Reconcile:SweepUnit("player", "HELPFUL", BASE + Laws.BUFF_DELAY + 2)
        assertEquals(Laws.REMOVE, row.state, "a consumed proc is retired")
        assertEquals(before + 1, Reconcile.counts.removed)
        assertEquals(0, liveRows())
    end)
end)

test("a spent charge is retired by the module's own Logic pass", function()
    withRig(function(rig)
        rig.proc()
        Reconcile:SweepBulk("player", "HELPFUL", BASE)
        local row = Rows:Find(NAME, "none")
        assertNotNil(row)
        rig.spend()
        rig.clock[1] = BASE + Laws.BUFF_DELAY + 2
        M:Logic()                                     -- the 0.5 s safety sweep
        assertEquals(Laws.REMOVE, row.state)
    end)
end)

test("an unspent proc rides its window out and expires at 20 s", function()
    withRig(function(rig)
        rig.proc()
        Reconcile:SweepBulk("player", "HELPFUL", BASE)
        local row = Rows:Find(NAME, "none")
        assertNotNil(row)
        -- The aura is still on the player through the window: sweeps keep it.
        Reconcile:SweepUnit("player", "HELPFUL", BASE + 10)
        assertEquals(Laws.NORMAL, row.state)
        Rows:Sweep(BASE + 19.9)
        assertEquals(Laws.NORMAL, row.state, "still up before 20 s")
        Rows:Sweep(BASE + 20.1)
        assertEquals(Laws.FADING, row.state, "the window is over at 20 s")
        Rows:Sweep(BASE + 60)
        assertNil(Rows:Find(NAME, "none"), "and the row is deleted")
        assertEquals(0, Rows:Count())
    end)
end)

test("a second proc while the first is up refreshes: still ONE row", function()
    withRig(function(rig)
        rig.proc()
        Reconcile:SweepBulk("player", "HELPFUL", BASE)
        local row = Rows:Find(NAME, "none")
        assertNotNil(row)
        near(row.expireAt, BASE + 20)
        -- 8 s later another kill re-applies the buff (fresh 20 s, one charge).
        rig.clock[1] = BASE + 8
        rig.proc()
        Reconcile:SweepBulk("player", "HELPFUL", BASE + 8)
        Reconcile:SweepUnit("player", "HELPFUL", BASE + 8)
        assertEquals(1, liveRows(), "one live row, not two")
        assertEquals(1, Rows:Count())
        local now = Rows:Find(NAME, "none")
        assertNotNil(now)
        near(now.expireAt, BASE + 28)
    end)
end)
