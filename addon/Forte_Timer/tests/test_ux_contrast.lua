-- addon/Forte_Timer/tests/test_ux_contrast.lua
-- UX review B1: the Spell Timer's time and name texts are WHITE with the
-- OUTLINE flag on every bar colour the add-on draws, the group header is
-- near-white (>= 0.9) with outline, a saved Normal colour still wins, and a
-- steady pass never re-applies a font or a text colour.
--
-- The sim's FontString answers GetFont/GetTextColor from the template, not
-- from the last call, so the test records the real calls: it wraps the one
-- shared FontString method table (the pattern of test_font_law.lua) and
-- remembers, per string, the last SetFont flags and SetTextColor values, and
-- counts every call. The pools are swapped for empty ones for the body so
-- every string under test is created while the wrapper is installed.

local FX = ForteXorcist
local M = FX.Timer.Module
local Rows = FX.Timer.Rows
local Laws = FX.Timer.Laws
local Casts = FX.Timer.Casts
local D = FX.Timer.Display

local function ensureEnabled()
    if not M.options then M:OnEnable() end
    assertNotNil(D.anchor, "the display is built")
    local o = M.options
    o.enable, o.hide = true, false
    if not D.anchor:IsShown() then D.anchor:Show() end
    return o
end

local function withFixedClock(base, body)
    local saved = _G.GetTime
    _G.GetTime = function() return base end
    Casts.now = function() return base end
    local ok, err = pcall(body)
    _G.GetTime = saved
    Casts.now = nil
    assertEquals(ok and "ok" or tostring(err), "ok")
end

--- Runs `body(st)` with SetFont / SetTextColor recorded and counted, and the
--- display pools swapped for empty ones (restored afterwards).
local function withRecording(body)
    local fs0 = UIParent:CreateFontString(nil, "OVERLAY")
    local idx = getmetatable(fs0).__index
    local real = { SetFont = idx.SetFont, SetTextColor = idx.SetTextColor }
    local st = { fonts = 0, colours = 0 }
    idx.SetFont = function(self, path, size, flags)
        st.fonts = st.fonts + 1
        self._fxFlags, self._fxPath = flags, path
        return real.SetFont(self, path, size, flags)
    end
    idx.SetTextColor = function(self, r, g, b, a)
        st.colours = st.colours + 1
        self._fxR, self._fxG, self._fxB, self._fxA = r, g, b, a
        return real.SetTextColor(self, r, g, b, a)
    end
    local oldRows, oldGroups = D.rows, D.groups
    for i = 1, #oldRows do oldRows[i].bar:Hide() end
    for i = 1, #oldGroups do
        oldGroups[i].frame:Hide()
        oldGroups[i].label:Hide()
    end
    D.rows, D.groups = {}, {}
    local ok, err = pcall(body, st)
    for i = 1, #D.rows do D.rows[i].bar:Hide() end
    for i = 1, #D.groups do
        D.groups[i].frame:Hide()
        D.groups[i].label:Hide()
    end
    D.rows, D.groups = oldRows, oldGroups
    idx.SetFont, idx.SetTextColor = real.SetFont, real.SetTextColor
    if not ok then error(err, 0) end
end

