# dev/ — the in-game dev loop (not shipped)

`dev/Forte_Dev` is a dev-only addon (PLAN §11.11, iteration Q): a selftest runner with real-client
suites, a pixel beacon + text panel for screenshots, and a command queue. It is **never released**:
`.pkgmeta` ignores `dev/`, `scripts/release.py` builds from `git archive HEAD addon`, and
`scripts/deploy.sh` only reads `addon/`. The host tool `scripts/fxdev.py` (sibling Q3) deploys it.

## Files

| File | Role |
|---|---|
| `Forte_Dev.toc` + identical `Forte_Dev_Camelot.toc` | `## Dependencies: Forte_Core`, `## SavedVariables: ForteDevDB` |
| `DevStamp.lua` | `ForteDevStamp = "<gitsha>+<utc>"`, rewritten by the host tool on deploy |
| `DevCommands.lua` | `ForteDevCommands = { ... }`, rewritten by the host tool (see below) |
| `Core.lua` | helpers (classifiers), `ForteDevDB`, the `/fxdev` dispatcher, DevCommands runner, event frame |
| `Selftest.lua` | runner: `T.check / eq / truthy / falsy / skip / note / fail`, async `T.step / T.async`, `T.attach(key, table)` (extra plain data on the run), caps, combat arming |
| `Suites/*.lua` | census, api, frames, **textfit**, persistence, data, errors, **motion** (`ooc`, async, last) and combat (`combat`) |
| `Suites/ApiList.lua` | **generated** by `python3 dev/gen_api_list.py` (`--check` = staleness test) |
| `Beacon.lua`, `Panel.lua` | the screenshot surface |
| `CdLog.lua` | the passive cooldown recorder (`/fxdev cdlog`, DevCommands `cdlog 600`), see below |
| `tests/*.lua` | simulator tests |

## `/fxdev`

`selftest [ooc|combat|all]`, `shot`, `status`, `panel on|off`, `run`, `clear`.
`ooc` (default) runs every out-of-combat suite. `combat` **arms** the combat suite: it runs 3 s
after `PLAYER_REGEN_DISABLED` (you create the combat; Forte_Dev never does) and disarms; if an `ooc` run is
still in flight it waits for it. `all` = ooc now + arm. `shot` repaints the beacon/panel, then calls
`Screenshot()` 0.2 s later (or, while a run is still in flight, as soon as it finished, at most 15 s).
`run` re-runs DevCommands. `clear` empties runs/commands (the run id keeps counting) and disarms.
`cdlog [seconds|off|status]` starts a passive recording of `C_Spell.GetSpellCooldown` (see *CdLog*), stops it, or
prints its state (the summary of the last one while idle).

`ooc` is **asynchronous** since the `motion` suite: `/fxdev selftest ooc` answers at once with "still running",
the run is stored in `ForteDevDB.runs` and the beacon's *finished* cell (and *running* cell 3) flip only when the
last step is done (~5 s later; every async step has a hard timeout, a timeout is a FAIL).

## Async steps (Selftest.lua)

A suite function may queue steps that span frames: `T.step(fn)` (runs in order, may call `T.check`) and
`T.async(name, timeout, begin)`; `begin(settle)` starts the work and calls `settle(function(T) ... end)` from a
`C_Timer`/`OnUpdate` callback (the body is a normal check body; `settle()` records nothing). It may return a
cleanup function that runs if `timeout` seconds pass first, which records `name` as a FAIL (`timeout`). Steps
and suites run strictly one after the other. `RunList(list, label, onDone)` returns `(run, pending)`.

## The `motion` suite (Suites/Motion.lua)

Measures on the real client whether the displays move on every rendered frame, without changing any
production function. `motion: frame pacing` (2 s, a shown 1x1 frame's `OnUpdate`: frames, mean fps, min / p95 /
max frame ms, `GetFramerate()`; informational). Then ONE shared window: the demo (`FX.TestMode`: synthetic
cooldown, spell timer and swing rows) is started if it is not already running (and stopped again afterwards,
left alone if it was on), 0.5 s warm-up, 1.5 s sampled from one `OnUpdate`, then the displays' idle `OnUpdate`
scripts are awaited (1 s at most). Observed per display (PASS when the best element moved on >= 90 % of the
comparable frames; detail `moved 243/247 frames (0.98) via icon x fps 164; idle script removed: yes`):

