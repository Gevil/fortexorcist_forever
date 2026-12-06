-- Forte_Options/UI/Window.lua
-- The one options window in the original's shape (docs/refs/options-panel.png
-- is the visual law; PLAN §3.6, Phase 6; spec §8.1 OP-09..OP-11):
--
--   [ ForteXorcist v<ver> by Xus - <player>-<realm>          X ]
--   [ <Hunter: name x> ]                                      profile tabs
--   [ gear lock   <PAGE TITLE>            scale alpha refresh ] module header
--   [ scrollable content: Some Tips / sections / option rows            ]
--   [ module index: 4 columns of colour-coded buttons                   ]
--
-- Public surface:
--   FX.Options:Toggle() / :Open(pageId) / :Close() / :IsOpen()
--   FX.Options:SetPage(pageId)
--   FX.Options:RegisterPage(def)            (Pages/*.lua, load time)
--   /fx options and /fx config -> Toggle (FX.RegisterSlash seam).
-- ESC closes: the window's global frame name is pushed into UISpecialFrames
-- (UIParentPanelManager.CloseSpecialWindows hides every shown entry).
-- Position is remembered in FX.db.optionsPos after every drag.
--
-- Everything the geometry tests assert lives in O.C below.

ForteXorcist = ForteXorcist or {}
local FX = ForteXorcist
FX.Options = FX.Options or {}
local O = FX.Options
ForteXorcist.Options = O   -- the documented alias (ForteXorcist.Options:Open)
local W = O.Widgets
local WC = W.C

-- ------------------------------------------------------------- constants --
O.C = {
    WIN_W = 780, WIN_H = 650,
    TITLE_H = 26, TABS_H = 22, HEAD_H = WC.HEAD_H,
    PAD = 10,
    PANEL_BG = { 0.07, 0.08, 0.13, 0.90 },  -- dark navy body (defect 6)
    TITLE_BG = { 0.10, 0.11, 0.20, 1 },    -- title strip fill
    BORDER_TINT = { 0.75, 0.75, 0.80, 0.9 },
    ACCENT_RED = { 0.77, 0.12, 0.23, 1 },
    TAB_GOLD = { 1, 0.82, 0, 1 },

    INDEX_COLS = 4,
    -- The page-tile strip: short tiles (caption beside the colour chip).
    INDEX_CELL_H = 22, INDEX_GAP = 4,
    INDEX_LABEL_FS = 10,

    HEAD_SCALE_RANGE = { 0.2, 5.0 },   -- OP-06 clamps
    HEAD_ALPHA_RANGE = { 0.1, 1.0 },

    -- Profile tabs (RefreshProfileTabs): the row under the title bar.
    TAB_INSET = 4,          -- tab height = TABS_H - 2 * TAB_INSET
    TAB_PAD = 5,            -- gap between tabs
    TAB_TEXT_PAD = 14,      -- caption padding inside a tab
    TAB_MIN_W = 40,
    MAX_TABS = 6,           -- more profiles -> a "..." tab onto the page

    WHEEL_STEP = 40,
    -- AnimateScroll (Advanced page): the eased wheel ride, px per second.
    SCROLL_ANIM_SPEED = 900,

    -- scroll indication (2026-11-01 defect pass): a 6px track on the
    -- viewport's right edge + an Aluminium thumb (UpdateScrollbar).
    SCROLL_W = 6,
    SCROLL_THUMB_W = 4,
    SCROLL_THUMB_MIN = 16,
    SCROLL_TRACK = { 0.04, 0.05, 0.08, 0.4 },   -- dark, alpha 0.4
    SCROLL_THUMB = { 0.72, 0.73, 0.78, 0.8 },   -- Aluminium tint, alpha 0.8

    -- Module index palette (module identity colours, spec §3.6 header tints)
    SLATE = { 0.35, 0.38, 0.55 },
    GREEN = { 0.15, 0.55, 0.30 },
    BROWN = { 0.65, 0.40, 0.10 },
    PURPLE = { 0.50, 0.25, 0.75 },
    BLUE = { 0.20, 0.35, 0.70 },
    RED = { 0.70, 0.15, 0.15 },
    GREY = { 0.45, 0.45, 0.48 },
}
local C = O.C

O.pages = O.pages or {}     -- [id] = def
O.PAGE_ORDER = O.PAGE_ORDER or {}

--- One switch of the Advanced page (`Pages/Advanced.lua`), read live. The
--- page file owns the defaults; `missing` is the shipped behaviour for a
--- session in which it is not registered.
local function advancedFlag(key, missing)
    local st = FX.Settings
    if not st or not st.IsRegistered or not st:IsRegistered("Advanced") then
        return missing
    end
    local v = st:Get("Advanced", key)
    if v == nil then return missing end
    return v and true or false
end

-- ---------------------------------------------------- section expand law --
--- The Advanced page's ExpandSubcats / LoadExpandSubcats pair
--- (`Forte_Core/Options.lua:5589-5590`, defaults `ExpandSubcats = false`,
--- `LoadExpandSubcats = true` at Forte_Core.lua:2530-2531). With `Expand
--- all` off a fresh page opens with its sections folded, "except from the
--- 'Basics'" (the option's own words, Localization.lua:501); `Load expanded`
--- is the memory of the sections the player folded himself, kept in the
--- lazily-created `FX.db.optionsExpanded` row (the `optionsPos` idiom).
local function expandMemory()
    if FX.db then
        FX.db.optionsExpanded = FX.db.optionsExpanded or {}
        return FX.db.optionsExpanded
    end
    O._expandFallback = O._expandFallback or {}
    return O._expandFallback
end

--- Record a manual fold. `Load expanded` off = the fold is this session's
--- only (the built page keeps it, a rebuilt page falls back to `Expand
--- all`).
function O:RememberCollapse(pageId, title, collapsed)
    if not advancedFlag("LoadExpandSubcats", true) then return end
    local mem = expandMemory()
    local per = mem[pageId]
    -- m1 (CodeReview6): the tree's DB law is shape-before-read ("no reader
    -- can crash on shape", Core/Database.lua Guard): a hand-edited/legacy
    -- scalar at a page's slot must not raise inside the fold memory.
    if type(per) ~= "table" then per = nil end
    if not per then per = {} ; mem[pageId] = per end
    per[title] = collapsed and true or false
end

--- The state one section of a FRESH page build starts in.
function O:StartCollapsed(pageId, title, isFirst, isTips)
    if advancedFlag("LoadExpandSubcats", true) then
        local per = expandMemory()[pageId]
        -- m1 (CodeReview6): shape-before-read -- a scalar at the page's
        -- slot (a hand-edited/legacy SavedVars file) must not raise on
        -- indexing inside the page build.
        if type(per) ~= "table" then per = nil end
        local v = per and per[title]
        if v ~= nil then return v and true or false end
    end
    -- 'Some Tips' is help text, not settings: it always starts folded
    -- ('Expand all' does not open it); a saved state (above) still wins.
    if isTips then return true end
    if advancedFlag("ExpandSubcats", true) then return false end
    -- Expand all off: every section but the first real one (and 'Basics')
    -- starts folded.
    return not (isFirst or title == "Basics")
end

--- The full module index, in display order. A tile with a `class` belongs
--- to that class's tools and only shows for that class (VisibleIndex).
--- Only pages a Pages/*.lua file registered are live; the other visible
--- tiles render dimmed.
O.INDEX = O.INDEX or {
    { id = "General",      label = "General Options",    colour = C.SLATE },
    { id = "SpellTimer",   label = "Spell Timer",        colour = C.BROWN },
    { id = "Cooldown",     label = "Cooldown Timer",     colour = C.GREEN },
    { id = "Splash",       label = "Secondary Splash",   colour = C.GREEN },
    { id = "Soulstone",    label = "Soulstone Tracker",  colour = C.PURPLE, class = "WARLOCK" },
    { id = "ShardSpy",     label = "Shard Spy",          colour = C.PURPLE, class = "WARLOCK" },
    { id = "Healthstone",  label = "Healthstone Spy",    colour = C.GREEN,  class = "WARLOCK" },
    { id = "Summon",       label = "Summon Assistant",   colour = C.PURPLE, class = "WARLOCK" },
    { id = "ShardManager", label = "Shard Manager",      colour = C.PURPLE, class = "WARLOCK" },
    { id = "RaidMsg",      label = "Party/Raid Messages", colour = C.BLUE },
    { id = "SelfMsg",      label = "Self Messages",      colour = C.BLUE },
    { id = "Sound",        label = "Sound",              colour = C.BLUE },
    { id = "TalentSpy",    label = "Talent Spy",         colour = C.RED,    class = "WARLOCK" },
    -- Forte_Hunter registers the id "Hunter" page (Pages/Hunter.lua) with
    -- this same BROWN header tint.
    { id = "Hunter",       label = "Hunter Tools",       colour = C.BROWN,  class = "HUNTER" },
    { id = "Advanced",     label = "Advanced Options",   colour = C.SLATE },
    { id = "About",        label = "About",              colour = C.GREY },
}

--- Pages/*.lua entry point (load-time data only). def =
--- { id, title, colour, module, scaleKey, alphaKey, lockKey, lockFrame,
---   build }
--- lockKey pages MUST also hand lockFrame: a function returning the live
--- frame whose cfg.locked is the truth for THIS page (BuildHeader); the
--- store read is only the fallback for a page whose module has no frame.
function O:RegisterPage(def)
    self.pages[def.id] = def
    -- A page registered after the shell was built lights its index cell
    -- (the cell law lives in RefreshIndexCells).
    self:RefreshIndexCells()
    for i = 1, #self.PAGE_ORDER do
        if self.PAGE_ORDER[i] == def.id then return end
    end
    self.PAGE_ORDER[#self.PAGE_ORDER + 1] = def.id
end

-- -------------------------------------------------------------- geometry --
-- WoW anchor law: with TOP/BOTTOM point pairs the y offset is UP-POSITIVE
-- (SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -h) moves the child h px DOWN;
-- SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, m) insets m px from the
-- bottom edge). Every TOPLEFT stack below therefore uses NEGATIVE y.

--- The player's class token: the login capture, else a live read.
function O:PlayerClass()
    if type(FX._playerClass) == "string" then return FX._playerClass end
    if type(UnitClass) == "function" then
        local ok, _, classFile = pcall(UnitClass, "player")
        if ok and type(classFile) == "string" then return classFile end
    end
    return nil
end

--- Does the tile `entry` apply to this player? A class tile shows for its
--- class; while the class is unknown it shows only when its page is
--- registered. The one class gate: the tile strip and the Advanced page's
--- class-specific rows both ask it.
function O:EntryApplies(entry)
    if not entry.class then return true end
    local cls = self:PlayerClass()
    if cls then return cls == entry.class end
    return self.pages[entry.id] ~= nil
end

--- Same question by tile id (false for an unknown id).
function O:IndexIdApplies(id)
    for _, entry in ipairs(O.INDEX) do
        if entry.id == id then return self:EntryApplies(entry) end
    end
    return false
end

--- The indices (into O.INDEX) of the tiles that apply to this player, in
--- order.
function O:VisibleIndex()
    local out = {}
    for i, entry in ipairs(O.INDEX) do
        if self:EntryApplies(entry) then out[#out + 1] = i end
    end
    return out
end

--- Height of the tile strip for `n` tiles (default: the visible ones).
local function indexHeight(n)
    n = n or #O:VisibleIndex()
    local rows = math.ceil(n / C.INDEX_COLS)
    return rows * C.INDEX_CELL_H + (rows + 1) * C.INDEX_GAP
end
O.indexHeight = indexHeight

--- The module-index frame's vertical inset from the window bottom edge.
C.INSET_BOTTOM = 8
C.INDEX_CLEAR = 6      -- gap kept between scroll content and the grid

--- The content viewport box, in window-local (y-from-top) coordinates.
function O:getContentBox()
    local top = C.TITLE_H + C.TABS_H + C.HEAD_H + 2
    -- bottom inset = grid's bottom inset + grid height + clearance gap:
    -- the scroll area ENDS ABOVE the tile strip, whatever its height.
    local bottom = C.INSET_BOTTOM + indexHeight() + C.INDEX_CLEAR
    return C.PAD, top, C.WIN_W - 2 * C.PAD,
        C.WIN_H - top - bottom
end

-- ------------------------------------------------------------------ open --
local DEFAULT_POS = { point = "CENTER", relPoint = "CENTER", x = 0, y = 0 }

local function posStore()
    if FX.db then
        FX.db.optionsPos = FX.db.optionsPos or {}
        return FX.db.optionsPos
    end
    O._posFallback = O._posFallback or {}
    return O._posFallback
end

function O:SavePosition(f)
    f = f or self.window
    if not f then return end
    local point, _, relPoint, x, y = f:GetPoint()
    if not point then return end
    local p = posStore()
    p.point, p.relPoint, p.x, p.y = point, relPoint, x, y
    self.pos = p
end

function O:ApplyPosition()
    local w = self.window
    if not w then return end
    local p = posStore()
    local d = DEFAULT_POS
    w:ClearAllPoints()
    w:SetPoint(p.point or d.point, UIParent, p.relPoint or d.relPoint,
        p.x or d.x, p.y or d.y)
end

--- Build the shell once: panel frame, title bar, profile tab row, header
--- slot, content viewport, module index. Called from Open.
function O:Build()
    if self.window then return self.window end
    local fontFile = W.validateFont()
    self.fontFile = fontFile

    local f = CreateFrame("Frame", "ForteXorcistOptionsWindow", UIParent,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(C.WIN_W, C.WIN_H)
    if f.SetBackdrop then
        f:SetBackdrop({
            bgFile = "Interface\\AddOns\\Forte_Core\\Textures\\Background",
            edgeFile = "Interface\\AddOns\\Forte_Core\\Textures\\Border",
            tile = false, tileSize = 32, edgeSize = 8,
            insets = { left = 0, right = 0, top = 0, bottom = 0 },
        })
        f:SetBackdropColor(C.PANEL_BG[1], C.PANEL_BG[2], C.PANEL_BG[3], C.PANEL_BG[4])
        f:SetBackdropBorderColor(C.BORDER_TINT[1], C.BORDER_TINT[2],
            C.BORDER_TINT[3], C.BORDER_TINT[4])
    end
    f:SetClampedToScreen(true)
    -- DIALOG strata: at the default MEDIUM other addons' frames drew over the
    -- window (live 2026-11-06). Set before any child exists so they follow.
    f:SetFrameStrata("DIALOG")

    -- ---- title bar ----------------------------------------------------
    -- A real 26px strip at the very top of the window (defect 4): dark
    -- fill, gold centred title, close X at the strip's right end.
    local TEX = "Interface\\AddOns\\Forte_Core\\Textures\\"
    local titleBar = CreateFrame("Frame", nil, f)
    titleBar:SetSize(C.WIN_W - 16, C.TITLE_H)
    titleBar:SetPoint("TOPLEFT", f, "TOPLEFT", 8, 0)
    local strip = titleBar:CreateTexture(nil, "BACKGROUND")
    strip:SetTexture(TEX .. "Aluminium")
    strip:SetPoint("TOPLEFT", titleBar, "TOPLEFT", 0, 0)
    strip:SetPoint("BOTTOMRIGHT", titleBar, "BOTTOMRIGHT", 0, 0)
    strip:SetVertexColor(C.TITLE_BG[1], C.TITLE_BG[2], C.TITLE_BG[3],
        C.TITLE_BG[4])
    -- The title carries the player's name and, as a DISPLAY LABEL, the
    -- connection's realm: GetRealmName is the documented global
    -- (ConnectionDocumentation.lua:68), GetServerName is not in the Forever
    -- catalog (uiforever flags it missing) — and it is a CONNECTION label
    -- only: a character is its first+last name, the label moves between
    -- logins, so it is never part of the profile key (FX.DB.CharacterKey,
    -- docs/research/upstream-api-2026-11-03.md §2).
    -- K9 m3 (code-review-9 MINOR 3): the fallback read is
    -- SecretWhenUnitIdentityRestricted -- raise-prone -- so it rides a
    -- pcall like the name reads of Database.lua: a raise (a client under
    -- RestrictedActions on this player-initiated Open path) costs the
    -- NAME, not the window: nil = no name, the "?" below.
    local selfName = (FX.Identity and FX.Identity.SelfName())
    if selfName == nil and type(UnitName) == "function" then
        local okName, bare = pcall(UnitName, "player")
        if okName then selfName = bare end
    end
    local name = FX.Compat.PlainOrNil(selfName) or "?"
    local realm = ""
    if GetRealmName then
        local ok, r = pcall(GetRealmName)
        if ok and type(r) == "string" then realm = r end
    end
    local who = (realm ~= "") and (name .. "-" .. realm) or name
    local title = W.fontString(titleBar, "GameFontHighlightSmall",
        string.format("ForteXorcist v%s by Xus - %s", FX.CONST.VERSION, who), C.TAB_GOLD)
    title:SetJustifyH("CENTER")
    title:SetPoint("CENTER", titleBar, "CENTER", 0, 0)
    self.titleFS, self.titleBar = title, titleBar

    -- The title bar is the drag handle (Timeline's RegisterForDrag law).
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    titleBar:SetScript("OnDragStart", function() f:StartMoving() end)
    titleBar:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        self:SavePosition(f)
    end)
    f:SetMovable(true)

    -- Close button: the red x (common-icon-redx, CharacterCreate idiom).
    local close = CreateFrame("Button", nil, f)
    close:SetSize(18, 18)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -4)
    close:SetFrameLevel(f:GetFrameLevel() + 50)   -- above every sibling strip
    close:EnableMouse(true)
    close:RegisterForClicks("LeftButtonUp")
    local closeText = W.fontString(close, "GameFontHighlightSmall",
        W.glyph("common-icon-redx", WC.GLYPH_CLOSE), C.ACCENT_RED)
    closeText:SetPoint("CENTER", close, "CENTER", 0, 0)
    close.glyphText = closeText
    close:SetScript("OnClick", function() self:Close() end)
    W.attachTip(close, "Close the options window")
    self.closeBtn = close

    -- ---- profile tabs row (FX.Profiles: one tab per profile) ----------
    -- The original's profile switcher is exactly here: the tab row of the
    -- General category (Forte_Core/Options.lua:4849-4901 builds one tab per
    -- root.Data entry from the tab_actions handed to SetMainCategory at
    -- :5535, select/delete/rename/create at :5454-5469). Same place, same
    -- job: the active profile is gold, a tab click switches live, and the
    -- first tab opens the Profiles page (create/delete/reset live there --
    -- the original's tab popups, Options.lua:5471-5500).
    local tabs = CreateFrame("Frame", nil, f)
    tabs:SetSize(C.WIN_W - 16, C.TABS_H)
    tabs:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -C.TITLE_H)
    self.tabs = tabs
    self:RefreshProfileTabs()

    -- ---- content viewport + scrollable child --------------------------
    local vpX, vpY, vpW, vpH = self:getContentBox()
    local viewport = CreateFrame("Frame", nil, f)
    viewport:SetSize(vpW, vpH)
    viewport:SetPoint("TOPLEFT", f, "TOPLEFT", vpX, -vpY)
    viewport:SetClipsChildren(true)
    viewport:EnableMouse(true)
    local content = CreateFrame("Frame", nil, viewport)
    content:SetWidth(vpW)
    content:SetPoint("TOPLEFT", viewport, "TOPLEFT", 0, 0)
    self._scroll = 0
    viewport:SetScript("OnMouseWheel", function(_, delta)
        self:Scroll(delta * C.WHEEL_STEP)
    end)
    self.viewport, self.content = viewport, content

    -- ---- scroll indication ---------------------------------------------
    -- A 6px dark track pinned to the viewport's right edge; the thumb's
    -- height is the viewport's share of the content height (min 16px) and
    -- its top offset follows the scroll offset. UpdateScrollbar hides the
    -- whole bar whenever the page fits (defect: no scroll indication).
    local sbTrack = CreateFrame("Frame", "ForteXorcistOptionsScrollTrack", f)
    sbTrack:SetSize(C.SCROLL_W, vpH)
    sbTrack:SetPoint("TOPRIGHT", viewport, "TOPRIGHT", 0, 0)
    local sbArt = sbTrack:CreateTexture(nil, "BACKGROUND")
    sbArt:SetPoint("TOPLEFT", sbTrack, "TOPLEFT", 0, 0)
    sbArt:SetPoint("BOTTOMRIGHT", sbTrack, "BOTTOMRIGHT", 0, 0)
    sbArt:SetTexture(TEX .. "Aluminium")
    sbArt:SetVertexColor(C.SCROLL_TRACK[1], C.SCROLL_TRACK[2],
        C.SCROLL_TRACK[3], C.SCROLL_TRACK[4])
    local sbThumb = CreateFrame("Frame", "ForteXorcistOptionsScrollThumb", sbTrack)
    sbThumb:SetSize(C.SCROLL_THUMB_W, C.SCROLL_THUMB_MIN)
    sbThumb:SetPoint("TOPLEFT", sbTrack, "TOPLEFT",
        (C.SCROLL_W - C.SCROLL_THUMB_W) / 2, 0)
    local thArt = sbThumb:CreateTexture(nil, "BACKGROUND")
    thArt:SetPoint("TOPLEFT", sbThumb, "TOPLEFT", 0, 0)
    thArt:SetPoint("BOTTOMRIGHT", sbThumb, "BOTTOMRIGHT", 0, 0)
    thArt:SetTexture(TEX .. "Aluminium")
    thArt:SetVertexColor(C.SCROLL_THUMB[1], C.SCROLL_THUMB[2],
        C.SCROLL_THUMB[3], C.SCROLL_THUMB[4])
    sbThumb:Hide()
    sbTrack:Hide()
    self.scrollTrack, self.scrollThumb = sbTrack, sbThumb

    -- ---- module index --------------------------------------------------
    self:BuildIndex(f)

    -- ESC closes (UIParentPanelManager.CloseSpecialWindows contract: array
    -- entries are GLOBAL FRAME NAMES, hidden via _G[name]:Hide()). The sim's
    -- native table is a proxy; tInsert on it is inert, direct indexing works.
    if type(UISpecialFrames) == "table" then
        local name = "ForteXorcistOptionsWindow"
        local present = false
        for i = 1, #UISpecialFrames do
            if UISpecialFrames[i] == name then present = true break end
        end
        if not present then
            UISpecialFrames[#UISpecialFrames + 1] = name
        end
        self.inSpecialFrames = true
    end

    self:ApplyPosition()
    self.window = f
    return f
end

--- The cell law, applied to every cell of the built grid: a cell is ENABLED
--- with its page's OnClick exactly while a page of its id is registered
--- (from any addon's Pages/*.lua), and dimmed with the 'not built yet'
--- tooltip while it is not. RegisterPage calls this, so a page that
--- registers AFTER the window was built lights its cell with no rebuild --
--- Forte_Hunter registers at PLAYER_LOGIN (its chunk may load before
--- Forte_Options'), which is exactly the case a build-time snapshot misses.
function O:RefreshIndexCells()
    local btns = self.indexButtons
    if not btns then return end
    for i, entry in ipairs(O.INDEX) do
        local btn = btns[i]
        if btn then
            local built = self.pages[entry.id] ~= nil
            btn.built = built
            btn:SetScript("OnClick", built
                and function() self:SetPage(entry.id) end or nil)
            if built then
                btn:Enable()
                btn.art:SetAlpha(1)
                btn.chip:SetAlpha(1)
                btn.label:SetTextColor(WC.GOLD[1], WC.GOLD[2], WC.GOLD[3],
                    WC.GOLD[4])
            else
                btn:Disable()
                btn.art:SetAlpha(0.45)
                btn.chip:SetAlpha(0.45)
                btn.label:SetTextColor(0.6, 0.52, 0.2, 1)
            end
            W.attachTip(btn, built and ("Open the " .. entry.label .. " page")
                or "Not available yet", entry.label)
        end
    end
    self:LayoutIndex()
end

--- Place the tiles that apply, reflowed with no holes (the others are
--- hidden), size the strip to them and give the freed height to the
--- content viewport (its bottom edge is the strip's top edge minus the
--- clearance).
function O:LayoutIndex()
    local idx = self.indexFrame
    if not idx or not self.indexButtons then return end
    local vis = self:VisibleIndex()
    idx:SetHeight(indexHeight(#vis))
    local cellW = (idx:GetWidth() - (C.INDEX_COLS + 1) * C.INDEX_GAP) / C.INDEX_COLS
    self.visibleTiles = {}
    local shown = {}
    for slotN, i in ipairs(vis) do
        local btn = self.indexButtons[i]
        local col = (slotN - 1) % C.INDEX_COLS
        local row = math.floor((slotN - 1) / C.INDEX_COLS)
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", idx, "TOPLEFT",
            C.INDEX_GAP + col * (cellW + C.INDEX_GAP),
            -(C.INDEX_GAP + row * (C.INDEX_CELL_H + C.INDEX_GAP)))
        btn:Show()
        shown[i] = true
        self.visibleTiles[#self.visibleTiles + 1] = btn
    end
    for i, btn in ipairs(self.indexButtons) do
        if not shown[i] then btn:Hide() end
    end
    -- The freed height goes to the page area.
    if self.viewport then
        local _, _, vpW, vpH = self:getContentBox()
        if self.viewport:GetHeight() ~= vpH then
            self.viewport:SetSize(vpW, vpH)
            if self.scrollTrack then self.scrollTrack:SetHeight(vpH) end
            local page = self.pagesBuilt and self.pagesBuilt[self.pageId]
            if page then self:LayoutPage(page) end
        end
    end
end

--- The tile strip: 4 columns of short colour-coded buttons (colour chip +
--- gold caption on a module-tinted Aluminium bar), one button per O.INDEX
--- entry; LayoutIndex shows the ones that apply. Enabled state per
--- RefreshIndexCells (built = the page is registered).
function O:BuildIndex(f)
    local idx = CreateFrame("Frame", nil, f)
    idx:SetSize(C.WIN_W - 16, indexHeight())
    idx:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 8, C.INSET_BOTTOM)
    self.indexFrame = idx
    self.indexButtons = {}

    local cellW = (idx:GetWidth() - (C.INDEX_COLS + 1) * C.INDEX_GAP) / C.INDEX_COLS
    local TEX = "Interface\\AddOns\\Forte_Core\\Textures\\"
    for i, entry in ipairs(O.INDEX) do
        local btn = CreateFrame("Button", nil, idx)
        btn:SetSize(cellW, C.INDEX_CELL_H)
        local art = btn:CreateTexture(nil, "BACKGROUND")
        art:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
        art:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
        art:SetTexture(TEX .. "Aluminium")
        local c = entry.colour
        art:SetVertexColor(c[1] * 0.75, c[2] * 0.75, c[3] * 0.75, 0.95)
        local chip = btn:CreateTexture(nil, "ARTWORK")
        chip:SetTexture(TEX .. "Aluminium")
        chip:SetSize(12, 12)
        chip:SetPoint("LEFT", btn, "LEFT", 6, 0)
        chip:SetVertexColor(c[1], c[2], c[3], 1)
        local label = W.fontString(btn, "GameFontHighlightSmall", entry.label, WC.GOLD)
        label:SetJustifyH("CENTER")
        label:SetPoint("CENTER", btn, "CENTER", 6, 0)
        btn.pageId = entry.id
        btn.art, btn.chip, btn.label = art, chip, label
        self.indexButtons[i] = btn
    end
    self:RefreshIndexCells()
end

-- --------------------------------------------------------------- profiles --
--- The late-measure callback (Compat.WhenFontLoaded): tabs sized while the font
--- was pending are rebuilt from a real measure.
function O._onFontLoaded()
    if O.window then O:RefreshProfileTabs() end
end

--- One tab in the row under the title bar: Aluminium art, gold (active) or
--- grey (inactive) caption, its own OnClick and tooltip. Rebuilt by
--- RefreshProfileTabs (a handful of frames, on profile changes only).
function O:MakeTab(parent, text, active, onClick, tip)
    local tab = CreateFrame("Button", nil, parent)
    local art = tab:CreateTexture(nil, "BACKGROUND")
    art:SetPoint("TOPLEFT", tab, "TOPLEFT", 0, 0)
    art:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", 0, 0)
    art:SetTexture("Interface\\AddOns\\Forte_Core\\Textures\\Aluminium")
    local caption = W.fontString(tab, "GameFontHighlightSmall", text,
        active and C.TAB_GOLD or C.GREY)
    caption:SetJustifyH("CENTER")
    caption:SetPoint("CENTER", tab, "CENTER", 0, 0)
    local w = (caption.GetUnboundedStringWidth
        and caption:GetUnboundedStringWidth()) or 60
    if FX.Compat.TextWidthPending(w, text) then
        -- The shipped font has not rendered yet (PLAN §11.12): width reads 0.
        -- Use the fallback width now and lay the tab row out again once the
        -- file has rendered (one shared callback, idempotent).
        w = 60
        FX.Compat.WhenFontLoaded(WC.FONT_FILE, O._onFontLoaded)
    end
    tab:SetSize(math.max(C.TAB_MIN_W, w + C.TAB_TEXT_PAD), C.TABS_H - 2 * C.TAB_INSET)
    art:SetVertexColor(active and 0.30 or 0.13, active and 0.30 or 0.14,
        active and 0.52 or 0.22, 0.95)
    tab:SetScript("OnClick", onClick)
    W.attachTip(tab, tip, text)
    tab.art, tab.caption = art, caption
    return tab
end

--- The profile tab row: `Profiles` (opens the page) + one tab per profile
--- name, the active one gold. A tab click switches profiles LIVE
--- (FX.Profiles.Select -> Settings:Set -> every consumer). Profiles past
--- C.MAX_TABS collapse into a `...` tab onto the page (the row is one line
--- of 22px; the page is the full list).
function O:RefreshProfileTabs()
    local row = self.tabs
    if not row then return end
    for _, tab in ipairs(self.profileTabs or {}) do tab:Hide() end
    self.profileTabs = {}
    local P = FX.Profiles
    local x = 0
    local function place(tab)
        tab:ClearAllPoints()
        tab:SetPoint("TOPLEFT", row, "TOPLEFT", x, -C.TAB_INSET)
        x = x + tab:GetWidth() + C.TAB_PAD
        self.profileTabs[#self.profileTabs + 1] = tab
    end
    local function openPage() self:Open("Profiles") self:SetPage("Profiles") end
    place(self:MakeTab(row, "Profiles", self.pageId == "Profiles", openPage,
        "Profiles: which settings this character uses, and the resets."))
    local names = (P and P.List()) or {}
    local active = P and P.Active()
    for i, name in ipairs(names) do
        if i > C.MAX_TABS then
            place(self:MakeTab(row, "...", self.pageId == "Profiles", openPage,
                string.format("%d profiles: the rest are on the Profiles page",
                    #names)))
            break
        end
        local isActive = name == active
        -- The account-wide profile's key is its name; the tab says what it is.
        local shown = (P and P.DisplayName) and P.DisplayName(name) or name
        local tab = self:MakeTab(row, shown, isActive, function()
            if P and not isActive then
                P.Select(name)
                self:OnProfileChanged()
            end
        end, isActive and "the profile this character is using"
            or "use this profile (applies immediately)")
        tab.profile = name
        place(tab)
    end
end

--- Everything the window has built that shows a setting, re-read from the
--- store: the widgets of every built page, the header scale/alpha boxes and
--- the tab row. The pages' own OnChange wiring already moved the live
--- modules; this moves the window.
function O:RefreshAllPages()
    if self.pagesBuilt then
        for _, page in pairs(self.pagesBuilt) do self:RefreshPage(page) end
    end
    if self.header and self.header.refreshLock then
        self.header.refreshLock()
    end
end

--- The one profile-change hook (a tab click, the page's Use buttons).
function O:OnProfileChanged()
    self:RefreshAllPages()
    self:RefreshProfileTabs()
end

--- Drop a built page so the next SetPage runs its build again. The Profiles
--- page calls it after a create/delete/switch: its rows are the list of
--- profiles, which no widget refresh can re-shape. The dropped page's frame
--- stays hidden (no frame teardown on Forever); a page rebuilds once per
--- change, which is the rate of a player clicking.
function O:InvalidatePage(pageId)
    local built = self.pagesBuilt
    if not built then return end
    local page = built[pageId]
    if not page then return end
    page.frame:Hide()
    built[pageId] = nil
end

-- ------------------------------------------------------------- page glue --
--- The page builder passed to a page's build(b): owns the vertical cursor
--- over the page frame and the section bookkeeping.
local function newBuilder(o, page)
    local vpW = o.viewport:GetWidth()
    local b = {
        page = page, o = o, y = 0, width = vpW,
        gutter = 6, sectionGap = 8, rowGap = WC.ROW_GAP,
    }

    local function place(frame, h)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", page.frame, "TOPLEFT", 0, -b.y)
        b.y = b.y + h + b.rowGap
    end
    b.place = place

    --- The page-opening "Some Tips" section: 3-4 help lines (s.TEXT law).
    --- It starts folded (StartCollapsed) and is not counted as the page's
    --- first section.
    function b.Tips(lines)
        return b.Section("Some Tips", function(s)
            for _, line in ipairs(lines) do s.TEXT(line) end
        end, { tips = true })
    end

    --- Section(title, fillFn, opts). fillFn adds rows through s.CHK/...
    function b.Section(title, fillFn, opts)
        opts = opts or {}
        b.sectionIndex = (b.sectionIndex or 0) + 1
        local isTips = opts.tips or title == "Some Tips"
        if not isTips then b.realIndex = (b.realIndex or 0) + 1 end
        -- The Advanced page's ExpandSubcats / LoadExpandSubcats pair: a
        -- section with no state of this build yet starts where those two
        -- say (the law is in O:StartCollapsed).
        if page.collapsed[title] == nil then
            page.collapsed[title] = o:StartCollapsed(page.id, title,
                (not isTips) and b.realIndex == 1, isTips and true or false)
        end
        local pad, y0, w = 0, b.y, b.width
        local secFrame = CreateFrame("Frame", nil, page.frame)
        secFrame:SetWidth(w)

        local bar = W.SECTION(secFrame, {
            title = title, width = w,
            collapsed = page.collapsed[title],
            tip = opts.tip,
            onToggle = function(collapsed)
                page.collapsed[title] = collapsed
                o:RememberCollapse(page.id, title, collapsed)
                o:LayoutPage(page)
            end,
            onResetAll = (opts.module and opts.keys) and function()
                for _, k in ipairs(opts.keys) do
                    FX.Settings:Reset(opts.module, k)
                end
                o:RefreshPage(page)
            end or nil,
        })

        local content = CreateFrame("Frame", nil, secFrame)
        -- Polish pass defect 4: the bar and its content box are the SAME
        -- width (bar.width == content width); the rows keep their 12px
        -- visual inset as an inner offset, not a narrower content box.
        -- Rows begin BELOW the 22px section bar: at offset 0 every row 0
        -- sat on the bar and all sections overprinted (defect 1 pass).
        content:SetWidth(w)
        content:SetPoint("TOPLEFT", secFrame, "TOPLEFT", 0, -WC.SECTION_H)
        local INSET = 12

        local sec = {
            frame = secFrame, bar = bar, content = content, title = title,
            widgets = {}, collapsed = bar.collapsed, lines = {},
        }

        -- Row cursor inside the section content. Two columns (the
        -- original's shape): col 1 stacks at x = 0, col 2 at x = half
        -- width, each advancing its OWN y so every row anchors strictly
        -- below the previous row of its column (the old shared cursor
        -- reset col 2 to y 0 and overprinted it, defect 1).
        local colW = (content:GetWidth() - 2 * INSET - b.gutter) / 2
        local colX = { INSET, INSET + colW + b.gutter }
        local colY = { 0, 0 }
        local nextCol = 1
        local rowStep = WC.ROW_H + b.rowGap

        local function slot()
            local col = nextCol
            nextCol = (col == 1) and 2 or 1
            local y = colY[col]
            colY[col] = y + rowStep
            return colX[col], y, colW
        end

        local function cursorBottom()
            return math.max(colY[1], colY[2])
        end

        local function fullRow()
            local y = cursorBottom()
            colY[1], colY[2] = y + rowStep, y + rowStep
            return INSET, y, content:GetWidth() - 2 * INSET
        end

        local function addWidget(kind, spec)
            -- STR and INFO rows span the full row width (polish pass
            -- defect 3): their value region needs the whole width
            -- between the 38% label column and the recycle zone, which a
            -- 2-column cell cannot give (span > 1 = full-row law). The
            -- SEL picker rides the same law: its value is a path and its
            -- popup anchors under the value button.
            if (kind == "STR" or kind == "INFO" or kind == "SEL")
                and not spec.span then
                spec.span = 2
            end
            local x, y, w
            if spec.span and spec.span > 1 then x, y, w = fullRow()
            else x, y, w = slot() end
            -- The row frames are laid out by the column cursor: stamp the
            -- slot width so the row is not 0px wide (controls were pinned
            -- to a zero-width row's right edge = the label, defect 5).
            spec.width = spec.width or w
            local widget = W[kind](content, spec)
            widget.row:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
            sec.widgets[#sec.widgets + 1] = widget
            return widget
        end

        local s = {}
        for _, kind in ipairs({ "CHK", "NUM", "SLD", "COL", "STR", "INFO",
            "BTN", "SEL" }) do
            s[kind] = function(spec) return addWidget(kind, spec) end
        end
        --- Full-width help line (Tips law): plain left text inside the
        --- section's inner inset.
        function s.TEXT(text)
            local y = cursorBottom()
            local lineW = content:GetWidth() - 2 * INSET
            local line = W.TIPS_LINE(content, text, lineW)
            -- A wrapped tip advances the cursor by its own height.
            local step = math.max(rowStep, line:GetHeight() + b.rowGap)
            colY[1], colY[2] = y + step, y + step
            line:SetPoint("TOPLEFT", content, "TOPLEFT", INSET, -y)
            sec.lines[#sec.lines + 1] = line
            return line
        end
        fillFn(s)

        local contentH = cursorBottom()
        content:SetHeight(math.max(contentH, 1))
        local totalH = WC.SECTION_H + (bar.collapsed and 0 or contentH)
        secFrame:SetHeight(math.max(totalH, WC.SECTION_H))
        sec.contentH = contentH
        secFrame:SetPoint("TOPLEFT", page.frame, "TOPLEFT", 0, -y0)
        b.y = y0 + totalH + b.sectionGap
        page.sections[#page.sections + 1] = sec
        return sec
    end

    function b.TipRow(text)
        local line = W.TIPS_LINE(page.frame, text, b.width)
        place(line, line:GetHeight())
    end

    return b
end

--- Build (once) and show a page; rebuild the header for it.
function O:SetPage(pageId)
    local def = self.pages[pageId]
    if not def then return end
    if not self.window then return end
    self.pageId = pageId

    if not self.pagesBuilt then self.pagesBuilt = {} end
    local page = self.pagesBuilt[pageId]
    if not page then
        page = {
            id = pageId, def = def, collapsed = {},
            frame = CreateFrame("Frame", nil, self.content),
            sections = {},
        }
        page.frame:SetWidth(self.content:GetWidth())
        page.frame:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, 0)
        local b = newBuilder(self, page)
        def.build(b)
        page.contentH = b.y
        page.frame:SetHeight(math.max(b.y, 1))
        self.pagesBuilt[pageId] = page
    end
    for id, p in pairs(self.pagesBuilt) do
        if id == pageId then p.frame:Show() else p.frame:Hide() end
    end
    self:LayoutPage(page)
    self:BuildHeader(def)
    -- The tab row carries the page state (the `Profiles` opener is gold on
    -- that page), and the first Open builds the shell before the page is
    -- known: the row is redrawn with every page change.
    self:RefreshProfileTabs()
    self:StopScrollAnim()
    self._scroll = 0
    self:ApplyScroll()
end

--- Show/hide section content after a collapse and recompute the content
--- height the wheel scrolls through.
function O:LayoutPage(page)
    local total = 0
    for _, sec in ipairs(page.sections) do
        sec.bar.collapsed = page.collapsed[sec.title] and true or false
        sec.bar:repaint()
        if sec.bar.collapsed then
            sec.content:Hide()
            sec.frame:SetHeight(WC.SECTION_H)
        else
            sec.content:Show()
            sec.frame:SetHeight(WC.SECTION_H + sec.contentH)
        end
        total = total + sec.frame:GetHeight() + 8
    end
    self.contentHeight = total
    self.content:SetHeight(math.max(total, self.viewport:GetHeight()))
    -- Restack the section frames top-down (positions depend on collapses).
    local y = 0
    for _, sec in ipairs(page.sections) do
        sec.frame:ClearAllPoints()
        sec.frame:SetPoint("TOPLEFT", page.frame, "TOPLEFT", 0, -y)
        y = y + sec.frame:GetHeight() + 8
    end
    page.frame:SetHeight(math.max(y, 1))
    self:ApplyScroll()
end

function O:RefreshPage(page)
    for _, sec in ipairs(page.sections) do
        for _, widget in ipairs(sec.widgets) do
            widget.refresh()
        end
    end
    local h = self.header
    if h then
        if h.scale then h.scale.refresh() end
        if h.alpha then h.alpha.refresh() end
    end
end

--- The per-page module header bar (module-tinted, gear/lock left, title
--- centre, scale/alpha + category recycle right).
function O:BuildHeader(def)
    if self.header and self.header.bar then self.header.bar:Hide() end
    local head = W.HEADER(self.window, {
        title = def.title,
        barName = "ForteXorcistOptionsHeaderBar",
        colour = def.colour,
        width = C.WIN_W - 16,
        lockTip = def.lockKey and "Click to lock/unlock module frames"
            or "module frames are not movable from here",
        onLock = def.lockKey and function()
            FX.Settings:Set(def.module, def.lockKey,
                not FX.Settings:Get(def.module, def.lockKey))
        end or nil,
        onResetAll = function()
            FX.Settings:Reset(def.module)
            self:RefreshPage(self.pagesBuilt[self.pageId])
        end,
        scaleSpec = def.scaleKey and {
            module = def.module, key = def.scaleKey, label = "scale",
            name = "ForteXorcistOptionsHeaderScale",
            width = 96, numWidth = 48,
            min = C.HEAD_SCALE_RANGE[1], max = C.HEAD_SCALE_RANGE[2], step = 0.1,
            tip = "Frame scale (" .. C.HEAD_SCALE_RANGE[1] .. ".."
                .. C.HEAD_SCALE_RANGE[2] .. ")",
        } or nil,
        alphaSpec = def.alphaKey and {
            module = def.module, key = def.alphaKey, label = "alpha",
            name = "ForteXorcistOptionsHeaderAlpha",
            width = 96, numWidth = 48,
            min = C.HEAD_ALPHA_RANGE[1], max = C.HEAD_ALPHA_RANGE[2], step = 0.05,
            tip = "Frame alpha (" .. C.HEAD_ALPHA_RANGE[1] .. ".."
                .. C.HEAD_ALPHA_RANGE[2] .. ")",
        } or nil,
    })
    head.bar:SetPoint("TOPLEFT", self.window, "TOPLEFT", 8,
        -(C.TITLE_H + C.TABS_H))
    head.bar:SetSize(C.WIN_W - 16, C.HEAD_H)
    self.header = head
    -- m4/C4: the icon reads the LIVE lock state of the frame THIS page's
    -- module owns. The page HANDS that frame through def.lockFrame (a
    -- resolver -- Pages/*.lua know which frame their module drives: the
    -- Cooldown/General pages FX.Cooldown.Display, the Hunter page
    -- FX.Hunter.Swing, the SpellTimer page FX.Timer.Display, each Warlock
    -- page its own plate), so a page added later follows the law with no
    -- edit here. The n4 family showed the hard-coded branch is the defect:
    -- the "Hunter / everything-else -> FX.Cooldown.Display" test encoded
    -- the 2026-11-01 module world, so the pages added since (SpellTimer,
    -- the four Warlock plates, CodeReview3 C4) read the *Cooldown bar's*
    -- lock and re-opened the exact n4 divergence -- a locked bar painted a
    -- locked glyph over an unlocked, draggable plate. The store is the
    -- fallback for a page whose module has no live frame.
    local locked
    if def.lockKey then
        local frame
        if type(def.lockFrame) == "function" then
            frame = def.lockFrame()
        end
        if frame and frame.cfg and frame.cfg.locked ~= nil then
            locked = frame.cfg.locked
        else
            locked = FX.Settings:Get(def.module, def.lockKey)
        end
    end
    head.setLockedVisual(locked and true or false)

    -- The lock icon tracks the setting. The listener is registered once per
    -- module (page switches rebuild the header; the listener resolves the
    -- live header through self.header).
    if def.lockKey then
        self._lockWired = self._lockWired or {}
        if not self._lockWired[def.module] then
            self._lockWired[def.module] = true
            local module, lockKey = def.module, def.lockKey
            FX.Settings:OnChange(module, function(key, value)
                local h = self.header
                if key == lockKey and h and h.setLockedVisual then
                    h.setLockedVisual(not not value)
                end
            end)
        end
    end
end

-- ---------------------------------------------------------------- scroll --
--- `AnimateScroll` (`Forte_Core/Options.lua:5590`, default false at
--- Forte_Core.lua:2477): the wheel target is eased to instead of jumped to.
function O:AnimateScrollOn()
    return advancedFlag("AnimateScroll", false)
end

function O:StopScrollAnim()
    self._scrollAnim = nil
    self._scrollTarget = nil
    if self.window then self.window:SetScript("OnUpdate", nil) end
end

function O:StartScrollAnim()
    local f = self.window
    if not f or self._scrollAnim then return end
    self._scrollAnim = true
    f:SetScript("OnUpdate", function(_, elapsed)
        self:StepScrollAnim(elapsed)
    end)
end

--- One easing step toward `_scrollTarget` (C.SCROLL_ANIM_SPEED px/s); the
--- driver script is dropped the moment the target is reached, so an idle
--- window runs no per-frame work.
function O:StepScrollAnim(elapsed)
    local target = self._scrollTarget
    if target == nil then return self:StopScrollAnim() end
    local cur = self._scroll or 0
    local step = (tonumber(elapsed) or 0.04) * C.SCROLL_ANIM_SPEED
    if step < 1 then step = 1 end
    local d = target - cur
    if math.abs(d) <= step then
        self._scroll = target
        self:ApplyScroll()
        return self:StopScrollAnim()
    end
    self._scroll = cur + (d > 0 and step or -step)
    self:ApplyScroll()
end

function O:Scroll(delta)
    if not self.content then return end
    local maxScroll = math.max(0, self.contentHeight - self.viewport:GetHeight())
    local from = self._scrollTarget or self._scroll or 0
    local target = math.max(0, math.min(maxScroll, from - delta))
    if not self:AnimateScrollOn() then
        self:StopScrollAnim()
        self._scroll = target
        self:ApplyScroll()
        return
    end
    self._scrollTarget = target
    self:StartScrollAnim()
end

function O:ApplyScroll()
    if not self.content then return end
    self.content:ClearAllPoints()
    -- Positive y offset moves UP in WoW anchors: scrolling reveals content
    -- below by moving the scroll child up by the scroll amount.
    self.content:SetPoint("TOPLEFT", self.viewport, "TOPLEFT",
        0, self._scroll or 0)
    self:UpdateScrollbar()
end

--- Track visible iff the content overflows the viewport. Thumb height =
--- viewportH/contentH x trackH (min C.SCROLL_THUMB_MIN); top offset =
--- scroll/maxScroll of the free span, so the thumb sits flush with the
--- track top at offset 0 and with the track bottom at max offset.
function O:UpdateScrollbar()
    local tr, th = self.scrollTrack, self.scrollThumb
    if not tr then return end
    local vpH = self.viewport:GetHeight()
    local contentH = self.contentHeight or 0
    local trackH = tr:GetHeight()
    local maxScroll = contentH - vpH
    if maxScroll <= 0 then
        tr:Hide()
        th:Hide()   -- the sim's IsShown does not read the parent chain
        return
    end
    tr:Show()
    local h = vpH / contentH * trackH
    if h < C.SCROLL_THUMB_MIN then h = C.SCROLL_THUMB_MIN end
    th:SetHeight(h)
    local frac = (self._scroll or 0) / maxScroll
    th:ClearAllPoints()
    th:SetPoint("TOPLEFT", tr, "TOPLEFT",
        (C.SCROLL_W - C.SCROLL_THUMB_W) / 2, -frac * (trackH - h))
    th:Show()
end

-- --------------------------------------------------------------- open/close --
function O:Open(pageId)
    self:Build()
    self.window:Show()
    self:SetPage(pageId or self.pageId or "General")
    self:ApplyPosition()
end

function O:Close()
    if not self.window then return end
    self:SavePosition()
    -- m3 (CodeReview6): closing mid-ride must retire the wheel driver --
    -- the hidden-frame-carries-no-ticker law the splash is tested to
    -- (test_splash.lua) and the AnimateScroll test asserts at the target;
    -- SetPage stops it, Close stopped leaving it ticking.
    self:StopScrollAnim()
    self.window:Hide()
end

function O:Toggle(pageId)
    if self:IsOpen() then self:Close() else self:Open(pageId) end
end

function O:IsOpen()
    return self.window ~= nil and self.window:IsShown()
end

-- ------------------------------------------------------------- slash seam --
-- /fx options and /fx config toggle the window (FX.RegisterSlash lands in
-- Forte_Core/Core/Init.lua). Registered at load time; Forte_Core is a hard
-- dependency, so the seam exists before this chunk runs.
FX.RegisterSlash("options", function() O:Toggle() end)
FX.RegisterSlash("config", function() O:Toggle() end)
FX.RegisterSlash("opt", function() O:Toggle() end)
