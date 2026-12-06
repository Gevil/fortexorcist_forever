-- addon/Forte_Options/tests/test_ux_layout.lua
-- The 2026-12-06 UX review items that change the window's layout and
-- widgets (docs/research/ui-ux-review-2026-12-06.md): A1 wrapped tips, A4
-- frame-level picker, B3 tile strip, B4 folded tips, B5 checkbox first,
-- B8 swatch only, B14 account-wide tab + Delete section, and the copy
-- rules for the Advanced and Profiles pages.

local FX = ForteXorcist
local O = FX.Options
local W = O.Widgets
local WC = W.C
local S = FX.Settings
local P = FX.Profiles

S:Register("UxTest", {
    flag = false,
    col = { 0.5, 0.5, 0.5, 1 },
})

local TEST_PAGE = "UxLayoutTest"

--- Register a throw-away page whose build is `build(b)`, open it, return
--- the built page.
local function openTestPage(build)
    O.pages[TEST_PAGE] = nil
    if O.pagesBuilt then O.pagesBuilt[TEST_PAGE] = nil end
    O:RegisterPage({
        id = TEST_PAGE, module = "UxTest", title = "Ux test",
        colour = O.C.SLATE, build = build,
    })
    O:Open(TEST_PAGE)
    return O.pagesBuilt[TEST_PAGE]
end

local function dropTestPage()
    O:InvalidatePage(TEST_PAGE)
    O.pages[TEST_PAGE] = nil
    if O.pagesBuilt then O.pagesBuilt[TEST_PAGE] = nil end
end

local function offsetY(frame)
    local _, _, _, _, y = frame:GetPoint()
    return y
end

local function offsetX(frame)
    local _, _, _, x = frame:GetPoint()
    return x
end

-- ============================================================ A1 tips ====

test("A1: a 400-character tip pushes the next row below its bottom edge",
function()
    local long = string.rep("word ", 80)       -- 400 characters
    local page = openTestPage(function(b)
        b.Section("Body", function(s)
            s.TEXT(long)
            s.CHK({ module = "UxTest", key = "flag", label = "Below" })
        end)
    end)
    local sec = page.sections[1]
    local tip = sec.lines[1]
    local row = sec.widgets[1].row
    local tipTop = -offsetY(tip)
    local rowTop = -offsetY(row)
    assertTrue(tip:GetHeight() >= 3 * WC.TIPS_LINE_H,
        "a 400-character tip wraps to several lines: " .. tip:GetHeight())
    assertTrue(rowTop >= tipTop + tip:GetHeight() - 1e-6,
        "the row starts at or below the tip's bottom edge (" .. rowTop
        .. " vs " .. (tipTop + tip:GetHeight()) .. ")")
    assertTrue(sec.contentH >= rowTop + WC.ROW_H - 1e-6,
        "the section height includes the tip")
    dropTestPage()
    O:Close()
end)

test("A1: a one-line tip keeps the old row spacing", function()
    local page = openTestPage(function(b)
        b.Section("Body", function(s)
            s.TEXT("Short.")
            s.CHK({ module = "UxTest", key = "flag", label = "Below" })
        end)
    end)
    local sec = page.sections[1]
    local tip = sec.lines[1]
    assertEquals(WC.ROW_H, tip:GetHeight())
    assertEquals(WC.ROW_H + WC.ROW_GAP,
        -offsetY(sec.widgets[1].row) - (-offsetY(tip)))
    dropTestPage()
    O:Close()
end)

test("A1: the estimate answers when the client measures nothing", function()
    local fake = { GetStringHeight = function() return 0 end }
    local h = W.tipsHeight(fake, string.rep("x", 400), 300)
    -- 300 / 5.5 = 54 chars a line -> 8 lines.
    assertEquals(8 * WC.TIPS_LINE_H + WC.TIPS_GAP, h)
    local nilFake = {}
    assertEquals(WC.ROW_H, W.tipsHeight(nilFake, "Short", 300))
end)

-- ======================================================== B4 tips fold ====

local function sectionNamed(page, title)
    for _, sec in ipairs(page.sections) do
        if sec.title == title then return sec end
    end
