# Gang Retaliation - RedFalcon working branch

## Catch-up for Nova: everything on `RedFalcon` since PR #16

PR #16 was merged into `main` on 2026-11-24 (merge base `1c0d296`, v1.5.6). Since then `RedFalcon` has
three code commits on top of it, none of them in a PR yet:

| Commit | What it is |
|---|---|
| `d8e6bf0` | **v1.5.7**: vehicle chase, named-interior exclusion, fled/escaped timing (already in `CHANGELOG.md`) |
| `305ca8f` | Checkpoint (2026-11-24 to 11-30): idle poses for guards, the curated stronghold table, territory moved to redscript, flee rewrite, many fixes |
| `c4a9ec9` | Stronghold guard behavior overhaul (11-30 to 12-01): Neutral spawn, detection/alert/de-escalation, stealth and quickhacks, crash fixes |

About 7,000 lines added and 1,200 removed across 22 files. Most of it is in `Spawner.reds`, `StrongholdCandidates.reds`,
`Stronghold.reds`, `War.reds` and `Detection.reds`. Everything after `d8e6bf0` is versioned **1.6.0**, with a
player-facing entry in `CHANGELOG.md` (English and Spanish). It isn't built or released yet. The reasoning, dead ends and log evidence behind every item
below are in `NOTES.md` / `NOTES.es.md` (sections dated 2026-11-24 to 2026-12-01).

**Tags used below:** **[tested]** = confirmed in game by RedFalcon. **[untested]** = compiles and is deployed, but not
confirmed in game yet.

### At a glance
- **Strongholds now run on native data.** Locations come from a hand-curated 153-row table compiled into redscript,
  with gang-eligibility rules. Before, a live map-marker scan built the candidate pool at runtime.
- **Territory/influence moved out of Lua** into a new `GRTerritory` redscript system, with automatic save migration.
- **Stronghold guards behave like a real base.** They spawn Neutral, idle in authored poses and only engage when they
  actually notice V. Once engaged they alert nearby teammates, calm down when V breaks contact and walk back to their
  posts. Stealth, Bait and Distract Enemies all work.
- **Several real engine crashes** caused by the new pose system were root-caused with crash reports and fixed.
- **Ambush/raid/flee fixes**: a vehicle chase, district rules rebuilt from a curated CSV, encounters that never ended,
  and fleeing NPCs that the game owns.

---

### 1. Less Lua: what moved into redscript
This follows your goal of cutting Lua for performance. The rule we've been using: anything new or rewritten goes into
redscript unless it needs CET (file I/O, the ImGui window, the Nemesis roster).

- **Stronghold locations: Lua-free and no runtime scan.** `StrongholdCandidates.reds` (regenerated) is a compiled table
  of RedFalcon's 153 hand-curated sites. Each row has its gang(s), id, neighborhood, type, completion fact and boss
  spawn point. All of the following were retired: the live mappin scan that matched POIs to candidates, the
  journal-hash matching, `FindCandidate`, and the surface checks. `ScanMappins` now only collects quest/safe-zone
  markers for overlap avoidance.
- **Territory/influence: ported from `modules/war.lua` to `GRTerritory` (`War.reds`).**
  - Per-district, per-gang influence is stored in `persistent` redscript fields, so it is saved per campaign
    automatically instead of keyed by `campaignId` in Lua's `Store`.
  - `war.lua` now reads and writes influence through `GRTerritory`. The roster-based simulation (strength, recent
    losses) and the wars/rumors timeline stay in Lua, because they need the Lua roster.
  - **Migration:** the first load after updating copies each save's Lua influence into `GRTerritory`
    (`MigrateFromLua`). Tested on a real save: 29 of 29 districts. Lua's old copy is left in place but unused.
  - **Bug found and fixed [tested]:** every district showed Maelstrom as owner. `ArraySize(GRTerritory.GangOrder())`
    called inline returned 0, so no district was ever seeded. A one-time `RepairIfEmpty()` reseeds any affected save
    from vanilla affiliation.
  - The Territory screen (`Menu.reds`) is unchanged and still fed by the same Lua push, but that data now comes from
    `GRTerritory`.
- **All of the new guard AI** (poses, detection, alerting, de-escalation, quickhack handling) is redscript, in
  `GRSpawner`. Lua only provides the guard records (`escorts.lua`), as before.
- Redscript gotcha hit along the way: `persistent` rejects `String` and `array<String>`. We use `CName` and convert
  at the API boundary.

