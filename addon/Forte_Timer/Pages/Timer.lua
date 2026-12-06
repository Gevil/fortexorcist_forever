-- addon/Forte_Timer/Pages/Timer.lua
-- The Spell Timer page: the settings of docs/design-spell-timer.md §5.4
-- (Forte_Timer.lua:3310-3427), registered under the index id `SpellTimer`
-- (Forte_Options/UI/Window.lua:46-54 -- the ids are exact and `SpellTimer` is
-- already in the list, so the cell lights up when the page is on) through
-- `FX.Options:RegisterPage`. The layout follows the page law of
-- Forte_Options/Pages/Cooldown.lua and Forte_Hunter/Pages/Hunter.lua verbatim:
-- `b.Tips`, `b.Section(title, fn, { module, keys, tip })` (the per-section
-- recycle icon), `s.CHK/NUM/COL` bound to `{ module, key }`.
--
-- Load-order law (Forte_Hunter/Pages/Hunter.lua:20-27): this chunk is
-- FORTE_TIMER's, and the loader is free to run it before Forte_Options' files
-- -- so NOTHING on FX.Settings / FX.Options is touched at file load. The whole
-- registration is one idempotent function: run at load when those exist, and
-- from `FX.Timer:OnEnable` (PLAYER_LOGIN, after every addon chunk has run)
-- when they do not.
--
-- Lock is the m4 rule (Forte_Cooldown/Module.lua:307-313, Hunter UI/Swing.lua,
-- PLAN §8 Phase 2): the display PUBLISHES its live lock state into
-- SpellTimer.Lock, never the other way, so the checkbox, the header lock icon
-- and `/fx lock|unlock` all agree.
--
-- `Scale` / `Alpha` are wired live (Module.lua's SetScale/SetAlphaValue drive
-- the anchor frame). `ExpandUpwards` is wired too (PLAN §11.8): ticked = the
-- stack grows upward from the first bar's bottom edge, unticked = downward
-- from the first bar's top; the first bar stays where the panel was placed.
-- `ShowTooltips` is stored and labelled as the project's own page law labels
-- it ("not wired yet"): the tooltip is the frozen path of §5.5. Every widget
-- tip lives in `P.WIDGET_TIPS` (one table, the page and
-- the settings-consumer census in tests/test_module.lua read the same text:
-- a tip may claim "Applied live" only where a consumer reads the key).

ForteXorcist = ForteXorcist or {}
local FX = ForteXorcist

local M = "SpellTimer"

FX.Timer = FX.Timer or {}
FX.Timer.Pages = FX.Timer.Pages or {}
local P = FX.Timer.Pages