| Test | Observable |
|---|---|
| `motion: cooldown bar moves every frame` | icon `GetPoint` x/y of the first 8 slots |
| `motion: spell timer moves every frame` | `Display.counts.motionPass` (the shipped counter) + row `bar:GetValue()` / flipped fill `GetWidth()` |
| `motion: swing bar moves every frame` | spark `GetPoint` x, fill `GetWidth()`, `GetValue()` on the engine fill (Hunter only) |
| `motion: addon CPU` | informational: `C_AddOnProfiler` `RecentAverageTime` of every loaded `Forte_*` add-on, read before the demo (idle) and at the end of the sampling window (demo): `FX idle 0.012 ms/frame, demo 0.085 ms/frame (1.4% of a 6.06 ms frame @165 fps); dev 0.030; all addons 1.9; app 2.4` (`Forte_Dev` is reported apart, `all addons` / `app` = `GetOverallMetric` / `GetApplicationMetric`). The per-add-on numbers are stored in the run: `runs.-1.motion.cpu`. |

Skips (with the reason): in combat, `TestMode` absent or refusing, module missing / disabled, not a Hunter, no
rows after the warm-up. CPU skips when `C_AddOnProfiler`, its `IsEnabled()` / `GetAddOnMetric`, or
`Enum.AddOnProfilerMetric.RecentAverageTime` (picked by name from the enumerated Enum) is missing, `IsEnabled()` is
false or secret, or no value is readable. The pinned catalog declares the metric as a plain `number` but does
**not** state its unit; `Dev.Motion.METRIC_UNIT = "ms"` (as two third-party profilers treat it; `"ticks"` converts
through `GetTicksPerSecond`) must be sanity-checked against the first live numbers. `idle script removed: no`
after a demo stop is informational (real cooldowns keep the render script alive). Read the numbers with
`scripts/fxdev.py sv dev --path runs.-1` after a `/reload`.

## The `textfit` suite (Suites/TextFit.lua)