### 2. Strongholds: locations, gating, falling and moving
- **Which gang can use which site.** `GRStronghold.IsRowEligible(index, gang)` decides:
  - Dogtown rows are locked for everyone without Phantom Liberty. This generalizes the old Barghest-only check.
  - `"Always <Gang>"` rows belong only to that gang. These are its **fallback sites**, always usable: every gang has 3
    (Voodoo Boys have 4). So relocating can never fail, and even with nothing else open, a gang still picks
    between them at random instead of always landing on the same spot. Barghest and Voodoo Boys, who used to have only
    one fixed site, have these too.
  - `"Always Free"` rows are open to any gang with a real foothold in that neighborhood (≥25% influence in
    `GRTerritory`, or the top gang there).
  - `"Minor Activity"` rows are always open to their own gang. Other gangs with a foothold can use them only after V has
    completed that activity.
  - `"Gig"`, `"Quest"` and `"Cyberpsycho"` rows are closed to **every** gang, their own included, until V completes them,
    so a stronghold can't break that content. After that they follow the "Always Free" foothold rule.
  - When a save loads, a gang's saved site is checked again. If it's on a gig, quest or cyberpsycho site V hasn't
    completed, the gang moves to its own fallback site. A gang that legitimately moved onto an "Always Free" row or
    another gang's completed row now keeps it across reloads; before, it snapped back every time. [untested]
- **Completion checks are real, not guessed.** For all 110 gated ids, the completion fact or journal path was pulled out
  of the game files with WolvenKit.CLI and checked one id at a time, since the naming isn't consistent (for example
  `ma_wat_nid_14` completes on a fact named `..._start`). All 110 are resolved. Any unmapped id fails closed: only the
  row's own gang can use it.
- **Existing saves [tested]:** a gang whose saved site index no longer matches the new table falls back to a fresh
  default site. That happened for 6 of 7 gangs on the test save, with no errors.
- **"Stronghold fallen" fires once every Nemesis there is neutralized**, rather than when every spawned guard is dead.
  Two bugs behind "everyone's dead but no fallen message" are fixed:
  - death zeroed the Nemesis id; a new `m_wasNemesis` flag now records who was a Nemesis;
  - a Nemesis who escaped left a slot nothing ever cleared; `Vanish()` now counts as gone.
  - [tested: cleared Maelstrom by killing only the Nemeses]
- **Mooks left behind after the Nemeses are dead no longer get promoted**, unless they were actually fleeing.
- **A survivor at their own stronghold "held V off"** instead of "escaped": new message wording, +2 renown the first
  time and +3 on repeats (`atStronghold`, passed through to Lua).
- **Intel expiry and relocation [untested: needs several in-game days].** After 5 in-game days at 100% intel without a
  visit, the stronghold moves and intel resets. On day 4, an "Unknown Caller" SMS warns that it's moving tomorrow.
  The 100% popup is now one two-line notification: "{gang} Stronghold Located."
- **Guard placement:**
  - Guards get a fully random angle and radius (6-18 m) instead of the fixed ring formula, which kept hitting the same
    walls and pillars (a Tyger Claws garage only ever spawned its boss) [tested].
  - The navmesh wait was raised from 5 to 20 tries.
  - `escorts.lua` had no Voodoo Boys entry at all, so their strongholds got zero guards. That's fixed.
- `GetDistrictGangs()` no longer leaks gangs we don't support (such as Aldecados) into rosters.
- **Bounty hunting uses the same table and rules** (`PickHuntSpot`/`HasHuntCandidates`), because it depended on the
  retired mappin scan. The reachability check for the random spawn point inside the hunt circle is unchanged.

### 3. Stronghold guard AI
Everything here is in `Spawner.reds` (`TickGuards`, `TickWorkspotLoop`). Most of it is **[tested]**.

- **Idle poses (workspots).** Guards no longer stand around blank.
  - Each guard gets an invisible anchor entity carrying a `WorkspotResourceComponent` and plays a real authored pose
    through `PlayInDeviceSimple`.
  - The pose catalog was curated from every one of the game's 3,927 `.workspot` paths, using CDPR's own guard and
    street-tough poses.
  - Activity split: 70% poses matched to the guard's weapon, 20% neutral (phone, smoke, drink), 5% sitting or
    kneeling, 5% a short patrol.
  - Leaders always get relaxed poses. Netrunners get tablet and tech poses. Gender-restricted poses are filtered.
  - The pose-start slide is fixed with `SlideActorAndRotateDevice` plus `SendJumpToAnimEnt(instant: false)`, a
    technique learned from NightCityAllies.
  - A guard never patrols into V: it looks ahead and stops if something is in the way.
  - Poses release instantly for combat, and also for alerts, a body being found, an active reaction, or a quickhack
    being uploaded on the guard.
