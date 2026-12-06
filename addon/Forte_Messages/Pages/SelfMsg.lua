-- addon/Forte_Messages/Pages/SelfMsg.lua
-- The Self Messages page: it lights the `SelfMsg` index cell
-- (Forte_Options/UI/Window.lua O.INDEX -- the id is the cell's id, and the
-- cell law is RegisterPage -> RefreshIndexCells, Window.lua:339-350). The
-- module's defaults live HERE (the Forte_Timer/Pages/Timer.lua law: the
-- page file is the defaults home, and the module reads the same table, so
-- page and consumer can not drift).
--
-- The rows: per event (cooldown-ready pop / timer expiry) an enable, the
-- chat-line switch, the colour, the text template, and the on-screen banner
-- switches with their duration. The chat line is the original's Self
-- Messages shape ("They are shown in your 'default' chat frame",
-- /tmp/fxref/Forte_Core/Localization.lua:279; FW:Show is Forte_Core.lua:559
-- -- see Core/Channel.lua); the banner rows are labelled NEW (the original
-- ships no on-screen self-message frame -- the search and the ruling are in
-- Core/Channel.lua and UI/Banner.lua).
--
-- Load-order law (Forte_Hunter/Pages/Hunter.lua:20-27,
-- Forte_Timer/Pages/Timer.lua:14-19): NOTHING on FX.Settings / FX.Options is
-- touched at file load; the registration is one idempotent function the
-- module runs at PLAYER_LOGIN.

ForteXorcist = ForteXorcist or {}
local FX = ForteXorcist

FX.Messages = FX.Messages or {}
FX.Messages.Pages = FX.Messages.Pages or {}
local P = FX.Messages.Pages

local M = "SelfMsg"

P.DEFAULTS = P.DEFAULTS or {}
P.DEFAULTS[M] = {
    -- The cooldown-ready pop (the FX_COOLDOWN_READY event). E1 (review 4,
    -- the manager ruling of 2026-11-02): Forte_Cooldown's pop prints NOTHING
    -- at a pop -- the source's pop loop prints nothing (its "is ready in"
    -- trio is the bar-icon click readout, Forte_Core.lua:2188 +
    -- Forte_Cooldown.lua:911,1128). This row is therefore THE ready chat
    -- line (the templated, coloured, original-shaped one), opt-in: the
    -- shipped build is silent at a pop until the owner ticks it.
    ReadyEnable = true,
    ReadyChat = false,
    ReadyColor = { 1.00, 1.00, 0.00, 1.00 },
        -- Read yColor: {1.00, 1.00, 0.00} (Forte_Soulstone.lua:651) -- the
        -- original's "you are ready" message colour.
    ReadyText = ">> %s is ready <<",
        -- CooldownLeft ">> %s is ready in %s <<" (Forte_Core.lua:2527) at
        -- the ready moment (the Forever event fires AT the pop, the
        -- original announced a second BEFORE it -- docs/messages-sounds.md).
    ReadyBanner = false,      -- NEW (UI/Banner.lua); opt-in.
    ReadySeconds = 3,
    -- The timer expiry (the FX_TIMER_EXPIRED event). The ORIGINAL has no
    -- per-expiry message (its warning is the fade rows, RaidMsg's CC
    -- sections -- Forte_Timer.lua:1049-1056); these rows are the NEW opt-in
    -- half, default off, kept for the FX_TIMER_EXPIRED bus seam.
    ExpireEnable = false,
    ExpireChat = true,
    ExpireColor = { 1.00, 0.00, 1.00, 1.00 },
        -- SoulstoneMsgColor {[0]=true, 1.00, 0.00, 1.00}
        -- (Forte_Soulstone.lua:672) -- the original's expire-message colour.
    ExpireText = ">> %s on %s is fading <<",
        -- TimeLeft ">> %s on %s is fading in %s <<" (Forte_Core.lua:2525).
    ExpireNoTargetText = ">> %s is fading <<",
        -- TimeLeftNoTarg (Forte_Core.lua:2526), the no-target row.
    ExpireBanner = false,     -- NEW; opt-in.
    ExpireSeconds = 3,
}

P.WIDGET_TIPS = P.WIDGET_TIPS or {}
local TIPS = {}
P.WIDGET_TIPS[M] = TIPS
TIPS.ReadyEnable = "Show a message when one of your cooldowns is ready."
TIPS.ReadyChat = "Print the message in your chat window. It is off by "
    .. "default, so you see nothing until you tick it."
