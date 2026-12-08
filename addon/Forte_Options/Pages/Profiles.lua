-- Forte_Options/Pages/Profiles.lua
-- The Profiles page: which settings this character rides, and the resets.
--
-- WHERE IT SITS (PLAN §11.1 H3 item 5, checked 2026-11-02): the original had
-- NO Profiles cell in its module grid. Its switcher is the TAB ROW under the
-- title bar of the General category -- `tab_actions` handed to
-- `SetMainCategory(FWL.GENERAL, ...)` at Forte_Core/Options.lua:5535, the
-- tabs drawn at :4849-4901 (one per `Profiles.Data` entry, `root.Active` gold,
-- delete gated on `#root.Data > 1`), create/remove/rename/select at
-- :5454-5469, the delete confirmation popup at :5471-5500. This build follows
-- the same law: the tab row (Window.lua RefreshProfileTabs) is the switcher,
-- this page is the editor, and `O.INDEX` gets no new cell. The strings are
-- the original's (`FWL.PROFILES`, `PROFILES_CURRENT`, `PROFILES_CURRENT_TT`,
-- Forte_Core/Localization.lua:339-341).
--
-- The model (Core/Settings.lua FX.Profiles, the v1 shape in
-- Forte_Core/Core/Database.lua, docs/profiles.md): a profile is one settings
-- set; BY DEFAULT every character rides its own, keyed by its FULL PLAIN
-- NAME — the original keyed `FW:FullName()` = `Name-Realm`
-- (Forte_Core.lua:1074-1076, its `Profiles.Characters[name] = index` binding
-- at :1078-1084 / :2142-2162), and Forever retired that half: a character is
-- its first+last name and GetRealmName() is a mutable connection label —
-- the schema v3 migration of Core/Database.lua re-keys the old rows
-- (docs/research/upstream-api-2026-11-03.md §2);
-- the account-wide shared profile is the `PerCharacter` row off. Switching
-- applies LIVE: FX.Profiles.Select pushes the new profile's every key
-- through Settings:Set, which is the same notification a checkbox click
-- produces, so the bar width, the colours, the locks -- all move now, not at
-- the next login.
--
-- THE PERSISTENCE CAVEAT (the honest one, in the Tips below and in
-- docs/profiles.md): everything here rides the SavedVariables global
-- `ForteXorcistDB` (Forte_Core.toc). Nobody has been able to log in before
-- launch, so real round-tripping of that global is a launch-day probe
-- (`/fx probe`, docs/launch-day.md, the probeEpoch Q10 row) -- the profiles
-- are as durable as that probe proves them to be.

ForteXorcist = ForteXorcist or {}
local FX = ForteXorcist
local O = FX.Options
local S = FX.Settings
local P = FX.Profiles

local M = "Profiles"
FX.Settings:Register(M, {
    -- The MIRROR of the live sharing mode (FX.Profiles.IsPerCharacter is the
    -- truth; the mirror is what the checkbox reads, the General/GlobalLock
    -- law of Pages/General.lua).
    PerCharacter = true,
    -- The name field of the "new profile" row: a string option like the
    -- pages' other string rows, not profile data.
    NewProfileName = "",
})

-- ------------------------------------------------------------------ helpers --
local notice
local function say(text)
    notice = text
    FX.Print(text)
end

--- The checkbox mirror: push the live mode into the store right before the
--- row reads it, inequality-guarded so a listener that finds the store in
--- agreement writes nothing (no loop).
local function pushSharing()
    local live = P.IsPerCharacter()
    if S:Get(M, "PerCharacter") ~= live then
        S:Set(M, "PerCharacter", live)
    end
end

