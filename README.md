# Gang Retaliation - RedFalcon working branch

## Catch-up for Nova: everything on `RedFalcon` since PR #17

PR #17 was merged into `main` on 2026-12-04 (its last commit was `48f472c`). Everything on `RedFalcon`
from `17b15b0` on (2026-12-04 onward) is new, and none of it is in a PR yet. Everything is still versioned
**1.6.0**, and nothing new has been built or released. The full reasoning and log evidence for each item is in
`NOTES.md` / `NOTES.es.md` (entries dated 2026-12-04 to 12-06). This section is kept up to date as work lands,
so it always covers everything since the last PR.

**Tags:** **[tested]** = confirmed in game by RedFalcon. **[untested]** = compiles and is deployed, but not
confirmed in game yet. Untagged items are logging, tooling or internal changes.

### At a glance
- **Our own gang roster is live.** 238 TweakXL fighters (`roster.yaml`) are used for ordinary members, Nemeses,
  promotions and recruits. Each rank has its own rarity, and bosses are Elite plus our own stat extras.
- **Nemesis looks follow rules.** A Nemesis keeps its face, gains chrome only from a lost limb or coming back from
  the dead, and takes off its helmet when promoted. `looks.lua` replaces `cyberlooks.lua`.
- **Strongholds keep a saved crew of 20 guards per gang.** Losses are refilled after 1-2 days, at most 5 Nemeses
  stand guard, and guards appear from 120 m.
- **Stronghold guard AI was reworked.** Guards are hostile but unaware until they really see V (the red "!"). The
  squad alert has a range, and guards who lose V walk home or hunt V for a while. Bosses stay within 30 m of the
  center and lieutenants within 50 m. Each rank has a fixed combat style.
- **Fleeing was reworked.** Game-spawned NPCs that get away are now removed (`Dispose()`, called from Lua), like our
  own spawns. Stuck, paused, maimed and unloaded cases are handled.
- **Encounters:** ambushes always try a car when V is near a road. Ambushes, raids and reinforcements roll the
  Nemesis rank 80% soldier / 20% lieutenant, and bosses only appear at strongholds.
- **Intel:** no shard from anyone killed near their own gang's stronghold. Nemeses drop eddies there instead.
- **Phone:** each gang now has its own 12 threats and 5 return texts in en-us, es-es and es-mx, written in that
  gang's voice. The "moving tomorrow" tip lands in the phone.
- **Dev window:** the Nemesis list is collapsed at the bottom, with +Chrome / +Promo buttons, and there's a new
  Test spawn panel.

---

### 1. Roster (`roster.yaml`)
- **Build chain:** `build/roster.csv` -> `build/build_roster.py` (+ `make_roster_loot.py`) ->
  `r6/tweaks/GangRetaliation/roster.yaml`. It has 238 fighters, each in Weak `_w`, Normal `_n`, Rare `_r`, Elite
  `_e` and Boss `_b` records.
- **Rarity per rank:** ordinary member = `_n` (most stronghold guards `_w`), soldier = `_r`, lieutenant = `_e`,
  boss = `_b`.
  - `_b` is **Elite rarity plus our own extras**, not the game's Boss rarity: health x1.5, accuracy +0.15, hacking
    resistance +2, stamina x1.25. This keeps limb loss, takedowns and Nemesis eligibility working for bosses.
  - **[tested]** At level 58: health 1160 -> 1740, accuracy 1.25 -> 1.40.
- **Ordinary members** (escorts, stronghold guards, war fighters) come from `modules/roster.lua`. It picks a
  usable promotion-1 look of the gang, then a fighter of that body who can wear it. The result is
  `Character.gr_..._n_<body>#<appearance>`, which redscript splits with `GRRecordOf` / `GRLookOf` (`Core.reds`).
  `escorts.lua` is now only a fallback, and we plan to delete it.
- **Nemeses follow their rank** (`realignRecords` in `init.lua`). The tier letter is swapped on promotion or
  demotion, and the look stays. Existing Nemeses on vanilla records were moved onto the roster fighter that
  carries their look.
- **Gender comes from the record body** (`_wa` / `_wb` = female). This fixed Nemeses on female bodies who had
  been given male names.