TIPS.ReadyColor = "The colour of the chat line."
TIPS.ReadyText = "The message text. %%s is replaced by the spell name."
TIPS.ReadyBanner = "Also flash the message in the middle of the screen."
TIPS.ReadySeconds = "How long the on-screen banner stays up."
TIPS.ExpireEnable = "Show a message when a timer runs out. Off until you "
    .. "tick it."
TIPS.ExpireChat = "Print the message in your chat window."
TIPS.ExpireColor = "The colour of the chat line."
TIPS.ExpireText = "The message text. The first %%s is the spell, the "
    .. "second the target."
TIPS.ExpireNoTargetText = "The message text used when the timer has no "
    .. "target. %%s is the spell."
TIPS.ExpireBanner = "Also flash the message in the middle of the screen."
TIPS.ExpireSeconds = "How long the on-screen banner stays up."

function P.RegisterSelfMsgPage()
    local O = FX.Options
    if not O or not O.pages or not FX.Settings then return false end
    if not O.pages[M] then
        FX.Settings:Register(M, P.DEFAULTS[M])
        O:RegisterPage({
            id = M,
            module = M,
            title = "Self Messages",
            colour = O.C.BLUE,
            build = function(b)
                b.Tips({
                    "Self messages are only for you. They print in your chat window and can also flash on screen.",
                    "A cooldown getting ready and a timer running out each have their own switch, colour and text.",
                    "The banner stays on screen for the seconds you set. Chat lines just scroll away.",
                    "Messages to your party or raid are on the Party/Raid page.",
                })
                b.Section("Cooldown Ready", function(s)
                    s.CHK({ module = M, key = "ReadyEnable",
                        label = "Message when a cooldown is ready",
                        tip = TIPS.ReadyEnable })
                    s.CHK({ module = M, key = "ReadyChat",
                        label = "Chat line", tip = TIPS.ReadyChat })
                    s.COL({ module = M, key = "ReadyColor",
                        label = "Chat colour", tip = TIPS.ReadyColor })
                    s.STR({ module = M, key = "ReadyText",
                        label = "Text", tip = TIPS.ReadyText })
                    s.CHK({ module = M, key = "ReadyBanner",
                        label = "On-screen banner",
                        tip = TIPS.ReadyBanner })
                    s.NUM({ module = M, key = "ReadySeconds",
                        label = "Banner seconds", min = 0.5, max = 10,
                        step = 0.5, tip = TIPS.ReadySeconds })
                end, {
                    module = M,
                    keys = { "ReadyEnable", "ReadyChat", "ReadyColor",
                        "ReadyText", "ReadyBanner", "ReadySeconds" },
                    tip = "What you see when one of your cooldowns pops.",
                })
                b.Section("Timer Expiry", function(s)
                    s.CHK({ module = M, key = "ExpireEnable",
                        label = "Message when a timer expires",
                        tip = TIPS.ExpireEnable })
                    s.CHK({ module = M, key = "ExpireChat",
                        label = "Chat line", tip = TIPS.ExpireChat })
                    s.COL({ module = M, key = "ExpireColor",
                        label = "Chat colour", tip = TIPS.ExpireColor })
                    s.STR({ module = M, key = "ExpireText",
                        label = "Text", tip = TIPS.ExpireText })
                    s.STR({ module = M, key = "ExpireNoTargetText",
                        label = "Text (no target)",
                        tip = TIPS.ExpireNoTargetText })
                    s.CHK({ module = M, key = "ExpireBanner",
                        label = "On-screen banner",
                        tip = TIPS.ExpireBanner })
                    s.NUM({ module = M, key = "ExpireSeconds",
                        label = "Banner seconds", min = 0.5, max = 10,
                        step = 0.5, tip = TIPS.ExpireSeconds })
                end, {
                    module = M,
                    keys = { "ExpireEnable", "ExpireChat", "ExpireColor",
                        "ExpireText", "ExpireNoTargetText", "ExpireBanner",
                        "ExpireSeconds" },
                    tip = "What you see when a Spell Timer row ends.",
                })
            end,
        })
    end
    return FX.Options.pages[M] ~= nil
end
