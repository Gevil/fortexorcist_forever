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

local function oldFirstLine()
    return string.format("%s | class=%s | Forever=%s | modules=%d",
        FX.CONST.VERSION, tostring(FX._playerClass),
        tostring(FX.Compat.IS_FOREVER), #FX._moduleOrder)
end

--- Run fn with FX[key] replaced by `value` (nil allowed), then restore.
local function withField(tbl, key, value, fn)
    local keep = tbl[key]
    tbl[key] = value
    local ok, err = pcall(fn)
    tbl[key] = keep
    assertTrue(ok, tostring(err))
end

test("/fx status: summary lines come first, the old first line follows", function()
    local ss = FX.SecretState
    local keepC, keepA = ss.cooldownsSecret, ss.aurasSecret
    ss.cooldownsSecret, ss.aurasSecret = false, false
    local lines = slash("status")
    ss.cooldownsSecret, ss.aurasSecret = keepC, keepA
    assertTrue(lines[1]:find("^Summary: %d+ modules running"), lines[1])
    assertEquals("Reading cooldowns and auras: normal", lines[2])
    assertEquals(oldFirstLine(), lines[3])
end)

test("/fx status: limited reads are named", function()
    local ss = FX.SecretState
    local keepC, keepA = ss.cooldownsSecret, ss.aurasSecret
    ss.cooldownsSecret, ss.aurasSecret = true, false
    local lines = slash("status")
    ss.cooldownsSecret, ss.aurasSecret = keepC, keepA
    assertEquals("Reading cooldowns and auras: limited in combat", lines[2])
    assertEquals(oldFirstLine(), lines[3])
end)

test("/fx status: unknown secret answers drop the reading line", function()
    local ss = FX.SecretState
    local keepC, keepA = ss.cooldownsSecret, ss.aurasSecret
    ss.cooldownsSecret, ss.aurasSecret = nil, nil
    local lines = slash("status")
    ss.cooldownsSecret, ss.aurasSecret = keepC, keepA
    assertFalse(has(lines, "Reading cooldowns and auras"))
    assertEquals(oldFirstLine(), lines[2])
end)

test("/fx status: the error count is the recorded list", function()
    local db = FX.db
    assertNotNil(db, "the sim has a db")
    local keep = db.errors
    db.errors = { session = 1, list = { {}, {}, {} } }
    local lines = slash("status")
    db.errors = keep
    assertEquals("Summary: " .. lines[1]:match("Summary: (%d+)")
        .. " modules running, 3 Lua errors recorded (/fx errors).", lines[1])
end)

test("/fx status: a missing SecretState or Errors does not raise", function()
    withField(FX, "SecretState", nil, function()
        local lines = slash("status")
        assertTrue(lines[1]:find("^Summary: "))
        assertFalse(has(lines, "Reading cooldowns and auras"))
        assertEquals(oldFirstLine(), lines[2])
    end)
    withField(FX, "Errors", nil, function()
        local lines = slash("status")
        assertTrue(lines[1]:find("^Summary: %d+ modules running%.$"), lines[1])
        assertFalse(has({ lines[1] }, "Lua errors"))
    end)
end)
