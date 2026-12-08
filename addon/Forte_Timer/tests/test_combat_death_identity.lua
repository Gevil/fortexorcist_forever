-- addon/Forte_Timer/tests/test_combat_death_identity.lua
-- UNIT_DIED must retire the rows of the unit that DIED, not every row that was
-- ever stamped with the token "target".
--
-- The mechanism (found by the RegTimer differential hunt, scenario S2e): a row
-- born while A was targeted carries `unitToken == "target"` for the rest of its
-- life. After a target switch the token points at B; when B dies the
-- `UNIT_DIED` branch (Module.lua) faded EVERY live row with that stamp -- A's
-- Serpent Sting too, although A is alive. The branch now asks
-- `Reconcile:TokenHoldsRowUnit(row, "target")` (the identity law the aura sweep
-- uses, in its identity-only form: a stamped guid that differs from the current
-- target's guid proves another unit; the target NAME is no evidence for deaths,
-- a dead or unloaded unit can answer "Unknown"; everything unreadable fails
-- open and fades, as before), so a row stamped with another unit's identity stays.
--
-- Driven through the module's REAL event frame (the test_unit_died.lua idiom:
-- the frame is argument 1), the real Casts pump (so `castGuid` is stamped by
-- the production path) and Rows:InsertFromAura (so `guid` is stamped by the
-- confirming-read path). The unit globals are plain stubs, restored per test.
local FX = ForteXorcist
local M = FX.Timer.Module
local Rows = FX.Timer.Rows
local Laws = FX.Timer.Laws
local Casts = FX.Timer.Casts
local Reconcile = FX.Timer.Reconcile
local Registry = FX.Timer.Registry

local function buildHunterRegistry()
    Registry:AttachStorage({})
    local n = Registry:Build("HUNTER")
    assertTrue(n and n > 0)
end

local function dispatch(event, a1)
    local f = M._eventFrame
    assertNotNil(f, "the Timer's event frame")
    local onEvent = f:GetScript("OnEvent")
    assertNotNil(onEvent)
    onEvent(f, event, a1)
end

-- ----------------------------------------------------------------- rig ----
local UNIT_GLOBALS = { "UnitExists", "UnitName", "UnitGUID", "UnitIsDead",
    "UnitIsDeadOrGhost" }
local rig

--- `map[token] = { name =, guid =, dead = }`; a token absent from the map does
--- not exist. Returns nothing; `rig.map` stays editable for the test.
local function openRig()
    if not M.options then M:OnEnable() end
    buildHunterRegistry()
    rig = { saved = {}, map = {} }
    for _, k in ipairs(UNIT_GLOBALS) do rig.saved[k] = _G[k] end
    rig.reconcile = { liveness = Reconcile.liveness, rows = Reconcile.rows,
        inCombat = Reconcile.inCombat }
    rig.rowsLiveness = Rows.liveness
    rig.casts = { now = Casts.now, resolveName = Casts.resolveName,
        rows = Casts.rows }
    local map = rig.map
    _G.UnitExists = function(t) return map[t] ~= nil end
    _G.UnitName = function(t) return map[t] and map[t].name or nil end
    _G.UnitGUID = function(t) return map[t] and map[t].guid or nil end
    _G.UnitIsDead = function(t) return map[t] ~= nil and map[t].dead == true end
    _G.UnitIsDeadOrGhost = function(t)
        return map[t] ~= nil and map[t].dead == true
    end
    -- the production identity reader, over the stubs
    Reconcile.rows = Rows
    Reconcile.liveness = Reconcile.LiveLiveness()
    Rows.liveness = Reconcile.liveness
    Casts.rows = Rows
    Casts.resolveName = function(id)
        if id == 1 then return "Serpent Sting" end
        if id == 2 then return "Hunter's Mark" end
        return nil
    end
    Rows:Clear()
    Casts:Erase()
    return rig
end

local function closeRig()
    Rows:Clear()
    Casts:Erase()
    for k, v in pairs(rig.saved) do _G[k] = v end
    Reconcile.liveness = rig.reconcile.liveness
    Reconcile.rows = rig.reconcile.rows
    Reconcile.inCombat = rig.reconcile.inCombat
    Rows.liveness = rig.rowsLiveness
    Casts.now = rig.casts.now
    Casts.resolveName = rig.casts.resolveName
    Casts.rows = rig.casts.rows
    FX.Compat.PlainOrNil = rig.plain or FX.Compat.PlainOrNil
    rig = nil
end

--- Make `unit` ({ name, guid }) the current target.
local function target(unit)
    rig.map.target = { name = unit.name, guid = unit.guid, dead = false }
end

local A = { name = "Dummy A", guid = "Creature-GUID-A" }
local B = { name = "Dummy B", guid = "Creature-GUID-B" }

--- A real own cast through the production spine on the CURRENT target:
--- SENT -> SUCCEEDED -> the pump lands the row (castToken/castGuid stamped).
local function castOnTarget(spellId, unit, t)
    Casts.now = function() return t end
    Casts:OnSent(unit.name, spellId, t)
    Casts:OnSucceeded(spellId, t)
    Casts:Pump(t + Laws.SETTLE + 0.1)
    Casts.now = nil
    return Rows:Find(Casts.resolveName(spellId), unit.name)
end

local function aliveRows(...)
    for _, r in ipairs({ ... }) do assertEquals(Laws.NORMAL, r.state) end
end

