-- dev/Forte_Dev/tests/test_textfit.lua
-- The textfit suite (Suites/TextFit.lua) in the simulator. The clipping itself only shows on the real
-- client (the simulator lays text out differently), so the measurements are driven through stub nodes
-- that implement the widget API; one test walks the REAL Timer display with real rows. Pinned: the
-- clipped rule (fitting single line, wrapped fixed-height 2-line string, string wider than its box,
-- auto-height box), hidden strings ignored, secret text/size skipped, a cyclic child graph terminates,
-- the 4000-node cap, a missing root skipped with a reason, the attach payload is plain and capped, the
-- suite creates/shows nothing, and it runs in combat.

local FX = ForteXorcist
local Dev = FX.Dev
local S = Dev.Selftest
local TF = Dev.TextFit

local unpack = table.unpack or unpack
local SECRET = {}

local function sandbox()
    local saved = { db = _G.ForteDevDB, after = Dev.After, combat = _G.InCombatLockdown, secret = _G.issecretvalue,
        roots = TF.roots, state = {} }
    for k, v in pairs(Dev.state) do saved.state[k] = v end
    _G.ForteDevDB = nil
    Dev.InitDB()
    for k in pairs(Dev.state) do Dev.state[k] = nil end
    Dev.state.panelOn = true
    Dev.After = function() end
    _G.InCombatLockdown = function() return false end
    return function()
        _G.ForteDevDB = saved.db
        Dev.After = saved.after
        _G.InCombatLockdown = saved.combat
        _G.issecretvalue = saved.secret
        TF.roots = saved.roots
        for k in pairs(Dev.state) do Dev.state[k] = nil end
        for k, v in pairs(saved.state) do Dev.state[k] = v end
        Dev.Repaint()
    end
end

local function suiteNamed(name)
    for _, s in ipairs(Dev.suites) do if s.name == name then return s end end
end

local function find(run, name)
    for _, t in ipairs(run.tests) do if t.name == name then return t end end
end

--- A FontString stand-in. o = { text, w, h, sw, sh, visible, lines }.
local function fs(o)
    local s = {}
    function s.GetObjectType() return "FontString" end
    function s.IsVisible() return o.visible ~= false end
    function s.GetText() return o.text end
    function s.GetWidth() return o.w end
    function s.GetHeight() return o.h end
    function s.GetStringWidth() return o.sw end
    function s.GetStringHeight() return o.sh end
    if o.lines then function s.GetNumLines() return o.lines end end
    return s
end

--- A Frame stand-in with children / regions lists (also reachable as .kids / .regs for cycles).
local function frame(name, kids, regs)
    local f = { kids = kids or {}, regs = regs or {} }
    function f.GetObjectType() return "Frame" end
    function f.GetName() return name end
    function f.GetChildren(self) return unpack(self.kids) end
    function f.GetRegions(self) return unpack(self.regs) end
    return f
end

local FIT = { text = "3:12", w = 60, sw = 30, h = 14, sh = 12 }
local WRAPPED = { text = "3:12 remaining", w = 30, sw = 29, h = 14, sh = 28, lines = 2 }
local WIDE = { text = "Serpent Sting", w = 30, sw = 45, h = 14, sh = 12 }
local AUTO = { text = "auto", w = 30, sw = 30, h = 12, sh = 12 }

local function measure(o) return TF.Measure(fs(o), "owner") end

test("textfit: registered as an ooc suite and as a read-only combat suite; both tocs list it after Frames", function()
    assertEquals("ooc", suiteNamed("textfit").group)
    assertEquals("combat", suiteNamed("textfit-combat").group)
    for _, file in ipairs({ "Forte_Dev.toc", "Forte_Dev_Camelot.toc" }) do
        local path = "dev/Forte_Dev/" .. file
        local f = io and io.open and io.open(path, "r")
        if f then
            local text = f:read("*a")
            f:close()
            assertTrue(text:find("Suites/Frames.lua\r?\nSuites/TextFit.lua\r?\n") ~= nil, file)
        end
    end
end)

