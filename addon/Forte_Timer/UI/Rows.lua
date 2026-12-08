-- addon/Forte_Timer/UI/Rows.lua
-- FX.Timer.Display: the Spell Timer's row stack, the Classic look. This file
-- is FORKED FROM the dormant seed `addon/Forte_Cooldown/UI/Rows.lua` (the
-- Phase-4 Spell-Timer seed, its own header said so; PLAN §3.6,
-- docs/refs/ref4.png) with the deltas D1-D15 of docs/design-spell-timer.md
-- §5.1 applied. The seed was a copy source only: it never entered the
-- Cooldown TOC, and it is DELETED (2026-11-02) -- this file is the one live
-- row renderer. The seed's structure is
-- kept because it is right for this engine: the row IS its bar, the pools grow
-- and never shrink, every style setter is dirty-checked (the pass runs at
-- 25 Hz), position + lock persist, and its `FX.Cooldown.Display` alias is NOT
-- resurrected -- this file registers `FX.Timer.Display` and nothing else.
--
-- The geometry, with its `Forte_Timer.lua` anchors (design §1.1/§1.2/§5.1):
--   bar 250x14, the icon OUTSIDE the bar (the source's own comment at :1860),
--   bar width = Width - Height - 1 = 235, the icon a 14x14 Button with a 1 px
--   gap, TOPRIGHT->bar TOPLEFT,-1,0 + BOTTOMRIGHT->bar BOTTOMLEFT,-1,0
--   (:1862-1870); x-inset Height+1+Backdrop[6] = 18 (:2322); group width =
--   Width + Backdrop[6]*2 = 256 (:1938); backdrop edge = 3 (:3417, the value
--   that differs from the Cooldown seed's 5); LabelHeight 18 (:3344),
--   SpacingHeight 2 (:3345), Space 2 (:3364); growth UPWARD from the frame's
--   BOTTOM (Expand, :2320-2332, default :3321); row alpha: target/failed rows
--   full, everything else NormalAlpha 0.50 (:2340-2344, :3366); the row
--   background `Interface\PaperDollInfoFrame\UI-Character-Skills-Bar`
--   (:1727) tinted by ColorVal's alpha (:2368); the bar fill Aluminium
--   (Forte_Core.lua:2488); the icon base `Textures\ST` cropped
--   0.133/0.867 (:1692-1694); sparks `Spark`/`Spark2` (:1712, :1690); URW Gothic
--   11 (FX.CLASSIC_FONT, the owner's font ruling PLAN:399-402) replacing the
--   original's bundled GOTHIC 11 (Forte_Core.lua:2509).
--
-- The fill direction is NOT "fixed" (§5.3): the fill is LEFT-anchored and
-- shrinks from the RIGHT -- `SetValue(v)` maps to the bar's 0..1 value, and a
-- StatusBar crops exactly that way; the time text rides the same left edge, so
-- the countdown reads at the shrinking edge. That is the FX look.
--
-- It is a PURE RENDERER: it never reads a unit/aura/cooldown API. It draws the
-- link array `FX.Timer.Rows:Sorted` produced (which points into
-- `FX.Timer.Rows.rows`), plus the numbers in `options`/`skin`. Every setter is
-- dirty-checked; the pools only grow (acquire/hide, never destroy); the
-- per-tick path allocates nothing (PLAN §3.4).
--
-- THE KEY LAW (docs/perf.md §4 fix 2 + 3, the Timeline's own discipline). Every
-- dirty key is a NUMBER: the colour triples compare component-wise, the size
-- and anchor keys compare the layout numbers, and a text is rebuilt only when
-- the identity of its SHOWN value changes (`timeKey` for the time column, the
-- row's own name inputs for the name column). Geometry is touched on a layout
-- change only -- a group box, a bar, a header and the static tick marks keep
-- their anchoring across ticks; the bar spark is the one element that must
-- move every tick and it does.
--
-- Lock/position: its OWN anchor frame (`ForteXorcistTimerAnchor`) and its OWN
-- saved table (FX.db.timer.display) -- the Cooldown Timer owns its anchor
-- (delta D15). `/fx lock|unlock` reaches it through the FX.Settings mirroring
-- in Module.lua; the title is the "you can drag this" affordance and shows only
-- while unlocked.
--
-- Growth direction (PLAN §11.8): `options.expand` nil/true = UP (the stack
-- cascades up from the anchor's BOTTOMLEFT), false = DOWN (from its TOPLEFT,
-- group 1 on top, rows top-first). The anchor frame is resized to the whole
-- stack, so it is pinned by the first-slot corner (cfg.corner/x/y, see
-- D:ApplyPosition): adding bars never moves that corner. The corner is the
-- first BAR's bottom (up) / top (down) edge, so bar 1 never moves with the
-- group label (going down the label sits above the pin, outside the box).

ForteXorcist = ForteXorcist or {}
local FX = ForteXorcist
FX.Timer = FX.Timer or {}

local D = {}
FX.Timer.Display = D

--- The COUNTED SEAMS: how many times per pass the layout and the texts were
--- actually APPLIED. They are the proof of the key law above, asserted by
--- Forte_Timer/tests/test_perf_gates.lua (a steady pass must apply zero
--- anchoring, zero geometry, zero texts; a layout change must move them; the
--- spark must move every pass), in the same pattern
--- `Forte_Timer/Core/Reconcile.lua`'s `counts.reads` is for the aura law.
--- Incremented at the apply sites only, so they cost an add per applied
--- setter, never per inspected row.
D.counts = { anchorGroup = 0, anchorRow = 0, anchorLabel = 0,
    anchorTicks = 0, sizeGroup = 0, geometry = 0, timeText = 0,
    nameText = 0, spark = 0, motionPass = 0, motionRows = 0 }

local Laws = FX.Timer.Laws
local Rows = FX.Timer.Rows
local counts = D.counts

-- ------------------------------------------------------- the display keys --
--- The identity of the DISPLAYED time string for `Laws.TimeText` -- the
--- Timeline's law (`Forte_Cooldown/UI/Timeline.lua:312-320`): one whole second
--- for the `m:ss` / `Nh/Nm/Ns` branches, one rounded tenth for the `%.1f`
--- branch. The render pass compares THIS, so `string.format` + `SetText` run
--- only when the shown number changes (docs/perf.md §4 fix 2), not every tick.
--- A key may therefore change more often than the text (a tenth step in the
--- m:ss band never happens; the alt band keys per second, which is finer than
--- its `h`/`m`/`s` steps) -- never less often, which is the only direction a
--- stale label can come from. The `+ 2` keeps every numeric key clear of the
--- two constant-text sentinels, so a row whose `total` arrives later, or whose
--- state crosses REMOVE, repaints.
local TIMEKEY_GONE = -2      -- state > REMOVE: the constant "gone"
local TIMEKEY_EMPTY = -1     -- total == 0: the constant ""
local function timeKey(remaining, total, state, alt)
    if state > Laws.REMOVE then return TIMEKEY_GONE end
    if total == 0 then return TIMEKEY_EMPTY end
    local shown = remaining > 0 and remaining or 0
    if alt or shown >= 60 then return math.floor(shown) + 2 end
    return math.floor(shown * 10 + 0.5) + 2
end

--- The `Laws.NameText` options carrier. One table for the whole module,
--- refilled in full by `NameFor` before every call: the name text is built at
--- most once per row per layout change, so the literal this replaces (one
--- table per row per tick, docs/perf.md §2) is the only thing lost.
local nameOpts = {}

-- ------------------------------------------------------------------- font --
--- The font law (PLAN §11.12): the file is kept unless SetFont RAISES on it
--- (FX.Compat.FontUsable); nil when it raised -- every string then stays on its
--- GameFontHighlightSmall template. No GetFont round trip: a usable file that
--- has not rendered yet reads false/nil.
local function validateFontFile(path)
    if type(path) ~= "string" or path == "" then return nil end
    if FX.Compat.FontUsable(path) then return path end
    return nil
end

--- B1 text style: the OUTLINE flag for the bar texts and the group header,
--- and the near-white header grey. Applied once when a pooled string is
--- created, never per Update.
local TEXT_FLAGS = "OUTLINE"

--- Pixels added ONCE to the measured time column (the widest string of a group).
--- The time string carries OUTLINE and the real client lays an outlined string
--- out wider than the plain measure; at exactly the measured width the text
--- wrapped at the colon and the 14 px bar showed "3:..." (owner report, real
--- client build 1.1.x, after B1). smartSpace off keeps 0 (auto width).
local TIME_PAD = 4
D.TIME_PAD = TIME_PAD      -- read by tests/test_time_column.lua
local HEADER_GREY = 0.92

--- The alpha of the header frame for a group frame alpha `top`: full for any
--- group at least as visible as NormalAlpha (so the faded non-target groups
--- keep a readable header), falling with the ramp below that, so a group
--- that fades out takes its header with it.
local function headAlpha(top, o)
    local n = o.normalAlpha or FX.Timer.Skin.NormalAlpha
    if n <= 0 or top >= n then return 1 end
    return top / n
end

--- Time-column width estimate (characters x size x 0.55), used ONLY while the
--- font is pending and a row has no earlier good measure.
local function estimateTextWidth(text, size)
    return #text * (size or 11) * 0.55
end

--- Validate the skin's font file (Init's one font step; also the seam the
--- tests drive) and arm the late measure (PLAN §11.12): text sized while the
--- file is still pending reads width 0, so once it has rendered
--- Compat.WhenFontLoaded drops the text/width caches and the next Update
--- re-measures. Idempotent: the callback is one stable closure.
function D:ValidateFonts()
    local file = self.skin.Font[1]
    self.fontFile = validateFontFile(file)
    self.stacksFontFile = validateFontFile(file)
    self._onFontLoaded = self._onFontLoaded or function() self:OnFontLoaded() end
    FX.Compat.WhenFontLoaded(file, self._onFontLoaded)
end

-- ------------------------------------------------------------------- init --
--- Position + lock live in the caller's table (FX.db.timer.display).
function D:Init(options, skin, cfg)
    if self.anchor then
        self.options, self.skin = options, skin
        return
    end
    self.options, self.skin, self.cfg = options, skin, cfg
    self:ValidateFonts()

    local f = CreateFrame("Frame", "ForteXorcistTimerAnchor", UIParent,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(options.groupWidth, options.height)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    -- CodeReview6 M2: the source stamps EVERY press (`<OnMouseDown>
    -- FW:StartMoving(self,button)`, Forte_Soulstone.xml:189-191). The
    -- engine fires OnDragStart only for the REGISTERED drag button, so a
    -- stamp riding only OnDragStart leaves the right-press unstamped:
    -- after one left-drag every later right-click compares against the
    -- stale stamp and reads as "moved" -- the seam dies. The press stamp
    -- rides OnMouseDown (any button); the OnDragStart stamp stays (the
    -- sim's rigs drive that script directly).
    f:SetScript("OnMouseDown", function() self:_StampPress() end)
    f:SetScript("OnDragStart", function(fr, button)
        -- FW:StartMoving (Forte_Core/Options.lua:649-656) stamps the cursor
        -- at press; FW:Moved() (:659-662) is the release-time compare that
        -- makes the right-click's CD-30 law skip a drag. The stamp is taken
        -- BEFORE the lock is read (the source's order at :650-651), and the
        -- lock gates the DRAG START only (:651
        -- `if not FW:IsLocked(frame) and button=="LeftButton" ...`): a
        -- locked panel keeps the mouse, so its right-button release still
        -- reaches the seam below (the Forte_Soulstone law, SSFrame_OnClick
        -- + Forte_Soulstone.xml:189-196).
        self:_StampPress()
        if self.cfg and self.cfg.locked then return end
        fr.StartMoving(fr, button)
    end)
    f:SetScript("OnDragStop", function(fr)
        fr:StopMovingOrSizing()
        self:SavePosition(fr)
    end)
    -- CD-30 (the source's frame release, the Cooldown bar's law ported at
    -- Forte_Cooldown/UI/Timeline.lua's OnMouseUp): a right-button release on
    -- the panel opens the options window on this module's page, dropped by
    -- the Moved guard after a drag. "OnMouseUp" is the script this engine
    -- accepts on a plain Frame ("OnClick" is Button-only -- the sim rejects
    -- it on a Frame); its payload is (frame, mouseButtonName, upInside) --
    -- the catalog's 3rd slot, m2 CodeReview6.
    f:SetScript("OnMouseUp",
        function(_, button, upInside) self:OnMouseUp(button, upInside) end)

    -- The drag affordance, visible only while unlocked. The title states the
    -- ceiling (design §5.5 / PLAN §7 Phase 4 "state the ceiling in the UI").
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetText("Forte Spell Timers (predicted)")
    title:SetTextColor(1, 1, 1, 1)
    -- Placement rides the Expand option: growing UP hangs the stack off the
    -- frame's bottom edge, so the title sits BELOW it (the bottom edge is
    -- the handle the player positions); otherwise it stays above.
    self.title = title
    self.anchor = f
    self:ApplyTitleAnchor(options.expand)

    self.anchor, self.title = f, title
    self.groups = {}      -- the group pool (frame + backdrop + label + mark)
    self.rows = {}        -- the bar pool, flat; index -> row table
    self._shown = false
    self._down = options.expand == false
    -- Size and scale FIRST: the legacy migration and the corner pin below
    -- are expressed in the frame's own scale units over the idle box. The
    -- stored Scale reaches the module at ApplyStoredSettings, BEFORE this
    -- frame exists, so it is applied here (a live change rides D:SetScale).
    self:ApplySize()
    if type(options.scale) == "number" and options.scale > 0 then
        f:SetScale(options.scale)
    end
    self:MigratePosition()
    self:SyncCorner(self._down)
    self:ApplyPosition()
    f:Hide()
end

--- The stack's own size: the anchor is the group frame's box; its width is the
--- group width so the rows line up with it (D15).
function D:ApplySize()
    if not self.anchor then return end
    local o = self.options
    self.anchor:SetSize(o.groupWidth, o.height)
end

function D:SetSize(w, h)
    -- Before Init there is no geometry to resize: the caller's options table
    -- (which Init adopts verbatim) already carries the numbers, so a no-op is
    -- the complete answer -- the module's stored settings are applied before
    -- the display is built.
    if not self.anchor then return end
    if type(w) == "number" and w > 0 then self.options.width = w end
    if type(h) == "number" and h > 0 then self.options.height = h end
    local o = self.options
    o.barWidth = o.width - o.height - 1
    o.iconSize = o.height
    o.barInset = o.height + 1 + (o.inset or 3)
    o.groupWidth = o.width + (o.inset or 3) * 2
    self:ApplySize()
    -- The geometry caches are numeric now (fix 3): drop them so the next
    -- ApplyRowGeometry re-sizes and re-anchors from the new numbers.
    for i = 1, #self.rows do
        local row = self.rows[i]
        if row then
            row._gBarW, row._gHeight, row._gIcon, row._gIconRight =
                nil, nil, nil, nil
        end
    end
end

--- The shipped font has rendered for the first time (Compat.WhenFontLoaded):
--- every text/width cache that was filled while it was pending is dropped, so
--- the next Update re-sets the time texts and re-measures the column.
function D:OnFontLoaded()
    for i = 1, #(self.rows or {}) do
        local row = self.rows[i]
        if row then
            row._timeKey, row._timeText, row._goodW = nil, nil, nil
            row._twWidth, row._nwWidth = nil, nil
            row._gBarW, row._gHeight, row._gIcon, row._gIconRight =
                nil, nil, nil, nil
        end
    end
end

function D:SetEnabled(on)
    self._enabled = not not on
    if not self._enabled then self:RenderIdle() end
end

-- ------------------------------------------------------------- position --
-- The saved placement is the FIRST SLOT's fixed corner (PLAN §11.8):
--   cfg = { corner = "BOTTOMLEFT" | "TOPLEFT", x, y, locked }
-- with x/y measured from UIParent's BOTTOMLEFT in the anchor frame's OWN scale
-- units (what SetPoint offsets are). BOTTOMLEFT = growing UP (the first bar's
-- bottom edge), TOPLEFT = growing DOWN (group 1's top edge). The anchor frame
-- is resized to the whole stack at the end of every Update, so it must be
-- pinned by the corner the stack grows AWAY from: a CENTER pin made the stack
-- grow in both directions and drift. y is never negative on screen, so the
-- top-corner form needs no UIParent height.
local POINT_FRAC = {
    BOTTOMLEFT = { 0, 0 }, BOTTOM = { 0.5, 0 }, BOTTOMRIGHT = { 1, 0 },
    LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 }, RIGHT = { 1, 0.5 },
    TOPLEFT = { 0, 1 }, TOP = { 0.5, 1 }, TOPRIGHT = { 1, 1 },
}

--- One numeric frame read, pcall'd and secret-filtered: nil = unreadable.
local function readNumber(obj, method)
    if not obj or type(obj[method]) ~= "function" then return nil end
    local ok, v = pcall(obj[method], obj)
    if not ok then return nil end
    v = FX.Compat.PlainOrNil(v)
    if type(v) ~= "number" or v ~= v then return nil end
    return v
end

--- One source for the first-run placement (Module.DEFAULT_POSITION, the legacy
--- CENTER form); the literal copy is only what a headless unit run, where the
--- module file is not loaded, falls back to.
local function defaultPosition()
    return (FX.Timer.Module and FX.Timer.Module.DEFAULT_POSITION)
        or { point = "CENTER", relPoint = "CENTER", x = 261, y = -150 }
end

--- Growing down? (nil = the default, up).
function D:IsDown(o)
    o = o or self.options
    return o ~= nil and o.expand == false
end

--- The corner form for the stack's growth direction.
local function cornerFor(down)
    return down and "TOPLEFT" or "BOTTOMLEFT"
end

--- Re-pin for a growth direction change: the first slot stays where it is, so
--- the bottom-corner y and the top-corner y differ by the slot's height.
--- Returns true when the saved corner changed.
function D:SyncCorner(down)
    local cfg = self.cfg
    if not cfg or cfg.corner == nil then return false end
    local want = cornerFor(down)
    if cfg.corner == want then return false end
    local h = (self.options and self.options.height) or 0
    if type(cfg.y) == "number" then cfg.y = cfg.y + (down and h or -h) end
    cfg.corner = want
    return true
end

--- Legacy -> corner form, once. A cfg with point/relPoint and no corner (every
--- install before 2026-11-09, and Module.DEFAULT_POSITION's CENTER/CENTER) is
--- converted over the IDLE box (groupWidth x height) -- the box the frame is
--- when no row shows, so the default lands where it always did -- and written
--- back; the legacy keys are dropped. An unreadable UIParent leaves the legacy
--- cfg untouched (ApplyPosition still anchors it) for a later retry.
function D:MigratePosition()
    local cfg, o, f = self.cfg, self.options, self.anchor
    if not cfg or not o or not f then return false end
    if cfg.corner ~= nil then
        if (cfg.corner == "BOTTOMLEFT" or cfg.corner == "TOPLEFT")
            and type(cfg.x) == "number" and type(cfg.y) == "number" then
            return false
        end
        cfg.corner = nil           -- unusable: rebuild from what is left
    end
    local src = cfg
    if not (POINT_FRAC[cfg.point] and POINT_FRAC[cfg.relPoint]
        and type(cfg.x) == "number" and type(cfg.y) == "number") then
        src = defaultPosition()
    end
    local pf, rf = POINT_FRAC[src.point], POINT_FRAC[src.relPoint]
    local uiW, uiH = readNumber(UIParent, "GetWidth"),
        readNumber(UIParent, "GetHeight")
    if not (pf and rf and uiW and uiH) then return false end
    local fs = readNumber(f, "GetScale") or 1
    if fs <= 0 then fs = 1 end
    local gw, h = o.groupWidth, o.height
    -- the idle box's bottom-left corner, in the frame's own scale units
    local left = rf[1] * uiW / fs + src.x - pf[1] * gw
    local bottom = rf[2] * uiH / fs + src.y - pf[2] * h
    local down = self:IsDown()
    cfg.corner = cornerFor(down)
    cfg.x = left
    cfg.y = down and (bottom + h) or bottom
    cfg.point, cfg.relPoint = nil, nil
    return true
end

function D:ApplyPosition()
    if not self.anchor or not self.cfg then return end
    local cfg = self.cfg
    self.anchor:ClearAllPoints()
    if cfg.corner then
        self.anchor:SetPoint(cfg.corner, UIParent, "BOTTOMLEFT", cfg.x, cfg.y)
    else
        self.anchor:SetPoint(cfg.point or "CENTER", UIParent,
            cfg.relPoint or "CENTER", cfg.x or 0, cfg.y or 0)
    end
end

--- Snapshot the anchor's rect after a native drag, in the corner form of the
--- current growth direction. Every read is pcall'd + PlainOrNil; an unreadable
--- rect keeps the old cfg. The engine leaves the dragged frame anchored its
--- own way, so the saved corner is re-applied to put it back in ours.
function D:SavePosition(f)
    f = f or self.anchor
    local cfg = self.cfg
    if not f or not cfg then return end
    local down = self:IsDown()
    local left = readNumber(f, "GetLeft")
    local edge = readNumber(f, down and "GetTop" or "GetBottom")
    if not left or not edge then return end
    cfg.corner, cfg.x, cfg.y = cornerFor(down), left, edge
    cfg.point, cfg.relPoint = nil, nil
    if f == self.anchor then self:ApplyPosition() end
end

--- Default placement, at the SAME visual spot as the old CENTER default: the
--- legacy default is written and migrated over the idle box.
function D:Reset()
    local d = defaultPosition()
    local cfg = self.cfg
    cfg.corner = nil
    cfg.point, cfg.relPoint, cfg.x, cfg.y = d.point, d.relPoint, d.x, d.y
    self:MigratePosition()
    self:ApplyPosition()
end

--- A live scale change must not move the stack's pinned corner: the offsets
--- are in the frame's own scale units, so they are re-expressed
--- (old * oldScale / newScale) around the new scale.
function D:SetScale(v)
    local f = self.anchor
    if not f or type(v) ~= "number" or v <= 0 then return end
    local old = readNumber(f, "GetScale") or 1
    if old <= 0 then old = 1 end
    f:SetScale(v)
    local cfg = self.cfg
    if cfg and cfg.corner and old ~= v
        and type(cfg.x) == "number" and type(cfg.y) == "number" then
        cfg.x, cfg.y = cfg.x * old / v, cfg.y * old / v
        self:ApplyPosition()
    end
end

--- The growth direction changed (`down` = Expand up UNticked): re-pin so the
--- first slot stays put, move the title; the next Update re-anchors the
--- groups (their cache keys carry the mode).
function D:ApplyExpand(down)
    self._down = down and true or false
    self:ApplyTitleAnchor(not self._down)
    if not self.anchor then return end
    if self:SyncCorner(self._down) then self:ApplyPosition() end
end

--- Locked = NOT draggable + the title hidden. The mouse stays live: the
--- source's lock (FW:IsLocked, Forte_Core/Options.lua:517-523) gates only
--- FW_StartMoving's drag start (:651), it never disables the frame's mouse
--- -- that is what keeps the right-button options release alive on a locked
--- panel (the Forte_Soulstone.xml:189-196 + SSFrame_OnClick law; the port's
--- mouse-off-while-locked was silencing it).
function D:SetLocked(locked)
    locked = not not locked
    if self.cfg then self.cfg.locked = locked end
    if not self.anchor then return end
    self.anchor:SetMovable(not locked)
    self.anchor:EnableMouse(true)
    if locked then self.title:Hide() else self.title:Show() end
end

--- Title placement for the growth direction (nil = the default, expand up).
function D:ApplyTitleAnchor(expand)
    local title, f = self.title, self.anchor
    if not title or not f then return end
    if expand == nil then
        expand = (self.options == nil) or (self.options.expand ~= false)
    end
    title:ClearAllPoints()
    if expand then
        title:SetPoint("TOP", f, "BOTTOM", 0, -2)
    else
        title:SetPoint("BOTTOM", f, "TOP", 0, 2)
    end
end

--- FW:StartMoving's press stamp (Forte_Core/Options.lua:649-656): the cursor
--- position at the moment the panel started moving (the Cooldown bar's
--- `_StampPress`, Forte_Cooldown/UI/Timeline.lua, the same seam).
function D:_StampPress()
    if type(GetCursorPosition) ~= "function" then return end
    local x, y = GetCursorPosition()
    self._downX, self._downY = x, y
end

--- FW:Moved() (Forte_Core/Options.lua:659-662): did the cursor travel
--- between press and release? A drag must never open the options window
--- (CD-30). No cursor read (no press stamp, no cursor on this client) means
--- no travel, i.e. a click.
function D:Moved()
    if type(GetCursorPosition) ~= "function" then return false end
    local dx, dy = self._downX, self._downY
    if dx == nil or dy == nil then return false end
    local x, y = GetCursorPosition()
    if x == nil or y == nil then return false end
    return x ~= dx or y ~= dy
end

--- CD-30 on this panel (the source's frame release, the Cooldown bar's law
--- at Forte_Cooldown/UI/Timeline.lua's OnMouseUp, which mirrors the original
--- FWSSFrame: a right-button release opens the options window on this
--- module's page; a release that followed a drag is dropped by the Moved
--- guard.
function D:OnMouseUp(button, upInside)
    if button ~= "RightButton" then
        -- CodeReview6 M2: the stamp describes ONE press/release pair; the
        -- release consumes it, on every exit (a stale stamp is exactly
        -- M2's dead seam).
        self._downX, self._downY = nil, nil
        return
    end
    local moved = self:Moved()
    self._downX, self._downY = nil, nil
    if moved then return end
    -- m2 (CodeReview6): a release the client reports OUTSIDE the frame
    -- (the catalog's 3rd OnMouseUp slot) is not a click on it; nil (a
    -- hand-driven script) = treated as inside.
    if upInside == false then return end
    -- `RightClickOptions` (the source's row of the same name,
    -- Forte_Core/Options.lua:5545, default true at Forte_Core.lua:2495; our
    -- row rides the General page). Off = the panel is silent: the release is
    -- consumed, nothing opens.
    local st = FX.Settings
    if st and st.IsRegistered and st:IsRegistered("General")
        and st:Get("General", "RightClickOptions") == false then
        return
    end
    local O = FX.Options
    if not O or not O.Open then return end
    pcall(O.Open, O, "SpellTimer")
end

--- The eight FrameStrata names (`SetFrameStrata`,
--- SimpleFrameAPIDocumentation.lua:1293); the same eight the source's own
--- tip lists (Forte_Core/Localization.lua:441). Plain string literals.
local STRATA = { "background", "low", "medium", "high", "dialog",
    "fullscreen", "fullscreen_dialog", "tooltip" }
local function strataOrNil(value)
    if type(value) ~= "string" then return nil end
    local up = string.upper(value)
    local low = string.lower(up)
    for i = 1, #STRATA do
        if STRATA[i] == low then return up end
    end
    return nil
end

--- The Advanced page's strata row for this panel (the source's
--- `TimerStrata`, Forte_Timer.lua:3277, applied by its own
--- `self:SetFrameStrata(FW.Settings.TimerStrata)` at :2619; default
--- `Strata = "MEDIUM"`, Forte_Core.lua:2531). A name outside the eight is
--- ignored: the panel keeps the strata it has.
function D:SetStrata(name)
    local up = strataOrNil(name)
    if not up then return end
    if self.options then self.options.strata = up end
    if self.anchor and self.anchor.SetFrameStrata then
        self.anchor:SetFrameStrata(up)
    end
end

-- ------------------------------------------------------------- the pools --
--- Group i: the per-target box. The backdrop is the instance's Backdrop
--- (Background/Border, tile 16, EDGE 3 -- the Spell Timer's own value, :3414-3417)
--- tinted by NormalBgColor (:2292-2303, :3397), and it carries the label
--- (:2060-2110) and the group's raid mark (:1909-1916).
function D:AcquireGroup(i)
    local g = self.groups[i]
    if g then return g end
    local f = CreateFrame("Frame", nil, self.anchor,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    local o, skin = self.options, self.skin
    f:SetSize(o.groupWidth, o.height)
    if f.SetBackdrop then
        local bd = skin.BackdropEdgeSize
        local ins = o.inset or 3
        f:SetBackdrop({
            bgFile = skin.BackdropBG,
            edgeFile = skin.BackdropEdge,
            tile = skin.BackdropTile,
            tileSize = skin.BackdropTileSize,
            edgeSize = bd,
            insets = { left = ins, right = ins, top = ins, bottom = ins },
        })
    end
    local bg = skin.NormalBgColor
    if f.SetBackdropColor then
        f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
        f:SetBackdropBorderColor(bg[1], bg[2], bg[3], bg[4])
    end
    -- B1: the header text lives on its OWN frame, a sibling of the group box
    -- (child of the anchor, above the box's level), so the box's NormalAlpha
    -- fade does not dim it. The label stays ANCHORED to the box, so it keeps
    -- following the box, Flip and the growth direction. Its alpha is set
    -- from the ramp value only when that changes (headAlpha).
    local head = CreateFrame("Frame", nil, self.anchor)
    head:SetFrameLevel(f:GetFrameLevel() + 2)
    head:SetAllPoints(f)         -- a frame with no anchors draws nothing
    local label = head:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    FX.Compat.ApplyFont(label, self.fontFile and skin.LabelFont[1],
        skin.LabelFont[2], TEXT_FLAGS, "GameFontHighlightSmall")
    label:SetTextColor(HEADER_GREY, HEADER_GREY, HEADER_GREY, 1)
    label:SetJustifyH("CENTER")
    local mark = f:CreateTexture(nil, "OVERLAY")
    mark:SetTexture(skin.RaidMark)
    mark:SetAlpha(skin.RaidTargetsAlpha)
    mark:Hide()
    -- `_ax`/`_ay`/`_hy` are the anchoring the box was LAST anchored with, and
    -- `_sizeW`/`_sizeH` the box size, so the pass touches geometry on a layout
    -- change only (docs/perf.md §4 fix 3).
    g = { frame = f, head = head, label = label, mark = mark, _key = nil,
        _bg = nil,
        _labelText = nil, _labelSize = nil, _factor = nil, _ncol = nil,
        _ax = nil, _ay = nil, _hy = nil, _sizeW = nil, _sizeH = nil }
    self.groups[i] = g
    return g
end

--- Bar i: the row. The row IS the progress bar (the seed's law), so the icon,
--- the texts and the spark created on it sit on top, and one row costs one
--- frame. The icon is a 14x14 Button OUTSIDE the bar (the source's comment at
--- :1860), the time text rides the bar's LEFT edge with a 2 px inset and the
--- name is centred (:1878-1896, :1701-1708 -- deltas D1, D3).
function D:AcquireRow(i)
    local row = self.rows[i]
    if row then return row end
    local o, skin = self.options, self.skin
    local bar = CreateFrame("StatusBar", nil, self.anchor,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    bar:SetSize(o.barWidth, o.height)
    bar:SetStatusBarTexture(skin.BarTexture)
    bar:SetMinMaxValues(0, 1)
    -- The row background (:1725-1727): the full-bleed Skills-Bar texture,
    -- tinted by ColorVal's alpha (:2368). Delta D9: BarBackgroundAlpha 0.30
    -- (the seed's BgColor alpha was 0.50) plus the blink law.
    local back = bar:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(bar)
    back:SetTexture(skin.RowBack)
    -- The icon: a Button, 14x14, the ST base cropped 0.133..0.867 (:1686,
    -- :1692-1694). The per-spell texture is written each bind (:2542).
    local icon = CreateFrame("Button", nil, bar)
    icon:SetSize(o.height, o.height)
    if icon.SetNormalTexture then
        icon:SetNormalTexture(skin.IconBase)
        local nt = icon.GetNormalTexture and icon:GetNormalTexture()
        if nt then
            nt:SetTexCoord(skin.IconCrop[1], skin.IconCrop[2],
                skin.IconCrop[3], skin.IconCrop[4])
            icon._tex = nt
        end
    end
    -- The icon spark: Spark2, ADD, centred on the icon, height
    -- vis*Height*2.2 (:1688-1691, :2534).
    local iconSpark = icon:CreateTexture(nil, "OVERLAY")
    iconSpark:SetTexture(skin.IconSpark)
    iconSpark:SetBlendMode("ADD")
    iconSpark:SetPoint("CENTER", icon, "CENTER", 0, 0)
    -- The Spark2 ring's bright line spans px 15..49 of its 64 px (34 px, centred),
    -- so a 64/34 scale puts that line exactly on the icon's edge.
    iconSpark:SetSize(o.iconSize * skin.IconGlowFactor, o.height * skin.IconGlowFactor)
    -- The stack tag: the icon's BOTTOMRIGHT, the base font at size - 1 with
    -- OUTLINE (:1696-1698, :2467-2471, :3347 -- delta D8).
    local tag = icon:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    FX.Compat.ApplyFont(tag, self.stacksFontFile and skin.Font[1],
        skin.Font[2] - 1, "OUTLINE", "GameFontHighlightSmall")
    tag:SetJustifyH("CENTER")
    tag:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 0)
    tag:SetTextColor(1, 1, 1, 1)
    -- The name, centred on the bar; the time, at the LEFT with a 2 px inset;
    -- the hidden timedummy that measures the time column (D3, D4).
    local nameFS = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    local timeFS = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    local dummy = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    for _, fs in ipairs({ nameFS, timeFS, dummy }) do
        FX.Compat.ApplyFont(fs, self.fontFile and skin.Font[1], skin.Font[2],
            TEXT_FLAGS, "GameFontHighlightSmall")
    end
    -- B1: white text with an outline reads on every bar colour. The user's
    -- Normal colour (skin.NormalColor, default white) is applied by BindRow
    -- the first time the row is drawn and wins over this default.
    nameFS:SetTextColor(1, 1, 1, 1)
    nameFS:SetJustifyH("CENTER")
    nameFS:SetPoint("CENTER", bar, "CENTER", 0, 0)
    -- One line only: a name wider than its column is clipped, never wrapped
    -- into a second line that spills out of the 14 px bar (as the time text).
    if nameFS.SetWordWrap then nameFS:SetWordWrap(false) end
    timeFS:SetTextColor(1, 1, 1, 1)
    timeFS:SetJustifyH("LEFT")
    timeFS:SetPoint("TOPLEFT", bar, "TOPLEFT", 2, 0)
    timeFS:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 2, 0)
    -- One line only: an overflow must clip, never wrap into a hidden 2nd line
    -- (the real client prints "..." for it, see TIME_PAD).
    if timeFS.SetWordWrap then timeFS:SetWordWrap(false) end
    dummy:SetJustifyH("LEFT")
    dummy:SetPoint("TOPLEFT", bar, "TOPLEFT", 2, 0)
    dummy:Hide()
    -- The mirrored fill (the `Flip` row, :3149/def :3332). The source's bar IS
    -- a frame plus one ARTWORK texture: `SetFlipped` (:1647-1655) anchors that
    -- texture on the RIGHT edge and `SetValue` (:1656-1668) crops it with
    -- `SetTexCoord(1-value, 1, 0, 1)` — the fill grows leftwards from the right
    -- edge. Forever's StatusBar fills in the source's DEFAULT direction only
    -- (no fill-direction API in the pinned catalog), so the flipped law rides
    -- this texture and the default path keeps drawing on the engine bar (the
    -- texture stays hidden). Same mechanism as Forte_Hunter/UI/Swing.lua's fill.
    local fill = bar:CreateTexture(nil, "ARTWORK")
    fill:SetTexture(skin.BarTexture)
    fill:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 0, 0)
    fill:SetSize(0, o.height)
    fill:Hide()
    -- The bar spark (:1711-1714, :2536-2540 -- delta D5, the seed has none).
    local spark = bar:CreateTexture(nil, "OVERLAY")
    spark:SetTexture(skin.Spark)
    spark:SetBlendMode("ADD")
    spark:SetSize(o.height, o.height * skin.SparkHeightFactor)
    spark:SetAlpha(skin.SparkAlpha)
    -- The cast slice (:1716-1717, :2421-2464 -- delta D7) and the bar's raid
    -- mark (:1720-1722, :2356/:2360 -- delta D10).
    local castarea = bar:CreateTexture(nil, "OVERLAY")
    castarea:SetBlendMode("ADD")
    castarea:SetAlpha(skin.CastSparkAlpha)
    castarea:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
    castarea:Hide()
    local mark = bar:CreateTexture(nil, "OVERLAY")
    mark:SetTexture(skin.RaidMark)
    mark:SetSize(o.height, o.height)
    mark:SetAlpha(skin.RaidTargetsAlpha)
    mark:SetPoint("CENTER", bar, "CENTER", 0, 0)
    mark:Hide()
    -- The predicted marking (§5.5): a 1 px dark notch at the bar's right end.
    local notch = bar:CreateTexture(nil, "OVERLAY")
    notch:SetSize(1, o.height)
    notch:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 0, 0)
    notch:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)
    notch:SetVertexColor(0, 0, 0, 0.65)
    notch:Hide()
    -- The interaction (:1730-1759): left-click prints the duration, shift-click
    -- one-shot ignores the row (state = IGNORE). The right-click filter jump
    -- has no Forever successor (the filter editor is not built, §6 "Not
    -- built"), so it is deliberately unwired.
    local tick = { bar = bar, back = back, icon = icon, iconSpark = iconSpark,
        tag = tag, nameFS = nameFS, timeFS = timeFS, dummy = dummy,
        fill = fill,
        spark = spark, castarea = castarea, mark = mark, notch = notch,
        ticks = {}, _name = nil, _tex = nil, _alpha = nil, _timeKey = nil,
        _text = nil, _tag = nil, _notch = nil, _sparkOn = nil,
        _height = nil, _width = nil,
        -- Numeric dirty keys (docs/perf.md §4 fix 2): the colour triples are
        -- compared component-wise, so no per-tick string key is built.
        _fillR = nil, _fillG = nil, _fillB = nil, _bgA = nil,
        -- The bar direction (`Flip`, :3332) and the width the mirrored fill
        -- carries: a direction change forces the colour re-write (the fill
        -- moves between the engine bar and the ARTWORK texture).
        _flip = nil, _fillW = nil,
        _ncR = nil, _ncG = nil, _ncB = nil, _timeAlt = nil,
        _twWidth = nil, _nwWidth = nil, _tagStacks = nil, _tagOn = nil,
        -- The name text's own inputs (fix 2): the text is rebuilt only when
        -- one of them changes.
        _nName = nil, _nTarget = nil, _nStacks = nil, _nId = nil,
        _nSpell = nil, _nShowID = nil, _nShowStacks = nil,
        -- Geometry: the sizes the row was sized with (`_g*`) and the anchoring
        -- it carries (`_ap` the group frame, `_ax`/`_ay` the offset) -- fix 3.
        _gBarW = nil, _gHeight = nil, _gIcon = nil, _gIconRight = nil,
        _ap = nil, _ax = nil, _ay = nil,
        -- The tick-mark layout the marks are anchored for (fix 3), plus the
        -- bar direction the layout was mirrored for (the Flip row, :3332).
        _tkEvery = nil, _tkMax = nil, _tkBarW = nil, _tkHeight = nil,
        _tkCount = nil, _tkFlip = nil }
    icon:SetScript("OnClick", function(_, button)
        local r = tick._row
        if not r then return end
        if button == "RightButton" then return end
        if IsShiftKeyDown and IsShiftKeyDown() then
            r.state = Laws.IGNORE
            return
        end
        FX.Print(string.format("%s: %.1fs", tostring(r.name),
            math.max(0, r.expireAt - GetTime())))
    end)
    self.rows[i] = tick
    return tick
end

--- Tick marks: `Spark` textures 7x21 (Height*0.5, Height*1.5, :1613-1627 with
--- the sizes at :1621-1622 -- delta D6, the seed has none), spaced
--- `tickEvery*haste / maxTime * width` from the data's `tick` schedule
--- (DISPLAY ONLY: real tick detection is log-only and the log is closed, §2).
function D:AcquireTick(row, i)
    local t = row.ticks[i]
    if t then return t end
    local skin = self.skin
    t = row.bar:CreateTexture(nil, "OVERLAY")
    t:SetTexture(skin.Spark)
    t:SetBlendMode("ADD")
    t:SetAlpha(0.5)
    row.ticks[i] = t
    return t
end

-- ------------------------------------------------------------------ render --
local function nearEq(a, b)
    return a ~= nil and b ~= nil and math.abs(a - b) < 0.01
end

-- ---------------------------------------------------------- shared motion --
-- The PIECES of a row that move with time, each ONE function used by both
-- passes (PLAN §11.13: motion follows the frame, logic does not). The full
-- pass (D:Update -> BindRow, 25 Hz) calls them after caching the row's numbers
-- on the pool slot (`_m*`); the motion pass (D:MotionPass, every rendered
-- frame) calls them from those cached numbers alone -- no client read, no
-- string work, no allocation. `r._mDraw` is the smoothed expire time,
-- `r._mMax` the compressed scale, `r._mBarW` the bar width, `r._mFlip` the
-- mirrored-fill flag, `r._mTotal/_mState/_mKind` the colour law's inputs.

--- The bar height rides the row's visibility (the fade ramp shrinks it).
local function applyVis(r, o, vis)
    local h = o.height * vis
    if not nearEq(r._height, h) then
        r._height = h
        r.bar:SetHeight(h)
        r.fill:SetHeight(h)
        r._fillW = nil
    end
end

--- The group alpha law (:2340-2344): target/failed rows full, the rest
--- NormalAlpha, scaled by the row's visibility.
local function rowAlpha(vis, state, o)
    return vis * ((state > Laws.REMOVE)
        and 1 or (o.normalAlpha or FX.Timer.Skin.NormalAlpha))
end

--- The colour law at `now`: ColorVal decides once (the arrival flash, the
--- blink pulse and the fail flash are pure functions of time), the fill takes
--- the triple, the row background takes the alpha. Every comparison is
--- component-wise NUMERIC. A direction change IS a colour change, because the
--- fill moves between the engine StatusBar and the mirrored ARTWORK texture.
local function applyColors(r, o, s, now)
    local fillR, fillG, fillB, bgA = Laws.ColorVal(r._mDraw - now,
        r._mTotal, r._mState, r._mKind, s, o)
    local flipOn = r._mFlip
    local fillChanged = r._fillR ~= fillR or r._fillG ~= fillG
        or r._fillB ~= fillB or r._flip ~= flipOn
    if fillChanged then
        r._fillR, r._fillG, r._fillB = fillR, fillG, fillB
        r._flip = flipOn
        r._fillW = nil
        if flipOn then
            r.bar:SetStatusBarColor(0, 0, 0, 0)
            r.fill:SetVertexColor(fillR, fillG, fillB, 1)
        else
            r.bar:SetStatusBarColor(fillR, fillG, fillB, 1)
        end
    end
    if fillChanged or r._bgA ~= bgA then
        r._bgA = bgA
        r.back:SetVertexColor(fillR, fillG, fillB, bgA)
    end
end

--- The fill for one bar value, the ONE bar-value consumer. SetValue(v) on the
--- bar crops its LEFT-anchored fill to v, so the fill shrinks from the RIGHT
--- (the direction law of §5.3, not a fix). Flipped (the source's flipped
--- SetValue, :1656-1668): the fill texture rides the bar's RIGHT edge and
--- crops its own left, `TexCoord(1-v,1,0,1)`. The shown flag is a cached
--- boolean: a motion pass makes no client read.
local function applyFill(r, flipOn, barval)
    if flipOn then
        local fw = barval * r._mBarW
        if r._fillOn ~= true then
            r._fillOn = true
            r.fill:Show()
        end
        if r._fillW ~= fw then
            r._fillW = fw
            r.fill:SetSize(fw, r._height or r._mHeight)
            r.fill:SetTexCoord(1 - barval, 1, 0, 1)
        end
    else
        if r._fillOn ~= false then
            r._fillOn = false
            r.fill:Hide()
        end
        r.bar:SetValue(barval)
    end
end

--- The spark rides the fill's live edge; a flipped bar's edge is the mirrored
--- one (:2536-2540: `(1-barval)*width` when `bar.flipped`). The one anchor
--- point is replaced in place, so the clear runs once per slot.
local function placeSpark(r, flipOn, barval)
    if not r._sparkAnch then
        r._sparkAnch = true
        r.spark:ClearAllPoints()
    end
    r.spark:SetPoint("CENTER", r.bar, "LEFT",
        (flipOn and (1 - barval) or barval) * r._mBarW, 0)
end

--- Size/anchor one row to the live geometry, dirty-checked (the `_g*` fields
--- cache the numbers it was last built with — compared numerically, never
--- stringified: docs/perf.md §4 fix 2).
function D:ApplyRowGeometry(row, o, skin, vis)
    if row._gBarW ~= o.barWidth or row._gHeight ~= o.height
        or row._gIcon ~= o.iconSize or row._gIconRight ~= o.iconRight then
        row._gBarW, row._gHeight = o.barWidth, o.height
        row._gIcon, row._gIconRight = o.iconSize, o.iconRight
        counts.geometry = counts.geometry + 1
        row.bar:SetSize(o.barWidth, o.height)
        row.icon:SetSize(o.iconSize, o.iconSize)
        row.icon:ClearAllPoints()
        -- The icon is placed OUTSIDE the bar (:1862-1870): TOPRIGHT -> bar
        -- TOPLEFT,-1,0 and BOTTOMRIGHT -> bar BOTTOMLEFT,-1,0 (the icon's
        -- height is the bar's, so the pair squares it up), the bar x-inset
        -- Height+1+Backdrop[6] = 18 (:2322).
        if o.iconRight then
            row.icon:SetPoint("TOPLEFT", row.bar, "TOPRIGHT", 1, 0)
            row.icon:SetPoint("BOTTOMLEFT", row.bar, "BOTTOMRIGHT", 1, 0)
        else
            row.icon:SetPoint("TOPRIGHT", row.bar, "TOPLEFT", -1, 0)
            row.icon:SetPoint("BOTTOMRIGHT", row.bar, "BOTTOMLEFT", -1, 0)
        end
        row.iconSpark:SetSize(o.iconSize * skin.IconGlowFactor, o.height * skin.IconGlowFactor)
        row.spark:SetSize(o.height, o.height * skin.SparkHeightFactor)
        row.mark:SetSize(o.height, o.height)
        -- The mirrored fill rides the bar's height (its width is the fill
        -- law in BindRow); a geometry change drops its cached width.
        row.fill:SetHeight(o.height)
        row._fillW = nil
        row.nameFS:SetHeight(o.height)
        for i = 1, #row.ticks do
            row.ticks[i]:SetSize(o.height * skin.TickWidthFactor,
                o.height * skin.TickHeightFactor)
        end
    end
    applyVis(row, o, vis)
    if row._width ~= o.barWidth then
        row._width = o.barWidth
        row.bar:SetWidth(o.barWidth)
    end
end

--- One render pass. `links` is `FX.Timer.Rows:Sorted`'s reused array (entries
--- { rowIndex, groupKey, drawExpireAt, alpha, hiddenSince, maxTime }); `now` is
--- GetTime(), read here once. The pass allocates nothing per row: groups and
--- rows are acquired from the pools, everything past the live count is hidden.
function D:Update(links, n, options, skin)
    if not self.anchor then return 0 end
    local o = options or self.options
    local s = skin or self.skin
    n = n or 0
    local now = GetTime()
    if not o.enable or o.hide then
        self:RenderIdle()
        return 0
    end
    if not self._shown then
        self._shown = true
        self.anchor:Show()
    end
    -- The growth direction (nil/true = up, false = down). A change re-pins the
    -- anchor (first slot stays) and, through the `_down` keys below, re-anchors
    -- every group and bar ONCE; a steady pass compares one boolean.
    local down = o.expand == false
    if self._down ~= down then self:ApplyExpand(down) end

    -- Pass A: collapse the sorted array into group runs, applying the alpha
    -- law (:2340-2344): target/failed rows full, the rest NormalAlpha.
    local runs = self._runs
    if not runs then runs = {} self._runs = runs end
    local ng, lastKey = 0, nil
    for k = 1, n do
        local link = links[k]
        local vis = link[4]
        local row = vis > 0 and Rows.rows[link[1]]
        if row then
            local key = link[2]
            if key ~= lastKey then
                ng = ng + 1
                local g = runs[ng]
                if not g then g = { links = {}, slot = {} } runs[ng] = g end
                g.key, g.count, g.alpha, g.raidMark = key, 0, 0, 0
                lastKey = key
            end
            local g = runs[ng]
            g.count = g.count + 1
            g.links[g.count] = link
            local alpha = rowAlpha(vis, row.state, o)
            if alpha > g.alpha then g.alpha = alpha end
            if (row.raidMark or 0) > g.raidMark then g.raidMark = row.raidMark end
        end
    end
    self._ng = ng

    -- Pass B: draw the runs, cascading from the frame's first-slot corner.
    -- UP (the default, `Expand`, :2320-2332): from the frame's BOTTOMLEFT,
    -- group 1 at the bottom, bars bottom-first, the label strip above them.
    -- DOWN (Expand unticked): from the frame's TOPLEFT. The pin is the TOP OF
    -- THE FIRST BAR, whatever group 1 carries above it: group 1's box is
    -- raised by its own label strip (`shift`, 0 when group 1 is unlabelled),
    -- so the label sits just ABOVE the pin, outside the anchor box, and bar 1
    -- never moves when group 1 gains or loses its label. Each further group
    -- hangs BELOW (`y` accumulates negative) and inside a group the label
    -- strip comes first, then the bars top-first, so the visual order top ->
    -- bottom is the link order. A group's box is
    -- `height*count + space*(count-1)` plus `LabelHeight` 18 (:3344); groups
    -- are separated by `SpacingHeight` 2 (:3345); the bars sit inside the box
    -- at the x-inset `Height + 1 + Backdrop[6]` = 18 (:2322).
    local shift = 0
    if down and ng > 0 and o.label ~= false and o.showTarget ~= false
        and runs[1].key > Laws.PRIOR_NONE then
        shift = o.labelHeight
    end
    local y, ri, moving = 0, 0, 0
    for gi = 1, ng do
        local run = runs[gi]
        local g = self:AcquireGroup(gi)
        local labelled = o.label ~= false and o.showTarget ~= false
            and run.key > Laws.PRIOR_NONE
        local h = run.count * o.height
            + math.max(0, run.count - 1) * o.space
            + (labelled and o.labelHeight or 0)
        ri = ri + run.count - run.count
        for j = 1, run.count do
            ri = ri + 1
            run.slot[j] = self:AcquireRow(ri)
        end

        if g._sizeW ~= o.groupWidth or g._sizeH ~= h then
            g._sizeW, g._sizeH = o.groupWidth, h
            counts.sizeGroup = counts.sizeGroup + 1
            g.frame:SetSize(o.groupWidth, h)
        end
        -- The box rides the anchor's first-slot corner at a y that ONLY a
        -- layout change moves (the cascade height, the group width, the growth
        -- direction): re-anchor on change, not per tick (docs/perf.md §4 fix
        -- 3). The anchor frame's own move/resize needs no re-anchoring here --
        -- an anchored child tracks its parent.
        local gy = down and (shift - y) or y
        if g._ax ~= 0 or g._ay ~= gy or g._down ~= down then
            g._ax, g._ay, g._down = 0, gy, down
            counts.anchorGroup = counts.anchorGroup + 1
            g.frame:ClearAllPoints()
            if down then
                g.frame:SetPoint("TOPLEFT", self.anchor, "TOPLEFT", 0, gy)
            else
                g.frame:SetPoint("BOTTOMLEFT", self.anchor, "BOTTOMLEFT", 0, gy)
            end
        end
        if not g.frame:IsShown() then g.frame:Show() end
        if not g.head:IsShown() then g.head:Show() end
        if g._alpha ~= run.alpha then
            g._alpha = run.alpha
            g.frame:SetAlpha(run.alpha)
        end
        -- B1: the header text rides its own unfaded frame (see AcquireGroup);
        -- its alpha follows the ramp but saturates at NormalAlpha.
        local ha = headAlpha(run.alpha, o)
        if g._hAlpha ~= ha then
            g._hAlpha = ha
            g.head:SetAlpha(ha)
        end

        -- the group label = the target name, above the box (:2060-2110); the
        -- sentinel groups (`self`, `server`) have none (:2058, :2214-2222).
        local label = g.label
        if labelled then
            -- The label is the TARGET NAME (the run's key is the group id, the
            -- name is what a player reads).
            local first = Rows.rows[run.links[1][1]]
            local text = (first and first.targetKey) or run.key
            if g._labelText ~= text then
                g._labelText = text
                label:SetText(tostring(text))
            end
            if not label:IsShown() then label:Show() end
            -- The header rides INSIDE the box's reserved LabelHeight strip
            -- (the cascade law, :2086-2099: the label is drawn at the
            -- baroffset the bars then stack away from, so it never leaves
            -- the box). Its BOTTOM rides the bars' stack top `h -
            -- LabelHeight`, so the header sits in the gap directly above
            -- the group's own topmost bar and the spacingHeight gap of the
            -- next box stays clear — an OUTSIDE anchoring (BOTTOM->TOP)
            -- lifted the header LabelHeight above its reserved strip and
            -- overprinted the neighbouring group's first bar (measured in
            -- docs/media/sim/fx_timer_rows.png 2026-11-02).
            -- `headerY` is the whole layout input, so the pair is rebuilt on
            -- a layout change only (docs/perf.md §4 fix 3).
            local headerY = h - o.labelHeight
            if g._hy ~= headerY then
                g._hy = headerY
                counts.anchorLabel = counts.anchorLabel + 1
                label:ClearAllPoints()
                label:SetPoint("BOTTOMLEFT", g.frame, "BOTTOMLEFT", 0, headerY)
                label:SetPoint("BOTTOMRIGHT", g.frame, "BOTTOMRIGHT", 0,
                    headerY)
            end
        elseif label:IsShown() then
            label:Hide()
        end

        -- the group's raid mark: the highest among its rows (:1909-1916,
        -- :2351-2364).
        local coords = s.RaidMarkCoords[run.raidMark]
        if g._mark ~= run.raidMark then
            g._mark = run.raidMark
            if coords then
                g.mark:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
            end
        end
        if coords then
            if not g.mark:IsShown() then g.mark:Show() end
        elseif g.mark:IsShown() then
            g.mark:Hide()
        end

        -- the smart space (:2489-2495, :2510, D4): the time column is as wide
        -- as the widest time string in the group, so the names centre on the
        -- remaining bar. Texts first (dirty-checked), measured, then widths.
        -- Both texts ride a NUMERIC key (docs/perf.md §4 fix 2): the
        -- `string.format` inside `Laws.TimeText` and the `NameText` concats
        -- run only when the SHOWN value changes, not every 25 Hz tick.
        local usewidth = 0
        for j = 1, run.count do
            local r = run.slot[j]
            local row = Rows.rows[run.links[j][1]]
            local remaining = (row.drawExpireAt or row.expireAt) - now
            local tKey = timeKey(remaining, row.total, row.state,
                o.altTimeFormat)
            if r._timeKey ~= tKey or r._timeAlt ~= o.altTimeFormat then
                r._timeKey, r._timeAlt = tKey, o.altTimeFormat
                counts.timeText = counts.timeText + 1
                local text = Laws.TimeText(remaining, row.total, row.state,
                    o.altTimeFormat)
                r.timeFS:SetText(text)
                r.dummy:SetText(text)
                r._timeText = text
            end
            if r._nName ~= row.name or r._nTarget ~= row.targetKey
                or r._nStacks ~= row.stacks or r._nId ~= row.groupKey
                or r._nSpell ~= o.spell or r._nShowID ~= o.showID
                or r._nShowStacks ~= o.showStacks then
                r._nName, r._nTarget = row.name, row.targetKey
                r._nStacks, r._nId = row.stacks, row.groupKey
                r._nSpell, r._nShowID, r._nShowStacks = o.spell, o.showID,
                    o.showStacks
                local nameText = self:NameFor(row, o)
                r._text = nameText
                counts.nameText = counts.nameText + 1
                r.nameFS:SetText(nameText)
            end
            local w = r.dummy:GetWidth()
            if FX.Compat.TextWidthPending(w, r._timeText) then
                -- The font file has not rendered yet (PLAN §11.12): GetWidth
                -- reads 0 for real text. Keep this row's last good width, else
                -- an estimate; nothing here is remembered as a measure, and
                -- OnFontLoaded makes the next Update measure for real.
                w = r._goodW or estimateTextWidth(r._timeText, self.skin.Font[2])
            else
                r._goodW = w
            end
            if w and w > usewidth then usewidth = w end
        end
        if o.smartSpace == false then
            usewidth = 0
        elseif usewidth > 0 then
            usewidth = usewidth + TIME_PAD
        end

        -- Up: bar 1 at the box bottom, each next one above. Down: bar 1 right
        -- under the label strip, each next one below (negative offsets from
        -- the box's TOPLEFT).
        local step = o.height + o.space
        local barOffset = down and (0 - (labelled and o.labelHeight or 0)) or 0
        for j = 1, run.count do
            self:BindRow(run.links[j], run.slot[j], g, o, s, now, barOffset,
                usewidth, down)
            if run.slot[j]._mMoves then moving = moving + 1 end
            barOffset = barOffset + (down and -step or step)
        end
        y = y + h + o.spacingHeight
    end

    -- rows/groups past what is live: hidden, and only when actually shown
    for i = ri + 1, #self.rows do
        local row = self.rows[i]
        if row.bar:IsShown() then row.bar:Hide() end
    end
    for i = ng + 1, #self.groups do
        local g = self.groups[i]
        if g.frame:IsShown() then g.frame:Hide() end
        if g.head:IsShown() then g.head:Hide() end
        if g.label:IsShown() then g.label:Hide() end
    end
    -- Down: the box runs from the pin (bar 1's top) to the stack's bottom, so
    -- the label strip raised above the pin is not part of it.
    self.anchor:SetSize(o.groupWidth,
        math.max(o.height, y - o.spacingHeight - shift))
    -- The motion pass lives on the shown anchor only while a row moves.
    if moving > 0 then self:ArmMotion() else self:DisarmMotion() end
    return ri
end

--- The name a row carries (:1878-1884, :2391-2395): the target name, the spell
--- name with ShowSpellNames, with the #id prefix and the (stacks) suffix
--- (:2517-2523). The suffix rides ShowStacks: the source draws it off the
--- row's stacks unconditionally (the option did not exist there); the port's
--- page ships the switch, and off means NO suffix.
function D:NameFor(row, o)
    local base = row.name
    if not o.spell and row.targetKey ~= "none"
        and row.targetKey ~= "server" and row.targetKey ~= "self" then
        base = row.targetKey
    end
    -- The shared carrier, refilled in FULL (every field the law reads) before
    -- the call, so no per-call table literal rides the render pass.
    local opts = nameOpts
    opts.spell = o.spell
    opts.showID = o.showID
    opts.id = row.groupKey
    opts.maxId = nil
    opts.stacks = (o.showStacks ~= false) and row.stacks
    return Laws.NameText(base, row.name, opts)
end

--- One live row: geometry, colours, fill, texts, icon, spark, slice, mark,
--- ticks. Every setter dirty-checked.
function D:BindRow(link, r, g, o, s, now, barOffset, usewidth, down)
    local row = Rows.rows[link[1]]
    if not r.bar:IsShown() then r.bar:Show() end
    self:ApplyRowGeometry(r, o, s, link[4])
    -- The numbers the motion pass moves the row from, cached by this (slow)
    -- pass: the next full pass is their only writer.
    r._mDraw = row.drawExpireAt or row.expireAt
    r._mMax = row.maxTime
    r._mTotal = row.total
    r._mState = row.state
    r._mKind = row.kind
    r._mExpire = row.expireAt
    r._mRemove = row.removeAt
    r._mVis = link[4]
    r._mBarW = o.barWidth
    r._mHeight = o.height
    r._mFade = row.state >= Laws.FADING_INSTANT
    r._mMoves = (row.total or 0) > 0
    -- The row x-inset: Height+1+Backdrop[6] (:2322), plus the page's extra
    -- x-offset of your own rows (the `none` key, the self/no-target law
    -- §3.3) and of the rows riding on your CURRENT target. The source has
    -- one shared inset law; the per-unit extra is the port's own, applied
    -- here and nowhere else. BOTH halves are layout numbers, never time, so
    -- the bar keeps its anchoring across ticks and is re-anchored only when
    -- the inset, the cascade slot or the owning group box changes (fix 3).
    local extra = Rows.IsSelfRow(row) and (o.offsetSelf or 0)
        or ((row.targetKey == "target") and (o.offsetTarget or 0) or 0)
    local ax = o.barInset + extra
    if r._ap ~= g.frame or r._ax ~= ax or r._ay ~= barOffset
        or r._down ~= down then
        r._ap, r._ax, r._ay, r._down = g.frame, ax, barOffset, down
        counts.anchorRow = counts.anchorRow + 1
        r.bar:ClearAllPoints()
        if down then
            r.bar:SetPoint("TOPLEFT", g.frame, "TOPLEFT", ax, barOffset)
        else
            r.bar:SetPoint("BOTTOMLEFT", g.frame, "BOTTOMLEFT", ax, barOffset)
        end
    end

    -- the colours (:2366-2369): ColorVal decides once, the fill takes the
    -- triple, the row background takes the alpha. The TEXT is NormalColor
    -- (:3396; the time :1856, the name :2528), de-saturated by FixIntensity
    -- (:2369, Forte_Core.lua:796-800) so a picked colour stays legible.
    -- Every comparison is component-wise NUMERIC (docs/perf.md §4 fix 2): the
    -- stringified triples this replaces were the panel's largest allocator.
    local flipOn = o.flip and true or false
    r._mFlip = flipOn
    applyColors(r, o, s, now)
    local nc = s.NormalColor
    if r._ncR ~= nc[1] or r._ncG ~= nc[2] or r._ncB ~= nc[3] then
        r._ncR, r._ncG, r._ncB = nc[1], nc[2], nc[3]
        local nr, ng, nb = Laws.FixIntensity(nc[1], nc[2], nc[3])
        r.nameFS:SetTextColor(nr, ng, nb, 1)
        r.timeFS:SetTextColor(nc[1], nc[2], nc[3], 1)
    end

    -- the fill: the smoothed drawn-expire time over the compressed scale
    -- (the motion pass runs the same two lines every rendered frame).
    local barval = Laws.BarVal(r._mDraw, now, r._mMax)
    applyFill(r, flipOn, barval)

    -- widths from the smart space (:2391, :2510).
    if r._twWidth ~= usewidth then
        r._twWidth = usewidth
        r.timeFS:SetWidth(usewidth)
    end
    local nameWidth = math.max(1, o.barWidth - 2 * usewidth - 4)
    if r._nwWidth ~= nameWidth then
        r._nwWidth = nameWidth
        r.nameFS:SetWidth(nameWidth)
    end

    -- the stacks tag on the icon's BOTTOMRIGHT (:2467-2471, D8). The number
    -- is the key; `tostring` runs on a change (fix 2).
    if r._tagStacks ~= row.stacks or r._tagOn ~= o.iconStacks then
        r._tagStacks, r._tagOn = row.stacks, o.iconStacks
        local tag = (o.iconStacks and row.stacks and row.stacks ~= 0)
            and tostring(row.stacks) or ""
        if r._tag ~= tag then
            r._tag = tag
            r.tag:SetText(tag)
        end
    end

    -- the icon texture, written each bind (:2542). CurseForge report
    -- (Paladin): the name-only lookup was cached as `false` forever and left
    -- the base slot empty. Now the shared FX.Compat.SpellIcon chain (name,
    -- then the registry row's data id); an unanswered row shows the
    -- question mark and asks again at most once per second (a plain
    -- timestamp on the row, no allocation between tries).
    local tex = row._iconTex
    if not tex then
        local last = row._iconTry
        if last == nil or now < last or now - last >= 1 then
            row._iconTry = now
            local reg = FX.Timer.Registry and FX.Timer.Registry.entries[row.name]
            local iconName, dataId = row.name, reg and reg.dataId
            if not reg then
                -- Owner report 2026-12-06 (Summon Hawk missing its icon): a
                -- class tracker's SLOT row is named `<spell> <slot>` (the hawks:
                -- `Summon Hawk 1`, `Summon Hawk 2`), which is no spell, so no
                -- lookup could ever answer. The icon is the base spell's.
                local base = row.name:match("^(.+) %d+$")
                if base then
                    iconName = base
                    local breg = FX.Timer.Registry and FX.Timer.Registry.entries[base]
                    dataId = breg and breg.dataId
                    if not dataId and FX.Data then
                        for _, key in ipairs({ "HunterByName" }) do
                            local t = FX.Data[key]
                            if t and t[base] then dataId = t[base] break end
                        end
                    end
                end
            end
            local found = FX.Compat.SpellIcon(iconName, dataId)
            if found then
                row._iconTex = found
                tex = found
            end
        end
    end
    tex = tex or FX.Compat.QUESTION_ICON
    if r._tex ~= tex then
        r._tex = tex
        if r.icon._tex then r.icon._tex:SetTexture(tex) end
    end

    -- the spark at barval*width from the bar's left edge (:2536-2540, D5).
    local sparkOn = o.spark ~= false and barval > 0
    if r._sparkOn ~= sparkOn then
        r._sparkOn = sparkOn
        if sparkOn then r.spark:Show() else r.spark:Hide() end
    end
    if sparkOn then
        counts.spark = counts.spark + 1
        placeSpark(r, flipOn, barval)
    end

    -- the predicted marking (§5.5): a 1 px dark notch at the bar's RIGHT end
    -- (the far end of the left-anchored fill) marks a row the addon has not
    -- seen land; an anchored row draws without it.
    local notchOn = (o.markPredicted ~= false)
        and (row.predicted and true or false)
    if r._notch ~= notchOn then
        r._notch = notchOn
        if notchOn then r.notch:Show() else r.notch:Hide() end
    end

    -- the cast slice (:1716-1717, :2421-2464, D7): the ADD overlay over the
    -- bar's first `castMs / (maxTime*1000)` of width -- the window the design
    -- leaves to the GCD, since the cast event has already ended by SENT.
    local castFrac = (row.castMs and row.castMs > 0 and row.maxTime > 0)
        and math.min(1, (row.castMs / 1000) / row.maxTime)
    if castFrac and castFrac > 0 and barval > 0 then
        r.castarea:SetTexture(s.Spark)
        r.castarea:SetWidth(math.max(1, castFrac * o.barWidth))
        r.castarea:SetHeight(o.height)
        if not r.castarea:IsShown() then r.castarea:Show() end
    elseif r.castarea:IsShown() then
        r.castarea:Hide()
    end

    -- the per-bar raid mark, drawn only when the group label is off
    -- (:2351-2364).
    local markCoords = s.RaidMarkCoords[row.raidMark or 0]
    if markCoords and (o.label == false or o.showTarget == false) then
        if r._barMark ~= row.raidMark then
            r._barMark = row.raidMark
            r.mark:SetTexCoord(markCoords[1], markCoords[2], markCoords[3],
                markCoords[4])
        end
        if not r.mark:IsShown() then r.mark:Show() end
    elseif r.mark:IsShown() then
        r.mark:Hide()
    end

    -- the tick marks (:1613-1627, D6): `Spark` textures 7x21 (Height*0.5,
    -- Height*1.5, :1621-1622) spaced `tickEvery / maxTime * width` apart,
    -- DISPLAY ONLY from the data's `tick` schedule -- real tick detection is
    -- log-only and the log is closed (§2).
    local every = row.tickEvery
    if o.ticks and every and every > 0 and row.maxTime > 0 then
        local count = math.min(12, math.floor(row.maxTime / every))
        -- The marks are STATIC for a row: their spacing is the data's
        -- schedule over the row's scale, the size is the row's geometry. The
        -- layout is rebuilt when one of those changes, not every tick; the
        -- show/hide pass below is what keeps them visible (fix 3). The bar
        -- direction joins the layout key: a flipped bar mirrors every mark
        -- (`w - dist`, the source's :1797/:1806).
        if r._tkEvery ~= every or r._tkMax ~= row.maxTime
            or r._tkBarW ~= o.barWidth or r._tkHeight ~= o.height
            or r._tkCount ~= count or r._tkFlip ~= flipOn then
            r._tkEvery, r._tkMax = every, row.maxTime
            r._tkBarW, r._tkHeight, r._tkCount = o.barWidth, o.height, count
            r._tkFlip = flipOn
            counts.anchorTicks = counts.anchorTicks + count
            for t = 1, count do
                local tk = self:AcquireTick(r, t)
                tk:SetSize(o.height * s.TickWidthFactor,
                    o.height * s.TickHeightFactor)
                tk:ClearAllPoints()
                local frac = t * every / row.maxTime
                tk:SetPoint("CENTER", r.bar, "LEFT",
                    (flipOn and (1 - frac) or frac) * o.barWidth, 0)
            end
        end
        -- `TicksNext` (:3182, def true :3404) shows ONE mark: the next tick
        -- of the schedule that is still inside the remaining fill -- the
        -- source's `dist = (ceil(barval/interval) - 1) * interval` (:1775-1791),
        -- i.e. the schedule step closest to the fill's live edge. Off, every
        -- mark of the row's schedule rides the bar (the port's D6 law).
        local first, last = 1, count
        if o.ticksNext then
            local nextT = (barval > 0) and math.floor(barval * row.maxTime
                / every) or 0
            if nextT > count then nextT = count end
            first, last = nextT, nextT
        end
        for t = first, last do
            local tk = r.ticks[t]
            if tk and not tk:IsShown() then tk:Show() end
        end
        for t = 1, #r.ticks do
            if (t < first or t > last) and r.ticks[t]:IsShown() then
                r.ticks[t]:Hide()
            end
        end
    else
        for t = 1, #r.ticks do
            if r.ticks[t]:IsShown() then r.ticks[t]:Hide() end
        end
    end

    r._row = row
end

--- The MOTION PASS (PLAN §11.13): runs from the shown anchor's OnUpdate, every
--- rendered frame, while a row moves. Pure geometry from the numbers the full
--- pass cached on the slots: the bar value (or the mirrored fill), the spark,
--- the colour/blink/arrival-flash law and the fade ramp (a pure function of
--- time once a row is fading), with the group alpha that follows the ramp.
--- One `GetTime()` per frame, never an accumulated `elapsed`, so the position
--- is exact at any frame rate and after a hitch. Text, widths, order, row
--- acquire/release and expiry stay the full pass's: this pass reads no row,
--- no unit, no client state and allocates nothing.
function D:MotionPass()
    local runs = self._runs
    if not runs then return end
    local o, s = self.options, self.skin
    local now = GetTime()
    counts.motionPass = counts.motionPass + 1
    for gi = 1, self._ng or 0 do
        local run = runs[gi]
        local top = 0
        for j = 1, run.count do
            local r = run.slot[j]
            local vis = r._mVis
            if r._mFade then
                vis = Laws.GateAlpha(r._mState, r._mExpire, r._mRemove, now, o)
            end
            applyVis(r, o, vis)
            applyColors(r, o, s, now)
            local barval = Laws.BarVal(r._mDraw, now, r._mMax)
            applyFill(r, r._mFlip, barval)
            if r._sparkOn then placeSpark(r, r._mFlip, barval) end
            local a = rowAlpha(vis, r._mState, o)
            if a > top then top = a end
            counts.motionRows = counts.motionRows + 1
        end
        local g = self.groups[gi]
        if g._alpha ~= top then
            g._alpha = top
            g.frame:SetAlpha(top)
        end
        local ha = headAlpha(top, o)
        if g._hAlpha ~= ha then
            g._hAlpha = ha
            g.head:SetAlpha(ha)
        end
    end
end

--- Install the motion pass on the (shown) anchor. Idempotent; the closure is
--- one stable value, so arming allocates once per display.
function D:ArmMotion()
    if self._motionOn or not self.anchor then return end
    self._motionOn = true
    self._onUpdate = self._onUpdate or function() self:MotionPass() end
    self.anchor:SetScript("OnUpdate", self._onUpdate)
end

--- Remove it: idle or hidden means zero per-frame Lua.
function D:DisarmMotion()
    if not self._motionOn then return end
    self._motionOn = false
    if self.anchor then self.anchor:SetScript("OnUpdate", nil) end
end

--- The idle state: everything hidden, no per-frame work.
function D:RenderIdle()
    self:DisarmMotion()
    if self._shown then
        self._shown = false
        if self.anchor then self.anchor:Hide() end
    end
    if self.rows then
        for i = 1, #self.rows do
            local row = self.rows[i]
            if row.bar:IsShown() then row.bar:Hide() end
        end
    end
    if self.groups then
        for i = 1, #self.groups do
            local g = self.groups[i]
            if g.frame:IsShown() then g.frame:Hide() end
            if g.head:IsShown() then g.head:Hide() end
            if g.label:IsShown() then g.label:Hide() end
        end
    end
end

function D:StatusLine()
    if not self.anchor then
        return "Spell Timers: not built"
    end
    local o = self.options
    return string.format(
        "Spell Timers: %dx%d bar %d icon %d inset %d | %s | %s | %s",
        o.groupWidth, o.height, o.barWidth, o.iconSize, o.barInset,
        o.label and "labels on" or "labels off",
        o.flip and "flipped" or "left-to-right",
        (self.cfg and self.cfg.locked) and "locked" or "unlocked")
end
