-- addon/Forte_Warlock/tests/test_warlock_drag_args.lua
-- CurseForge (Warlock, 2026-11): "the healthstone and soulstone options for
-- unlock/lock are throwing an error: bad argument #2 to '?' (Usage:
-- self:RegisterForDrag([buttons])". UI/Frame.lua handed RegisterForDrag a
-- BOOLEAN (the drag frame's creation, Frame:EnableMove, Frame:ApplyMouse); the
-- client's signature is RegisterForDrag(buttons: MouseButton) -- button NAMES
-- (SimpleFrameAPIDocumentation.lua:1053, StrideIndex 1) -- and a boolean raises
-- that usage error. The sim is more permissive than the client (it takes a
-- boolean), so these tests install a STRICT RegisterForDrag on every frame the
-- plate creates and drive the REAL paths: the plate's creation, EnableMove,
-- ApplyMouse, and the Lock / Global Frame Lock settings the Options checkboxes
-- write.
--
-- FAILS-ON-THE-OLD-CODE: the strict stub raises the client's usage error on the
-- first RegisterForDrag(true/false) of the drag frame's creation.

local FX = ForteXorcist
local UI = FX.Warlock.UI
local Frame = FX.Warlock.Frame
local ST = FX.Settings

local USAGE = "Usage: self:RegisterForDrag([buttons])"

--- The strict method: every argument must be a string, exactly the client's
--- rule for a MouseButton list. Records each call's argument list.
local function strictOn(frame, log)
    local real = frame.RegisterForDrag
    frame.RegisterForDrag = function(self, ...)
        local n = select("#", ...)
        for i = 1, n do
            if type((select(i, ...))) ~= "string" then
                error(USAGE .. " (argument " .. i .. " is a "
                    .. type((select(i, ...))) .. ")", 2)
            end
        end
        log[#log + 1] = { n = n, ... }
        return real(self, ...)
    end
    -- Drop the instance override: the frame falls back to its real method.
    return function() frame.RegisterForDrag = nil end
end

--- Wrap CreateFrame so every frame built while `fn` runs carries the strict
--- method; restores CreateFrame whatever happens.
local function withStrictFrames(log, fn)
    local realCreate = _G.CreateFrame
    _G.CreateFrame = function(...)
        local f = realCreate(...)
        if type(f) == "table" and f.RegisterForDrag then strictOn(f, log) end
        return f
    end
    local ok, err = pcall(fn)
    _G.CreateFrame = realCreate
    if not ok then error(err, 0) end
end

--- The last registration: enabled = exactly one "LeftButton", disabled = no
--- arguments at all (the documented way to unregister every button).
local function assertRegistration(log, enabled, label)
    local last = log[#log]
    assertNotNil(last, label .. ": RegisterForDrag ran")
    if enabled then
        assertEquals(1, last.n, label .. ": one argument")
        assertEquals("LeftButton", last[1], label .. ": the drag button")
    else
        assertEquals(0, last.n, label .. ": no arguments (unregister)")
    end
end

local function bool(v) return v and true or false end

test("the plate's creation and EnableMove/ApplyMouse only pass button names", function()
    local log = {}
    withStrictFrames(log, function()
        local probe = Frame:new({ name = "DragArgProbe", dbKey = "dragargprobe" })
        probe:_Build()
        -- Creation of the drag frame: EnableMove builds it.
        probe:EnableMove(false)
        assertNotNil(probe._dragFrame, "the drag frame exists")
        assertTrue(#log >= 1, "the creation registered the drag frame")
        for _, locked in ipairs({ true, false }) do
            for _, on in ipairs({ true, false }) do
                probe.cfg.locked = locked
                probe:EnableMove(on)
                assertRegistration(log, bool(not locked and on),
                    "EnableMove(" .. tostring(on) .. ") locked=" .. tostring(locked))
                for _, mouse in ipairs({ true, false }) do
                    probe.state.enableMouse = mouse
                    probe:ApplyMouse()
                    assertRegistration(log, bool(not locked and on and mouse),
                        "ApplyMouse locked=" .. tostring(locked) .. " move="
                        .. tostring(on) .. " mouse=" .. tostring(mouse))
                    probe:SetEnableMouse(mouse)
                    assertRegistration(log, bool(not locked and on and mouse),
                        "SetEnableMouse(" .. tostring(mouse) .. ")")
                end
                probe:SetLocked(locked)
                -- SetLocked makes `_move` follow the unlocked state.
                assertRegistration(log,
                    bool(not locked and probe.state.enableMouse),
                    "SetLocked(" .. tostring(locked) .. ")")
            end
        end
        probe.anchor:Hide()
    end)
end)

local PLATES = {
    { "Shards", "shards" }, { "Soulstone", "soulstone" },
    { "Healthstone", "healthstone" }, { "Summon", "summon" },
}

local function plateOf(name) return FX.Warlock[name] end

--- Install the strict stub on every plate's drag frame; returns the logs and
--- one restore function.
local function strictPlates()
    local logs, restores = {}, {}
    for _, e in ipairs(PLATES) do
        local drag = plateOf(e[1])._dragFrame
        assertNotNil(drag, e[1] .. ": the drag frame exists")
        logs[e[1]] = {}
        restores[#restores + 1] = strictOn(drag, logs[e[1]])
    end
    return logs, function()
        for _, r in ipairs(restores) do r() end
    end
end

--- Run `fn`, then put the shared lock state back whatever happened.
local function keepingLock(restore, fn)
    local wasLock = ST:Get("Warlock", "Lock")
    local wasGlobal = ST:Get("General", "GlobalLock")
    local ok, err = pcall(fn)
    restore()
    pcall(ST.Set, ST, "Warlock", "Lock", wasLock ~= false)
    pcall(ST.Set, ST, "General", "GlobalLock", wasGlobal == true)
    if not ok then error(err, 0) end
end

test("Lock / Global Frame Lock / Init reach every plate's drag frame with button names",
function()
    UI:_InitViews()
    local logs, restore = strictPlates()
    keepingLock(restore, function()
        for _, locked in ipairs({ false, true, false }) do
            -- The Options 'Lock' checkbox (Warlock.Lock) ...
            ST:Set("Warlock", "Lock", locked)
            -- ... and /fx lock|unlock (General.GlobalLock).
            ST:Set("General", "GlobalLock", locked)
            for _, e in ipairs(PLATES) do
                local p = plateOf(e[1])
                assertEquals(locked, p.cfg.locked, e[1] .. ": the lock arrived")
                assertEquals(not locked, p._move,
                    e[1] .. ": _move follows the unlocked state")
                assertRegistration(logs[e[1]], not locked,
                    e[1] .. " lock=" .. tostring(locked))
                -- Init (the class round trip) applies the same state.
                p:Init()
                assertRegistration(logs[e[1]], not locked,
                    e[1] .. " Init lock=" .. tostring(locked))
                p:SetEnableMouse(false)
                assertRegistration(logs[e[1]], false, e[1] .. " mouse off")
                p:SetEnableMouse(true)
                assertRegistration(logs[e[1]], not locked, e[1] .. " mouse on")
            end
        end
    end)
end)

local function nearpx(a, b) assertTrue(math.abs(a - b) <= 0.5, a .. " ~ " .. b) end

test("unlocked plates really drag: StartMoving, StopMovingOrSizing, then the position persists",
function()
    UI:_InitViews()
    local P = FX.Warlock.Pages
    if P and P.RegisterWarlockPages then P.RegisterWarlockPages() end
    local O = FX.Options
    local logs, restore = strictPlates()
    local anchorRestore = {}
    local savedRows = {}
    keepingLock(function()
        for _, r in ipairs(anchorRestore) do r() end
        restore()
        for _, e in ipairs(PLATES) do
            local row = FX.db.warlockUI[e[2]]
            for k, v in pairs(savedRows[e[1]] or {}) do row[k] = v end
            plateOf(e[1]):ApplyPosition()
        end
    end, function()
        for _, e in ipairs(PLATES) do
            local p = plateOf(e[1])
            local row = FX.db.warlockUI[e[2]]
            savedRows[e[1]] = { point = row.point, relPoint = row.relPoint,
                x = row.x, y = row.y }
            local events = {}
            local anchor = p.anchor
            anchor.StartMoving = function(self, ...)
                assertEquals(0, select("#", ...), e[1] .. ": StartMoving takes no arguments")
                events[#events + 1] = "start"
            end
            anchor.StopMovingOrSizing = function(self)
                events[#events + 1] = "stop"
                -- The engine leaves the plate where the drag dropped it.
                self:ClearAllPoints()
                self:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 211, -77)
            end
            anchorRestore[#anchorRestore + 1] = function()
                anchor.StartMoving, anchor.StopMovingOrSizing = nil, nil
            end
            local drag = p._dragFrame
            local realCursor = GetCursorPosition

            -- UNLOCKED: registered for the left button, movable, mouse live.
            ST:Set("Warlock", "Lock", false)
            ST:Set("General", "GlobalLock", false)
            assertRegistration(logs[e[1]], true, e[1] .. " unlocked")
            assertEquals(1, logs[e[1]][#logs[e[1]]].n)
            assertEquals(true, p._move, e[1] .. ": _move")
            if drag.GetMouseEnabled then
                assertEquals(true, drag:GetMouseEnabled(), e[1] .. ": drag mouse")
            end
            _G.GetCursorPosition = function() return 300, 300 end
            drag:GetScript("OnMouseDown")(drag, "LeftButton")
            drag:GetScript("OnDragStart")(drag, "LeftButton")
            assertEquals(true, p.moving, e[1] .. ": moving during the drag")
            drag:GetScript("OnDragStop")(drag)
            _G.GetCursorPosition = realCursor
            assertEquals("start,stop", table.concat(events, ","),
                e[1] .. ": StartMoving then StopMovingOrSizing, once each")
            assertNil(p.moving, e[1] .. ": the drag ended")
            assertEquals("TOPLEFT", row.point, e[1] .. ": saved point")
            nearpx(row.x, 211)
            nearpx(row.y, -77)

            -- RIGHT CLICK: never registered for drag (only the left button),
            -- and a click-release neither moves nor saves.
            for k in pairs(events) do events[k] = nil end
            row.x, row.y = 5, 6
            O:Close()
            _G.GetCursorPosition = function() return 100, 100 end
            drag:GetScript("OnMouseDown")(drag, "RightButton")
            drag:GetScript("OnMouseUp")(drag, "RightButton", true)
            assertEquals(0, #events, e[1] .. ": a right click moves nothing")
            nearpx(row.x, 5)
            nearpx(row.y, 6)
            assertEquals(true, O:IsOpen(), e[1] .. ": the right click opens its page")
            O:Close()
            -- A right press that TRAVELED reads as a drag: no page, no move.
            drag:GetScript("OnMouseDown")(drag, "RightButton")
            _G.GetCursorPosition = function() return 400, 400 end
            drag:GetScript("OnMouseUp")(drag, "RightButton", true)
            assertEquals(false, O:IsOpen(), e[1] .. ": a travelled release opens nothing")
            assertEquals(0, #events)
            _G.GetCursorPosition = realCursor

            -- LOCKED: nothing registered, a stray OnDragStart starts nothing.
            ST:Set("Warlock", "Lock", true)
            ST:Set("General", "GlobalLock", true)
            assertRegistration(logs[e[1]], false, e[1] .. " locked")
            assertEquals(false, p._move)
            drag:GetScript("OnDragStart")(drag, "LeftButton")
            assertEquals(0, #events, e[1] .. ": locked = no StartMoving")
            nearpx(row.x, 5)
        end
    end)
end)
