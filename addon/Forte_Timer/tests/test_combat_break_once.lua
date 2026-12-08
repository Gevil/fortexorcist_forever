-- addon/Forte_Timer/tests/test_combat_break_once.lua
-- One retired row, one FX_TIMER_BROKEN.
--
-- The mechanism (RegTimer differential hunt, scenario S9f): an aura confirmed
-- ABSENT retires its row (`Rows:OnAuraAbsent`: Fade(REMOVE) + the break event).
-- The REMOVE husk then stays in the array for its fade window, and
-- `Reconcile:SweepUnit` feeds EVERY row with `state <= REMOVE` to the sweep --
-- so the 2 Hz out-of-combat sweep read the husk as "absent" again and
-- `OnAuraAbsent` fired the break once per sweep (six times for one row, for a
-- self buff and for a CC alike; every consumer of the event -- the break
-- sound, the "Broke Early!" line -- repeated). `Reconcile:SweepRow` now skips a
-- husk that is already retired (it answers nil, "nothing changed", before it asks
-- `OnAuraAbsent` again), so the break fires once.
--
-- Driven through the REAL Reconcile sweep (injected reader answering "absent",
-- the test_sibling_auras.lua rig) and the real Rows:Sweep on an injected clock.
local FX = ForteXorcist
local Rows = FX.Timer.Rows
local Laws = FX.Timer.Laws
local Reconcile = FX.Timer.Reconcile
local Registry = FX.Timer.Registry

local function buildHunterRegistry()
    Registry:AttachStorage({})
    local n = Registry:Build("HUNTER")
    assertTrue(n and n > 0)
end