end

test("B4: 'Some Tips' starts folded; the first real section is the open one",
function()
    S:Set("Advanced", "LoadExpandSubcats", false)
    S:Set("Advanced", "ExpandSubcats", false)
    local page = openTestPage(function(b)
        b.Tips({ "One tip." })
        b.Section("First", function(s)
            s.CHK({ module = "UxTest", key = "flag", label = "A" })
        end)
        b.Section("Second", function(s)
            s.CHK({ module = "UxTest", key = "flag", label = "B" })
        end)
    end)
    assertEquals(true, sectionNamed(page, "Some Tips").bar.collapsed,
        "the tips start folded")
    assertEquals(false, sectionNamed(page, "First").bar.collapsed,
        "the first real section is the one that starts open")
    assertEquals(true, sectionNamed(page, "Second").bar.collapsed)
    -- Still clickable: one click opens the tips.
    local tips = sectionNamed(page, "Some Tips")
    tips.bar.bar:GetScript("OnClick")(tips.bar.bar, "LeftButton")
    assertEquals(false, tips.bar.collapsed)
    dropTestPage()

    -- Expand all does NOT open the tips; it still opens the other sections.
    S:Set("Advanced", "ExpandSubcats", true)
    page = openTestPage(function(b)
        b.Tips({ "One tip." })
        b.Section("First", function(s)
            s.CHK({ module = "UxTest", key = "flag", label = "A" })
        end)
        b.Section("Second", function(s)
            s.CHK({ module = "UxTest", key = "flag", label = "B" })
        end)
    end)
    assertEquals(true, sectionNamed(page, "Some Tips").bar.collapsed,
        "the tips start folded even with Expand all on")
    assertEquals(false, sectionNamed(page, "First").bar.collapsed)
    assertEquals(false, sectionNamed(page, "Second").bar.collapsed,
        "other sections still follow Expand all")
    dropTestPage()

    S:Reset("Advanced", "ExpandSubcats")
    S:Reset("Advanced", "LoadExpandSubcats")
    O:Close()
end)

test("B4: the saved per-section state wins over the folded default", function()
    S:Set("Advanced", "LoadExpandSubcats", true)
    S:Set("Advanced", "ExpandSubcats", false)
    if FX.db then FX.db.optionsExpanded = {} end
    local function build(b)
        b.Tips({ "One tip." })
        b.Section("First", function(s)
            s.CHK({ module = "UxTest", key = "flag", label = "A" })
        end)
    end
    local page = openTestPage(build)
    local tips = sectionNamed(page, "Some Tips")
    assertEquals(true, tips.bar.collapsed)
    tips.bar.bar:GetScript("OnClick")(tips.bar.bar, "LeftButton")   -- open it
    dropTestPage()
    page = openTestPage(build)
    assertEquals(false, sectionNamed(page, "Some Tips").bar.collapsed,
        "the tips the player opened stay open on the next build")
    dropTestPage()
    S:Reset("Advanced", "ExpandSubcats")
    S:Reset("Advanced", "LoadExpandSubcats")
    if FX.db then FX.db.optionsExpanded = {} end
    O:Close()
end)

-- ===================================================== B5 checkbox first ====

test("B5: the checkbox is left of its label; the recycle icon stays right",
function()
    local parent = CreateFrame("Frame", nil, UIParent)
    parent:SetSize(600, 100)
    local w = W.CHK(parent, { module = "UxTest", key = "flag",
        label = "Flag", width = 300 })
    assertTrue(offsetX(w.obj) < offsetX(w.label),
        "box x " .. offsetX(w.obj) .. " is left of label x " .. offsetX(w.label))
    local point, _, relPoint, x = w.resetBtn:GetPoint()
    assertEquals("RIGHT", point)
    assertEquals("RIGHT", relPoint)
    assertEquals(0, x, "the recycle icon is still at the row's right end")
    -- The click target reaches over the label.
    if w.obj.GetHitRectInsets then
        local _, right = w.obj:GetHitRectInsets()
        assertTrue(right < 0, "the hit rectangle extends over the label")
    end
    -- Click still writes.
    w.obj:GetScript("OnClick")(w.obj, "LeftButton")
    assertEquals(true, S:Get("UxTest", "flag"))
    S:Reset("UxTest", "flag")
end)

