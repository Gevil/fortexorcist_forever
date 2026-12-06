-- addon/Forte_Messages/Pages/Sound.lua
-- The Sound page: it lights the `Sound` index cell (O.INDEX:
-- { "Sound", "Sound", RED } -- Forte_Options/UI/Window.lua:56). The rows
-- are the original's `{[0]=on, [1]=path, [2]=times}` sound law rendered as
-- three keys per sound (Forte_Core.lua:2072-2078; spec FE-18 -- the `[2]`
-- slot is a REPEAT count, spec ST-38:3297 "it is a real FX signature sound").
-- There is no SND widget in Forte_Options/Core/Widgets.lua, so the path is
-- a STR row; the defaults are the original's shipped defaults --
-- ShaysBell.wav x2 (Forte_Timer.lua:3297) and the
-- SimonGame_Visual_GameStart.wav path the original ships a default for
-- (Forte_Timer.lua:3301). The cooldown-ready sound row is NEW and labelled
-- so: spec CD-33 -- the original's Cooldown module has NO ready sound of its
-- own (verified absence, Forte_Cooldown.lua:400-1000) -- it is opt-in
-- (default off), the owner ruling "build what we actually need, label what
-- is new" (PLAN §9 2026-11-01).

ForteXorcist = ForteXorcist or {}
local FX = ForteXorcist

FX.Messages = FX.Messages or {}
FX.Messages.Pages = FX.Messages.Pages or {}
local P = FX.Messages.Pages

local M = "Sound"

