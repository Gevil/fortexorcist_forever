-- addon/Forte_Timer/tests/test_time_column.lua
-- Regression for the B1 follow-up (real client build 1.1.x): once the time text
-- carried OUTLINE, the time column (sized from the hidden measuring string)
-- was exactly the plain text width, the real client laid the outlined string
-- out wider, the text wrapped at the colon and the 14 px bar showed "3:...".
-- The fix: the measuring string carries the same flags, the column gets
-- D.TIME_PAD extra pixels (once, on the max), and the time text never wraps.
--
-- The simulator lays text out differently from the client, so this test models
-- the worst plausible client without assuming which half is true. It wraps the
-- one shared FontString method table (the pattern of test_font_law.lua) and
-- takes the LAYOUT width of a string = its plain width + 2 px (1 px each side)
-- when its font flags contain OUTLINE, in two variants:
--   (a) the measure (GetWidth on the measuring string) IGNORES the outline:
--       the worst case, the column must still fit through TIME_PAD alone;
--   (b) the measure INCLUDES the outline (+2).
-- The plain width of any text is taken from a probe string that never carries
-- a flag, through the real methods.
--
-- Every time text the add-on can print goes through the REAL Display Update
-- (Module:Draw): the column width the update applied to the time string
-- (SetWidth, recorded) must be >= the layout width of its text with a margin
-- of at least 2 px, for single rows and for a group of mixed lengths.

local FX = ForteXorcist
local M = FX.Timer.Module
local Rows = FX.Timer.Rows
local Laws = FX.Timer.Laws
local Casts = FX.Timer.Casts
local D = FX.Timer.Display

local OUTLINE_PX = 2        -- 1 px each side, the modelled client cost
local MARGIN = 2            -- the slack the column must keep over the layout
local BASE = 100000         -- an integer clock: m:ss maths stays exact

local function ensureEnabled()
    if not M.options then M:OnEnable() end
    assertNotNil(D.anchor, "the display is built")
    local o = M.options
    o.enable, o.hide = true, false
    if not D.anchor:IsShown() then D.anchor:Show() end
    return o
end

local function withFixedClock(body)
    local saved = _G.GetTime
    _G.GetTime = function() return BASE end
    Casts.now = function() return BASE end
    local ok, err = pcall(body)
    _G.GetTime = saved
    Casts.now = nil
    assertEquals(ok and "ok" or tostring(err), "ok")
end

local function hasOutline(fs)
    return type(fs._fxFlags) == "string" and fs._fxFlags:find("OUTLINE") ~= nil
end

--- Runs `body(layout)` with the layout model installed and the display pools
--- swapped for empty ones, so every string under test is created under the
--- wrappers. `measureIncludesOutline` picks variant (a) / (b).
--- `layout(text)` = the width the modelled client lays `text` out at when the
--- string carries OUTLINE.
local function withLayoutModel(measureIncludesOutline, body)
    local fs0 = UIParent:CreateFontString(nil, "OVERLAY")
    local idx = getmetatable(fs0).__index
    assertNotNil(idx.SetWordWrap, "the sim exposes FontString:SetWordWrap")
    local real = {}
    for _, name in ipairs({ "SetFont", "SetWidth", "GetWidth", "GetStringWidth",
        "SetWordWrap" }) do
        real[name] = idx[name]
    end
    -- The probe: plain, never wrapped, real methods only.
    local probe = UIParent:CreateFontString(nil, "OVERLAY")
    real.SetFont(probe, D.skin.Font[1], D.skin.Font[2], "")
    probe:Hide()
    local function plain(text)
        probe:SetText(text)
        return real.GetWidth(probe)
    end
    local function layout(text) return plain(text) + OUTLINE_PX end

    idx.SetFont = function(self, path, size, flags)
        self._fxFlags = flags
        return real.SetFont(self, path, size, flags)
    end
    idx.SetWidth = function(self, w)
        self._fxW = w
        return real.SetWidth(self, w)
    end
    idx.SetWordWrap = function(self, v)
        self._fxWrap = v
        return real.SetWordWrap(self, v)
    end
    local function measured(name)
        return function(self, ...)
            local w = real[name](self, ...)
            if measureIncludesOutline and hasOutline(self) and not self._fxW then
                w = w + OUTLINE_PX
            end
            return w
        end
    end
    idx.GetWidth = measured("GetWidth")
    if real.GetStringWidth then idx.GetStringWidth = measured("GetStringWidth") end

    local oldRows, oldGroups = D.rows, D.groups
    for i = 1, #oldRows do oldRows[i].bar:Hide() end
    for i = 1, #oldGroups do
        oldGroups[i].frame:Hide()
        if oldGroups[i].head then oldGroups[i].head:Hide() end
        oldGroups[i].label:Hide()
    end
    D.rows, D.groups = {}, {}
    local ok, err = pcall(body, layout, plain)
    for i = 1, #D.rows do D.rows[i].bar:Hide() end
    for i = 1, #D.groups do
        D.groups[i].frame:Hide()
        if D.groups[i].head then D.groups[i].head:Hide() end
        D.groups[i].label:Hide()
    end
    D.rows, D.groups = oldRows, oldGroups
    for name, fn in pairs(real) do idx[name] = fn end
    if not ok then error(err, 0) end
end

