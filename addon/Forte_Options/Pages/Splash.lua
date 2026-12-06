-- Forte_Options/Pages/Splash.lua
-- The Secondary Splash page -- the id ("Splash") the window index grid
-- lights for the "Secondary Splash" cell (O.INDEX, UI/Window.lua). The
-- module it drives is Forte_Cooldown/UI/Splash.lua (FX.Cooldown.Splash),
-- the original's own instance + option tree
-- (/tmp/fxref/Forte_Cooldown/Forte_Cooldown.lua :1770-1780,
-- FW.InstanceDefault.Splash :1868-1874; the SplashMax cap is spec CD-28).
--
-- Wiring contract (the Pages/Cooldown.lua shape): every key of this
-- module has a public setter seam on FX.Cooldown.Splash; the listener
-- below routes each change through its ApplySettings. Splash.lua also
-- self-wires from its Init (Forte_Cooldown works with Forte_Options not
-- installed); this listener is the page-side mirror and idempotent with
-- it. Saved values are applied at login by the module's
-- ApplyStoredSettings.
--
-- Lock follows the Forte_Cooldown m4 rule: the LIVE lock state of the
-- splash frame publishes into Splash.Lock (never the other way), and
-- /fx lock|unlock moves the frame through the Cooldown.Lock /
-- GlobalLock mirror built into UI/Splash.lua -- so the checkbox, the
-- header lock icon and the slash all agree.
--
-- OptionsCD (2026-11-03, wave 4 item 2): the three rows the source's SPLASH2
-- block (:1776-1780) carries are now the source's own strings -- "Enable
-- Secondary Splash icon" (FWL.CD_SPLASH3, Localization.lua:126), "Splash icon
-- active scale" (FWL.CD_SPLASH2, :124), "Show icon Glow" (FWL.SHOW_GLOW,
-- :145). "Lock" (the m4 header law) and "Max simultaneous" (spec CD-28) are
-- the project's own rows; the source has no key of the SPLASH2 block this
-- page does not already carry.

ForteXorcist = ForteXorcist or {}
local FX = ForteXorcist
local O = FX.Options

local M = "Splash"

FX.Settings:Register(M, {
    -- Basics. Off by default: the original's InstanceDefault.Splash
    -- Enable = false (Forte_Cooldown.lua :1869).
    Enable = false,
    Lock = true,
    -- The bell + the cap (Forte_Cooldown.lua :1870 SecondSplashMax, the
    -- bell's peak multiplier; SplashMax cap CD-28).
    SecondSplashMax = 4,
    SplashMax = 8,
    SplashGlow = true,            -- :1871
    -- Frame Appearance (the :1872 alpha / :1873 scale pair).
    Alpha = 0.7,
    Scale = 2,
})

local function splash()
    return FX.Cooldown and FX.Cooldown.Splash
end

local function pushLiveLock()
    local d = splash()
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
        local d = splash()
        if d and d.ApplySettings then
            d:ApplySettings({ [key] = value })
        end
    end)
    pushLiveLock()
end

O:RegisterPage({
    id = "Splash",
    module = M,
    title = "Secondary Splash",
    colour = O.C.GREEN,
    lockKey = "Lock",
    -- C4: the page drives the splash window; its header glyph reads the
    -- frame's LIVE cfg.locked (the m4 publish law), never the store copy.
    lockFrame = splash,
    build = function(b)
        ensureWiring()
        -- m4: mirror the live lock state into the store right before the
        -- checkbox and the header icon read it.
        pushLiveLock()
        b.Tips({
            "Off by default. When a cooldown is ready its icon grows, then shrinks, over one second.",
            "Unlock the icon and drag it to place it. While unlocked it shows a placeholder.",
            "/fx lock and /fx unlock move it together with the Cooldown bar.",
            "The recycle icon on a section restores that section's defaults.",
        })
        b.Section("Basics", function(s)
            s.CHK({ module = M, key = "Enable", label = "Big splash icon (movable)",
                tip = "Shows a big icon you can place anywhere when a cooldown is ready. For the small pulse on the bar, see the Cooldown page." })
            s.CHK({ module = M, key = "Lock", label = "Lock",
                tip = "Lock the splash icon so it cannot be dragged. It follows /fx lock and Global Frame Lock." })
        end, {
            module = M, keys = { "Enable", "Lock" },
            tip = "Master switch and position lock.",
        })
        b.Section("Splash Curve", function(s)
            s.NUM({ module = M, key = "SecondSplashMax", label = "Big splash peak size",
                min = 0.1, max = 20, step = 0.1,
                tip = "How big the splash icon grows at its peak, as a multiple of a 32 pixel icon. The default is 4." })
            s.NUM({ module = M, key = "SplashMax", label = "Max splashes at once",
                min = 1, max = 16, step = 1,
                tip = "Extra splashes beyond this number are skipped. The default is 8." })
            s.CHK({ module = M, key = "SplashGlow", label = "Show icon Glow",
                tip = "Show a glow around the splash icon in the bar's colour." })
        end, {
            module = M,
            keys = { "SecondSplashMax", "SplashMax", "SplashGlow" },
            tip = "How big the splash grows, how many can show at once, and the glow. Every splash lasts one second.",
        })
        b.Section("Frame Appearance", function(s)
            s.NUM({ module = M, key = "Alpha", label = "Alpha",
                min = 0.05, max = 1, step = 0.05,
                tip = "How see-through the splash icon is. The default is 0.7." })
            s.NUM({ module = M, key = "Scale", label = "Scale",
                min = 0.5, max = 8, step = 0.1,
                tip = "Resting icon size as a multiple of a 32 pixel icon. The default is 2." })
        end, {
            module = M, keys = { "Alpha", "Scale" },
            tip = "Window alpha and the base icon scale.",
        })
    end,
})
