# WoW Forever: changes 2026-11-28 .. 2026-12-05 (builds 71139 -> 71309)

Researched 2026-12-05. Read-only research: no repo file other than this report was touched, `/tmp/wowsims-forever` and `mythicsim-forever-engine` were only read with `git log`/`git show` (no pull).
Baseline = `forever-changes-2026-11-27.md` (builds 71091/71139, Blizzard notes up to 11-25). Nothing from that report is repeated here.

Source shorthand:
- `HF` = https://us.forums.blizzard.com/en/wow/t/2403040.json (topic now titled "Forever Hotfixes - December 4, 2026", 19 posts). New posts: **17** (2026-12-01, note dated Dec 1), **18** (2026-12-04, note dated Dec 3), **19** (2026-12-05, note dated Dec 4). Post 1 is the rolling compilation.
- `WS:<sha>` = https://github.com/wowsims/forever/commit/<sha> (663 commits since 11-27 in the local clone, HEAD `2c0626a7e0` of 2026-12-05 16:27 +0100; GitHub API with `since=2026-12-05T10:00:00Z` returned the same head).
- `ME:<sha>` = local `mythicsim-forever-engine` (sage3648/forever; 93 commits since 11-27, no GitHub URL checked).
- Times from git are commit-local (+0100 unless noted).
- Confidence: **P** Blizzard note, **G-DB** value read from a wowsims data commit message, **G-msg** wowsims/engine commit text, **M** third-party log measurement quoted by those commits, **F** player post, **I** my inference.

## Executive summary