local wired = false
-- True while the sharing mode is being switched: the mode is the truth, the
-- mirror only shows it. The profile switch re-applies the mirror itself, so
-- notifications that arrive during the switch must not switch the mode again.
local switching = false
local function ensureWiring()
    if wired then return end
    wired = true
    S:OnChange(M, function(key, value)
        if key ~= "PerCharacter" or switching then return end
        -- The m4 law: the store row is the mirror, the mode is the truth. A
        -- profile switch re-reads the mirror through ApplyLive, so the mode
        -- a profile was last used under is what its row shows.
        if P.IsPerCharacter() == (not not value) then return end
        switching = true
        local ok, err = pcall(function()
            P.SetPerCharacter(value)
            pushSharing()
        end)
        switching = false
        if not ok then error(err, 0) end
        if O.RefreshProfileTabs then O:RefreshProfileTabs() end
        if O.RefreshAllPages then O:RefreshAllPages() end
    end)
    pushSharing()
end

--- Create/delete/switch change the LIST of profiles, which no widget
--- refresh can re-shape: rebuild the page (Window.lua InvalidatePage) and
--- the tab row with it.
local function rebuild()
    if O.pagesBuilt and O.pagesBuilt["Profiles"] then
        O:InvalidatePage("Profiles")
        O:SetPage("Profiles")
    end
    if O.RefreshProfileTabs then O:RefreshProfileTabs() end
end

--- The popup gate of the destructive button rows (the original's
--- `FX_CONFIRM_DELETE_PROFILE` popup, Options.lua:5471-5500). Where the
--- popup add-on is not loaded the click runs -- a button is a deliberate
--- click on a row that names the profile it deletes.
local function withConfirm(text, run)
    local show = _G.StaticPopup_ShowGenericConfirmation
    if type(show) == "function" then
        local ok = pcall(show, text, run)
        if ok then return end
    end
    run()
end

local function createProfile(alsoUse)
    local raw = S:Get(M, "NewProfileName")
    local name, err = P.Create(raw)
    if not name then
        say("cannot create a profile: " .. tostring(err))
        return
    end
    S:Set(M, "NewProfileName", "")
    if alsoUse then P.Select(name) end
    say("created the profile " .. name .. " as a copy of "
        .. tostring(P.Active()))
    rebuild()
end

-- -------------------------------------------------------------------- page --
local WC = O.Widgets.C