local function kinds()
    local list = {}
    for kind in pairs(Laws.COLOR_KEY) do list[#list + 1] = kind end
    table.sort(list)
    return list
end

local function slotOf(row)
    for s = 1, #D.rows do
        if D.rows[s]._row == row then return D.rows[s] end
    end
end

local function hasOutline(fs)
    return type(fs._fxFlags) == "string" and fs._fxFlags:find("OUTLINE") ~= nil
end

local function cleanUp()
    Rows:Clear()
    Casts.now = nil
    M:Draw()
end

test("B1: time and name are white with OUTLINE on every kind colour; header >= 0.9 with OUTLINE",
function()
    local o = ensureEnabled()
    local saved = M.skin.NormalColor
    M:SetColour_Normal({ 1, 1, 1 })
    local base = GetTime()
    withFixedClock(base, function()
        withRecording(function()
            Rows:Clear()
            local list = kinds()
            assertTrue(#list >= 10, "the kind list is read from Laws.COLOR_KEY")
            local made = {}
            for i, kind in ipairs(list) do
                made[kind] = Rows:InsertFromCast("Contrast" .. i, "Dummy-" .. i,
                    30, base + 30, base, 1, kind)
                assertNotNil(made[kind], kind)
            end
            local maxOn = o.maxOn
            o.maxOn = false
            M:Draw()
            for _, kind in ipairs(list) do
                local r = slotOf(made[kind])
                assertNotNil(r, kind .. " drew")
                for _, fs in ipairs({ r.timeFS, r.nameFS }) do
                    assertEquals(1, fs._fxR, kind .. " red")
                    assertEquals(1, fs._fxG, kind .. " green")
                    assertEquals(1, fs._fxB, kind .. " blue")
                    assertEquals(1, fs._fxA, kind .. " alpha")
                    assertTrue(hasOutline(fs), kind .. " outline, got "
                        .. tostring(fs._fxFlags))
                    assertEquals(FX.CLASSIC_FONT, fs._fxPath,
                        kind .. " keeps the shipped font file")
                end
            end
            o.maxOn = maxOn
            assertTrue(#D.groups > 0, "headers were created")
            for i = 1, #D.groups do
                local label = D.groups[i].label
                assertTrue(label._fxR >= 0.9 and label._fxG >= 0.9
                    and label._fxB >= 0.9, "header is near-white")
                assertTrue(hasOutline(label), "header has the outline")
            end
        end)
    end)
    M.skin.NormalColor = saved
    cleanUp()
end)

test("B1: a saved Normal colour still wins over the white default", function()
    ensureEnabled()
    local saved = M.skin.NormalColor
    local base = GetTime()
    withFixedClock(base, function()
        withRecording(function()
            Rows:Clear()
            M:SetColour_Normal({ 1, 0, 0 })
            local row = Rows:InsertFromCast("Contrast", "Dummy-1", 30,
                base + 30, base, 1, "TargetDebuff")
            M:Draw()
            local r = slotOf(row)
            assertNotNil(r)
            assertEquals(1, r.timeFS._fxR)
            assertEquals(0, r.timeFS._fxG)
            assertEquals(0, r.timeFS._fxB)
        end)
    end)
    M.skin.NormalColor = saved
    cleanUp()
end)

test("B1: a steady pass applies no font and no text colour", function()
    ensureEnabled()
    local saved = M.skin.NormalColor
    M:SetColour_Normal({ 1, 1, 1 })
    local base = GetTime()
    withFixedClock(base, function()
        withRecording(function(st)
            Rows:Clear()
            Rows:InsertFromCast("Contrast", "Dummy-1", 30, base + 30, base, 1,
                "SelfDebuff")
            Rows:InsertFromCast("Contrast2", "Dummy-2", 30, base + 30, base, 1,
                "Buff")
            M:Draw()
            local fonts, colours = st.fonts, st.colours
            assertTrue(colours > 0, "the first pass set the colours")
            for _ = 1, 20 do M:Draw() end
            assertEquals(fonts, st.fonts, "SetFont ran on an unchanged row")
            assertEquals(colours, st.colours,
                "SetTextColor ran on an unchanged row")
        end)
    end)
    M.skin.NormalColor = saved
    cleanUp()
end)

-- ------------------------------------------- the header outside the fade --

--- The alpha a string is actually drawn with below the anchor: its own alpha
--- times every ancestor's, the anchor (the user's overall Alpha) excluded.
local function effectiveBelowAnchor(fs)
    local a = fs:GetAlpha()
    local p = fs:GetParent()
    while p and p ~= D.anchor do
        a = a * p:GetAlpha()
        p = p:GetParent()
    end
    return a
end

test("B1: the header stays readable while its group box is faded to NormalAlpha",
function()
    local o = ensureEnabled()
    local base = GetTime()
    withFixedClock(base, function()
        Rows:Clear()
        Rows:InsertFromCast("Serpent Sting", "Dummy-1", 30, base + 30, base, 1,
            "TargetDebuff")
        M:Draw()
        local g = D.groups[1]
        assertNotNil(g, "a group was drawn")
        assertTrue(g.label:IsShown(), "the header shows")
        local want = o.normalAlpha or M.skin.NormalAlpha
        assertTrue(math.abs(g.frame:GetAlpha() - want) < 0.001,
            "precondition: the box is faded to NormalAlpha, got "
            .. g.frame:GetAlpha())
        assertTrue(g.frame:GetAlpha() < 0.9, "the box really is faded")
        assertTrue(effectiveBelowAnchor(g.label) >= 0.9,
            "header effective alpha " .. effectiveBelowAnchor(g.label))
        -- Steady passes do not touch it again.
        local calls = 0
        local realSet = g.head.SetAlpha
        g.head.SetAlpha = function(self, ...)
            calls = calls + 1
            return realSet(self, ...)
        end
        for _ = 1, 10 do M:Draw() end
        g.head.SetAlpha = nil
        assertEquals(0, calls, "the header alpha is dirty-checked")
    end)
    cleanUp()
end)

test("B1: the header goes with its group (no orphan header)", function()
    ensureEnabled()
    local base = GetTime()
    withFixedClock(base, function()
        Rows:Clear()
        Rows:InsertFromCast("Serpent Sting", "Dummy-1", 30, base + 30, base, 1,
            "TargetDebuff")
        M:Draw()
        local g = D.groups[1]
        assertTrue(g.label:IsShown() and g.head:IsShown())
        Rows:Clear()
        M:Draw()
        assertFalse(g.frame:IsShown(), "the box is hidden")
        assertFalse(g.head:IsShown(), "the header frame is hidden")
        assertFalse(g.label:IsShown(), "the header text is hidden")
        D:RenderIdle()
        assertFalse(g.head:IsShown())
    end)
    cleanUp()
end)