local function capture(event)
    local got = {}
    local h = FX.On(event, function(a, b, c, d)
        got[#got + 1] = { a, b, c, d }
    end)
    return got, h
end

local rig
local function openRig()
    buildHunterRegistry()
    rig = {
        readers = Reconcile.readers, inCombat = Reconcile.inCombat,
        liveness = Reconcile.liveness, rows = Reconcile.rows,
        rowsLiveness = Rows.liveness, rowsOptions = Rows.options,
        secret = FX.SecretState and FX.SecretState.aurasSecret,
    }
    Reconcile.rows = Rows
    -- the aura is NOT there, whoever asks
    Reconcile.readers = {
        byName = function() return false end,
        byIndex = function() return nil end,
    }
    Reconcile.inCombat = function() return false end
    -- a plain identity that matches the stamped guid, and a living unit
    Reconcile.liveness = function() return "GUID-A", false, false end
    Rows.liveness = Reconcile.liveness
    if FX.SecretState then FX.SecretState.aurasSecret = false end
    Rows:Clear()
    Rows.options = {
        smooth = Laws.SMOOTH, maxOn = false, maxRows = 32, oneMax = true,
        maxTimeOn = true, maxTime = Laws.MAXTIME, groupID = true,
        outwands = true, blink = true, blinkAt = Laws.BLINK,
        hideLonger = false, hideTime = Laws.HIDE_TIME, expireMessage = false,
        onExpire = function() end,
    }
end

local function closeRig()
    Rows:Clear()
    Reconcile.readers, Reconcile.inCombat = rig.readers, rig.inCombat
    Reconcile.liveness, Reconcile.rows = rig.liveness, rig.rows
    Rows.liveness, Rows.options = rig.rowsLiveness, rig.rowsOptions
    if FX.SecretState then FX.SecretState.aurasSecret = rig.secret end
    rig = nil
end

--- One row per spell, confirmed by a plain read at `t0`: the self buff on the
--- player, the CC on the (guid-stamped) target.
local function seed(name, t0)
    local total = Registry.BestDuration(name)
    assertTrue(type(total) == "number" and total > 6, name .. " has a window to break inside")
    if name == "Freezing Trap" then
        return Rows:InsertFromAura(name, "Dummy A", t0 + total, total, 0,
            "target", 0, t0, "GUID-A"), total, "target", "HARMFUL"
    end
    return Rows:InsertFromAura(name, "none", t0 + total, total, 0,
        "player", 0, t0, nil), total, "player", "HELPFUL"
end

--- Sweep `n` times, 0.5 s apart from `from` (the 2 Hz out-of-combat cadence),
--- Rows:Sweep between them (the module's logic pass).
local function sweepAcross(token, filter, from, n)
    for i = 0, n - 1 do
        local now = from + 0.5 * i
        Reconcile:SweepUnit(token, filter, now)
        Rows:Sweep(now)
    end
end

for _, name in ipairs({ "Rapid Fire", "Freezing Trap" }) do
    test("one vanished aura, one FX_TIMER_BROKEN: " .. name, function()
        openRig()
        local broken, hb = capture(FX.EVENTS.TIMER_BROKEN)
        local expired, he = capture(FX.EVENTS.TIMER_EXPIRED)
        local ok, err = pcall(function()
            local t0 = 90000
            local row, total, token, filter = seed(name, t0)
            assertNotNil(row)
            local kind = row.kind
            -- 5 s in (past the BUFF_DELAY grace), far more than MAXLAG left
            local from = t0 + 5.0
            assertTrue(total - 5.0 > Laws.MAXLAG)
            Reconcile:SweepUnit(token, filter, from)
            assertEquals(Laws.REMOVE, row.state, "the confirmed-absent aura retires its row")
            assertEquals(1, #broken, "the first absent verdict announces the break")
            assertEquals(name, broken[1][1])
            assertEquals(kind, broken[1][3])
            -- six MORE visits across the fade window: the husk is read as absent
            -- again and again; none of them announces
            sweepAcross(token, filter, from + 0.5, 6)
            assertEquals(1, #broken, "the REMOVE husk must not announce a second time")
            assertEquals(0, #expired, "a break is not an expiry")
            -- the husk leaves at the end of its window; the row ends removed
            Rows:Sweep(from + 10)
            assertEquals(0, Rows:Count(), "the retired row left")
            assertEquals(1, #broken)
            -- a LATER re-insert of the same name is a new row: it announces again
            local t1 = t0 + 40
            local row2 = seed(name, t1)
            assertNotNil(row2)
            sweepAcross(token, filter, t1 + 5.0, 4)
            assertEquals(Laws.REMOVE, row2.state)
            assertEquals(2, #broken, "a second row of the same name breaks once more")
            assertEquals(name, broken[2][1])
        end)
        FX.Off(hb)
        FX.Off(he)
        closeRig()
        if not ok then error(err, 0) end
    end)
end

test("a true expiry still fires FX_TIMER_EXPIRED once and never BROKEN", function()
    openRig()
    local broken, hb = capture(FX.EVENTS.TIMER_BROKEN)
    local expired, he = capture(FX.EVENTS.TIMER_EXPIRED)
    local ok, err = pcall(function()
        local t0 = 95000
        local row, total = seed("Rapid Fire", t0)
        assertNotNil(row)
        -- the window ends: the Sweep promotes the row and fires the expiry once
        Rows:Sweep(t0 + total + 0.2)
        assertEquals(1, #expired, "FX_TIMER_EXPIRED fires at the true end of the window")
        assertEquals("Rapid Fire", expired[1][1])
        -- the faded row is still swept by the (absent) aura read for a while: it is
        -- the last MAXLAG of the window / past it, so no removal and no break
        for i = 0, 5 do
            local now = t0 + total + 0.5 + 0.4 * i
            Reconcile:SweepUnit("player", "HELPFUL", now)
            Rows:Sweep(now)
        end
        assertEquals(1, #expired, "pumping more does not re-fire the expiry")
        assertEquals(0, #broken, "an expiry is never a break")
        Rows:Sweep(t0 + total + 10)
        assertEquals(0, Rows:Count())
    end)
    FX.Off(hb)
    FX.Off(he)
    closeRig()
    if not ok then error(err, 0) end
end)
