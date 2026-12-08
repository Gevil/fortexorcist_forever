-- addon/Forte_Options/tests/test_profiles_sharing_toggle.lua
-- The Profiles page's 'Per-character profiles' checkbox, driven through its
-- REAL click script (not the store). On a fresh install the account-wide
-- profile exists and is empty, so it answers the default (true) for the
-- mirror key; unticking the box used to re-enter the sharing listener through
-- the profile switch's own re-apply and switch back and forth until the stack
-- overflowed ("settings listener failed ... stack overflow", sharing never
-- turned on). The listener now ignores notifications that arrive while the
-- mode is being switched.

local FX = ForteXorcist
local O = FX.Options
local S = FX.Settings
local P = FX.Profiles

local saved = {}
local lines

local function must(cond, msg)
    if not cond then error(msg, 0) end
end

local function capture()
    lines = {}
    saved.print = saved.print or FX.Print
    saved.chat = saved.chat or _G.DEFAULT_CHAT_FRAME
    FX.Print = function(...) lines[#lines + 1] = tostring((...)) end
    _G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) lines[#lines + 1] = tostring(text) end }
end

local function release()
    if saved.print then FX.Print = saved.print end
    if saved.chat then _G.DEFAULT_CHAT_FRAME = saved.chat end
    saved.print, saved.chat = nil, nil
end

local function failedLines()
    local bad = {}
    for _, l in ipairs(lines or {}) do
        if l:find("listener failed", 1, true) or l:find("stack overflow", 1, true) then
            bad[#bad + 1] = l
        end
    end
    return bad
end

local function root() return S._profilesRoot() end

local function box()
    O:InvalidatePage("Profiles")
    O:Open("Profiles")
    local page = O.pagesBuilt["Profiles"]
    for _, sec in ipairs(page.sections) do
        for _, wd in ipairs(sec.widgets) do
            if wd.spec.key == "PerCharacter" then return wd end
        end
    end
end

local function clickBox(wd)
    local fn = wd.obj:GetScript("OnClick")
    must(fn ~= nil, "the checkbox has no click script")
    fn(wd.obj, "LeftButton")
end

--- A fresh install: per-character on, the account-wide profile present and
--- EMPTY, the mirror key untouched.
local function freshState()
    local r = root()
    r.perCharacter = true
    r.byName[P.SHARED_NAME] = { settings = {} }
    for _, name in ipairs(P.List()) do
        if name ~= P.Self() and name ~= P.SHARED_NAME then P.Delete(name) end
    end
    P.Bind(true)
    P.Select(P.Self())
    P.SetPerCharacter(true)
    r.byName[P.Self()].settings.Profiles = nil
    S.CancelReset()
end

test("sharing toggle gate: snapshot the profile root", function()
    saved.root = S._deepCopy(root())
    saved.active = P.Active()
    saved.wasOpen = O:IsOpen()
    saved.pageId = O.pageId
    freshState()
    must(P.IsPerCharacter() == true, "the gate did not start per-character")
    must(root().byName[P.SHARED_NAME] ~= nil, "no account-wide profile to start from")
end)

test("unticking the real checkbox switches to the account-wide profile, no errors", function()
    capture()
    freshState()
    local wd = box()
    must(wd ~= nil, "no Per-character profiles checkbox on the Profiles page")
    must(wd.obj:GetChecked() == true, "the box does not start ticked")
    local ok, err = pcall(clickBox, wd)
    local bad = failedLines()
    release()
    must(ok, "the click raised: " .. tostring(err))
    must(#bad == 0, #bad .. " listener failure line(s): " .. tostring(bad[1]))
    must(P.IsPerCharacter() == false, "sharing did not turn on")
    must(P.Active() == P.SHARED_NAME, "the active profile is " .. tostring(P.Active()) .. ", not the account-wide one")
    must(wd.obj:GetChecked() == false, "the box does not show unticked")
    must(S:Get("Profiles", "PerCharacter") == false, "the mirror says " .. tostring(S:Get("Profiles", "PerCharacter")))
end)

test("ticking it again returns to the personal profile, no errors", function()
    capture()
    freshState()
    local wd = box()
    clickBox(wd)                                   -- share
    must(P.IsPerCharacter() == false, "sharing did not turn on")
    local ok, err = pcall(clickBox, wd)            -- back
    local bad = failedLines()
    release()
    must(ok, "the second click raised: " .. tostring(err))
    must(#bad == 0, #bad .. " listener failure line(s): " .. tostring(bad[1]))
    must(P.IsPerCharacter() == true, "per-character did not come back")
    must(P.Active() == P.Self(), "the active profile is " .. tostring(P.Active()) .. ", not the personal one")
    must(wd.obj:GetChecked() == true, "the box does not show ticked")
    must(S:Get("Profiles", "PerCharacter") == true, "the mirror says " .. tostring(S:Get("Profiles", "PerCharacter")))
end)

test("a profile switch while sharing does not change the mode", function()
    capture()
    freshState()
    local wd = box()
    clickBox(wd)                                   -- share
    must(P.IsPerCharacter() == false, "sharing did not turn on")
    -- a profile made while sharing, and the personal one
    local made = P.Create("zzrsharecopy")
    must(made == "zzrsharecopy", "could not create a profile")
    for _, name in ipairs({ P.Self(), "zzrsharecopy", P.SHARED_NAME }) do
        P.Select(name)
        must(P.Active() == name, "Select(" .. name .. ") left " .. tostring(P.Active()))
        must(P.IsPerCharacter() == false, "Select(" .. name .. ") changed the mode to per-character")
    end
    local bad = failedLines()
    release()
    must(#bad == 0, #bad .. " listener failure line(s): " .. tostring(bad[1]))
    P.Select(P.SHARED_NAME)
    P.Delete("zzrsharecopy")
end)

test("the saved shape: perCharacter is a boolean, nothing default-equal is stored", function()
    capture()
    freshState()
    local wd = box()
    clickBox(wd)
    clickBox(wd)
    release()
    local r = root()
    must(type(r.perCharacter) == "boolean", "perCharacter is a " .. type(r.perCharacter))
    must(r.perCharacter == true, "per-character did not come back")
    for name, prof in pairs(r.byName) do
        for module, t in pairs(prof.settings or {}) do
            if S:IsRegistered(module) and type(t) == "table" then
                for key, value in pairs(t) do
                    local d = S:GetDefault(module, key)
                    must(not (d ~= nil and S._deepEqual(value, d) and S._deepEqual(d, value)),
                        "profile " .. name .. " stores a default-equal " .. module .. "." .. key)
                end
            end
        end
    end
    -- back on the personal profile with the box ticked: the mirror is the default
    must(S._store("Profiles").PerCharacter == nil, "the personal profile keeps a mirror value although it is ticked")
end)

test("zzz sharing toggle: the profile root is put back", function()
    release()
    local r = root()
    for k in pairs(r) do r[k] = nil end
    for k, v in pairs(saved.root) do r[k] = v end
    P.Bind(true)
    P.ApplyLive()
    if O:IsOpen() then O:Close() end
    if saved.wasOpen then O:Open(saved.pageId) end
    O:RefreshAllPages()
    O:RefreshProfileTabs()
    must(P.Active() == saved.active, "the active profile was not restored")
end)
