-- Forte_Dev/Suites/TextFit.lua
-- The textfit suite: finds visible FontStrings the client truncates ("3:..." instead of "3:12"). The real
-- client lays an OUTLINEd string out wider than a plain one, so a string measured before the flag was set
-- wraps at the colon onto a second line a fixed-height box cannot show; the simulator lays text out
-- differently, so only the real client shows this. One check per ROOT frame of the add-on; every number
-- the suite stores is plain data, and it never creates or shows a frame, opens a window, types or casts.
--
-- A string is CLIPPED when, measured on screen: sh > h + 1 (the text needs more height than its box: the
-- wrapped-and-clipped signature of a fixed-height string with 2+ lines) OR sw > w + 0.5 (wider than its
-- box). A box with an unset/auto height has h == sh and is never flagged: the suite only measures.
--
-- Walk: iterative, a visited set (a cyclic child graph terminates), a hard cap of TF.NODE_CAP nodes per
-- root. Every API call is under pcall and every value goes through Dev.plain: a secret text or size is
-- skipped (counted as unmeasured), never compared. Works in combat for the same reason (read only).
--
-- Result: T.attach("textfit", { <root> = { n, clipped, nodes, capped, unmeasured, strings = { first 80 of
-- { text (<= 24 chars), w, sw, h, sh, margin = w - sw, parent, clipped? } } } or { skip = reason } }),
-- readable with `scripts/fxdev.py sv dev --path runs.-1.textfit`.

ForteXorcist = ForteXorcist or {}
local FX = ForteXorcist
local Dev = FX.Dev

local TF = {}
Dev.TextFit = TF

TF.NODE_CAP = 4000      -- nodes visited per root
TF.KEEP = 80            -- strings stored per root
TF.TEXT_MAX = 24        -- characters of a stored string
TF.DETAIL_TEXT = 20     -- characters of a string named in a FAIL detail
TF.DETAIL_BAD = 4       -- clipped strings named in a FAIL detail
TF.H_SLACK = 1
TF.W_SLACK = 0.5
TF.ORDER = { "timer", "cooldown", "swing", "reminder", "splash", "options" }

local stack, owners = {}, {}      -- reused by every walk (suites run one after the other)

local function index(o, k) return o[k] end

local function method(obj, name)
    local ok, fn = pcall(index, obj, name)
    if ok and type(fn) == "function" then return fn end
    return nil
end

--- First return of obj:name() as a plain value (nil on a raise, a missing method or a secret).
local function value(obj, name)
    local fn = method(obj, name)
    if not fn then return nil end
    local ok, v = pcall(fn, obj)
    if not ok then return nil end
    return Dev.plain(v)
end

local function number(obj, name)
    local v = value(obj, name)
    if type(v) == "number" and v == v then return v end
    return nil
end

local function r1(x) return math.floor(x * 10 + 0.5) / 10 end

local function push(n, owner, ...)
    for i = 1, select("#", ...) do
        local c = (select(i, ...))
        if c ~= nil then
            n = n + 1
            stack[n] = c
            owners[n] = owner
        end
    end
    return n
end

local function take(n, owner, ok, ...)
    if not ok then return n end
    return push(n, owner, ...)
end

local function pushFrom(obj, name, n, owner)
    local fn = method(obj, name)
    if not fn then return n end
    local first = n + 1
    n = take(n, owner, pcall(fn, obj))
    -- reverse the new segment: the stack pops last-in first, so the walk visits them in document order
    local i, j = first, n
    while i < j do
        stack[i], stack[j] = stack[j], stack[i]
        owners[i], owners[j] = owners[j], owners[i]
        i, j = i + 1, j - 1
    end
    return n
end

--- Measure one FontString. nil = not examined (hidden, or no plain non-empty text). Otherwise a record;
--- `unmeasured = true` when a size was unreadable (secret / missing).
function TF.Measure(fs, owner)
    if value(fs, "IsVisible") ~= true then return nil end
    local text = value(fs, "GetText")
    if type(text) ~= "string" or text == "" then return nil end
    local rec = { text = Dev.clip(text, TF.TEXT_MAX), parent = owner }
    local w, h = number(fs, "GetWidth"), number(fs, "GetHeight")
    local sw, sh = number(fs, "GetStringWidth"), number(fs, "GetStringHeight")
    if not (w and h and sw and sh) then
        rec.unmeasured = true
        return rec
    end
    rec.w, rec.sw, rec.h, rec.sh = r1(w), r1(sw), r1(h), r1(sh)
    rec.margin = r1(w - sw)
    local lines = number(fs, "GetNumLines")
    if lines then rec.lines = lines end
    if sh > h + TF.H_SLACK or sw > w + TF.W_SLACK then rec.clipped = true end
    return rec
end

