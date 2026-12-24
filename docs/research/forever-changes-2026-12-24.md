# WoW Forever: changes 2026-12-05 .. 2026-12-24 (builds 71309 -> 71542, plus 71619)

Researched 2026-12-24, read-only. Baseline = `forever-changes-2026-12-05.md` (71309, Blizzard notes up to the 12-04 Hunter nerf). Not repeated here.

Source shorthand and confidence:
- `HF` = https://us.forums.blizzard.com/en/wow/t/2403040.json (Blizzard rolling hotfix thread, now titled "WoW: Forever Hotfixes - December 18, 2026", 27 posts). Mirror: https://worldofwarcraft.blizzard.com/en-gb/news/24315281/wow-forever-hotfixes-december-14-2026 (page title is stale; it shows the Dec 18 list).
- `MT` = https://us.forums.blizzard.com/en/wow/t/mage-tuning-incoming-december-22/2457893.json (Blizzard, 2026-12-21).
- `WT` = https://wowforevertalents.com/patch-notes (client-table diffs per build). `MX` = https://maxdps.com/forever/patch-notes/1-60-1-71346 (and `/1-60-1-71542`). `FDB` = https://foreverdb.net/changes. `WS:<sha>` = https://github.com/wowsims/forever/commit/<sha>.
- **P** Blizzard text. **C** client-data diff by a third party (WT/MX/FDB/WS). **I** my inference.
- Percent values in the Dec 15 and Dec 11 notes were read from the rendered page text; where the per-rank split is unclear I say so.

## 1. Builds

| Build | Date seen | Source | Contents |
|---|---|---|---|
| 1.60.1.71309 | 12-05 | prior report | baseline |
| **1.60.1.71346** | 12-08 build, 12-09 release | MX https://maxdps.com/forever/patch-notes/1-60-1-71346 (lists "Dec 8 hotfixes") | Carries Dec 7/8 notes. Unlisted: Grovekeeper Eclipse 5P Insect Swarm +4 s (was +3); Wildstalker 5P cooldown cut now also covers Strider Kick (tooltip not updated); Defias Enforcer's Garb 5P 10 s internal cooldown (C). |
| **1.60.1.71427** | 12-14/15 | MX build list ("71427 Dec 15"); WS:9043860dad (hotfix push 115073 "on build 71427") | Carries Dec 14/15 class tuning (healers, Warrior). |
| **1.60.1.71542** | 12-18 (MX) | MX https://maxdps.com/forever/patch-notes/1-60-1-71542 ; WT (its cache is dated 12-21) | Roll-up of Dec 16/17 hotfixes. No talent or spellbook text change vs 71427 (WT: "no talent or spellbook text changed"). Contents in sections 2-4. **This is the installed build.** |
| 1.60.1.71619 | 12-22/23 | WT, FDB "as of December 24, client build 1.60.1.71619" | Newer than installed. Mage tuning in files, 20 foods/drinks +25%, Arcanum of Rapidity spell haste. |
| 1.60.2 PTR 71567 | 12-24 | FDB article "wow-forever-ptr-build-71567-datamine" (title only; not read) | PTR, not live. |

Hotfix-only pushes inside the window (no new client build): WS:9aa8ca99ad push 114916 (12-09), 114959/114997 (12-11, WS:871a9bdf04), 115019 (12-13), 115073 (12-15), 115123/115028 (12-16), 115188/115192 (12-17, WS:2d4b96fd2d), 115195/115252 (12-22, WS:daa9f67a61, WS:fc562e6d15).
Blizzard notes never name a build number (P: absence).

## 2. Class changes

Dates are the date line in HF unless stated. "old" = was.