-- ======================================================== B8 swatch only ====

test("B8: a colour row shows the swatch only; the numbers ride the tooltip",
function()
    local parent = CreateFrame("Frame", nil, UIParent)
    parent:SetSize(600, 100)
    local w = W.COL(parent, { module = "UxTest", key = "col",
        label = "Colour", width = 300, tip = "The bar colour." })
    assertNil(w.valueText, "no raw r g b a text beside the swatch")
    local tip = w.currentTip()
    assertTrue(tip:find("The bar colour.", 1, true), "the row's own tip stays")
    assertTrue(tip:find("Current: 0.50 0.50 0.50 1.00", 1, true),
        "the numbers, two decimals: " .. tip)
    S:Set("UxTest", "col", { 1, 0, 0.25, 0.5 })
    assertTrue(w.currentTip():find("Current: 1.00 0.00 0.25 0.50", 1, true),
        "the tooltip follows the live colour")
    S:Reset("UxTest", "col")
end)

-- ========================================================== B3 tile strip ====

local OLD_STRIP_H = 4 * 44 + 5 * 6       -- 4 rows of 44 px tiles, 6 px gaps

local function viewportHeightWithOldStrip()
    local top = O.C.TITLE_H + O.C.TABS_H + O.C.HEAD_H + 2
    return O.C.WIN_H - top - (O.C.INSET_BOTTOM + OLD_STRIP_H + O.C.INDEX_CLEAR)
end

local function withClass(token, fn)
    local saved = FX._playerClass
    FX._playerClass = token
    local ok, err = pcall(fn)
    FX._playerClass = saved
    O:RefreshIndexCells()
    if not ok then error(err, 0) end
end

test("B3: tiles are about half as tall and the strip is shorter", function()
    O:Open("General")
    assertTrue(O.C.INDEX_CELL_H <= 24, "short tiles: " .. O.C.INDEX_CELL_H)
    assertTrue(O.indexFrame:GetHeight() < OLD_STRIP_H,
        "the tile strip is shorter than before")
    assertEquals(780, O.window:GetWidth())
    assertEquals(650, O.window:GetHeight())
    O:Close()
end)