- **Spawn Neutral; engage only on real detection.** Guards used to be forced Hostile the moment they spawned. Now:
  - A guard turns Hostile the first time it detects V by any of:
    - native vision (`GRDetection.IsAwareOfPlayer`);
    - a scripted sight check for engine blind spots (`ScriptSight`);
    - a real hit from V's weapon, an event from `GRTraits.OnHit` that excludes car impacts and zero-damage hits;
    - the squad alert.
  - Until then, the faction's own default hostility is quietly reset to Neutral (`GRGuardWatch.engaged`).
- **Squad alert.** A guard spreads the alert only to teammates within **3 m**, and only after it has been continuously
  aware of V for **3 s**. Killing the spotter or breaking line of sight in that window keeps the alert from spreading.
  Only guards that are still genuinely Hostile spread it; a guard that has calmed but still sees V doesn't. That rule
  fixed an endless re-alert loop. Once a real fight starts, the game's own squad AI pulls the rest of the base in. We
  left that native behavior alone on purpose.
- **De-escalation.** A guard calms down when either:
  - V gets more than **50 m** from the site's center, or
  - V has been out of its sight for **10 s**.

  When it calms down:
  - it turns Neutral, looks around for 10 s, switches to the native `Relaxed` state, then walks back to its post and
    poses again;
  - the walk home is re-issued every 5 s if something cancelled it;
  - re-posing is staggered by a random 0-4 s so the base settles one guard at a time.

  Exceptions and limits:
  - A guard V actually shot measures the 50 m from V instead of from the site, as a personal grudge.
  - A calmed guard can only be pulled back in by the squad, or by its own scripted sight check, if V is within 3 m of
    it or the guard is within 30 m of its post. This stops guards from chasing V across the map.
  - A hard cap applies at 150 m from the site.
  - **At 200 m from the site, the stronghold resets.** Every live guard first gets a real promotion, knockout or
    escape decision through the normal combat-ended path, then the site despawns.
- **Stealth:** stealth kills lead to the body being found and a search. Hiding works. Our spawned guards also broadcast
  a `DeadBody` stim when they die, using the vanilla radius, as insurance.
- **Bait:** it applies a timed `BaseStatusEffect.WhistleLvl<N>` status effect (found with a CET console probe). We
  detect it, and the guard leaves its pose to react.
- **Distract Enemies:**
  - It's cast on a device, so the NPC gets nothing we could detect.
  - The guard the game highlights while V aims comes from the device's `forceVisionAppearanceOnNPC` preview. We wrap
    `VisionModeComponent.OnForceVisionApperance` to remember that guard, and `Device.OnQuickHackDistraction` to
    release exactly that guard from its pose when the hack starts.
  - If the game doesn't start its own investigation within 2 s, we walk the guard to the device ourselves. Then it
    looks around for about 6 s and returns to its post.
  - We also wrap `SetDeviceInvestigationData` to follow the game's own investigation.
  - Known quirk, accepted for now: if the preview switches guards while V is aiming, two guards can go.

### 4. Crash fixes (all caused by the new pose system, all root-caused from crash reports)
`gamelog.log` only flushes on exit, so a crash cuts it off. The useful evidence came from AppearanceRuntimePlugin's
crash probe (`red4ext/plugins/AppearanceRuntimePlugin/Logs/crash-*.txt`) matched to log timestamps.
- **Anchor leak:** each re-pose created a new anchor without deleting the old one (109 anchors for about 20 guards).
  Old anchors are now deleted, including on the patrol path, and the bookkeeping arrays are pruned.
- **Too many anchors in one tick** on large bases: capped at 1 new pose per tick, at least 2 s apart across the
  whole roster.
- **Opening any menu, the map or an overlay while a stronghold was loading** crashed on resume. While a menu is open
  (`GRIsInMenu`, the `UI_SystemDef.IsInMenu` flag), the pose pipeline and guard spawning (`FillPosts`) pause, then pick
  up where they left off. [tested]
- **A guard re-posing nonstop.** A guard whose pose kept failing or bouncing out was retried forever. Now:
  - give up after 10 attempts; a pose has to hold for 20 s before the count resets;
  - a pose that drops on its own backs off 5, 10, 20, then 40 s before retrying.
- **Anchors streaming in and out** as V approached: every stream-in re-ran the pose for the whole roster at once.
  Anchors are now `alwaysSpawned = true`, and we delete them ourselves. [tested]
- **Walking away:** the game unloaded guards while their anchors still pointed at them. Guards more than 90 m from V
  are now "parked" (pose stopped, anchor deleted) and resume under 80 m. [tested, including fast travel]