### Warrior
| Spell | Old -> new | Source | Date |
|---|---|---|---|
| Spearing Strike (Arms) | costs 15 Rage -> **generates 15 Rage**; cooldown 20 s -> **15 s**; now also deals its increased damage vs Physical-absorb targets (Ice Barrier, Mana Shield, Power Word: Shield, Templar's Bulwark) | HF Dec 15 (P); WS:9043860dad (C: "costs nothing, 15 sec cooldown, rage still comes on a miss") | 12-15 (data push 115073) |
| Mortal Strike (Arms) | 100% -> **150% weapon damage** | HF Dec 15 | 12-15 |
| Enrage (Fury) | Dodge/crit rework: after any damaging attack **30% chance** of +2/4/6/8/10% Physical damage; after being critically struck **100% chance** of +5/10/15/20/25% Physical damage; lasts 12 s. A crit Enrage is only overwritten by the weaker one if under 3 s remain | HF Dec 15; Dec 16 "not granting the correct damage increase from a critical strike" fixed; WS:e3951345c8 (C: crit rank values 0% -> 5/10/15/20/25% in push 115123) | 12-15, 12-16 |
| Iron Will (Prot) | 5-point talent 3/6/9/12/15% -> **3-point talent 5/10/15%** duration reduction on Fear and Stun | HF Dec 15; Dec 18 "was failing to grant reduction to fears and stuns" fixed. WT: before 71542 the Fear half pointed at Charm effects with wrong sign (+5/+10/+15), now -5/-10/-15% | 12-15, 12-18 |
| Bastion | tooltip only: "all damage" -> "Physical damage" (effect always Physical) | WT 71619 (C), FDB | 12-22 |
| Reckless Swings | global cooldown 1 s -> **1.5 s** (not in any Blizzard note) | WT 71619; WS:fc562e6d15 | 12-22 |

### Paladin
| Spell | Old -> new | Source | Date |
|---|---|---|---|
| Holy Shock | base healing before spell power +100% (rank 4 369 -> 738, FDB) | HF Dec 15 | 12-15 |
| Oath of Light | bonus to Holy Shock 345 -> **600** at level 60 (+74%); bonus to Flash of Light 175 -> **350**; **no Mana cost** (was 8% base mana) | HF Dec 15; FDB | 12-15 |
| Infusion of Light | no charges; reduces Holy Light cast time by **1 s for the full 15 s** | HF Dec 15 | 12-15 |
| Illumination | refund 50% -> **70%** of base mana | HF Dec 15 | 12-15 |
| Light's Vigil (all ranks) | mana cost -20% (rank 3 1340 -> 1070) | HF Dec 15; FDB | 12-15 |
| Seal of Fury / Judgement of Fury / Holy Shield | damage about -18%; Seal of Fury converts 100% of damage into absorb (was 50%) | HF Dec 7 | 12-07 |
| Righteous Fury | threat bonus 33% -> 80%; Improved Righteous Fury damage reduction 3/6/9% -> 4/8/12% | HF Dec 7 | 12-07 |
| Holy Shock (Dec 7) | base healing +20% | HF Dec 7 | 12-07 (stacked before the +100% of 12-15) |
| Oath of Light (Dec 7) | benefits about +50% | HF Dec 7 | 12-07 |
| Revelation enchant | no longer consumed by the initial Holy Shock/Light's Vigil cast: both can crit now | HF Dec 8 | 12-08 |
| Apprentice Riding | bug: some Paladins failed to learn it after the level 40 class quest; mounting grants it. Free retraining from NPCs (Dec 18) | HF Dec 8, Dec 18 | 12-08, 12-18 |

### Priest
| Spell | Old -> new | Source | Date |
|---|---|---|---|
| Power Word: Shield | Ranks 1-6 base +30%, Rank 7 +20%, Rank 8 +15%, Rank 9 +7%, Rank 10 unchanged (rank 8 10899: 591 -> 680 in client data) | HF Dec 11; WS:871a9bdf04 (C) | 12-11 |
| Power Word: Shield (talent) | benefits from Power Infusion; Power Infusion now also applies to the Priest and the target | HF Dec 15 | 12-15 |
| Penance | base healing +100% (rank 4 425 -> 850) | HF Dec 15; FDB | 12-15 |
| Soul Warding | Power Word: Shield mana discount 15% -> **60%** | HF Dec 15 | 12-15 |
| Shadow Weaving | +2% -> +3% Shadow damage per stack | HF Dec 7 | 12-07 |
| Improved Mind Flay | per subsequent tick 10/20% -> **18/35%** | HF Dec 7 | 12-07 |
| Raiments of Conviction 5P (set) | takes 3 s off Shadow Word: Death (was 60 s off Devouring Plague) | WS:9aa8ca99ad (C, push 114916) | 12-09 |
| Resurrection (override) | out-of-combat flag added (cannot be cast in combat) | MX 71542 (C, unlisted) | 12-18 build |
| Talents | "some Priest and Hunter talents from the early development of Forever were unintentionally accessible"; points refunded. Names not given | HF Dec 7 | 12-07 |

### Shaman
| Spell | Old -> new | Source | Date |
|---|---|---|---|
| Riptide | cooldown **12 -> 8 s**; initial tick on application; spell power coefficient per tick 10% -> 20%; Chain Heal bonus 25% -> 50% | HF Dec 15; FDB | 12-15 |
| Purification | now also reduces Healing Wave and Chain Heal cast time by 0.1/0.2/0.3/0.4/0.5 s | HF Dec 15 | 12-15 |
| Tidal Focus | mana cost reduction 1/2/3/4/5% -> **2/4/6/8/10%** | HF Dec 15 | 12-15 |
| Mana Tide Totem (all ranks) | +25% mana (rank 4 290 -> 363 per 3 s) | HF Dec 15; WS:9043860dad | 12-15 |
| Call of Thunder (Ele) | also -50% mana cost of Lightning Bolt and Chain Lightning | HF Dec 7 | 12-07 |
| Lightning Mastery | cooldown 3 min -> **2 min** | HF Dec 7 | 12-07 |
| Maelstrom Weapon (Enh) | also +1/3/5/7/9% Spell Hit and +3/6/9/12/15% Lightning Bolt damage per stack | HF Dec 7 | 12-07 |
| Ancestral Spirit (override) | out-of-combat flag added | MX 71542 (C) | 12-18 build |

### Druid
| Spell | Old -> new | Source | Date |
|---|---|---|---|
| Natural Reaction | Dodge 1/2/3/4/5% -> 2/4/6/8/10% | HF Dec 7 | 12-07 |
| Thick Hide | armor per level 0.66/1.33/2 -> 1/2/3 | HF Dec 7 | 12-07 |
| Lacerate | weapon damage per stack 10% -> 20%; weapon-damage threat multiplier 3.33 -> 1.5; DoT threat multiplier 3.33 -> 2.3 | HF Dec 7 | 12-07 |
| Maul | threat multiplier 1.75 -> 1.2 | HF Dec 7 | 12-07 |
| Primal Bite | threat multiplier 3 -> 2.1 | HF Dec 7 | 12-07 |
| Grovekeeper Eclipse 5P (set) | Insect Swarm duration +3 s -> **+4 s** | MX 71346 (C, unlisted) | 12-09 |
| Revive (override) | out-of-combat flag added | MX 71542 (C) | 12-18 build |
| Leader of the Pack / Moonkin Aura | no longer stack with Camp Chair buff | HF Dec 17 | 12-17 |

### Rogue
| Spell | Old -> new | Source | Date |
|---|---|---|---|
| Eviscerate | damage +11% | HF Dec 7 | 12-07 |
| Garrote / Rupture | damage +18% each | HF Dec 7 | 12-07 |
| Deadly Poison / Instant Poison | damage +35% / +20% | HF Dec 7 | 12-07 |
| Mutilate | 90% -> 100% weapon damage; bonus vs Poisoned targets 20% -> 50% | HF Dec 7 | 12-07 |
| Aggression | Eviscerate/Sinister Strike damage 5/10/15% -> 10/20/30% | HF Dec 7 | 12-07 |
| Hemorrhage | 100% -> 145% weapon damage (210% with a dagger); the Subtlety line "Rupture and Garrote damage +40% (was 15%)" is in the same note | HF Dec 7 | 12-07 |
| Boot Knife | proc also reduces cost of next Finishing Move by 10 Energy | HF Dec 7 | 12-07 |
| Death Mark | cap on stored damage +50% | HF Dec 7 | 12-07 |
| Dire Maul Tribute solo farm | nerfed (details not found) | https://wowforever.news/days/2026-12-22.html | 12-22 |

### Mage
| Spell | Old -> new | Source | Date |
|---|---|---|---|
| Winter's Chill (Frostbolt) | chance now scales with cast time vs max Frostbolt cast time: 1.0 s cast = 40% with Improved Frostbolt, 1.5 s cast = 50% without; average time to 5 stacks equal for all ranks | HF Dec 14 | 12-14 |
| Ice Barrier | Ranks 1-2 absorb +20%, Rank 3 +10%, Rank 4 unchanged | HF Dec 11 | 12-11 |
| Mana Shield / Fire Ward / Frost Ward | base points +30% / +15% on lower ranks; top ranks unchanged. Per-rank split not reliably read; wowsims says Mana Shield ranks 1-5 and the Wards ranks 1-4 changed (WS:871a9bdf04) | HF Dec 11 | 12-11 |
| Arcane Wrath | Arcane Subtlety (threat reduction) and Gnome racial **Eureka!** now apply; Counterspell takes Arcane Subtlety (client also gives Arcane Focus's Counterspell bit, unlisted) | HF Dec 17; WS:2d4b96fd2d; MX 71542 | 12-17 |
| Pyroblast (impact) | +11% (rank 8 520-646 -> 577-717; DoT 212 unchanged) | MT (P); WT 71619 | live 12-22 |
| Fire Blast | +9% (rank 7 415-491 -> 453-534) | MT; WT | 12-22 |
| Fireball (impact) | +13% (rank 12 425-541 -> 480-612; DoT 60) | MT; WT | 12-22 |
| Scorch | +12% (rank 7 166-196 -> 186-220) | MT; WT | 12-22 |
| Arcane Missiles | +13% (rank 8 209 -> 236 per second, 5 s) | MT; WT | 12-22 |
| Arcane Blast | +14% (rank 5 218-254 -> 249-289; stack/mana/18 s text unchanged) | MT; WT | 12-22 |
| Arcane Wrath | +19% (rank 4 406-496 -> 483-591) | MT; WT | 12-22 |

Blizzard also says "additional class changes in January" (MT).

### Warlock
| Spell | Old -> new | Source | Date |
|---|---|---|---|
| Drain Life | Ranks 1-4 +20%, Rank 5 +9%, Rank 6 unchanged (ranks 1-5 changed in data) | HF Dec 11; WS:871a9bdf04 | 12-11 |
| Rain of Fire | channel no longer benefits from Haste | HF Dec 17 | 12-17 |
| Health Funnel | healing +25% | HF Dec 8 | 12-08 |
| Pets (all) | base health +25%, health scaling +25%, auto attack damage -20% (client rows read -17%, WS:9aa8ca99ad) | HF Dec 8 | 12-08 |
| Apprentice Riding | same fix/free training as Paladin | HF Dec 8, Dec 18 | |
| Wrack, Health Funnel (rounding only) | 60.2 -> 60 and 191.2 -> 191 in client data | FDB (71619) | 12-22/23 |

### Hunter
| Spell | Old -> new | Source | Date |
|---|---|---|---|
| Pets | hit chance now inherited from Hunter's Ranged Hit Chance (was too much); all pet base health +25%, health scaling +25%, pet auto attack -20% (data -17%), Mend Pet healing +25% | HF Dec 8 | 12-08 |
| Summon Hawk | damage "previously reduced by too much" fixed | HF Dec 8 | 12-08 |
| Explosive Trap, Frost Trap | now hit consistently; present on targets from several Hunters at once; Explosive Trap activates Entrapment | HF Dec 10 | 12-10 |
| Wildstalker 5P | cooldown reduction also covers Strider Kick | MX 71346 | 12-09 |
| Sniper Shot | three ranks now share one **15 s** cooldown (category 2630); not in Blizzard notes | WS:daa9f67a61 | 12-22 (push 115252) |
| Volley | effect rows gain Line of Sight attribute (sim ignores it) | WS:daa9f67a61 | 12-22 |
| Mend Pet | 47.5 -> 48 per second (rounding) | FDB (71619) | 12-22/23 |
| Pet vs creature type | hawk/pet/demon take owner's AP or spell damage against a creature type (Pet Scaling 415429, 416189) | WS:47b9090346 (sim, EV-0336; EU logs) | 12-24 |
| Talents | see Priest note (Dec 7 unnamed talent refund) | | |

### Items and racials affecting classes
| Item | Old -> new | Source | Date |
|---|---|---|---|
| Touch of the Grave (Undead racial) | damage 5% -> 4% of max health; heals 25% more (heal unchanged) | HF Dec 8 | 12-08 |
| Healthstone (all ranks), Whipper Root Tuber, Enriched Manna Biscuit, Alterac Manna Biscuit, Ankh of Life, Major/Minor Recombobulator, Orb of Noh'Orahil / Dar'Orahil, Arena Grand Master, Mark of the Red Flight, Talisman of Arathor/Defiler's, Gnomish Harm Prevention Belt, Blazing Emblem, Jang'thraze, Tea with Sugar, Crystal Restore, Night Dragon's Breath, Razorlash Root, Restoring Balm, Tessa's Tonic | heal/absorb +25% (Lesser Arcanum of Constitution +50%) | HF Dec 8 | 12-08 |
| Potion of Demon/Beast Slaying | now grant Ranged AP vs Demons/Beasts | HF Dec 7 | 12-07 |
| Whitemane's Chapeau | now reduces Revive cast time | HF Dec 7 | 12-07 |
| Draconic Infused Emblem | Dec 7: no longer activates off every Soul Link transfer of 0 damage; Dec 10: now unique-equipped | HF Dec 7, Dec 10 | 12-07, 12-10 |
| Elixirs with 30 min duration | **60 min**; Winterfall Firewater and Distilled Firewater 20 -> 30 min; flask and elixir recipes cheaper | HF Dec 11; WS:871a9bdf04 | 12-11 |
| Warchief's Blessing, Might of Stormwind, Rallying Cry of the Dragonslayer | now apply in all capital cities (Orgrimmar, Undercity, Thunder Bluff, Stormwind, Ironforge, Darnassus); Warchief's Blessing and Might of Stormwind no longer in Durotar, The Barrens, Elwynn, Westfall, Redridge | HF Dec 9 | 12-09 |
| Camping buffs (Mana Well, Camp Chair etc.) | no longer lost to a similar buff: shifts to 0 value while the non-Camping buff is active, then resumes. Example: Mana Well 0 mp5 under Blessing of Wisdom | HF Dec 18 | 12-18 |
| Six T1 4-piece creature bonuses (Wildstalker, Battlegear of Glory, Grimstitch, Spiritcaller's Rage, Justice Battlegear, Grovekeeper Ferocity) | also +36 Ranged AP vs their creature type (was melee only) | HF Dec 18 "creature-specific AP set bonuses affect RAP"; MX 71542 | 12-18 |
| Eleven T1 sets | gain second 4P spell (Attack Power 24 or Spell Damage 14) | WS:9aa8ca99ad | 12-09 |
| Darkmoon Card: Heroism | no longer has bonus activation chance in cities/strongholds at all times | HF Dec 17 | 12-17 |
| Arcanum of Rapidity (enchant 22841) | now +1% spell haste in addition to melee and ranged haste | WT 71619; WS:6ac17e15a0 | 12-22 |
| Shadow Oil, Frost Oil, Dragonbreath Chili, Arcane Detonation, Bloodfang, Blessing of Shahram, Venomhide Poison | proc/use effects no longer scale with spell power (Wowhead: "nerfs to Dragonbreath Chili and Oil consumables"; numbers not given) | WS:fc562e6d15; https://www.wowhead.com/forever/news/nerfs-to-dragonbreath-chili-and-oil-consumables-in-wow-forever-384329 | 12-22 |
| 20 foods/drinks + 2 Dreamless Sleep potions | +25% (375 and 656 per tick) | WT 71619 | 12-23 build |


## 3. Items: summary for ForteXorcist
Trackable timings that actually changed: Camping buff shift (Mana Well 0 mp5 under another mana buff), elixir durations 30 -> 60 min (flasks and elixirs lasting 1 h stay), Insect Swarm +4 s with Grovekeeper 5P, Sniper Shot 15 s shared category, Spearing Strike 15 s, Riptide 8 s, Lightning Mastery 2 min, Shadow Word: Death -3 s with Raiments 5P, Reckless Swings 1.5 s GCD. Aimed Shot/Multi-Shot/Strider Kick shared timer from 12-04 is unchanged (no later note).

## 4. AddOn API
Blizzard hotfix notes contain **no** AddOn API, secret value, UI-object or spellbook line from 12-05 to 12-24 (P: absence; read HF fully for Dec 7-18, plus MT). The only adjacent note is Dec 18 Gadgetzan: "Player spells should no longer behave erratically while in Gadgetzan" (server side; WT marks it server-side).

Client-side evidence for 71309 -> 71542:
- WT 71542 entry: "no talent or class spell changed", "no talent or spellbook text changed against build 1.60.1.71427". Talents/spells for 71427 vs 71346 changed only by the 12-15 class tuning (data rows, not API). I found no source reporting any removed, renamed or re-IDed class spell between 71309 and 71542. Rows that did change identity are set-bonus spells and the Hunter's Sniper Shot/Volley attributes (section 2). New spell IDs seen: Mage Arcane Wrath 1326079, Holy Shock 1311606, Light's Vigil 1310911, Oath of Light 1328548, Penance 402174, Riptide 408521, Infusion of Light 426065 (FDB URLs, unchanged IDs).
- `matejkadlec/forever-addons` API notes (https://raw.githubusercontent.com/matejkadlec/forever-addons/master/docs/forever-api-notes.md), checked against Forever source of **71619**: `IsPlayerSpell` and `IsSpellKnown` are only deprecation shims (`Blizzard_DeprecatedSpellBook/Deprecated_SpellBook.lua`), loaded only when CVar `loadDeprecationFallbacks` is on (default 1). `IsPlayerSpell` calls `C_SpellBook.IsSpellKnown`; `IsSpellKnown` calls `C_SpellBook.IsSpellInSpellBook` (without override). Prefer `C_SpellBook.IsSpellKnown(spellID, spellBank)`. Spell book can be empty for a moment at login so every spell looks unknown; check `C_SpellBook.GetNumSpellBookSkillLines()` / `GetSpellBookSkillLineInfo(i).numSpellBookItems` and re-ask on `SPELLS_CHANGED`. It lists as **open/unverified in game**: "whether a spell's name resolves only while the spell is known".
- ericosg KB (https://raw.githubusercontent.com/ericosg/wow-forever-addons/main/kb/research/forever-platform.md, source 71091): old `GetSpellInfo`, `GetSpellCooldown`, `IsSpellKnown`, `IsPlayerSpell`, `GetSpellBookItemInfo` are listed as "gone"; the other note (71619) says the last two exist as shims. The two notes disagree; shims depend on the CVar. `GetSpellCooldown` as a global is absent (wowaddons.gg https://wowaddons.gg/forever-api/GetSpellCooldown.md, 71619); only `C_Spell.GetSpellCooldown`, which "returns nil if spell is not found" and whose return can be secret while restricted (fields `isActive`, `isEnabled`, `isOnGCD` never secret).
- Secrets: `C_Spell.GetSpellCooldown` is `SecretWhenCooldownsRestricted`; player aura reads are `SecretWhenUnitAuraRestricted`; `UNIT_SPELLCAST_SUCCEEDED` `spellID` can be secret; `C_Spell.GetSpellName/GetSpellTexture` return nothing for unknown spells. None of that is shown as changed in this window.
- Spell IDs: Musca-Auras CHANGES (https://raw.githubusercontent.com/dldvlpr-addons-wow/Musca-Auras/main/CHANGES.md, hits on search snippet): the Troll racial Berserking uses its Forever ID **20554**, not 26297 (does not exist on Forever). Hunter's Summon Hawk ranks 1293241/1293525/1293526/1293527; Arcane Wrath 1326079. Forever uses vanilla max ranks with level cap 60, e.g. Priest Power Word: Shield rank 10 = 10901 (WS:871a9bdf04).
- Other UI notes found (no change dated in the window): Unsealed Wrath echo buffs `ContextuallySecret`, spec read via `C_Traits`, Hunter `C_Spell.IsSpellInRange` accepts names; "that a name matches the rank you know is not yet verified in game" (same matejkadlec doc).

### The Priest report (IsPlayerSpell false for max-rank IDs, `C_Spell.GetSpellCooldown("Berserking")` nil, build 71542, 2026-12-22)
I found **no source that confirms a cause**, no other author reporting the same failure on 71542, and no Blizzard note or client diff for 71309 -> 71542 that touches spell lookup. Ranked candidates (all **I**, untested):
1. **Spellbook not populated when the addon asks** (login/`/reload`, or before `SPELLS_CHANGED`): then every `C_SpellBook.IsSpellKnown`/`IsPlayerSpell` is false and every name lookup in `C_Spell.GetSpellCooldown` is nil, which matches "zero known spells" and nil for a Troll racial that a Priest certainly has. Documented behaviour in the matejkadlec notes. Test: `/run print(C_SpellBook.GetNumSpellBookSkillLines(), C_SpellBook.IsSpellKnown(10901))` after the UI is up.
2. **Wrong IDs**: an addon with hard-coded TBC/Era max-rank IDs or retail IDs (Berserking 26297, 25312 Divine Spirit rank 5 added to LibSpellDB for Anniversary) tests IDs that Forever does not have; ID-based checks are always false, and a name check on a non-existent/unknown spell returns nil. This is consistent with the Musca note (26297 absent on Forever; Forever ID 20554). Test: `/run print(C_Spell.GetSpellName(26297), C_Spell.GetSpellName(20554))`.
3. **`IsPlayerSpell` shim unavailable**: only if `loadDeprecationFallbacks` is 0 would it be nil (error), not false, so this does not match "answers false".
4. **Racial-by-name inside restrictions**: cooldown results can be secret, but a secret is not nil; does not match.
Not supported: a 71542 API removal or rename. The 71542 diff (WT) and the notes show none.

## 5. Gaps / could not verify
1. No exact build timestamps from Blizzard; dates above are the earliest third-party sightings (MX build list vs WT cache dates differ by up to 3 days for 71542: MX 12-18, WT 12-21).
2. Wowsims repo: queried GitHub API `commits?path=assets/db_inputs&since=2026-12-05` (head 47b9090346, 12-24); read class-relevant commit bodies for 12-09..12-24 but not the 12-05..12-08 or the four-per-day "Update items" bot commits. Class tuning rows for Dec 7 (Druid/Rogue/Paladin etc.) taken from Blizzard text; the sim data for Dec 7 was already in `WS:a04bfc5175` (prior report).
3. mythicsim/forever engine: `github.com/mythicsim` returns 404; `api.github.com/repos/mythicsim/forever-engine` 404; `sage3648/forever` API call returned an error object (rate limit). The local clone `/var/home/gevil/Work/Personal/mythicsim-forever-engine` is at 12-05 (HEAD 994fd5f7). Newest build covered by the engine **not determined**.
4. Blizzard HF thread: I read up to the Dec 18 entry; no Dec 21/22 entry exists in it (Mage Tuning is a separate thread, MT). Hotfix notes for Dec 22 other than MT (Arcanum of Rapidity, Dragonbreath Chili and oils, Dire Maul Tribute Rogue farm, Shaper's Terrace Mage farm) have no Blizzard text found; only Wowhead headlines and data. Dragonbreath/Oil exact numbers unknown (Wowhead body not rendered).
5. Dec 11 absorb percentages per rank for Mana Shield and the Wards were not reliably read; the table says so. Dec 7 Hemorrhage line wording merges two talents.
6. Strider Kick/Aimed/Multi-Shot tooltip fix ("future hotfix" in 12-04 note) not found in any later note.
7. Rogue Hemorrhage/Death Mark figures are from the Dec 7 Blizzard note as rendered; not cross-checked in client data.
8. Priest "talents unintentionally accessible" names are not published. The Dec 7 Hunter ones neither.
9. No in-game test of API behaviour was possible; every API statement is from a third-party doc or source read (marked). The Priest report has no confirmed cause.
10. Blizzard UI source `Gethe/wow-ui-source` forever branch diff 71309 -> 71542 was not read (no clone); only addon authors' notes citing 71542/71619.