local DEFAULTS = {
    Enable = true,
    Lock = true,
    -- Frame Sizing. `Scale`/`Alpha` are the Cooldown page's general keys,
    -- resolved on the FX.Options:Options() side (Forte_Options
    -- Pages/Cooldown.lua:169-175), so the page exposes them and the display
    -- reads them; geometry keys are live.
    Scale = 1.0,
    Alpha = 1.0,
    Width = 250,
    Height = 14,
    Space = 2,
    Spacing = 2,
    -- `Max = {[0]=false,15}` (Forte_Timer.lua:3315): the row cap rides its OWN
    -- gate, and the shipped gate is OFF with the value 15. The gate is our
    -- `MaxOn`, the value our `Max` -- both rows are on the page, so the pair
    -- can not drift from the source's one row (the options survey's
    -- "Max shown" default drift, docs/research/options-fidelity.md).
    MaxOn = false,
    Max = 15,
    -- `LabelHeight = 18` (:3344, the "Unit label height" row :3242): the strip
    -- the group's unit header rides inside.
    LabelHeight = 18,
    -- The layout direction pair, Basics :3148-3149: `Outwands = true`
    -- (:3333, "Highest timers outwards" -- the sort runs the longest times
    -- furthest from the anchor) and `Flip = false` (:3332, "Flip bar
    -- direction" -- the fill's direction).
    Outwands = true,
    Flip = false,
    -- Display rules
    ShowTargetNames = true,
    ShowSelf = true,
    -- Issue #4: the display filters. Both defaults change nothing (OFF / an
    -- empty list). `HideLonger`/`HideTime` are the original's gate keys
    -- (Module.lua KEYMAP) -- unregistered until now, so no page could store
    -- them; they ride the same section so a player can tell the two apart.
    HideLongerThanOn = false,
    HideLongerThan = 60,
    ExcludeSpells = "",
    HideLonger = false,
    HideTime = (FX.Timer.Laws and FX.Timer.Laws.HIDE_TIME) or 2,
    ShowID = false,
    ShowSpellNames = false,
    MaxDisplayTime = 30,
    ExpandUpwards = true,
    NormalAlpha = 0.5,
    BarBackgroundAlpha = 0.3,
    Label = true,
    EnableSpark = true,
    EnableBackdrop = true,
    SmartSpace = true,
    IconStacks = true,
    ShowStacks = true,
    ShowTicks = true,
    -- `TicksNext = true` (:3404, the "Next Tick only" row :3182): one mark,
    -- the next tick of the schedule, not the whole schedule.
    TicksNext = true,
    -- The Fading section (:3192-3199): `FadeTime = 1` (:3339, "Standard fade
    -- delay" -- the ghost time a row rides past its window) and
    -- `Blink = {[0]=true,3}` (:3335, "Blink expiring bars" -- the source's
    -- expiry cue is the alpha pulse, :1562-1569, not a colour change).
    FadeTime = 1,
    Blink = true,
    BlinkTime = 3,
    ShowTooltips = true,
    AltTimeFormat = false,
    -- The colour law (§5.4): the text/flash/expired entries ride the Skin's
    -- source rows (NormalColor :3396, Fail :3375, ExpiredColor :3371); the
    -- five BarColor* are stored for the per-caster question -- the source
    -- colours bars PER CATEGORY (ColorVal :1524-1573). The Skin's own
    -- defaults are the single truth: the store default can not drift from
    -- the renderer.
    ColourNormal = (FX.Timer.Skin and FX.Timer.Skin.NormalColor)
        or { 1.0, 1.0, 1.0 },
    ColourExpiry = (FX.Timer.Skin and FX.Timer.Skin.ColourExpiry)
        or { 0.25, 1.0, 0.25 },
    ColourFlash = (FX.Timer.Skin and FX.Timer.Skin.ColourFlash)
        or { 1.0, 0.25, 0.25 },
    -- `ExpiredColor = {[0]=false,0.50,0.50,0.50,1.00}` (:3371): a row past its
    -- end rides the CATEGORY colour by default; the grey is behind the gate,
    -- and the gate ships OFF. The triple is the Skin's own `ExpiredColor`, the
    -- value ColorVal reads (:1560-1561) -- the store default can not drift.
    ExpiredColor = false,
    ColourExpired = (FX.Timer.Skin and FX.Timer.Skin.ExpiredColor)
        or { 0.50, 0.50, 0.50, 1.00 },
    BarColorSelf = (FX.Timer.Skin and FX.Timer.Skin.BarColorSelf)
        or { 0.99, 0.82, 0.34 },
    BarColorTarget = (FX.Timer.Skin and FX.Timer.Skin.BarColorTarget)
        or { 0.25, 0.55, 1.0 },
    BarColorFocus = (FX.Timer.Skin and FX.Timer.Skin.BarColorFocus)
        or { 1.0, 0.25, 0.25 },
    BarColorPet = (FX.Timer.Skin and FX.Timer.Skin.BarColorPet)
        or { 0.25, 1.0, 0.25 },
    BarColorEnemy = (FX.Timer.Skin and FX.Timer.Skin.BarColorEnemy)
        or { 1.0, 0.25, 0.25 },
    -- Position (the 14 px icon slot + the 3 px backdrop, §5.4). The offsets
    -- are EXTRA x on top of the shared inset law (:2322), so the Classic
    -- defaults are zero: every row rides IconOffset.
    IconOffset = 18,
    OffsetSelf = 0,
    OffsetTarget = 0,
    -- The expire-message channel (:1049-1056): the source ships its announce
    -- pages dimmed, so the gate defaults off (m7).
    AnnounceExpiry = false,
}