- **Rank health settings** (`rankHealthSoldier` / `Lieutenant` / `Boss`) now stack on top of the rarity. Range
  0.5-3, default 1. Saved values reset to 1 once.
- **Techies count as netrunners** for stronghold poses (50/50 tech / neutral). **[tested]**
- **Barghest Dogtown "prevention" fighters fixed [tested].** Nine Barghest roster fighters are built on the
  Dogtown `prevention_*` records, which use the police reaction preset (`ReactionPresets.Police_Aggressive`). The game
  treats an NPC as police purely from that, so in the city V couldn't attack one at first, and doing so gave a wanted star. Their roster records
  now use `ReactionPresets.Ganger_Aggressive` like every other fighter (`build_roster.py`).
- **Voodoo Boys fast melee rebased [tested].** Our `gr_voodooboys_fastmelee_001` was built on a scripted-encounter
  record (`mws_gang_retaliation_enemies_voodoo_sidekick_2`) that stands at the red "!" and never fights. It now
  builds on the regular Voodoo Boys bat fighter it came from. Record names didn't change, so existing Nemeses keep
  everything.

### 2. Look rules (`modules/looks.lua`)
- **Data:** `modules/rosterdata.lua`, generated by `build/build_look_data.py` from RedFalcon's sheet
  (`Other/gang_looks/roster_appearances.xlsx`). It holds 582 usable looks with face, chrome level (1-3),
  promotion level (1-2), body and the fighters that can wear each.
- **Each Nemesis tracks** its look, face, chrome and promotion level.
- **Chrome +1** (cap 3) comes only from a lost limb or from dying and coming back. A plain knockout gives none,
  and the knockout toast now says "%s staggered to their feet, vowing revenge." **[tested]**
- **Soldier -> lieutenant** sets promotion level 2. Lieutenant -> boss keeps the look; only the stats change.
- **Every chrome or promotion change** looks for the same face at the new levels, in this order:
  1. same fighter type, unused;
  2. any type, unused;
  3. in use;
  4. lower chrome;
  5. keep the current look.
- **A face never moves into a helmet.** Helmets are only for ordinary members and soldiers. At promotion 2 the
  helmet comes off: a unique promotion-2 look first, then a numbered face.
- **Barghest gear sets** (`_01/_02/_03`) work like a face: a Nemesis climbs within its own set.
- **Demotion** keeps the look; only the stats drop.
- **Looks are decided when a Nemesis is made or changes, never at spawn.** Nemeses saved without a look got one
  in a one-time pass.
- **Logging:** every change writes one `Nemesis: ...` line to the CET log and the on-screen panel, with the look
  before and after, the chrome and promotion levels, and how the look was chosen.
- **[tested]** Helmet unmask (both paths), Barghest set climb `_01` -> `_02`, promotion with no exact match keeping
  the look, and demotion keeping the look.

### 3. Strongholds: crew, spawning, placement
- **Saved guard crew [tested].** Each gang has 20 saved places (`campaign.crews[gang]`), each with a fixed record
  and a look unique in the crew.
  - Visits field the first living places.
  - A dead guard, or one who becomes a Nemesis, empties its place, and a recruit arrives 1-2 game days later.
  - Survivors move with the gang when the stronghold relocates.
  - 5-8 Normals are rolled on every fill, the rest are Weak, and Normals are fielded first.
  - Redscript reports losses through the stronghold event queue (`GRSpawner.CrewLost`).
- **Who stands guard.**
  - At most 5 Nemeses: boss + 1 lieutenant + 3 soldiers, or 2 lieutenants + 3 soldiers.
  - Guards = 5 + 4 for the boss + 3 per lieutenant + 1 per soldier posted, capped at 20 bodies.
  - A Nemesis with an accepted hunt contract is posted last. Hunt accept / fail re-sends the lists
    (`GRBounties.HuntStamp`).
  - A Nemesis who just fled or was knocked out rests for 1 game day, so V can't farm them by leaving and coming
    back.
- **Distances [tested].** Spawn at 120 m, on foot or driving (was 70 / 150). Despawn at 150 m, or 200 m if spawned
  from further out. Far checks at 200 m on foot, 250 m driving. Spawned from a car, a post waits 20 ticks for ground
  instead of 10.