O:RegisterPage({
    id = "Profiles",
    module = M,
    title = "Profiles",
    colour = O.C.SLATE,
    build = function(b)
        ensureWiring()
        b.Tips({
            "A profile is a saved set of settings. By default every character has its own.",
            "Turn off per-character profiles to share one account-wide profile between all your characters.",
            "Click a tab under the title bar to switch profiles. This page creates, deletes and resets them.",
            "Deleting and resetting always ask you to confirm first.",
        })

        b.Section("Current Profile", function(s)
            s.CHK({
                module = M, key = "PerCharacter",
                label = "Per-character profiles",
                tip = "On: this character (" .. P.Self() .. ") has its own"
                    .. " profile. Off: every character on this account uses the"
                    .. " shared " .. P.SHARED_DISPLAY .. " profile. Each"
                    .. " character remembers its own profile for when you turn"
                    .. " this back on.",
            })
            s.INFO({
                label = "Active profile",
                value = function() return P.DisplayName(P.Active()) end,
                tip = "The profile you are editing now. Switch it with the tabs above or the Use buttons below.",
            })
            s.INFO({
                label = "This character",
                value = function() return P.Self() end,
                tip = "Your character's name. Its profile is named after it, so it stays yours if the realm name changes.",
            })
            s.INFO({
                label = "Profiles saved",
                value = function() return #P.List() end,
                tip = "How many profiles exist, including the account-wide one.",
            })
        end, {
            module = M, keys = { "PerCharacter" },
            tip = "Whether each character has its own settings.",
        })

        b.Section("Profiles", function(s)
            for _, name in ipairs(P.List()) do
                local isActive = (name == P.Active())
                local shown = P.DisplayName(name)
                s.BTN({
                    label = "Use " .. shown .. (isActive and " (in use)" or ""),
                    text = "Use",
                    enabled = not isActive,
                    tip = isActive
                        and "This is the profile you are using."
                        or ("Switch to " .. shown .. " now. Every module reads its settings from it straight away."),
                    onPress = function()
                        local ok, err = P.Select(name)
                        if not ok then
                            say("cannot switch: " .. tostring(err))
                            return
                        end
                        say("now using the profile " .. shown)
                        if O.OnProfileChanged then O:OnProfileChanged() end
                        rebuild()
                    end,
                })
            end
            s.STR({
                module = M, key = "NewProfileName",
                label = "Name of the new profile",
                maxLetters = 32,
                tip = "Type a name for the new profile: up to 32 characters, no | symbol.",
            })
            s.BTN({
                label = "Create a copy of " .. tostring(P.Active()),
                text = "Create",
                tip = "Makes a new profile with the name above, copied from the one in use. You stay on your current profile.",
                onPress = function() createProfile(false) end,
            })
            s.BTN({
                label = "Create a copy and switch to it",
                text = "Create+Use",
                tip = "Makes the same copy, then switches to it. Every module takes its settings from the new profile straight away.",
                onPress = function() createProfile(true) end,
            })
        end, { tip = "Switch to a profile or make a new one." })

        -- The destructive rows live apart from Use, with a red caption.
        b.Section("Delete a profile", function(s)
            for _, name in ipairs(P.List()) do
                local shown = P.DisplayName(name)
                s.BTN({
                    label = "Delete " .. shown,
                    text = "Delete",
                    captionColour = WC.DANGER_RED,
                    enabled = function() return #P.List() > 1 end,
                    tip = "Deletes " .. shown .. " after you confirm. The last profile can't be deleted. Characters using it switch to another profile.",
                    onPress = function()
                        withConfirm("ForteXorcist: delete the profile "
                            .. shown .. "?", function()
                            local ok, err = P.Delete(name)
                            if not ok then
                                say("cannot delete: " .. tostring(err))
                                return
                            end
                            say("deleted the profile " .. shown)
                            rebuild()
                        end)
                    end,
                })
            end
        end, { tip = "Deleting a profile can't be undone." })

        b.Section("Reset", function(s)
            s.INFO({
                label = "Pending reset",
                value = function()
                    local p = S.PendingReset()
                    return p and (p .. " -- confirm it") or "nothing"
                end,
                tip = "A reset waiting for your confirmation. Accept the popup, press Confirm below, or type /fx reset confirm.",
            })
            s.BTN({
                label = "Confirm the armed reset", text = "Confirm",
                enabled = function() return S.PendingReset() ~= nil end,
                tip = "Runs the waiting reset now.",
                onPress = function() S.ConfirmReset(); rebuild() end,
            })
            s.BTN({
                label = "Cancel the armed reset", text = "Cancel",
                enabled = function() return S.PendingReset() ~= nil end,
                tip = "Drops the waiting reset. Nothing changes.",
                onPress = function() S.CancelReset(); rebuild() end,
            })
            for _, name in ipairs(S:GetModuleNames()) do
                s.BTN({
                    label = "Reset " .. name, text = "Reset",
                    tip = "Puts every " .. name .. " setting back to its default, after you confirm. Same as /fx reset "
                        .. name:lower() .. ".",
                    onPress = function() S.RequestReset(name); rebuild() end,
                })
            end
            s.BTN({
                label = "Reset every module", text = "Reset all",
                tip = "Puts every setting of this profile back to its default, after you confirm. Same as /fx reset all.",
                onPress = function() S.RequestReset("all"); rebuild() end,
            })
            s.INFO({
                label = "Last action",
                value = function() return notice or "none" end,
                tip = "What the last button on this page did. The same line goes to your chat window.",
            })
        end, { tip = "Resets for one module or all of them, each behind a confirmation." })
    end,
})