test("B3: a Hunter sees no Warlock tile; the grid reflows with no holes",
function()
    O:Open("General")
    withClass("HUNTER", function()
        O:RefreshIndexCells()
        local visible = {}
        for i, entry in ipairs(O.INDEX) do
            local btn = O.indexButtons[i]
            if entry.class and entry.class ~= "HUNTER" then
                assertEquals(false, btn:IsShown(),
                    entry.label .. " is hidden for a Hunter")
            else
                assertEquals(true, btn:IsShown(), entry.label .. " is shown")
                visible[#visible + 1] = btn
            end
        end
        -- No holes: the k-th visible tile sits in slot k.
        local gap = O.C.INDEX_GAP
        local cellW = (O.indexFrame:GetWidth() - (O.C.INDEX_COLS + 1) * gap)
            / O.C.INDEX_COLS
        for k, btn in ipairs(visible) do
            local col = (k - 1) % O.C.INDEX_COLS
            local row = math.floor((k - 1) / O.C.INDEX_COLS)
            assertEquals(gap + col * (cellW + gap), offsetX(btn),
                "tile " .. k .. " column")
            assertEquals(-(gap + row * (O.C.INDEX_CELL_H + gap)), offsetY(btn),
                "tile " .. k .. " row")
        end
        assertEquals(O.indexHeight(#visible), O.indexFrame:GetHeight())
        -- The page area gets the freed height.
        assertTrue(O.viewport:GetHeight() > viewportHeightWithOldStrip(),
            "the content area is taller than with the old strip")
        local hunterH = O.viewport:GetHeight()
        local _, vy = O.viewport:GetPoint()
        assertNotNil(vy)
        -- Bottom of the viewport sits above the strip's top edge.
        local stripTop = O.C.WIN_H - O.C.INSET_BOTTOM - O.indexFrame:GetHeight()
        local _, top = O:getContentBox()
        assertTrue(top + hunterH <= stripTop - O.C.INDEX_CLEAR + 1e-6,
            "the viewport ends above the tile strip")
    end)
    O:Close()
end)

test("B3: a Warlock sees the Warlock tiles and not the Hunter one", function()
    O:Open("General")
    withClass("WARLOCK", function()
        O:RefreshIndexCells()
        for i, entry in ipairs(O.INDEX) do
            local btn = O.indexButtons[i]
            if entry.class == "HUNTER" then
                assertEquals(false, btn:IsShown(), entry.label)
            elseif entry.class == "WARLOCK" then
                assertEquals(true, btn:IsShown(), entry.label)
            end
        end
        assertTrue(O.viewport:GetHeight() > viewportHeightWithOldStrip())
    end)
    O:Close()
end)

-- ================================================== A4 frame level picker ====

local function advancedWidget(page, key)
    for _, sec in ipairs(page.sections) do
        for _, wd in ipairs(sec.widgets) do
            if wd.spec.key == key then return wd end
        end
    end
end

test("A4: frame level is a picker of the eight strata; a pick stores the name",
function()
    O:InvalidatePage("Advanced")
    O:Open("Advanced")
    local page = O.pagesBuilt["Advanced"]
    local wd = advancedWidget(page, "CooldownStrata")
    assertNotNil(wd)
    assertNotNil(wd.caption, "a SEL widget: a value button with a caption")
    local want = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG",
        "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
    assertEquals(#want, #wd.spec.items)
    for i, name in ipairs(want) do
        assertEquals(name, wd.spec.items[i].value)
    end
    wd.obj:GetScript("OnClick")(wd.obj)
    assertNotNil(wd.popupItems)
    assertEquals("HIGH", wd.popupItems[4].value)
    wd.popupItems[4]:GetScript("OnClick")()
    assertEquals("HIGH", S:Get("Advanced", "CooldownStrata"),
        "the stored string is the plain upper-case name")
    assertEquals("HIGH", wd.caption:GetText())
    -- Every strata row of the page is the same kind of widget.
    for _, key in ipairs({ "SplashStrata", "TimerStrata", "HunterStrata",
        "ShardStrata", "SoulstoneStrata", "HealthstoneStrata",
        "SummonStrata" }) do
        local row = advancedWidget(page, key)
        -- Class rows exist only for their class (next test); every row
        -- that is there is a picker.
        if row then assertNotNil(row.caption, key .. " is a picker") end
    end
    S:Reset("Advanced", "CooldownStrata")
    O:Close()
end)

test("A4: an already stored invalid value does not break the page", function()
    S:Set("Advanced", "CooldownStrata", "MEDUIM")
    O:InvalidatePage("Advanced")
    O:Open("Advanced")
    local wd = advancedWidget(O.pagesBuilt["Advanced"], "CooldownStrata")
    assertNotNil(wd)
    assertEquals("MEDUIM", wd.caption:GetText(), "shown as stored")
    wd.refresh()
    S:Reset("Advanced", "CooldownStrata")
    O:Close()
end)

-- ============================================================ B14 profiles ====

test("B14: the account-wide profile's tab says 'Account-wide'", function()
    O:Open("Profiles")
    local found
    for _, tab in ipairs(O.profileTabs) do
        if tab.profile == P.SHARED_NAME then found = tab end
    end
    assertNotNil(found, "a tab for the shared profile")
    assertEquals("Account-wide", found.caption:GetText())
    assertEquals(P.SHARED_NAME, found.profile, "the profile key is unchanged")
    O:Close()
end)

test("B14: Delete rows live in their own section with a red caption", function()
    O:InvalidatePage("Profiles")
    O:Open("Profiles")
    local page = O.pagesBuilt["Profiles"]
    local useIdx, delIdx
    for i, sec in ipairs(page.sections) do
        if sec.title == "Profiles" then useIdx = i end
        if sec.title == "Delete a profile" then delIdx = i end
        if sec.title ~= "Delete a profile" then
            for _, wd in ipairs(sec.widgets) do
                assertTrue(wd.spec.text ~= "Delete",
                    "no Delete button in '" .. sec.title .. "'")
            end
        end
    end
    assertNotNil(useIdx)
    assertNotNil(delIdx, "the 'Delete a profile' section exists")
    assertTrue(delIdx > useIdx, "it sits below the Use rows")
    local rows = page.sections[delIdx].widgets
    assertEquals(#P.List(), #rows, "one Delete row per profile")
    for _, wd in ipairs(rows) do
        assertEquals("Delete", wd.spec.text)
        local r, g, b = wd.caption:GetTextColor()
        assertTrue(r > 0.9 and g < 0.5 and b < 0.5,
            "the caption is tinted red")
    end
    O:Close()
end)

-- ============================================================== A2 copy ====

local BANNED = { "original", "/fx probe", "launch", "%.lua", "plan%.md", "docs/",
    "survey", "xus", "consumer" }

local function scan(page, where)
    local bad = {}
    local function check(text, what)
        if type(text) ~= "string" then return end
        local low = text:lower()
        for _, pat in ipairs(BANNED) do
            if low:find(pat) then
                bad[#bad + 1] = where .. " " .. what .. " carries '" .. pat
                    .. "': " .. text
            end
        end
    end
    for _, sec in ipairs(page.sections) do
        check(sec.title, "section title")
        for _, line in ipairs(sec.lines) do
            check(line.body:GetText(), "tip line")
        end
        for _, wd in ipairs(sec.widgets) do
            check(wd.spec.label, "label")
            check(wd.spec.tip, "tooltip")
            if type(wd.spec.value) == "string" then check(wd.spec.value, "value") end
        end
    end
    if #bad > 0 then error(table.concat(bad, " | "), 0) end
    assertTrue(#sectionNamed(page, "Some Tips").lines <= 4,
        where .. " keeps its tips to 4 lines")
end

test("A2: the Advanced and Profiles pages read as player text", function()
    for _, id in ipairs({ "Advanced", "Profiles" }) do
        O:InvalidatePage(id)
        O:Open(id)
        scan(O.pagesBuilt[id], id)
    end
    O:Close()
end)

test("B4: at the shipped defaults the tips start folded, the first section open",
function()
    S:Reset("Advanced", "ExpandSubcats")
    S:Reset("Advanced", "LoadExpandSubcats")
    if FX.db then FX.db.optionsExpanded = {} end
    assertEquals(true, S:Get("Advanced", "ExpandSubcats"))
    local page = openTestPage(function(b)
        b.Tips({ "One tip." })
        b.Section("First", function(s)
            s.CHK({ module = "UxTest", key = "flag", label = "A" })
        end)
        b.Section("Second", function(s)
            s.CHK({ module = "UxTest", key = "flag", label = "B" })
        end)
    end)
    assertEquals(true, sectionNamed(page, "Some Tips").bar.collapsed)
    assertEquals(false, sectionNamed(page, "First").bar.collapsed)
    assertEquals(false, sectionNamed(page, "Second").bar.collapsed)
    dropTestPage()
    O:Close()
end)

test("Advanced: class-specific frame-level rows show only to that class",
function()
    local function titles(token)
        local out, keys = {}, {}
        withClass(token, function()
            O:InvalidatePage("Advanced")
            O:Open("Advanced")
            for _, sec in ipairs(O.pagesBuilt["Advanced"].sections) do
                out[sec.title] = true
                for _, wd in ipairs(sec.widgets) do keys[wd.spec.key] = true end
            end
        end)
        return out, keys
    end
    local t, k = titles("HUNTER")
    assertNil(t["Warlock Tools"], "no Warlock section for a Hunter")
    assertNil(k.ShardStrata)
    assertNil(k.SummonStrata)
    assertTrue(t["Hunter Tools"] and k.HunterStrata, "the Hunter's own row")
    t, k = titles("WARLOCK")
    assertTrue(t["Warlock Tools"], "the Warlock section for a Warlock")
    assertTrue(k.ShardStrata and k.SoulstoneStrata and k.HealthstoneStrata
        and k.SummonStrata)
    assertNil(t["Hunter Tools"])
    -- The stored values stay.
    S:Set("Advanced", "ShardStrata", "HIGH")
    titles("HUNTER")
    assertEquals("HIGH", S:Get("Advanced", "ShardStrata"))
    S:Reset("Advanced", "ShardStrata")
    O:InvalidatePage("Advanced")
    O:Close()
end)

test("SEL: the value shows a 'v' arrow and a button plate; a click still opens the list",
function()
    S:Register("UxSel", { pick = "b" })
    local parent = CreateFrame("Frame", nil, UIParent)
    parent:SetSize(600, 100)
    local w = W.SEL(parent, { module = "UxSel", key = "pick", label = "Pick",
        width = 400, items = { { value = "a", label = "A" },
            { value = "b", label = "B" } } })
    assertNotNil(w.arrow, "the arrow element exists")
    assertTrue(w.arrow:IsShown(), "and is shown")
    assertEquals("v", w.arrow:GetText())
    assertTrue(w.arrowDivider:IsShown())
    -- The caption stops before the arrow: the whole button is still the
    -- click target, the arrow is a child of it.
    assertEquals(w.obj, w.arrow:GetParent())
    w.obj:GetScript("OnClick")(w.obj)
    assertNotNil(w.popup)
    assertTrue(w.popup:IsShown(), "clicking the value opens the list")
    w.popupItems[1]:GetScript("OnClick")()
    assertEquals("a", S:Get("UxSel", "pick"))
    assertEquals("A", w.caption:GetText())
end)

test("SEL: the per-row reset icon repaints the caption with the default's label",
function()
    S:Register("UxSelReset", { pick = "b", flag = false })
    local parent = CreateFrame("Frame", nil, UIParent)
    parent:SetSize(600, 100)
    local w = W.SEL(parent, { module = "UxSelReset", key = "pick",
        label = "Pick", width = 400,
        items = { { value = "a", label = "Alpha" },
            { value = "b", label = "Beta" } } })
    S:Set("UxSelReset", "pick", "a")
    w.refresh()
    assertEquals("Alpha", w.caption:GetText())
    w.resetBtn:GetScript("OnClick")(w.resetBtn)
    assertEquals("b", S:Get("UxSelReset", "pick"))
    assertEquals("Beta", w.caption:GetText(), "the caption shows the default")
    -- Other kinds still reset and repaint once, nothing breaks.
    local c = W.CHK(parent, { module = "UxSelReset", key = "flag",
        label = "Flag", width = 300 })
    S:Set("UxSelReset", "flag", true)
    c.refresh()
    assertEquals(true, c.obj:GetChecked())
    c.resetBtn:GetScript("OnClick")(c.resetBtn)
    assertEquals(false, c.obj:GetChecked())
    -- A kind with no refresh is skipped, not an error.
    local saved = c.refresh
    c.refresh = nil
    c.resetBtn:GetScript("OnClick")(c.resetBtn)
    c.refresh = saved
end)

test("SEL: the section reset button repaints the captions of its rows", function()
    local page = openTestPage(function(b)
        b.Section("Pickers", function(s)
            s.SEL({ module = "UxSelReset", key = "pick", label = "Pick",
                items = { { value = "a", label = "Alpha" },
                    { value = "b", label = "Beta" } } })
        end, { module = "UxSelReset", keys = { "pick" } })
    end)
    local sec = page.sections[1]
    S:Set("UxSelReset", "pick", "a")
    sec.widgets[1].refresh()
    assertEquals("Alpha", sec.widgets[1].caption:GetText())
    local rb = sec.bar.recycle
    rb:GetScript("OnClick")(rb)
    assertEquals("b", S:Get("UxSelReset", "pick"))
    assertEquals("Beta", sec.widgets[1].caption:GetText(),
        "the section reset repaints the SEL caption")
    dropTestPage()
    O:Close()
end)
