-- addon/Forte_Cooldown/tests/test_zzf_pulse_autohide.lua
-- (Sorts after test_timeline.lua on purpose: the pulse pool only grows and that
-- file pins its size from a fresh pool.)
-- GitHub issue #1 ("the pulse at the left end of the cooldown bar ... maybe once
-- or twice"): with Auto-hide on, the pass that popped the LAST cooldown hid the
-- bar and returned before the pulse was attached, so it was never drawn. The
-- pulse also sat at frame level 1, under the bar's segments and icons.
local FX = ForteXorcist
local D = FX.Cooldown.Display
local Settings = FX.Settings

local function row(name, now, left)
    return { name = name, start = now - 1, duration = left + 1, endTime = now + left }
end

local function livePulse(now)
    for _, p in ipairs(D.pulsePool) do
        if p._endAt and p._endAt > now then return p end
    end
end

local function clear()
    for k in pairs(D._ready) do D._ready[k] = nil end
    for _, p in ipairs(D.pulsePool) do p._endAt = nil; p.frame:Hide() end
end

local function scenario(settings, body)
    return function()
        D:Init()
        clear()
        for k, v in pairs(settings) do Settings:Set("Cooldown", k, v) end
        local now = GetTime() + 100
        local ok, err = pcall(body, now)
        for k in pairs(settings) do Settings:Reset("Cooldown", k) end
        clear()
        D:Update({}, now + 100)
        if not ok then error(err, 0) end
    end
end

test("Auto-hide: the last cooldown still pulses, above the bar, then the bar hides",
scenario({ HideZero = true }, function(now)
    D:Update({ row("Arcane Shot", now, 5) }, now)
    assertTrue(D._shown, "bar up while cooling")
    D:OnReady("Arcane Shot", now + 5)
    D:Update({}, now + 5.05)
    local pulse = livePulse(now + 5.05)
    assertNotNil(pulse, "the last cooldown's pulse is spawned")
    assertTrue(D._shown, "the bar waits for the pulse")
    assertTrue(pulse.frame:GetFrameLevel() > D.bar:GetFrameLevel(), "above the segments")
    for _, s in ipairs(D.slots) do
        assertTrue(pulse.frame:GetFrameLevel() > s.frame:GetFrameLevel(), "above the icons")
    end
    D:Update({}, now + 5.05 + 2)
    assertFalse(D._shown, "hidden once the pulse is over")
end))

test("Auto-hide with the pulse switched off hides at once",
scenario({ HideZero = true, Splash = false }, function(now)
    D:Update({ row("Arcane Shot", now, 5) }, now)
    D:OnReady("Arcane Shot", now + 5)
    D:Update({}, now + 5.05)
    assertNil(livePulse(now + 5.05))
    assertFalse(D._shown, "nothing to wait for")
end))

test("the pulse follows the bar's frame strata",
scenario({}, function(now)
    local saved = D.anchor:GetFrameStrata()
    D:SetStrata("HIGH")
    D:Update({ row("Arcane Shot", now, 5) }, now)
    D:OnReady("Arcane Shot", now + 5)
    D:Update({}, now + 5.05)
    local pulse = livePulse(now + 5.05)
    D:SetStrata(saved)
    assertNotNil(pulse)
    assertEquals("HIGH", pulse.frame:GetFrameStrata())
end))
