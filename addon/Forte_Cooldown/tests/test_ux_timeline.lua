-- addon/Forte_Cooldown/tests/test_ux_timeline.lua
-- UX review 2026-12-06 (docs/research/ui-ux-review-2026-12-06.md), Cooldown bar:
--   B2  scale labels: readable alpha, outline flag, unit suffix, overlap rule
--   A5  icon lanes: icons that would overlap step off the axis, perpendicular
--   B11 /fx lock + /fx unlock print what they really lock
-- Driven through the Display's real passes (Update = full pass, Motion = the
-- per-frame pass the render script calls) and the real slash path
-- (FX.OnSlash -> Display:Slash). Frame-free halves are unit-tested on
-- TimelineMath directly.

local FX = ForteXorcist
local Display = FX.Cooldown.Display
local TM = FX.Cooldown.TimelineMath
local S = FX.Cooldown.TimelineSkin
local Settings = FX.Settings

local function near(actual, expected, msg)
    return assertTrue(math.abs(actual - expected) < 1e-3,
        (msg or "value") .. ": expected " .. tostring(expected)
        .. ", got " .. tostring(actual))
end

local function slotOf(name) return Display._byName[name] end

--- One lane step, from the one formula the add-on states: the drawn icon
--- size plus the lane gap (a laned icon clears the icon of the lane below).
local function laneStep(iconSize) return iconSize + Display.LANE_GAP end

--- A test body run with the LaneSide setting at `value` (the store, so the
--- real wiring runs), the default restored afterwards. The lane tests that
--- describe the alternating {0,+1,-1,+2} pattern run under "both".
local function withSide(value, body)
    return function()
        Display:Init()
        Settings:Set("Cooldown", "LaneSide", value)
        local ok, err = pcall(body)
        Settings:Reset("Cooldown", "LaneSide")
        if not ok then error(err, 0) end
    end
end

--- `n` crowded rows that all share one lane chain (0.1 s apart on the curve).
local function feedN(now, n, prefix)
    local f = {}
    for i = 1, n do f[i] = {
        name = prefix .. i, start = 0, duration = 999,
        endTime = now + 30 + (i - 1) * 0.1,
    } end
    return f
end

local function row(name, endTime)
    return { name = name, start = 0, duration = 999, endTime = endTime }
end

--- The icon frame's (x, y) offsets from its bar anchor.
local function offsets(name)
    local _, _, _, x, y = slotOf(name).frame:GetPoint()
    return x, y
end