Finds visible FontStrings the client truncates (the Spell Timer showed `3:...` for `3:12`: the real client lays an
OUTLINEd string out wider than a plain one, so a string measured before the flag was set wrapped at the colon onto a
second line the 14 px bar cannot show). The simulator lays text out differently, so only the real client can fail it.
One check per ROOT frame, `textfit: <root>`: `timer` (`FX.Timer.Display.anchor`), `cooldown`
(`FX.Cooldown.Display.anchor`), `swing` / `reminder` (`FX.Hunter.Swing.anchor` / `FX.Hunter.Reminder.anchor`),
`splash` (`FX.Cooldown.Splash.anchor`, the Secondary Splash window) and `options` (`ForteXorcistOptionsWindow`, only when
it is already built: the suite never opens it, opening is the `frames` suite's job). A root that does not exist is a SKIP
with the reason (module disabled, not a Hunter, window not built).

Each root is walked iteratively (`GetChildren` + `GetRegions` as varargs, a visited set so a cycle terminates, a hard cap of
4000 nodes). Every FontString that is visible with plain non-empty text is measured under `pcall`: `w`/`h` (its box),
`sw`/`sh` (`GetStringWidth/Height`). **CLIPPED** = `sh > h + 1` (the text needs more height than its box: the
wrapped-and-clipped signature of a fixed-height string with 2+ lines) or `sw > w + 0.5` (wider than its box). A box with an
unset/auto height (`h == sh`) is never flagged. A hidden string is ignored; a secret text is skipped and a secret size
counted as `unmeasured`, never compared.

Result: PASS `<N> strings, 0 clipped`; FAIL `<N> strings, <M> clipped: [text] w.. sw.. h.. sh..` naming up to 4
clipped strings (text cut to 20 chars; the 160-char detail cap may cut the tail, the data below is complete).
`T.attach("textfit", ...)` stores per root the first 80 strings as plain data `{ text (<= 24 chars), w, sw, h, sh,
margin = w - sw, parent = nearest named ancestor or its object type, lines?, clipped? }` plus
`{ n, clipped, nodes, capped, unmeasured }`, so the real paddings can be read from facts. Read it after a `/reload`:

```
python3 scripts/fxdev.py commands selftest ooc    # then /reload (or type /fxdev selftest ooc in the game)
python3 scripts/fxdev.py sv dev --path runs.-1.textfit
```

The suite is also registered for the armed combat run (`textfit-combat`): the same read-only walk, secret texts/sizes
skipped. It never creates or shows a frame, opens a window, types or casts. Tests: `tests/test_textfit.lua` (stub nodes
for the rule, the cycle, the cap, secrets and attach; the real Timer display with an inserted row must report N > 0 and 0
clipped in the simulator). What only the real client can tell: whether anything is really clipped.

In combat only `status`, `panel`, `shot`, `cdlog off|status` and `selftest combat` (arming) are accepted; everything else is refused.

## DevCommands — read this

`ForteDevCommands` runs **once per UI load**, ~3 s after `PLAYER_ENTERING_WORLD` (a fallback fires 5 s after
the module enable if the zone-in event never reaches the frame), **never in combat** (also re-checked before
each entry), at most 20 entries, each through the same dispatcher as `/fxdev`:

```lua
ForteDevCommands = { "selftest ooc", "shot", { verb = "status" }, { lua = "return 1 + 1" } }
```

A `{ lua = "..." }` entry runs through `loadstring` + `pcall`: **the same power as `/run`**. The file is
therefore written **only by the owner's own host tool** (`scripts/fxdev.py commands ...`) and read by the
owner before a `/reload`; nothing else may write it. Results (or the error) land in `ForteDevDB.commands`
as classified strings.

`cdlog 600` / `cdlog off` / `cdlog status` are valid entries (`scripts/fxdev.py commands cdlog 600` writes
`"cdlog 600"`): a 600 s passive cooldown recording that starts with the load (see *CdLog*).

## ForteDevDB (contract shape)

```
{ stamp, build, runId,
  runs = { { id, stamp, build, suite, started, finished, combat, pass, fail, skip, dropped,
             tests = { { name, status = "pass"|"fail"|"skip", detail } } } ... },   -- cap 5, newest last
  commands = { { t, verb, ok, detail } ... },                                       -- cap 30
  nonce = { value, check, written, stamp } }                                        -- persistence suite
```

Additive keys beyond the contract: `runs[].build`, `runs[].dropped` (results past the caps), `nonce`.

Only plain strings/numbers/booleans are stored — every live value goes through `FX.Probe.K` /
`FX.Compat.PlainOrNil` first. Caps: 30 recorded failures and 150 recorded entries per run, 160 characters per
detail (the client stops reporting errors after 100 per session); the pass/fail/skip counts keep counting.
The recorder adds `cdlog` (rows, cap 4000) and `cdlogSummary`, both written only by a `cdlog` recording (see *CdLog*).

## CdLog — the passive cooldown recorder (CdLog.lua)

Question it answers: what do `C_Spell.GetSpellCooldown`'s `isActive` / `isOnGCD` / `isEnabled` and its
`duration` / `startTime` really do on WoW Forever (a wand `Shoot` or the GCD may be reported in a way the engine
misreads)? The owner just plays; the next session reads SavedVariables. Nothing is typed in the game:

```
scripts/fxdev.py commands cdlog 600      # arm: a 600 s recording starts ~3 s after the NEXT login / reload
scripts/fxdev.py reload                  # (or the owner relogs) -> recording; the owner plays
scripts/fxdev.py commands                # disarm (no arguments clears DevCommands.lua) ...
scripts/fxdev.py reload                  # ... this reload finalizes + flushes: PLAYER_LOGOUT stops the recording
scripts/fxdev.py sv dev --path cdlogSummary
scripts/fxdev.py sv dev --path cdlog     # the rows
```

`Dev.CdLog.Start(seconds)` / `Stop()` / `Status()`; seconds 1-3600, a second `Start` only moves the deadline.
DevCommands run once per load, so a `cdlog 600` entry restarts (and clears) the recording at every load until it
is removed (`fxdev.py commands` with no arguments): disarm before the reading reload, or that reload's own load
starts a new, empty recording after the old one was flushed to disk.

**Recording** = one frame whose `OnUpdate` and events exist ONLY while recording (Stop removes both; events are
registered at Start, never at file top). ~10 Hz, skipped while the player is dead. Sampled: every name in
`FX.Cooldown.Engine.tracked` plus `Shoot` and `Auto Shot` (the English name on an English client, the data row's
rank id on a localized one, like `Forte_Cooldown`'s `readKey`). A row is stored only when `isActive`, `isOnGCD`,
`isEnabled`, the plain duration (rounded to 0.01) or the NUMERIC verdict (`startTime + duration` still ahead of
`GetTime()`; the only way a `startTime` change counts) differs from the spell's previous sample; the first sample
of a spell is stored once as a baseline (`base = true`). The pass allocates nothing of its own when nothing changed.

`ForteDevDB.cdlog` = chronological array capped at 4000 rows (once full the oldest row table is removed and reused,
so SavedVariables stay bounded). Every row has `t` (GetTime, 0.01), `ev`, `combat`:

| `ev` | fields |
|---|---|
| `cd` | `name`, `active`, `gcd`, `enabled`, `dur`, `start`, `secretNumbers`, `base?`, `secretFlags?` (a nil field = secret or absent) |
| `cast` | own `UNIT_SPELLCAST_SUCCEEDED`: `name` only when the id is plain, `secretId = true` when it is secret (ids are never stored) |
| `auto+` / `auto-` | `START_AUTOREPEAT_SPELL` / `STOP_AUTOREPEAT_SPELL` |
| `combat+` / `combat-` | `PLAYER_REGEN_DISABLED` / `PLAYER_REGEN_ENABLED` |
| `start` / `stop` | `seconds` / `reason` (`done`, `off`, `logout`) |

**Summary** (on Stop; `/fxdev cdlog status`; `ForteDevDB.cdlogSummary`, also written at `PLAYER_LOGOUT`, so a
reload while recording still flushes it): `{ v, reason, planned, started, ended, elapsed, wall, stamp, build, rows,
rowCounts, dropped, readErrors, spellCount, flipMoments, spells = { [name] = { changes, periods, min, median, max,
longest, censored, open, secretNumbers } } }`. `periods` = closed `active = true & gcd = false` periods that began
at an observed change; `longest` also covers a period still open at the end or already running at the baseline
(`censored` counts closed ones of that kind); `flipMoments` = moments where >= 4 distinct spells changed `active`
within 50 ms. It is computed over the retained rows only (`dropped` says how many the ring pushed out).
Read one spell with `sv dev --path cdlogSummary.spells.Shoot`.

Panel: while recording the panel shows `cdlog: recording 312 s left, 57 rows` (repainted every 2 s and on `shot`).
Auto-stop: the OnUpdate deadline plus a `C_Timer` backup. Safety: no chat, nothing typed, nothing protected.
Tests: `tests/test_cdlog.lua` (stubbed clock / cooldown API / frame through the `CdLog.now / read / tracked /
isDead / inCombat / createFrame` seams). What only the real client can tell: what the flags and numbers really do
(that is the point), the true row rate of a long session, whether `OnUpdate` really fires every frame.

## Beacon (top-left, 16 cells of 6 UI units, 96x6, strata TOOLTIP)

cell 0 magenta, cell 15 cyan; cells 1–14 black = 0 / white = 1: **1** in combat, **2** in a group,
**3** selftest running **or the combat suite armed and waiting**, **4** a run finished since load,
**5** the last run had a failure, **6** `FX.Errors.sinceLoad > 0`, **7–14** low 8 bits of `runId`
(cell 7 = most significant). Cells are colour textures tinted by the same 0/1 colour (idempotent), so the
texture API (`GetVertexColor`) reports each cell's colour. The panel (stamp, build, suite, counts, first 12
failures of up to 3 wrapped lines each, last 5 recorded errors, last 3 `ForteDevDB.commands` results with ok +
detail, so a DevCommands `lua` result is readable from the screenshot) sits under it; `/fxdev panel off` hides
only the panel. Repaint is
event-driven (run events, `PLAYER_REGEN_*`, `GROUP_ROSTER_UPDATE`, `shot`); there is no `OnUpdate`.
Cell 6 only changes on a repaint, so poll with `shot`.
While a `cdlog` recording runs the panel gains one line, `cdlog: recording 312 s left, 57 rows` (clipped like the
others, repainted every 2 s by the recorder and on `shot`; the recorder's `OnUpdate` is the only repaint timer).

## Safety

No chat, no addon messages, nothing protected or gameplay (no cast, target, move, reload). The only text
output is the local chat frame answering a typed `/fxdev` (plus the `Test Mode: ON/OFF` echo `FX.TestMode`
prints locally when the motion suite starts/stops the demo; the demo is refused in combat and the suite never
asks then). In combat only the armed combat suite's READ assertions run. `tests/test_safety.lua` puts
tripwires on the chat/gameplay globals through a full run.
The recorder adds nothing to this surface: no chat, no addon messages, nothing typed, nothing protected; its
events and `OnUpdate` exist only while a recording runs (`tests/test_cdlog.lua` puts the same tripwires on it).

## Simulator

```
scripts/dev_sim.sh                         # builds /tmp/fx-dev-addons (symlinks: addon/Forte_* + dev/Forte_Dev)
scripts/dev_sim.sh run-tests Forte_Dev     # build + run the Forte_Dev tests (flock'd, one sim at a time)
python3 scripts/api_lint.py dev/Forte_Dev  # api_lint scans addon/ by default; dev/ needs the explicit path
python3 dev/gen_api_list.py [--check]      # regenerate / verify Suites/ApiList.lua
```

`scripts/gate.py` does not know `dev/` (it globs `addon/Forte_*`): the dev tests, toc-twin check and
syntax check are run separately. The simulator is not the client: `Screenshot()` is absent there and live
spell names differ, so those two suite checks fail in the sim by design (the sim test exempts them).
The simulator also delivers no `OnUpdate` and no `C_Timer` callback inside a test, so `tests/test_motion.lua` and
the async tests in `test_runner.lua` fire every frame and timer by hand through the suite's seams
(`Dev.Motion.after / newDriver / buildTargets / testMode`); the full `ooc` runs in `test_suites.lua` /
`test_safety.lua` leave the async `motion` suite out. What only the real client can tell: that `OnUpdate`
really fires every frame, the true frame times, and that the widgets' read-back values really change.
`tests/test_cdlog.lua` drives the recorder the same way (clock, cooldown API, frame and events stubbed by hand through
`Dev.CdLog.now / read / tracked / isDead / inCombat / createFrame`).
