# In-combat regression campaign, 2026-12-08

Request (owner, 2026-12-07): "test various in-combat cases, there seem to be regressions; make sure
functionality and UI aren't broken." Trigger: his screenshots of the 1.1.2 Spell Timer with every time
column cut off (fixed in 1.1.3).

## Method

Differential scenario testing. Four Sonnet builders (Timer, Cooldown, Options/Core/Messages,
Hunter/Shaman/Warlock) wrote scenario files that drive the REAL scripts (module event frames, tickers,
`Reconcile.LiveReaders` over patched `C_UnitAuras`, injected clocks), print a transcript, and were run on
three trees:

| tree | why |
|---|---|
| `v1.0.10` (`git archive`) | the last version before the 1.1.x UI work: finds 1.1.x regressions |
| `v1.0.7` | before the 1.0.8 refused-cast law and the 1.0.9 Trueshot Aura laws: the 1.0.10 baseline is blind to a regression those two introduced |
| current | the candidate |

Every difference was classified INTENDED (named CHANGELOG sentence) or SUSPECT. A scenario whose test
fails on purpose marked a REGRESSION CANDIDATE.

Practical limits found on the way (so the next campaign is cheaper):
- the simulator costs about 50 ms per frame API call (53.4 ms per `Display:Motion` frame with 10 icons,
  the same on 1.0.10), so a scenario with thousands of frames needs minutes: cap loops, 60-90 s per file;
