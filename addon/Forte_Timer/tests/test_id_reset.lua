-- addon/Forte_Timer/tests/test_id_reset.lua
-- Owner report 2026-11-29: the "#345 Serpent Sting" labels only ever grew. The
-- counter (`Rows.nextId`) is monotonic and nothing lowered it. `Rows:ResetIds`
-- renumbers the live rows and the per-target group ids compactly and
-- ORDER-PRESERVINGLY; the Timer module calls it from the combat-end event and
-- from the 0.5 s Logic pass when the table is empty -- out of combat only, an
-- unknown combat read does nothing.
--
-- Driven through the real paths: Rows:InsertFromCast (the insert), the event
-- frame's PLAYER_REGEN_ENABLED script, the module's own Logic pass, and
-- Rows:Sorted for the layout. The aura sweep is stubbed to a no-op (it is not
-- under test and would judge the seeded rows against an empty sim).

local FX = ForteXorcist
local M = FX.Timer.Module
local Rows = FX.Timer.Rows
local Laws = FX.Timer.Laws
local Casts = FX.Timer.Casts
local Registry = FX.Timer.Registry
local Reconcile = FX.Timer.Reconcile

local BASE = 9000

local function withRig(fn)
    if not M.options then M:OnEnable() end
    Registry:AttachStorage({})
    assertTrue(Registry:Build("HUNTER") > 0)
    local saved = {
        now = Casts.now, getTime = _G.GetTime, options = Rows.options,
        sweepAll = Reconcile.SweepAll, combat = _G.InCombatLockdown,
        resetIds = Rows.ResetIds,
    }
    local clock = { BASE }
    Casts.now = function() return clock[1] end
    _G.GetTime = function() return clock[1] end
    Rows.options = M.options or Rows.options
    Reconcile.SweepAll = function() return 0 end
    _G.InCombatLockdown = function() return false end
    Rows:Clear()
    Rows.nextId = 1
    local ok, err = pcall(fn, clock)
    Rows:Clear()
    Rows.nextId = 1
    Casts.now, _G.GetTime, Rows.options = saved.now, saved.getTime, saved.options
    Reconcile.SweepAll, _G.InCombatLockdown = saved.sweepAll, saved.combat
    Rows.ResetIds = saved.resetIds
    if not ok then error(err, 0) end
end

local function regenEnabled()
    local f = M._eventFrame
    local h = f and f:GetScript("OnEvent")
    assertNotNil(h, "the Timer's event script")
    h(f, "PLAYER_REGEN_ENABLED")
end

--- Many casts that all expire: the counter and the stale `_ids` grow.
local function churn(clock, n)
    for i = 1, n do
        Rows:InsertFromCast("Serpent Sting", "Churn " .. i, 15, clock[1],
            clock[1], 1)
        clock[1] = clock[1] + 1
    end
    clock[1] = clock[1] + 1000
    Rows:Sweep(clock[1])            -- every row past its fade band is deleted
    clock[1] = clock[1] + 1000
    Rows:Sweep(clock[1])
    assertEquals(0, Rows.rows_n, "the churn rows are all gone")
end

--- Four live rows: two on target X (one group), one on Y, one self row.
local function seed(clock)
    local now = clock[1]
    local a = Rows:InsertFromCast("Serpent Sting", "Mob X", 60, now, now, 1)
    clock[1] = now + 1
    local b = Rows:InsertFromCast("Serpent Sting", "Mob Y", 90, clock[1],
        clock[1], 1)
    clock[1] = clock[1] + 1
    local s = Rows:InsertFromCast("Rapid Fire", "none", 80, clock[1],
        clock[1], 1, "SelfBuff")
    clock[1] = clock[1] + 1
    local c = Rows:InsertFromCast("Hunter's Mark", "Mob X", 100, clock[1],
        clock[1], 1)
    assertNotNil(a) assertNotNil(b) assertNotNil(s) assertNotNil(c)
    return a, b, s, c
end

--- The drawn order as the rows themselves (a copy: Sorted reuses its array).
local function order(now)
    local links, n = Rows:Sorted(nil, now)
    local out = {}
    for k = 1, n do out[k] = Rows.rows[links[k][1]] end
    return out, n
end

local function sameOrder(x, y, n)
    for k = 1, n do assertTrue(x[k] == y[k], "slot " .. k .. " is the same row") end
end