- **Ground checks [tested].** A guard is never moved down more than 2 m onto found ground (the ground ray could land
  on the floor below). A guard spawned with no ground under it has its height checked once it is really placed.
  A guard the game never places within 30 s is deleted and its post refilled. **[tested]**
- **Post placement:** every retry rolls a new spot, and after half the tries the band widens to 0-18 m.
- **Poses:** each pose pick is logged ("Pose: guardia N ... -> family"), and a re-pose waits 3 s for the pose to
  start (it was making two anchors per re-pose, a past crash source). **[tested]**

### 4. Strongholds: guard AI
- **Hostile but unaware, on purpose.** Guards had been forced Hostile every second all along, by our own
  `KeepSensesAwake`. RedFalcon chose to keep that, like vanilla gang hideouts ("i want them aggressive when they
  see or are affected by v"). The neutral-spawn reset and its diagnostics were removed.
- **Seeing V means really seeing V.** A guard counts as having seen V only with the game's tracked-visible flag
  plus a clear static line of sight (`GuardSeesPlayer`). Guards no longer see through walls and floors.
- **Only the red "!" counts as alerted.** A fresh guard engages when he's in combat himself (not while the
  detection meter is still filling), on ScriptSight, on a hit, or through our squad alert. If the game's shared
  squad combat drags in a guard who doesn't see V, his threats are cleared and he stays at his post. **[tested]**
- **Squad alert.** A guard who has been in combat and seeing V for 3 s alerts teammates. Those within 2 m join
  the fight; those 2-30 m away go search where V was last seen (a Distract stim, not V's exact position).
  **[tested]**
- **Contact and calm-down [tested].**
  - No distance leash while a guard keeps his own contact with V (sight, ScriptSight or a hit). V can lead them on
    a run.
  - After losing V (10 s for a guard who found V himself, 20 s for one pulled in by the squad), a guard inside the
    limits calms down and walks home. A guard who was shot, or is outside the limits, starts a **vendetta**: he
    hunts 10 s more, until V is 50 m from him.
  - Calming uses a memory wipe (`MemoryWipeExitCombat`), and guards stay Hostile. Repeated wipes are silent
    (`ClearThreats`), so there's no constant "brain zap" sound.
  - A calming guard stays calming until he's back at his post.
  - Senses switch off while V is outside a guard's zone, which stopped V flickering in and out of combat.
- **Boss / lieutenant lines [tested].** A boss stays within 30 m of the center, a lieutenant within 50 m. Past the
  line, nothing happens while V can see him. Once V hasn't seen him for 2 s, he is teleported inside (the AI
  teleport command; the plain teleport is ignored in combat) to a spot with room and a walkable path to his post,
  or told to run back.
- **Boss / lieutenant footing monitor.** If one is off the ground for 2 s out of V's view, he is moved back to
  the navmesh. So far it has only fired as harmless false alarms far from V (collision not streamed in yet).
- **Combat style by rank.** Boss -> Cautious, lieutenant -> Defensive, Nemesis soldier -> Balanced. Everyone else
  keeps their record's style. The earlier floors (melee, shotgun) were dropped: the guards that "didn't attack" were
  a stuck Much Better AI state (see Things that bit us). **[tested]**
- **Fleeing guards leave the pose loop [tested].** The pose loop took a fleeing lieutenant for a distracted guard
  and kept walking him back to his post mid-flee.

### 5. Ambushes and encounter ranks
- **Car near roads [tested].** If V is on foot within 30 m of a moving car, the ambush always tries a car.
  Elsewhere the car roll is 20% (was 40). The native lane check (`AutoDriveSystem.CheckCurrentLaneValidity`)
  says `NotOnRoad` on foot everywhere, so traffic is used instead (`GRSpawner.IsPlayerNearRoad`).
- **Car spawn distance [tested].** Vehicle ambush cars spawn 50-80 m out in every direction (front/back were
  90-120 m and rarely reached a moving V).
