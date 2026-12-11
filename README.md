# Gang Retaliation - RedFalcon working branch

## Catch-up for Nova: everything on `RedFalcon` since PR #18

PR #18 was merged into `main` on 2026-12-06 (merge commit `5f65b96`) and built as **1.6.0** (2026-12-07). The
previous catch-up (everything from PR #17 to PR #18) is in git history at `f071ff9`, and every 1.6.0 change is
summarized for players in `CHANGELOG.md`. Everything below landed after PR #19 and is folded into the same 1.6.0
build (rebuilt 2026-12-07, released on GitHub as v1.6.0).

**Tags:** **[tested]** = confirmed in game by RedFalcon. **[untested]** = compiles and is deployed, but not
confirmed in game yet. Untagged items are logging, tooling or internal changes.

### After 1.6.3 (unreleased)
- **Nemeses only wear known looks (2026-12-10) [tested; officers only simulated]:** a Nemesis wearing something outside its gang's look sheet
  (a world enemy dressed as a civilian, or a special look like Coach Fred) now gets a normal gang look at chrome 1 and
  its rank's promotion level (soldier 1, lieutenant / boss 2). `knownLook` in `modules/looks.lua`.

### 1.6.3 (released 2026-12-10)
- **Look sets in `roster_appearances.xlsx` (tooling):** the same appearance name can be a different person on a
  second template (Phantom Liberty added `ep1\...\gang__scavenger_ma.ent` next to `gang__ep1_scavenger_ma.ent`,
  reusing 16 grunt names; same for Scavenger women and Voodoo Boys). The sheet now has a `look_set` column (template
  basename), a `review` column, 43 "second version" rows, and `LookSets` / `Fighters` sheets.
  `build/build_look_data.py` skips "second version" rows for now because looks are still keyed by name; GR's look
  data and look picking need to key by look set before those rows get levels. `rosterdata.lua` rebuilt: only change
  is `gang__scavenger_mb__mq303__ganger_01` becoming usable (chrome 1, promotion 1, unique).
  Later the same day: faces computed per template for the second-version rows, and a fix for 7 Voodoo woman looks
  whose `skin` came from the other template (6 skins change in `rosterdata.lua`).
- **Barghest pyramid guards for men and big men (2026-12-10, deployed, untested):** the Zembinsky street-story
  guard templates `sts_ep1_06_kurtz_guard_hh_ma/_mb.ent` were missing from the roster (only `_wa` was in). New fighters
  appended to `build/roster.csv` (no existing IDs move): `gr_barghest_fastranged_021_<tier>_ma`
  (`sts_ep1_06_enemy_handgun_rare_suit_ma`) and `gr_barghest_heavymelee_007_<tier>_mb` (`sts_ep1_06_enemy_melee_mb_suit_elite`),
  both with `quest: ''`. Their 5 looks are in the sheet without levels, so GR doesn't pick them yet. Also: the 36 q304
  Kurtz soldier looks were checked in Studio and are duplicates of `gang__kurtz_army_ma` (marked do not use).
- **Nemesis portraits hook + look history (2026-12-10) [tested]:** GR now has an inert extension point for the
  optional portraits addon (`Working/GangRetaliationPortraits/`, its own archive + .reds, never in GR's zip):
  `GRDetailExtension` (a ScriptableSystem the menu finds by name and calls on detail create/fill; needed because
  redscript can't wrap another mod's classes), plus `GRMenuEntry` look fields and `GRMenuData.AddLook`.
  `Looks.reconcile` now records past looks (`n.lookHistory`, `n.lookWhy`), cleared on death; GR itself never reads
  them. Details in NOTES.md "2026-12-10 session".
- **Lowering "Max Nemeses per gang" culls soldiers (2026-12-10) [tested]:** `Hierarchy.update` -> `cullExcess`
  removes soldiers over the max (unrevealed first, then no open contract, lowest renown; never officers or a spawned
  one), rumor `GR-MsgCulled` "Rumor: %s skipped town.", and new `GRBounties.DropTarget(id)` closes their contracts
  with reason 4 ("The target skipped town"). Runs at once when the setting changes. Its first run trimmed gangs
  that had drifted over the cap: returns ignored it, and recruits didn't count unrevealed knockouts. Both now use
  `Hierarchy.countAlive`, and a return at the cap waits until a place opens. Notifications are one per gang
  ("Rumor: %d soldiers of the %s skipped town.", `GR-MsgCulledMany`); History keeps a line per soldier.

### 1.6.2 (released 2026-12-08)
- **Beheading a downed Nemesis after the knockout locks in [tested]:** a knockout resolves after the corpse
  window (`corpseRemovalSeconds`, 30 s), but an unconscious body stays on the ground much longer, so a later
  beheading was ignored and the Nemesis came back (Gus Hart #296, 2026-12-07). `RemoveDeathAt` now keeps the
  last 16 resolved knockout bodies (`m_downedBodyIds`); `MarkHeadRemoved` on one of them queues the Nemesis in
  `m_lateConfirmIds`, and `processDeaths` (init.lua) clears `returnDay`, sets `confirmed` and sends
  `GR-MsgNemesisConfirmed` ("For good this time").
- **Compile error "can't coerce 'Void' into 'Bool'" (Nexus, LackOfCreativiT, 2026-12-08) [confirmed by reporter]:** the
  `VisionModeComponent.OnForceVisionApperance` wrap (Distract Enemies preview) did
  `let result: Bool = wrappedMethod(evt)`. On their setup that callback returns Void (another mod's wrapper or a
  different game build), so the whole script compile failed. It now calls `wrappedMethod(evt);` as a statement
  and returns `false` (vanilla only does a bare `return;`). Reporter confirmed 1.6.2 loads.

### Dev window (CET)
- **`GR.holdEvents` [untested]:** a flag on the table `init.lua` returns. While it's true, no ambush, car chase,
  skirmish, raid, gig or external squad starts. Nothing in GR sets it: RedFalcon's GR Spawn Studio (a separate dev tool)
  has a "No Gang Retaliation events" checkbox that does, so a fight doesn't start next to a photo shoot. It isn't
  saved, so it's off after a restart.

### Death credit and bounties
- **Hacks count for V [tested 2026-12-07: bounties with damaging hacks and Cyberpsychosis paid, credited natively; the touch fallback itself hasn't been seen firing]:** a Nemesis who drops within 10 s of V's last touch is credited to V. A touch
  is any hit (zero damage included) or any status effect V applies, so non-damaging quickhacks count (Memory
  Wipe, Reboot Optics, Sonic Shock...). New `NPCPuppet.OnStatusEffectApplied` wrap (Traits.reds), touch table in
  Spawner.reds (`RecordVTouch`/`TakeVTouchAge`, `VTouchWindow()` = 10 s). Detection plays no part, so the
  awareness gate for promotions and Nemesis creation is untouched.
- **Bounties always pay if V was involved [untested]:** the bounty gets its own cause. If V touched the target
  at any point this encounter, the contract counts as V's, even if the general death credit doesn't. Fixes a
  Nexus report: knocked out by hacks, then decapitated -> "died in unclear circumstances" and "someone else got
  there first". The knockout fires the death event, so the death was recorded before V ever dealt damage.
- Explosives were already fine: barrels and other explosive devices pass V through as the explosion's
  instigator when V shoots or hacks them (vanilla `ExplosiveDevice`), so the existing hit check credits V.

### Ambush endings
- **"Called off the ambush" [tested 2026-12-07: Pablo Téllez #415, hide ending 17:08:20, GR-MsgCalledOff, no survival renown]:** whenever an ambush or car chase ends (any `EndEncounter` outside
  strongholds/raids: hide, time cap, stuck, dismount-far, chase over, plus `EvadeVehicleChase`), a living Nemesis
  that never saw V gets `GR-MsgCalledOff` ("%s called off the ambush. Don't worry, they'll try again.") instead of
  any promotion, and skips the +1 survival renown. "Saw V" = at any tick of the encounter (`GRSpawner.TickSawV` ->
  `m_sawVIds`, cleared with `m_ambushSawCombat`) natively visible (`tracked.visible`), within 10 m with a clear line of
  sight (`HasLineOfSight`), or a real hit with damage either way (`RecordSawV` from the Traits.reds OnHit wrap), or the
  candidate's sticky `wasAware`. A Nemesis the game already unloaded still counts (still listed = alive).
- **Chased-you-off for an unloaded Nemesis [tested 2026-12-07: Fritz Occident #402 saw V, unloaded at the hide ending, got GR-MsgAgainEscapedStronghold]:** a Nemesis who saw V but was already unloaded at the hide ending (V drove off: Omar #406, Lorna #444) got no ending at all. `GRDetection.QueueChasedOffUnloaded` now queues their last candidate into `m_hiding`, and `UpdateHiding` promotes it at once. Called-off ids go in `m_calledOffIds`; `GRDetection.Promote` skips them, and
  `ReleaseDeferred` skips never-saw-V deferred crew (not wars). The message rides the evaded queue
  (`GetVehicleEvadedKey`); Lua polls it before `checkEncounter` so the renown is skipped. Not the AI combat target: our own spawn/dismount/provoke CombatHit stim makes V everyone's target unseen (Lorna #444 chased V with `visible` never true).

### Safe zones
- **Game "SAFE ZONE" blocks events [tested 2026-12-07: both dev summon buttons report "blocked: safe zone" under AREA: SAFE]:** new `GRSpawner.IsInSafeZone(player)` reads the minimap's
  "AREA: SAFE" source, `PlayerStateMachine.SecurityZoneData` (`SecurityAreaData.securityAreaType == SAFE`, not
  hidden), with `PlayerStateMachine.Zones == Safe` as a fallback. The first version read only `Zones` and missed it. Added next to the `NoCombat` check in `GetAmbushBlocker`
  (ambush + its threat text, and NCPD/Barghest raids via `tryRaid`), `GetVehicleChaseBlocker` and War.reds's event blocker. Many Safe zones still allow
  weapons, so `NoCombat` alone missed them (RedFalcon got an ambush text in one: gamelog 2026-12-07 14:42,
  `sms_11` from #422). Strongholds ignore it. News texts (return, moving, bounty) still arrive anywhere.

### Debug settings
- **"Gang Retaliation Event Log" toggle [tested 2026-12-07: file fills live]:** new `GRSettings.eventLog` (Debug category, default off).
  It now owns `data/debug_onscreen.log` (name kept); "On-screen debug log" is display-only. Lines are produced
  when either is on (Core.reds gates, Lua `debugLog()`), `GRHud.PushDebugLine` buffers them but only shows the
  panel if `debugOnScreen`, and init.lua's `onPushDebugLine` writes the file only if `eventLog`. Category
  checkboxes filter both. History migration still writes to the file directly, ungated.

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

Current version: 1.6.3. Nova's original zips are kept in `Other/GangRetaliation_vendor_zips/`.