-- The widget tips, one table, keyed by settings key: the widgets below and
-- the settings-consumer census (tests/test_module.lua) read the SAME text.
-- A tip that says "Applied live" claims a consumer; the census fails the
-- build when a live-claiming key has none. Keys whose law is not wired say
-- "Not wired yet (stored)" (the General page's FrameSnap/ShowTooltips
-- honesty, Pages/General.lua:10-12).
-- Provenance of the numbers behind these tips (kept out of the UI text):
-- Label/Max/Space/Spacing/LabelHeight/Outwands/Flip/Blink/FadeTime/IconOffset
-- mirror the original's rows in Forte_Timer.lua (:3148-3149, :3182-3199,
-- :3241-3244, :3315-3345, :3371-3417); the compressed scale is its MaxTime
-- rule (:2164-2169); the group label rides the raid mark (:2351-2364).
FX.Timer.Pages.WIDGET_TIPS = {
    Enable = "Show the spell timers. Off hides them at once.",
    Lock = "Stops the bars from being dragged. Also set by /fx lock, "
        .. "/fx unlock and Global Frame Lock.",
    Label = "Show the target's name above each group of bars. Off puts the "
        .. "raid mark on the bars instead. Applies at once.",
    ShowTargetNames = "Name each bar after its target; off names it after "
        .. "the spell. Applies at once.",
    ShowSelf = "Off hides every row that is on you (your own buffs and "
        .. "self-only windows such as Rapid Fire or Berserking); rows on "
        .. "enemies and other players stay.",
    ExcludeSpells = "Spells that never get a timer. Type spell names "
        .. "separated by commas, e.g. Rapid Fire, Berserking. Capitals do "
        .. "not matter, and English or your client's language both work "
        .. "(empty entries and repeats are ignored). Excluded timers keep "
        .. "running in the background, so removing a name shows its bar "
        .. "again with the right time left. Also /fx timer exclude <spell>, "
        .. "/fx timer include <spell> and /fx timer excluded. Applies at once.",
    HideLongerThanOn = "Never show a timer whose TOTAL length is longer than "
        .. "'Length limit (s)': a 90 s buff stays hidden for its whole life, "
        .. "however little of it is left. Not the same as 'Hide until nearly "
        .. "expired' below, which only holds a long timer back until its "
        .. "REMAINING time is short. Off by default. Applies at once.",
    HideLongerThan = "The length limit in seconds, 5 to 3600 (default 60). "
        .. "Compared with a timer's total length, not the time left; a timer "
        .. "exactly this long still shows. Used while 'Hide timers longer "
        .. "than' is ticked. Applies at once.",
    HideLonger = "Hides a timer while 30 s or more are LEFT on it. It shows "
        .. "for the time set in 'Held-back timers show for (s)', fades out, "
        .. "and comes back once less than 30 s remain. The 30 s is fixed. "
        .. "Unlike 'Hide timers longer than', which never shows long timers "
        .. "at all. Off by default. Applies at once.",
    HideTime = "How long a timer held back by 'Hide until nearly expired' "
        .. "stays visible after it appears, before it fades out (default "
        .. "2 s). Applies at once.",
    ShowSpellNames = "Name each bar after the spell instead of the target. "
        .. "Applies at once.",
    ShowID = "Put the unit's number, as #<number>, in front of each name. "
        .. "Applies at once.",
    Width = "Row width in px (default 250). The bar itself is Width - Height "
        .. "- 1 wide, because the icon sits outside it. Applies at once.",
    Height = "Row height in px (default 14). It is also the icon size and "
        .. "sets the left inset and the group padding. Applies at once.",
    Space = "Gap between the bars inside one group, in px (default 2). "
        .. "Applies at once.",
    Spacing = "Gap between two groups of bars, in px (default 2). Applies at "
        .. "once.",
    Max = "How many bars are drawn while 'Limit rows shown' is ticked "
        .. "(default 15). Applies at once.",
    MaxOn = "Turns on the row limit below. Off draws every bar. Applies at "
        .. "once.",
    LabelHeight = "Height in px of the name strip above each group of bars "
        .. "(default 18). Applies at once.",
    Outwands = "The longest remaining times sit furthest from the anchor, so "
        .. "the timers that expire soonest are nearest it. Applies at once.",
    Flip = "Flips the fill: it grows from the RIGHT and shrinks from the "
        .. "LEFT, and the spark and tick marks flip with it. Applies at once.",
    Scale = "Size of the whole spell timer panel. Applies at once.",
    Alpha = "Transparency of the whole spell timer panel. Applies at once.",
    MaxDisplayTime = "A timer whose total length is longer than this fills "
        .. "its bar proportionally, so long timers move slowly (default 30). "
        .. "Applies at once.",
    NormalAlpha = "Transparency of the bars that are not on your target "
        .. "(default 0.50). Applies at once.",
    BarBackgroundAlpha = "Transparency of the background behind each bar "
        .. "(default 0.30). Applies at once.",
    EnableSpark = "The bright spark on the leading edge of the bar and the "
        .. "icon. Applies at once.",
    EnableBackdrop = "The box around each target is always drawn, so this "
        .. "box does nothing yet. Not wired yet (saved only).",
    SmartSpace = "Makes the time column as wide as the widest time in the "
        .. "group, so the names stay centred. Applies at once.",
    IconStacks = "Show the stack count in the icon's corner. Applies at once.",
    ShowStacks = "Add the stack count in brackets, (n), to the name; off "
        .. "drops it. Applies at once.",
    ShowTicks = "Mark the spell's tick times on the bar. The marks come from "
        .. "the spell's known tick schedule, not from watching ticks land. "
        .. "Applies at once.",
    TicksNext = "Show only the next tick mark instead of every remaining "
        .. "one. Applies at once.",
    FadeTime = "How long a bar stays fully visible after its timer ends, "
        .. "before it fades out (default 1 s). Applies at once.",
    Blink = "The bars' backgrounds pulse as their timer runs out. The pulse "
        .. "is the only cue for the last seconds; there is no separate "
        .. "colour for them. Applies at once.",
    BlinkTime = "How many seconds are left when the pulse starts. Applies at "
        .. "once.",
    ShowTooltips = "Hovering a bar shows no tooltip yet, so this box does "
        .. "nothing yet. Not wired yet (saved only).",
    AltTimeFormat = "Show times as m:ss once more than a minute is left. "
        .. "Applies at once.",
    AnnounceExpiry = "Print a chat line when a timer ends. Timers that "
        .. "started while this was off stay silent. Off by default. Applies "
        .. "at once.",
    ExpandUpwards = "Ticked (the default), the stack grows upward from the "
        .. "first bar's position. Unticked, it grows downward from it. The "
        .. "first bar stays exactly where you placed the panel. Applies at "
        .. "once.",
    ColourNormal = "Colour of the text on the bars: times, group labels and "
        .. "names. Applies at once.",
    ColourExpiry = "The last seconds have no colour of their own; the bar "
        .. "pulses instead (see Blink), and a finished bar uses the Expired "
        .. "colour below. Not wired yet (saved only).",
    ColourFlash = "Colour of the flash on a failed cast, shown for 2 "
        .. "seconds. Applies at once.",
    ColourExpired = "Colour of a bar whose timer has ended (grey by "
        .. "default). Used only while 'Tint expired rows' is ticked. Applies "
        .. "at once.",
    ExpiredColor = "Off (the default): a finished bar keeps its normal "
        .. "colour. On: it takes the expired colour above. Applies at once.",
    BarColorSelf = "Bars are coloured by kind of timer, not by who cast "
        .. "them. A colour per caster is not built yet. Not wired yet "
        .. "(saved only).",
    BarColorTarget = "Bars are coloured by kind of timer, not by who cast "
        .. "them. A colour per caster is not built yet. Not wired yet "
        .. "(saved only).",
    BarColorFocus = "Bars are coloured by kind of timer, not by who cast "
        .. "them. A colour per caster is not built yet. Not wired yet "
        .. "(saved only).",
    BarColorPet = "Bars are coloured by kind of timer, not by who cast "
        .. "them. A colour per caster is not built yet. Not wired yet "
        .. "(saved only).",
    BarColorEnemy = "Bars are coloured by kind of timer, not by who cast "
        .. "them. A colour per caster is not built yet. Not wired yet "
        .. "(saved only).",
    IconOffset = "Distance of the bars from the group box's left edge, in "
        .. "px (default 18). Applies at once.",
    OffsetSelf = "Extra px added to the distance above for your own bars. "
        .. "Applies at once.",
    OffsetTarget = "Extra px added to the distance above for your target's "
        .. "bars. Applies at once.",
}
local TIPS = FX.Timer.Pages.WIDGET_TIPS