--- Walk `root` and measure every visible FontString under it. Returns
--- { n, clipped, nodes, capped, unmeasured, strings = { first TF.KEEP records }, bad = { clipped records } }.
function TF.Scan(root)
    local res = { n = 0, clipped = 0, nodes = 0, capped = false, unmeasured = 0, strings = {}, bad = {} }
    local seen, n = {}, 1
    stack[1], owners[1] = root, false
    while n > 0 do
        local obj, owner = stack[n], owners[n]
        stack[n], owners[n] = nil, nil
        n = n - 1
        if not seen[obj] then
            if res.nodes >= TF.NODE_CAP then
                res.capped = true
                break
            end
            seen[obj] = true
            res.nodes = res.nodes + 1
            local kind = value(obj, "GetObjectType")
            if kind == "FontString" then
                local rec = TF.Measure(obj, owner or "FontString")
                if rec then
                    res.n = res.n + 1
                    if rec.unmeasured then res.unmeasured = res.unmeasured + 1 end
                    if rec.clipped then
                        res.clipped = res.clipped + 1
                        if #res.bad < TF.DETAIL_BAD then res.bad[#res.bad + 1] = rec end
                    end
                    if #res.strings < TF.KEEP then res.strings[#res.strings + 1] = rec end
                end
            else
                local name = value(obj, "GetName")
                local childOwner = (type(name) == "string" and name ~= "" and name) or owner
                    or (type(kind) == "string" and kind) or "?"
                n = pushFrom(obj, "GetRegions", n, childOwner)     -- pushed first = visited last
                n = pushFrom(obj, "GetChildren", n, childOwner)
            end
        end
    end
    for i = 1, n do stack[i], owners[i] = nil, nil end
    return res
end

-- -------------------------------------------------------------------- roots --

local function isFrame(f)
    local t = type(f)
    return (t == "table" or t == "userdata") and not Dev.isSecret(f)
end

local function field(...)
    local v = FX
    for i = 1, select("#", ...) do
        if type(v) ~= "table" then return nil end
        v = v[(select(i, ...))]
    end
    return v
end

--- The root frames of the add-on, each nil-safe: { { name, frame = <frame|nil>, reason = <why not> } ... }.
--- Tests replace this seam with stub roots.
function TF.roots()
    local hunter = Dev.classToken() == "HUNTER" and field("Hunter") ~= nil
    local function add(out, name, get, missing)
        local ok, f = pcall(get)
        if ok and isFrame(f) then
            out[#out + 1] = { name = name, frame = f }
        else
            out[#out + 1] = { name = name, reason = missing }
        end
    end
    local out = {}
    add(out, "timer", function() return field("Timer", "Display", "anchor") or _G.ForteXorcistTimerAnchor end,
        "spell timer display not built (Forte_Timer missing or module disabled)")
    add(out, "cooldown", function() return field("Cooldown", "Display", "anchor") or _G.ForteXorcistCooldownAnchor end,
        "cooldown bar not built (Forte_Cooldown missing or module disabled)")
    local noHunter = hunter and "hunter frame not built (module disabled)" or "not a Hunter (Forte_Hunter not loaded)"
    add(out, "swing", function() return field("Hunter", "Swing", "anchor") or _G.ForteXorcistHunterSwingAnchor end, noHunter)
    add(out, "reminder", function() return field("Hunter", "Reminder", "anchor") or _G.ForteXorcistHunterReminderAnchor end, noHunter)
    add(out, "splash", function() return field("Cooldown", "Splash", "anchor") or _G.ForteXorcistSplashAnchor end,
        "secondary splash not built (Forte_Cooldown missing or module disabled)")
    add(out, "options", function() return _G.ForteXorcistOptionsWindow end,
        "options window not built (this suite never opens it)")
    return out
end

-- -------------------------------------------------------------------- suite --

local function badDetail(rec)
    return string.format("[%s] w%s sw%s h%s sh%s", Dev.clip(rec.text, TF.DETAIL_TEXT), tostring(rec.w), tostring(rec.sw),
        tostring(rec.h), tostring(rec.sh))
end

local function runSuite(T)
    local attach = {}
    local okRoots, roots = pcall(TF.roots)
    if not okRoots then roots = {} end
    for _, root in ipairs(roots) do
        local label = tostring(root.name)
        T.check("textfit: " .. label, function()
            if not root.frame then
                attach[label] = { skip = Dev.clip(root.reason or "root missing", 80) }
                T.skip(root.reason or "root missing")
            end
            local res = TF.Scan(root.frame)
            attach[label] = { n = res.n, clipped = res.clipped, nodes = res.nodes, capped = res.capped,
                unmeasured = res.unmeasured, strings = res.strings }
            local summary = string.format("%d strings, %d clipped", res.n, res.clipped)
            if res.unmeasured > 0 then summary = summary .. ", " .. res.unmeasured .. " unmeasured" end
            if res.capped then summary = summary .. ", node cap hit" end
            if res.clipped > 0 then
                local parts = {}
                for i, rec in ipairs(res.bad) do parts[i] = badDetail(rec) end
                T.fail(summary .. ": " .. table.concat(parts, "; "))
            end
            T.note(summary)
        end)
    end
    pcall(T.attach, "textfit", attach)
end

Dev.RegisterSuite("textfit", "ooc", runSuite)
-- The same read-only walk in the armed combat run: secret texts / sizes are skipped, never compared.
Dev.RegisterSuite("textfit-combat", "combat", runSuite)