-- ------------------------------------------------------------------ 1 -----
test("UNIT_DIED after a target switch: the living target's CAST row stays, the dead one's goes (castGuid identity)",
function()
    openRig()
    local ok, err = pcall(function()
        local t = GetTime()
        target(A)
        local rowA = castOnTarget(1, A, t)
        assertNotNil(rowA, "A's Serpent Sting landed through the real pump")
        assertEquals("target", rowA.unitToken, "the cast resolved to the target token")
        assertEquals(A.guid, rowA.castGuid, "the pump stamped A's identity")
        -- the player switches to B and casts on B
        target(B)
        local rowB = castOnTarget(1, B, t + 2)
        assertNotNil(rowB)
        assertEquals("target", rowB.unitToken)
        assertEquals(B.guid, rowB.castGuid)
        -- B dies; the token still points at B's corpse
        rig.map.target.dead = true
        dispatch("UNIT_DIED", B.guid)
        assertEquals(Laws.REMOVE, rowB.state, "the dead target's row retires")
        assertEquals(Laws.NORMAL, rowA.state,
            "a row stamped with the token 'target' but A's identity must not die with B")
    end)
    closeRig()
    if not ok then error(err, 0) end
end)

test("UNIT_DIED after a target switch: the AURA-confirmed row of the living target stays (guid identity)",
function()
    openRig()
    local ok, err = pcall(function()
        local now = GetTime()
        target(B)
        local rowA = Rows:InsertFromAura("Serpent Sting", A.name, now + 60, 60, 0,
            "target", 0, now, A.guid)
        local rowB = Rows:InsertFromAura("Serpent Sting", B.name, now + 60, 60, 0,
            "target", 0, now, B.guid)
        assertEquals(A.guid, rowA.guid)
        assertEquals("target", rowA.unitToken)
        rig.map.target.dead = true
        dispatch("UNIT_DIED", B.guid)
        assertEquals(Laws.REMOVE, rowB.state, "B's row retires")
        assertEquals(Laws.NORMAL, rowA.state, "A's row (guid A) rides on")
    end)
    closeRig()
    if not ok then error(err, 0) end
end)

test("UNIT_DIED: an own self row and a row of a different token are never touched",
function()
    openRig()
    local ok, err = pcall(function()
        local now = GetTime()
        target(A)
        local selfRow = Rows:InsertFromAura("Hunter's Mark", "none", now + 60, 60, 0,
            "player", 0, now, nil)
        local rowA = Rows:InsertFromAura("Serpent Sting", A.name, now + 60, 60, 0,
            "target", 0, now, A.guid)
        rig.map.target.dead = true
        dispatch("UNIT_DIED", A.guid)
        assertEquals(Laws.REMOVE, rowA.state)
        assertEquals(Laws.NORMAL, selfRow.state)
    end)
    closeRig()
    if not ok then error(err, 0) end
end)

-- ------------------------------------------------------------------ 2 -----
test("fail-open: rows with no readable identity still fade when the target dies (legacy)",
function()
    openRig()
    local ok, err = pcall(function()
        local now = GetTime()
        -- (a) a row nothing stamped (no guid, no castGuid), the client answers
        --     no name for the target: the identity is unreadable
        target(A)
        rig.map.target.name = nil
        local bare = Rows:InsertFromAura("Serpent Sting", "Vile Poacher", now + 60, 60, 0,
            "target", 0, now, nil)
        assertNil(bare.guid)
        -- (b) a stamped row whose current-target read is sealed/unreadable
        local stamped = Rows:InsertFromAura("Hunter's Mark", A.name, now + 60, 60, 0,
            "target", 0, now, A.guid)
        rig.map.target.guid = nil
        rig.map.target.dead = true
        dispatch("UNIT_DIED", "Creature-GUID-whoever")
        assertEquals(Laws.REMOVE, bare.state, "no identity at all: fades as before")
        assertEquals(Laws.REMOVE, stamped.state,
            "an unreadable current identity fails open: fades as before")
    end)
    closeRig()
    if not ok then error(err, 0) end
end)

-- ------------------------------------------------------------------ 3 -----
test("legacy trigger: the target token gone (UnitExists false) still retires the 'target' rows",
function()
    openRig()
    local ok, err = pcall(function()
        local now = GetTime()
        target(A)
        local rowA = Rows:InsertFromAura("Serpent Sting", A.name, now + 60, 60, 0,
            "target", 0, now, A.guid)
        local selfRow = Rows:InsertFromAura("Hunter's Mark", "none", now + 60, 60, 0,
            "player", 0, now, nil)
        rig.map.target = nil           -- corpse looted / target cleared
        assertFalse(UnitExists("target"))
        dispatch("UNIT_DIED", "Creature-GUID-whoever")
        assertEquals(Laws.REMOVE, rowA.state, "the token is gone: the row retires")
        assertEquals(Laws.NORMAL, selfRow.state)
    end)
    closeRig()
    if not ok then error(err, 0) end
end)

-- ------------------------------------------------------------------ 4 -----
test("a SEALED UNIT_DIED payload stays inert, whatever the target's state",
function()
    openRig()
    local ok, err = pcall(function()
        local SECRET = "FXTEST-SECRET-VALUE"
        local real = FX.Compat.PlainOrNil
        rig.plain = real
        FX.Compat.PlainOrNil = function(v)
            if v == SECRET then return nil end
            return real(v)
        end
        local now = GetTime()
        target(A)
        local rowA = Rows:InsertFromAura("Serpent Sting", A.name, now + 60, 60, 0,
            "target", 0, now, A.guid)
        rig.map.target.dead = true
        dispatch("UNIT_DIED", SECRET)
        assertEquals(Laws.NORMAL, rowA.state, "a sealed guid is classified nil: no verdict")
        FX.Compat.PlainOrNil = real
    end)
    closeRig()
    if not ok then error(err, 0) end
end)