local function display()
    return FX.Timer and FX.Timer.Display
end

local wired = false
--- The page-side mirror of FX.Timer:ApplySettings (Module.lua): every key of
--- this module reaches the display through that one seam, so the page is not a
--- second law. Idempotent with the module's own self-wiring.
local function ensureWiring()
    if wired then return end
    wired = true
    FX.Settings:OnChange(M, function(key, value)
        local d = FX.Timer
        if d and d.ApplySettings then d:ApplySettings({ [key] = value }) end
    end)
    -- The m4 rule: publish the live lock state before the checkbox reads it.
    local disp = display()
    if disp and disp.cfg and disp.cfg.locked ~= nil then
        local live = disp.cfg.locked and true or false
        if FX.Settings:Get(M, "Lock") ~= live then
            FX.Settings:Set(M, "Lock", live)
        end
    end
end

--- Register the defaults + the page. Idempotent; needs FX.Settings +
--- FX.Options. Returns true when the page is registered.
function P.RegisterTimerPage()
    local O = FX.Options
    if not O or not O.pages or not FX.Settings then return false end
    if not O.pages[M] then
        FX.Settings:Register(M, DEFAULTS)
        O:RegisterPage({
            id = M,
            module = M,
            title = "Spell Timer",
            colour = O.C.BROWN,
            lockKey = "Lock",
            -- C4: the page hands its live lock frame to the header glyph
            -- (Forte_Options/UI/Window.lua's def.lockFrame resolver) -- the
            -- icon reads the frame THIS module owns, not the Cooldown bar's.
            lockFrame = display,
            build = function(b)
                ensureWiring()
                b.Tips({
                    "Each bar counts down one of YOUR spells on one target. Out of combat the real buff data corrects the bar; in combat every bar is a prediction, marked by a small notch at its right end until the buff is seen.",
                    "A buff reapplied early just restarts the countdown: there is one bar per spell and target.",
                    "Drag the bars with Lock off; the position is saved per character.",
                    "/fx lock and /fx unlock move this stack together with the Cooldown and Hunter bars.",
                })
                b.Section("Basics", function(s)
                    s.CHK({ module = M, key = "Enable",
                        label = "Enable spell timers", tip = TIPS.Enable })
                    s.CHK({ module = M, key = "Lock", label = "Lock",
                        tip = TIPS.Lock })
                    s.CHK({ module = M, key = "Label",
                        label = "Show name tags/headers", tip = TIPS.Label })
                    s.CHK({ module = M, key = "ShowTargetNames",
                        label = "Show target names",
                        tip = TIPS.ShowTargetNames })
                    s.CHK({ module = M, key = "ShowSelf",
                        label = "Show timers on yourself",
                        tip = TIPS.ShowSelf })
                    s.CHK({ module = M, key = "ShowSpellNames",
                        label = "Show spell names",
                        tip = TIPS.ShowSpellNames })
                    s.CHK({ module = M, key = "ShowID",
                        label = "Show unit #", tip = TIPS.ShowID })
                    -- The two layout-direction rows of the source's Basics
                    -- (:3148-3149), in its order.
                    s.CHK({ module = M, key = "Outwands",
                        label = "Highest timers outwards",
                        tip = TIPS.Outwands })
                    s.CHK({ module = M, key = "Flip",
                        label = "Flip bar direction", tip = TIPS.Flip })
                end, {
                    module = M,
                    keys = { "Enable", "Lock", "Label", "ShowTargetNames",
                        "ShowSelf", "ShowSpellNames", "ShowID", "Outwands",
                        "Flip" },
                    tip = "The master switches and the row labels.",
                })
                b.Section("Hide Timers", function(s)
                    s.STR({ module = M, key = "ExcludeSpells",
                        label = "Excluded spells", maxLetters = 512,
                        tip = TIPS.ExcludeSpells })
                    s.CHK({ module = M, key = "HideLongerThanOn",
                        label = "Hide timers longer than",
                        tip = TIPS.HideLongerThanOn })
                    s.NUM({ module = M, key = "HideLongerThan",
                        label = "Length limit (s)",
                        min = 5, max = 3600, step = 1,
                        tip = TIPS.HideLongerThan })
                    s.CHK({ module = M, key = "HideLonger",
                        label = "Hide until nearly expired",
                        tip = TIPS.HideLonger })
                    s.NUM({ module = M, key = "HideTime",
                        label = "Held-back timers show for (s)",
                        min = 0.5, max = 30, step = 0.5,
                        tip = TIPS.HideTime })
                end, {
                    module = M,
                    keys = { "ExcludeSpells", "HideLongerThanOn",
                        "HideLongerThan", "HideLonger", "HideTime" },
                    tip = "Timers you do not want drawn: named spells, long timers, or long timers held back until nearly expired.",
                })
                b.Section("Frame Sizing", function(s)
                    s.NUM({ module = M, key = "Width", label = "Width",
                        min = 120, max = 640, step = 1, tip = TIPS.Width })
                    s.NUM({ module = M, key = "Height", label = "Height",
                        min = 8, max = 40, step = 1, tip = TIPS.Height })
                    s.NUM({ module = M, key = "Space", label = "Gap between bars",
                        min = 0, max = 12, step = 1, tip = TIPS.Space })
                    s.NUM({ module = M, key = "Spacing", label = "Gap between groups",
                        min = 0, max = 12, step = 1, tip = TIPS.Spacing })
                    -- The source's SIZING rows (:3241-3244): the unit label
                    -- height, then the `NU2` row "Maximum shown" -- its gate
                    -- and its value as our two keys.
                    s.NUM({ module = M, key = "LabelHeight",
                        label = "Unit label height",
                        min = 0, max = 48, step = 1,
                        tip = TIPS.LabelHeight })
                    s.CHK({ module = M, key = "MaxOn",
                        label = "Limit rows shown", tip = TIPS.MaxOn })
                    s.NUM({ module = M, key = "Max", label = "Maximum shown",
                        min = 4, max = 64, step = 1, tip = TIPS.Max })
                    s.NUM({ module = M, key = "Scale", label = "Scale",
                        min = 0.5, max = 2.0, step = 0.05,
                        tip = TIPS.Scale })
                    s.NUM({ module = M, key = "Alpha", label = "Alpha",
                        min = 0.2, max = 1.0, step = 0.05,
                        tip = TIPS.Alpha })
                end, {
                    module = M,
                    keys = { "Width", "Height", "Space", "Spacing",
                        "LabelHeight", "MaxOn", "Max", "Scale", "Alpha" },
                    tip = "Sizes of the stack. The recycle icon restores the defaults.",
                })
                b.Section("Display Rules", function(s)
                    s.NUM({ module = M, key = "MaxDisplayTime",
                        label = "Max display time (s)",
                        min = 5, max = 120, step = 1,
                        tip = TIPS.MaxDisplayTime })
                    s.NUM({ module = M, key = "NormalAlpha",
                        label = "Normal alpha",
                        min = 0.1, max = 1.0, step = 0.05,
                        tip = TIPS.NormalAlpha })
                    s.NUM({ module = M, key = "BarBackgroundAlpha",
                        label = "Bar background alpha",
                        min = 0.0, max = 1.0, step = 0.05,
                        tip = TIPS.BarBackgroundAlpha })
                    s.CHK({ module = M, key = "EnableSpark",
                        label = "Enable sparks", tip = TIPS.EnableSpark })
                    s.CHK({ module = M, key = "EnableBackdrop",
                        label = "Enable group backdrop",
                        tip = TIPS.EnableBackdrop })
                    s.CHK({ module = M, key = "SmartSpace",
                        label = "Smart space", tip = TIPS.SmartSpace })
                    s.CHK({ module = M, key = "IconStacks",
                        label = "Stacks on the icon",
                        tip = TIPS.IconStacks })
                    s.CHK({ module = M, key = "ShowStacks",
                        label = "Stacks in the label",
                        tip = TIPS.ShowStacks })
                    s.CHK({ module = M, key = "ShowTicks",
                        label = "Show tick marks", tip = TIPS.ShowTicks })
                    s.CHK({ module = M, key = "TicksNext",
                        label = "Next Tick only", tip = TIPS.TicksNext })
                    s.CHK({ module = M, key = "ShowTooltips",
                        label = "Show tooltips", tip = TIPS.ShowTooltips })
                    s.CHK({ module = M, key = "AltTimeFormat",
                        label = "mm:ss above a minute",
                        tip = TIPS.AltTimeFormat })
                    s.CHK({ module = M, key = "AnnounceExpiry",
                        label = "Announce expiries (chat)",
                        tip = TIPS.AnnounceExpiry })
                    s.CHK({ module = M, key = "ExpandUpwards",
                        label = "Expand up", tip = TIPS.ExpandUpwards })
                end, {
                    module = M,
                    keys = { "MaxDisplayTime", "NormalAlpha",
                        "BarBackgroundAlpha", "EnableSpark", "EnableBackdrop",
                        "SmartSpace", "IconStacks", "ShowStacks", "ShowTicks",
                        "TicksNext",
                        "ShowTooltips", "AltTimeFormat", "AnnounceExpiry",
                        "ExpandUpwards" },
                    tip = "How the bars look and what they show: transparency, stack counts, tick marks, time format and growth direction.",
                })
                -- The source's FADING subcategory (:3192-3199), in its order
                -- and with its labels: the fade delay, then the Blink pair.
                b.Section("Fading", function(s)
                    s.NUM({ module = M, key = "FadeTime",
                        label = "Standard fade delay (s)",
                        min = 0, max = 120, step = 1, tip = TIPS.FadeTime })
                    s.CHK({ module = M, key = "Blink",
                        label = "Blink expiring bars", tip = TIPS.Blink })
                    s.NUM({ module = M, key = "BlinkTime",
                        label = "Blink when under (s)",
                        min = 0, max = 30, step = 1, tip = TIPS.BlinkTime })
                end, {
                    module = M,
                    keys = { "FadeTime", "Blink", "BlinkTime" },
                    tip = "How a bar leaves: the fade delay and the pulse before it ends.",
                })
                b.Section("Coloring", function(s)
                    s.COL({ module = M, key = "ColourNormal",
                        label = "Normal colour", tip = TIPS.ColourNormal })
                    s.COL({ module = M, key = "ColourExpiry",
                        label = "About-to-expire colour",
                        tip = TIPS.ColourExpiry })
                    s.COL({ module = M, key = "ColourFlash",
                        label = "Flash colour", tip = TIPS.ColourFlash })
                    s.COL({ module = M, key = "ColourExpired",
                        label = "Expired colour", tip = TIPS.ColourExpired })
                    -- The CO2 row's own gate (:3197, `[0]` of :3371): the
                    -- Classic build ships the grey EXPIRED colour OFF.
                    s.CHK({ module = M, key = "ExpiredColor",
                        label = "Tint expired rows",
                        tip = TIPS.ExpiredColor })
                    s.COL({ module = M, key = "BarColorSelf",
                        label = "Self rows", tip = TIPS.BarColorSelf })
                    s.COL({ module = M, key = "BarColorTarget",
                        label = "Target rows", tip = TIPS.BarColorTarget })
                    s.COL({ module = M, key = "BarColorFocus",
                        label = "Focus rows", tip = TIPS.BarColorFocus })
                    s.COL({ module = M, key = "BarColorPet",
                        label = "Pet rows", tip = TIPS.BarColorPet })
                    s.COL({ module = M, key = "BarColorEnemy",
                        label = "Hostile rows", tip = TIPS.BarColorEnemy })
                end, {
                    module = M,
                    keys = { "ColourNormal", "ColourExpiry", "ColourFlash",
                        "ColourExpired", "ExpiredColor",
                        "BarColorSelf", "BarColorTarget",
                        "BarColorFocus", "BarColorPet", "BarColorEnemy" },
                    tip = "Text, flash, finished-bar and per-kind bar colours.",
                })
                b.Section("Position", function(s)
                    s.NUM({ module = M, key = "IconOffset",
                        label = "Icon offset",
                        min = 0, max = 48, step = 1,
                        tip = TIPS.IconOffset })
                    s.NUM({ module = M, key = "OffsetSelf",
                        label = "Self offset",
                        min = 0, max = 48, step = 1,
                        tip = TIPS.OffsetSelf })
                    s.NUM({ module = M, key = "OffsetTarget",
                        label = "Target offset",
                        min = 0, max = 48, step = 1,
                        tip = TIPS.OffsetTarget })
                end, {
                    module = M,
                    keys = { "IconOffset", "OffsetSelf", "OffsetTarget" },
                    tip = "The offsets inside the group box.",
                })
            end,
        })
    end
    return FX.Options.pages[M] ~= nil
end

-- The load-time fast path: Forte_Options ran first (the loader honoured the
-- OptionalDeps), so register right now. Otherwise FX.Timer:OnEnable
-- (PLAYER_LOGIN) calls the same function once every addon chunk has run.
P.RegisterTimerPage()