- **Nemesis rank roll [tested].** `Ambush.pick` (ambush.lua) rolls the rank first: 80% soldier, 20% lieutenant,
  rescaled over the ranks that have an eligible Nemesis. Then it picks within that rank, with the old 4x weight
  for a gang that holds the district. Bosses are out of ambushes, chases, raids and gig / They Will Remember
  reinforcements (before, only ambushes and chases excluded them); the `noBoss` argument is gone. Street fights are
  unchanged (gang records, no Nemeses).

### 6. Flee and survivors
- **Game spawns that get away are removed [tested].** Unseen 5 s past 40 m, or past 200 m: our own spawns vanish as
  before, game spawns are removed with `Entity.Dispose()` and promoted right away. `Dispose()` must be called from
  Lua (init.lua, after `UpdateFleeing`): declared from redscript it compiles but does nothing. Quest NPCs, scenes
  and story quests nearby are left alone. When the game streams a disposed NPC back in, GR disposes it again.
  **[tested]**
- **Hurt survivors.** A hurt game-spawned survivor at combat end limps away and is removed once out of sight
  **[tested]**. A hurt survivor the game already unloaded is judged on his last known health and promoted if he
  escaped **[tested]**.
- **"Seen" checks.** A fleer is seen within 60 degrees of the camera's facing, if any of three rays (head, chest,
  knees) is clear (`GRSpawner.IsBodySeen`). It was one head ray along V's body facing, and a lieutenant was removed
  as escaped while still visible. **[tested]**
- **Stuck fleers.** A native flee that stops making progress is nudged. A game spawn stuck for 3 nudges cowers
  (no more nudges, still tracked), is memory-wiped once if still in combat so V can leave combat, and is removed
  once out of sight. A disarmed, maimed fleer cowers after about 30 s of no progress. The stuck check skips ticks
  while the game is paused (CET keeps ticking during a pause, which once cut a healthy flee). The cower path
  for a stuck game spawn is **[untested]**.
- **Fleers stay Neutral and in Fear**, reasserted every tick (the game could flip them back to Hostile).
- **Disarm flee.** A two-handed weapon doesn't count once an arm is gone. An NPC who lost a limb but kept a weapon
  is watched, and flees as soon as he drops it, without waiting for a hit. Last-standing and delayed flees are
  cancelled if a leg is gone **[tested]**.
- **Legless survivors are ignored on purpose.** Cazanu Limb Survival keeps them alive after the game's death event,
  and GR treats them as dead.
- **Logs:** death events and combat-end skips now say why a candidate stopped being tracked. The stealth-knockout
  line is only for ordinary NPCs.

### 7. Intel and eddies [tested]
- No intel shard from a ganger or Nemesis killed within 100 m of their *own* gang's stronghold
  (`GRStronghold.IsNearGangSite`). Near another gang's stronghold, shards drop as usual.
- A Nemesis downed there gets eddies instead: soldier 500-1,000, lieutenant 1,500-2,500, boss 4,000-6,000.
- **[tested]** The shard or eddies now also end up in the loot bag a body leaves when it's removed. We add them
  0.5 s after death, after the engine has cached the loot for that bag, so we re-cache it
  (`npc.CacheLootForDropping()`) right after `GiveItem`.

### 8. Phone
- **"Moving tomorrow" tip [tested]** now lands in the phone, in a `gr_moving` thread under the Unknown contact,
  instead of only as a popup.
- **Gang phone lines [tested].** `build/gang_phone_lines.json` holds every gang's own 12 ambush threats and 5
  return texts in en-us, es-es and es-mx (153 lines per language).
  - RedFalcon picked them from drafts written against each gang's vanilla barks and lore. Samples and picks are
    in `Other/gang_voice_samples/`.
  - Everything addressed to V is gender-neutral.
  - Spanish: es-mx first, es-es with peninsular wording where it differs. Valentinos keep their Mexican slang,
    Voodoo Boys their broken grammar, Scavengers romanized Russian, Tyger Claws romanized Japanese.
  - **Nova, could you proofread the Spanish?** Nobody but Claude has checked it.
  - `build_gang_phones.py`: gang threads have 17 slots (13-17 are returns). `Phone.reds` `SendReturn` uses
    13-17 on gang contacts. `gr_unknown` is unchanged (15 slots).

