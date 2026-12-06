-- addon/Forte_Core/tests/test_slash_help.lua
-- /fx help, bare /fx, /fx ? and the unknown-word reply, through the real
-- SlashCmdList.FORTEXORCIST path with FX.Print captured.

local FX = ForteXorcist

local function slash(msg)
    local lines = {}
    local real = FX.Print
    FX.Print = function(m) lines[#lines + 1] = tostring(m) end
    local ok, err = pcall(SlashCmdList.FORTEXORCIST, msg)
    FX.Print = real
    assertTrue(ok, tostring(err))
    return lines
end

local function has(lines, needle)
    for _, l in ipairs(lines) do
        if l:find(needle, 1, true) then return true end
    end
    return false
end

--- Run fn with `sub` registered (a stub when absent), then restore.
local function withSub(sub, fn)
    local keep = FX.slashSubs[sub]
    FX.slashSubs[sub] = keep or function() end
    local ok, err = pcall(fn)
    FX.slashSubs[sub] = keep
    assertTrue(ok, tostring(err))
end

test("help lists options and status, headed by the version", function()
    withSub("options", function()
        for _, cmd in ipairs({ "help", "?", "" }) do
            local lines = slash(cmd)
            assertEquals("ForteXorcist " .. FX.CONST.VERSION .. " - commands:",
                lines[1])
            assertTrue(has(lines, "/fx options - open the settings window"))
            assertTrue(has(lines, "/fx status - "))
        end
    end)
end)

test("a sub that is not registered is not listed", function()
    local keep = FX.slashSubs.errors
    FX.slashSubs.errors = nil
    local lines = slash("help")
    FX.slashSubs.errors = keep
    assertFalse(has(lines, "/fx errors"))
    withSub("errors", function()
        assertTrue(has(slash("help"), "/fx errors - "))
    end)
end)

test("an unknown word gets a short reply, no list", function()
    local lines = slash("  XyZ  extra")
    assertEquals(1, #lines)
    assertEquals("Unknown command 'xyz'. Type /fx help for the list.", lines[1])
    local long = slash(string.rep("A", 40))
    assertEquals("Unknown command '" .. string.rep("a", 24)
        .. "'. Type /fx help for the list.", long[1])
end)

test("/fx status output is unchanged", function()
    local lines = slash("status")
    assertEquals(string.format("%s | class=%s | Forever=%s | modules=%d",
        FX.CONST.VERSION, tostring(FX._playerClass),
        tostring(FX.Compat.IS_FOREVER), #FX._moduleOrder), lines[1])
end)