P.DEFAULTS = P.DEFAULTS or {}
P.DEFAULTS[M] = {
    -- The fade warning: the original's TimerFadeSound `{[0]=true,
    -- "Sound\\Spells\\ShaysBell.wav", 2}` verbatim (Forte_Timer.lua:3297),
    -- played at the FX_TIMER_FADING site (:1049-1056).
    TimerFadeEnable = true,
    TimerFadePath = "Sound\\Spells\\ShaysBell.wav",
    TimerFadeTimes = 2,
    -- The early break: the original's TimerBreakSound
    -- `{[0]=true, "Sound\\Spells\\SimonGame_Visual_LevelStart.wav", 4}`
    -- (Forte_Timer.lua:3298), played at the FX_TIMER_BROKEN site (:1207).
    TimerBreakEnable = true,
    TimerBreakPath = "Sound\\Spells\\SimonGame_Visual_LevelStart.wav",
    TimerBreakTimes = 4,
    -- The true-expiry bell: NEW opt-in (the original has no per-expiry
    -- sound -- the fade is its warning), default off.
    TimerExpireEnable = false,
    TimerExpirePath = "Sound\\Spells\\ShaysBell.wav",
    TimerExpireTimes = 2,
    -- The cooldown-ready sound: NEW (CD-33), opt-in.
    CooldownReadyEnable = false,
    CooldownReadyPath = "Sound\\Spells\\SimonGame_Visual_GameStart.wav",
    CooldownReadyTimes = 1,
    -- The soulstone pair: the original's two `SND` rows on the Soulstone
    -- Tracker's Bar Coloring sub (Forte_Soulstone.lua:640-641), defaults
    -- verbatim at :677-678 -- `{[0]=true,
    -- "Interface\\AddOns\\Forte_Core\\Sounds\\SoulstoneExpire.mp3", 1}` and
    -- `{[0]=true, "Sound\\Spells\\SimonGame_Visual_GameTick.wav", 1}`. The
    -- labels are the original's FWL.EXPIRED / FWL.READY
    -- (Forte_Soulstone/Localization.lua:68-69).
    SoulstoneFadeEnable = true,
    SoulstoneFadePath = "Interface\\AddOns\\Forte_Core\\Sounds\\SoulstoneExpire.mp3",
    SoulstoneFadeTimes = 1,
    SoulstoneReadyEnable = true,
    SoulstoneReadyPath = "Sound\\Spells\\SimonGame_Visual_GameTick.wav",
    SoulstoneReadyTimes = 1,
    -- NO resist row (m4, review 4). The original's TimerResistSound
    -- (Forte_Timer.lua:3299, "Sound\\Spells\\SimonGame_Visual_BadPress.wav",
    -- 1) has no legal Forever signal: its site is a resisted aura
    -- APPLICATION, and the nearest event, UNIT_SPELLCAST_FAILED, names a CAST
    -- failure -- conflating them rings a resist bell on every failed cast.
    -- A row with no consumer is a control that changes nothing, so the
    -- decision lives where it belongs: docs/messages-sounds.md keeps the
    -- paragraph (and the path) until a legal resist signal exists.
}

P.WIDGET_TIPS = P.WIDGET_TIPS or {}
local TIPS = {}
P.WIDGET_TIPS[M] = TIPS
local PATH_TIP = "The sound file to play. Any game sound path works."
local TIMES_TIP = "How many times the sound plays each time it fires."
local TEST_TIP = "Plays the sound above once so you can hear it."
TIPS.TimerFadeEnable = "Play a sound when a crowd-control timer is about "
    .. "to fade."
TIPS.TimerBreakEnable = "Play a sound when a crowd control ends early."
TIPS.TimerExpireEnable = "Play a sound when a timer runs out. Off until "
    .. "you tick it."
TIPS.CooldownReadyEnable = "Play a sound when a cooldown is ready. Off "
    .. "until you tick it."
TIPS.SoulstoneFadeEnable = "Play a sound when your soulstone runs out."
TIPS.SoulstoneReadyEnable = "Play a sound when you can cast a new "
    .. "soulstone."
TIPS.SoulstoneFadePath = "The sound file to play. The default file comes "
    .. "with this add-on; any game sound path also works."
for _, stem in ipairs({ "TimerFade", "TimerBreak", "TimerExpire",
    "CooldownReady", "SoulstoneFade", "SoulstoneReady" }) do
    TIPS[stem .. "Path"] = TIPS[stem .. "Path"] or PATH_TIP
    TIPS[stem .. "Times"] = TIMES_TIP
    TIPS[stem .. "Test"] = TEST_TIP
end

--- The Test button: play the row's current path once through the same call
--- the sound layer uses (Sounds.playFn seam, else PlaySoundFile, in a pcall).
--- An empty path or a failed call prints one plain chat line.
function P.TestSound(pathKey)
    local path = FX.Settings and FX.Settings:Get(M, pathKey)
    local ok = false
    if type(path) == "string" and path ~= "" then
        local Sounds = FX.Messages.Sounds
        local play = Sounds and Sounds.playFn
        if not play and type(_G.PlaySoundFile) == "function" then
            play = _G.PlaySoundFile
        end
        if play then
            local called, res = pcall(play, path)
            ok = called and res ~= false
        end
    end
    if not ok then
        local Channel = FX.Messages.Channel
        if Channel then
            Channel:Show("Could not play that sound.")
        elseif FX.Print then
            pcall(FX.Print, "Could not play that sound.")
        end
    end
    return ok
end

-- Section title, the section's tip, the row's checkbox label, per stem.
local SECTIONS = {
    { stem = "TimerFade", title = "Timer Fade Warning",
      label = "Sound when a CC timer starts fading",
      tip = "Warns you shortly before a crowd control fades." },
    { stem = "TimerBreak", title = "Timer Break (early)",
      label = "Sound when a CC breaks early",
      tip = "Tells you when a crowd control ends early." },
    { stem = "TimerExpire", title = "Timer Expiry",
      label = "Sound when a timer expires",
      tip = "A sound for when a timer runs out. Off until you tick it." },
    { stem = "CooldownReady", title = "Cooldown Ready",
      label = "Sound when a cooldown is ready",
      tip = "A sound for when a cooldown is ready. Off until you tick it." },
    { stem = "SoulstoneFade", title = "Soulstone Expired",
      label = "Expired",
      tip = "A sound for when your soulstone runs out." },
    { stem = "SoulstoneReady", title = "Soulstone Ready",
      label = "Ready",
      tip = "A sound for when you can cast a new soulstone." },
}

function P.RegisterSoundPage()
    local O = FX.Options
    if not O or not O.pages or not FX.Settings then return false end
    if not O.pages[M] then
        FX.Settings:Register(M, P.DEFAULTS[M])
        O:RegisterPage({
            id = M,
            module = M,
            title = "Sound",
            colour = O.C.RED,
            build = function(b)
                b.Tips({
                    "Each sound plays when its event happens, like a timer fading or a cooldown getting ready.",
                    "Tick a sound to turn it on, then pick its file and how many times it repeats.",
                    "Timer Expiry and Cooldown Ready sounds are off until you tick them.",
                    "Press Test to hear a sound now. Files are game sound paths, e.g. Sound\\Spells\\ShaysBell.wav.",
                })
                for _, sec in ipairs(SECTIONS) do
                    local en, path, times = sec.stem .. "Enable",
                        sec.stem .. "Path", sec.stem .. "Times"
                    b.Section(sec.title, function(s)
                        s.CHK({ module = M, key = en, label = sec.label,
                            tip = TIPS[en] })
                        s.STR({ module = M, key = path,
                            label = "Sound file", tip = TIPS[path] })
                        s.NUM({ module = M, key = times,
                            label = "Repeat (times)", min = 1, max = 9,
                            step = 1, tip = TIPS[times] })
                        s.BTN({ label = "Test sound", text = "Test",
                            tip = TIPS[sec.stem .. "Test"],
                            onPress = function() P.TestSound(path) end })
                    end, {
                        module = M,
                        keys = { en, path, times },
                        tip = sec.tip,
                    })
                end
            end,
        })
    end
    return FX.Options.pages[M] ~= nil
end
