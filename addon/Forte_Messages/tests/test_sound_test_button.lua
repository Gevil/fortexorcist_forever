-- addon/Forte_Messages/tests/test_sound_test_button.lua
-- The Sound page's Test buttons: one per sound row, each plays that row's
-- current path once through the sound layer's play seam (Sounds.playFn), and
-- a failure prints the one plain chat line. Driven through the real button
-- script, like Forte_Options/tests/test_test_mode_row.lua.

local FX = ForteXorcist
local M = FX.Messages.Module
local Sounds = FX.Messages.Sounds
local O = FX.Options
local ST = FX.Settings

local function enable()
    if not M.cfg then M:OnEnable() end
end

local function testRows(page)
    local rows = {}
    for _, sec in ipairs(page.sections) do
        for _, wd in ipairs(sec.widgets) do
            if wd.spec.label == "Test sound" then
                rows[#rows + 1] = wd
            end
        end
    end
    return rows
end

local realChat
local function captureChat()
    realChat = _G.DEFAULT_CHAT_FRAME
    local lines = {}
    _G.DEFAULT_CHAT_FRAME = {
        AddMessage = function(_, text) lines[#lines + 1] = text end,
    }
    return lines
end

test("every sound row has a Test button; Repeat reads 'Repeat (times)'",
function()
    enable()
    O:Open("Sound")
    local page = O.pagesBuilt["Sound"]
    assertEquals(6, #testRows(page), "one Test button per sound row")
    local repeats = 0
    for _, sec in ipairs(page.sections) do
        for _, wd in ipairs(sec.widgets) do
            if wd.spec.key and wd.spec.key:match("Times$") then
                repeats = repeats + 1
                assertEquals("Repeat (times)", wd.spec.label)
            end
        end
    end
    assertEquals(6, repeats)
    O:Close()
end)

test("pressing Test plays that row's path once and writes no setting",
function()
    enable()
    O:Open("Sound")
    local rows = testRows(O.pagesBuilt["Sound"])
    local plays = {}
    Sounds.playFn = function(path) plays[#plays + 1] = path end
    ST:Set("Sound", "TimerFadeTimes", 3)  -- the repeat count must not matter
    local click = rows[1].obj:GetScript("OnClick")
    click(rows[1].obj)
    assertEquals(1, #plays, "one play, whatever the repeat count")
    assertEquals(ST:Get("Sound", "TimerFadePath"), plays[1])
    click = rows[4].obj:GetScript("OnClick")
    click(rows[4].obj)
    assertEquals(2, #plays)
    assertEquals(ST:Get("Sound", "CooldownReadyPath"), plays[2])
    Sounds.playFn = nil
    ST:Reset("Sound", "TimerFadeTimes")
    O:Close()
end)

test("an empty path or a failing play prints one plain chat line",
function()
    enable()
    local P = FX.Messages.Pages
    local lines = captureChat()
    local plays = 0
    Sounds.playFn = function() plays = plays + 1 end
    ST:Set("Sound", "TimerBreakPath", "")
    assertFalse(P.TestSound("TimerBreakPath"))
    assertEquals(0, plays, "an empty path never reaches the play call")
    assertEquals(1, #lines)
    assertEquals("Could not play that sound.", lines[1])
    ST:Reset("Sound", "TimerBreakPath")
    Sounds.playFn = function() error("no such file") end
    assertFalse(P.TestSound("TimerBreakPath"))
    assertEquals(2, #lines)
    assertEquals("Could not play that sound.", lines[2])
    Sounds.playFn = nil
    _G.DEFAULT_CHAT_FRAME = realChat
end)
