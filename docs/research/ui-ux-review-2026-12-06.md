# UI / UX review, 2026-12-06 (build 1.0.10)

Method: the real add-on in uiforever (Forever 1.60.1.70450 emulation, Hunter), full-screen game view at 100 %,
every options page captured at 4 scroll positions, the HUD with the Timer demo feed, the slash-command output
captured through `FX.Print`, and a source scan of every player-facing string in `addon/*/Pages/*.lua`.
Not covered: a real client (tooltip clamping, fonts), the Warlock / Shaman / other class pages, non-English
locales beyond the data names.

Severity: **A** = a bug or a defect the player trips over, **B** = clear friction, **C** = polish.

## A. Bugs / defects (planned fix: yes)

| # | Finding | Evidence | Planned fix |
|---|---|---|---|
| A1 | **Tips text overlaps itself** on every page with a long tip (Party/Raid, Self Messages, Sound, Advanced, Cooldown, Hunter Tools). `s.TEXT` advances the cursor one fixed row per tip, however many lines it wraps to. | `Forte_Options/UI/Window.lua` `s.TEXT` (`rowStep` only), `Widgets.lua` `W.TIPS_LINE` (height = `C.ROW_H`); screenshots of Party/Raid and Advanced | Measure the wrapped height (`GetStringHeight`, with a character-count estimate when it answers 0, as the sim does) and advance by it; test with a 400-character tip that the next row starts below it |
| A2 | **Developer notes in player-facing text**: about 170 tooltip/tip lines cite source files and line numbers (`Forte_Timer.lua:1049-1056`, `(:359)`, `FWL.CD_SPLASH3`), about 137 say "the original" / "the source" / "Xus", plus `PLAN.md §1`, `docs/refs/`, "launch-day probe", "survey Gap-12", "ShaysBell x2". Worst pages: Party/Raid (64 + 36), Spell Timer (51 + 14), Sound (23), Cooldown (27 + 9), Warlock (28). | grep of `addon/*/Pages/*.lua` (counts in the ledger); screenshots of Party/Raid, Sound, About, Profiles, Advanced | Rewrite every tip and tooltip in plain player language (what it does, default, when it matters); move the provenance into code comments. Add a lint to the gate: no `\.lua:\d`, `(:\d`, `PLAN.md`, `docs/`, `launch-day`, `(new)` in page strings |
| A3 | **`/fx`, `/fx help`, `/fx ?` and any unknown word print one line** ("1.0.10 -- /fx status"). No command list; `/fx options` (the main command) is not mentioned anywhere in chat. | `FX.OnSlash` in `Forte_Core/Core/Init.lua` | `/fx help` (and `/fx` and unknown words) list: `options`, `lock`, `unlock`, `status`, `timer ...`, `errors`, `reset`; one line each |
| A4 | **Frame level is a free-text box** ("MEDIUM"), one per module (Cooldown, Splash, Spell Timer, Hunter, Warlock...). A typo is silently wrong; the valid words are only in a tooltip. | Advanced Options page | Use the existing dropdown widget (`SEL`, as Bar mode does) with the valid strata |
| A5 | **Cooldown-bar icons collide**: cooldowns that end close together sit on top of each other and hide each other's timers (four icons stacked at 2 s / 4 s / 21 s / 27 s). | HUD capture, Cooldown bar | Spread overlapping icons vertically (stagger rows) or nudge apart on the log scale; needs a design pass with you |
| A6 | **Tooltip of the Profiles tab is clipped** by the title bar; right-edge tooltips run off screen in the emulator. | Profiles page capture | Unverified on a real client (the game's tooltip frame clamps itself); check once on yours before touching |

## B. Friction (planned fix: proposed, your pick)

| # | Finding | Proposed fix |
|---|---|---|
| B1 | **Bar text contrast** on the Spell Timer. CORRECTION (same day): the light-blue text in my capture came from a saved `ColourNormal` in the emulator's test profile; the shipped default and the owner's profile are white (`Skin.NormalColor` 1,1,1,1; the owner's own screenshots show white). What remains true: white text on the yellow and red bars is still weak against busy scenery, and the group headers are faint. | Done in 1.1.0: white text + black outline on the times and names, near-white (0.92) outlined group headers. A saved colour still wins |
| B2 | **Cooldown-bar scale labels** "0 / 1 / 30 / 60" are nearly invisible and have no unit. | Brighter, "s" suffix, fewer labels |
| B3 | **Options: the tile grid takes about 45 % of the window**, so a page shows 6-8 rows; the tile grid also lists 6 Warlock-only tiles (dimmed) on a Hunter. | Smaller tile strip (one row, or a left column); hide other classes' tiles |
| B4 | **Tips block on every page** pushes settings down. | Collapsed by default after the first visit, or a single "?" row |
| B5 | **Checkbox far from its label** (label left, checkbox at the far right of a wide column). | Checkbox first, label after it |
| B6 | **Confusing similar names**: "Splash ready cooldowns" (Cooldown page: the pulse at the bar end) vs "Enable Secondary Splash icon" (the big movable icon). This is the confusion behind GitHub issue #1. | "Pulse icon when a cooldown is ready" and "Big splash icon (movable)" with a one-line description each |
| B7 | **Wording**: "Space" next to "Spacing"; "Hide timers longer than" + "Longer than (seconds)"; "Held back timers visible for (s)"; "Hide until the last 30 s" with the number in the label; "Use power of" (truncated); "Splash icon active scale"; "(new)" markers; "Spell on cooldown Warning". | One consistent noun per setting; units in the control, not the label |
| B8 | **Colour rows show raw numbers** ("1.00 1.00 0.00 1.00") beside a tiny swatch. | Swatch only (the hex or the numbers in the tooltip) |
| B9 | **Sound page**: raw file paths, no way to hear a sound, "Repeat" sits oddly under the path. | A "Test" button per sound; Repeat beside the path |
| B10 | **Hunter Tools labels carry explanations** ("Aim window (right end, standing)", "Melee-weave line (room for a 1.5 s GCD before the shot)", "Latency strip (needs launch probe)"). | Short label; explanation in the tooltip; hide the inert "Latency strip" row until it works |
| B11 | **`/fx lock` and `/fx unlock` say "cooldown display"** while the tips say they move the whole stack. | Say what was locked ("all Forte bars locked") or make the message match |
| B12 | **`/fx status` is a ~40-line diagnostic dump** with no summary line. Good for bug reports, poor for players. | A 3-line summary first ("Everything reading normally: ..."), the rest under `/fx status full`; keep the full text in bug-report instructions |
| B13 | **Test mode refusal text** mentions "launch-day probes". | Plain sentence ("run /fx test out of combat") |
| B14 | **Profiles tab named "ForteXorcist"** for the account-wide profile; "Delete ForteXorcist (account-wide)" sits next to "Use ..." with no distinction. | Name it "Account-wide"; put the destructive button apart / red |

## C. Polish

- The Splash tips are hard-wrapped mid-sentence into 7 short lines.
- Section header recycle icons are tiny and unlabelled (the tips explain them).
- Page area scrolling is slow (a wheel notch moves about 6 px).
- Empty space under short pages (About, General).

## Checked and fine

- About reads the live build through `GetBuildInfo` (the "70450" is the emulator's own number).
- Splash and Self-message defaults match their tips (Splash `Enable` is off by default; the emulator profile had it on from my tests).
- Every option page loads without a Lua error; Test Mode refuses cleanly in combat.

## Plan

1. **Tier A now** (bugs, no design decisions): A1 tips overlap, A2 plain-language rewrite + lint, A3 `/fx help`, A4 strata dropdown. A2 is a copy pass over ~340 strings split by file between builders, reviewed by me page by page.
2. **Tier B with your picks**: B1, B2, B6, B7, B11, B13 are cheap and safe (I recommend all six); B3, B4, B5 change the window layout (a design call); B8-B10, B12, B14 are small.
3. **A5 and B3** need a short design pass with you (screenshots of two or three options each).