test("combat end compacts the ids in the same order (the owner's #345 report)",
function()
    withRig(function(clock)
        churn(clock, 150)
        assertTrue(Rows.nextId > 300, "the counter grew: " .. Rows.nextId)
        local a, b, s, c = seed(clock)
        assertTrue(a.id > 300 and c.id > a.id, "the labels read #300+")
        assertTrue(a.groupKey > 100, "the group label reads #100+ as well")
        local now = clock[1]
        local before, n = order(now)
        assertEquals(4, n)
        local vals = {}
        for _, r in ipairs({ a, b, s, c }) do
            vals[r] = { r.expireAt, r.drawExpireAt, r.total, r.castTime }
        end
        local sGroup = s.groupKey

        regenEnabled()

        assertEquals(1, a.id) assertEquals(2, b.id)
        assertEquals(3, s.id) assertEquals(4, c.id)
        assertEquals(5, Rows.nextId, "the counter is n + 1")
        assertEquals(1, a.groupKey, "Mob X's group is #1")
        assertEquals(1, c.groupKey, "Mob X's two rows still share one group")
        assertEquals(2, b.groupKey, "Mob Y's group is #2, the order kept")
        assertEquals(sGroup, s.groupKey, "the sentinel group is untouched")
        assertEquals(1, Rows:IdFor("Mob X"))
        assertEquals(2, Rows:IdFor("Mob Y"))
        assertNil(Rows._ids["Churn 7"], "the stale churn targets are gone")
        local after = order(now)
        sameOrder(before, after, n)
        for r, v in pairs(vals) do
            assertEquals(v[1], r.expireAt) assertEquals(v[2], r.drawExpireAt)
            assertEquals(v[3], r.total) assertEquals(v[4], r.castTime)
        end
        -- a new row after the reset continues from n + 1
        local d = Rows:InsertFromCast("Serpent Sting", "Mob Z", 60, now, now, 1)
        assertEquals(5, d.id, "a new row after the reset gets n + 1")
        assertEquals(6, d.groupKey,
            "a new target's group id comes from the same counter, above every group")
        assertEquals(7, Rows.nextId)
    end)
end)

test("the control: with the reset neutralised the ids stay at #300+ (the unfixed behaviour)",
function()
    withRig(function(clock)
        churn(clock, 150)
        local a = seed(clock)
        Rows.ResetIds = function() return 0 end
        regenEnabled()
        assertTrue(a.id > 300, "without ResetIds the label keeps growing")
        assertTrue(Rows.nextId > 300)
    end)
end)

test("a fading row keeps its place and its order through the reset", function()
    withRig(function(clock)
        churn(clock, 40)
        local a, b, s, c = seed(clock)
        Rows:Fade(b, Laws.REMOVE, clock[1])
        local before, n = order(clock[1])
        regenEnabled()
        assertEquals(2, b.id, "a fading row is renumbered with the rest")
        sameOrder(before, order(clock[1]), n)
    end)
end)

test("no rows: the counter returns to 1, from the combat end and from Logic",
function()
    withRig(function(clock)
        churn(clock, 60)
        assertTrue(Rows.nextId > 60)
        regenEnabled()
        assertEquals(1, Rows.nextId)
        assertNil(next(Rows._ids or {}), "the stale ids are cleared")

        churn(clock, 20)
        assertTrue(Rows.nextId > 20)
        M:Logic()                       -- the real 0.5 s pass, quiet session
        assertEquals(1, Rows.nextId, "a quiet session resets from Logic")
    end)
end)

test("Logic does not reset while rows are live", function()
    withRig(function(clock)
        churn(clock, 30)
        local a = seed(clock)
        local id = a.id
        M:Logic()
        assertEquals(id, a.id)
        assertTrue(Rows.nextId > 30)
    end)
end)

test("never in combat: a true combat read blocks both hooks", function()
    withRig(function(clock)
        churn(clock, 30)
        local a = seed(clock)
        local id, next0 = a.id, Rows.nextId
        _G.InCombatLockdown = function() return true end
        regenEnabled()
        assertEquals(id, a.id)
        assertEquals(next0, Rows.nextId)
        Rows:Clear()
        local n1 = Rows.nextId
        M:Logic()
        assertEquals(n1, Rows.nextId, "Logic does not reset in combat either")
        assertTrue(n1 > 1)
    end)
end)

test("an unknown combat read does nothing (missing API, raise, non-bool)",
function()
    withRig(function(clock)
        churn(clock, 30)
        local n0 = Rows.nextId
        for _, probe in ipairs({
            function() return nil end,
            function() error("sealed") end,
            function() return "yes" end,
        }) do
            _G.InCombatLockdown = probe
            regenEnabled()
            M:Logic()
            assertEquals(n0, Rows.nextId, "an unknown read never resets")
        end
        _G.InCombatLockdown = nil
        regenEnabled()
        M:Logic()
        assertEquals(n0, Rows.nextId, "no InCombatLockdown at all: nothing")
    end)
end)

test("a reset with nothing to change allocates nothing", function()
    withRig(function(clock)
        churn(clock, 30)
        seed(clock)
        Rows:ResetIds()                  -- warm: compact now
        Rows:ResetIds()
        collectgarbage("collect")
        collectgarbage("stop")
        local before = collectgarbage("count")
        for _ = 1, 500 do Rows:ResetIds() end
        local grown = collectgarbage("count") - before
        collectgarbage("restart")
        assertTrue(grown < 0.5, "bytes grown over 500 resets: " .. grown * 1024)
        assertEquals(4, Rows.rows_n)
        assertEquals(5, Rows.nextId, "repeated resets are stable")
    end)
end)
