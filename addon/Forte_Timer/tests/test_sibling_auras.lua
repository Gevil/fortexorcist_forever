-- addon/Forte_Timer/tests/test_sibling_auras.lua
-- Owner bug report 2026-12-05 (screenshot): the Spell Timer drew FOUR identical
-- full-length bars labelled "Trueshot Aura" (a 30 min Hunter party aura,
-- `[20906] noTarget durationMs 1800000`) with several hunters in range.
--
-- The mechanism: the player then carries several HELPFUL auras of the SAME
-- NAME (one per source), each with its own expirationTime and the same
-- duration. Every sweep fed each of them to the one `(name, "none")` row; a
-- sibling SHORTER than the row's window by more than MAXLAG took the REFRESH
-- arm (fade the old row, insert a fresh one) and the next sibling took EXTEND,
-- so the 2 Hz sweep flip-flopped and left a pile of fading + live rows.
--
-- Driven through the real paths: `Reconcile:SweepAll` / `SweepBulk` /
-- `SweepUnit` over injected readers (test_rapid_killing.lua's rig, with a
-- bulk list instead of a one-aura map), the generated Hunter data, the real
-- Registry and Rows.

local FX = ForteXorcist
local M = FX.Timer.Module
local Rows = FX.Timer.Rows
local Laws = FX.Timer.Laws
local Casts = FX.Timer.Casts
local Registry = FX.Timer.Registry
local Reconcile = FX.Timer.Reconcile
local ST = FX.Settings

FX.LoadClassAddOn("HUNTER")

local NAME = "Trueshot Aura"
local TOTAL = 1800
local BASE = 52000

local function near(actual, expected)
    assertTrue(math.abs(actual - expected) < 1e-6,
        tostring(actual) .. " ~= " .. tostring(expected))
end