### 5. Ambushes, raids, vehicle chase, gang wars, fleeing
- **v1.5.7 (`d8e6bf0`):**
  - Gang vehicle chase while V is driving: escorts sized to the car's seats, a new **Vehicle Chase Escape Distance**
    setting (default 300 m), and the chase ends on a kill, a wreck, escape or dismount.
  - Named interiors are excluded from ambush and raid spawns.
  - "Fled"/"escaped" messages only fire once the Nemesis is really gone.
- **District rules rebuilt from RedFalcon's curated `district_export2.csv`:**
  - 47 districts are excluded (no ambush and not already a safe zone);
  - Corpo Plaza, Downtown, City Center and North Badlands have their ambush chance halved.
- **Encounters that never ended, fixed:**
  - `CountStanding()` counted a corpse that had streamed out as still alive (new `m_confirmedDead`);
  - the 180 s timeout couldn't fire while V was stuck "in combat";
  - vehicle occupants who dismounted far away now give up after 30 s if V never comes within 60 m.
- **Ambush timeout** raised from 180 to 300 s, so a hidden V can wait it out.
- **Gang-war skirmishes** no longer spawn members inside geometry (navmesh snap plus a clear-spot check, like raids).
- **Fleeing NPCs the game spawned:** we confirmed in game that `Teleport()` and `DeleteEntity()` do nothing on NPCs we
  didn't spawn, and no generic despawn exists in the vanilla scripts. These NPCs now keep fleeing until the game
  unloads them, and only then does the fled message and the Nemesis creation fire. [tested]
- **Native flee mode:**
  - an NPC that kept "following" V while fleeing now gets `MemoryWipeExitCombat` first;
  - the Animals "Shrapnel" case was traced to the knockout flee-coin and disarmed-flee systems not being connected.

### 6. Phone and UI
- Nemesis SMS stay under the native "Unknown Caller" contact. A signature line ("- Rico Alvarez (Maelstrom)") is added
  to the popup text. The Phone app's stored thread can't be rewritten at runtime.
  - A first attempt retitled the popup instead; it was reverted.
  - Suppressing the native notify stops the message from registering at all.
- Gangs tab: the fallen list shows newest first. History timelines scroll to the top when opened.

### 7. Debug and dev tools added
In the CET window or as hotkeys:
- guard preview spawn/despawn (a non-hostile roster around V);
- a toggle that makes V invisible;
- "Test spot (verbose)" (why each guard post failed);
- stronghold candidates CSV export;
- **stronghold completion report CSV** (each row's eligible gangs right now).

On-screen debug categories now cover strongholds. `data/debug_onscreen.log` mirrors every debug line and is flushed
on every write. Guard state changes, Distract Enemies and skull icons all log with prefixes you can search for
(`GRLog` text is still Spanish).

### 8. Open items and next steps
- **Nemesis skull icons don't show when a Nemesis spawns near V.** This covers raids, ambushes, gang events and loading
  a save next to a stronghold. Approaching from a distance works. Two fixes are in the code and both failed:
  - delaying the marker registration by 3 s;
  - switching the marker off and on.

  Both are harmless. Next idea: our own marker definition in TweakXL, based on the real `DefaultStaticMappin` values.
- **Gang look dump (planned):** a dev hotkey that lists every Character record and appearance per gang, for curating
  the chrome-upgrade list (`cyberlooks.lua`).
- Two guards can respond to one Distract Enemies cast (see section 3). Possible fix: keep only the latest preview.
- **[untested]** items to watch: the 5-day relocation and moving-soon SMS, and bounty enemies possibly spawning in
  walls (reported, not investigated).
- Before 1.6.0 goes to `main`: run a full in-game pass on an
  existing save for the territory migration and the stronghold site fallback.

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
- `r6/tweaks/GangRetaliation/` TweakXL (`intel.yaml`: map marker variants and the GANG RETALIATION filter group)
- `archive/pc/mod/` compiled archives (`GangRetaliationBanners.archive` = stronghold banners)
- `bin/x64/plugins/cyber_engine_tweaks/mods/GangRetaliation/` CET Lua (roster, messages, settings window, debug tools)
- `build/` release script and the banner atlas sources (WolvenKit project: `../../WolvenkitProjects/gangretaliation`)
- `docs/` diffs and change summaries
- `NOTES.md` working notes: context, design, verified facts, open items. `NOTES.es.md` is the Spanish copy and is kept
  in sync. `CLAUDE.md` is a pointer for AI assistants.
- `CHANGELOG.md` release notes. Built releases go in `../../Distribution/GangRetaliation/<version>/`.

Current version: 1.6.0 (in progress; the last build is 1.5.7). Nova's original zips are kept in `Other/GangRetaliation_vendor_zips/`.
