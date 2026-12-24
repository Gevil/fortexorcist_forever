-- addon/Forte_Cooldown/tests/test_zzf_combat_drawn.lua
-- (File order: sorts after test_timeline.lua / test_zzc_motion.lua on purpose --
-- the Display's slot, splash and pulse pools only grow and those files pin
-- exact pool sizes from a fresh pool.)
-- Gate: the DRAWN state of the Cooldown bar (Timeline), driven by REAL Hunter
-- casts through the module's event frame and the real 10 Hz beat (M:Tick), in
-- combat, on an injected clock. Reads what the client would draw: icon
-- anchors, screen rects, the timer text, the scale labels, the caption, the
-- alphas.
--   * lanes: 1 / 2 / 4 / 10 simultaneous cooldowns, horizontal / vertical /
--     Flip, Width / Height / IconSize: axis position = the curve, the
--     perpendicular offset = the lane table, nothing below the bar with the
--     default, every timer text on its icon, no icon (or timer text) covered
--     by another when the lanes suffice, nothing leaves the screen at an edge;
--   * labels, "Bar text" alpha 0.90, icon time formats, caption, lock/unlock,
--     Auto-hide, Hide when out of combat, focus dimming / cross-fade (same
--     lane only), the time-range filters.
-- The runner shows only "expected truthy, got false" for a failed assert, so
-- matrix bodies run under `ctx` (label + the raised text) and test names carry
-- their context. Every scenario resets the Cooldown keys it uses, and hands
-- Settings, the bar position, Engine, combat state, GetTime and C_Spell back.
--
-- NOT asserted, documented: with Auto-hide (HideZero) on, the pulse of the
-- LAST cooldown to finish never shows -- the full pass hides the bar before it
-- spawns the pulse. Same in 1.0.10; the owner decides if it is a bug.
-- Known, not asserted: with IconSize below ~22 on a VERTICAL bar the timer
-- text of a lane-0 icon (~22 px wide) runs under the lane-1 icon (step = icon
-- size + gap).

local FX = ForteXorcist
local Engine = FX.Cooldown.Engine
local M = FX.Cooldown.Module
local Display = FX.Cooldown.Display
local S = FX.Cooldown.TimelineSkin
local TM = FX.Cooldown.TimelineMath
local Settings = FX.Settings

FX.LoadClassAddOn("HUNTER")

local BASE = 920000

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
    "HideZero", "HideCombat", "TextColor", "Lock", "MinRangeOn", "MinRange", "MaxRangeOn",
    "MaxRange", "MinRemainingOn", "MinRemaining", "MaxRemainingOn", "MaxRemaining" }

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

local function setPosition(point, relPoint, x, y)
    local c = Display.cfg
    c.point, c.relPoint, c.x, c.y = point, relPoint, x, y
    Display:ApplyPosition()
end

function rig.take()
    assertNil(rig.saved, "rig.take twice without rig.drop")
    if not M._eventFrame then M:OnEnable() end
    Display:Init()
    local c = Display.cfg
    local s = {
        time = _G.GetTime, cspell = _G.C_Spell, readAll = M.ReadAll,
        storage = Engine.learned, print = FX.Print,
        combat = InCombatLockdown() and true or false,
        pos = { c.point, c.relPoint, c.x, c.y },
        settings = {}, alt = Settings:Get("General", "AltTimeFormat"),
    }
    rig.saved = s
    for _, key in ipairs(KEYS) do
        s.settings[key] = Settings:Get("Cooldown", key)
        if not same(s.settings[key], Settings:GetDefault("Cooldown", key)) then
            Settings:Reset("Cooldown", key)
        end
    end
    if not same(s.alt, Settings:GetDefault("General", "AltTimeFormat")) then
        Settings:Reset("General", "AltTimeFormat")
    end
    setPosition("CENTER", "CENTER", 0, -150)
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
    if not same(Settings:Get("General", "AltTimeFormat"), s.alt) then
        Settings:Set("General", "AltTimeFormat", s.alt)
    end
    setPosition(s.pos[1], s.pos[2], s.pos[3], s.pos[4])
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
            if l:find("listener failed", 1, true) or l:find("failed:", 1, true) then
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
        "player", "Cast-CombatDrawn-" .. castN, id, 11)
    assertTrue(ok, "the real OnEvent script raised: " .. tostring(err))