1. **Builds.** 71139 stayed live 11-25 .. 12-04. **71309** appears in wowsims on 12-05: `WS:6cec822531` (merge of PR #1401, 12-05 01:45) and `WS:a04bfc5175` (12-05 07:03): "Build 71309 holds the class tuning of 2026-12-04 in its game files, with hotfixes up to push **114715** from the raidbots 71309 file." No Blizzard note names a build number or a 71309 change list (P: absence). 71309 content beyond the 12-04 hotfix is only visible as data movement (see Rogue row in section 2).
2. **The big one: 2026-12-04 Hunter nerf (HF post 19).** Strider Kick now shares a cooldown with Aimed Shot and Multi-Shot; Arcane Shot -30%; Hunter's Mark 143 -> 90 RAP; Trueshot Aura 100 -> 90 RAP; Lone Wolf 20% -> 15%; **Volley gets a 30 s cooldown**; Summon Hawk damage -25%. Exact text in section 1.
3. **Nothing new on:** Rapid Fire, Berserking, Bestial Wrath, Rapid Killing, auto-shot/wand/ranged swing, GCD, racial abilities (except Undead Touch of the Grave, section 1), item on-use effects. No Blizzard change to them in Dec 1/3/4 notes (P: absence; I searched the three entries word for word).
4. **Aura-persistence fixes (relevant to Spell Timer assumptions):** Dire Maul Tribute buffs no longer persist through death (12-03); Demonic Aegis no longer drops Demon Skin/Armor on instance enter/exit (12-03); Demonic Sacrifice no longer lost at login with a Demonic Pact pet (12-01).
5. **Cooldown fix:** Shank's cooldowns are now reset by Preparation (12-03).
6. **Addon API / secret values / combat lockdown / UnitAura / UNIT_SPELLCAST_***: no Blizzard note and no wowsims/engine commit about them in the window (section 1c). The GUID realm-ID obfuscation question from 11-27 is **still unanswered** (UNVERIFIED).
7. **Pending tooltip error:** Blizzard says "The tooltip for these [Aimed Shot / Multi-Shot] will be updated in a future hotfix". Tooltip-scraped cooldowns for those two spells are wrong until then.

---

## 1. Blizzard hotfix notes after 2026-11-27 (HF)

### 1a. Entries, exact wording of everything that touches the requested topics

**December 4, 2026 (HF post 19, created 2026-12-05)** - Hunter, in full:
- "*Developers' notes: We're reducing the damage done by all Hunter specs. This will also reduce their burst potential in PvP.*"
- "Strider Kick now shares a cooldown with Aimed Shot and Multi-Shot. The tooltip for these will be updated in a future hotfix."
- "Damage on all ranks of Arcane Shot reduced by approximately 30%."
- "Hunter's Mark now grants 90 Ranged Attack Power at max rank (was 143), with lower ranks reduced proportionately."
- "Trueshot Aura now grants 90 Ranged Attack Power at max rank (was 100), with lower ranks reduced proportionately."
- "Lone Wolf now increases damage done while the Hunter has no pet by 15% (was 20%)."
- "Volley now has a 30 second cooldown."
- "Summon Hawk damage reduced by approximately 25%." *Developers' notes: "This change accounts for an unintended increase to pet damage that was part of a previous fix."*
- Other 12-04 lines (no tracker relevance): Blackmaw Hold "Elder Bloodmane's Purge spell can no longer remove player buffs"; Reginald Windsor immune to Sap in "The Great Masquerade".

**December 3, 2026 (HF post 18, created 2026-12-04)** - relevant lines:
- "Fixed an issue where Dire Maul Tribute buffs were persisting through death."
- Paladin Retribution: "Eye for an Eye was dealing damage to the Paladin's current target, instead of the target that struck them"; "...was dealing damage when the Paladin was critically healed by a Heal over Time effect"; "Sanctified Judgements talent was restoring more Mana than intended when talented into Benediction".
- Rogue Assassination: "Relentless Strikes was being treated as if it were always 5/5". Subtlety: "Shank's cooldowns was not properly reset by Preparation."
- Warlock Demonology: "Demonic Aegis was causing Demon Skin and Demon Armor to fall off when entering and exiting instances."
- Items: "Discombobulator Ray was not dismounting targets."

**December 1, 2026 (HF post 17, created 2026-12-01)** - relevant lines:
- "Stamina now provides 15 health per point (was 10)... above 20 points"; "Health granted by bandages, food, and healing potions... increased by 25%"; "Mana gained from drinks increased by 25%" (same in PvP section).
- Druid: "Demoralizing Roar now correctly taps targets"; Feral: "Feral Charge (Cat) was causing Prowl to break when the result was No Path Available or No Line of Sight."
- Mage Arcane: "Frostfire Bolt was gaining two times the normal benefit from Arcane Blast stacks"; "Blizzard was still rolling for Clearcasting activations at lower ranks and rolling twice on max rank". Fire: "casting Pyroblast back-to-back caused the second Pyroblast to still benefit from your active Heating Up stacks minus 1." Frost: "Fingers of Frost no longer rolls 1 time for every target struck by an Area of Effect. It now rolls 1 time per wave of Blizzard."
- Priest: "Soulstone would not trigger for a Priest with Spirit of Redemption... should now be available after Spirit of Redemption ends"; "Shadow Focus now increases the chance that your Mana Burn spell lands."
- Rogue: "Hack and Slash talent was failing to reapply correctly after resurrecting in a battleground"; "Sap no longer has a chance to increase your weapon skill."
- Shaman: "Windfury Totem was not granting its increase to attack power on the attack."
- Warlock: "succubus and incubus were not getting the correct spell critical strike chance"; Affliction "Wrack was being pushed to player's action bars whenever they learned it or changed specializations" (action-bar auto-placement bug); Demonology "players would lose their Demonic Sacrifice buff whenever they logged in and had a pet active from the Demonic Pact talent"; Destruction "Bane of Havoc would fail to continue functioning under certain conditions such as changing your Bane of Havoc target while the original target was not dead".
- Items: "Fixed an issue where some Bleed effects on items like the Barman Shanker were incorrectly flagged to interact partially with the target's armor."; "The Plated Armorfish no longer has its Armor multiplied by Bear Form and Dire Bear Form."; Magician's Cord / Don Rodrigo's Band class and unique-equip changes.
- PvP: "Frigid Power is now categorized as Magic and can be dispelled."
- Races, Undead: "Touch of the Grave can no longer activate on targets affected by breakable crowd control or roots, such as Frost Nova."
- Dungeons/Enemies: Blackthorne's Ward "can no longer be purged by ordinary dispel effects"; Muculet Rot effect reduced; enemy damage +10% (dungeons 50+) / +20% (outdoor).

### 1b. Topic checklist (as asked)

| Topic | Result in HF 12-01 / 12-03 / 12-04 |
|---|---|
| Spell durations | No duration change in any of the three notes. (The 11-25 Oath of Light 60 min is in the previous report.) |
| Cooldowns | Volley 30 s (new); Strider Kick/Aimed/Multi shared cooldown; Shank reset by Preparation. |
| GCD | Nothing. |
| Talents renamed/removed/added | None. Lone Wolf value, Relentless Strikes (bug), Sanctified Judgements/Benediction (bug), Shadow Focus now affects Mana Burn hit. |
| Racials | Only Undead Touch of the Grave restriction (12-01). |
| Hunter: Rapid Fire, Berserking, Bestial Wrath, Rapid Killing | Not mentioned. |
| Hunter: Trueshot Aura, Hunter's Mark | Reduced (see 12-04). |
| Hunter pet/hawk | Summon Hawk damage -25% (12-04). No timer/count/duration change stated. |
| Auto Shot / wand / ranged swing | Not mentioned. |
| Item/trinket on-use | None on-use. Bleeds on items (Barman Shanker) flagged to ignore armor; Plated Armorfish bear-form armor. |
| Addon API (secret values, UnitAura/GetUnitAuras, UNIT_SPELLCAST_*, spell-icon APIs, combat lockdown) | **Nothing** in the three notes. |

### 1c. Forum search for newer threads
Discourse search `search.json?q=Forever hotfix order:latest` (2026-12-05) returned only player threads: 2440278 (hunter nerf complaint, 15:41 UTC), 2440286 (quit post), 2440217, 2435340. No new Blizzard patch-note or hotfix thread besides 2403040. Player posts (F) say the 30 s Volley cooldown and the Strider Kick change "destroyed a rotation/play style" (post in thread 2440278, 15:02 UTC). Not Blizzard confirmation of anything.

---

## 2. wowsims/forever commits since 2026-11-27

### 2a. Data pushes that touch `assets/db_inputs/spell_store_inputs.json` (the only DB-input file touched for class/spell rows)
| Commit (time) | What |
|---|---|
| `WS:d04c9801ad` (11-27 19:06) | Items 71139 "hotfixes as of 2026-11-27". No body. |
| `WS:1dc8b41ab2` (11-30 21:35), `WS:441eb7b62d` (12-01 10:59), `WS:7a4837135e` (12-02 09:09), `WS:ae091602a7` (12-03 11:44) | Items 71139, "hotfixes as of <date>". No body. File changes are byte-count only (store goes 896595 -> 896694 -> 896807 -> 896689 -> 896607 bytes). |
| `WS:ffc604eaf4` (12-01 08:57) | Item data: **Gnomish Battle Chicken** summons a chicken for **90 s**; chicken swings every 2.0 s; Battle Squawk once (+5% attack speed for **240 s**); **Chicken Fury every 15 to 30 s**, flat 100 swing damage and +100% attack speed (174 reports, EV-0241). Rows moved into the item database. |
| `WS:5c80cdfca9` (12-02 19:58) | Not a game change. Sim now reads SpellProcsPerMinute: Lord Sakrasis' Scepter (Holy Smite 1326019, 2 ppm, priced on cast time, 1.5 s minimum) and Runewood Brooch 269741 (1.6 ppm per `WS:ad37d9ea27`); previously fired "always". |
| `WS:140dffa291` (12-03 16:04) | Consumable **Dark Rune 20520** (cast 27869): 1200 mana (0.5 variance), 800 Shadow damage to user, conjured category **1153, 2 min cooldown**; rows equal Demonic Rune 16666. |
| `WS:8986b8fce4` (12-04 08:29) | **All classes, racials and shared rows 71091 (push 114405) -> 71139 (push 114670)** from the raidbots file of 12-04 01:13 UTC. Tier 1 set bonuses retargeted: hunter 3pc takes every trap; Arms/Fury 5pc Bloodrage; Protection 3pc Challenging Shout, 5pc Last Stand; Guardian 3pc Challenging Roar, 5pc Barkskin; Restoration druid 3pc Rebirth; Elemental 5pc Lightning Mastery; mage 5pc Arcane Power, Combustion and Fingers of Frost. **Feral Charge (Cat) gains ATTR_EX_1_NO_STEALTH_BREAK** (keeps Prowl). Wildstalker trap bonus and Grovekeeper Raiment's lost Barkskin cooldown moved their AllItems rows. "push 114504's ExpectedStat change is a known issue in game" (not imported). |
| `WS:d847055372` (12-04 20:15) | **Hunter hotfixes 114529, 114553, 114597** (below the store's 114670 stamp but missing from the 01:13 raidbots file; rebuilt from game cache 12-04 20:05 plus raidbots 18:57 UTC, both build 71139). Exact rows below. |
| `WS:893e47bdd9` (12-05 00:06) | Items 71139 "hotfixes as of 2026-12-05". |
| `WS:a04bfc5175` (12-05 07:03) | **Build 71309**, push 114715: every class, racials, shared rows. Rows the sim reads "as they are": Rogue Eviscerate, Garrote, Rupture, Deadly/Instant Poison, Mutilate, Hemorrhage, Aggression 10/20/30, Dual Wield Specialization 50/100; Paladin Righteous Fury 80% threat, Seal of Fury 100% absorb, Seal/Judgement of Fury and Holy Shield damage+coefficients, Holy Shock, Oath of Light, Improved Righteous Fury 4/8/12; Priest Shadow Weaving 3%, Improved Mind Flay 18/35; Druid Lacerate, Natural Reaction, Thick Hide (3 armor/defense point); Shaman Call of Thunder cost, Lightning Mastery cooldown. New code: Maelstrom Weapon takes spell hit from talent effect 4 and Lightning Bolt damage per stack from effect 5; a Boot Knife proc gives a **10 s buff** whose cost modifier lowers the next finisher's energy. |
| `WS:b3888c6dcb` (12-05 07:55) | Items 71309 "hotfixes as of 2026-12-05". |

Item-side commits (`questie_db.json`, `questie_quests.json`, 11-30 `WS:b6537a17cd`, `4342836b94`, `89dcdd58c3`, `281dccdf9d`, `8385de6104`, 12-05 `WS:5e62aa94a3`, `WS:a3ba7781e3`) are drop/quest-source data only; no spell data.

### 2b. Class spell groups changed, with numbers (from `WS:d847055372`, G-DB)
| Spell | Old -> new |
|---|---|
| Arcane Shot | every rank -30% (rank 8: 280 -> 196) |
| Hunter's Mark RAP | 26/59/98/143 -> 15/35/60/90 |
| Trueshot Aura RAP | 50/75/100 -> 45/65/90; the two low ranks 20/35 -> 15/30 (the five-rank list is 15/30/45/65/90 in `ME:2b2adaa0`) |
| Lone Wolf | 20% -> 15% (pet-less damage is divided by 1.15) |
| Summon Hawk (dive bomb) base damage | 32/47/85/108 -> 24/35/64/81; share of ranged AP 5% -> 4% |
| Volley | **30 s cooldown, category 2521** |
| Strider Kick | **8 s category cooldown in category 2**, which Aimed Shot and Multi-Shot share: a Strider Kick holds both for 8 s, either of them holds Strider Kick for **6 s** |

Side effect noted in the commit: every class's CharacterStats line moves with Trueshot Aura's RAP; the character-sheet Hunter's Mark literal follows HuntersMarkValue to 90.

Server-side only (no game-file row): `WS:f0bc8b8ac3` (12-04 21:13) "A hawk's swing takes 2.5/112 of its attack power after the 2026-12-04 hotfix": from 4 reports (1,421 normal hits, Unleashed Fury 5/5, Focused Fire 2/2) the AP part fell from 2.5/60 to 2.5/112 per point (AttackPowerPerDPS 60 -> 112) (M).

Build 71309 non-Blizzard-note change: `WS:be54daa910` (12-05 09:47) "Build 71309 raised the base damage of Eviscerate, Garrote, Rupture, Deadly Poison and Instant Poison", AP shares scale by Eviscerate 1.113, Garrote 1.185, Rupture 1.175, Deadly Poison 4/3, Instant Poison 1.205 (EV-0086, M). `WS:6812d0b789` (12-05 07:17): "Death Mark's cap $coup's factor of 1.5" (Rogue; read only the title). **No Blizzard note covers these 71309 Rogue numbers.**

### 2c. Other class/proc findings that pair with the Blizzard notes (G-msg / M)
- 12-01 note mapping: Spirit regeneration changes and Stamina 15 hp (`ME:7eee1bdb`, `WS:3be2d923ca` "Stamina gives players 15 health per point above 20"). Fingers of Frost rolls once per Blizzard wave / once per Cone of Cold; Arcane Concentration rolls once per Blizzard cast (`ME:7eee1bdb`).
- PRs #1415 and #1416 (`WS:963b95e07f`, `WS:2c0626a7e0`, 12-05) are evidence/AP-share only. `WS:f17764d0dc` (12-05 14:35): **no white swings while Volley channels**: "Auto Shot shoots none. Their swing timers keep running, so a swing that came due lands when the channel ends, and a channel cut short gives it swings their times back." Measured on 40 reports (EV-0265): 1 swing in 1,249 s of channels vs 3,042 expected (M). This is the only item in the window about ranged-swing behaviour; not a Blizzard statement.
- `WS:3118b3f1f9` (12-05 14:15): presets after the hotfix keep "Rapid Fire still waits 5 s" (sim opening logic, not a game change). SV Weave drops Strider Kick for Survivalist's Discipline; MM takes a Raptor instead of Lone Wolf; sims at 60/180/300 s: SV Weave max weave 1122.9->1140.0 / 1075.6->1089.7 / 1068.2->1072.1 DPS.
- `WS:554a347eca` (PR #1419, 12-05 15:07) presets: Elemental Sharpening Stone and Brilliant Mana Oil cannot be had in game, so weapon imbues move to the best attainable; Elixir of Greater Strength replaces Scroll of Strength IV.
- Seal damage and weapon procs (ME:e4f7e96b, 12-05 16:25): public Forever logs show Shadow Oil on 14.2% of landed white swings (321/2,261) with or without Seal of Righteousness/Fury; both seal damage spells now carry Suppress Weapon Procs "under Forever's rules" (M, from a Discord report). Not Blizzard-confirmed.
- Warrior Sunder Armor castable whatever holds the armor category (ME:d7159cb0, 12-05): 73 casts in 28 reports under Expose Armor all rolled hit and none applied; engine models it as always available (M). Mocking Blow fixture `ME:6e8774b7`.
- `WS:3c4116c128` (12-04): Dragonbreath Chili's breath takes full spell power (sim fix).

## 3. mythicsim-forever-engine (read-only `git log --since=2026-11-27`)
Only commits that carry durations/cooldowns/timers:
| Commit (time) | Statement |
|---|---|
| `ME:2b2adaa0` (12-05 07:42) | "Hunter tuning of 4 December 2026 from live hotfix push 114597": Arcane Shot 18 to 196 by rank (was 25 to 280); Summon Hawk dive bomb 24/35/64/81 with 4% ranged AP (was 32/47/85/108, 5%); Hunter's Mark 15/35/60/90 (rank 4 was 143); Trueshot Aura 15/30/45/65/90 (rank 5 was 100); Lone Wolf 15%; **Volley 30 s cooldown category 2521**; **Strider Kick in Aimed Shot's and Multi-Shot's cooldown category 2 with an 8 s category cooldown, so the three share one timer**. Rows from wago.tools hotfix push 114597 "matching the blue post and Wowhead's Forever news". |
| `ME:8a2a4259` (12-05 12:18) | Tier 1 set bonuses at push 114670: Mage 5P Arcane Power cooldown -60 s, Combustion lasts until 4 crits, Fingers of Frost +5% chance; Arms/Fury 5P **Bloodrage cooldown -30 s** (was Recklessness); Protection 3P Challenging Shout **-300 s**, 5P Last Stand **-60 s**; Elemental 5P Lightning Mastery cooldown -30 s (was Lava Burst); Guardian 3P Challenging Roar -300 s (not registered), 5P Barkskin -20 s; **Hunter 3P: every trap -3 s (was Frost and Freezing Trap)**. Spell rows and text from Wowhead Forever tooltips of 5 December 2026. |
| `ME:7eee1bdb` (12-02 13:55) | Models the 12-01 hotfixes: Stamina 15 hp; Arcane Concentration rolls once per Blizzard cast; Fingers of Frost per wave; Succubus has no own spell crit (master's). |
| `ME:71266ca8`/`55f394cc`/`32d74311` (12-05) | Spirit regeneration: "a quarter up to 50 Spirit, 6.25 and an eighth above" (client-observed, M). |
| `ME:bd226e4c` (11-30) | Seated drinks are never drunk in a fight (Skum's Bucket, Bael'dun Tankard, Lapidis Tankard). |
| `ME:db5528d8`, `ME:bf335757` (12-01) | Hellfire never kills the warlock; Totem of Tides row with Riptide 5% cost modifier. |
| `ME:668169b2` (11-29) | Spell Piercing follows the 11-19 hotfix: landed binary spells roll it, 1% cut, none for totems, Hurricane, Rain of Fire. |
No engine commit changes a duration or cooldown beyond the Hunter and Tier 1 rows above. Nothing on Rapid Fire, Berserking, Bestial Wrath, Rapid Killing, GCD or addon API.

---

## 4. Change -> ForteXorcist impact -> suggested action

(ForteXorcist trackers/assumptions are inferred from your task brief; I did not read the repo.)

| Change | Affects a ForteXorcist tracker / API assumption? | Suggested action |
|---|---|---|
| Volley 30 s cooldown (12-04, P + G-DB category 2521) | Cooldown tracker for Volley: it had none. Any code that assumed Volley is always ready/castable at will. | Add Volley to the Hunter cooldown list with 30 s (read the live cooldown with `GetSpellCooldown`, do not hard-code). |
| Strider Kick/Aimed Shot/Multi-Shot shared category (8 s / 6 s) | Cooldown trackers that key a bar on the spell cast by name or `UNIT_SPELLCAST_SUCCEEDED` of that spell only will miss the sibling's cooldown start. Aimed/Multi-Shot tooltips will be wrong (Blizzard: "future hotfix"). | Refresh all three bars on `SPELL_UPDATE_COOLDOWN` instead of own-cast only; do not take durations from tooltips. Verify in client (open question 1). |
| Trueshot Aura 100 -> 90 RAP, Hunter's Mark 143 -> 90 RAP | Only if ForteXorcist hard-codes the RAP values for tooltips/text; no duration or aura id change in the data. | Grep the addon for 143/100; replace by reading the aura tooltip or drop the numbers. Aura ids/durations unchanged as far as any source says. |
| Lone Wolf 20 -> 15%, Arcane Shot -30%, Summon Hawk -25% | Damage only. | None. |
| Summon Hawk (duration, count, dismissal) | No change stated; the 18 s / count items from the 11-27 report remain unverified. | None until verified in client. |
| Rapid Fire, Berserking, Bestial Wrath, Rapid Killing, auto-shot/wand swing | No Blizzard change. | None. Keep the 11-27 assumptions. |
| No white swings while Volley channels (WS:f17764d0dc, M) | A swing timer bar that predicts the next auto-attack during Volley would be wrong (melee swing only; Auto Shot does not fire). | If a swing timer exists, hide or freeze the melee bar while channeling Volley. Low priority; needs client check. |
| Hunter 3pc: every trap -3 s (ME:8a2a4259) | Trap cooldown trackers if set bonus modifies the cooldown. | Read live cooldown; do not store a fixed trap duration. |
| Tier 1 5pc/3pc cooldown cuts (Bloodrage -30 s, Last Stand -60 s, Challenging Shout -300 s, Arcane Power -60 s, Lightning Mastery -30 s, Barkskin -20 s, Challenging Roar -300 s) | Cooldown bars for these with a set bonus. | Use `GetSpellCooldown`, not static values; list as set-dependent. |
| Dire Maul Tribute buffs removed on death (12-03) | Spell Timer for DM buffs: stale bars after death. | Clear on `PLAYER_DEAD` / aura-removed; low risk. |
| Demonic Aegis / Demon Skin-Armor persisting through instance transition; Demonic Sacrifice persisting through login (12-03, 12-01) | Aura timers reset on zone/login would now stay valid; no assumption change except that "buff gone after loading screen" workarounds can be dropped. | Re-read auras after `PLAYER_ENTERING_WORLD` rather than assuming a reset. |
| Shank reset by Preparation (12-03) | Cooldown tracker for Shank (and Preparation reset list). | Add Shank to the Preparation reset list. |
| Feral Charge (Cat) keeps Prowl (12-01 note; ATTR_EX_1_NO_STEALTH_BREAK in WS:8986b8fce4) | Stealth/Prowl tracker may assume Feral Charge breaks it. | Do not clear Prowl state on Feral Charge. |
| Fingers of Frost / Arcane Concentration rolled once per Blizzard wave | Proc tracker frequency expectations only. | None; event-driven. |
| Sap no longer raises weapon skill; Windfury Totem AP fix; Sanctified Judgements; Relentless Strikes | None (no timer/id change). | None. |
| Touch of the Grave no longer on rooted/CC'd targets | Racial proc tracker only fires less often. | None. |
| Gnomish Battle Chicken (90 s / 240 s / 15-30 s), Dark Rune (2 min cat 1153), Boot Knife 10 s buff | Item/consumable tracking if the addon lists them. | Add only if the addon already tracks trinkets/consumables; values from sim data, not Blizzard (G-msg). |
| Build 71309 Rogue base damage (Eviscerate, Garrote, Rupture, poisons) | Damage only. | None. |
| Blizzard: no API / secret value / lockdown / UNIT_SPELLCAST_* / UnitAura note | No evidence of API change. | Keep existing assumptions; re-check only after a client test on 71309. |

## 5. Could NOT verify
1. **71309 contents.** I could only see it through wowsims commit text. No Blizzard build or patch-note for 71309. Everything in "build 71309 raised base damage of Eviscerate..." rests on wowsims's own measurements; nothing in game files was opened by me.
2. **Whether Blizzard shipped any 12-05 note.** HF post 19 (12-05) is the 12-04 note; no later entry exists as of my read (12-05 ~17:00 local). The forum search tool only surfaces player threads.
3. **Aimed Shot / Multi-Shot / Strider Kick tooltips and the shared cooldown values (8 s / 6 s)** come from a wowsims data commit and the engine, not from Blizzard text; Blizzard says only "shares a cooldown" and that tooltips will be updated.
4. **Strider Kick's own base cooldown, Hunter's Mark / Trueshot Aura durations, Volley duration/cost:** not stated anywhere; unchanged is an assumption (I).
5. **Summon Hawk duration (18 s) and count**: still not in any Blizzard note (carried from 11-27).
6. **GUID realm-ID obfuscation, secret values in Forever, Cooldown Manager changes:** no Blizzard note, no wowsims commit; I did not test the client. UNVERIFIED either way.
7. **wowsims item data for 12-01..12-05** ("hotfixes as of <date>" commits have empty bodies and a binary `db.bin` diff); item-level changes in those pushes are not enumerated. Only commits with text bodies were read.
8. **Full 663-commit list.** I read the subject lines for every wowsims commit since 11-27 and the bodies of the DB, Hunter and Rogue ones cited. Other class commits (Mage, Priest, Warlock, Shaman, Paladin evidence, core timeline/GCD) were not read for bodies; their subjects mention no game duration/cooldown change, but I cannot rule out one inside a body.
9. Engine hashes were read from a rendered log listing; re-check them with `git show` before citing.
10. **Wowhead / wago.tools / Warcraft Logs** were not opened (no browser); the engine's claim that the Wowhead news matches the blue post is unverified by me.
11. **ForteXorcist code** was not read in this task; the "Affects" column is from the brief.

## Method
- Blizzard: `https://us.forums.blizzard.com/en/wow/t/2403040.json` (post list and dates via the cached log; posts 17-19 read), Discourse search for "Forever hotfix" (latest order).
- GitHub: `https://api.github.com/repos/wowsims/forever/commits?since=2026-12-05T10:00:00Z&per_page=100` (head and PRs #1415/#1416 confirmed), plus local clone `git log --since=2026-11-27 --stat/--format` and `git show --no-patch` for `d847055372`, `a04bfc5175`, `8986b8fce4`, `3118b3f1f9`, `f0bc8b8ac3`, `be54daa910`, `3c4116c128`.
- Engine: `git log --since=2026-11-27`, `git show --no-patch` for `2b2adaa0`, `7eee1bdb`, `8a2a4259`.
