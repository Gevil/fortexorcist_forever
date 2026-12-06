-- Forte_Options/Pages/Cooldown.lua
-- The Cooldown Timer page (sections Some Tips / Basics / Specifics /
-- Coloring / Frame Appearance). Defaults mirror the design law, PLAN §3.5
-- (Forte_Cooldown.lua :1801-1866): one 250x24 power-scale bar, Max 300,
-- Loga 0.33, tags "0 1 10 30 60 120 300 600", IgnoreCooldown 2.99, verbatim
-- category colours.
--
-- Wiring: every key on this page drives FX.Cooldown.Display live (see the
-- contract at the seam below); IgnoreShort drives Engine.MIN_COOLDOWN.
-- No key of this page is stored-only any more.
--
-- CD-35/CD-31 (2026-11-02): the three geometry rows of the original's Basics
-- block (Vertical :1705, Flip :1706, "Auto-hide when no cooldowns" :1707) and
-- its Specifics Warn row (:1714) joined the page, at the shipped defaults
-- (:1808/:1809/:1815/:1821) and with the original's own labels
-- (Localization.lua :108-111, :158-159, :510-511). All four are live through
-- Display:ApplySettings -> SetVertical / SetFlip / SetHideZero / SetWarn.
--
-- F-C (2026-11-03): the SPECIFICS block also carries
-- "Item proc timers (experimental)" = `Cooldown.Procs`, the one public face
-- of Forte_Cooldown/Core/Procs.lua. It is the ONLY key of this page the
-- Display does not consume: Forte_Cooldown's own `Procs:_WireSettings`
-- listener is the consumer (the module must work with Forte_Options
-- uninstalled), which is why the key is absent from the Display's KEYMAP by
-- design. Default OFF; the first enable loads the load-on-demand
--   Forte_ItemProcs data add-on.
--
-- OptionsCD (2026-11-03, wave 4 items 2+4): the page now carries the rows of
-- the source's SPECIFICS icon block (`Alpha` :1716 / `AlphaMax` :1717 ->
-- `BarAlpha`/`BarAlphaMax`; `IconTime` :1718; `IconTextColor` :1719 with its
-- [0] gate on `IconTextColorOn`), its SPLASH block (`Splash` :1723,
-- `SplashFactor` :1724) and its TIME RANGE filters (`MinRange`/`MaxRange`/
-- `MinRemaining`/`MaxRemaining` :1729-1732, the NU2 gate on a `<Key>On` key;
-- values 0/3600/0/3600, every gate OFF -- :1826-1829). The labels are the
-- source's strings verbatim (Forte_Cooldown/Localization.lua :118, :122,
-- :124, :140, :161, :163, :175, :177, :180, :182, :185; FWL.TIMER_HIDE in
-- Forte_Core/Localization.lua:526; FWL.SHOW_GLOW :145), and the relabels that
-- came with them: "Hide when not in combat" -> "Hide when out of combat",
-- "Max time" -> "Time scale max (sec)", "Power scale (Loga)" -> "Use power
-- of", "Spark" -> "Show icon Glow". The survey's section ruling stands (the
-- section names and the 5-section layout are ours, docs/research/
-- options-fidelity.md), so the new rows ride Specifics. Every key has a live
-- consumer in Forte_Cooldown/UI/Timeline.lua (SetBarAlpha/SetBarAlphaMax,
-- SetIconTime, SetIconTextColor(On), SetSplashOn/SetSplashFactor, the eight
-- Set<Filter>/Set<Filter>On pair, the filter law of CD_TimeFilterDuration /
-- CD_TimeFilterRemaining :488-495 in D:Update).
--
-- Cosmetics (2026-11-03, wave 6 fix-list item 9): the FRAME SIZING block's
-- IconSize pair (:1760, the shipped default gate-OFF 36 :1805) and the
-- APPEARANCE "Bar text" colour (:1765, default {1,1,1,0.20} :1838) joined
-- the page, at the source's own spots (Sizing rows follow Height, the
-- colour rows ride Frame Appearance). Consumers: Forte_Cooldown/UI/
-- Timeline.lua's SetIconSize/SetIconSizeOn (`_ResizeIconPools` runs the
-- source's `ih = IconSize[0] and IconSize[1] or Height` law :1151/:1364
-- over the slots, the splashes and the pulses; the axis curve, the tags
-- and the segments keep riding Height, :502/:1236 -- the icons grow in
-- place, they do not move) and SetTextColor (the time-tag strings, the
-- source's SetTimeTags :1270/:1289).

ForteXorcist = ForteXorcist or {}
local FX = ForteXorcist
local O = FX.Options

local M = "Cooldown"

-- The 'Icon lanes' picker: stored value -> caption.
local LANE_ITEMS = {
    { value = "up",   label = "Above the bar" },
    { value = "both", label = "Both sides" },
    { value = "down", label = "Below the bar" },
}

FX.Settings:Register(M, {
    -- Basics (the original's BASICS rows, Forte_Cooldown.lua :1704-1708:
    -- Enable, "Flip to vertical", "Flip bar direction", "Auto-hide when no
    -- cooldowns", "Hide when not in combat"; defaults :1808/:1809/:1815/:1816)
    Enable = true,
    Lock = true,
    Vertical = false,
    Flip = false,
    HideZero = false,
    HideCombat = false,
    -- Specifics (PLAN §3.5 + the SPECIFICS row :1714 "Spell on cooldown
    -- Warning", default Warn = true :1821)
    Warn = true,
    Width = 250,
    Height = 24,
    -- The FRAME SIZING block's third row (:1760, the source's NU2 type =
    -- a value plus its `[0]` gate). The shipped gate is OFF
    -- (`IconSize = {[0]=false,36}` :1805): icons ride the bar height
    -- (`ih = s.IconSize[0] and s.IconSize[1] or s.Height` :1151, :1364).
    -- On, icons, glows, splashes and pulses ride IconSize; the axis, the
    -- tags and the segments keep riding Height (:502, :1236).
    IconSizeOn = false,
    IconSize = 36,
    -- A5 icon lanes: where icons that would overlap spread to. "up" = every
    -- lane above the bar (right of a vertical bar), "both" = alternating,
    -- "down" = below. Anything else behaves as "up" (Display:SetLaneSide).
    LaneSide = "up",
    -- The bar alpha RANGE (the SPECIFICS rows :1716 "Minimum bar alpha" and
    -- :1717 "Maximum bar alpha" = the source's `Alpha` :1818 / `AlphaMax`
    -- :1819). Our keys carry the Bar prefix: this module's `Alpha` key is
    -- the header frame's alpha (OP-06), a different law.
    BarAlpha = 0.2,
    BarAlphaMax = 1.0,
    -- The icon text block (SPECIFICS :1718 "Show Icon text" -> `IconTime`
    -- true :1835; :1719 "Icon text color" -> `IconTextColor`
    -- {[0]=false, 1,1,1,1} :1837, the [0] gate on its own key).
    IconTime = true,
    IconTextColorOn = false,
    IconTextColor = { 1.00, 1.00, 1.00, 1.00 },
    -- The SPLASH block (:1723 "Splash ready cooldowns" -> `Splash` true
    -- :1811; :1724 "Splash icon active scale" -> `SplashFactor` 4 :1812, the
    -- row's SetRange(1) floor).
    Splash = true,
    SplashFactor = 4,
    -- Issue #1: ALSO splash the icon when a cooldown first appears (the
    -- cast). Ours; the original splashes only at READY. Default OFF.
    SplashOnCast = false,
    MaxTime = 300,
    PowerScale = 0.33,                 -- Loga
    -- The TIME RANGE filters (:1729-1732, the NU2 rows = a value plus its
    -- `[0]` gate): the values are 0 / 3600 / 0 / 3600 (:1826-1829) and every
    -- gate ships OFF, so a fresh bar shows every cooldown.
    MinRangeOn = false,      MinRange = 0,
    MaxRangeOn = false,      MaxRange = 3600,
    MinRemainingOn = false,  MinRemaining = 0,
    MaxRemainingOn = false,  MaxRemaining = 3600,
    TimeTags = "0 1 10 30 60 120 300 600",
    IgnoreShort = 2.99,                -- Engine.MIN_COOLDOWN
    -- The item/weapon proc ICD windows (Core/Procs.lua). The key is
    -- registered so the store owns the default -- OFF -- per
    -- docs/design-combat-procs.md P-B, so the SPECIFICS row "Item proc timers
    -- (experimental)" (added 2026-11-03, slice F-C) writes it through
    -- FX.Settings:Set like every other key of this page, and so the
    -- Cooldown module's `/fx status` line ("Procs: on/off, N watched")
    -- reports the very state the box drives. The switch is live through
    -- Procs:_WireSettings' listener, and ApplyStoredSettings applies it at
    -- login. Flipping it on loads the load-on-demand Forte_ItemProcs data
    -- add-on (docs/perf.md §4 fix 1), which is the whole reason it is not on
    -- by default.
    Procs = false,
    -- Coloring (Forte_Cooldown.lua :1842-1855, verbatim)
    ColorSpell     = { 1.00, 0.50, 0.00, 1 },
    ColorPowerup   = { 0.00, 0.75, 1.00, 1 },
    ColorItem      = { 1.00, 1.00, 0.00, 1 },
    ColorPotion    = { 0.00, 1.00, 0.00, 1 },
    ColorPet       = { 1.00, 0.00, 0.95, 1 },
    ColorInternal  = { 0.00, 0.60, 0.85, 1 },
    ColorBuff      = { 1.00, 1.00, 1.00, 1 },
    ColorDebuff    = { 1.00, 0.00, 0.00, 1 },
    -- Frame Appearance (BarColor / BgColor / Spark, :1820 + §3.5)
    BarColor = { 1, 1, 1, 0.20 },
    BgColor = { 0, 0, 0, 0.50 },
    -- The APPEARANCE row "Bar text" (:1765, FWL.BAR_TEXT,
    -- Localization.lua:1019), default {1,1,1,0.90} (raised from 0.20, which was
    -- too faint to read): the TIME-TAG text colour (SetTimeTags :1270, :1289).
    TextColor = { 1, 1, 1, 0.90 },
    Spark = true,
    -- Header-bar frame fields (OP-06: scale 0.2..5.0, alpha 0.1..1.0)
    Scale = 1.0,
    Alpha = 1.0,
})

-- Wiring contract (T9, 2026-11-02): every key of this module has a public
-- setter seam on FX.Cooldown.Display -- the listener below routes each
-- change through Display:ApplySettings, which maps the key onto its
-- setter (size/Max/Loga/tags -> geometry rebuild of exactly what moved,
-- colours -> TimelineSkin colors + live slot re-tint, BarColor/BgColor/
-- Spark/Scale/Alpha/Enable/HideCombat/AltTimeFormat/BarFont/BarTexture ->
-- their own seams, IgnoreShort -> Engine.MIN_COOLDOWN + a tracked rebuild).
-- Saved values are applied at login by Display:Init (ApplyStoredSettings)
-- and the OnChange listeners make every edit live. Lock is the exception
-- (m4): the LIVE lock state on the bar is the truth -- SetLocked publishes
-- it into Lock/GlobalLock, and the first page build mirrors the live state
-- INTO the store (never the other way), so the checkboxes, the header icon
-- and /fx lock|unlock can never disagree.
--
-- Display:Init also self-wires these two modules (Forte_Cooldown must work
-- without Forte_Options installed); this listener is the page-side mirror
-- and is idempotent with it.

local function display()
    return FX.Cooldown and FX.Cooldown.Display
end

local function pushLiveLock()
    local d = display()
    if not d or not d.cfg or d.cfg.locked == nil then return end
    local live = d.cfg.locked and true or false
    if FX.Settings:Get(M, "Lock") ~= live then
        FX.Settings:Set(M, "Lock", live)
    end
end

local wired = false
local function ensureWiring()
    if wired then return end
    wired = true
    FX.Settings:OnChange(M, function(key, value)
        local d = display()
        if d and d.ApplySettings then
            d:ApplySettings({ [key] = value })
        end
    end)
    pushLiveLock()
end

O:RegisterPage({
    id = "Cooldown",
    module = M,
    title = "Cooldown Timer",
    colour = O.C.GREEN,
    scaleKey = "Scale",
    alphaKey = "Alpha",
    lockKey = "Lock",
    -- C4: this page drives the timeline bar; its header glyph reads the
    -- bar's LIVE cfg.locked (the m4 publish law), never the store copy.
    lockFrame = display,
    build = function(b)
        ensureWiring()
        -- m4: the checkbox (and the header icon BuildHeader builds after
        -- this) read the STORE, so mirror the live lock state into it on
        -- every page build: /fx unlock then Open("Cooldown") must show an
        -- unchecked Lock box.
        pushLiveLock()
        b.Tips({
            "One timeline: new cooldowns enter at one end and move toward ready.",
            "Unlock the bar and drag it to place it. The position is saved.",
            "Colour squares open the colour picker.",
            "The recycle icon on a section restores that section's defaults.",
        })
        b.Section("Basics", function(s)
            s.CHK({ module = M, key = "Enable", label = "Enable",
                tip = "Show the Cooldown Timer. Off hides the bar live." })
            s.CHK({ module = M, key = "Lock", label = "Lock",
                tip = "Lock the bar against dragging (shared with Global Frame Lock)." })
            -- CD-35 geometry modes, the original's BASICS rows in its order
            -- (labels verbatim: Localization.lua :108-111, :510-511).
            s.CHK({ module = M, key = "Vertical", label = "Flip to vertical",
                tip = "Turn the bar upright: icons run from bottom to top." })
            s.CHK({ module = M, key = "Flip", label = "Flip bar direction",
                tip = "Reverse the direction icons travel along the bar." })
            s.CHK({ module = M, key = "HideZero", label = "Auto-hide when no cooldowns",
                tip = "Hide the bar while nothing is on cooldown. It comes back with the next cooldown." })
            s.CHK({ module = M, key = "HideCombat", label = "Hide when out of combat",
                tip = "Hide the bar whenever you are out of combat." })
            -- Wave I-3c (docs/research/upstream-addons-2026-11-03.md §6 "Test
            -- Mode", ranked row 3): the demo control. An ACTION row -- W.BTN
            -- carries no `key` -- deliberately NOT a checkbox: a W.CHK writes
            -- FX.Settings, and a demo mode is not a player preference. The
            -- sparse-store law of Core/Settings.lua says the store holds the
            -- values that differ from the shipped defaults, i.e. the player's
            -- choices; persisting a demo switch would put a fiction in a
            -- profile. One press fills the cooldown bar, the Secondary Splash
            -- and the Spell Timer with synthetic rows of the player's own
            -- class (Forte_Core/Core/TestMode.lua, the `/fx test` command);
            -- pressing again, a combat start or a logout scrubs every one of
            -- them. The state is session-only, so a `/reload` is always off.
            s.BTN({
                label = "Fill the frames with test data",
                text = "Fill",
                tip = "Demo mode (/fx test): puts made-up entries for your own spells on the cooldown bar, the splash and the Spell Timer so you can place them without a fight. Nothing is saved. Starting combat, logging out or a second press scrubs every test entry. It will not start in combat.",
                enabled = true,
                onPress = function()
                    if FX.TestMode then FX.TestMode:Toggle() end
                end,
            })
        end, {
            module = M,
            keys = { "Enable", "Lock", "Vertical", "Flip", "HideZero",
                "HideCombat" },
            tip = "Master switch, position lock, bar geometry and visibility.",
        })
        b.Section("Size and look", function(s)
            s.NUM({ module = M, key = "Width", label = "Width",
                min = 60, max = 1024, step = 1,
                tip = "Bar width in pixels. The default is 250." })
            s.NUM({ module = M, key = "Height", label = "Height",
                min = 12, max = 128, step = 1,
                tip = "Bar height in pixels. Icons follow it unless you set a custom icon size. The default is 24." })
            -- The FRAME SIZING block's third row (:1760), the NU2 type =
            -- one value editbox plus its `[0]` gate (the gate rides its
            -- own labelled box, the TIME RANGE pair convention). Source:
            -- FWL.ICON_SIZE / FWL.ICON_SIZE_TT (Forte_Cooldown/Localization.lua:173-174);
            -- gate default OFF (Forte_Cooldown.lua :1805, law :1151, :1364).
            s.CHK({ module = M, key = "IconSizeOn",
                label = "Enable custom icon size",
                tip = "Off: icons are as tall as the bar. On: icons use the Icon size below." })
            s.NUM({ module = M, key = "IconSize", label = "Icon size",
                min = 1, max = 256, step = 1,
                tip = "Icon size in pixels when custom icon size is on. It also sizes glows and splashes, but not the time scale. The default is 36." })
            -- A5: where the lanes go when several cooldowns finish
            -- together. SEL maps the stored value to the caption itself
            -- (items = { value, label }), so the store keeps 'up'/'both'/'down'.
            s.SEL({ module = M, key = "LaneSide", label = "Icon lanes",
                pickWidth = 150, items = LANE_ITEMS,
                tip = "When several cooldowns finish together their icons spread into lanes so none hides another. Above keeps the Hunter swing bar below the cooldown bar visible; Both sides uses less height." })
            -- `Alpha`/`AlphaMax` of the source ride the `BarAlpha`/
            -- `BarAlphaMax` keys: this module's `Alpha` key is the header
            -- frame's alpha (OP-06), a different law. Source rows
            -- :1716-1719, defaults :1818/:1819/:1835/:1837.
            s.NUM({ module = M, key = "BarAlpha", label = "Minimum bar alpha",
                min = 0, max = 1, step = 0.05,
                tip = "How visible the longest cooldowns are (0 to 1). The default is 0.2." })
            s.NUM({ module = M, key = "BarAlphaMax", label = "Maximum bar alpha",
                min = 0, max = 1, step = 0.05,
                tip = "How visible the shortest cooldowns are (0 to 1). The default is 1." })
            s.CHK({ module = M, key = "IconTime", label = "Show Icon text",
                tip = "Show the time left on each cooldown icon." })
            s.CHK({ module = M, key = "IconTextColorOn",
                label = "Use custom icon text color",
                tip = "On: icon text uses the colour below. Off: it uses the icon's own colour." })
            s.COL({ module = M, key = "IconTextColor", label = "Icon text color",
                tip = "Colour of the time text on icons. Only used when the custom colour box above is ticked." })
        end, {
            module = M,
            keys = { "Width", "Height", "IconSizeOn", "IconSize", "LaneSide",
                "BarAlpha", "BarAlphaMax",
                "IconTime", "IconTextColorOn", "IconTextColor" },
            tip = "Bar and icon size, how see-through the icons are, and the icon text.",
        })
        b.Section("Ready effects", function(s)
            -- Splash (:1723, default on :1811): the pulse at the bar's
            -- origin (SpawnPulse via D:OnReady). The big movable window is
            -- the Secondary Splash page (Forte_Cooldown/UI/Splash.lua).
            s.CHK({ module = M, key = "Splash", label = "Pulse icon when ready",
                tip = "Pulses the icon at the end of the bar when a cooldown is ready. For the big movable icon, see Secondary Splash." })
            s.CHK({ module = M, key = "SplashOnCast", label = "Pulse icon when cast",
                tip = "Also pulses the icon the moment you cast a spell and it goes on cooldown. Off by default. Needs the ready pulse above." })
            s.NUM({ module = M, key = "SplashFactor", label = "Pulse size (x icon)",
                min = 1, max = 20, step = 0.5,
                tip = "How many times bigger than the icon the pulse grows at its peak. The default is 4." })
            -- Warn (:1714, default on :1821): CastFailed marks a spell that
            -- already has a slot on the bar (buffs and debuffs excluded).
            s.CHK({ module = M, key = "Warn", label = "Highlight on failed cast",
                tip = "When you try to cast a spell that is still on cooldown, its icon on the bar stands out." })
        end, {
            module = M,
            keys = { "Splash", "SplashOnCast", "SplashFactor", "Warn" },
            tip = "The pulse on the bar and the failed-cast highlight.",
        })
        b.Section("Scale", function(s)
            s.NUM({ module = M, key = "MaxTime", label = "Max time on bar (sec)",
                min = 5, max = 3600, step = 10,
                tip = "The longest cooldown the bar shows to scale, in seconds. Longer cooldowns sit at the far end. The default is 300." })
            s.NUM({ module = M, key = "PowerScale", label = "Scale curve (1 = even)",
                min = 0.1, max = 1.0, step = 0.01,
                tip = "Lower values make icons speed up more as they near ready. 1 moves them at an even pace. The default is 0.33." })
            s.STR({ module = M, key = "TimeTags", label = "Custom time tags",
                maxLetters = 64,
                tip = "Seconds where the bar shows a time mark, separated by spaces. The default is 0 1 10 30 60 120 300 600." })
        end, {
            module = M,
            keys = { "MaxTime", "PowerScale", "TimeTags" },
            tip = "How cooldown time is spread along the bar and where the time marks go.",
        })
        b.Section("Filters", function(s)
            -- Each source row is a value plus its [0] gate (Forte_Cooldown.lua
            -- :1729-1732, gates OFF :1826-1829); the page has one row per
            -- key, so the gate gets its own box.
            s.CHK({ module = M, key = "MinRangeOn",
                label = "Enable minimum duration filter",
                tip = "Turns the minimum duration filter on." })
            s.NUM({ module = M, key = "MinRange", label = "Minimum duration",
                min = 0, max = 3600, step = 1,
                tip = "Hide cooldowns whose full length is shorter than this many seconds. Needs its box ticked." })
            s.CHK({ module = M, key = "MaxRangeOn",
                label = "Enable maximum duration filter",
                tip = "Turns the maximum duration filter on." })
            s.NUM({ module = M, key = "MaxRange", label = "Maximum duration",
                min = 0, max = 3600, step = 1,
                tip = "Hide cooldowns whose full length is longer than this many seconds. Needs its box ticked." })
            s.CHK({ module = M, key = "MinRemainingOn",
                label = "Enable minimum remaining filter",
                tip = "Turns the minimum remaining filter on." })
            s.NUM({ module = M, key = "MinRemaining", label = "Minimum remaining",
                min = 0, max = 3600, step = 1,
                tip = "Hide cooldowns with less than this many seconds left. Needs its box ticked." })
            s.CHK({ module = M, key = "MaxRemainingOn",
                label = "Enable maximum remaining filter",
                tip = "Turns the maximum remaining filter on." })
            s.NUM({ module = M, key = "MaxRemaining", label = "Maximum remaining",
                min = 0, max = 3600, step = 1,
                tip = "Hide cooldowns with more than this many seconds left. Needs its box ticked." })
            s.NUM({ module = M, key = "IgnoreShort", label = "Ignore shorter than",
                min = 0, max = 60, step = 0.01,
                tip = "Cooldowns shorter than this many seconds are not tracked. The default is 2.99." })
            -- EXPERIMENTAL (slice F-C): `Cooldown.Procs` is the one switch of
            -- Forte_Cooldown/Core/Procs.lua; its own listener makes the
            -- write live, and the first enable loads Forte_ItemProcs.
            s.CHK({ module = M, key = "Procs",
                label = "Item proc timers (experimental)",
                tip = "Experimental, off by default. Shows the internal cooldown of item and weapon procs on the bar. It can miss procs that happen in combat, and ticking it loads extra proc data." })
        end, {
            module = M,
            keys = { "MinRangeOn", "MinRange", "MaxRangeOn", "MaxRange",
                "MinRemainingOn", "MinRemaining", "MaxRemainingOn",
                "MaxRemaining", "IgnoreShort", "Procs" },
            tip = "Choose which cooldowns the bar shows, plus the experimental item proc timers.",
        })
        b.Section("Coloring", function(s)
            local rows = {
                { key = "ColorSpell", label = "Spell" },
                { key = "ColorPowerup", label = "Powerup" },
                { key = "ColorItem", label = "Item" },
                { key = "ColorPotion", label = "Potion" },
                { key = "ColorPet", label = "Pet" },
                { key = "ColorInternal", label = "Internal" },
                { key = "ColorBuff", label = "Buff" },
                { key = "ColorDebuff", label = "Debuff" },
            }
            for _, row in ipairs(rows) do
                s.COL({ module = M, key = row.key, label = row.label,
                    tip = row.label .. " cooldown colour. Icons, bar segments and text change right away." })
            end
        end, {
            module = M,
            keys = { "ColorSpell", "ColorPowerup", "ColorItem", "ColorPotion",
                "ColorPet", "ColorInternal", "ColorBuff", "ColorDebuff" },
            tip = "Per-category icon/segment colours.",
        })
        b.Section("Frame Appearance", function(s)
            s.COL({ module = M, key = "BarColor", label = "Bar colour",
                tip = "Aluminium bar fill (default white a 0.20). Applied live." })
            s.COL({ module = M, key = "BgColor", label = "Background colour",
                tip = "Bar backdrop (default black a 0.50). Applied live." })
            -- The APPEARANCE block's third row (:1765), label verbatim
            -- FWL.BAR_TEXT "Bar text" (Forte_Core/Localization.lua:1019).
            s.COL({ module = M, key = "TextColor", label = "Bar text",
                tip = "Colour of the time marks on the bar. Changes apply right away." })
            s.CHK({ module = M, key = "Spark", label = "Show icon Glow",
                tip = "Shows a glow around icons, splashes and ready pulses in the bar's colour." })
        end, {
            module = M, keys = { "BarColor", "BgColor", "TextColor",
                "Spark" },
            tip = "Bar fill, backdrop and spark.",
        })
    end,
})