end

--- Set keys, run, always reset them (reverse order).
local function with(keys, body)
    local done = {}
    local ok, err = pcall(function()
        for _, kv in ipairs(keys) do
            Settings:Set(kv[1], kv[2], kv[3])
            done[#done + 1] = kv
        end
        body()
    end)
    for i = #done, 1, -1 do Settings:Reset(done[i][1], done[i][2]) end
    if not ok then error(err, 0) end
end

-- ---------------------------------------------------------- the feeds ----
local FEEDS = {
    [1] = { "Bestial Wrath" },
    [2] = { "Feign Death", "Volley" },
    [4] = { "Freezing Trap" },
    [10] = { "Freezing Trap", "Feign Death", "Volley", "Aimed Shot", "Rapid Fire" },
}

--- Fresh bar with `n` simultaneous cooldowns started by real casts; the beat
--- then draws them at `at + 0.1`. Returns the draw clock.
local function startFeed(n, at)
    wipe(Engine.entries)
    Display:Update({}, at - 1)
    clock = at
    for _, spell in ipairs(FEEDS[n]) do cast(spell) end
    local got = 0
    for _ in pairs(Engine.entries) do got = got + 1 end
    assertEquals(n, got, "feed " .. n .. " started the wrong number of entries")
    clock = at + 0.1
    M:Tick(clock)
    return clock
end

-- --------------------------------------------------------- measurements ---
local function iconSize()
    if S.IconSizeOn and type(S.IconSize) == "number" and S.IconSize > 0 then return S.IconSize end
    return S.Height
end

local function drawnList()
    local out = {}
    for name, slot in pairs(Display._byName) do out[#out + 1] = { name = name, slot = slot } end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

local function rectOf(frame)
    return frame:GetLeft(), frame:GetBottom(), frame:GetRight(), frame:GetTop()
end

local EPS = 0.05
local function overlaps(a, b)
    return a[1] < b[3] - EPS and b[1] < a[3] - EPS and a[2] < b[4] - EPS and b[2] < a[4] - EPS
end

--- The text rect of a slot's timer: anchored BOTTOMLEFT of its icon, as wide
--- as the string (the sim's font metrics, else 5.5 px a glyph) and one 10 px
--- line high (the sim answers GetStringHeight with a ~34 px wrapped box that no
--- client draws).
local function textRect(slot)
    local l, b = rectOf(slot.frame)
    local ts = slot.timeFS
    local txt = ts:GetText() or ""
    local w = ts.GetStringWidth and ts:GetStringWidth() or 0
    if not w or w <= 0 then w = #txt * 5.5 end
    return { l, b, l + w, b + 11 }, w
end

--- Check the drawn state. `rectClear`: no two icons overlap (the lanes
--- suffice); `textClear`: no icon covers another's timer text.
local function checkDrawn(rectClear, textClear)
    local list = drawnList()
    local ih = iconSize()
    local top = Display._laneTop or 3
    local rects = {}
    for _, it in ipairs(list) do
        local slot = it.slot
        local e = Engine.entries[it.name]
        assertNotNil(e, "a slot without an entry: " .. it.name)
        assertTrue(slot.frame:IsShown(), it.name .. " is shown")
        local _, rel, _, ox, oy = slot.frame:GetPoint()
        assertTrue(rel == Display.bar, "icon rides the bar layer")
        local axis, perp = ox, oy
        if S.Vertical then axis, perp = oy, ox end
        if S.Flip then axis = -axis end
        near(axis, TM.pos(e.endTime - clock, S.Width, S.Height, S.Max, S.Loga), 0.05)
        local lane = slot._cl or 0
        assertTrue(lane >= 0 and lane <= top, it.name .. " lane " .. lane .. " within " .. top)
        near(perp, Display._laneMul[lane] * (ih + Display.LANE_GAP), 0.05)
        if S.LaneSide == "up" and not Display._lanesFlip then
            assertTrue(perp >= -0.01, it.name .. " is below the bar with 'up': " .. perp)
        end
        local ts = slot.timeFS
        assertTrue(ts:GetParent() == slot.frame, "timer parent")
        local tp, trel = ts:GetPoint()
        assertTrue(trel == slot.frame and tp == "BOTTOMLEFT", "timer anchored to its icon")
        rects[it.name] = { rectOf(slot.frame) }
    end
    for i = 1, #list do
        if rectClear then
            for j = i + 1, #list do
                assertFalse(overlaps(rects[list[i].name], rects[list[j].name]),
                    list[i].name .. " covers " .. list[j].name)
            end
        end
        if textClear then
            local tr = textRect(list[i].slot)
            for j = 1, #list do
                if j ~= i then
                    assertFalse(overlaps(tr, rects[list[j].name]), "the timer text of "
                        .. list[i].name .. " is covered by the icon of " .. list[j].name)
                end
            end
        end
    end
    return #list
end

-- ============================================================== defaults ==
test("defaults: the bar ships 250x24, horizontal, lanes up, Bar text alpha 0.90, locked", scenario(function()
    assertEquals(250, S.Width); assertEquals(24, S.Height)
    assertFalse(S.Vertical); assertFalse(S.Flip); assertFalse(S.IconSizeOn)
    assertEquals("up", S.LaneSide)
    assertEquals(0.9, S.TextColor[4])
    assertEquals(0.9, Settings:GetDefault("Cooldown", "TextColor")[4])
    assertTrue(Display.cfg.locked)
    assertEquals(24, Display.LANE_FOOT_MIN, "the lane footprint floor is the default icon size")
end))

-- ================================================================ lanes ==
local ORIENT = {
    { "H", {} },
    { "HF", { { "Cooldown", "Flip", true } } },
    { "V", { { "Cooldown", "Vertical", true } } },
    { "VF", { { "Cooldown", "Vertical", true }, { "Cooldown", "Flip", true } } },
}
local ICON36 = { { "Cooldown", "IconSizeOn", true }, { "Cooldown", "IconSize", 36 } }
local ICON16 = { { "Cooldown", "IconSizeOn", true }, { "Cooldown", "IconSize", 16 } }
local W400H40 = { { "Cooldown", "Width", 400 }, { "Cooldown", "Height", 40 } }
local W120 = { { "Cooldown", "Width", 120 } }

local function concat(...)
    local out = {}
    for _, t in ipairs({ ... }) do for _, kv in ipairs(t) do out[#out + 1] = kv end end
    return out
end

test("lanes: 1/2/4/10 simultaneous cooldowns -- curve, lane table, never below, no icon or timer text covered (4 orientations x default; H and VF x IconSize 36/16; H x W400H40/W120)",
scenario(function()
    local at = BASE
    local function run(label, keys)
        with(keys, function()
            for _, n in ipairs({ 1, 2, 4, 10 }) do
                at = at + 100
                startFeed(n, at)
                -- icon16 on a vertical bar: see the file header (known, not asserted)
                local textClear = n <= 4 and not (S.Vertical and iconSize() < 22)
                ctx(label .. "/n" .. n, function()
                    assertEquals(n, checkDrawn(n <= 4, textClear))
                end)
            end
        end)
    end
    for _, o in ipairs(ORIENT) do run(o[1] .. "/def", o[2]) end
    for _, o in ipairs({ ORIENT[1], ORIENT[4] }) do
        run(o[1] .. "/icon36", concat(o[2], ICON36))
        run(o[1] .. "/icon16", concat(o[2], ICON16))
    end
    run("H/W400H40", W400H40)
    run("H/W120", W120)
end))

test("lanes: IconSize 16 -- two same-lane icons one lane gap apart keep their timer text clear (footprint floor 24); the second steps to lane 1",
scenario(function()
    with(ICON16, function()
        local now = BASE + 20000
        local W, H, Max, Loga = S.Width, S.Height, S.Max, S.Loga
        local xa = TM.pos(30, W, H, Max, Loga)
        local lo, hi = 30, 299
        for _ = 1, 40 do                                   -- bisection, capped
            local mid = (lo + hi) / 2
            if TM.pos(mid, W, H, Max, Loga) - xa < 18.5 then lo = mid else hi = mid end
        end
        local tb = (lo + hi) / 2
        local function row(name, remaining)
            return { name = name, start = now - 1, duration = remaining + 1, endTime = now + remaining }
        end
        Display:Update({}, now - 1)
        Display:Update({ row("Bestial Wrath", 30), row("Rapid Fire", tb) }, now)
        local a, b = Display._byName["Bestial Wrath"], Display._byName["Rapid Fire"]
        assertEquals(0, a._cl); assertEquals(1, b._cl, "18.5 px apart is inside the 24 px footprint")
        local tr = textRect(a)
        assertFalse(overlaps(tr, { rectOf(b.frame) }), "the timer text of the first icon runs under its neighbour")
        -- Far enough apart (footprint 24 + gap 2 = 26): back on lane 0.
        Display:Update({}, now + 1)
        lo, hi = 30, 299
        for _ = 1, 40 do
            local mid = (lo + hi) / 2
            if TM.pos(mid, W, H, Max, Loga) - xa < 26.5 then lo = mid else hi = mid end
        end
        Display:Update({ row("Bestial Wrath", 30), row("Rapid Fire", (lo + hi) / 2) }, now + 2)
        assertEquals(0, Display._byName["Rapid Fire"]._cl, "26.5 px apart: lane 0 again")
    end)
end))

test("lanes: nothing below the bar with the default, the Hunter swing bar's 25 px stay free (n=10, H / HF below; V left)",
scenario(function()
    local at = BASE + 30000
    for _, o in ipairs({ ORIENT[1], ORIENT[2] }) do
        with(o[2], function()
            startFeed(10, at); at = at + 100
            local bar = { rectOf(Display.anchor) }
            for _, it in ipairs(drawnList()) do
                local _, b = rectOf(it.slot.frame)
                assertTrue(b >= bar[2] - 0.05, o[1] .. " " .. it.name .. " bottom " .. b .. " < bar bottom " .. bar[2])
            end
        end)
    end
    with(ORIENT[3][2], function()
        startFeed(10, at)
        local bar = { rectOf(Display.anchor) }
        for _, it in ipairs(drawnList()) do
            assertTrue(rectOf(it.slot.frame) >= bar[1] - 0.05, "vertical: " .. it.name .. " is left of the bar")
        end
    end)
end))

test("bar direction: soonest-ready icons sit at the origin end; Flip mirrors, Vertical goes bottom-up; the frame size follows",
scenario(function()
    local at = BASE + 40000
    local function coord(name, key)
        local l, b, r, t = rectOf(Display._byName[name].frame)
        return key == "x" and (l + r) / 2 or (b + t) / 2
    end
    local first, last = "Aimed Shot", "Rapid Fire"
    startFeed(10, at); at = at + 100
    assertTrue(coord(first, "x") < coord(last, "x"), "default: 6 s is left of 300 s")
    with({ { "Cooldown", "Flip", true } }, function()
        startFeed(10, at); at = at + 100
        assertTrue(coord(first, "x") > coord(last, "x"), "Flip: 6 s is right of 300 s")
    end)
    with({ { "Cooldown", "Vertical", true } }, function()
        startFeed(10, at); at = at + 100
        assertTrue(coord(first, "y") < coord(last, "y"), "Vertical: 6 s is below 300 s")
        assertEquals(S.Height, Display.anchor:GetWidth()); assertEquals(S.Width, Display.anchor:GetHeight())
    end)
    with({ { "Cooldown", "Vertical", true }, { "Cooldown", "Flip", true } }, function()
        startFeed(10, at); at = at + 100
        assertTrue(coord(first, "y") > coord(last, "y"), "Vertical+Flip: 6 s is above 300 s")
    end)
    assertEquals(250, Display.anchor:GetWidth()); assertEquals(24, Display.anchor:GetHeight())
end))

-- ====================================================== screen edges ======
test("lanes: a bar 30 px from the TOP / BOTTOM (horizontal) or LEFT / RIGHT (vertical) edge: every icon stays on screen for LaneSide up / both / down",
scenario(function()
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    local at = BASE + 50000
    local POS = {
        { "TOP", "TOP", 0, -30, false }, { "BOTTOM", "BOTTOM", 0, 30, false },
        { "LEFT", "LEFT", 30, 0, true }, { "RIGHT", "RIGHT", -30, 0, true },
    }
    for _, p in ipairs(POS) do
        for _, side in ipairs({ "up", "both", "down" }) do
            local keys = { { "Cooldown", "LaneSide", side } }
            if p[5] then keys[#keys + 1] = { "Cooldown", "Vertical", true } end
            with(keys, function()
                setPosition(p[1], p[2], p[3], p[4])
                at = at + 100
                startFeed(10, at)
                ctx(p[1] .. "/" .. side, function()
                    checkDrawn(false, false)
                    for _, it in ipairs(drawnList()) do
                        local l, b, r, t = rectOf(it.slot.frame)
                        assertTrue(l >= -0.5 and b >= -0.5 and r <= sw + 0.5 and t <= sh + 0.5,
                            string.format("%s leaves the screen (%.1f,%.1f,%.1f,%.1f of %dx%d)",
                                it.name, l, b, r, t, sw, sh))
                    end
                end)
            end)
        end
    end
end))

-- ========================================================= scale labels ===
local function shownTags()
    local out = {}
    for i = 1, #Display.tagFS do
        local fs = Display.tagFS[i]
        if fs:IsShown() then
            local _, _, _, ox, oy = fs:GetPoint()
            out[#out + 1] = { text = fs:GetText(), ox = ox, oy = oy, fs = fs }
        end
    end
    return out
end

local function labels()
    Display:BuildTags()
    local tags = shownTags()
    for _, t in ipairs(tags) do
        local _, _, _, a = t.fs:GetTextColor()
        assertTrue(math.abs(a - 0.9) < 1e-3, "label " .. t.text .. " alpha " .. a)
    end
    return tags
end

--- No two labels touch (6.6 px a glyph + 2 px; the add-on's own metrics).
local function checkNoTouch(tags, vertical)
    for i = 2, #tags do
        local a, b = tags[i - 1], tags[i]
        local ca, cb = vertical and a.oy or a.ox, vertical and b.oy or b.ox
        local need = vertical and 13 or ((#a.text + #b.text) / 2 * 6.6)
        assertTrue(math.abs(cb - ca) >= need + 2 - 0.05, a.text .. " touches " .. b.text)
    end
end

test("scale labels: default '0 1s 10s 30s 60s 2m 5m' at alpha 0.90, mirrored by Flip / Vertical, narrow bars drop labels (origin wins), none touch",
scenario(function()
    local function texts(tags)
        local t = {}
        for i, tag in ipairs(tags) do t[i] = tag.text end
        return table.concat(t, " ")
    end
    local tags = labels()
    assertEquals("0 1s 10s 30s 60s 2m 5m", texts(tags))
    checkNoTouch(tags, false)
    with({ { "Cooldown", "Flip", true } }, function()
        local t2 = labels()
        assertEquals("0", t2[1].text)
        assertTrue(t2[1].ox > t2[#t2].ox, "Flip: the 0 label is at the right end")
        checkNoTouch(t2, false)
    end)
    with({ { "Cooldown", "Vertical", true } }, function()
        local t3 = labels()
        assertEquals("0", t3[1].text)
        assertTrue(t3[1].oy < t3[#t3].oy, "Vertical: 0 at the bottom")
        checkNoTouch(t3, true)
        for _, t in ipairs(t3) do assertEquals(0, t.ox, "vertical labels ride the centre line") end
    end)
    for _, w in ipairs({ 180, 120, 60 }) do
        with({ { "Cooldown", "Width", w } }, function()
            local tw = labels()
            assertEquals("0", tw[1].text, "the origin label survives at width " .. w)
            assertTrue(#tw < 7, "width " .. w .. " drops labels")
            checkNoTouch(tw, false)
        end)
    end
    with({ { "Cooldown", "Height", 40 } }, function() checkNoTouch(labels(), false) end)
    with({ { "Cooldown", "TextColor", { 1, 1, 1, 0.3 } } }, function()
        local _, _, _, a = Display.tagFS[1]:GetTextColor()
        assertTrue(math.abs(a - 0.3) < 1e-3, "the alpha the player picks is the alpha drawn")
    end)
    local _, _, _, a = Display.tagFS[1]:GetTextColor()
    assertTrue(math.abs(a - 0.9) < 1e-3, "reset: back to 0.90")
end))

-- ====================================================== icon time text ====
test("icon time text: '0:26', '2:56' (m:ss default), '0:04', '0:00' at the end, '4.6' tenths with the alt format off and a live toggle, repaint only when the shown value moves",
scenario(function()
    local now = BASE + 60000
    local function row(name, remaining)
        return { name = name, start = now - 1, duration = remaining + 1, endTime = now + remaining }
    end
    local function textOf(remaining)
        Display:Update({}, now - 1)
        Display:Update({ row("Rapid Fire", remaining) }, now)
        return Display._byName["Rapid Fire"].timeFS:GetText()
    end
    assertEquals("0:26", textOf(26.4))
    assertEquals("0:26", textOf(26))
    assertEquals("0:25", textOf(25.99))
    assertEquals("2:56", textOf(176.2))
    assertEquals("0:04", textOf(4.6), "m:ss prints seconds, never tenths")
    assertEquals("0:00", textOf(0))
    assertEquals("0:00", textOf(-3), "a lapsed row never prints a negative")
    assertEquals("5:00", textOf(300))
    assertEquals("9:59", textOf(599.9))
    with({ { "General", "AltTimeFormat", false } }, function()
        assertEquals("4.6", textOf(4.6))
        assertEquals("26.4", textOf(26.4))
        assertEquals("2:56", textOf(176.2), "a minute and more stay m:ss")
        assertEquals("0.0", textOf(0))
        Display:Update({}, now - 1)
        Display:Update({ row("Rapid Fire", 4.6) }, now)
        assertEquals("4.6", Display._byName["Rapid Fire"].timeFS:GetText())
        Settings:Set("General", "AltTimeFormat", true)
        Display:Update({ row("Rapid Fire", 4.6) }, now)      -- the next beat repaints
        assertEquals("0:04", Display._byName["Rapid Fire"].timeFS:GetText(), "the live icon repaints at the toggle")
    end)
    Display:Update({}, now - 1)
    Display:Update({ row("Rapid Fire", 30) }, now)
    local fs = Display._byName["Rapid Fire"].timeFS
    assertEquals("0:30", fs:GetText())
    Display:Update({ row("Rapid Fire", 30) }, now + 0.4)
    assertEquals("0:29", fs:GetText())
end))

-- ================================================ caption / lock / unlock ==
test("caption 'Forte Cooldowns' shows only when unlocked and nothing is laned; /fx unlock and /fx lock print their messages and move the lock settings",
scenario(function()
    local at = BASE + 70000
    local function slash(msg)
        local before = #rig.printed
        local ok, err = pcall(FX.OnSlash, msg)
        assertTrue(ok, tostring(err))
        local out = {}
        for i = before + 1, #rig.printed do out[#out + 1] = rig.printed[i] end
        return out
    end
    assertEquals("Forte Cooldowns", Display.title:GetText())
    assertFalse(Display.title:IsShown(), "locked: no caption")
    local lines = slash("unlock")
    assertFalse(Display.cfg.locked)
    assertEquals(1, #lines)
    assertEquals("Forte bars unlocked: drag them where you want, then /fx lock.", lines[1])
    assertEquals(false, Settings:Get("Cooldown", "Lock"))
    Display:Update({}, at)
    assertTrue(Display.title:IsShown(), "unlocked, empty bar: the caption shows")
    startFeed(1, at + 10)
    assertTrue(Display.title:IsShown(), "unlocked, one lane-0 icon: the caption shows")
    startFeed(2, at + 20)
    assertEquals(1, Display._byName["Volley"]._cl + Display._byName["Feign Death"]._cl)
    assertFalse(Display.title:IsShown(), "a laned icon sits where the caption is: it steps aside")
    startFeed(4, at + 30)
    assertFalse(Display.title:IsShown())
    wipe(Engine.entries)
    clock = at + 40
    M:Tick(clock)
    assertTrue(Display.title:IsShown(), "the crowd is gone: the caption returns")
    lines = slash("lock")
    assertEquals("Forte bars locked.", lines[1])
    assertTrue(Display.cfg.locked)
    assertEquals(true, Settings:Get("Cooldown", "Lock"))
    assertFalse(Display.title:IsShown())
    startFeed(1, at + 50)
    assertFalse(Display.title:IsShown(), "locked: never")
end))

-- ========================================================== visibility ====
test("Auto-hide (HideZero): hidden with nothing on the bar, shown on the pass the first cooldown lands, hidden again after the last ready pulse; no motion script while hidden",
scenario(function()
    local at = BASE + 80000
    with({ { "Cooldown", "HideZero", true } }, function()
        wipe(Engine.entries)
        clock = at
        M:Tick(clock)
        assertFalse(Display._shown and true or false, "empty bar hidden")
        assertFalse(Display.anchor:IsShown())
        assertFalse(Display:Motion(clock + 0.01), "a hidden bar runs no motion")
        assertNil(M._renderFrame:GetScript("OnUpdate"), "and carries no per-frame script")
        cast("Bestial Wrath")
        clock = at + 0.1
        M:Tick(clock)
        assertTrue(Display._shown and Display.anchor:IsShown(), "the first cooldown shows the bar on that pass")
        assertNotNil(Display._byName["Bestial Wrath"])
        clock = at + 0.1 + 121
        M:Tick(clock)                                   -- Sweep pops it
        -- issue #1: the bar stays for the last cooldown's ready pulse, then hides
        assertTrue(Display.anchor:IsShown(), "up while the last ready pulse plays")
        clock = clock + 1.5
        M:Tick(clock)
        assertFalse(Display.anchor:IsShown(), "nothing left: hidden again")
    end)
end))

test("Hide when out of combat: toggle the combat state mid-scenario -- the entries live on, the bar hides on the next beat and returns with every row in place",
scenario(function()
    local at = BASE + 90000
    with({ { "Cooldown", "HideCombat", true } }, function()
        startFeed(4, at)
        assertTrue(Display.anchor:IsShown(), "in combat: shown")
        assertEquals(4, #drawnList())
        assertTrue(pcall(A_Admin.SetInCombat, false))
        assertFalse(InCombatLockdown())
        clock = at + 1
        M:Tick(clock)
        assertFalse(Display.anchor:IsShown(), "out of combat: hidden on the next beat")
        assertFalse(Display:Motion(clock + 0.01))
        assertNil(M._renderFrame:GetScript("OnUpdate"), "hidden: no per-frame work")
        local n = 0
        for _ in pairs(Engine.entries) do n = n + 1 end
        assertEquals(4, n, "the cooldowns keep running while hidden")
        cast("Bestial Wrath")                          -- a cast while hidden, then back into combat
        clock = at + 2
        M:Tick(clock)
        assertFalse(Display.anchor:IsShown())
        pcall(A_Admin.SetInCombat, true)
        assertTrue(InCombatLockdown())
        clock = at + 3
        M:Tick(clock)
        assertTrue(Display.anchor:IsShown(), "back in combat: shown")
        assertEquals(5, checkDrawn(false, false), "all five on the bar again")
        assertNotNil(M._renderFrame:GetScript("OnUpdate"), "motion resumes")
    end)
end))

-- ====================================================== groups / dimming ===
test("cross-fade groups are same-lane only (the overflow lane); every other icon stays at full alpha; the group focus sums to AlphaMax; a failed cast steals the focus",
scenario(function()
    local at = startFeed(10, BASE + 100000)
    local t0 = at - 0.1
    local groupSlots = {}
    for _, it in ipairs(drawnList()) do
        if it.slot._mG then groupSlots[#groupSlots + 1] = it end
    end
    assertTrue(#groupSlots >= 2, "the overflow pile forms a group")
    local lane = groupSlots[1].slot._cl
    for _, it in ipairs(groupSlots) do
        assertEquals(lane, it.slot._cl, it.name .. ": a group is one lane")
    end
    assertEquals(Display._laneTop, lane, "the group lives in the overflow lane")
    for step = 0, 11 do
        clock = t0 + 1.2 + step * 0.5                   -- past the 1 s fade-in, across hand-offs
        M:Tick(clock)
        Display:Motion(clock)
        local sum = 0
        for _, it in ipairs(drawnList()) do
            local a = it.slot.frame:GetAlpha()
            if it.slot._mG then
                sum = sum + a
            else
                assertTrue(math.abs(a - S.AlphaMax) < 1e-3, it.name .. " (own lane) dimmed to " .. a)
            end
        end
        assertTrue(math.abs(sum - S.AlphaMax) < 1e-3, "group focus visibility " .. sum .. " at +" .. (clock - t0))
    end
    local name = groupSlots[#groupSlots].name
    local id = FX.Data.HunterByName[name]
    rig.ids[id] = name
    local ef = Display._eventFrame
    local h = ef:GetScript("OnEvent")
    assertNotNil(h, "Warn is on by default: the failed-cast handler is installed")
    h(ef, "UNIT_SPELLCAST_FAILED", "player", "Cast-CombatDrawnFail", id, 0)
    clock = clock + 0.05
    M:Tick(clock)
    local slot = Display._byName[name]
    assertTrue(math.abs(slot.frame:GetAlpha() - S.AlphaMax) < 1e-3, "the warned icon takes full focus")
    assertTrue(slot.alert:IsShown(), "and its attention spark shows")
    clock = clock + 0.7
    M:Tick(clock)
    assertFalse(slot.alert:IsShown(), "the spark ends after the 0.5 s window")
end))

-- ================================================================ filters ==
test("time-range filters (Min/Max range, Min/Max remaining) and HideZero: filtered rows take no slot and no lane; resets bring every row back",
scenario(function()
    local at = BASE + 110000
    local function names()
        local out = {}
        for _, it in ipairs(drawnList()) do out[#out + 1] = it.name end
        return table.concat(out, ",")
    end
    startFeed(10, at)
    local all = names()
    local function run(keys, expectGone)
        with(keys, function()
            at = at + 100
            startFeed(10, at)
            for _, gone in ipairs(expectGone) do
                assertNil(Display._byName[gone], gone .. " should be filtered")
            end
            assertEquals(10 - #expectGone, #drawnList())
            checkDrawn(false, false)
        end)
        at = at + 100
        startFeed(10, at)
        assertEquals(all, names(), "the reset brings every row back")
    end
    run({ { "Cooldown", "MinRangeOn", true }, { "Cooldown", "MinRange", 7 } }, { "Aimed Shot", "Multi-Shot" })
    run({ { "Cooldown", "MaxRangeOn", true }, { "Cooldown", "MaxRange", 100 } }, { "Rapid Fire" })
    run({ { "Cooldown", "MinRemainingOn", true }, { "Cooldown", "MinRemaining", 20 } }, { "Aimed Shot", "Multi-Shot", "Strider Kick" })
    run({ { "Cooldown", "MaxRemainingOn", true }, { "Cooldown", "MaxRemaining", 100 } }, { "Rapid Fire" })
    with({ { "Cooldown", "MinRangeOn", true }, { "Cooldown", "MinRange", 20 },
           { "Cooldown", "MaxRangeOn", true }, { "Cooldown", "MaxRange", 40 } }, function()
        startFeed(10, at + 500)
        assertEquals(6, #drawnList(), "only the 30 s rows (4 traps, Feign Death, Volley) pass")
    end)
    with({ { "Cooldown", "HideZero", true }, { "Cooldown", "MinRangeOn", true }, { "Cooldown", "MinRange", 1000 } }, function()
        startFeed(10, at + 700)
        assertEquals(0, Display._lastCount, "nothing is drawn after the filter")
        assertFalse(Display.anchor:IsShown(), "everything filtered: auto-hidden")
    end)
end))
