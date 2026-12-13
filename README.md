# Gang Retaliation - RedFalcon working branch

## Catch-up for Nova: everything on `RedFalcon` since PR #18

PR #18 was merged into `main` on 2026-12-06 (merge commit `5f65b96`) and built as **1.6.0** (2026-12-07). The
previous catch-up (everything from PR #17 to PR #18) is in git history at `f071ff9`, and every 1.6.0 change is
summarized for players in `CHANGELOG.md`. Everything below landed after PR #19 and is folded into the same 1.6.0
build (rebuilt 2026-12-07, released on GitHub as v1.6.0).

**Tags:** **[tested]** = confirmed in game by RedFalcon. **[untested]** = compiles and is deployed, but not
confirmed in game yet. Untagged items are logging, tooling or internal changes.

### 1.6.8 (2026-12-13)

Was going to be 1.6.6, but Nova published 1.6.6 (PR #26 fixes + the same helmet-spam and archive.xl path fixes) and 1.6.7 (release pipeline test; tagged releases now also upload to Nexus automatically) first. Merged `main` into RedFalcon: kept our helmet fix (remembers a failed unmask; Nova's auto-merged log line stays, harmless), our archive.xl (adds the bounty streaming block), and our quest slots over the 2-line old-gig check (the old gig is switched off on load). Restored the 1.6.3-1.6.5 changelog entries that `main` had lost, and added 1.6.7 from its tag.

- **Bounty quests: one per contract, two steps, own markers (2026-12-12) [partly tested: on load 14:58 both open contracts (#192 boss, #473 hunt) got slots silently and nothing was auto-selected (RedFalcon: "it works"); live accept, hunt Find->Kill and 3 markers still to test]:** RedFalcon's design: hunts "Find <name>" -> "Kill <name>" when the Nemesis spawns; bosses "Locate the <gang> stronghold" -> "Kill <name>" when located; Kill-step marker follows the Nemesis; tracked only on a live accept ("after that its up to the player"); titles "Bounty: <name>"; per-type descriptions with fixer and gang (RedFalcon's wording). New `build/build_bounty_quests.py` -> `GangRetaliationBounties.archive` (our own, like the gang phones): journal `quests/street_stories/gr_bounty_s1-3` cloned from Nova's `gr_bounty_1` (objective_1 + objective_2, one entity pin each on `$/gangretaliation/bounty/marker_<n>`), three one-node sectors copied from Nova's `gig_markers` sector (node id = FNV-1a 64 of the ref), a streaming block, en/es text; registered in `GangRetaliation.archive.xl`. Nova's `gr_bounty_1` is untouched but no longer used (switched off once if a save has it active). Scripts: `BountyQuests.reds` (new, journal helpers), `Rewards.reds` (`TickGig` rewritten per slot: `m_slot*` arrays, `TickSlot`, `WantedPhase`, `SlotTarget`, `BountyText`, `GangPlural`; replaces the single-slot flow and today's located-lair fallback, whose `LairLocatedTarget` it reuses), `Spawner.reds` (`NemesisPosition`), `GigZone.reds` (UI wraps now fill titles too: HUD tracker, journal list and details, map, big quest banner; the small "new quest" toast can't be reached and shows the plain "Bounty"), `Localization.reds` (`GR-BountyTitle`, `GR-BountyDescHunt/Boss`, `GR-BountyLocate`). Not built: big-map area circle (RedFalcon: skip), codex links to the gang and fixer (next). Fix 15:20: our own bounty pins counted as "a quest nearby": they blocked the hunt spawn of Teresa Cabrera #486, ambushes/raids near a tracked bounty, and (boss contracts, pin on the lair) the stronghold mappin scan. Now ignored in `IsGigObjective`, `IsGigQuest` and `Stronghold.ScanMappins` (`GRBountyQuest.IsOwnMarkerAt`). Then (RedFalcon: "yeah lets do that") an explicit hunt-zone block: within an accepted hunt's circle + 15 m, no ambush, raid, chase or skirmish starts (reason "accepted hunt zone #id"); the hunt spawn itself is exempt (`GetAmbushBlocker(true)`). Then: a saved hunt zone no longer moves on load (the "spot checked" flag isn't saved, so the load re-ran the covered check on #486 and moved her zone; a missing record now counts as checked). Then: the wanted poster of a hunt no longer disappears after a load (an early circle check took it down for the session; now it gets one retry once the circle is up), and the first accepted contract gets its poster too. Tested: Teresa #486 spawned, was killed and paid out, her quest closed. Tested: Ayame #473's poster shows after a load and her zone stays put across reloads. Live accept tested too (popup + tracked); after a load with the target already spawned, the quest came back on Kill with the marker on her. Since verified: the live Find -> Kill switch, 3 markers at once, the 100 m body cleanup, the hunt-zone block, and a boss contract end to end (Locate <-> Eliminate when the stronghold moves / is located, then paid). Also fixed: `ContractIndex` now picks the accepted contract, so a re-offered target's quest no longer closes every tick. Then: the quest pins use `BountyHuntVariant` (gig icon and colour, like vanilla bounty gigs; `build_bounty_quests.py` `PIN_VARIANT`, archive rebuilt), and the minimap circle shows the wanted poster instead of the cyberpsycho icon (new `MappinIcons.GRBountyPosterMappin` in intel.yaml). Live Find -> Kill tested: Ayame #473's quest switched to Kill and got tracked 1 s after she spawned (V 74 m away). Then (RedFalcon: "can we make it line of sight for V?"): the switch to Kill now waits until V actually spots the target (line of sight within 60 m, or it's fighting), and the marker stays on the zone centre until then; spotted targets are saved (`m_huntSeen`) so a load keeps Kill. Also: a hunt group whose members are all down despawns once V is 100 m away (was 250 m; strongholds unchanged). Then the quest pins keep the gig colour but show the wanted poster instead of the gig icon (`GRBountyQuest.ApplyPoster` from the map, minimap and world icon wraps). Then the minimap circle's poster hides while that bounty is tracked (no double poster) and takes the gig colour instead of yellow. First test: the colour was read, but the hide never fired (the circle only redraws when its data changes) and the elevation arrow stayed yellow; fixed by pushing a redraw when tracking changes and tinting/hiding the elevation and edge arrows too. Then the journal shows the gang and fixer codex tiles at the bottom of each bounty quest, like a vanilla gig (`PopulateCodexLinks` wrap, per contract). Both tested OK, along with the minimap hide. Then the quest list row shows the fixer's face like a gig (`UpdateFixerData` wrap). Rogue's face needed its own atlas (photo mode square icon) (a teal outline over it was tried and dropped: it didn't show). Then the quest is named "Bounty: <name>" everywhere, including the NEW JOB / UPDATED / COMPLETED popups (a duplicate `GR-BountyTitle` key had made it "Bounty Board"), and step 2 says "Eliminate" since knockouts pay too. Then an Abandon button for accepted contracts (hold to confirm, like the Arsenal fuse): fails the contract as "Abandoned" (reason 5) and the fixer texts their own goodbye line: real phone messages sms_50..55 added to every fixer thread by `build/build_bounty_quests.py` (GangRetaliationBounties.archive), no script workaround (verified in game, hold and click-twice too).
- **Boss contract quest on a located stronghold (2026-12-12) [tested: #192 at 14:40, quest on the Valentinos stronghold, marker found]:** RedFalcon accepted #192 Ignacio Silva (Valentinos boss, lair contract) with the Valentinos stronghold already located and got no quest: `ZoneTarget` returns false for a located lair (no search circle needed), and `TickGig` then shows nothing (the open item "a lair/Boss contract's quest vanishes when the stronghold is located"; RedFalcon: Nova is good with us fixing it). Script-only fallback: `TickGig` now uses `LairLocatedTarget` (stronghold center, 75 m) when `ZoneTarget` fails on a located lair contract, and the objective text becomes `GR-GigKill` "Kill {0}" / "Mata a {0}" via `GigObjectiveText()` ("Finish off" still wins when the target is down), used by `GRGigZone.FillObjective`. `ZoneTarget` itself is unchanged, so no search-circle pins come back on the map. A contract accepted before locating moves onto the stronghold when it is located ("zone moved, re-arm"). The proper two-step journal quest (Locate, then Kill with the marker on the Nemesis) is still open. `Rewards.reds`, `GigZone.reds`, `Localization.reds`.
- **Helmet unmask loop (2026-12-12) [tested]:** Nexus bug 1191633 (Desterac): a promotion-2 Nemesis in a helmet look with no promotion-2 face at its chrome or below (Tyger Claws women at chrome 1) retried the unmask on every `Looks.reconcile` pass, logged a line and set `Store.dirty` each time (39,288 lines in 3 days). `unmaskSearch` now also tries one chrome level higher (RedFalcon's choice), and a failure is remembered in `n.unmaskFailed` (look | chrome | promo | gang look count), retried only when one changes. `modules/looks.lua`; checked with lupa on a Kaede-like case (unmasks to a chrome-2 face) and a forced no-match case (one log line, then silent; retries on chrome gain). In game 14:29:01: test setup Ayame Nishimura #473 (lieutenant, chrome 1, biker helmet) unmasked once on load to `gang__tyger_wa_gangster__lvl1_03`, no repeat.
- **Broken streamingblock path (2026-12-12) [tested: ArchiveXL merges it, and at 14:40 the gig log said "marcador en -2260.9,-639.9,7.4" (marker found) instead of "marcador NO encontrado"]:** `GangRetaliation.archive.xl` had a BEL byte (0x07) in place of `\a` in `gangretaliation\gig\all.streamingblock` since our commit 2f9218a (2026-12-01), so ArchiveXL never loaded the gig sector and the bounty marker entity was missing ("marcador NO encontrado" x22 in the log). Same Nexus report.

### 1.6.5 (2026-12-12)

- **Quieter encounter ends (2026-12-12) [tested]:** the end-of-encounter `MemoryWipeExitCombat` (brain-zap sound) ran on every crew member, bodies included, and stronghold removal wiped every hostile guard. Now only fighters alive, not downed and actually in combat get it (`GRSpawner.NeedsCombatWipe`). RedFalcon: "it'll remove a lot of annoying buzz sounds".
- **LT/RT page gangs and fixers (2026-12-12) [tested]:** the NEMESES gang pages and the Bounty Board fixer list now page on `option_switch_prev/next_settings` (controller LT/RT, keyboard A/D, as the vanilla gallery and crafting use) instead of `option_switch_prev/next` (LB/RB + A/D; LB/RB are taken by the hub menu's tab switch, so they never reached us). `Menu.reds` `OnGRGlobalInput`.

### 1.6.4 (2026-12-11)
- **Directed flee (2026-12-11) [tested]:** after 4 s of native panic, a fleeing gang member sprints toward their gang's stronghold (away from V if home is behind V or there's none); during a stronghold fight, to an escape point ~150 m away from V. `Detection.reds` `DirectFlee`; now walks a sidewalk route (see "Sidewalk routes" below). When home is behind V (or at a stronghold fight), the target is the nearest active stronghold of any gang that isn't past V (`GRStronghold.NearestSiteNotPastV`, picked once; tested); a spot ~150 m away from V is only the last resort (the bare spot was the one target seen with the off-screen jump). The ambush walk-off away from V (`SendAway`) still uses 150 m. A stuck fleer is calmed again on every stall (`ReCalmFleer`: flee reaction off, Relaxed, neutral both ways to V and to everyone in its threat list, threats cleared) and its state is logged (tested: diagnosis works); a knocked-out walker ends its route and is never re-calmed (tested 23:21). A route walker that drops into Alerted (searching for V, which walked one back to V) is calmed again every tick (tested 23:24/23:26). A route walker back in combat now gets the full re-calm too (neutral with rival fleers, not just threats cleared), and Alerted no longer resets the 3 s memory-wipe clock (skirmish fleers stood ~12 s; tested: a few seconds of stall remain only while rivals are still fighting next to the fleer, accepted). A skirmish fleer removed as escaped leaves the skirmish list (`GRWar.ForgetEscaped`), so a side of dead/KO/escaped fighters counts as down and the skirmish ends 30 s later instead of blocking new ones for the full 3 min; raids likewise (`SideAlive` skips `m_confirmedDead`, ends 20 s after a side is down) (skirmish part tested; raid assumed by RedFalcon, hard to test since the cops finish the gang off). Raid spawn spots (2026-12-11, tested: raids #499 and #494 started in Coastview): only need to be unseen by V (`FindSpot` `looseHide` -> `PlayerSeesPos`) instead of out of view AND behind a wall (open ground never worked), searched all round at 55/40/75 m, and a failure logs counts per reason. Seen, not fixed: fleers sometimes jump ~150 m to their target in 1 s (native teleport?), see NOTES. See NOTES.
- **Called-off Nemesis despawns at once (2026-12-11) [tested]:** when an ambush ends with a Nemesis who never saw V ("called off"), `EndEncounter` deletes him on the spot instead of leaving him as a leftover. Arkady Bogdanov #416 was still walking toward V after his call-off. Also: the ambush isn't called off while an unaware Nemesis is within 60 m, and a called-off Nemesis V can see within 60 m is deleted once V looks away (beyond 60 m, at once). While V can see a living Nemesis of the ambush, neither the 30 s calm nor the 5-minute cap ends it; past 5 minutes he walks away from V (re-sent every 8 s) until out of sight. He now walks toward his gang's stronghold (`SendHome`; away from V if home is behind V or there's none) - a dev-window test ("Test: walk target to <gang> stronghold") showed a far walk order routes around obstacles but stops after ~150 m, hence the 8 s re-sends. SendHome deployed; RedFalcon: "looked correct when i did it before".
- **Lane map + car ambush placement (2026-12-11) [tested]:** `build/build_lanes.py` (WolvenKit CLI extract + serialize of `all.traffic_persistent` / `all.lane_polygons` / `all.lane_connections`) -> `r6/tweaks/GangRetaliation/lanes.yaml` (4.1 MB, ships with the release): the game's car lanes in travel direction, plus the walk graph below. Normal car ambushes now try `FindLaneSpot` first (a car-lane point 50-90 m, then 90-160 m from V, lane heading toward V, out of V's view = 50 deg cone + line of sight, room for the car, walkable path to V), then the old traffic / direct placement. "Near a road" (forces a car ambush) also counts a car lane within 30 m when there's no moving traffic (`IsPlayerNearRoad` + `LaneDistance2D`).
- **Badlands car ambushes (2026-12-11) [tested]:** no lane spot in the Badlands -> `FindOpenFieldVehicleSpot` (open, flat ground 45+ m from V, dropped onto the real ground) and the car drives with `AIVehicleChaseCommand` straight at V (`SendApproachCommand`); a road-driving car switches to it within 90 m (flat) of V. Lane spots in the Badlands are dropped onto the ground (`GroundNear`) because lanes can sit inside the terrain there.
- **Car ambush crew back to the car (2026-12-11) [tested]:** after the crew got out, if V on foot breaks more than 60 m from the nearest crew member and was seen in the last 5 s, crew within 40 m of the car board and drive to V's last-seen spot, then the normal dismount rules get them out near V (`TickAmbushCarReturn`, `RemountCrew(reason, range)`). Unseen V -> on foot; V in a vehicle -> becomes a chase. See NOTES.
- **Car crews get out on time (2026-12-11) [tested]:** stop distance `min(35, 20 + 1.5 x speed)` m (the check runs once a second), plus "passed V" (came within 35 m, now 8+ m further) and "stopped near V" (2 s still within 60 m, 120 m in the Badlands). Before, a car could roll past and the crew sat until the 35 s limit. A car that hasn't moved for 8 s gets the crew out at any distance (`stuckFar`, Gauge III #495 case; tested 23:55, #500 stuck 100 m out); the dismount log adds the car's distance to V.
- **Sidewalk routes + directed flee by sidewalk (2026-12-11) [tested]:** `lanes.yaml` v2 also holds a walk graph of the game's sidewalks, crossings and footpaths (20,810 points, 33,045 links, lanes cut at mid-lane joins, 1-10 m gaps bridged). `Sidewalks.reds` (`GRWalkRoutes`, ticked 4x/s from init.lua) plans an A* route (spread over ticks) and walks it in ~20 m legs; under 60 m, no sidewalk near, or a route over 3x the straight line + 100 m -> straight at the target. `FollowRoute` lets escorts walk the leader's legs. `DirectFlee` (Detection.reds) now ends the flee reaction after the panic (`GRStopFlee` + Relaxed; Fear ignores move orders) and sprints home by route; the fleer's senses are switched off (detection 0) so following V doesn't pull them back into combat, with ClearThreats + a one-time memory wipe as backup.
- **Dev window (2026-12-11):** "Test: spawn lane car ambush -> V", "Test: spawn lane car -> <gang> stronghold" (spawns ~10 m in front of V, in view; drives to the car lane nearest the stronghold, the crew walks the rest by sidewalk route, escorts following - tested), "Test: scared target runs to <gang> stronghold" (tested).
- **Knockout message (2026-12-11) [tested]:** a Nemesis knocked out (death kind "knockout") now gets `GR-MsgNemesisKnockedOut` (RedFalcon's wording: "%s was knocked out cold. They're in for a doozy of a headache.") instead of `GR-MsgNemesisDead`. `init.lua` processDeaths, `Localization.reds` (EN + ES), `history.lua` (DEATH category).
- **Blackwall kills are permanent (2026-12-11) [deployed 2026-12-11, untested; RedFalcon checks when possible]:** a Nemesis who dies with a Blackwall marker on the body gets a "confirmed" death (no return), same path as a decapitation. `NPCPuppet.GRBlackwallMarker` (Detection.reds) checks the `BlackwallBrainMeltDeathAnimation` / `BlackwallMark` status tags, any applied effect or last-hit attack whose record name contains "blackwall"; the `OnDeath` wrap calls `GRSpawner.MarkBlackwall` (shares `MarkPermanentDeath` with `MarkHeadRemoved`). On-screen log: "Muerte por Blackwall: ... (marker)". Which weapons apply which marker (Erebus?) is unverified: needs an in-game kill.
- **Only real knockouts count (2026-12-11) [tested]:** the game's "defeated" state (lethal damage leaving an NPC downed at 0.1%) used to count as a knockout, which made Ayame Nishimura #473 and Taro Kuroda #472 knockout Nemeses after a lethal-weapons fight. Now only a real knockout counts (`GRDetection.IsKnockedOut`): the Unconscious effect, or Defeated from a non-lethal hit (vanilla gives Defeated instead of Unconscious to NPCs with `UnconsciousImmunity`; a `NPCPuppet.OnPotentialDeath` wrap records those with the game's own `SearchForNonlethalFlag`). Used by `Detection.reds` end of combat (lethal defeated = no promotion of any kind) and `Spawner.reds` `DeathKind` (lethal defeated Nemesis = normal death).
- **Ambush escorts no longer spawn in walls (2026-12-11) [deployed; rare, RedFalcon keeps an eye out]:** (RedFalcon: the problem was escorts inside walls, not indoors; they must be able to reach V - they do by way of the leader, whose own spot already needs a walkable path to V) `EscortSpot` now needs open sky and a short navmesh path to the leader (`EscortCanReach`). Also `checkEncounter` skips the survivor renown for a Nemesis whose knockout is still pending (`HasPendingDeath`) or who was just arrested via the trunk (`jailedUntil`, Jorge Rivera #382 case, deployed later the same day; assumed working, rare).
- **Bodies put in a trunk (2026-12-11) [tested: arrests incl. at a stronghold, dead Nemeses = dead for good] (fix tested 2026-12-11: a trunked knocked-out Nemesis blocked the stronghold from falling; `TickTrunkDeletes` now adds it to `m_confirmedDead`):** knocked-out Nemesis = arrested (`Hierarchy.arrest`: 2-5 days, escape-style growth), dead Nemesis = dead for good, ordinary member = dead and never promoted; our own spawns are then deleted (stronghold guards too). The Nemesis outcome waits while V carries the body. `Spawner.reds` (`OnBodyTrunked`, trunk-close wrap at the end), `Detection.reds`, `init.lua` `processDeaths`, `hierarchy.lua`. See NOTES.
- **Carried bodies are never removed (2026-12-11) [tested]:** GR's leftover cleanup deleted a knocked-out ambush/raid/skirmish spawn after 15 s unseen, even from V's arms. `Spawner.reds` `TickLeftovers` now skips a body mounted to V; a body in a trunk is still removed. Found while testing I Want Them Alive (see NOTES).
- **Texts open what they're about (2026-12-11) [tested]:** in the phone's message window, the "open journal" key
  opens a fixer text's contract on the Bounty Board, or a Nemesis text's Nemesis in the NEMESES menu. `Phone.reds`,
  `Menu.reds`, `Rewards.reds`; `init.lua` now passes the Nemesis id to `SendThreat` / `SendReturn`.
- **"Menu button placement" setting (2026-12-11) [tested: beside Database]:** Bounty Board above Journal (default), under Nemeses, or
  both buttons beside Database. Added because Hot Scenes' hub button lands on our Bounty Board button. `Menu.reds`,
  `Settings.reds`.
- **NEMESES takes a free Character-column slot (2026-12-13) [IWTA slot untested]:** instead of a fixed 500, it starts below the
  lowest visible button there and skips taken slots (the Bounty Board under NEMESES too). Buttons added after ours can't be seen, so
  Dark Future, Stealth Runner and I Want Them Alive (its "FixerNet Career" at 504) each reserve a slot by ModuleExists. `Menu.reds`
  `GRAddNemesisButton` / `GRFreeColumnTop`.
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
- **Barghest pyramid guards for men and big men (2026-12-10, deployed; not tested, RedFalcon: "its another look so it should just work"):** the Zembinsky street-story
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
  - `Sidewalks.reds`: sidewalk route planning and walking (`GRWalkRoutes`)
- `r6/tweaks/GangRetaliation/` TweakXL: `intel.yaml` (map marker variants and the GANG RETALIATION filter group) and
  `roster.yaml` (our gang fighters, generated; don't edit by hand), `lanes.yaml` (car lanes + sidewalk walk graph,
  generated by `build/build_lanes.py`; don't edit by hand)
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

Current version: 1.6.8. Nova's original zips are kept in `Other/GangRetaliation_vendor_zips/`.