local function slotOf(row)
    for s = 1, #D.rows do
        if D.rows[s]._row == row then return D.rows[s] end
    end
end

--- One live row on `target` with `secs` left (a huge window, so the colour and
--- fill laws never get in the way).
local function addRow(name, target, secs)
    local row = Rows:InsertFromCast(name, target, 1e6, BASE + 1e6, BASE, 1, "Magic")
    assertNotNil(row, name)
    row.drawExpireAt = BASE + secs
    return row
end

local function checkColumn(label, r, layout)
    local text = r.timeFS:GetText()
    assertNotNil(text, label .. " has a text")
    local need = layout(text) + MARGIN
    assertNotNil(r.timeFS._fxW, label .. " the column was sized")
    assertTrue(r.timeFS._fxW >= need, string.format(
        "%s: text %q column %.2f < layout %.2f + margin %d", label, text,
        r.timeFS._fxW, need - MARGIN, MARGIN))
    assertEquals(false, r.timeFS._fxWrap, label .. " word wrap is off")
    assertEquals(false, r.nameFS._fxWrap, label .. " the name text never wraps")
    assertTrue(hasOutline(r.timeFS), label .. " time text keeps OUTLINE")
    assertTrue(hasOutline(r.dummy), label .. " the measuring string carries OUTLINE")
end

local function cleanUp()
    Rows:Clear()
    Casts.now = nil
    M:Draw()
end

local VARIANTS = {
    { "measure ignores the outline", false },
    { "measure includes the outline", true },
}

-- Every format Laws.SecToTimeD prints (m:ss from 60 s, one decimal below), the
-- largest non-alt form (hours as minutes) and the alt (h/m/s) forms.
local SECS = { 0, 0.5, 9.9, 10, 59.9, 60, 116, 176, 296, 1787, 1800, 3599,
    7200, 36000 }
local SECS_ALT = { 0, 9, 59, 61, 3599, 3600, 7200, 36000 }

test("time column: fits the outlined text for every time format (single rows)",
function()
    local o = ensureEnabled()
    for _, v in ipairs(VARIANTS) do
        withFixedClock(function()
            withLayoutModel(v[2], function(layout)
                for _, secs in ipairs(SECS) do
                    Rows:Clear()
                    local row = addRow("Col", "Dummy-1", secs)
                    M:Draw()
                    local r = slotOf(row)
                    assertNotNil(r, "drew " .. secs)
                    checkColumn(v[1] .. " @" .. secs, r, layout)
                end
            end)
        end)
    end
    cleanUp()
end)

test("time column: the alternate h/m/s format fits too", function()
    local o = ensureEnabled()
    local saved = o.altTimeFormat
    o.altTimeFormat = true
    for _, v in ipairs(VARIANTS) do
        withFixedClock(function()
            withLayoutModel(v[2], function(layout)
                for _, secs in ipairs(SECS_ALT) do
                    Rows:Clear()
                    local row = addRow("Col", "Dummy-1", secs)
                    M:Draw()
                    local r = slotOf(row)
                    assertNotNil(r, "drew " .. secs)
                    checkColumn(v[1] .. " alt @" .. secs, r, layout)
                end
            end)
        end)
    end
    o.altTimeFormat = saved
    cleanUp()
end)

test("time column: the fail word and a group of mixed lengths fit", function()
    local o = ensureEnabled()
    for _, v in ipairs(VARIANTS) do
        withFixedClock(function()
            withLayoutModel(v[2], function(layout)
                -- "gone"
                Rows:Clear()
                local row = addRow("Col", "Dummy-1", 6)
                M:Draw()
                row.state = Laws.FAILED
                row.removeAt = BASE + 900
                M:Draw()
                local r = slotOf(row)
                assertEquals("gone", r.timeFS:GetText())
                checkColumn(v[1] .. " gone", r, layout)

                -- four rows of one target, mixed lengths: ONE column for the
                -- group, wide enough for the longest of them, and every
                -- string's own layout fits inside it
                Rows:Clear()
                local rows = {
                    addRow("ColA", "Dummy-1", 9.9),
                    addRow("ColB", "Dummy-1", 59.9),
                    addRow("ColC", "Dummy-1", 116),
                    addRow("ColD", "Dummy-1", 1787),
                }
                M:Draw()
                local w
                for i, rw in ipairs(rows) do
                    local s = slotOf(rw)
                    assertNotNil(s, "group row " .. i)
                    checkColumn(v[1] .. " group row " .. i, s, layout)
                    w = w or s.timeFS._fxW
                    assertEquals(w, s.timeFS._fxW, "one shared column")
                    -- the name column keeps its formula off the new column
                    assertEquals(math.max(1, o.barWidth - 2 * w - 4),
                        s.nameFS._fxW, "name column derives from the column")
                end
            end)
        end)
    end
    cleanUp()
end)

test("time column: smartSpace off still means width 0", function()
    local o = ensureEnabled()
    local saved = o.smartSpace
    o.smartSpace = false
    withFixedClock(function()
        withLayoutModel(false, function()
            Rows:Clear()
            local row = addRow("Col", "Dummy-1", 1787)
            M:Draw()
            local r = slotOf(row)
            assertNotNil(r)
            assertEquals(0, r.timeFS._fxW, "no pad on an auto-width column")
        end)
    end)
    o.smartSpace = saved
    cleanUp()
end)