### 9. Dev window (CET)
- The Nemesis list sits in collapsed sections at the bottom: living, then "Dead Nemeses". **[tested]**
- Each living row has **+Chrome** and **+Promo** buttons, to test look changes. **[tested]**
- **Test spawn panel:** enemy (every roster fighter), rarity, combat style, hostile checkbox, Spawn / Despawn all.
  It spawns one enemy 8-12 m from V and applies the style with the same code as strongholds. It was used for the
  combat-style tests.
- A dropdown to accept a hunt on a chosen Nemesis.

### 10. Things that bit us
- **Much Better AI** can get stuck so Sandevistan shotgunners and some melee fighters stop attacking. Toggling the
  mod clears it. This was mistaken for a combat-style problem for most of a day.
- **`Entity.Dispose()` from redscript** compiles and loads but does nothing; call it from Lua.
- **Declaring `AITeleportCommand` in our module** made RED4ext look for `GangRetaliation.AITeleportCommand` and
  refuse to start the game. The game already provides it.
- **`TeleportationFacility.Teleport`** is ignored on an NPC in combat; the AI teleport command works.
- **`Dispose()` only lasts until the area reloads**, hence the re-dispose.

### 11. Open items
- **[untested]** items above: the stuck-cower path, the flash escape.
- RedFalcon saw a fleeing lieutenant repeat a "fall out of combat" effect near the edge; not explained by the logs
  yet.
- Distract Enemies and Bait on hostile-but-unaware guards still need a re-check.
- `genericranged_004` / `006` use the same kind of scripted-encounter base as the old Voodoo Boys fast melee; not
  tested yet.
- Delete `escorts.lua` once nothing falls back to it. Drop `gr_barghest_genericranged_020_ma` at the next roster
  rebuild (its looks all repeat). Weak rarity stats aren't measured yet.
- A hunt contract failing at the day rollover, and the widened post placement, have never come up.
- Before 1.6.0 goes to `main`, run a full in-game pass on an existing save: the territory migration, the
  existing-Nemesis roster move and the stronghold site fallback.

---

## Repository layout
Source tree for our changes to NovaAntonsito's Gang Retaliation (Cyberpunk 2077), laid out like the game folder
(`archive/`, `r6/`, `bin/` at the top). Same layout as the other mods in `Working/`.

- `r6/scripts/GangRetaliation/` Redscript. The files touched most on this branch:
  - `Spawner.reds`: encounters, guard AI, poses
  - `Stronghold.reds`: sites, intel, map filter
  - `StrongholdCandidates.reds`: the curated site table
  - `War.reds`: `GRTerritory`, skirmishes
  - `Detection.reds`: flee and promotion
- `r6/tweaks/GangRetaliation/` TweakXL: `intel.yaml` (map marker variants and the GANG RETALIATION filter group) and
  `roster.yaml` (our gang fighters, generated; don't edit by hand)
- `archive/pc/mod/` compiled archives (`GangRetaliationBanners.archive` = stronghold banners,
  `GangRetaliationGangPhones.archive` = per-gang phone contacts, built by `build/build_gang_phones.py`)
- `bin/x64/plugins/cyber_engine_tweaks/mods/GangRetaliation/` CET Lua (Nemesis roster, messages, settings window, debug
  tools). New: `modules/roster.lua` (member picks, record tiers), `modules/looks.lua` (look rules),
  `modules/rosterdata.lua` (generated look data)
- `build/` release script, banner atlas sources (WolvenKit project: `../../WolvenkitProjects/gangretaliation`) and
  the roster pipeline: `roster.csv` (source of truth) -> `build_roster.py` -> `roster.yaml`; `build_look_data.py` ->
  `rosterdata.lua`; `make_roster_loot.py` -> `roster_loot.json`; `build_gang_phones.py` -> the phone archive
- `docs/` diffs and change summaries
- `NOTES.md` working notes: context, design, verified facts, open items. `NOTES.es.md` is the Spanish copy and is kept
  in sync. `CLAUDE.md` is a pointer for AI assistants.
- `CHANGELOG.md` release notes. Built releases go in `../../Distribution/GangRetaliation/<version>/`.

Current version: 1.6.0 (in progress; the last build is 1.5.7). Nova's original zips are kept in `Other/GangRetaliation_vendor_zips/`.