--- One rig: `rig.auras` is the player's HELPFUL list (the bulk reader's
--- answer, in order); the by-name reader answers the FIRST aura of that
--- name, which is the client behaviour the fix must survive (whether the real
--- client does exactly that is the one thing only the live client confirms).
local function withRig(fn)
    local saved = {
        readers = Reconcile.readers, inCombat = Reconcile.inCombat,
        liveness = Reconcile.liveness, rowsLiveness = Rows.liveness,
        now = Casts.now, getTime = _G.GetTime, options = Rows.options,
    }
    local clock = { BASE }
    Casts.now = function() return clock[1] end
    _G.GetTime = function() return clock[1] end
    Registry:AttachStorage({})
    assertTrue((Registry:Build("HUNTER") or 0) > 0)
    if not M.options then M:OnEnable() end
    Rows.options = M.options
    Rows:Clear()
    Reconcile.inCombat = function() return false end
    Reconcile:Init(Rows, M.options)
    local rig = { clock = clock, auras = {} }
    Reconcile.readers = {
        byName = function(_, name)
            for _, a in ipairs(rig.auras) do
                if a.name == name then return a end
            end
            return false
        end,
        -- NO `bulk` reader: `Reconcile`'s `call()` classifies a returned LIST
        -- by its (absent) `expirationTime`, i.e. as "secret", so on the real
        -- client the bulk answer is always discarded and the byIndex
        -- enumeration below IS the production path (reported, not changed).
        byIndex = function(_, i) return rig.auras[i] end,
    }
    --- A sibling aura of NAME: `life` seconds of its `TOTAL` window left.
    function rig.sibling(life, total, name)
        local a = { name = name or NAME, spellId = 20906,
            duration = total or TOTAL, expirationTime = clock[1] + life,
            applications = 0 }
        rig.auras[#rig.auras + 1] = a
        return a
    end
    --- Rows of `name` in the array in ANY state (live and still fading).
    function rig.countAll(name)
        local n = 0
        for i = 1, Rows.rows_n do
            local r = Rows.rows[i]
            if r and r.name == (name or NAME) then n = n + 1 end
        end
        return n
    end
    function rig.countLive(name)
        local n = 0
        for i = 1, Rows.rows_n do
            local r = Rows.rows[i]
            if r and r.name == (name or NAME) and r.state <= Laws.REMOVE
                and r.state >= Laws.NORMAL then
                n = n + 1
            end
        end
        return n
    end
    local ok, err = pcall(fn, rig)
    ST:Set("SpellTimer", "ShowSelf", true)
    Rows:Clear()
    Reconcile.readers, Reconcile.inCombat = saved.readers, saved.inCombat
    Reconcile.liveness, Rows.liveness = saved.liveness, saved.rowsLiveness
    Casts.now, _G.GetTime, Rows.options = saved.now, saved.getTime, saved.options
    Registry:AttachStorage(FX.db and FX.db.timer and FX.db.timer.learned or {})
    Registry:Build(FX._playerClass)
    if not ok then error(err, 0) end
end

--- Run `steps` full sweeps 0.5 s apart; assert the row count of NAME is
--- exactly `want` (every state) after each, and return the per-step counts.
local function sweepAndCount(rig, steps, want)
    local seen = {}
    for i = 1, steps do
        rig.clock[1] = rig.clock[1] + 0.5
        Reconcile:SweepAll(rig.clock[1])
        seen[#seen + 1] = rig.countAll() .. "/" .. rig.countLive()
        if want then
            assertEquals(want, rig.countAll(),
                "step " .. i .. " rows of " .. NAME .. " (all/live per step: "
                .. table.concat(seen, " ") .. ")")
        end
    end
    return seen
end

-- ------------------------------------------------------------------- repro --

test("the registry tracks Trueshot Aura as a no-target self buff", function()
    withRig(function()
        assertTrue(Registry.IsTracked(NAME))
        assertTrue(Registry.IsNoTarget(NAME))
    end)
end)

test("four same-named sibling auras, shortest first: ONE row at every sweep", function()
    withRig(function(rig)
        -- four hunters: 25, 27, 29 and 30 min left; by-name returns the first.
        rig.sibling(1500) rig.sibling(1620) rig.sibling(1740) rig.sibling(1800)
        sweepAndCount(rig, 12, 1)
        assertEquals(1, rig.countLive())
        local row = Rows:Find(NAME, "none")
        assertNotNil(row)
        -- the row wears the effective buff: the LATEST expiry.
        near(row.expireAt, BASE + 1800)
    end)
end)

test("sibling order does not matter (longest first, shuffled, same total)", function()
    for _, lives in ipairs({
        { 1800, 1740, 1620, 1500 },
        { 1620, 1800, 1500, 1740 },
        { 1740, 1500, 1800 },
    }) do
        withRig(function(rig)
            for _, life in ipairs(lives) do rig.sibling(life) end
            sweepAndCount(rig, 10, 1)
            near(Rows:Find(NAME, "none").expireAt, BASE + 1800)
        end)
    end
end)

test("the bulk leg alone collapses siblings to the latest expiry", function()
    withRig(function(rig)
        rig.sibling(1500) rig.sibling(1800) rig.sibling(1620)
        for i = 1, 8 do
            rig.clock[1] = BASE + i * 0.5
            Reconcile:SweepBulk("player", "HELPFUL", rig.clock[1])
            assertEquals(1, rig.countAll(), "bulk sweep " .. i)
        end
        near(Rows:Find(NAME, "none").expireAt, BASE + 1800)
    end)
end)

test("the by-name leg alone never shortens a row onto a sibling's expiry", function()
    withRig(function(rig)
        rig.sibling(1500) rig.sibling(1800)
        Reconcile:SweepBulk("player", "HELPFUL", BASE)
        local row = Rows:Find(NAME, "none")
        near(row.expireAt, BASE + 1800)
        for i = 1, 8 do
            rig.clock[1] = BASE + i * 0.5
            Reconcile:SweepUnit("player", "HELPFUL", rig.clock[1])
            assertEquals(1, rig.countAll(), "unit sweep " .. i)
            assertEquals(Laws.NORMAL, row.state)
        end
        near(row.expireAt, BASE + 1800)
    end)
end)

test("a lone aura of the name is untouched by the collapse", function()
    withRig(function(rig)
        rig.sibling(1800)
        sweepAndCount(rig, 6, 1)
        near(Rows:Find(NAME, "none").expireAt, BASE + 1800)
        assertEquals(1, rig.countLive())
    end)
end)

test("two different registered names in one list each keep their own row", function()
    withRig(function(rig)
        local other = "Rapid Fire"
        rig.sibling(1500) rig.sibling(1800)
        rig.sibling(10, 15, other) rig.sibling(14, 15, other)
        sweepAndCount(rig, 6)
        assertEquals(1, rig.countAll(NAME))
        assertEquals(1, rig.countAll(other))
        near(Rows:Find(other, "none").expireAt, BASE + 14)
    end)
end)

test("non-plain aura fields are skipped, as before the collapse", function()
    withRig(function(rig)
        rig.sibling(1800)
        rig.auras[#rig.auras + 1] = { name = NAME, duration = TOTAL,
            expirationTime = "secret" }
        rig.auras[#rig.auras + 1] = { name = NAME, duration = TOTAL }
        rig.auras[#rig.auras + 1] = { duration = TOTAL,
            expirationTime = BASE + 1900 }
        sweepAndCount(rig, 4, 1)
        near(Rows:Find(NAME, "none").expireAt, BASE + 1800)
    end)
end)

-- ---------------------------------------------------- genuine re-applications --

test("a genuine re-application (LATER expiry) still extends the one row", function()
    withRig(function(rig)
        local a = rig.sibling(600)
        Reconcile:SweepAll(BASE)
        local row = Rows:Find(NAME, "none")
        near(row.expireAt, BASE + 600)
        rig.clock[1] = BASE + 300
        a.expirationTime = BASE + 300 + TOTAL      -- recast: fresh full window
        local before = Reconcile.counts.extended
        Reconcile:SweepAll(rig.clock[1])
        assertEquals(1, rig.countAll())
        near(row.expireAt, BASE + 300 + TOTAL)
        assertEquals(Laws.NORMAL, row.state)
        assertTrue(Reconcile.counts.extended > before, "counted as an extend")
    end)
end)

test("a shorter re-apply of a DIFFERENT total still refreshes", function()
    withRig(function(rig)
        local a = rig.sibling(1800)
        Reconcile:SweepAll(BASE)
        local row = Rows:Find(NAME, "none")
        assertNotNil(row)
        rig.clock[1] = BASE + 1
        a.duration, a.expirationTime = 600, BASE + 1 + 600  -- a 10 min rank
        local before = Reconcile.counts.refreshed
        Reconcile:SweepBulk("player", "HELPFUL", rig.clock[1])
        assertEquals(Laws.REMOVE, row.state, "the old row is faded")
        assertEquals(2, rig.countAll(), "old (fading) + fresh")
        local fresh = Rows:Find(NAME, "none")
        assertEquals(Laws.NORMAL, fresh.state, "the fresh row is the live one")
        assertTrue(fresh ~= row)
        near(fresh.expireAt, BASE + 1 + 600)
        -- (the bulk leg's verdicts are not counted; only SweepRow counts)
    end)
end)

test("OnAuraFact: the sibling guard is self rows with an equal total only", function()
    withRig(function(rig)
        -- self row, equal total, shorter fact: sibling => kept, nothing moves
        local row = Rows:InsertFromAura(NAME, "none", BASE + 1800, TOTAL, 0,
            "player", nil, BASE)
        local verdict = Rows:OnAuraFact(row, BASE + 1500, TOTAL, 0, BASE,
            "player")
        assertEquals("kept", verdict)
        assertEquals(1, rig.countAll())
        assertEquals(Laws.NORMAL, row.state)
        near(row.expireAt, BASE + 1800)
        -- total within the small tolerance is still the same buff
        verdict = Rows:OnAuraFact(row, BASE + 1500, TOTAL + 0.4, 0, BASE,
            "player")
        assertEquals("kept", verdict)
        -- a clearly different total is a re-application: refresh as before
        verdict = Rows:OnAuraFact(row, BASE + 1500, 1500, 0, BASE, "player")
        assertEquals("refresh", verdict)
        assertEquals(Laws.REMOVE, row.state)
        assertEquals(2, rig.countAll())
    end)
end)

test("a target debuff's refresh is unchanged (same total, shorter fact)", function()
    withRig(function(rig)
        local spell = "Serpent Sting"
        local row = Rows:InsertFromAura(spell, "Vile Poacher", BASE + 15, 15,
            0, "target", nil, BASE)
        assertNotNil(row)
        local verdict = Rows:OnAuraFact(row, BASE + 8, 15, 0, BASE, "target")
        assertEquals("refresh", verdict)
        assertEquals(Laws.REMOVE, row.state)
        assertEquals(2, rig.countAll(spell))
    end)
end)

test("a self row without a plain fact total still refreshes", function()
    withRig(function(rig)
        local row = Rows:InsertFromAura(NAME, "none", BASE + 1800, TOTAL, 0,
            "player", nil, BASE)
        local verdict = Rows:OnAuraFact(row, BASE + 1500, nil, 0, BASE,
            "player")
        assertEquals("refresh", verdict)
        assertEquals(Laws.REMOVE, row.state)
    end)
end)

-- --------------------------- 2026-12-06: the pile that survived 1.0.7 --------
-- The owner still saw identical full-length "Trueshot Aura" bars after 1.0.7.
-- Reproduced on uiforever through the REAL readers: a PERMANENT sibling (no
-- expiry, `expirationTime = 0`) or a sibling of ANOTHER total, listed before
-- the timed one, made the refresh arm mint a row with total 0 (a full bar,
-- no time text -- the screenshot) and the fading husk then re-refreshed on
-- every sweep: one more row per sweep. The tests start from a PREDICTED cast
-- row, as in the game (you cast the aura, then the sweep meets the siblings).

local function castRow()
    local row = Rows:InsertFromCast(NAME, "none", TOTAL, BASE, BASE, 1, "SelfBuff")
    assertNotNil(row)
    assertTrue(row.predicted, "a cast row is a prediction until a fact confirms it")
    return row
end

local function permanent(rig)
    rig.auras[#rig.auras + 1] = { name = NAME, spellId = 20906, duration = 0,
        expirationTime = 0, applications = 0 }
end

test("permanent siblings, any order, never pile up rows or make a zero-length bar",
function()
    local shapes = {
        function(rig) permanent(rig) rig.sibling(1500) end,               -- permanent FIRST
        function(rig) rig.sibling(1500) permanent(rig) end,
        function(rig) permanent(rig) permanent(rig) permanent(rig) end,   -- only permanent
        function(rig) permanent(rig) rig.sibling(1500) permanent(rig) end,
    }
    for n, build in ipairs(shapes) do
        withRig(function(rig)
            castRow()
            build(rig)
            local seen = sweepAndCount(rig, 14, 1)
            local row = Rows:Find(NAME, "none")
            assertNotNil(row, "shape " .. n .. " lost its row")
            assertEquals(Laws.NORMAL, row.state, "shape " .. n)
            assertTrue(row.total > 0, "shape " .. n .. ": a zero-length bar "
                .. "(total " .. tostring(row.total) .. "); " .. table.concat(seen, " "))
        end)
    end
end)

test("siblings of DIFFERENT totals (1800 / 3600) keep one row across sweeps",
function()
    withRig(function(rig)
        castRow()
        rig.sibling(1500, 1800) rig.sibling(3000, 3600) rig.sibling(900, 1800)
        sweepAndCount(rig, 14, 1)
        assertEquals(1, rig.countLive())
    end)
end)

test("a row already replaced by a refresh never replaces itself again", function()
    withRig(function(rig)
        local old = Rows:InsertFromAura(NAME, "none", BASE + 1800, TOTAL, 0,
            "player", nil, BASE)
        assertEquals("refresh", Rows:OnAuraFact(old, BASE + 1500, 1500, 0, BASE,
            "player"))
        assertEquals(Laws.REMOVE, old.state)
        assertEquals(2, rig.countAll(), "the fading husk + the fresh row")
        for i = 1, 8 do
            assertEquals("kept", Rows:OnAuraFact(old, BASE + 1500, 1500, 0,
                BASE + i, "player"), "husk read " .. i)
        end
        assertEquals(2, rig.countAll(), "the husk spawned nothing")
        -- a target row's husk, too (the law is not self-row only)
        local spell = "Serpent Sting"
        local dot = Rows:InsertFromAura(spell, "Vile Poacher", BASE + 15, 15, 0,
            "target", nil, BASE)
        assertEquals("refresh", Rows:OnAuraFact(dot, BASE + 8, 15, 0, BASE, "target"))
        assertEquals("kept", Rows:OnAuraFact(dot, BASE + 8, 15, 0, BASE + 1, "target"))
        assertEquals(2, rig.countAll(spell))
    end)
end)

test("a permanent fact never rewrites a timed row (self or target)", function()
    withRig(function(rig)
        local row = Rows:InsertFromAura(NAME, "none", BASE + 1800, TOTAL, 0,
            "player", nil, BASE)
        assertEquals("kept", Rows:OnAuraFact(row, 0, nil, 0, BASE, "player"))
        assertEquals("kept", Rows:OnAuraFact(row, 0, 0, 0, BASE + 1, "player"))
        near(row.expireAt, BASE + 1800)
        assertEquals(TOTAL, row.total)
        assertEquals(Laws.NORMAL, row.state)
        assertEquals(1, rig.countAll())
        local spell = "Serpent Sting"
        local dot = Rows:InsertFromAura(spell, "Vile Poacher", BASE + 15, 15, 0,
            "target", nil, BASE)
        assertEquals("kept", Rows:OnAuraFact(dot, 0, nil, 0, BASE, "target"))
        assertEquals(1, rig.countAll(spell))
    end)
end)

test("the by-name leg: a CONFIRMED self row ignores a shorter sibling, a PREDICTED one is corrected",
function()
    withRig(function(rig)
        -- confirmed by an earlier aura read: the by-name sibling (10 min, a
        -- different total) is one voice of many and moves nothing.
        local row = Rows:InsertFromAura(NAME, "none", BASE + 1800, TOTAL, 0,
            "player", nil, BASE)
        rig.sibling(600, 600)
        Reconcile:SweepUnit("player", "HELPFUL", BASE + 1)
        assertEquals(1, rig.countAll())
        assertEquals(Laws.NORMAL, row.state)
        near(row.expireAt, BASE + 1800)
    end)
    withRig(function(rig)
        -- still a prediction: its first fact corrects it, as before 1.0.8
        -- (a prediction that was simply too long, Rapid Fire 15 s vs 10 s).
        local row = castRow()
        rig.sibling(600, 600)
        Reconcile:SweepUnit("player", "HELPFUL", BASE + 1)
        assertEquals(Laws.REMOVE, row.state, "the over-long prediction is replaced")
        assertEquals(2, rig.countAll(), "husk + the corrected row")
        -- (the rig stamps the sibling's expiry from ITS clock, BASE + 600)
        near(Rows:Find(NAME, "none").expireAt, BASE + 600)
    end)
end)

-- -------------------------------------------------------------- owned rows --

test("an owned row (hawks, totems) is still skipped by the unit sweep", function()
    withRig(function(rig)
        local OWNER, OWNED = "SiblingTestOwner", "Sibling Owned Self"
        Casts:DeclareOwnedRows({ OWNED }, OWNER, function() return true end)
        local owned = Rows:InsertFromCast(OWNED, "none", 18, BASE, BASE, 1,
            "SelfBuff")
        rig.sibling(10, 18, OWNED) rig.sibling(14, 18, OWNED)
        rig.clock[1] = BASE + Laws.BUFF_DELAY + 1
        Reconcile:SweepUnit("player", "HELPFUL", rig.clock[1])
        Casts:UndeclareOwnedRows(OWNER)
        assertEquals(Laws.NORMAL, owned.state, "no aura read judges it")
        assertEquals(1, rig.countAll(OWNED))
    end)
end)

-- --------------------------------------------------------------- allocation --

--- Bytes allocated per call of `fn` over `n` calls (GC stopped, warmed).
local function bytesPerCall(n, fn)
    fn() fn()
    collectgarbage("collect")
    collectgarbage("stop")
    collectgarbage("count")
    local g0 = collectgarbage("count")
    for _ = 1, n do fn() end
    local grown = collectgarbage("count") - g0
    collectgarbage("restart")
    return grown * 1024 / n
end

test("the collapse allocates nothing: 4 siblings cost what an empty list costs", function()
    withRig(function(rig)
        -- the sim's UnitGUID builds a fresh string per call (a READER cost,
        -- not the sweep's): pin a static identity like test_perf_gates does.
        Reconcile.liveness = function() return "Player-1-A", false, false end
        Rows.liveness = Reconcile.liveness
        local four = {}
        rig.sibling(1500) rig.sibling(1620) rig.sibling(1740) rig.sibling(1800)
        for i, a in ipairs(rig.auras) do four[i] = a end
        for i = 1, 5 do                      -- warm: row, scratch, learned
            rig.clock[1] = BASE + i * 0.5
            Reconcile:SweepAll(rig.clock[1])
        end
        local function bulkSweep()
            Reconcile:SweepBulk("player", "HELPFUL", BASE + 3)
        end
        rig.auras = {}
        local empty = bytesPerCall(500, bulkSweep)
        rig.auras = four
        local bulk = bytesPerCall(500, bulkSweep)
        local unit = bytesPerCall(500, function()
            Reconcile:SweepUnit("player", "HELPFUL", BASE + 3)
        end)
        -- Measured: an EMPTY list and a by-name sweep each carry a fixed 48
        -- B/call of the pre-existing reader seam (`call()`'s pcall of the
        -- reader, docs/perf.md §4: "allocates on its readers, not on
        -- itself"); every individual piece of the new path (ReadFact,
        -- IsTracked, Learn, TokenGuid, Rows:Find, OnAuraFact) measures 0.
        -- The collapse and the sibling guard must add NOTHING on top.
        if bulk - empty >= 1 or unit - empty >= 1 then
            error(string.format("allocation: bulk %.2f, unit %.2f, empty %.2f B/call",
                bulk, unit, empty), 0)
        end
        assertEquals(1, rig.countAll())
        -- and over 500 sweeps the row count never moved
        for i = 1, 500 do bulkSweep() end
        assertEquals(1, rig.countAll())
    end)
end)