- `print` is swallowed by the simulator runner, transcripts go to stderr / `io.write`;
- `AdvanceTime` jumps of 1800 s cost about 1 CPU second per simulated second (looked like a hang);
- one simulator at a time (`flock /tmp/fx-wowsim.lock`), a watchdog that kills a run above 600 CPU-s,
  and never `pkill` by pattern (builders killed each other's queued runs).

## Results

### Hunter, Shaman, Warlock, error recorder (252 + 26 + 113 scenario tests)
No regression. Identical to 1.0.10 except the intended lane change of 1.1.2. Covered: the Auto Shot
cycle in combat (reload / aim / shot left / retry / cast interlock), wand Shoot, range edges, the aspect
reminder, default layout of ten cooldown icons against the swing bar and reminder, hawks in combat, the
Shaman totem slots, the Warlock events and plate drag (string `RegisterForDrag`), the error recorder
(one record per error, no recursion), data row-by-row (Strider Kick category 2, Volley, Elemental
Mastery 120 s).

### Cooldown bar (cast to ready flow, drawn state, settings churn)
Identical to 1.0.10: the cast and ready transcript, time text formats, auto-hide, hide out of combat, the
four time-range filters, zero allocation per Motion frame, Motion cost (ratio 1.00). Intended: lane step
18 -> 26 px, `LaneSide`, flip at screen edges, caption hides with lanes, bar text alpha 0.9, scale labels
with units, cross-fade groups per lane, `/fx lock` messages.
**One regression found and fixed (1.1.4):** with a custom icon size under about 22 px a same-lane
neighbour covered the end of the timer text ("0:30" is about 22 px wide and is anchored at the icon's
bottom-left corner). 1.0.10 spaced by bar height. The along-axis footprint of an icon is now never below
`LANE_FOOT_MIN = 24`, the default icon size, so default layouts did not move.

### Spell Timer
The Timer model (Casts, Rows, Reconcile, Laws, Registry, Module) is byte-identical to 1.0.10; only the
drawn state differs (time column +4 px, name column -8 px, header alpha 1.0), all intended.
The 1.0.8 / 1.0.9 laws were checked against v1.0.7:

| scenario | v1.0.7 | 1.0.10 = current | verdict |
|---|---|---|---|
| macro re-press refused (0-3 FAILED, with or without SENT) | live rows greyed or replaced, 4 -> 1-3 rows | all stay NORMAL, `strayFailed` counts | intended (1.0.8) |
| one spell interrupted | the other rows faded too | only that row "gone" | intended (1.0.8) |
| refused DoT, same or other target | row removed or replaced | untouched | intended (1.0.8) |
| interrupted Volley | not tracked | row marked FAILED | intended (1.0.8) |
| Rapid Fire recast after it ended, DoT refreshed longer, Trueshot renewed after combat, renewed beside a permanent sibling | correct | correct | no failure found |
| lower-rank re-application (600 s over 1800 s) | pile of rows | one live row plus one fading husk | intended (1.0.9 superseded-row law) |
| permanent aura (`expirationTime 0`) beside timed siblings | zero-total rows that never leave | one row, leaves | intended (1.0.9 permanent-fact law) |
| Rapid Fire predicted 15 s, real 10 s | pile of 6 rows | 1 live plus 1 husk, learned = 10 | intended (1.0.9) |

**Two older bugs fixed in 1.1.4** (both reproduce on v1.0.7, 1.0.10 and the current tree):
- **`UNIT_DIED` faded the rows of a LIVING target.** Rows keep `unitToken = "target"` after a target
  switch, so the death of mob B (the current target, dead) retired the Serpent Sting row of living mob A.
  The Module's death branch now asks `Reconcile:TokenHoldsRowUnit(row, "target")`: the identity-only
  form of the sweeps' helper (a stamped guid, `row.guid` or the cast's `castGuid`, that differs from the
  current target's guid proves another unit; everything unreadable fails open and fades, as before).
  The sweeps' second step, the target NAME, is deliberately not used for deaths: a dead or unloaded
  unit can answer "Unknown" (the five `test_unit_died` tests seed a made-up guid and caught exactly that).
- **`TIMER_BROKEN` fired once per sweep of a REMOVE husk** (six times per vanished aura, one per 0.5 s
  sweep of the fade window). `Reconcile:SweepRow` now returns `nil` ("no answer, nothing changed") for a
  row already in REMOVE before it asks `Rows:OnAuraAbsent` again. (Placing the guard inside
  `OnAuraAbsent` broke `test_rows`, which calls it directly on a husk that `Rows:Find` returns.)
  Chat is silent by default, so the risk was repeated break sounds / messages for crowd control.

**Hardening (1.1.4, no evidence of a failure):** the Timer's name text now has `SetWordWrap(false)`
like the time text, so a name wider than its column (a narrow bar plus `ShowID`) is clipped on one line
instead of wrapping into a second line that spills out of the 14 px row.

Side finding, not touched: `Rows:Find` returns REMOVE husks, so a confirmed aura of the same spell and
target that arrives within the fade window (about 2.5 s) goes to `OnAuraFact(husk)`, which adopts or
extends but never moves the state out of REMOVE; the next sweep after the husk is deleted inserts a
fresh row. Cast-born rows are not affected (`InsertFromCast` resets the whole row). Not reproduced.

### Options, commands, Messages
Slash commands (in combat, both trees), Profiles, Sound, Messages / Announce and the Options pages
(row dump of 383 old vs 379 current rows). Every difference is intended; nothing raised.

- `/fx help` and bare `/fx` list the commands, unknown words say so (safe for odd input such as
  `%d%s%q`); `/fx status` starts with the summary line; `/fx lock` / `unlock` say what they do; the
  Test Mode texts are plain (1.0.10 printed swapped numbers in its ON line: "9 synthetic rows over 0
  feeders (2 live rows cleared)"; the 1.1.0 line is right: "9 demo rows on 2 bars (0 real rows cleared)").
  `/fx test` refuses in combat, a combat start scrubs the demo, `reset <module>` / `reset all` ask
  first through the real popup.
- Profiles: create, copy, use, tab switching in combat, the Account-wide tab, delete (asks first, falls
  back, last-profile guard), reset rows; the saved-variable shape after a scripted sequence is
  identical to 1.0.10 (schema 3, no default-equal stored keys).
- Sound: six Test buttons (new in 1.1.0), "Repeat (times)", section titles without "(new)", defaults
  identical, one plain chat line for every failing play, repeat cap 9. The row reset icon repaints the
  path and repeat boxes (1.0.10 left 83 stale widgets of every kind after a row reset; the 1.1.2
  repaint fix covers all row kinds, not only dropdowns as the changelog says).
- Messages / Announce (8 of 8 on both trees, transcripts identical): all 95 announce switches ship OFF; a
  whole combat scenario on a default install sends 0 chat lines (raid, party, no group, lockdown); with
  a row's two boxes on, each of 190 switches sends exactly one line on the right channel; lockdown
  sends 0; `CHANNEL11` / `bogus` / empty send nothing; secret, absent or raising `C_ChatInfo` and CVar
  predicates never raise and only a plain true locks.
- Pages removed or added in 1.1.x: `Hunter.ShowLatency` (documented), the class frame-level rows now show
  only for their class, `Cooldown.LaneSide` and the six Test buttons are new, `CooldownStrata`,
  `SplashStrata`, `TimerStrata` became dropdowns; labels, tips and section names were reworded.

**One real bug found, older than 1.1.x, fixed in 1.1.4:** ticking off "Per-character profiles" overflowed
the stack (about 160 "settings listener failed ... stack overflow" chat lines) and sharing never turned
on. The checkbox's change listener calls `P.SetPerCharacter(false)`; the profile switch re-applies every
key, including the mirror key `Profiles.PerCharacter` itself; the empty shared profile every fresh install
has answers the mirror's default (true), which fires the listener again, which switches back, and so on.
A re-entrancy guard in `Pages/Profiles.lua` (the mode is the truth, the mirror only shows it) ends it.
Same on 1.0.10.

Not confirmed (the simulator's per-call cost killed the runs at 300 s): Options layout features (fold
state, tip overlap, tile strip, swatch and checkbox rows) and window mechanics (scroll, fold-all, ESC,
drag, strata); two `Cooldown.BarColor` "widget stale" lines are a simulator artefact (the swatch's
`GetVertexColor` reads white). Latent, identical to 1.0.10, unconfirmed: `LayoutPage` does not re-clamp the
scroll offset after folding every section while scrolled down (a blank view); a Repeat box keeps showing
"12" after the store clamped it to 9.

## Known limits, not fixed (decisions recorded)

| item | on 1.0.10? | why left |
|---|---|---|
| `UNIT_DIED` with NO target selected (token gone) retires every `"target"`-token row, whoever died | yes | needs the event's guid compared with the stamped identity; existing tests pin "the payload content is never compared": a design change, not a bugfix |
| a sibling Trueshot Aura read first by name teaches `Registry.Learn` the sibling's total (`BestDuration` then predicts it) | yes | not seen on the owner's client (`learned["Trueshot Aura"] = 1800.008`); needs a source-unit check |
| leaving combat in the middle of a channel (Volley, Sniper Shot): the post-grace sweep sees no aura, row judged gone 1-2 s early, one bogus `TIMER_BROKEN` | yes | rare; Messages ignores non-CC spells |
| Bestial Wrath has no `noTarget`; it is keyed by the SENT target name | yes | its buff lands on the pet; the real SENT payload cannot be checked in the simulator |
| with auto-hide on (`HideZero`) the bar pulse of the LAST cooldown never shows (the bar hides in the same pass that pops it, the pulse is queued after the early return) | yes | the big splash is a separate effect; ask the owner |
| icon size under 22 px on a VERTICAL bar: lane-0 timer text runs under the lane-1 icon (perpendicular step = icon size + gap) | worse (icons overlapped) | rare; documented in the drawn-state test header |
| alt time format off prints "60.0" at 59.96 s; `MaxTime` above 600 makes "10:00" wider than a 24 px icon | yes | cosmetic |
| Multi-Shot is in the swing bar's cast-interlock set but its data row has no cast time | yes | depends on the real client's cast time; the owner's swing bar is disabled |
| a weapon swap to a slower bow leaves the learned base speed stale (aim slice 0.75 s instead of 0.5 s) | yes | the `BaseSpeed` override works around it |
| zero rows: the Timer anchor stays shown and mouse-enabled (an invisible 256x14 click catcher) | yes | by design (right-click options) |
| a Volley channel might send `UNIT_SPELLCAST_SUCCEEDED` again at its end, restarting the 30 s cooldown window 6 s late | n/a | unverifiable here; owner check |

## Real-client checks only the owner can do
See the ledger (`TODO.md`): complete time column after a restart, the `textfit` suite
(`selftest ooc` + `/reload`), lane spacing, header fade, Volley cooldown restart, Bestial Wrath's header.