test("the clipped rule: a fitting line is fine, a wrapped fixed-height string and a too-wide string are flagged", function()
    local fit = measure(FIT)
    assertEquals(nil, fit.clipped)
    assertEquals(30, fit.margin)
    assertEquals("owner", fit.parent)
    assertTrue(measure(WRAPPED).clipped, "wrapped, fixed height")
    assertEquals(2, measure(WRAPPED).lines)
    assertTrue(measure(WIDE).clipped, "wider than its box")
    assertEquals(nil, measure(AUTO).clipped)
    -- the thresholds are exclusive: exactly h + 1 and exactly w + 0.5 still fit
    assertEquals(nil, measure({ text = "x", w = 30, sw = 30.5, h = 14, sh = 15 }).clipped)
    assertTrue(measure({ text = "x", w = 30, sw = 30.6, h = 14, sh = 12 }).clipped)
    assertTrue(measure({ text = "x", w = 30, sw = 20, h = 14, sh = 15.1 }).clipped)
end)

test("a hidden string is ignored, an empty one too; the stored text is cut to 24 chars", function()
    assertEquals(nil, TF.Measure(fs({ text = "3:...", w = 10, sw = 40, h = 14, sh = 28, visible = false }), "p"))
    assertEquals(nil, TF.Measure(fs({ text = "", w = 10, sw = 40, h = 14, sh = 28 }), "p"))
    assertEquals(nil, TF.Measure(fs({ text = nil, w = 10, sw = 40, h = 14, sh = 28 }), "p"))
    local rec = measure({ text = string.rep("x", 60), w = 60, sw = 30, h = 14, sh = 12 })
    assertTrue(#rec.text <= 24, #rec.text)
end)

test("secrets: a secret text is not examined, a secret size is unmeasured and never flagged; nothing secret is stored", function()
    _G.issecretvalue = (function(prev)
        return function(v) return rawequal(v, SECRET) or (prev and prev(v)) or false end
    end)(_G.issecretvalue)
    local ok, err = pcall(function()
        assertEquals(nil, TF.Measure(fs({ text = SECRET, w = 10, sw = 40, h = 14, sh = 28 }), "p"))
        local rec = measure({ text = "9:99", w = 10, sw = SECRET, h = 14, sh = 28 })
        assertTrue(rec.unmeasured)
        assertEquals(nil, rec.clipped)
        local root = frame("R", {}, { fs({ text = SECRET, w = 1, sw = 9, h = 1, sh = 9 }),
            fs({ text = "ok", w = 1, sw = SECRET, h = 1, sh = 9 }), fs(FIT) })
        local res = TF.Scan(root)
        assertEquals(2, res.n)
        assertEquals(1, res.unmeasured)
        assertEquals(0, res.clipped)
        for _, r in ipairs(res.strings) do
            for _, v in pairs(r) do assertEquals(false, rawequal(v, SECRET)) end
        end
    end)
    _G.issecretvalue = nil
    if not ok then error(err, 0) end
end)

test("the walk: parent is the nearest named ancestor, else the object type; children and regions are both visited", function()
    local inner = frame(nil, {}, { fs(FIT) })
    local named = frame("NamedFrame", { inner }, { fs(WRAPPED) })
    local root = frame(nil, { named }, { fs(WIDE) })
    local res = TF.Scan(root)
    assertEquals(3, res.n)
    assertEquals(2, res.clipped)
    local parents = {}
    for _, r in ipairs(res.strings) do parents[r.text] = r.parent end
    assertEquals("Frame", parents["Serpent Sting"])      -- nothing named above it: the object type
    assertEquals("NamedFrame", parents["3:12 remaining"])
    assertEquals("NamedFrame", parents["3:12"])           -- inherited through the unnamed frame
end)

test("a cyclic child graph terminates and counts each node once", function()
    local a, b = frame("A"), frame("B")
    a.kids, b.kids = { b, fs(FIT) }, { a }
    a.regs = { a }
    local res = TF.Scan(a)
    assertEquals(1, res.n)
    assertEquals(3, res.nodes)
    assertEquals(false, res.capped)
end)

test("the node cap holds: 4500 children are cut at 4000 nodes and the walk reports it", function()
    local kids = {}
    for i = 1, 4500 do kids[i] = frame("K" .. i, {}, { fs(FIT) }) end
    local res = TF.Scan(frame("Big", kids))
    assertEquals(TF.NODE_CAP, res.nodes)
    assertTrue(res.capped)
    assertTrue(res.n < 4500)
    assertEquals(res.nodes, TF.Scan(frame("Big", kids)).nodes, "the reused scratch stacks are clean after a capped walk")
end)

local function runWith(roots, group)
    TF.roots = function() return roots end
    local name = group == "combat" and "textfit-combat" or "textfit"
    return S.RunList({ suiteNamed(name) }, name)
end

test("the suite: one check per root, PASS with counts, FAIL naming the clipped strings, SKIP with the reason", function()
    local restore = sandbox()
    local run = runWith({
        { name = "timer", frame = frame("T", {}, { fs(FIT), fs(FIT) }) },
        { name = "cooldown", frame = frame("C", {}, { fs(FIT), fs(WRAPPED), fs(WIDE) }) },
        { name = "swing", reason = "not a Hunter (Forte_Hunter not loaded)" },
    })
    restore()
    local ok, bad, skipped = find(run, "textfit: timer"), find(run, "textfit: cooldown"), find(run, "textfit: swing")
    assertEquals("pass", ok.status, ok.detail)
    assertEquals("2 strings, 0 clipped", ok.detail)
    assertEquals("fail", bad.status)
    assertTrue(bad.detail:find("^3 strings, 2 clipped") ~= nil, bad.detail)
    assertTrue(bad.detail:find("[3:12 remaining]", 1, true) ~= nil, bad.detail)
    assertTrue(bad.detail:find("w30 sw29 h14 sh28", 1, true) ~= nil, bad.detail)
    assertEquals("skip", skipped.status)
    assertEquals("not a Hunter (Forte_Hunter not loaded)", skipped.detail)
end)

test("the failure names at most 4 strings, 20 characters each", function()
    local restore = sandbox()
    local regs = {}
    for i = 1, 6 do regs[i] = fs({ text = string.rep(tostring(i), 40), w = 10, sw = 50, h = 14, sh = 12 }) end
    local run = runWith({ { name = "timer", frame = frame("T", {}, regs) } })
    restore()
    local t = find(run, "textfit: timer")
    assertEquals("fail", t.status)
    assertTrue(t.detail:find("^6 strings, 6 clipped") ~= nil, t.detail)
    assertTrue(t.detail:find("[" .. string.rep("1", 17) .. "...]", 1, true) ~= nil, t.detail)   -- 20 chars incl. the ellipsis
    assertTrue(t.detail:find(string.rep("1", 18), 1, true) == nil, t.detail)
    assertTrue(t.detail:find(string.rep("5", 10), 1, true) == nil, "the 5th clipped string is not named")
    assertEquals("fail", t.status)
    local attached = run.textfit.timer
    assertEquals(6, attached.clipped)
    assertEquals(6, #attached.strings)
end)

test("the attach payload is plain data, capped at 80 strings per root, and keyed for fxdev sv", function()
    local restore = sandbox()
    local regs = {}
    for i = 1, 100 do regs[i] = fs({ text = "row" .. i, w = 60, sw = 30, h = 14, sh = 12 }) end
    local run = runWith({
        { name = "timer", frame = frame("T", {}, regs) },
        { name = "options", reason = "options window not built (this suite never opens it)" },
    })
    restore()
    local data = run.textfit
    assertEquals("table", type(data))
    assertEquals(100, data.timer.n)
    assertEquals(80, #data.timer.strings)
    assertEquals("row1", data.timer.strings[1].text)
    assertEquals(0, data.timer.clipped)
    assertEquals("options window not built (this suite never opens it)", data.options.skip)
    local function plain(v, depth)
        local t = type(v)
        if t == "table" then
            assertTrue(depth < 6)
            for k, x in pairs(v) do plain(k, depth + 1) plain(x, depth + 1) end
        else
            assertTrue(t == "string" or t == "number" or t == "boolean", t)
        end
    end
    plain(data, 0)
    for _, s in ipairs(data.timer.strings) do assertTrue(#s.text <= 24) end
end)

test("the suite creates no frame, shows nothing and never raises a check; it also runs in combat", function()
    local restore = sandbox()
    local hits = {}
    local savedCF = _G.CreateFrame
    _G.CreateFrame = function() hits[#hits + 1] = "CreateFrame" end
    local shown = frame("S", {}, { fs(FIT) })
    shown.Show = function() hits[#hits + 1] = "Show" end
    _G.InCombatLockdown = function() return true end
    local run = runWith({ { name = "timer", frame = shown } }, "combat")
    _G.CreateFrame = savedCF
    restore()
    assertEquals(0, #hits, table.concat(hits, ","))
    assertEquals("pass", find(run, "textfit: timer").status)
    assertEquals(true, run.combat)
end)

test("the real roots: every one is built or skipped with a reason, nothing raises", function()
    local roots = TF.roots()
    assertEquals(#TF.ORDER, #roots)
    for i, name in ipairs(TF.ORDER) do
        assertEquals(name, roots[i].name)
        assertTrue(roots[i].frame ~= nil or type(roots[i].reason) == "string", name)
    end
    local restore2 = sandbox()
    local run = S.RunList({ suiteNamed("textfit") }, "textfit")
    restore2()
    for _, t in ipairs(run.tests) do
        assertTrue(t.detail:find("^raise: ") == nil, t.name .. " => " .. t.detail)
    end
    assertEquals(#TF.ORDER, #run.tests)
end)

test("the real Timer display: rows' FontStrings are found (N > 0) and none is clipped in the simulator", function()
    local M, Rows, Casts, D = FX.Timer and FX.Timer.Module, FX.Timer and FX.Timer.Rows, FX.Timer and FX.Timer.Casts,
        FX.Timer and FX.Timer.Display
    if not (M and Rows and Casts and D and FX.Timer.Registry) then return end
    if FX.LoadClassAddOn then pcall(FX.LoadClassAddOn, "HUNTER") end
    if not M.options then M:OnEnable() end
    assertNotNil(D.anchor, "the display is built")
    local o = M.options
    o.enable, o.hide = true, false
    if not D.anchor:IsShown() then D.anchor:Show() end
    local savedRows, savedCasts, savedTime = Rows.options, Casts.options, _G.GetTime
    Rows.options, Casts.options = o, o
    FX.Timer.Registry:AttachStorage({})
    FX.Timer.Registry:Build("HUNTER")
    local base = savedTime()
    _G.GetTime = function() return base end
    Casts.now = function() return base end
    local ok, err = pcall(function()
        Rows:Clear()
        local row = Rows:InsertFromCast("Serpent Sting", "Dummy-1", 12, base - 0.75, base - 0.75, 1, "TargetDebuff")
        assertNotNil(row, "a row was inserted")
        M:Draw()
        local res = TF.Scan(D.anchor)
        assertTrue(res.n > 0, "the Timer's FontStrings were found: " .. res.n)
        assertEquals(0, res.clipped, "clipped in the simulator")
        local found
        for _, r in ipairs(TF.roots()) do
            if r.name == "timer" then found = r.frame end
        end
        assertTrue(found == D.anchor, "the timer root is the display anchor")
    end)
    _G.GetTime = savedTime
    Rows:Clear()
    Casts.now = nil
    Rows.options, Casts.options = savedRows, savedCasts
    pcall(D.RenderIdle, D)
    if not ok then error(err, 0) end
end)