local function shownTags()
    local out = {}
    for i = 1, #Display.tagFS do
        local fs = Display.tagFS[i]
        if fs:IsShown() then out[#out + 1] = fs end
    end
    return out
end

-- ============================================================ B2 labels ==

test("B2: TM.tagText carries a unit: seconds up to 60, minutes above, zero bare", function()
    assertEquals("0", TM.tagText(0))
    assertEquals("1s", TM.tagText(1))
    assertEquals("10s", TM.tagText(10))
    assertEquals("30s", TM.tagText(30))
    assertEquals("60s", TM.tagText(60), "60 stays seconds (the source's strict > 60 rule)")
    assertEquals("2m", TM.tagText(120))
    assertEquals("5m", TM.tagText(300))
    assertEquals("1.5m", TM.tagText(90))
end)

test("B2: the default scale reads 0 1s 10s 30s 60s 2m 5m, white, outlined, legible", function()
    Display:Init()
    Settings:Set("Cooldown", "TextColor", { 1, 1, 1, 0.90 })   -- the readable setting, explicitly
    Display:BuildTags()
    local want = { "0", "1s", "10s", "30s", "60s", "2m", "5m" }
    local tags = shownTags()
    assertEquals(#want, #tags, "every default label fits the default 250 px bar")
    for i, text in ipairs(want) do
        assertEquals(text, tags[i]:GetText())
        local r, g, b, a = tags[i]:GetTextColor()
        near(r, 1, "red"); near(g, 1, "green"); near(b, 1, "blue")
        assertTrue(a >= 0.85, "label " .. text .. " alpha " .. a .. " >= 0.85")
        local _, _, flags = tags[i]:GetFont()
        if flags ~= nil then
            assertTrue(tostring(flags):find("OUTLINE", 1, true) ~= nil,
                "label " .. text .. " carries the icon text's outline flag, got " .. tostring(flags))
        end
    end
    Settings:Reset("Cooldown", "TextColor")
end)

test("B2: the drawn alpha is exactly the Bar text setting (no floor)", function()
    Display:Init()
    Display:BuildTags()
    local tag = Display.tagFS[1]
    Settings:Set("Cooldown", "TextColor", { 0.25, 0.75, 0.50, 0.10 })
    local r, g, b, a = tag:GetTextColor()
    near(r, 0.25); near(g, 0.75); near(b, 0.50)
    near(a, 0.10, "a player's faint choice is kept")
    Settings:Set("Cooldown", "TextColor", { 1, 1, 1, 0.95 })
    local _, _, _, a2 = tag:GetTextColor()
    near(a2, 0.95)
    -- A label built AFTER the change reads the same value.
    Display:BuildTags()
    local _, _, _, a3 = Display.tagFS[2]:GetTextColor()
    near(a3, 0.95)
    Settings:Reset("Cooldown", "TextColor")
    local _, _, _, a4 = tag:GetTextColor()
    near(a4, Settings:GetDefault("Cooldown", "TextColor")[4])
    near(a4, 0.90, "the default (no saved value) draws the scale labels at 0.90")
end)

test("B2: the skin's own default and the SetTextColor fallback agree with the 0.90 option default", function()
    Display:Init()
    Settings:Reset("Cooldown", "TextColor")
    near(S.TextColor[4], 0.90, "skin alpha after the default is applied")
    local saved = S.TextColor
    Display:SetTextColor({ 0.5, 0.5, 0.5 })          -- no alpha given
    near(S.TextColor[4], 0.90, "the missing-alpha fallback")
    Display:SetTextColor(saved)
    Settings:Reset("Cooldown", "TextColor")
end)

test("B2: TM.tagsFit keeps the origin end and drops a label that would touch its neighbour", function()
    local list = {
        { x = 10, text = "1s" },     -- 13.2 px wide at 6.6 px a glyph: 3.4 .. 16.6
        { x = 14, text = "10s" },    -- 4.2 .. 23.8 touches the kept one: dropped
        { x = 40, text = "30s" },    -- 30.1 .. 49.9 clear: kept
        { x = 52, text = "60s" },    -- 42.1 .. 61.9 touches 30s: dropped
        { x = 80, text = "2m" },     -- clear: kept
    }
    local kept = TM.tagsFit(list, 6.6, 2)
    assertEquals(3, kept)
    assertTrue(list[1].keep); assertFalse(list[2].keep)
    assertTrue(list[3].keep); assertFalse(list[4].keep); assertTrue(list[5].keep)
    -- Exactly at the gap is clear: 16.6 + 2 = 18.6 <= x - 6.6 -> x >= 25.2.
    local edge = { { x = 10, text = "1s" }, { x = 25.2, text = "1s" } }
    assertEquals(2, TM.tagsFit(edge, 6.6, 2))
    local near2 = { { x = 10, text = "1s" }, { x = 25.1, text = "1s" } }
    assertEquals(1, TM.tagsFit(near2, 6.6, 2))
    -- A fixed extent (a vertical bar's one text line) replaces the glyph count.
    local tall = { { x = 0, text = "300" }, { x = 15, text = "300" }, { x = 16, text = "1" } }
    assertEquals(2, TM.tagsFit(tall, 6.6, 2, 13))
    assertTrue(tall[1].keep); assertTrue(tall[2].keep); assertFalse(tall[3].keep)
end)

test("B2: a narrow bar drops labels (deterministically) and the wide bar brings them back",
function()
    Display:Init()
    local W, H = S.Width, S.Height
    Display:SetSize(70, H)
    local narrow = #shownTags()
    assertTrue(narrow >= 1 and narrow < 7, "labels dropped on a 70 px bar: " .. narrow)
    assertEquals("0", shownTags()[1]:GetText(), "the origin end keeps its label")
    -- Neighbouring SHOWN labels follow the rule's own arithmetic.
    local list = TM.tags(S.CustomTags, 70, H, S.Max, S.Loga)
    list[#list + 1] = { value = S.Max, x = TM.pos(S.Max, 70, H, S.Max, S.Loga) }
    for i = 1, #list do list[i].text = TM.tagText(list[i].value) end
    assertEquals(narrow, TM.tagsFit(list, 11 * 0.6, 2))
    -- Same input, same answer (no per-call state).
    assertEquals(narrow, TM.tagsFit(list, 11 * 0.6, 2))
    Display:SetSize(W, H)
    assertEquals(7, #shownTags(), "the default width fits all seven again")
end)

-- ============================================================= A5 lanes ==

local function fake(...)
    local slots = {}
    for i, x in ipairs({ ... }) do slots[i] = { _mx = x } end
    return slots
end

test("A5: the lane rule -- far edge + 2 px clear of the near edge, lowest free lane, lane 3 absorbs the rest",
function()
    local ih = S.Height                      -- icon size == bar height by default
    -- Exactly ih + 2 apart is clear (lane 0 again); a hair closer is not.
    local s = fake(0, ih + 2, 2 * (ih + 2) - 0.1)
    Display._AssignLanes({ _islot = s }, 3)
    assertEquals(0, s[1]._cl); assertEquals(0, s[2]._cl)
    assertEquals(1, s[3]._cl, "0.1 px short of the gap: next lane")
    -- Five icons on one spot: lanes 0, 1, 2, then 3 twice (overlap accepted).
    local pile = fake(50, 50, 50, 50, 50)
    Display._AssignLanes({ _islot = pile }, 5)
    for i, lane in ipairs({ 0, 1, 2, 3, 3 }) do
        assertEquals(lane, pile[i]._cl, "icon " .. i)
    end
    -- A lane frees up again once its icon's far edge is passed.
    local mix = fake(0, 5, 10, 15, 200)
    Display._AssignLanes({ _islot = mix }, 5)
    assertEquals(0, mix[1]._cl); assertEquals(1, mix[2]._cl)
    assertEquals(2, mix[3]._cl); assertEquals(3, mix[4]._cl)
    assertEquals(0, mix[5]._cl)
end)

test("A5: an out-of-order feed is ordered in place along the axis; the scratch is left empty",
function()
    local s = fake(100, 10, 105, 10.5)
    Display._AssignLanes({ _islot = s }, 4)
    -- Axis order: 10 (l0), 10.5 (l1), 100 (l0), 105 (l1).
    assertEquals(0, s[2]._cl); assertEquals(1, s[4]._cl)
    assertEquals(0, s[1]._cl); assertEquals(1, s[3]._cl)
    -- The input array itself is never reordered (the Motion pass reads it by index).
    assertEquals(100, s[1]._mx); assertEquals(10, s[2]._mx)
end)

test("A5: four cooldowns ending within 0.5 s get four distinct perpendicular offsets; the axis stays true",
withSide("both", function()
    Display:Init()
    local now = 61000
    local H = S.Height
    local step = laneStep(H)
    Display:Update({}, now - 1)
    Display:Update({
        row("LaneA", now + 30), row("LaneB", now + 30.1),
        row("LaneC", now + 30.2), row("LaneD", now + 30.4),
    }, now)
    local seen = {}
    local axis = TM.pos(30, S.Width, S.Height, S.Max, S.Loga)
    local want = { LaneA = 0, LaneB = step, LaneC = -step, LaneD = 2 * step }
    for name, y in pairs(want) do
        local x, oy = offsets(name)
        near(oy, y, name .. " perpendicular offset")
        assertTrue(math.abs(x - axis) < 1.5, name .. " stays on the true axis position")
        assertNil(seen[oy], "distinct offset for " .. name)
        seen[oy] = true
    end
    -- Frame and timer text: the bar frame is unchanged, nothing clips, the
    -- text still rides its icon.
    assertEquals(S.Width, Display.anchor:GetWidth())
    assertEquals(S.Height, Display.anchor:GetHeight())
    for _, frame in ipairs({ Display.anchor, Display.bar }) do
        if frame.GetClipsChildren then
            assertFalse(frame:GetClipsChildren() and true or false,
                "icons may extend outside the bar frame")
        end
    end
    for name in pairs(want) do
        local slot = slotOf(name)
        local _, rel = slot.timeFS:GetPoint()
        assertTrue(rel == slot.frame, name .. " timer text is anchored to its own icon")
        assertTrue(slot.timeFS:GetParent() == slot.frame)
    end
    Display:Update({}, now + 1)
end))

test("A5: well-separated icons all stay on lane 0", function()
    Display:Init()
    local now = 61100
    Display:Update({}, now - 1)
    Display:Update({
        row("SepA", now + 10), row("SepB", now + 60),
        row("SepC", now + 120), row("SepD", now + 250),
    }, now)
    for _, name in ipairs({ "SepA", "SepB", "SepC", "SepD" }) do
        local _, y = offsets(name)
        near(y, 0, name .. " rides the bar")
    end
    Display:Update({}, now + 1)
end)

test("A5: lanes follow the clock -- icons that drift apart drop back to lane 0", function()
    Display:Init()
    local now = 61200
    Display:Update({}, now - 1)
    Display:Update({ row("DriftA", now + 1), row("DriftB", now + 20) }, now)
    local _, y0 = offsets("DriftB")
    near(y0, 0, "20 s and 1 s are far apart on the curve")
    -- Same remaining time: they collide on the next motion frame.
    slotOf("DriftB")._mEnd = now + 1.05
    Display:Motion(now)
    local _, y1 = offsets("DriftB")
    near(y1, laneStep(S.Height), "the later icon steps to lane 1")
    slotOf("DriftB")._mEnd = now + 20
    Display:Motion(now)
    local _, y2 = offsets("DriftB")
    near(y2, 0, "and back to the bar when the crowd is gone")
    Display:Update({}, now + 2)
end)

test("A5: a vertical bar offsets along x (right, left, right x2); the axis rides y", withSide("both", function()
    Display:Init()
    local now = 61300
    local step = laneStep(S.Height)
    Settings:Set("Cooldown", "Vertical", true)
    Display:Update({}, now - 1)
    Display:Update({
        row("VA", now + 30), row("VB", now + 30.1), row("VC", now + 30.2),
        row("VD", now + 30.3),
    }, now)
    local axis = TM.pos(30, S.Width, S.Height, S.Max, S.Loga)
    local x, y = offsets("VA"); near(x, 0); near(y, axis, "axis")
    x = offsets("VB"); near(x, step, "lane 1: right")
    x = offsets("VC"); near(x, -step, "lane 2: left")
    x = offsets("VD"); near(x, 2 * step, "lane 3: right, two steps")
    for _, name in ipairs({ "VA", "VB", "VC", "VD" }) do
        local _, oy = offsets(name)
        assertTrue(math.abs(oy - axis) < 1.5, name .. " axis stays y")
    end
    -- Frame size: the swapped one, unchanged by the lanes.
    assertEquals(S.Height, Display.anchor:GetWidth())
    assertEquals(S.Width, Display.anchor:GetHeight())
    -- Vertical + Flip: the axis negates, the lanes keep their sides.
    Settings:Set("Cooldown", "Flip", true)
    Display:Update({
        row("VA", now + 30), row("VB", now + 30.1), row("VC", now + 30.2),
        row("VD", now + 30.3),
    }, now)
    x, y = offsets("VA"); near(x, 0); near(y, -axis, "flipped axis")
    x = offsets("VB"); near(x, step)
    x = offsets("VC"); near(x, -step)
    Settings:Reset("Cooldown", "Flip")
    Settings:Reset("Cooldown", "Vertical")
    Display:Update({}, now + 1)
end))

test("A5: a flipped horizontal bar mirrors the axis, not the lane sides", withSide("both", function()
    Display:Init()
    local now = 61400
    local step = laneStep(S.Height)
    Settings:Set("Cooldown", "Flip", true)
    Display:Update({}, now - 1)
    Display:Update({ row("FA", now + 30), row("FB", now + 30.1), row("FC", now + 30.2) }, now)
    local axis = TM.pos(30, S.Width, S.Height, S.Max, S.Loga)
    local x, y = offsets("FA"); near(y, 0); near(x, -axis, "flipped axis")
    x, y = offsets("FB"); near(y, step, "lane 1 is above"); assertTrue(math.abs(x + axis) < 1.5)
    x, y = offsets("FC"); near(y, -step, "lane 2 is below"); assertTrue(math.abs(x + axis) < 1.5)
    Settings:Reset("Cooldown", "Flip")
    Display:Update({}, now + 1)
end))

test("A5: the lane step follows the icon size", function()
    Display:Init()
    local now = 61450
    Settings:Set("Cooldown", "IconSizeOn", true)
    Settings:Set("Cooldown", "IconSize", 40)
    Display:Update({}, now - 1)
    Display:Update({ row("IA", now + 30), row("IB", now + 30.1) }, now)
    local _, y = offsets("IB")
    near(y, laneStep(40), "one step = the drawn icon size + the lane gap")
    Settings:Set("Cooldown", "IconSize", 20)
    Display:Motion(now)
    _, y = offsets("IB")
    near(y, laneStep(20), "a resize re-places the laned icon")
    Settings:Reset("Cooldown", "IconSize")
    Settings:Reset("Cooldown", "IconSizeOn")
    Display:Update({}, now + 1)
end)

test("A5: the splash and the ready pulse keep their axis placement under a lane", function()
    Display:Init()
    local now = 61500
    Settings:Set("Cooldown", "SplashOnCast", true)      -- the first-sighting splash is opt-in
    Display:Update({}, now - 1)
    Display:UpdateSplashes(now + 1000)
    Display:UpdatePulses(now + 1000)
    Display:Update({ row("SpA", now + 30), row("SpB", now + 30.1) }, now)
    local W, H, Inset = S.Width, S.Height, S.Inset
    local cx = TM.pos(30, W, H, S.Max, S.Loga) + H * 0.5 - (W - 2 * Inset) * 0.5
    local n = 0
    for _, sp in ipairs(Display.splashPool) do
        if sp._endAt then
            n = n + 1
            local _, rel, _, x, y = sp.frame:GetPoint()
            assertTrue(rel == Display.anchor, "splash rides the bar anchor")
            assertTrue(math.abs(x - cx) < 1.5, "splash x on the axis: " .. x .. " vs " .. cx)
            near(y, 0, "splash never takes the lane offset")
        end
    end
    assertTrue(n >= 2, "both first sightings splashed (" .. n .. ")")
    -- The ready pulse of a laned icon: on the anchor, on the axis line (y = 0).
    local laneY = select(2, offsets("SpB"))
    near(laneY, laneStep(H), "SpB is laned")
    Display:OnReady("SpB", now + 0.1)
    Display:Update({ row("SpA", now + 30) }, now + 0.05)
    local pulse = Display.pulsePool[1]
    assertNotNil(pulse, "the release spawned the pulse")
    local _, rel, _, _, py = pulse.frame:GetPoint()
    assertTrue(rel == Display.anchor, "pulse rides the bar anchor")
    near(py, 0, "pulse never takes the lane offset")
    Settings:Reset("Cooldown", "SplashOnCast")
    Display:Update({}, now + 1)
    Display:UpdateSplashes(now + 1000)
    Display:UpdatePulses(now + 1000)
end)

test("A5: lanes allocate nothing per frame (GC stopped, 8 crowded icons, 2000 motion frames)",
function()
    Display:Init()
    if type(collectgarbage) ~= "function" then
        print("[ux] collectgarbage absent: the allocation test is skipped")
        return
    end
    local now = 61600
    Display:Update({}, now - 1)
    local feed = {}
    for i = 1, 8 do feed[i] = row("GcLane" .. i, now + 30 + i * 0.05) end
    feed[9] = row("GcLane9", now + 120)
    feed[10] = row("GcLane10", now + 250)
    Display:Update(feed, now)
    for i = 1, 50 do Display:Motion(now + i / 165) end      -- warm first-use caches
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    local frames = 2000
    for i = 1, frames do Display:Motion(now + 0.3 + i / 1650) end
    local after = collectgarbage("count")
    collectgarbage("restart")
    print(string.format("[ux] lanes: %d frames x 10 icons: %.3f bytes/frame",
        frames, (after - before) * 1024 / frames))
    assertEquals(0, after - before, "no table, closure or string per motion frame")
    Display:Update({}, now + 5)
end)

test("A5: a hidden bar runs no motion pass at all", function()
    Display:Init()
    local now = 61700
    Display:Update({}, now - 1)
    Display:Update({ row("HidA", now + 30), row("HidB", now + 30.1) }, now)
    Settings:Set("Cooldown", "Enable", false)
    Display:Update({ row("HidA", now + 30), row("HidB", now + 30.1) }, now + 0.1)
    assertFalse(Display._shown and true or false)
    assertFalse(Display:Motion(now + 0.2), "hidden: Motion answers no-animation and does nothing")
    Settings:Reset("Cooldown", "Enable")
    Display:Update({}, now + 1)
end)

-- ======================================================== B11 /fx lock ==

local function slash(msg)
    local lines = {}
    local real = FX.Print
    FX.Print = function(m) lines[#lines + 1] = tostring(m) end
    local ok, err = pcall(FX.OnSlash, msg)
    FX.Print = real
    if not ok then error(err, 0) end
    return lines
end

test("B11: /fx unlock and /fx lock print what they do, through the real slash path", function()
    Display:Init()
    local lines = slash("unlock")
    assertEquals(1, #lines)
    assertEquals("Forte bars unlocked: drag them where you want, then /fx lock.", lines[1])
    assertFalse(Display.cfg.locked)
    assertEquals(false, Settings:Get("Cooldown", "Lock"))
    assertEquals(false, Settings:Get("General", "GlobalLock"),
        "the shared lock the other Forte frames follow moved with it")
    local splash = FX.Cooldown.Splash
    if splash and splash.cfg then
        assertFalse(splash.cfg.locked, "the Secondary Splash window followed")
    end

    lines = slash("lock")
    assertEquals(1, #lines)
    assertEquals("Forte bars locked.", lines[1])
    assertTrue(Display.cfg.locked)
    assertEquals(true, Settings:Get("Cooldown", "Lock"))
    assertEquals(true, Settings:Get("General", "GlobalLock"))
    if splash and splash.cfg then
        assertTrue(splash.cfg.locked)
    end
    for _, line in ipairs(lines) do
        assertNil(line:find("cooldown display", 1, true))
    end
end)

test("B11: the slash dispatcher lower-cases and trims (SlashCmdList path)", function()
    Display:Init()
    local lines, real = {}, FX.Print
    FX.Print = function(m) lines[#lines + 1] = tostring(m) end
    local ok, err = pcall(SlashCmdList.FORTEXORCIST, "  UNLOCK ")
    FX.Print = real
    assertTrue(ok, tostring(err))
    assertEquals("Forte bars unlocked: drag them where you want, then /fx lock.", lines[1])
    slash("lock")
    assertTrue(Display.cfg.locked)
end)

-- ============================================ A5 lanes vs the cross-fade ==

test("A5: TM.group chains only icons of the SAME lane (no lane = lane 0, as before)", function()
    local function e(x, lane) return { x = x, lane = lane } end
    local a, b, c = e(0, 0), e(5, 1), e(10, 0)
    local g = TM.group({ a, b, c }, 24)
    assertEquals(2, #g, "the lane-1 icon is not in the lane-0 chain")
    assertEquals(2, #g[1]); assertTrue(g[1][1] == a and g[1][2] == c)
    assertEquals(1, #g[2]); assertTrue(g[2][1] == b)
    -- Without lanes the three overlapping entries are one chain, exactly as before.
    local plain = TM.group({ { x = 0 }, { x = 5 }, { x = 10 } }, 24)
    assertEquals(1, #plain)
    assertEquals(3, #plain[1])
    -- The scratch form reuses its lists and leaves no lane state behind.
    local out = {}
    assertEquals(2, #TM.group({ a, b, c }, 24, out))
    assertEquals(1, #TM.group({ { x = 0 }, { x = 5 } }, 24, out))
end)

test("A5: two overlapping icons in DIFFERENT lanes both stay at full alpha (no fade cycle)", function()
    Display:Init()
    local now = 62000
    Display:Update({}, now - 1)
    local feed = {
        row("UA", now + 20.0), row("UB", now + 20.35),
    }
    Display:Update(feed, now)
    local a, b = slotOf("UA"), slotOf("UB")
    assertEquals(0, a._cl); assertEquals(1, b._cl, "overlapping: lanes 0 and 1")
    assertNil(a._mG, "no overlap group")
    assertNil(b._mG)
    -- After the fade-in, across a whole cross-fade period and a hand-off.
    for _, dt in ipairs({ 1.0, 1.25, 1.5, 1.75, 2.0, 2.4 }) do
        Display:Update(feed, now + dt)
        near(a.frame:GetAlpha(), S.AlphaMax, "A at +" .. dt)
        near(b.frame:GetAlpha(), S.AlphaMax, "B at +" .. dt)
        Display:Motion(now + dt + 0.05)
        near(a.frame:GetAlpha(), S.AlphaMax, "A motion at +" .. dt)
        near(b.frame:GetAlpha(), S.AlphaMax, "B motion at +" .. dt)
    end
    Display:Update({}, now + 3)
end)

test("A5: overlapping icons that share a lane (lane 3 overflow) still cross-fade as before", function()
    Display:Init()
    local now = 62100
    Display:Update({}, now - 1)
    local feed = {
        row("OvP1", now + 19.9), row("OvP2", now + 19.9), row("OvP3", now + 19.9),
        row("OvA", now + 20.0), row("OvB", now + 20.35),
    }
    Display:Update(feed, now)
    local a, b = slotOf("OvA"), slotOf("OvB")
    assertEquals(3, a._cl); assertEquals(3, b._cl, "the overflow shares lane 3")
    assertNotNil(a._mG, "one overlap group")
    assertTrue(a._mG == b._mG)
    assertEquals(2, #a._mG)
    -- Fade-in done and mid cross-fade: the two alphas sum to AlphaMax and
    -- neither is dark or full; the three fillers (own lanes) stay full.
    Display:Update(feed, now + 1.5)
    local aa, ba = a.frame:GetAlpha(), b.frame:GetAlpha()
    near(aa + ba, 1.0, "the group visibilities sum to 1")
    assertTrue(aa > 0.05 and aa < 0.95 and ba > 0.05 and ba < 0.95,
        "mid cross-fade: " .. aa .. " / " .. ba)
    for i = 1, 3 do
        near(slotOf("OvP" .. i).frame:GetAlpha(), S.AlphaMax, "filler " .. i)
    end
    Display:Update({}, now + 3)
end)

test("A5: a laned icon clears the icon of the lane below it; the bar frame and the title do not move",
withSide("both", function()
    Display:Init()
    local now = 62200
    Display:Update({}, now - 1)
    local top0, bottom0 = Display.anchor:GetTop(), Display.anchor:GetBottom()
    local tp, trel, trp, tx, ty = Display.title:GetPoint()
    Display:Update({
        row("ClA", now + 30), row("ClB", now + 30.1),
        row("ClC", now + 30.2), row("ClD", now + 30.3),
    }, now)
    local fa, fb, fc, fd = slotOf("ClA").frame, slotOf("ClB").frame,
        slotOf("ClC").frame, slotOf("ClD").frame
    local gap = Display.LANE_GAP
    -- Lane 1 (B) sits above lane 0 (A); lane 3 (D) above lane 1; lane 2 (C) below A.
    assertTrue(fb:GetBottom() - fa:GetTop() >= gap - 1e-3, "B clears A (timer text included)")
    assertTrue(fd:GetBottom() - fb:GetTop() >= gap - 1e-3, "D clears B")
    assertTrue(fa:GetBottom() - fc:GetTop() >= gap - 1e-3, "A clears C")
    -- The bar frame is exactly where and as big as it was: icons overflow it.
    near(Display.anchor:GetTop(), top0, "frame top")
    near(Display.anchor:GetBottom(), bottom0, "frame bottom")
    assertTrue(fd:GetTop() > Display.anchor:GetTop(), "lane 3 reaches above the frame")
    -- The title stays anchored where it was (the lanes never touch it).
    local tp2, trel2, trp2, tx2, ty2 = Display.title:GetPoint()
    assertEquals(tp, tp2); assertTrue(trel == trel2); assertEquals(trp, trp2)
    near(tx2, tx); near(ty2, ty)
    Display:Update({}, now + 1)
end))

test("A5: with 'up' (default) every laned icon clears the icon of the lane below it", function()
    Display:Init()
    local now = 62250
    Display:Reset()
    Display:Update({}, now - 1)
    Display:Update(feedN(now, 4, "Cu"), now)
    local gap = Display.LANE_GAP
    local f = {}
    for i = 1, 4 do f[i] = slotOf("Cu" .. i).frame end
    for i = 2, 4 do
        assertTrue(f[i]:GetBottom() - f[i - 1]:GetTop() >= gap - 1e-3,
            "lane " .. (i - 1) .. " clears lane " .. (i - 2))
        assertTrue(f[i]:GetBottom() >= Display.anchor:GetBottom(), "never below the bar")
    end
    Display:Update({}, now + 1)
end)

-- ============================================== caption vs lane icons ==

test("A5: the caption steps aside while any icon is laned, and stays put otherwise", function()
    Display:Init()
    local now = 62300
    Display:Update({}, now - 1)
    Display:SetLocked(false)
    local ok, err = pcall(function()
        assertTrue(Display.title:IsShown(), "unlocked, nothing laned: the caption shows")
        local p, rel, rp, x, y = Display.title:GetPoint()
        -- Lane 0 icons only (well apart): still shown.
        Display:Update({ row("CaA", now + 10), row("CaB", now + 120) }, now)
        assertTrue(Display.title:IsShown(), "lane-0 icons never reach the caption")
        -- Two icons that collide: lane 1 is where the caption sits -> hidden.
        Display:Update({ row("CaA", now + 30), row("CaB", now + 30.1) }, now)
        assertEquals(1, slotOf("CaB")._cl)
        assertFalse(Display.title:IsShown(),
            "with a lane-1 icon present the caption does not overlap it")
        -- The crowd leaves: the caption returns, exactly where it was.
        Display:Update({ row("CaA", now + 30) }, now + 0.1)
        assertTrue(Display.title:IsShown())
        local p2, rel2, rp2, x2, y2 = Display.title:GetPoint()
        assertEquals(p, p2); assertTrue(rel == rel2); assertEquals(rp, rp2)
        near(x2, x); near(y2, y)
        -- Locked: never shown, laned or not.
        Display:SetLocked(true)
        assertFalse(Display.title:IsShown())
        Display:Update({ row("CaA", now + 30), row("CaB", now + 30.1) }, now + 0.2)
        assertFalse(Display.title:IsShown())
    end)
    Display:SetLocked(true)
    Display:Update({}, now + 1)
    if not ok then error(err, 0) end
end)

-- ======================= LaneSide pattern, room-limited lanes, flip rule ==

local function moveBar(point, x, y)
    Display.cfg.point, Display.cfg.relPoint, Display.cfg.x, Display.cfg.y = point, point, x, y
    Display:ApplyPosition()
end

--- Every icon's perpendicular offset (y on a horizontal bar, x on a vertical
--- one) must be `steps[i] * laneStep`.
local function expectOffsets(prefix, steps, vertical)
    local step = laneStep(S.Height)
    for i, m in ipairs(steps) do
        local x, y = offsets(prefix .. i)
        near(vertical and x or y, m * step, prefix .. i .. " (" .. m .. " steps)")
    end
end

--- Stub UIParent's size for `body` (instance overrides, always removed):
--- the bar rect stays real, so a bar anchored at the BOTTOM / LEFT edge
--- has no room below / left and exactly the stubbed room above / right.
local function withScreen(w, h, body)
    if w then UIParent.GetWidth = function() return w end end
    if h then UIParent.GetHeight = function() return h end end
    local ok, err = pcall(body)
    UIParent.GetWidth, UIParent.GetHeight = nil, nil
    if not ok then error(err, 0) end
end

--- The stubbed screen size that leaves a 24 px bar centred 12 px from the
--- edge (anchored at the bottom/left, offset `by`) room for exactly `n` lane
--- steps on the far side, from the SAME formula the add-on uses
--- (TM.lanesFit: k <= (distance - iconSize/2) / step).
local function screenFor(n, by)
    local ih = S.Height
    local centre = (by or 0) + ih * 0.5
    return centre + ih * 0.5 + n * laneStep(ih) + 0.5
end

local PATTERNS = {
    up   = { 0, 1, 2, 3, 3 },
    both = { 0, 1, -1, 2, 2 },
    down = { 0, -1, -2, -3, -3 },
}

test("A5: LaneSide defaults to 'up' -- every non-zero lane is above", function()
    Display:Init()
    local now = 63000
    assertEquals("up", Settings:GetDefault("Cooldown", "LaneSide"))
    assertEquals("up", Settings:Get("Cooldown", "LaneSide"))
    assertEquals("up", S.LaneSide)
    Display:Reset()
    Display:Update({}, now - 1)
    Display:Update(feedN(now, 5, "Up"), now)
    assertFalse(Display._lanesFlip, "mid-screen: no flip")
    expectOffsets("Up", PATTERNS.up)
    for i = 1, 5 do
        local _, y = offsets("Up" .. i)
        assertTrue(y >= -1e-3, "Up" .. i .. " is never below the bar")
    end
    Display:Update({}, now + 1)
end)

for _, side in ipairs({ "up", "both", "down" }) do
    test("A5: LaneSide '" .. side .. "' offsets, horizontal and vertical", withSide(side, function()
        local now = 63100
        Display:Reset()
        Display:Update({}, now - 1)
        Display:Update(feedN(now, 5, "Pt"), now)
        expectOffsets("Pt", PATTERNS[side])
        Settings:Set("Cooldown", "Vertical", true)
        local ok, err = pcall(function()
            Display:Update(feedN(now, 5, "Pt"), now)
            expectOffsets("Pt", PATTERNS[side], true)
            for i = 1, 5 do
                local _, y = offsets("Pt" .. i)
                assertTrue(math.abs(y - TM.pos(30, S.Width, S.Height, S.Max, S.Loga)) < 2,
                    "the axis rides y")
            end
        end)
        Settings:Reset("Cooldown", "Vertical")
        Display:Update({}, now + 1)
        if not ok then error(err, 0) end
    end))
end

test("A5: an invalid LaneSide behaves as 'up'", function()
    Display:Init()
    local now = 63200
    Display:Reset()
    local ok, err = pcall(function()
        for _, bad in ipairs({ "sideways", "", "UP", 5, true }) do
            Display:SetLaneSide(bad)
            assertEquals("up", S.LaneSide, tostring(bad) .. " -> up")
            Display:Update({}, now - 1)
            Display:Update(feedN(now, 5, "Bd"), now)
            expectOffsets("Bd", PATTERNS.up)
        end
        Display:SetLaneSide(nil)
        assertEquals("up", S.LaneSide)
        -- Through the store too.
        Settings:Set("Cooldown", "LaneSide", "sideways")
        assertEquals("up", S.LaneSide)
    end)
    Settings:Reset("Cooldown", "LaneSide")
    Display:SetLaneSide("up")
    Display:Update({}, now + 1)
    if not ok then error(err, 0) end
end)

test("A5: lanes never go beyond the room (0/1/2/3 steps), 'up'", function()
    Display:Init()
    local now = 63300
    local step = laneStep(S.Height)
    local ok, err = pcall(function()
        for n = 0, 3 do
            withScreen(nil, screenFor(n), function()
                moveBar("BOTTOM", 0, 0)
                assertEquals(n, TM.lanesFit(screenFor(n) - S.Height * 0.5, S.Height, step),
                    "the formula says room for " .. n)
                assertEquals(n, Display._roomPos, "cached room above")
                assertEquals(0, Display._roomNeg, "cached room below")
                assertFalse(Display._lanesFlip, "the other side fits nothing more")
                Display:Update({}, now - 1)
                Display:Update(feedN(now, 6, "Rm"), now)
                for i = 1, 6 do
                    local lane = math.min(i - 1, n)
                    local _, y = offsets("Rm" .. i)
                    near(y, lane * step, "n=" .. n .. " icon " .. i)
                    assertTrue(y <= n * step + 1e-3 and y >= -1e-3,
                        "no icon beyond the room (n=" .. n .. ")")
                    assertEquals(lane, slotOf("Rm" .. i)._cl)
                end
                Display:Update({}, now + 1)
            end)
        end
    end)
    Display:Reset()
    if not ok then error(err, 0) end
end)

test("A5: room clamps 'both' and 'down' too (unavailable lanes are skipped, overflow takes the highest available)",
function()
    Display:Init()
    local now = 63400
    local cases = {
        { "both", 0, { 0, 0, 0, 0, 0 } },
        { "both", 1, { 0, 1, 1, 1, 1 } },
        { "both", 2, { 0, 1, 2, 2, 2 } },      -- lane 2 (below) has no room: lane 3 (+2) is used
        { "both", 3, { 0, 1, 2, 2, 2 } },
        { "down", 0, { 0, 0, 0, 0, 0 } },
        { "down", 2, { 0, 1, 2, 2, 2 } },      -- nothing below: flipped up, clamped to 2
        { "down", 3, { 0, 1, 2, 3, 3 } },
    }
    local ok, err = pcall(function()
        for _, c in ipairs(cases) do
            local side, n, want = c[1], c[2], c[3]
            Settings:Set("Cooldown", "LaneSide", side)
            withScreen(nil, screenFor(n), function()
                moveBar("BOTTOM", 0, 0)
                Display:Update({}, now - 1)
                Display:Update(feedN(now, 5, "Cl"), now)
                expectOffsets("Cl", want)
                Display:Update({}, now + 1)
            end)
        end
    end)
    Settings:Reset("Cooldown", "LaneSide")
    Display:Reset()
    if not ok then error(err, 0) end
end)

test("A5: with no room on either side every icon overflows to lane 0, for all patterns", function()
    Display:Init()
    local now = 63500
    local ok, err = pcall(function()
        for _, side in ipairs({ "up", "both", "down" }) do
            Settings:Set("Cooldown", "LaneSide", side)
            withScreen(nil, screenFor(0), function()
                moveBar("BOTTOM", 0, 0)
                assertEquals(0, Display._roomPos); assertEquals(0, Display._roomNeg)
                assertFalse(Display._lanesFlip)
                Display:Update({}, now - 1)
                Display:Update(feedN(now, 6, "Zr"), now)
                for i = 1, 6 do
                    local _, y = offsets("Zr" .. i)
                    near(y, 0, side .. " icon " .. i)
                    assertEquals(0, slotOf("Zr" .. i)._cl)
                end
                Display:Update({}, now + 1)
            end)
        end
    end)
    Settings:Reset("Cooldown", "LaneSide")
    Display:Reset()
    if not ok then error(err, 0) end
end)

test("A5: flip rule -- the preferred side flips only when the other side fits STRICTLY more (min(3, steps))",
function()
    Display:Init()
    local now = 63600
    local ok, err = pcall(function()
        -- Room above / below as (pos, neg), bar anchored `by` px above the bottom.
        local function run(side, by, posSteps, want, flip)
            Settings:Set("Cooldown", "LaneSide", side)
            withScreen(nil, screenFor(posSteps, by), function()
                moveBar("BOTTOM", 0, by)
                assertEquals(flip, Display._lanesFlip,
                    side .. " pos=" .. Display._roomPos .. " neg=" .. Display._roomNeg)
                Display:Update({}, now - 1)
                Display:Update(feedN(now, 5, "Fl"), now)
                expectOffsets("Fl", want)
                Display:Update({}, now + 1)
            end)
        end
        local step = laneStep(S.Height)
        -- by = 26.5 -> room for 1 step below; screenFor(1/2) -> 1/2 above.
        run("up",   step + 0.5, 1, { 0, 1, 1, 1, 1 },       false)   -- 1 vs 1: equal
        run("down", step + 0.5, 1, { 0, -1, -1, -1, -1 },   false)   -- 1 vs 1: equal
        run("up",   step + 0.5, 2, { 0, 1, 2, 2, 2 },       false)   -- more above: stay
        run("down", step + 0.5, 2, { 0, 1, 2, 2, 2 },       true)    -- 2 above vs 1 below: flip
        run("up",   step + 0.5, 0, { 0, -1, -1, -1, -1 },   true)    -- 0 above vs 1 below: flip
        -- Both sides beyond 3: capped compare, equal -> no flip.
        run("down", 5 * step + 0.5, 3, { 0, -1, -2, -3, -3 }, false)
        run("up",   5 * step + 0.5, 3, { 0, 1, 2, 3, 3 },     false)
    end)
    Settings:Reset("Cooldown", "LaneSide")
    Display:Reset()
    if not ok then error(err, 0) end
end)

test("A5: on the real screen -- mid: unchanged; against the top or bottom edge the sides flip", function()
    Display:Init()
    local now = 63700
    local ok, err = pcall(function()
        local function run(side, point, y, want, flip)
            Settings:Set("Cooldown", "LaneSide", side)
            moveBar(point, 0, y)
            assertEquals(flip, Display._lanesFlip, side .. " at " .. point .. " " .. y)
            Display:Update({}, now - 1)
            Display:Update(feedN(now, 5, "Ed"), now)
            expectOffsets("Ed", want)
            Display:Update({}, now + 1)
        end
        Display:Reset()
        run("up",   "CENTER", -150, PATTERNS.up,   false)
        run("both", "CENTER", -150, PATTERNS.both, false)
        run("down", "CENTER", -150, PATTERNS.down, false)
        run("up",   "TOP", -5, PATTERNS.down, true)             -- nothing above: lanes go below
        assertEquals(0, Display._roomPos)
        run("both", "TOP", -5, { 0, -1, -2, -2, -2 }, true)     -- lane 2 would be above: skipped
        run("down", "TOP", -5, PATTERNS.down, false)
        run("down", "BOTTOM", 5, PATTERNS.up, true)             -- nothing below: lanes go above
        run("up",   "BOTTOM", 5, PATTERNS.up, false)
        -- A drag ends through SavePosition: it re-evaluates too.
        Settings:Set("Cooldown", "LaneSide", "up")
        moveBar("CENTER", 0, -150)
        assertFalse(Display._lanesFlip)
        Display.anchor:ClearAllPoints()
        Display.anchor:SetPoint("TOP", UIParent, "TOP", 0, -3)
        Display:SavePosition(Display.anchor)
        assertTrue(Display._lanesFlip, "SavePosition (drag stop) re-evaluates")
    end)
    Settings:Reset("Cooldown", "LaneSide")
    Display:Reset()
    if not ok then error(err, 0) end
end)

test("A5: a vertical bar -- room above/right is the right side; flip and clamp on x", function()
    Display:Init()
    local now = 63800
    Settings:Set("Cooldown", "Vertical", true)
    local ok, err = pcall(function()
        Display:Reset()
        assertFalse(Display._lanesFlip, "mid-screen")
        -- Against the RIGHT edge: nothing to the right -> lanes go left.
        Settings:Set("Cooldown", "LaneSide", "up")
        moveBar("RIGHT", -5, 0)
        assertEquals(0, Display._roomPos)
        assertTrue(Display._lanesFlip)
        Display:Update({}, now - 1)
        Display:Update(feedN(now, 5, "Vr"), now)
        expectOffsets("Vr", PATTERNS.down, true)
        Display:Update({}, now + 1)
        -- 'both' at the right edge: lane 2 (right) is skipped, lane 3 is 2 to the left.
        Settings:Set("Cooldown", "LaneSide", "both")
        Display:Update(feedN(now, 5, "Vr"), now)
        expectOffsets("Vr", { 0, -1, -2, -2, -2 }, true)
        Display:Update({}, now + 1)
        -- Against the LEFT edge: 'up' (right) is fine.
        Settings:Set("Cooldown", "LaneSide", "up")
        moveBar("LEFT", 5, 0)
        assertFalse(Display._lanesFlip)
        Display:Update(feedN(now, 5, "Vr"), now)
        expectOffsets("Vr", PATTERNS.up, true)
        Display:Update({}, now + 1)
        -- Room clamp on x: n steps to the right, nothing to the left.
        local step = laneStep(S.Height)
        for n = 0, 3 do
            withScreen(screenFor(n), nil, function()
                moveBar("LEFT", 0, 0)
                assertEquals(n, Display._roomPos)
                assertEquals(0, Display._roomNeg)
                Display:Update(feedN(now, 6, "Vc"), now)
                for i = 1, 6 do
                    local x = offsets("Vc" .. i)
                    near(x, math.min(i - 1, n) * step, "n=" .. n .. " icon " .. i)
                end
                Display:Update({}, now + 1)
            end)
        end
    end)
    Settings:Reset("Cooldown", "Vertical")
    Settings:Reset("Cooldown", "LaneSide")
    Display:Reset()
    if not ok then error(err, 0) end
end)

test("A5: an icon-size change re-evaluates the room (a bigger step fits fewer lanes)", function()
    Display:Init()
    local now = 63900
    Display:Update({}, now - 1)
    local ok, err = pcall(function()
        moveBar("TOP", 0, -30)                  -- bar centre 42 px below the top edge
        local ih, step = S.Height, laneStep(S.Height)
        assertEquals(TM.lanesFit(42, ih, step), Display._roomPos)
        assertEquals(1, Display._roomPos)
        Settings:Set("Cooldown", "IconSizeOn", true)
        Settings:Set("Cooldown", "IconSize", 60)
        assertEquals(TM.lanesFit(42, 60, laneStep(60)), Display._roomPos)
        assertEquals(0, Display._roomPos, "a 62 px step no longer fits above")
    end)
    Settings:Reset("Cooldown", "IconSize")
    Settings:Reset("Cooldown", "IconSizeOn")
    Display:Reset()
    Display:Update({}, now + 1)
    if not ok then error(err, 0) end
end)

test("A5: room-limited lanes allocate nothing per frame (GC stopped, flipped 'both' near the top edge)",
function()
    Display:Init()
    if type(collectgarbage) ~= "function" then
        print("[ux] collectgarbage absent: the allocation test is skipped")
        return
    end
    local now = 64000
    local ok, err = pcall(function()
        Settings:Set("Cooldown", "LaneSide", "both")
        moveBar("TOP", 0, -5)
        assertTrue(Display._lanesFlip)
        Display:Update({}, now - 1)
        local feed = {}
        for i = 1, 8 do feed[i] = row("GcRm" .. i, now + 30 + i * 0.05) end
        feed[9] = row("GcRm9", now + 120)
        feed[10] = row("GcRm10", now + 250)
        Display:Update(feed, now)
        for i = 1, 50 do Display:Motion(now + i / 165) end
        collectgarbage("collect")
        collectgarbage("stop")
        local before = collectgarbage("count")
        local frames = 2000
        for i = 1, frames do Display:Motion(now + 0.3 + i / 1650) end
        local after = collectgarbage("count")
        collectgarbage("restart")
        print(string.format("[ux] room-limited lanes: %d frames x 10 icons: %.3f bytes/frame",
            frames, (after - before) * 1024 / frames))
        assertEquals(0, after - before, "no table, closure or string per motion frame")
    end)
    collectgarbage("restart")
    Settings:Reset("Cooldown", "LaneSide")
    Display:Reset()
    Display:Update({}, now + 5)
    if not ok then error(err, 0) end
end)
