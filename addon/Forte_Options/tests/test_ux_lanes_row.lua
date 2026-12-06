-- addon/Forte_Options/tests/test_ux_lanes_row.lua
-- A5 (docs/research/ui-ux-review-2026-12-06.md): the Cooldown page's
-- 'Icon lanes' picker. The SEL widget maps stored value -> caption itself
-- (items = { value, label }), so the store keeps 'up' / 'both' / 'down'.

local FX = ForteXorcist
local O = FX.Options
local S = FX.Settings

local function widgetIn(page, sectionNo, key)
    for _, wd in ipairs(page.sections[sectionNo].widgets) do
        if wd.spec.key == key then return wd end
    end
end

test("Icon lanes row: 'Size and look' carries the picker with three choices, default 'up'",
function()
    local D = FX.Cooldown.Display
    D:Init()
    O:Open("Cooldown")
    local page = O.pagesBuilt["Cooldown"]
    assertEquals("Size and look", page.sections[3].title)
    local sel = widgetIn(page, 3, "LaneSide")
    assertNotNil(sel, "the Icon lanes row is on the page")
    assertEquals("Icon lanes", sel.label:GetText())
    assertEquals("up", S:GetDefault("Cooldown", "LaneSide"))
    assertEquals("up", S:Get("Cooldown", "LaneSide"))
    assertEquals("Above the bar", sel.caption:GetText(), "the stored 'up' reads as its caption")
    assertEquals(3, #sel.spec.items)
    local want = { { "up", "Above the bar" }, { "both", "Both sides" },
        { "down", "Below the bar" } }
    for i, pair in ipairs(want) do
        assertEquals(pair[1], sel.spec.items[i].value)
        assertEquals(pair[2], sel.spec.items[i].label)
    end
    assertEquals("When several cooldowns finish together their icons spread into lanes"
        .. " so none hides another. Above keeps the Hunter swing bar below the cooldown"
        .. " bar visible; Both sides uses less height.", sel.spec.tip)
    -- The section's recycle covers the key (the keys list is the set).
    S:Set("Cooldown", "LaneSide", "down")
    local rec = page.sections[3].bar.recycle
    rec:GetScript("OnClick")(rec)
    assertEquals("up", S:Get("Cooldown", "LaneSide"), "the section recycle restores LaneSide")
    O:Close()
end)

test("Icon lanes row: a pick through the real popup writes the stored value and the bar follows",
function()
    local D = FX.Cooldown.Display
    D:Init()
    O:Open("Cooldown")
    local page = O.pagesBuilt["Cooldown"]
    local sel = widgetIn(page, 3, "LaneSide")
    assertNotNil(sel)
    sel.obj:GetScript("OnClick")(sel.obj)
    assertTrue(sel.popup:IsShown(), "the click opens the list")
    local seen = {}
    for i = 1, 3 do seen[i] = sel.popupItems[i].label:GetText() end
    assertEquals("Above the bar", seen[1])
    assertEquals("Both sides", seen[2])
    assertEquals("Below the bar", seen[3])
    -- Pick 'Both sides'.
    local item = sel.popupItems[2]
    item:GetScript("OnClick")(item)
    assertEquals("both", S:Get("Cooldown", "LaneSide"), "the STORED value, not the caption")
    assertEquals("Both sides", sel.caption:GetText())
    assertEquals("both", FX.Cooldown.TimelineSkin.LaneSide, "the bar applied it live")
    assertFalse(sel.popup:IsShown(), "the pick closed the list")
    -- Pick 'Below the bar'.
    sel.obj:GetScript("OnClick")(sel.obj)
    item = sel.popupItems[3]
    item:GetScript("OnClick")(item)
    assertEquals("down", S:Get("Cooldown", "LaneSide"))
    assertEquals("down", FX.Cooldown.TimelineSkin.LaneSide)
    -- The per-row reset puts the default back and the bar follows.
    sel.resetBtn:GetScript("OnClick")(sel.resetBtn)
    assertEquals("up", S:Get("Cooldown", "LaneSide"))
    assertEquals("up", FX.Cooldown.TimelineSkin.LaneSide)
    -- (A SEL row's caption is repainted by RefreshPage / the widget's own
    -- refresh; the row's reset icon alone does not call it -- same as the
    -- General BarFont row, test_options.lua.)
    sel.refresh()
    assertEquals("Above the bar", sel.caption:GetText())
    O:Close()
end)

test("Icon lanes row: a stored value outside the three behaves as 'up' on the bar", function()
    local D = FX.Cooldown.Display
    D:Init()
    S:Set("Cooldown", "LaneSide", "sideways")
    assertEquals("up", FX.Cooldown.TimelineSkin.LaneSide)
    S:Reset("Cooldown", "LaneSide")
    assertEquals("up", S:Get("Cooldown", "LaneSide"))
end)
