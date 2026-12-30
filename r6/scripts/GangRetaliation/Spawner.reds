module GangRetaliation

import Codeware.Localization.*

public class GRSpawner extends ScriptableSystem {
    private let m_entityIDs: array<EntityID>;
    private let m_knowsVAt: Float;
    // 2026-12-21 (RedFalcon: a player's enemy got out of a car parked at an angle and clipped under the road): footing
    // state per ambush crew member, for CheckLeaderFooting (see TickCrewFooting). Cleared in DespawnAll.
    private let m_crewFootIDs: array<EntityID>;
    private let m_crewFootWatch: array<ref<GRGuardWatch>>;

    // Ids seen going through the "Dead" DynamicEntityEventType, kept independent of m_entityIDs itself -
    // a corpse only ever gets erased from m_entityIDs on a "Deleted" event (entity actually removed from the
    // world), but nothing requires that to happen promptly: a dead body can simply stream out of range and
    // stay that way for a long time without ever producing one. CountStanding() used to treat a stale,
    // temporarily-undefined entity as "still standing" on the assumption any undefined hit here had to be a
    // brief loading blip (true per the Deleted-event cleanup for a vehicle-chase occupant, see TickVehicle),
    // but that assumption doesn't hold for an ordinary ground corpse - confirmed in game 2026-11-26: every
    // stronghold guard was actually dead, but the stronghold never registered as cleared. This records a
    // death the moment it's reported, so a later "entity not found" for that id can't be mistaken for
    // "still fighting" ever again.
    private let m_confirmedDead: array<EntityID>;

    // Debug-only tool: spawns a stronghold's generic guard roster (no Nemeses) tagged "GRPreview" instead
    // of "GangRetaliation", completely separate from m_entityIDs/the ambush-raid-stronghold state machine -
    // so it can't be miscounted by CountStanding()/IsStuck()/etc, and can't block or be blocked by a real
    // encounter. They're explicitly set Friendly toward V right after spawning (OnPreviewEntityEvent below) -
    // Neutral still let them register V as a potential threat worth searching for (observed in game as a
    // perpetual "yellow alert, can't find target" loop); Friendly is being tried to rule that out entirely
    // so their own AI is free to idle/wander/use the environment with nothing to fight.
    private let m_previewIDs: array<EntityID>;
    // Parallel to m_previewIDs - the TweakDB character record string each preview guard was spawned from,
    // kept around so later code (netrunner detection) can check it without needing GetRecordID() on a
    // GameObject, which doesn't exist (confirmed the hard way earlier this session).
    private let m_previewRecords: array<String>;
    // 2026-12-21 (RedFalcon tests poses with the guard preview + workspot test): where the preview ring was spawned (its
    // "centre") and per-guard state, so TickPreviewReach runs the same CheckGuardReach as a real stronghold. Zero = none.
    private let m_previewCenter: Vector4;
    private let m_previewWatchIDs: array<EntityID>;
    private let m_previewWatch: array<ref<GRGuardWatch>>;
    // 2026-12-06 dev window "Test spawn" (RedFalcon: "one to choose enemy template and one to choose aggression level"):
    // preview spawns waiting for a combat style (-1 = keep the record's own) and hostility, applied when they load.
    private let m_devStyleIDs: array<EntityID>;
    private let m_devStyles: array<Int32>;
    private let m_devHostile: array<Bool>;
    private let m_devLast: String;

    // Proof-of-concept only (2026-11-27): tests whether a self-spawned invisible anchor entity (templatePath,
    // not a TweakDB character record) can carry a runtime-attached workspot pose for one of our own spawned
    // NPCs via PlayInDeviceSimple - confirmed real pattern from the shipped mod "Streets of Night City"
    // (SONC_AmbientPoses.reds). Uses mq061_empty_entity.ent, a real vanilla no-mesh entity, so no custom
    // archive is needed at all - this is a throwaway test path, not meant to ship.
    // Parallel arrays, same index = one anchor + the preview guard it's paired with + the pose it got.
    private let m_workspotAnchorIDs: array<EntityID>;
    private let m_workspotActorIDs: array<EntityID>;
    private let m_workspotPosePaths: array<ResRef>;
    private let m_workspotAnchorPos: array<Vector4>;
    // Spawned-event fires before the anchor's own transform has actually synced (confirmed via diagnostic
    // logging 2026-11-27: device/actor GetWorldPosition() read back ~0,0,0 or outright uninitialized-memory
    // garbage floats at that exact moment, even though the WorkspotResourceComponent was already attached -
    // this, not a missing component, is why every pose floated). So instead of calling PlayInDeviceSimple
    // straight off that event, we queue the anchor here and poll in Tick() until its real position matches
    // where we actually spawned it (m_workspotAnchorPos), with a short give-up timeout as a safety net.
    private let m_workspotPendingIDs: array<EntityID>;
    private let m_workspotPendingGiveUp: array<Float>;
    // 2026-12-22 (player crash report at ma_bls_ina_se1_01): the anchor being created right now. The game runs
    // Entity/Initialize (and the DynamicEntitySystem events) on worker threads, so that code must not touch the arrays
    // above: it only reads this one object, and the next anchor waits until this one has spawned (PoseAnchorInFlight).
    private let m_poseJob: ref<GRPoseJob>;
    // Diagnostic only, 2026-11-27: records one actor/anchor pair per successful PlayInDeviceSimple call so
    // TickWorkspotVerify can log the actor's real Z a second later - direct measurement of how far (if at
    // all) it floated, instead of inferring from theory after each guessed fix.
    private let m_workspotVerifyActorIDs: array<EntityID>;
    private let m_workspotVerifyAnchorPos: array<Vector4>;
    private let m_workspotVerifyAt: array<Float>;
    // Looping state, separate from the above - one entry per guard enrolled in the test. Re-assigned the
    // instant a guard is neither posed nor patrolling (no artificial cooldown - fixes an earlier version
    // leaving guards stuck "searching for V" in the gap between one pose ending and the next being picked).
    private let m_workspotLoopOn: Bool;
    private let m_workspotGuardIDs: array<EntityID>;
    private let m_workspotGuardRecords: array<String>;
    private let m_workspotPatrolUntil: array<Float>;
    // Only meaningful while m_workspotPatrolUntil[i] says that guard is currently patrolling - the point
    // it's walking to, kept so a new patrol pick can keep its distance from everyone else's in progress.
    private let m_workspotPatrolDest: array<Vector4>;
    // False until a guard has completed one AI movement command. Confirmed in game 2026-11-27: a guard
    // posed immediately after spawning floats, but the exact same guard poses correctly on the ground after
    // any patrol/walk - a freshly spawned actor's transform hasn't physically settled yet, and AI movement
    // is what corrects it, not anything about the pose/anchor itself. So the very first activity for any
    // guard is forced to be a short patrol instead of a pose, specifically to settle it first.
    private let m_workspotSettled: array<Bool>;
    // Captured once at enrollment (TestWorkspotNearPlayer) - the guard's own "post" to patrol around.
    // Without this, each new patrol was only checked against the guard's CURRENT position, so repeated
    // patrols had nothing pulling them back toward where they actually started and could random-walk
    // further and further away over time.
    private let m_workspotHomePos: array<Vector4>;
    // The in-flight move command for a patrolling/settling guard, kept so it can be cancelled cleanly
    // (AIComponent.CancelCommand) instead of letting a second MoveTo queue up behind it. Confirmed via
    // AIComponent's own native declaration that CancelCommand/CancelOrInterruptCommand is the real
    // stop/interrupt path - re-sending a MoveTo on top of one still executing isn't a guaranteed override.
    private let m_workspotMoveCmd: array<ref<AIMoveToCommand>>;
    // True while a patrol/settle walk has been paused because the player got in the way - resumed once
    // the player backs off past a wider distance (hysteresis, so it doesn't flicker pause/resume on every
    // tick right at one fixed threshold). User's report: a guard mid-patrol that bumped into the player
    // got launched a long distance - the scripted AIMoveToCommand walks straight at its target with no
    // player-avoidance steering, unlike normal ambient AI, so deep penetration gets resolved violently by
    // the physics engine. Stopping the command before contact is the real fix, not catching it after.
    private let m_workspotYieldPaused: array<Bool>;
    // When the current yield-pause started (this.Now()) - lets TickWorkspotYield give up on a destination
    // that's been genuinely deadlocked (e.g. two of our own guards stopped facing each other, neither side
    // ever clearing) instead of waiting forever for a block that will never resolve on its own.
    private let m_workspotYieldSince: array<Float>;
    // The guard's current pose anchor, by guard index (NOT the same indexing as m_workspotAnchorIDs, which
    // just grows forever in creation order). Confirmed in game 2026-11-27: SpawnPoseAnchor created a brand
    // new anchor entity every single re-pose with nothing ever deleting the PREVIOUS one for that guard -
    // only DespawnWorkspotTest's DeleteTagged cleaned anything up, and only when the whole test ends. Over
    // a long test session this is an unbounded leak (109 live anchors/WorkspotResourceComponents for ~20
    // guards by the time of a crash) - tracking the guard's current anchor here lets SpawnPoseAnchor
    // delete it before creating the next one.
    private let m_workspotCurrentAnchorID: array<EntityID>;
    // 2026-12-01 (real crash, confirmed from gamelog.log: anchor slots 0 and 1 recreated every single tick,
    // nonstop, for 30+ seconds straight up to the moment of the crash) - a guard whose workspot point keeps
    // getting rejected (wall-blocked patrol, wrong-floor height snap) never actually lands in the workspot
    // (IsActorInWorkspot stays false even after the fallback-position anchor/PlayInDeviceSimple call), so
    // TickWorkspotLoop's "!posed" check kept re-triggering AssignWorkspotActivity -> SpawnPoseAnchor fresh
    // every tick forever - continuous CreateEntity/DeleteEntity churn on the same 1-2 guards, not a one-time
    // burst. Counts consecutive assignment attempts that failed to leave the guard actually posed; once it
    // hits WORKSPOT_MAX_ATTEMPTS, m_workspotGaveUp[i] stops TickWorkspotLoop from retrying that guard at all
    // - it just stands wherever it is, no more anchor churn, rather than hammering the same failing call
    // forever.
    private let m_workspotPoseAttempts: array<Int32>;
    private let m_workspotGaveUp: array<Bool>;
    // 2026-12-01: this.Now() this guard most recently became posed (IsActorInWorkspot true); 0.0 while not
    // posed. Lets TickWorkspotLoop tell a momentary flicker (posed for under 3s, then bounced back out)
    // from a real, stable pose - only the latter resets m_workspotPoseAttempts.
    private let m_workspotPoseStableSince: array<Float>;
    // 2026-11-30 (user: "distract enemies didnt look like it did anything and bait got them to go 'whats
    // that?' and they slipped back into a pose" - "not sure if something is fighting it") - something WAS
    // fighting it: a multi-phase native reaction (the "look/say a line" beat, then walking to actually
    // investigate the bait point) can apparently let IsInvestigating()/Alerted read false for a single
    // tick between phases, and the instant the break condition below reads false this loop's own `else`
    // branch immediately re-poses the guard at its CURRENT spot - yanking it back into a stand-around
    // animation mid-investigation, overriding the native reaction instead of just letting it finish. This
    // is this.Now() + a short grace window set every tick the break condition is true; the re-pose
    // eligibility check below also requires this.Now() to be past it, so a one-tick gap in the native
    // signal no longer snaps the guard straight back into a pose.
    private let m_workspotDistractedUntil: array<Float>;
    // 2026-11-30 (real crash, confirmed from gamelog.log: guards confirmed posado=true, then silently fell
    // out of the pose 1-4s later with no break logged on our side, and got a fresh anchor - roughly one
    // anchor create/delete per second, sustained for 30+ seconds while V just stood still, right up to the
    // crash. The attempt counter never capped it because a 3s hold reset it.) A pose that drops on its own
    // (not via our combat/reaction release) now earns a growing per-guard backoff: m_workspotRetryAt is the
    // earliest this.Now() the guard may be re-posed, m_workspotSilentDrops counts consecutive silent drops
    // (5s, 10s, 20s, 40s cap). m_workspotLastAnchorAt spaces ALL re-pose anchor creations at least 2s apart
    // across the whole roster, on top of the existing 1-per-tick cap.
    private let m_workspotRetryAt: array<Float>;
    private let m_workspotSilentDrops: array<Int32>;
    private let m_workspotLastAnchorAt: Float;
    // 2026-11-30 (Distract Enemies): one GRDeviceInvestigation per enrolled guard, parallel to the other
    // m_workspot* arrays. Filled by OnGuardDeviceInvestigate from the vanilla SetDeviceInvestigationData AI
    // task hooks (bottom of this file) - the exact task that applies the DISTRACTION outline the player sees,
    // so the guard we reinforce is always the one the game itself picked and highlighted.
    private let m_workspotInvest: array<ref<GRDeviceInvestigation>>;
    // 2026-11-30 (real crash: "i just ran 200m away to reset the stronghold and the game crashed" - worker
    // thread access violation reading 0xFFFFFFFFFFFFFFFF, guards still being re-posed seconds before, the
    // 200m reset line never reached). Anchors became alwaysSpawned (approach-crash fix) but guards are still
    // alwaysSpawned=false, so walking away let the engine stream the GUARD out while its anchor/workspot
    // stayed alive referencing it. A guard more than 90m from V is now "parked": properly taken out of its
    // pose and its anchor deleted BEFORE streaming can touch it, no re-posing while parked; back within 80m
    // it's un-parked and re-poses through the normal paced path (hysteresis avoids edge flapping).
    private let m_workspotParked: array<Bool>;
    // 2026-12-01 (RedFalcon, "10"): when an alerted/investigating guard (no sight of V) started reacting, and until
    // when alert-only signals are ignored after it was sent back to relaxed.
    private let m_workspotReactSince: array<Float>;
    private let m_workspotAlertMuteUntil: array<Float>;
    // 2026-12-01 (RedFalcon: "can we look for a new home?"): walks home issued since the guard was last within 3 m.
    private let m_workspotHomeWalks: array<Int32>;
    private let m_psychosisID: EntityID;
    private let m_psychosisAt: Float;
    // When a fast pose exit was asked for (0 = not asked). See LeavePoseFast.
    private let m_workspotFastExitAt: array<Float>;
    // 2026-11-30 (Distract Enemies, user: "some were in poses when selected and never did anything") - the
    // highlight the player sees while AIMING the hack is a separate vanilla preview (device's
    // forceVisionAppearanceOnNPC game effect, effectors.swift SendForceVisionApperaceEvent: owner = the NPC,
    // sourceID = the device, outline DISTRACTION). A posed guard can be previewed and then never start the
    // native investigate task. These remember "device X previewed guard Y at time T" so that, when the hack
    // actually starts on X, exactly Y gets its pose released (and walked there if the game still doesn't).
    private let m_distractPreviewGuard: array<EntityID>;
    private let m_distractPreviewDevice: array<EntityID>;
    private let m_distractPreviewAt: array<Float>;

    private let m_nemesisIDs: array<Int32>;
    // 2026-11-29: MarkDead() zeroes m_nemesisIDs[index] back to 0 the moment a Nemesis actually dies (so
    // GetNemesisName()/etc. stop reporting a corpse as "the Nemesis") - but AllNemesesNeutralized() used
    // to test `m_nemesisIDs[i] > 0` to even recognize a slot as having held a Nemesis, so once every real
    // Nemesis at a site was dead, that check saw nothing but zeroes and fell through to the vacuous
    // "no nemesis was ever here" fallback, which stayed open as long as any plain mook (nemesisId == 0)
    // was still standing - confirmed in game 2026-11-29: both roster members at a VoodooBoys stronghold
    // were dead/confirmed but the site never registered "tomada" while guards were still up. Parallel flag
    // set once at spawn, never cleared by death, so "did this slot ever hold a Nemesis" survives MarkDead.
    private let m_wasNemesis: array<Bool>;

    private let m_headRemovedIds: array<EntityID>;

    // 2026-12-07 (RedFalcon: Gus Hart #296 was beheaded while downed and still came back): a knockout locks
    // in after the corpse window, but an unconscious body is not a corpse and can lie there much longer.
    // Bodies of knockouts already resolved stay watched here (last 16); a later beheading queues the
    // Nemesis in m_lateConfirmIds so Lua turns the knockout into a permanent death.
    private let m_downedBodyIds: array<EntityID>;
    private let m_downedNemesisIds: array<Int32>;
    private let m_lateConfirmIds: array<Int32>;
    // 2026-12-11 (RedFalcon, trunk arrests): the kind each downed body was resolved as ("knockout" or "normal"; normal
    // deaths are now watched too, so a corpse put in a trunk later still becomes "for good"). A knocked-out body put in a
    // trunk after its knockout was resolved queues the Nemesis here, for Lua to turn into an arrest (see OnBodyTrunked).
    private let m_downedKinds: array<String>;
    private let m_lateArrestIds: array<Int32>;
    // Own spawns taken out of a trunk, deleted on a later tick once the unmount went through (3 s at most).
    private let m_trunkDeleteIds: array<EntityID>;
    private let m_trunkDeleteAt: array<Float>;

    private let m_lines: array<String>;

    private let m_speakers: array<String>;

    private let m_mappins: array<NewMappinID>;
    private let m_hasMappin: array<Bool>;

    private let m_sides: array<Int32>;
    private let m_spawnSide: Int32;
    private let m_raidMode: Bool;
    private let m_strongholdMode: Bool;
    private let m_raidHitGang: Bool;
    private let m_raidHitPolice: Bool;
    private let m_raidOutcome: String;
    private let m_raidHeat: Int32;
    private let m_policeImmune: Bool;
    private let m_immuneRaidEnd: Float;
    private let m_raidPoliceOnV: Bool;
    // 2026-12-16 (RedFalcon: "some people teleported to me when i drove away from a hunt" / "no theyre friendlies" /
    // "militech, likely our spawned ones"): jump detector (last position + time per raid NPC) and whether the force side
    // (2026-12-16: a force-Neutral-when-V-is-away switch was built and left out, RedFalcon: "leave it out for now";
    // copy in backups/Spawner.reds.2026-12-16_withneutral.)
    private let m_jumpIDs: array<EntityID>;
    private let m_jumpPos: array<Vector4>;
    private let m_jumpAt: array<Float>;
    private let m_raidForceIDs: array<EntityID>;
    private let m_lastSpawnFailReason: String;
    private let m_godModeLogs: Int32;

    private let m_deaths: array<Int32>;
    private let m_deathKinds: array<String>;
    private let m_deathEntityIDs: array<EntityID>;
    private let m_deathSince: array<Float>;
    private let m_bountyIds: array<Int32>;
    private let m_bountyKinds: array<String>;
    private let m_bountyCauses: array<String>;
    private let m_bountyLairs: array<Bool>;

    // Keeps a Nemesis's scanner name attached to their corpse's EntityID after MarkDead()
    // zeroes the m_nemesisIDs/m_leftNemesis slot that GetNemesisName() would otherwise read.
    private let m_deadNameIDs: array<EntityID>;
    private let m_deadNameValues: array<String>;

    private let m_finisherIds: array<Int32>;

    private let m_lastHitIds: array<Int32>;
    private let m_lastHitBy: array<String>;
    // 2026-12-07: V's last "touch" on a Nemesis (any hit, or a status effect V applied, e.g. a non-damaging
    // quickhack). Death credit: touched within VTouchWindow() s -> V. Bounty payout: touched at all this encounter.
    private let m_vTouchIds: array<Int32>;
    private let m_vTouchAt: array<Float>;
    private let m_deathCauses: array<String>;

    private let m_appearanceReports: array<String>;
    // 2026-12-05: stronghold guards whose spawn report waits until the game has placed them (see CheckPlacement).
    private let m_placeCheckIDs: array<EntityID>;
    private let m_placeCheckAt: array<Float>;

    private let m_ambushActive: Bool;
    private let m_ambushStart: Float;
    private let m_ambushSawCombat: Bool;
    private let m_ambushCalmSince: Float;
    // 2026-12-11: last time the 5-minute cap sent the ambush's Nemeses walking away (older than m_ambushStart = not yet).
    private let m_ambushWalkAwayAt: Float;

    private let m_provokeAmbush: Float;
    private let m_provokeAt: Float;
    private let m_provokeCount: Int32;
    private let m_bossBar: wref<BossHealthBarGameController>;

    private let m_objectivePins: Int32;
    private let m_objectiveSource: String;
    private let m_objectiveDistance: Float;
    private let m_objectiveCheckedAt: Float;
    private let m_stuckChecked: Bool;

    private let m_spawnPositions: array<Vector4>;

    private let m_vehicleID: EntityID;
    // 2026-12-14 raid convoy (RaidConvoy.reds).
    private let m_convoyMarkerID: EntityID;
    private let m_spawnAlways: Bool;
    private let m_convoyCarCheckAt: array<Float>;
    private let m_convoyCarCheckDist: array<Float>;
    private let m_convoyMarkerPos: Vector4;
    private let m_convoyMarkerHiddenAt: Float;
    // 2026-12-14 (RedFalcon: "wait til everyone shows up before exiting"): why a car that reached the drop-off is
    // waiting (empty = still driving), and when the first car got there.
    private let m_convoyCarWaitWhy: array<String>;
    private let m_convoyFirstArrival: Float;
    private let m_convoyChaserArrival: Float;
    private let m_convoyCarRescues: array<Int32>;
    private let m_convoyRescueSpots: array<Vector4>;
    private let m_convoyRescueSpotCar: array<Int32>;
    // 2026-12-14 (RedFalcon: "the voodooboys are just standing there" / "its like they cant see eachother"): when the
    // convoy's crews got out, and how many of the 1 / 4 / 8 s sense wake-ups have run (RaidWakeAll).
    private let m_convoyOutAt: Float;
    // 2026-12-14 (RedFalcon: "I was in an abandoned town and they got stuck" / "both the target and the cars need
    // roads"): true when a road runs 25-60 m from V, so the cars start on a road and the marker goes on a road too.
    private let m_convoyRoadMarker: Bool;
    private let m_convoyLanePlaced: Int32;
    private let m_spotRejects: array<Int32>;
    // 2026-12-15 (RedFalcon: "can you make sure all of the checks report, so we can be sure when theres a failure"): one
    // line per car-spot reject (first 15 per plan) with where it was and the measured values; printed when a convoy needs
    // a fallback or fails. m_spotStage names the planning step, m_spotDetail carries values out of the check helpers.
    private let m_spotRejectLog: array<String>;
    private let m_spotRejectMore: Int32;
    private let m_spotStage: String;
    private let m_spotDetail: String;
    private let m_convoyLineplaced: Int32;
    // 2026-12-14 (RedFalcon: "When its over i want them to get back into their vehicles (or walk if not available) and
    // either head to their stronghold until our typical despawn distance or the militech building downtown if they
    // win"): the raid's gang (for its stronghold) and the cars the survivors drive off in, ticked by TickRaidRetreat.
    private let m_raidGang: String;
    private let m_retreatCars: array<EntityID>;
    private let m_retreatSide: array<Int32>;
    private let m_retreatState: array<Int32>;
    private let m_retreatSince: array<Float>;
    private let m_retreatNudge: array<Int32>;
    private let m_heldCars: array<EntityID>;
    private let m_heldCarSide: array<Int32>;
    private let m_heldCarRecord: array<String>;
    private let m_heldNPCs: array<EntityID>;
    private let m_heldNPCSide: array<Int32>;
    private let m_retreatFrom: array<Vector4>;
    private let m_retreatRiders: array<EntityID>;
    private let m_retreatRiderCar: array<Int32>;
    private let m_retreatRiderSeat: array<CName>;
    // Riders with no walkable way to their car, and since when V hasn't seen them (0 = seen). See TickCutOffRiders.
    private let m_cutOffIDs: array<EntityID>;
    private let m_cutOffUnseen: array<Float>;
    // Crew of the last ambush or chase that came by car: on foot they run off (RunsOffOnFoot).
    private let m_carCrewIDs: array<EntityID>;
    // The crew's car V just shot (OnCarHitByV), and who is getting out of it to fight, since when, and out since when.
    private let m_carHitID: EntityID;
    private let m_carHitPending: Bool;
    private let m_carHitLogged: EntityID;
    private let m_carOutIDs: array<EntityID>;
    private let m_carOutAt: array<Float>;
    private let m_carOutSent: array<Bool>;
    private let m_carOutOnFoot: array<Float>;
    // Hostile survivors running home on foot (RunHome).
    private let m_runHomeIDs: array<EntityID>;
    private let m_reseatCarID: EntityID;
    private let m_reseatCount: Int32;
    private let m_runCarIDs: array<EntityID>;
    // Where each rider stood at the last boarding round, and how many rounds in a row he hasn't moved. See RiderStalls.
    private let m_boardAtIDs: array<EntityID>;
    private let m_boardAtPos: array<Vector4>;
    private let m_boardAtStalls: array<Int32>;
    private let m_convoyWakeStep: Int32;
    private let m_raidRefreshAt: Float;
    // Convoy crew on foot cut off from the fight (RescueStranded): last position and checks in a row, per NPC.
    // Raid survivors V attacked: hostile to V on their way home (StartGrudge, TickGrudge). m_grudgeCalm: -1 on his way,
    // 0 fighting, above 0 = since when he has been out of combat again.
    private let m_grudgeIDs: array<EntityID>;
    private let m_grudgeSide: array<Int32>;
    private let m_grudgeCalm: array<Float>;
    // Last time any of those fighting V again saw V, and whether one did on the last check.
    private let m_grudgeSeenAt: Float;
    private let m_grudgeSeen: Bool;
    // Raid survivors V left alone, on their way home: if V hits one, his side joins the list above (TurnLeavers).
    private let m_leaveIDs: array<EntityID>;
    private let m_leaveSide: array<Int32>;
    private let m_leaveRival: Bool;
    private let m_leaveHit: Int32;
    // Leftovers V hit, and when (HitByVLately).
    private let m_leftHitIDs: array<EntityID>;
    private let m_leftHitAt: array<Float>;
    private let m_crewLogAt: Float;
    // Ambush / chase on foot: last time any of the crew saw V (or V and one of them traded hits), last check (AmbushLostV).
    private let m_lostVSeenAt: Float;
    private let m_lostVTick: Float;
    // Who sits in a raid car mid-fight (LogRaidRides).
    private let m_rideIDs: array<EntityID>;
    private let m_rideCar: array<Int32>;
    private let m_rideAt: array<Float>;
    private let m_strandIDs: array<EntityID>;
    private let m_strandPos: array<Vector4>;
    private let m_strandCount: array<Int32>;
    private let m_convoyActive: Bool;
    private let m_convoyStart: Float;
    private let m_convoyGangCars: String;
    // 2026-12-15 17:09 (#471 vs #452: one dead-end lane spot failed, the convoy went on foot): road spots already
    // tried this convoy (skipped by FindLaneSpot) and the retry count (1-2 other road spots, 3 = open ground).
    private let m_convoyLaneAvoid: array<Vector4>;
    private let m_convoyTry: Int32;
    // Road points for the marker: 25-60 m from V, or out to 100 m outside the Badlands when nothing is closer.
    private let m_convoyRoadMax: Float;
    // FindLaneSpot without the walk-to-V path check (convoys drive to their marker; 17:24 test: 65 of 80 dense-block road
    // points failed "sin camino", the check capped at 12 paths, and the convoy went on foot).
    private let m_laneSkipPath: Bool;
    // 2026-12-15 (RedFalcon: "a special button just to summon a convoy fight ... in other districts"): dev button only.
    private let m_forceMilitechRaid: Bool;
    // 2026-12-15 (RedFalcon: "can you give me a debug that lets me specifically pick the two sides of a hunt or
    // skermish"): dev side-picker's authority for one raid ("" = by region). Set and cleared around StartRaid by init.lua.
    private let m_debugRaidForce: String;
    // 2026-12-15 (RedFalcon: "build an equivalent of militech for NCPD and barghest as well"): the force of the car raid
    // being set up / running ("Militech", "NCPD", "Barghest"; a gang convoy war's rival gang name). Picks the chasers'
    // cars (RaidCarRecord), their retreat (RetreatDest) and the side-1 name in the convoy logs.
    private let m_convoyForce: String;
    // 2026-12-15 (RedFalcon: "can we use the same ratios as the gang hunts? so up to 8, matching numbers" / "yes, with
    // the same ratio of weak, etc"): an authority car hunt's size (4-8, same as the gang side) and whether the Nemesis
    // is a boss; set by init.lua per raid (0 = old sizing), cleared once the raiders are built.
    private let m_huntSize: Int32;
    private let m_huntBoss: Bool;
    // 2026-12-15 (RedFalcon: gang vs gang convoy, "no gang one"): when set, a forced Militech convoy brings this rival
    // gang in its own cars instead of Militech (records "record#look,...", cars "record|app,..."). Dev button for now.
    private let m_convoyRivalGang: String;
    private let m_convoyRivalCars: String;
    private let m_convoyRivalRecords: String;
    private let m_convoyCars: array<EntityID>;
    private let m_convoyCarSide: array<Int32>;
    private let m_convoyCarState: array<Int32>;
    private let m_convoyCarTime: array<Float>;
    private let m_convoyCarNearest: array<Float>;
    private let m_convoyCarLastPos: array<Vector4>;
    private let m_convoyCarStill: array<Float>;
    // 2026-12-15 (12:45 convoy war #533 vs #399; RedFalcon: "it looks like a car got stuck this time"): a car creeping at
    // 2-3 m/s never counted as still (< 0.5 m per check), so "atascado 8 s" never fired. Closest it has been to the
    // marker, and when that last improved by 5 m.
    private let m_convoyCarBestTo: array<Float>;
    // 2026-12-15 (RedFalcon: "lets do the first"): every car but the first of its column follows the car ahead of it
    // until within 50 m of the marker (or that car stops); true while that follow order is the active one.
    private let m_convoyCarFollowMode: array<Bool>;
    // 2026-12-15 test 14:09 / 14:36 (RedFalcon: "the chasing cars just kind of stopped" / "perhaps at a point like 25m
    // away trigger the old logic"): a car that left the chain for good (marker chase from then on).
    private let m_convoyCarChainOff: array<Bool>;
    // When the chain's drive-to-point order was last refreshed.
    private let m_convoyCarChainAt: array<Float>;
    // 2026-12-15 (RedFalcon: "i mean if it drives through to get to its spot. i dont want them stopped that far back"):
    // a chaser that stalled short of its fan spot and now rams its way to the marker.
    private let m_convoyCarRam: array<Bool>;
    // The car each chained car was last ordered to chase (-1 = none).
    private let m_convoyCarLeadNow: array<Int32>;
    // 2026-12-15 (RedFalcon: "too easy to stop or split up a fight" / "can we reduce that to one seciond? the less wait
    // the better"): when a car's detour round a jam started (0 = none).
    private let m_convoyCarDetour: array<Float>;
    // 2026-12-15 test 15:24: the gang crew member a chaser hunts at the end (vanilla-style chase on a person).
    private let m_convoyCarPrey: array<EntityID>;
    // When a queued car started ramming the stopped convoy car ahead of it (0 = not yet).
    private let m_convoyCarRamAhead: array<Float>;
    // The person a chaser is driving at right now (hunt prey or the one it rams in the car ahead).
    private let m_convoyCarAim: array<EntityID>;
    // 2026-12-15 (RedFalcon: "near the destination we need to turn up the chaos" / "let's have the chased fan out. then
    // the chasers barrel in"): a gang car's own stop spot around the marker (zero = none yet), a chaser charging the
    // gang, and when a car was first seen flipped (0 = upright).
    private let m_convoyCarFanSpot: array<Vector4>;
    private let m_convoyCarBarrel: array<Bool>;
    private let m_convoyCarFlipAt: array<Float>;
    private let m_retreatFlipAt: array<Float>;
    private let m_convoyCarBestAt: array<Float>;
    private let m_convoyCarName: array<String>;
    private let m_convoyRiderIDs: array<EntityID>;
    private let m_convoyRiderCar: array<Int32>;
    private let m_convoyRiderSeat: array<CName>;
    private let m_convoyRiderOut: array<Bool>;
    private let m_convoyCalmAt: Float;
    // 2026-12-15 (RedFalcon: "a few second delay on the chaser will make it more believable"): gang convoy war only.
    // 0 = not yet, > 0 = when the chasing side's waiting cars unload, < 0 = done (late arrivals unload at once).
    private let m_convoyChaseAt: Float;
    // RedFalcon: "fleeing runs": the chased gang's riders (rider indices) sprint away from the chasers' car until the
    // chasers get out; hostility for them starts then. m_convoyRunSent: their sprint order went out.
    private let m_convoyRunners: array<Int32>;
    private let m_convoyRunSent: array<Bool>;
    private let m_convoyRunFrom: EntityID;
    private let m_convoyUnloadQuiet: Bool;
    private let m_raidVKeepAt: Float;
    // 2026-12-15 (RedFalcon: "look for side roads near the chased's spawnpoint and wait for them to pass before chasing"
    // / "random works"): the chasing side parks on a side road that joins the gang's route ahead of it and pulls out
    // once every gang car has gone past the junction.
    private let m_convoySideRoad: Bool;
    // 2026-12-15 (RedFalcon: "Soandso of the Gangname1s is hunting down Soandso2 of the Gangnames2" / "yes thats what i
    // wanted"): the gang convoy's chasers are led by one of their own Nemeses (0 = none).
    private let m_convoyRivalNemId: Int32;
    private let m_convoyRivalNemRecord: String;
    private let m_convoyRivalNemApp: String;
    private let m_convoyRivalNemSpeaker: String;
    private let m_convoySideReleased: Bool;
    private let m_convoySideJunction: Vector4;
    private let m_convoySideDir: Vector4;
    private let m_convoyFootRecords: array<String>;
    private let m_convoyFootCar: array<Int32>;
    private let m_vehicleState: Int32;
    private let m_vehicleStateTime: Float;
    // True only for a chase spawned via StartVehicleChase() (V already driving) - keeps the occupants
    // hostile and chasing/shooting from the moving car instead of the normal drive-up-then-dismount
    // ambush flow TickVehicle() otherwise runs.
    private let m_vehicleChaseMode: Bool;
    private let m_vehicleOffRoad: Bool;
    // 2026-12-29 (RedFalcon: "let's make sure ANY car related event has a proper count"): the ambush/chase car's real
    // seats, and whether the Nemesis came alone (he drives then, as in the convoys).
    private let m_vehicleSeats: Int32;
    private let m_vehicleSolo: Bool;
    private let m_vehicleRecordName: String;
    // Gang whose crew is leaving in its ambush car (retreat side 3, BoardAmbushCar).
    private let m_ambushCarGang: String;
    private let m_approachNearest: Float;
    private let m_approachLastPos: Vector4;
    private let m_approachStillSince: Float;
    // Nemesis ids evaded via the vehicle-chase "car no longer loaded" cutoff (EvadeVehicleChase()) -
    // polled and cleared by Lua same tick-poll pattern as m_appearanceReports, so it can fire the
    // "evaded" message.
    private let m_vehicleEvadedIds: array<Int32>;
    // 2026-12-07: message key per queued id ("GR-MsgEvaded" or "GR-MsgCalledOff"), parallel to m_vehicleEvadedIds.
    private let m_vehicleEvadedKeys: array<String>;
    // 2026-12-07 (RedFalcon: "if the ambush ends and they never see V, it should instead say '%s called off the
    // ambush...' and no promotions"): every crew member natively aware of V (tracked + visible) at any point in the
    // current ambush/chase. Cleared with m_ambushSawCombat at each encounter start.
    private let m_sawVIds: array<EntityID>;
    // 2026-12-07: crew that "called off" an ending (never saw V) - GRDetection.Promote skips them. Last 32 kept.
    private let m_calledOffIds: array<EntityID>;
    // 2026-11-24: how long the chase vehicle has been continuously undefined (0.0 = currently defined).
    // Debounces EvadeVehicleChase() - a single undefined tick can be a transient streaming/occlusion
    // blip even while V is right next to the car, not the engine's real distance-culling unload; see the
    // chase-mode branch of TickVehicle() for the full story.
    private let m_vehicleLostSince: Float;
    // 2026-11-24: throttle for the on-screen chase diagnostic log (once a second, not every tick).
    private let m_vehicleDebugAt: Float;
    // 2026-11-24, user's call after a real in-game crash: a chase car that wrecks and gets physically
    // stuck (occupants still alive, still mounted, just immobilized) trips none of the other end
    // conditions - not neutralized (alive), not dismounted (still "in" the car), not evaded (V can easily
    // still be nearby). m_vehicleLastPos/m_vehicleStuckSince track how long the car has sat still so
    // TickVehicle() can hand off to normal combat once it's clearly not going anywhere, same as a genuine
    // dismount.
    private let m_vehicleLastPos: Vector4;
    private let m_vehicleStuckSince: Float;
    // 2026-12-28 (RedFalcon: "the vehicle spawned in mid air and stayed there"): where the car was at its last chase
    // order, since when it has had a driver, how many times a new spot was looked for and whether it was moved already.
    private let m_chaseOrderPos: Vector4;
    private let m_chaseDriverSince: Float;
    private let m_chaseRescueTries: Int32;
    private let m_chaseRescued: Bool;
    // Set when the game reloads a rider in mid-chase; TickChaseWake works it off.
    private let m_chaseWake: Bool;
    private let m_chaseWakeAt: Float;
    private let m_chaseWakeTries: Int32;
    private let m_crewLastPos: Vector4;

    // Confirmed in game 2026-11-26: a vehicle ambush's 35s hard dismount timeout (see StartVehicleFight's
    // caller) can fire with the car nowhere near V, dumping its occupants wherever they happened to be -
    // IsStuck() only catches an NPC frozen in place, not one wandering/fighting somewhere V can't reach, so
    // an encounter like that would otherwise sit "active" for the full 180s with nothing findable. Tracks
    // whether this encounter's last dismount was far from V, and when it happened, so Tick() can give up
    // early instead of making the player hunt for someone they may never actually find.
    private let m_vehicleDismountFar: Bool;
    private let m_vehicleDismountFarSince: Float;

    private let m_spotFound: Bool;
    private let m_spotFails: array<Int32>;
    private let m_trafficFails: array<Int32>;
    // [total traffic vehicles, out of distance/height band, wrong angle (ahead of V), no clear space] -
    // same diagnostic pattern as m_trafficFails, surfaced via GetLastSpawnFailReason() when
    // FindChaseSpot() can't find anywhere to put a chase vehicle.
    private let m_chaseSpotFails: array<Int32>;
    // [total candidates tried, failed physical clearance, failed the human-navmesh ground snap, failed
    // the path-back-to-V connectivity check] - same diagnostic pattern as m_chaseSpotFails above, but for
    // FindChaseSpotDirect() (the fallback used once the traffic-anchored sweep above has already failed).
    private let m_chaseSpotDirectFails: array<Int32>;

    private let m_leftIDs: array<EntityID>;
    // 2026-12-05 guard crew (RedFalcon): spawned stronghold guards and their crew place ("<gang>:<place>"), kept
    // apart from the spawn arrays so a guard is still matched after it becomes a leftover (chaser).
    private let m_crewIDs: array<EntityID>;
    private let m_crewTags: array<String>;
    private let m_leftNemesis: array<Int32>;
    private let m_leftSince: array<Float>;
    private let m_leftSent: array<Bool>;
    private let m_leftUnseen: array<Float>;
    private let m_leftNames: array<String>;
    // 2026-12-01 (RedFalcon): "chasers" - stronghold guards still fighting V when the stronghold resets at
    // 100 m (GRStronghold.Tick -> ReleaseStronghold). They become leftovers but are left to native combat:
    // not sent away, not deleted mid-fight, and NOT treated as pacified by Detection's combat-ended pass.
    // m_leftChaser stays true for the leftover's whole life; m_leftChaseOver flips once its own fight ends.
    // Vehicle-ambush placement diagnostics (FindTrafficSpot / FindAmbushSpotDirect): zone of the chosen spot
    // (0 front, 1 back, 2 side) and how many direct candidates were tried.
    private let m_ambushSpotZone: Int32;
    // Last-tick "V is in a vehicle", for the remount edge trigger (TickCrewRemount).
    private let m_playerWasMounted: Bool;
    // Car ambush crew back to the car (TickAmbushCarReturn): 0 idle, 1 boarding; last-tick "V far from the crew";
    // boarding start; how far a crew member may be from the car and still be ordered in (RemountCrew, 10 m default).
    private let m_carReturnState: Int32;
    private let m_carReturnFar: Bool;
    private let m_carReturnAt: Float;
    // A re-drive after boarding again: V's combat flag doesn't get them out (V is always in combat with them by then).
    private let m_carReturnDrive: Bool;
    private let m_remountRange: Float;
    // Remount boarding order (RemountCrew / TickRemountDriver) and dead-driver re-order (TickDeadDriver).
    private let m_remountWaitIDs: array<EntityID>;
    private let m_remountDriver: Int32;
    private let m_remountDriverSlot: CName;
    private let m_remountDriverDue: Float;
    private let m_remountPending: Bool;
    private let m_deadDriverHandled: Bool;
    // V on foot and more than 50 m from the chase car last tick (TickOnFootPursuit edge trigger).
    private let m_playerFarOnFoot: Bool;
    // Driver replacement (TickDriverReplacement): once per driver loss, and when the re-board runs after everyone got out.
    private let m_driverReplaced: Bool;
    private let m_driverSwapAt: Float;
    // Passenger moving to the driver seat because the driver is past 60 m (OrderDriver / TickSeatSwap).
    private let m_seatSwapPending: Bool;
    private let m_seatSwapIdx: Int32;
    private let m_seatSwapAt: Float;
    // Dead driver body removal (TickDeadDriver).
    private let m_bodyID: EntityID;
    private let m_bodyMovePending: Bool;
    private let m_bodyMoveAt: Float;
    private let m_needChaseOrder: Bool;
    // 2026-12-01 (RedFalcon: "it definitely feels like they still know exactly where i am when im hiding"): the native
    // vehicle chase order targets V live, and gang members share what they know, so it fed V's position to the crew
    // on foot too. With V on foot the car now only drives to where the crew last actually SAW V (m_lastSeenPos), and
    // only if that was within 5 s; on arrival everyone gets out and searches natively.
    private let m_lastSeenPos: Vector4;
    private let m_lastSeenAt: Float;
    private let m_footDrivePending: Bool;
    private let m_footDriveActive: Bool;
    private let m_footDriveAt: Float;
    private let m_ambushDirectTried: Int32;
    private let m_leftChaser: array<Bool>;
    // Guards waiting for step 2 of the two-step stronghold removal (see StopAllPoses / TickPendingDeletes).
    private let m_pendingDelete: array<EntityID>;
    private let m_pendingDeleteAt: Float;
    private let m_leftChaseOver: array<Bool>;
    // 2026-12-11 (RedFalcon): true while V carries this leftover's body (logged once per pickup, see TickLeftovers).
    private let m_leftCarried: array<Bool>;

    private let m_machineLoggedId: Int32;
    private let m_machineLoggedAt: Float;

    private let m_watch: array<ref<GRGuardWatch>>;
    private let m_wakeCounts: array<Int32>;
    private let m_wakeLogs: Int32;
    private let m_guardLastSeenPos: Vector4;

    public static func Get(gi: GameInstance) -> ref<GRSpawner> {
        return GameInstance.GetScriptableSystemsContainer(gi).Get(n"GangRetaliation.GRSpawner") as GRSpawner;
    }

    private func OnAttach() {
        GameInstance.GetDynamicEntitySystem().RegisterListener(n"GangRetaliation", this, n"OnEntityEvent");
        GameInstance.GetDynamicEntitySystem().RegisterListener(n"GRPreview", this, n"OnPreviewEntityEvent");
        // Entity/Initialize fires earlier than the DynamicEntitySystem "Spawned" event above - used here
        // only to attach a WorkspotResourceComponent to the invisible anchor before anything tries to
        // PlayInDeviceSimple into it (pattern confirmed from a real shipped mod, "Streets of Night City",
        // which uses this exact two-hook split for its own ambient-pose anchors).
        let handler: ref<CallbackSystemHandler> = GameInstance.GetCallbackSystem().RegisterCallback(n"Entity/Initialize", this, n"OnWorkspotTestInit");
        if IsDefined(handler) {
            handler.AddTarget(DynamicEntityTarget.Tag(n"GRWorkspotTest"));
        }
    }

    private func OnDetach() {
        GameInstance.GetDynamicEntitySystem().UnregisterListener(n"GangRetaliation", this, n"OnEntityEvent");
        GameInstance.GetDynamicEntitySystem().UnregisterListener(n"GRPreview", this, n"OnPreviewEntityEvent");
        GameInstance.GetCallbackSystem().UnregisterCallback(n"Entity/Initialize", this);
    }

    private func Now() -> Float {
        return EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance()));
    }

    public func GetGameDay() -> Float {
        return GameInstance.GetTimeSystem(this.GetGameInstance()).GetGameTimeStamp() / 86400.0;
    }

    public func GetTime() -> Float {
        return this.Now();
    }

    private func IndexOf(id: EntityID) -> Int32 {
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            if this.m_entityIDs[i] == id {
                return i;
            }
            i += 1;
        }
        return -1;
    }

    public func GetNemesisId(id: EntityID) -> Int32 {
        let index: Int32 = this.IndexOf(id);
        if index >= 0 {
            return this.m_nemesisIDs[index];
        }
        let left: Int32 = this.LeftoverIndex(id);
        return left >= 0 ? this.m_leftNemesis[left] : 0;
    }

    public func GetNemesisRank(id: EntityID) -> Int32 {
        let index: Int32 = this.IndexOf(id);
        if index >= 0 && index < ArraySize(this.m_speakers) {
            return this.RankOfSpeaker(this.m_speakers[index]);
        }
        let left: Int32 = this.LeftoverIndex(id);
        if left >= 0 && left < ArraySize(this.m_leftNames) {
            return this.RankOfSpeaker(this.m_leftNames[left]);
        }
        return 0;
    }

    public func GetNemesisLabel(id: EntityID) -> String {
        let index: Int32 = this.IndexOf(id);
        if index >= 0 && index < ArraySize(this.m_speakers) {
            return this.m_speakers[index];
        }
        let left: Int32 = this.LeftoverIndex(id);
        if left >= 0 && left < ArraySize(this.m_leftNames) {
            return this.m_leftNames[left];
        }
        return "";
    }

    public func IsNemesisSpawned(nemesisId: Int32) -> Bool {
        if nemesisId <= 0 {
            return false;
        }
        return ArrayContains(this.m_nemesisIDs, nemesisId) || ArrayContains(this.m_leftNemesis, nemesisId);
    }

    // A spawned Nemesis' entity (our spawn or a leftover), or null if it isn't spawned or loaded.
    private func NemesisEntity(nemesisId: Int32) -> ref<GameObject> {
        if nemesisId <= 0 {
            return null;
        }
        let entityID: EntityID;
        let index: Int32 = ArrayFindFirst(this.m_nemesisIDs, nemesisId);
        if index >= 0 && index < ArraySize(this.m_entityIDs) {
            entityID = this.m_entityIDs[index];
        } else {
            index = ArrayFindFirst(this.m_leftNemesis, nemesisId);
            if index < 0 || index >= ArraySize(this.m_leftIDs) {
                return null;
            }
            entityID = this.m_leftIDs[index];
        }
        return GameInstance.FindEntityByID(this.GetGameInstance(), entityID) as GameObject;
    }

    // Where a spawned Nemesis is right now (bounty quest marker, BountyQuests.reds). False if it isn't spawned or loaded.
    public func NemesisPosition(nemesisId: Int32, out pos: Vector4) -> Bool {
        let entity: ref<GameObject> = this.NemesisEntity(nemesisId);
        if !IsDefined(entity) {
            return false;
        }
        pos = entity.GetWorldPosition();
        return true;
    }

    // Bounty quest "Find" -> "Kill" (RedFalcon 2026-12-12: "can we make it line of sight for V?"): true once V has really spotted the
    // spawned Nemesis: within 60 m and inside V's view with no static geometry in between (PlayerSeesPos), or it is already fighting.
    // reason: what triggered it, for the log.
    public func NemesisSpottedByV(nemesisId: Int32, out reason: String) -> Bool {
        let entity: ref<GameObject> = this.NemesisEntity(nemesisId);
        if !IsDefined(entity) {
            return false;
        }
        let npc: ref<ScriptedPuppet> = entity as ScriptedPuppet;
        if IsDefined(npc) && NPCPuppet.IsInCombat(npc) {
            reason = "en combate";
            return true;
        }
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) {
            return false;
        }
        let pos: Vector4 = entity.GetWorldPosition();
        let distance: Float = Vector4.Distance(player.GetWorldPosition(), pos);
        if distance <= 60.0 && this.PlayerSeesPos(player, pos) {
            reason = "V lo ve a " + IntToString(Cast<Int32>(distance)) + " m";
            return true;
        }
        return false;
    }

    public func HasOwnSpawns() -> Bool {
        return ArraySize(this.m_entityIDs) > 0 || ArraySize(this.m_leftIDs) > 0;
    }

    public func GRProfState() -> String {
        return "spawned=" + IntToString(ArraySize(this.m_entityIDs)) + " leftovers=" + IntToString(ArraySize(this.m_leftIDs));
    }

    private func GetDirection(player: ref<PlayerPuppet>, angle: Float) -> Vector4 {
        return Vector4.RotateAxis(player.GetWorldForward(), Vector4(0.0, 0.0, 1.0, 0.0), angle / 180.0 * Pi());
    }

    private func GetGroundPosition(player: ref<PlayerPuppet>, angle: Float, distance: Float) -> Vector4 {
        let raw: Vector4 = player.GetWorldPosition() + this.GetDirection(player, angle) * distance;
        return GameInstance.GetNavigationSystem(this.GetGameInstance()).GetNearestNavmeshPointBelowOnlyHumanNavmesh(raw, 1.0, 5);
    }

    private func IsReachable(player: ref<PlayerPuppet>, pos: Vector4, distance: Float) -> Bool {
        let target: Vector4 = player.GetWorldPosition();
        if Vector4.IsZero(pos) || AbsF(pos.Z - target.Z) > 2.0 {
            return false;
        }
        let path: ref<NavigationPath> = GameInstance.GetNavigationSystem(this.GetGameInstance()).CalculatePathOnlyHumanNavmesh(pos, target, NavGenAgentSize.Human, 1.0);
        if !IsDefined(path) || ArraySize(path.path) < 2 {
            return false;
        }

        let last: Vector4 = path.path[ArraySize(path.path) - 1];
        return Vector4.Distance(last, target) < 3.0 && path.CalculateLength() < distance * 1.8 + 5.0;
    }

    public func IsClearSpot(pos: Vector4) -> Bool {
        let spatial: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
        let chest: Vector4 = pos + new Vector4(0.0, 0.0, 1.2, 0.0);
        let dirs: array<Vector4> = [new Vector4(0.6, 0.0, 0.0, 0.0), new Vector4(-0.6, 0.0, 0.0, 0.0), new Vector4(0.0, 0.6, 0.0, 0.0), new Vector4(0.0, -0.6, 0.0, 0.0)];
        let hits: Int32 = 0;
        for dir in dirs {
            let result: TraceResult;
            if spatial.SyncRaycastByCollisionGroup(chest, chest + dir, n"Static", result, true, false) {
                hits += 1;
            }
        }
        return hits < 3;
    }

    private func IsOpenSky(pos: Vector4) -> Bool {
        let result: TraceResult;
        return !GameInstance.GetSpatialQueriesSystem(this.GetGameInstance()).SyncRaycastByCollisionGroup(pos + new Vector4(0.0, 0.0, 2.0, 0.0), pos + new Vector4(0.0, 0.0, 40.0, 0.0), n"Static", result, true, false);
    }

    private func IsConnected(from: Vector4, to: Vector4) -> Bool {
        let path: ref<NavigationPath> = GameInstance.GetNavigationSystem(this.GetGameInstance()).CalculatePathOnlyHumanNavmesh(from, to, NavGenAgentSize.Human, 1.0);
        if !IsDefined(path) || ArraySize(path.path) < 2 {
            return false;
        }
        let last: Vector4 = path.path[ArraySize(path.path) - 1];
        return Vector4.Distance(last, to) < 3.0 && path.CalculateLength() < Vector4.Distance(from, to) * 2.0 + 10.0;
    }

    public func HasLineOfSight(player: ref<PlayerPuppet>, pos: Vector4) -> Bool {
        let result: TraceResult;
        let eyes: Vector4 = player.GetWorldPosition() + new Vector4(0.0, 0.0, 1.7, 0.0);
        return !GameInstance.GetSpatialQueriesSystem(this.GetGameInstance()).SyncRaycastByCollisionGroup(eyes, pos + new Vector4(0.0, 0.0, 1.5, 0.0), n"Static", result, true, false);
    }

    private func IsHiddenFromPlayer(player: ref<PlayerPuppet>, pos: Vector4) -> Bool {
        let toPos: Vector4 = pos - player.GetWorldPosition();
        toPos.Z = 0.0;
        if Vector4.GetAngleBetween(player.GetWorldForward(), toPos) < 70.0 {
            return false;
        }
        let result: TraceResult;
        let eyes: Vector4 = player.GetWorldPosition() + new Vector4(0.0, 0.0, 1.7, 0.0);
        let head: Vector4 = pos + new Vector4(0.0, 0.0, 1.8, 0.0);
        return !this.HasLineOfSight(player, pos)
            && GameInstance.GetSpatialQueriesSystem(this.GetGameInstance()).SyncRaycastByCollisionGroup(eyes, head, n"Static", result, true, false);
    }

    private func FindReachableSpot(player: ref<PlayerPuppet>, angle: Float, distance: Float) -> Vector4 {
        return this.FindSpot(player, angle, distance, 120.0, 0.45, false);
    }

    // looseHide (raids, 2026-12-11): hidden = V doesn't see it (PlayerSeesPos: outside his 50 deg view OR blocked), not
    // the strict out-of-view-AND-blocked rule, which fails everywhere in open ground.
    private func FindSpot(player: ref<PlayerPuppet>, angle: Float, distance: Float, maxOffset: Float, minScale: Float, hidden: Bool, opt looseHide: Bool) -> Vector4 {
        let offsets: array<Float> = [0.0, 15.0, -15.0, 30.0, -30.0, 45.0, -45.0, 60.0, -60.0, 80.0, -80.0, 120.0, -120.0];
        let scales: array<Float> = [1.0, 0.85, 0.7, 0.45];
        this.m_spotFails = [0, 0, 0, 0];
        for scale in scales {
            if scale >= minScale {
                for offset in offsets {
                    if AbsF(offset) <= maxOffset {
                        let pos: Vector4 = this.GetGroundPosition(player, angle + offset, distance * scale);
                        if !this.IsReachable(player, pos, distance * scale) {
                            this.m_spotFails[0] += 1;
                        } else {
                            if !this.IsOpenSky(pos) {
                                this.m_spotFails[1] += 1;
                            } else {
                                if !this.IsClearSpot(pos) {
                                    this.m_spotFails[2] += 1;
                                } else {
                                    if hidden && (looseHide ? this.PlayerSeesPos(player, pos) : !this.IsHiddenFromPlayer(player, pos)) {
                                        this.m_spotFails[3] += 1;
                                    } else {
                                        this.m_spotFound = true;
                                        return pos;
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        this.m_spotFound = false;
        return player.GetWorldPosition();
    }

    // 2026-12-01 (RedFalcon): vehicle-ambush placement by zone, measured from V's facing. Front = within 70 deg of
    // straight ahead, back = within 40 deg of straight behind (V is most likely moving along the line of
    // traffic); sides = everything else. All zones 50-80 m since 2026-12-05 (front/back were 90-120 m). Front/back are tried first, then sides.
    private func AmbushZone(forward: Vector4, toSpot: Vector4) -> Int32 {
        let angle: Float = Vector4.GetAngleBetween(forward, toSpot);
        if angle < 70.0 {
            return 0;
        }
        if angle > 140.0 {
            return 1;
        }
        return 2;
    }

    private func AmbushZoneName(zone: Int32) -> String {
        return zone == 0 ? "frente" : zone == 1 ? "atras" : "costado";
    }

    // Heading for the ambush car: pointing at V along its zone's axis - front faces back toward V, back faces V's own
    // direction, a side spot faces V at 90 deg (likely a cross street).
    private func AmbushFacing(forward: Vector4, toSpot: Vector4, zone: Int32) -> Vector4 {
        if zone == 0 {
            return forward * -1.0;
        }
        if zone == 1 {
            return forward;
        }
        let left: Vector4 = Vector4.RotateAxis(forward, new Vector4(0.0, 0.0, 1.0, 0.0), Pi() / 2.0);
        return Vector4.Dot(toSpot, left) > 0.0 ? left * -1.0 : left;
    }

    private func FlatForward(obj: ref<GameObject>) -> Vector4 {
        let f: Vector4 = obj.GetWorldForward();
        f.Z = 0.0;
        return Vector4.Normalize(f);
    }

    private func FindTrafficSpot(player: ref<PlayerPuppet>, out spawnPos: Vector4, out spawnOri: Quaternion) -> Bool {
        let traffic: ref<GRTraffic> = GRTraffic.Get(this.GetGameInstance());
        if !IsDefined(traffic) {
            return false;
        }
        let vehicles: array<ref<VehicleObject>> = traffic.GetVehicles();
        let playerPos: Vector4 = player.GetWorldPosition();
        let forward: Vector4 = this.FlatForward(player);
        let checkedPaths: Int32 = 0;
        let playerVehicleID: EntityID;
        let playerVehicle: wref<GameObject> = GetMountedVehicle(player);
        if IsDefined(playerVehicle) {
            playerVehicleID = playerVehicle.GetEntityID();
        }
        this.m_trafficFails = [ArraySize(vehicles), 0, 0, 0, 0];
        let passes: array<Int32> = [0, 1];
        for pass in passes {
            for vehicle in vehicles {
                let pos: Vector4 = vehicle.GetWorldPosition();
                let toSpot: Vector4 = pos - playerPos;
                toSpot.Z = 0.0;
                let dist: Float = Vector4.Length(toSpot);
                let zone: Int32 = this.AmbushZone(forward, toSpot);
                let own: Bool = vehicle.GetEntityID() == this.m_vehicleID || (EntityID.IsDefined(playerVehicleID) && vehicle.GetEntityID() == playerVehicleID);
                let wantedPass: Bool = (pass == 0 && zone != 2) || (pass == 1 && zone == 2);
                if wantedPass && !own {
                    // 2026-12-05 (RedFalcon): front/back 90-120 m -> 50-80 m, same as the sides; a car starting
                    // 90-120 m out rarely caught a moving V before its 35 s drive ran out.
                    let minD: Float = 50.0;
                    let maxD: Float = 80.0;
                    let facing: Vector4 = this.AmbushFacing(forward, toSpot, zone);
                    // The traffic lane must run roughly along that axis (either direction), so the heading fits the road.
                    let laneAngle: Float = Vector4.GetAngleBetween(this.FlatForward(vehicle), facing);
                    let aligned: Bool = laneAngle <= 45.0 || laneAngle >= 135.0;
                    if dist <= minD || dist >= maxD || !aligned || AbsF(pos.Z - playerPos.Z) > 6.0 {
                        this.m_trafficFails[1] += 1;
                    } else {
                        if checkedPaths >= 12 {
                            return false;
                        }
                        checkedPaths += 1;
                        let path: ref<NavigationPath> = GameInstance.GetNavigationSystem(this.GetGameInstance()).CalculatePathOnlyHumanNavmesh(pos, playerPos, NavGenAgentSize.Human, 5.0);
                        let pathLength: Float = IsDefined(path) ? path.CalculateLength() : 0.0;
                        if pathLength <= 0.0 || pathLength > 2.0 * dist {
                            this.m_trafficFails[2] += 1;
                        } else {
                            if !this.HasOpenSpaceForCarAt(pos, facing, spawnPos) {
                                this.m_trafficFails[3] += 1;
                            } else {
                                if this.HasLineOfSight(player, spawnPos) {
                                    this.m_trafficFails[4] += 1;
                                } else {
                                    spawnOri = Quaternion.BuildFromDirectionVector(facing);
                                    let ground: Vector4 = GameInstance.GetNavigationSystem(this.GetGameInstance()).GetNearestNavmeshPointBelowOnlyHumanNavmesh(spawnPos + new Vector4(0.0, 0.0, 1.0, 0.0), 0.5, 5);
                                    if !Vector4.IsZero(ground) && Vector4.Distance(ground, spawnPos) <= 10.0 {
                                        spawnPos = ground;
                                    }
                                    this.m_ambushSpotZone = zone;
                                    return true;
                                }
                            }
                        }
                    }
                }
            }
        }
        return false;
    }

    // No usable traffic: same zones/order/heading, placed directly with the vehicle chase's checks (ground within 10 m
    // of V's height, room for a car on that heading, a walkable path back to V no longer than 2x the distance) plus
    // out of V's sight. Front/back candidates first, then sides.
    private func FindAmbushSpotDirect(player: ref<PlayerPuppet>, out spawnPos: Vector4, out spawnOri: Quaternion) -> Bool {
        let playerPos: Vector4 = player.GetWorldPosition();
        let forward: Vector4 = this.FlatForward(player);
        let spatial: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
        let frontBack: array<Float> = [0.0, 30.0, -30.0, 180.0, 160.0, -160.0, 60.0, -60.0];
        let sides: array<Float> = [90.0, -90.0, 115.0, -115.0];
        let nearD: array<Float> = [50.0, 65.0, 80.0];
        let farD: array<Float> = [50.0, 65.0, 80.0];
        let passes: array<Int32> = [0, 1];
        this.m_ambushDirectTried = 0;
        for pass in passes {
            let angles: array<Float> = pass == 0 ? frontBack : sides;
            let distances: array<Float> = pass == 0 ? farD : nearD;
            for distance in distances {
                for angle in angles {
                    this.m_ambushDirectTried += 1;
                    let dir: Vector4 = Vector4.RotateAxis(forward, new Vector4(0.0, 0.0, 1.0, 0.0), angle / 180.0 * Pi());
                    let candidate: Vector4 = playerPos + dir * distance;
                    let rayStart: Vector4 = candidate;
                    rayStart.Z = playerPos.Z + 15.0;
                    let rayEnd: Vector4 = candidate;
                    rayEnd.Z = playerPos.Z - 15.0;
                    let hit: TraceResult;
                    if spatial.SyncRaycastByCollisionGroup(rayStart, rayEnd, n"Static", hit, true, false) && AbsF(hit.position.Z - playerPos.Z) <= 6.0 {
                        let ground: Vector4 = new Vector4(hit.position.X, hit.position.Y, hit.position.Z, 1.0);
                        let toSpot: Vector4 = ground - playerPos;
                        toSpot.Z = 0.0;
                        let zone: Int32 = this.AmbushZone(forward, toSpot);
                        let facing: Vector4 = this.AmbushFacing(forward, toSpot, zone);
                        if this.HasOpenSpaceForCarAt(ground, facing, spawnPos) && !this.HasLineOfSight(player, spawnPos) {
                            let path: ref<NavigationPath> = GameInstance.GetNavigationSystem(this.GetGameInstance()).CalculatePathOnlyHumanNavmesh(ground, playerPos, NavGenAgentSize.Human, 5.0);
                            let pathLength: Float = IsDefined(path) ? path.CalculateLength() : 0.0;
                            if pathLength > 0.0 && pathLength <= 2.0 * distance {
                                spawnOri = Quaternion.BuildFromDirectionVector(facing);
                                this.m_ambushSpotZone = zone;
                                return true;
                            }
                        }
                    }
                }
            }
        }
        return false;
    }

    private func HasSpaceForCar(vehicle: ref<VehicleObject>, out spawnPos: Vector4) -> Bool {
        let forward: Vector4 = vehicle.GetWorldForward();
        forward.Z = 0.0;
        forward = Vector4.Normalize(forward);
        return this.HasOpenSpaceForCarAt(vehicle.GetWorldPosition(), forward, spawnPos);
    }

    // Same clearance check as HasSpaceForCar, but anchored at an arbitrary point/heading instead of
    // an existing traffic vehicle - used by the Badlands open-field fallback below, where there is no
    // traffic vehicle to piggyback on in the first place.
    private func HasOpenSpaceForCarAt(origin: Vector4, forward: Vector4, out spawnPos: Vector4) -> Bool {
        let spatial: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
        let box: Vector4 = new Vector4(2.5, 4.0, 1.0, 0.0);
        let angles: array<Float> = [0.0, Pi()];
        for angle in angles {
            let dir: Vector4 = Vector4.RotateAxis(forward, new Vector4(0.0, 0.0, 1.0, 0.0), angle);
            let query: Vector4 = origin + dir * 10.0;
            query.Z += box.Z + 0.2;
            let rotation: EulerAngles = Quaternion.ToEulerAngles(Quaternion.BuildFromDirectionVector(dir));
            let hitStatic: TraceResult;
            let hitVehicle: TraceResult;
            if !spatial.Overlap(box, query, rotation, n"Static", hitStatic) && !spatial.Overlap(box, query, rotation, n"Vehicle", hitVehicle) {
                spawnPos = query;
                return true;
            }
        }
        return false;
    }

    // 2026-12-05 (RedFalcon): "if V is on a road on foot always spawn car". The native autodrive lane check
    // (AutoDriveSystem.CheckCurrentLaneValidity, as Dark Future uses it) only works from inside a car - it
    // said NotOnRoad on foot even in the middle of a freeway - so this uses traffic instead: V counts as near
    // a road when a moving car (not V's own, not ours) is within `radius` m at about V's height. Parked cars
    // don't count (parking lots, garages). An empty road reads as off-road.
    public func IsPlayerNearRoad(radius: Float) -> Bool {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        let traffic: ref<GRTraffic> = GRTraffic.Get(this.GetGameInstance());
        if !IsDefined(player) || !IsDefined(traffic) {
            return false;
        }
        let playerPos: Vector4 = player.GetWorldPosition();
        let playerVehicleID: EntityID;
        let playerVehicle: wref<GameObject> = GetMountedVehicle(player);
        if IsDefined(playerVehicle) {
            playerVehicleID = playerVehicle.GetEntityID();
        }
        for vehicle in traffic.GetVehicles() {
            if IsDefined(vehicle) && vehicle.GetEntityID() != this.m_vehicleID
                && !(EntityID.IsDefined(playerVehicleID) && vehicle.GetEntityID() == playerVehicleID)
                && AbsF(vehicle.GetCurrentSpeed()) > 1.0 {
                let pos: Vector4 = vehicle.GetWorldPosition();
                if Vector4.Distance2D(pos, playerPos) <= radius && AbsF(pos.Z - playerPos.Z) <= 6.0 {
                    return true;
                }
            }
        }
        // 2026-12-11 (RedFalcon: "let's get near a road create"; a Badlands ambush next to an empty road came on foot):
        // no moving traffic -> a real car lane from the lane map (lanes.yaml) within `radius` m flat and 6 m of height.
        if this.LoadCarLanes() {
            let laneDist: Float = this.LaneDistance2D(playerPos, 6.0, radius);
            if laneDist >= 0.0 && laneDist <= radius {
                GRDebugLog(this.GetGameInstance(), "Carretera: sin trafico, pero hay un carril a " + IntToString(Cast<Int32>(laneDist)) + " m de V", "Spawner");
                return true;
            }
        }
        return false;
    }

    // Flat distance from p to the nearest car-lane segment whose closest point is within maxDZ of p's height, or -1. Only
    // sure up to `radius` m: a lane further off may be missing (-1) or not be the nearest.
    private func LaneDistance2D(p: Vector4, maxDZ: Float, radius: Float) -> Float {
        let bestD: Float = -1.0;
        let near: array<Int32> = this.LanesNear(p, radius);
        for i in near {
            let count: Int32 = Cast<Int32>(this.m_carLanes[i + 1]);
            let p0: Int32 = i + 2;
            if count >= 2 {
                let k: Int32 = 0;
                while k < count - 1 {
                    let o: Int32 = p0 + k * 3;
                    let ax: Float = this.m_carLanes[o];
                    let ay: Float = this.m_carLanes[o + 1];
                    let bx: Float = this.m_carLanes[o + 3];
                    let by: Float = this.m_carLanes[o + 4];
                    // cheap reject: both ends over 150 m away on one axis
                    if !(AbsF(ax - p.X) > 150.0 && AbsF(bx - p.X) > 150.0) && !(AbsF(ay - p.Y) > 150.0 && AbsF(by - p.Y) > 150.0) {
                        let dx: Float = bx - ax;
                        let dy: Float = by - ay;
                        let len2: Float = dx * dx + dy * dy;
                        let t: Float = len2 > 0.01 ? ClampF(((p.X - ax) * dx + (p.Y - ay) * dy) / len2, 0.0, 1.0) : 0.0;
                        let cz: Float = this.m_carLanes[o + 2] + (this.m_carLanes[o + 5] - this.m_carLanes[o + 2]) * t;
                        if AbsF(cz - p.Z) <= maxDZ {
                            let cx: Float = ax + dx * t - p.X;
                            let cy: Float = ay + dy * t - p.Y;
                            let d: Float = SqrtF(cx * cx + cy * cy);
                            if bestD < 0.0 || d < bestD {
                                bestD = d;
                            }
                        }
                    }
                    k += 1;
                }
            }
        }
        return bestD;
    }

    // Badlands is wide open terrain with essentially no buildings to accidentally land a car on top
    // of - the rooftop risk FindSpot's generic fallback carries elsewhere (see StartVehicleAmbush)
    // doesn't apply there, so it's fine to place a vehicle ambush without a real traffic road to
    // anchor to.
    public func IsInBadlands() -> Bool {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) || !IsDefined(player.GetPreventionSystem()) {
            return false;
        }
        let current: wref<District> = player.GetPreventionSystem().GetCurrentDistrict();
        if !IsDefined(current) {
            return false;
        }
        let district: wref<District_Record> = current.GetDistrictRecord();
        let depth: Int32 = 0;
        while IsDefined(district) && depth < 6 {
            if StrContains(district.EnumName(), "Badlands") {
                return true;
            }
            district = district.ParentDistrict();
            depth += 1;
        }
        return false;
    }

    // 2026-12-11 (RedFalcon, Badlands lane test: "the car spawned floating in the air", 21 m from V): FindSpot could
    // return 31 m out (scale 0.45) and HasOpenSpaceForCarAt then moved the car 10 m (toward V) at the query height
    // (+1.2 m) with no ground check, so on a slope it hung in the air. Now: spots >= 56 m (scale 0.7), the first 3
    // tries hidden from V, the shifted point dropped onto the real ground (Static/Terrain ray, within 6 m of the
    // spot's height) and >= 45 m from V after the shift; up to 6 directions.
    private func FindOpenFieldVehicleSpot(player: ref<PlayerPuppet>, out spawnPos: Vector4, out spawnOri: Quaternion) -> Bool {
        let playerPos: Vector4 = player.GetWorldPosition();
        let tries: Int32 = 0;
        let fails: array<Int32> = [0, 0, 0, 0, 0];
        while tries < 8 {
            let pos: Vector4 = this.FindSpot(player, RandRangeF(0.0, 360.0), 80.0, 180.0, 0.7, tries < 3);
            if !this.m_spotFound {
                fails[0] += 1;
            } else {
                let forward: Vector4 = pos - playerPos;
                forward.Z = 0.0;
                forward = Vector4.Normalize(forward) * -1.0;
                let shifted: Vector4;
                let groundZ: Float;
                if !this.HasOpenSpaceForCarAt(pos, forward, shifted) {
                    fails[1] += 1;
                } else if !this.GroundNear(shifted, pos.Z, 6.0, groundZ) {
                    fails[2] += 1;
                } else if Vector4.Distance2D(shifted, playerPos) < 45.0 {
                    fails[3] += 1;
                } else if !this.IsFlatForCar(shifted, groundZ, forward) {
                    fails[4] += 1;
                } else {
                    spawnPos = shifted;
                    spawnPos.Z = groundZ + 0.3;
                    spawnOri = Quaternion.BuildFromDirectionVector(forward);
                    GRDebugLog(this.GetGameInstance(), "Vehiculo: campo abierto a " + IntToString(Cast<Int32>(Vector4.Distance2D(spawnPos, playerPos)))
                        + " m de V (intento " + IntToString(tries + 1) + (tries < 3 ? ", oculto" : "") + ", suelo a " + FloatToStringPrec(groundZ - pos.Z, 1) + " m del punto)", "Spawner");
                    return true;
                }
            }
            tries += 1;
        }
        GRDebugLog(this.GetGameInstance(), "Vehiculo: campo abierto sin sitio en 8 intentos | sin punto " + IntToString(fails[0]) + ", sin hueco " + IntToString(fails[1])
            + ", sin suelo " + IntToString(fails[2]) + ", muy cerca " + IntToString(fails[3]) + ", muy inclinado " + IntToString(fails[4]), "Spawner");
        return false;
    }

    // 2026-12-11 (RedFalcon, Badlands: "the car yeeted down the hill and disappeared"): ground 2 m ahead / behind / to
    // each side within ~22 deg of the centre (0.8 m rise over 2 m; was 0.55 / 15 deg, found nothing in 6 tries), so a car
    // set on a hillside doesn't roll off.
    private func IsFlatForCar(center: Vector4, centerZ: Float, forward: Vector4) -> Bool {
        let side: Vector4 = Vector4.RotateAxis(forward, new Vector4(0.0, 0.0, 1.0, 0.0), Pi() / 2.0);
        let probes: array<Vector4> = [forward * 2.0, forward * -2.0, side * 2.0, side * -2.0];
        for offset in probes {
            let z: Float;
            if !this.GroundNear(center + offset, centerZ, 2.0, z) || AbsF(z - centerZ) > 0.8 {
                return false;
            }
        }
        return true;
    }

    // Highest ground (Static or Terrain) under xy within `range` m of refZ.
    private func GroundNear(xy: Vector4, refZ: Float, range: Float, out groundZ: Float) -> Bool {
        let spatial: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
        let from: Vector4 = new Vector4(xy.X, xy.Y, refZ + range, 1.0);
        let to: Vector4 = new Vector4(xy.X, xy.Y, refZ - range, 1.0);
        let found: Bool = false;
        let hitStatic: TraceResult;
        if spatial.SyncRaycastByCollisionGroup(from, to, n"Static", hitStatic, true, false) {
            groundZ = hitStatic.position.Z;
            found = true;
        }
        let hitTerrain: TraceResult;
        if spatial.SyncRaycastByCollisionGroup(from, to, n"Terrain", hitTerrain, true, false) && (!found || hitTerrain.position.Z > groundZ) {
            groundZ = hitTerrain.position.Z;
            found = true;
        }
        return found;
    }

    // 2026-12-01 (RedFalcon: "can we also try to stagger the enemies a meter apart when spawning? and then if not
    // possible pick any available spot?"): up to 8 tries around the leader (fanning out, then closer in); the first
    // valid spot at least 1 m from everyone already spawned in this encounter wins, else the first valid spot at all,
    // else the leader's own spot as before.
    private func EscortSpot(leader: Vector4, index: Int32) -> Vector4 {
        let nav: ref<NavigationSystem> = GameInstance.GetNavigationSystem(this.GetGameInstance());
        let fallback: Vector4 = Vector4.EmptyVector();
        let k: Int32 = 0;
        while k < 8 {
            let angle: Float = Cast<Float>(index) * 2.4 + Cast<Float>(k) * 0.8 + RandRangeF(-0.4, 0.4);
            let radius: Float = k < 4 ? RandRangeF(2.5, 5.0) : RandRangeF(1.5, 3.0);
            let raw: Vector4 = leader + new Vector4(CosF(angle) * radius, SinF(angle) * radius, 1.0, 0.0);
            let pos: Vector4 = nav.GetNearestNavmeshPointBelowOnlyHumanNavmesh(raw, 1.0, 5);
            // 2026-12-11 (RedFalcon: an ambush escort spawned inside a building): an escort spot also needs open sky (no
            // interior) and a short walk to the leader (not round through a door), like the leader's own FindSpot checks.
            if !Vector4.IsZero(pos) && AbsF(pos.Z - leader.Z) <= 1.5 && this.IsClearSpot(pos) && this.IsOpenSky(pos)
                && this.EscortCanReach(pos, leader) {
                if this.IsSpaced(pos, this.m_spawnPositions) {
                    return pos;
                }
                if Vector4.IsZero(fallback) {
                    fallback = pos;
                }
            }
            k += 1;
        }
        return Vector4.IsZero(fallback) ? leader : fallback;
    }

    // A walkable path from an escort spot to its leader, at most 1.5x the straight distance + 3 m.
    private func EscortCanReach(from: Vector4, leader: Vector4) -> Bool {
        let path: ref<NavigationPath> = GameInstance.GetNavigationSystem(this.GetGameInstance()).CalculatePathOnlyHumanNavmesh(from, leader, NavGenAgentSize.Human, 1.0);
        if !IsDefined(path) || ArraySize(path.path) < 2 {
            return false;
        }
        let last: Vector4 = path.path[ArraySize(path.path) - 1];
        return Vector4.Distance(last, leader) < 1.5 && path.CalculateLength() <= Vector4.Distance(from, leader) * 1.5 + 3.0;
    }

    // True if pos is at least 1 m from every position in taken.
    public func IsSpaced(pos: Vector4, taken: array<Vector4>) -> Bool {
        for t in taken {
            if !Vector4.IsZero(t) && Vector4.Distance(pos, t) < 1.0 {
                return false;
            }
        }
        return true;
    }

    public func SpawnedPositions() -> array<Vector4> {
        return this.m_spawnPositions;
    }

    // A group member's spot around a raid/gang-war anchor: up to 12 random tries within +-jitter; the first valid one
    // at least 1 m from everything in taken wins, else the first valid one at all, else the anchor. Valid = walkable
    // floor, within maxDZ of the anchor's height, IsClearSpot, and (if hideFrom is set) hidden from V.
    // 2026-12-14 (RedFalcon, player reports of gang-war members spawning where V can't reach): also open sky and a short
    // walk to the anchor (EscortCanReach), like ambush escorts since 2026-12-11. The anchor itself already passed
    // FindSpot's route-to-V check, so a member that can walk to it can be reached by V.
    public func GroupSpot(at: Vector4, jitter: Float, maxDZ: Float, taken: array<Vector4>, hideFrom: ref<PlayerPuppet>) -> Vector4 {
        let nav: ref<NavigationSystem> = GameInstance.GetNavigationSystem(this.GetGameInstance());
        let fallback: Vector4 = Vector4.EmptyVector();
        let k: Int32 = 0;
        while k < 12 {
            let raw: Vector4 = at + new Vector4(RandRangeF(-jitter, jitter), RandRangeF(-jitter, jitter), 1.0, 0.0);
            let pos: Vector4 = nav.GetNearestNavmeshPointBelowOnlyHumanNavmesh(raw, 1.0, 5);
            if !Vector4.IsZero(pos) && AbsF(pos.Z - at.Z) <= maxDZ && this.IsClearSpot(pos) && this.IsOpenSky(pos)
                && this.EscortCanReach(pos, at) && (!IsDefined(hideFrom) || this.IsHiddenFromPlayer(hideFrom, pos)) {
                if this.IsSpaced(pos, taken) {
                    return pos;
                }
                if Vector4.IsZero(fallback) {
                    fallback = pos;
                }
            }
            k += 1;
        }
        return Vector4.IsZero(fallback) ? at : fallback;
    }

    public func FindWarSpot(angle: Float, distance: Float) -> Vector4 {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) {
            return Vector4.EmptyVector();
        }
        let pos: Vector4 = this.FindReachableSpot(player, angle, distance);
        return this.m_spotFound ? pos : Vector4.EmptyVector();
    }

    private func GetFacingPlayer(player: ref<PlayerPuppet>, from: Vector4) -> Quaternion {
        return EulerAngles.ToQuat(Vector4.ToRotation(player.GetWorldPosition() - from));
    }

    private func SpawnAt(nemesisId: Int32, entry: String, lookArg: String, position: Vector4, orientation: Quaternion, line: String, speaker: String) -> Bool {
        let des: ref<DynamicEntitySystem> = GameInstance.GetDynamicEntitySystem();
        if !IsDefined(des) || !des.IsReady() {
            return false;
        }
        // "record#appearance" from the roster (ordinary members); a Nemesis passes its own appearance.
        let recordID: String = GRRecordOf(entry);
        let appearance: String = StrLen(lookArg) > 0 ? lookArg : GRLookOf(entry);
        let spec: ref<DynamicEntitySpec> = new DynamicEntitySpec();
        spec.recordID = TDBID.Create(recordID);
        spec.appearanceName = StrLen(appearance) > 0 ? StringToName(appearance) : n"random";
        spec.position = position;
        spec.orientation = orientation;
        spec.persistState = false;
        spec.persistSpawn = false;
        // 2026-12-14: convoy riders spawn up to ~190 m out; with alwaysSpawned false the Militech troopers at 184 m
        // never streamed in (raid #506), so the convoy sets m_spawnAlways while it spawns its riders.
        spec.alwaysSpawned = this.m_spawnAlways;
        spec.spawnInView = true;
        spec.active = true;
        ArrayPush(spec.tags, n"GangRetaliation");

        let entityID: EntityID = des.CreateEntity(spec);
        ArrayPush(this.m_entityIDs, entityID);
        ArrayPush(this.m_spawnPositions, position);
        ArrayPush(this.m_nemesisIDs, nemesisId);
        ArrayPush(this.m_wasNemesis, nemesisId > 0);
        ArrayPush(this.m_lines, line);
        ArrayPush(this.m_speakers, speaker);
        let noMappin: NewMappinID;
        ArrayPush(this.m_mappins, noMappin);
        ArrayPush(this.m_hasMappin, false);
        ArrayPush(this.m_sides, this.m_spawnSide);
        if this.m_spawnSide == 1 {
            ArrayPush(this.m_raidForceIDs, entityID);
        }
        // Loop the ambient-pose system into real stronghold guards, 2026-11-27 ("lets loop it into the
        // real stronghold/bounty code") - gated to m_strongholdMode only, matching the same flag
        // OnEntityEvent's Spawned handler already checks to decide this guard's attitude (real stronghold
        // guards go Hostile immediately, unlike ambush/raid Nemeses which announce with a combat stim -
        // neither gets the debug preview harness's AIA_Friendly override). A guard spawning Hostile isn't
        // the same as being IN COMBAT - it still has to actually detect V first (TickGuards' own
        // KeepSensesAwake loop forces that once V is within 90m) - so there's a real, safe idle window to
        // fill with ambient poses before that happens. TickWorkspotLoop (EnrollWorkspotGuard here) checks
        // NPCPuppet.IsInCombat() every tick and immediately releases the pose/patrol the instant combat
        // actually starts, so this never competes with real combat AI.
        // User's call 2026-11-29: if the squad's already alerted (another guard spawned earlier in this
        // same staggered fill is already fighting - FillPosts spawns posts across several ticks, not all
        // at once), there's no point posing this one for even a moment before TickWorkspotLoop immediately
        // releases it next tick anyway - skip the pose assignment for it entirely and leave it to the
        // engine's own combat AI from the start.
        if EntityID.IsDefined(entityID) && this.m_strongholdMode && !this.AnyGuardInCombat() {
            this.EnrollWorkspotGuard(entityID, recordID, position);
        }
        return true;
    }

    private func AnyGuardInCombat() -> Bool {
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && NPCPuppet.IsInCombat(npc) {
                return true;
            }
            i += 1;
        }
        return false;
    }

    // 2026-11-29 (user: "i killed people right in front of the others and they never even went on alert",
    // then: "but if i stealth kill out of line of sight or hearing, it doesnt alert right?", then: "is
    // there any form of trigger that can use the game's vision/hearing for alerting... it feels like we
    // have to build a lot of code for something that appears to exist already") - correct: a hand-rolled
    // distance check to a corpse (tried first, reverted) can't tell "saw it happen" from "was merely
    // nearby" the way the engine's own vision system can. GRDetection.IsAwareOfPlayer() already wraps the
    // real native truth (TargetTrackingExtension.GetTrackedLocation().visible - confirmed strict "has
    // actually seen V", not just suspected/heard, when this was built earlier for aware-vs-unaware kill
    // scoring) - reused here instead of guessing. True only for a guard who has genuinely, visually spotted
    // V right now; false for one who hasn't, regardless of raw distance - a kill out of real line of sight
    // stays unnoticed, same as vanilla. (The original blanket "is ANY guard aware" helper that lived here
    // was replaced 2026-12-01 by the radius/delay-scoped checks below, once the squad cascade stopped being
    // "any guard anywhere alerts everyone".)

    // 2026-12-01: nearest of a set of pre-collected positions to a given point, or -1.0 if the set is empty.
    // Used by TickGuards' radius-scoped squad-alert cascade (positions pre-filtered by the 3s delay there).
    private func NearestDistance(pos: Vector4, positions: array<Vector4>) -> Float {
        let best: Float = -1.0;
        let i: Int32 = 0;
        while i < ArraySize(positions) {
            let d: Float = Vector4.Distance(pos, positions[i]);
            if best < 0.0 || d < best {
                best = d;
            }
            i += 1;
        }
        return best;
    }

    // 2026-12-01: distance from pos to the nearest enrolled guard who is RIGHT NOW aware/in-combat (own
    // perception, no delay) - used by TickWorkspotLoop's pose-break check so a posed guard only wakes early
    // because of a nearby teammate's alarm, not one clear across the whole site. -1.0 if none are aware.
    private func AwareGuardDistance(pos: Vector4, player: ref<PlayerPuppet>) -> Float {
        let best: Float = -1.0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && (NPCPuppet.IsInCombat(npc) || GRDetection.IsAwareOfPlayer(npc, player)) {
                let d: Float = Vector4.Distance(pos, npc.GetWorldPosition());
                if best < 0.0 || d < best {
                    best = d;
                }
            }
            i += 1;
        }
        return best;
    }

    // 2026-12-01: true if some enrolled guard within 3m of pos is right now aware/in-combat. Wraps
    // AwareGuardDistance so callers don't have to remember its -1.0-means-none sentinel (a bare "<= 3.0"
    // would otherwise be true for -1.0 too).
    // 2026-11-30 (user: "i thought it was a single toggle, that does change how i want to approach it. I
    // would reduce it to 3 meters, or 9 feet" - reduced from 25.0 to match TickGuards' own ALERT_RADIUS,
    // once the user understood this and the hostility cascade are both hop-by-hop chains, not one
    // site-wide broadcast) - a guard's idle pose now only breaks for a teammate who is genuinely close,
    // not clear across the stronghold.
    private func NearbyGuardIsAware(pos: Vector4, player: ref<PlayerPuppet>) -> Bool {
        let d: Float = this.AwareGuardDistance(pos, player);
        return d >= 0.0 && d <= 3.0;
    }

    public func GetNemesisName(id: EntityID) -> String {
        let index: Int32 = this.IndexOf(id);
        if index >= 0 {
            if this.m_nemesisIDs[index] > 0 {
                return this.m_speakers[index];
            }
            return this.GetDeadName(id);
        }
        let left: Int32 = this.LeftoverIndex(id);
        if left >= 0 {
            if this.m_leftNemesis[left] > 0 {
                return this.m_leftNames[left];
            }
            return this.GetDeadName(id);
        }
        return this.GetDeadName(id);
    }

    private func RememberDeadName(id: EntityID, name: String) {
        if StrLen(name) == 0 {
            return;
        }
        let i: Int32 = 0;
        while i < ArraySize(this.m_deadNameIDs) {
            if this.m_deadNameIDs[i] == id {
                this.m_deadNameValues[i] = name;
                return;
            }
            i += 1;
        }
        ArrayPush(this.m_deadNameIDs, id);
        ArrayPush(this.m_deadNameValues, name);
    }

    private func GetDeadName(id: EntityID) -> String {
        let i: Int32 = 0;
        while i < ArraySize(this.m_deadNameIDs) {
            if this.m_deadNameIDs[i] == id {
                return this.m_deadNameValues[i];
            }
            i += 1;
        }
        return "";
    }

    // 2026-12-01 (RedFalcon): the registered Nemesis skull mappin (AddMappin + deferred TickMappins + off/on toggle)
    // was removed - it never showed for a Nemesis spawned near V. Rank icons now come from the game's own overhead
    // marker (NemesisIcon.reds). RemoveMappin and m_mappins/m_hasMappin stay as harmless no-ops for the cleanup paths.
    private func RemoveMappin(index: Int32) {
        if this.m_hasMappin[index] {
            GameInstance.GetMappinSystem(this.GetGameInstance()).UnregisterMappin(this.m_mappins[index]);
            this.m_hasMappin[index] = false;
        }
    }

    // Tags the entity SpawnPosted just made as a crew guard.
    public func TagCrew(tag: String) {
        let n: Int32 = ArraySize(this.m_entityIDs);
        if n == 0 {
            return;
        }
        ArrayPush(this.m_crewIDs, this.m_entityIDs[n - 1]);
        ArrayPush(this.m_crewTags, tag);
        if ArraySize(this.m_crewIDs) > 200 {
            ArrayErase(this.m_crewIDs, 0);
            ArrayErase(this.m_crewTags, 0);
        }
    }

    // A crew guard is gone for good (dead / knocked out, or promoted to Nemesis): tell init.lua once so the place is
    // refilled later. reason: "muerto" or "nemesis".
    public func CrewLost(id: EntityID, reason: String) {
        let i: Int32 = 0;
        while i < ArraySize(this.m_crewIDs) {
            if this.m_crewIDs[i] == id {
                let stronghold: ref<GRStronghold> = GRStronghold.Get(this.GetGameInstance());
                if IsDefined(stronghold) {
                    stronghold.AddEvent("crewlost:" + this.m_crewTags[i] + ":" + reason);
                }
                ArrayErase(this.m_crewIDs, i);
                ArrayErase(this.m_crewTags, i);
                return;
            }
            i += 1;
        }
    }

    public func MarkDead(id: EntityID) {
        this.CrewLost(id, "muerto");
        let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as ScriptedPuppet;
        // 2026-11-29 (user: "killed people right in front of the others and they never even went on alert",
        // then confirmed the better fix: use the engine's own vision/hearing instead of hand-rolled checks)
        // - vanilla's own NPCPuppet death handling calls GetReactionSystem().MarkDeadBody(...) automatically
        // (confirmed in the decompiled vanilla dump, NPCPuppet.swift), which should already alert anyone
        // nearby that can see/hear it through the native reaction system - but these are dynamically
        // CreateEntity-spawned actors, not guaranteed to run every bit of that normal lifecycle the same way
        // a scripted/quest NPC would. Broadcasting it ourselves here is just insurance, using the exact same
        // TweakDB radius vanilla's own reactionComponent reads (stims.DeadBodyStimuli.radius) rather than
        // guessing a number - if the native call already fired this is a harmless duplicate, and if it
        // didn't, this makes sure it happens anyway. Real radius-based engine propagation (sight/hearing/
        // occlusion all handled natively), not a manual distance loop over our own squad.
        if IsDefined(npc) {
            StimBroadcasterComponent.BroadcastStim(npc, gamedataStimType.DeadBody, TweakDBInterface.GetFloat(t"stims.DeadBodyStimuli.radius", 10.00));
        }
        let index: Int32 = this.IndexOf(id);
        if index >= 0 {
            this.RemoveMappin(index);
            if this.m_nemesisIDs[index] > 0 {
                this.RememberDeadName(id, this.m_speakers[index]);
                this.GiveDownShard(id, this.m_nemesisIDs[index]);
                this.RecordDeath(this.m_nemesisIDs[index], npc, id);
                this.m_nemesisIDs[index] = 0;
            }
            return;
        }
        let left: Int32 = this.LeftoverIndex(id);
        if left >= 0 && this.m_leftNemesis[left] > 0 {
            this.RememberDeadName(id, this.m_leftNames[left]);
            this.GiveDownShard(id, this.m_leftNemesis[left]);
            this.RecordDeath(this.m_leftNemesis[left], npc, id);
            this.m_leftNemesis[left] = 0;
        }
    }

    private func GiveDownShard(id: EntityID, nemesisId: Int32) {
        let intel: ref<GRIntelSystem> = GRIntelSystem.Get(this.GetGameInstance());
        if IsDefined(intel) {
            intel.OnNemesisDown(id, nemesisId, Max(1, this.GetNemesisRank(id)));
        }
    }

    private func RecordDeath(nemesisId: Int32, npc: ref<ScriptedPuppet>, id: EntityID) {
        let headRemoved: Bool = ArrayContains(this.m_headRemovedIds, id);
        let kind: String = this.DeathKind(nemesisId, npc);
        ArrayPush(this.m_deaths, nemesisId);
        ArrayPush(this.m_deathEntityIDs, id);
        ArrayPush(this.m_deathSince, this.Now());
        let cause: String = this.TakeLastHit(nemesisId);
        if Equals(cause, "") {
            cause = "v";
            GRLog("Nemesis #" + IntToString(nemesisId) + ": muerte atribuida a V (" + kind + "): ningun golpe de otro actor registrado (derribo/remate tras hack o golpe de V)");
        }
        if NotEquals(cause, "v") && this.KilledByPlayer(npc as NPCPuppet) {
            GRLog("Nemesis #" + IntToString(nemesisId) + ": muerte indirecta (" + cause + "), atribuida a V");
            cause = "v";
        }
        let touchAge: Float = this.TakeVTouchAge(nemesisId);
        if NotEquals(cause, "v") && touchAge >= 0.0 && touchAge <= GRSpawner.VTouchWindow() {
            GRLog("Nemesis #" + IntToString(nemesisId) + ": V lo toco hace " + FloatToStringPrec(touchAge, 1) + " s (hackeo/golpe), atribuida a V");
            cause = "v";
        }
        let bountyCause: String = cause;
        if NotEquals(cause, "v") && touchAge >= 0.0 {
            GRLog("Nemesis #" + IntToString(nemesisId) + ": V lo toco en este encuentro (hace " + FloatToStringPrec(touchAge, 1) + " s), el contrato cuenta como de V");
            bountyCause = "v";
        }
        if Equals(kind, "confirmed") && NotEquals(cause, "v") && !headRemoved {
            kind = "normal";
        }
        if headRemoved {
            kind = "confirmed";
        }
        ArrayPush(this.m_deathKinds, kind);
        ArrayPush(this.m_deathCauses, cause);
        let strongholdRef: ref<GRStronghold> = GRStronghold.Get(this.GetGameInstance());
        ArrayPush(this.m_bountyIds, nemesisId);
        ArrayPush(this.m_bountyKinds, kind);
        ArrayPush(this.m_bountyCauses, bountyCause);
        ArrayPush(this.m_bountyLairs, IsDefined(strongholdRef) && strongholdRef.SpawnedInLair(nemesisId));
        ArrayRemove(this.m_finisherIds, nemesisId);
        ArrayRemove(this.m_headRemovedIds, id);
        GRLog("Nemesis #" + IntToString(nemesisId) + " muerto (" + kind + ", " + cause + ", decapitado=" + (headRemoved ? "si" : "no") + ")");
    }

    public func MarkHeadRemoved(id: EntityID) {
        this.MarkPermanentDeath(id, "decapitacion");
    }

    // 2026-12-30 (RedFalcon: "treat it the same"): a body torn apart, also when it was already down, is as final as a lost head.
    public func MarkBlownApart(id: EntityID) {
        this.MarkPermanentDeath(id, "cuerpo destrozado");
    }

    // 2026-12-11 (RedFalcon: "black wall kills... theres no saving them so potentially they should be treated like
    // decapitations"): called from the NPCPuppet.OnDeath wrap (Detection.reds) when NPCPuppet.GRBlackwallMarker finds a
    // Blackwall marker on a dying body. Only Nemeses (tracked, leftover, pending or downed) are marked.
    public func MarkBlackwall(id: EntityID, marker: String) {
        let known: Bool = this.GetNemesisId(id) > 0 || ArrayContains(this.m_deathEntityIDs, id) || ArrayContains(this.m_downedBodyIds, id);
        if !known {
            return;
        }
        GRDebugLog(this.GetGameInstance(), "Muerte por Blackwall: " + this.GetNemesisLabel(id) + " (" + marker + "): muerte definitiva, no vuelve", "Spawner");
        this.MarkPermanentDeath(id, "Blackwall");
    }

    // 2026-12-29 (Patch II #639, down 16:00:28, dead 16:00:38; RedFalcon: "yes"): a Nemesis knocked out and killed before
    // the result is settled (GetDeathAge) is a normal kill, not a knockout that always comes back.
    public func MarkFinishedOff(id: EntityID) {
        let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as ScriptedPuppet;
        if !IsDefined(npc) || !npc.IsDead() {
            return;
        }
        let i: Int32 = ArraySize(this.m_deathEntityIDs) - 1;
        while i >= 0 {
            if this.m_deathEntityIDs[i] == id && i < ArraySize(this.m_deathKinds) && Equals(this.m_deathKinds[i], "knockout") {
                this.m_deathKinds[i] = "normal";
                GRDebugLog(this.GetGameInstance(), "Nemesis #" + IntToString(this.m_deaths[i]) + ": rematado tras el derribo, cuenta como muerte normal", "Spawner");
            }
            i -= 1;
        }
    }

    private func MarkPermanentDeath(id: EntityID, reason: String) {
        let pendingIndex: Int32 = ArraySize(this.m_deathEntityIDs) - 1;
        while pendingIndex >= 0 {
            if Equals(this.m_deathEntityIDs[pendingIndex], id) {
                if NotEquals(this.m_deathKinds[pendingIndex], "confirmed") {
                    this.m_deathKinds[pendingIndex] = "confirmed";
                    GRLog("Nemesis #" + IntToString(this.m_deaths[pendingIndex]) + ": " + reason + " llegada tras la muerte, actualizada a confirmada (no vuelve)");
                }
                return;
            }
            pendingIndex -= 1;
        }
        let downedIndex: Int32 = ArraySize(this.m_downedBodyIds) - 1;
        while downedIndex >= 0 {
            if Equals(this.m_downedBodyIds[downedIndex], id) {
                let nemesisId: Int32 = this.m_downedNemesisIds[downedIndex];
                this.ForgetDowned(downedIndex);
                ArrayPush(this.m_lateConfirmIds, nemesisId);
                GRLog("Nemesis #" + IntToString(nemesisId) + ": " + reason + " mientras seguia derribado, el derribo pasa a muerte confirmada (no vuelve)");
                return;
            }
            downedIndex -= 1;
        }
        if !ArrayContains(this.m_headRemovedIds, id) {
            ArrayPush(this.m_headRemovedIds, id);
            GRLog(reason + " registrada (entidad en espera de muerte confirmada)");
        }
    }

    // Public wrapper for GRDetection.OnNPCDeath (Detection.reds): it already resolves a ScriptedPuppet from
    // the dying entity's ID, and needs this same broader V-attribution check (vehicle rams, ForceKill,
    // grapple, not just a direct hit) to decide whether a kill - not just a knockout - rolls for an intel
    // shard, 2026-11-19.
    public func WasKilledByPlayer(npc: ref<ScriptedPuppet>) -> Bool {
        return this.KilledByPlayer(npc as NPCPuppet);
    }

    private func KilledByPlayer(npc: ref<NPCPuppet>) -> Bool {
        if !IsDefined(npc) {
            return false;
        }
        if ScriptedPuppet.IsBeingGrappled(npc) {
            return true;
        }
        let sources: array<wref<GameObject>>;
        ArrayPush(sources, npc.GetMyKiller());
        ArrayPush(sources, GetMountedVehicle(npc));
        let effects: array<TweakDBID> = [t"BaseStatusEffect.ForceKill", t"BaseStatusEffect.Unconscious"];
        for effectID in effects {
            let effect: ref<StatusEffect> = StatusEffectHelper.GetStatusEffectByID(npc, effectID);
            if IsDefined(effect) {
                ArrayPush(sources, GameInstance.FindEntityByID(this.GetGameInstance(), effect.GetInstigatorEntityID()) as GameObject);
            }
        }
        for source in sources {
            let vehicle: ref<VehicleObject> = source as VehicleObject;
            if IsDefined(source) && (source.IsPlayer() || (IsDefined(vehicle) && vehicle.IsDestroyed() && vehicle.GRHitByPlayer())) {
                return true;
            }
        }
        return false;
    }

    private func DeathKind(nemesisId: Int32, npc: ref<ScriptedPuppet>) -> String {
        // 2026-12-11 (RedFalcon: "real knockout should only count"): the game's "defeated" state (downed at 0.1% by lethal
        // damage) is a normal death, not a knockout; only a real knockout is (GRDetection.IsKnockedOut).
        if IsDefined(npc) && GRDetection.IsKnockedOut(npc) {
            return "knockout";
        }
        if ArrayContains(this.m_finisherIds, nemesisId) {
            return "confirmed";
        }
        return "normal";
    }

    // 2026-11-30 - called from GRTraits's CalculateSourceModifiers hook (Traits.reds) for a genuine
    // player-wielded-weapon hit landing on one of this mod's own spawns, whether a mook or a Nemesis
    // (unlike RecordHitBy/RecordRaidHitByV below, which are keyed to nemesisId and never see plain
    // mooks at all). Feeds TickGuards' de-escalation "direct hit" check (Spawner.reds) with an
    // unambiguous event signal instead of a health-percent poll, which misread incidental damage
    // (friendly-fire scrums, the user's own car running someone over) as a deliberate attack.
    // 2026-11-30 (Distract Enemies, user: "since the game controls that, i imagine it should end up the
    // same. let's do that, ensure some logging is in place") - called from the wrapped vanilla AI task
    // SetDeviceInvestigationData (bottom of this file). Its Activate is the exact moment the game commits an
    // NPC to investigating a distracted device AND applies the DISTRACTION outline the player sees, so the
    // guard reinforced here is always the one the game itself picked/highlighted. started=false is the
    // task's Deactivate (native investigation over, for whatever reason) - logged with enough state to see
    // what cut it short. The actual pose release + reinforced walk happens in TickDeviceInvestigation.
    public func OnGuardDeviceInvestigate(id: EntityID, point: Vector4, device: wref<GameObject>, started: Bool) {
        if !this.IsOwnSpawn(id) {
            return;
        }
        let gi: GameInstance = this.GetGameInstance();
        let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, id) as ScriptedPuppet;
        if !IsDefined(npc) {
            return;
        }
        let gIdx: Int32 = this.IndexOf(id);
        let label: String = gIdx >= 0 ? this.GuardLabel(gIdx, npc) : EntityID.ToDebugString(id);
        let deviceName: String = IsDefined(device) ? NameToString(device.GetClassName()) : "?";
        let k: Int32 = -1;
        let w: Int32 = 0;
        while w < ArraySize(this.m_workspotGuardIDs) {
            if this.m_workspotGuardIDs[w] == id {
                k = w;
            }
            w += 1;
        }
        let now: Float = this.Now();
        if started {
            if k < 0 {
                GRLog("Distraccion: " + label + " elegido por el juego para investigar " + deviceName + ", pero no esta en el bucle de poses - se deja al juego");
                return;
            }
            let inv: ref<GRDeviceInvestigation> = this.m_workspotInvest[k];
            let target: Vector4 = point;
            if Vector4.IsZero(target) && IsDefined(device) {
                target = device.GetWorldPosition();
            }
            if Vector4.IsZero(target) {
                GRLog("Distraccion: " + label + " elegido para investigar " + deviceName + " pero sin punto valido - se deja al juego");
                return;
            }
            let latched: Bool = inv.until > now && !inv.nativeSeen;
            if latched {
                GRLog("Distraccion: el juego si empezo la investigacion de " + label + " tras liberar su pose ("
                    + FloatToStringPrec(now - inv.startedAt, 1) + "s despues)");
            }
            inv.until = now + 20.0;
            inv.point = target;
            if !Equals(deviceName, "?") || !latched {
                inv.deviceName = deviceName;
            }
            inv.native = true;
            inv.nativeSeen = true;
            inv.startedAt = now;
            inv.startDist = Vector4.Distance2D(npc.GetWorldPosition(), target);
            inv.nextMove = now;
            inv.tookOver = false;
            inv.arrived = false;
            inv.endLogged = false;
            let msg: String = "Distraccion: " + label + " elegido por el juego para investigar " + deviceName
                + " a " + FloatToStringPrec(inv.startDist, 1) + "m (posado=" + ToString(GameInstance.GetWorkspotSystem(gi).IsActorInWorkspot(npc)) + ")";
            GRLog(msg);
            GRPushDebugLine(gi, msg, "Stronghold");
        } else {
            let watch: ref<GRGuardWatch> = this.WatchOf(id);
            let player: ref<PlayerPuppet> = GetPlayer(gi);
            if k < 0 {
                GRLog("Distraccion: el juego termina la investigacion de " + label + " (fuera del bucle de poses)");
                return;
            }
            let inv: ref<GRDeviceInvestigation> = this.m_workspotInvest[k];
            inv.native = false;
            let msg: String = "Distraccion: el juego termina la investigacion de " + label + " tras "
                + FloatToStringPrec(now - inv.startedAt, 1) + "s, a " + FloatToStringPrec(Vector4.Distance2D(npc.GetWorldPosition(), inv.point), 1)
                + "m del punto | llego=" + ToString(inv.arrived) + " estado=" + this.AIStateName(npc.GetHighLevelStateFromBlackboard())
                + " actitud=" + (IsDefined(player) ? this.AttitudeName(GameObject.GetAttitudeBetween(npc, player)) : "?")
                + " combate=" + ToString(NPCPuppet.IsInCombat(npc));
            GRLog(msg);
            GRPushDebugLine(gi, msg, "Stronghold");
        }
    }

    // Runs every TickWorkspotLoop tick for each enrolled guard; returns true while a device investigation
    // is active (feeds reactionBreak, so the pose is released and re-posing held off). Lets the native
    // investigate walk run on its own; only takes over (our own GRMoveTo to the game's own distraction
    // point, re-issued every 4s) if the native task ended before the guard got there, or the guard hasn't
    // closed at least 1m in its first 4s. Once there: ~6s look-around, then the normal grace window +
    // walk-home/re-pose path takes it from there.
    // See m_workspotParked. Returns true while the guard is parked (caller skips all pose logic for it).
    private func NoNewPosesNow() -> Bool {
        if !this.m_strongholdMode {
            return false;
        }
        let gi: GameInstance = this.GetGameInstance();
        let sys: ref<GRStronghold> = GRStronghold.Get(gi);
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        return IsDefined(sys) && IsDefined(player) && Vector4.Distance2D(player.GetWorldPosition(), sys.GetActivePos()) > 80.0;
    }

    // 2026-12-01 (crash driving away from a stronghold: parking, a fresh re-pose and the 100 m reset deleting every
    // guard all landed within ~1 s - same "pose still pointing at a deleted guard" signature as the old walk-away
    // crash). Step 1 of the two-step removal: stop every enrolled guard's pose, the same way parking does. Anchors
    // are deleted right after by ResetEncounter -> DespawnWorkspotTest; the guards themselves 1 s later (m_pendingDelete).
    private func StopAllPoses() -> Int32 {
        let gi: GameInstance = this.GetGameInstance();
        let ws: ref<WorkspotGameSystem> = GameInstance.GetWorkspotSystem(gi);
        let stopped: Int32 = 0;
        for id in this.m_workspotGuardIDs {
            let actor: ref<GameObject> = GameInstance.FindEntityByID(gi, id) as GameObject;
            if IsDefined(actor) && ws.IsActorInWorkspot(actor) {
                ws.StopInDevice(actor);
                stopped += 1;
            }
        }
        return stopped;
    }

    private func ParkWorkspotGuard(i: Int32, actor: ref<GameObject>, player: ref<PlayerPuppet>, now: Float) -> Bool {
        if i >= ArraySize(this.m_workspotParked) || !IsDefined(player) {
            return false;
        }
        let dist: Float = Vector4.Distance(actor.GetWorldPosition(), player.GetWorldPosition());
        if this.m_workspotParked[i] {
            if dist < 80.0 {
                this.m_workspotParked[i] = false;
                GRLog("Guarida: " + EntityID.ToDebugString(actor.GetEntityID()) + " V vuelve a " + FloatToStringPrec(dist, 0)
                    + " m - se reactivan sus poses");
                return false;
            }
            return true;
        }
        if dist <= 90.0 {
            return false;
        }
        let wasPosed: Bool = GameInstance.GetWorkspotSystem(this.GetGameInstance()).IsActorInWorkspot(actor);
        if wasPosed {
            GameInstance.GetWorkspotSystem(this.GetGameInstance()).StopInDevice(actor);
        }
        let hadAnchor: Bool = EntityID.IsDefined(this.m_workspotCurrentAnchorID[i]);
        if hadAnchor {
            GameInstance.GetDynamicEntitySystem().DeleteEntity(this.m_workspotCurrentAnchorID[i]);
            this.EraseWorkspotRecord(this.m_workspotCurrentAnchorID[i]);
            let noAnchor: EntityID;
            this.m_workspotCurrentAnchorID[i] = noAnchor;
        }
        this.m_workspotPatrolUntil[i] = 0.0;
        this.m_workspotPoseStableSince[i] = 0.0;
        if i < ArraySize(this.m_workspotInvest) && IsDefined(this.m_workspotInvest[i]) {
            this.m_workspotInvest[i].until = 0.0;
        }
        this.m_workspotParked[i] = true;
        GRLog("Guarida: " + EntityID.ToDebugString(actor.GetEntityID()) + " V a " + FloatToStringPrec(dist, 0)
            + " m - se aparca: pose liberada=" + ToString(wasPosed) + " ancla borrada=" + ToString(hadAnchor));
        return true;
    }

    private func TickDeviceInvestigation(i: Int32, puppet: ref<ScriptedPuppet>, now: Float, combat: Bool) -> Bool {
        if i >= ArraySize(this.m_workspotInvest) || !IsDefined(this.m_workspotInvest[i]) {
            return false;
        }
        let inv: ref<GRDeviceInvestigation> = this.m_workspotInvest[i];
        if inv.until <= 0.0 {
            return false;
        }
        let label: String = EntityID.ToDebugString(puppet.GetEntityID());
        let dist: Float = Vector4.Distance2D(puppet.GetWorldPosition(), inv.point);
        if combat {
            GRLog("Distraccion: " + label + " deja la investigacion de " + inv.deviceName + " por combate");
            inv.until = 0.0;
            return false;
        }
        if now >= inv.until {
            let msg: String = "Distraccion: " + label + " termina con " + inv.deviceName + " (llego=" + ToString(inv.arrived)
                + " control=" + (inv.tookOver ? "nuestro" : "nativo") + " dist=" + FloatToStringPrec(dist, 1) + "m) - vuelve a su puesto";
            GRLog(msg);
            GRPushDebugLine(this.GetGameInstance(), msg, "Stronghold");
            inv.until = 0.0;
            return false;
        }
        if !inv.arrived && dist <= 2.5 {
            inv.arrived = true;
            GRLog("Distraccion: " + label + " llega a " + inv.deviceName + " tras " + FloatToStringPrec(now - inv.startedAt, 1)
                + "s (control=" + (inv.tookOver ? "nuestro" : "nativo") + ")");
            if inv.until > now + 6.0 {
                inv.until = now + 6.0;
            }
        }
        if !inv.arrived && now >= inv.nextMove {
            let stalled: Bool = inv.native && now - inv.startedAt > 4.0 && inv.startDist - dist < 1.0;
            if !inv.native || stalled {
                if !inv.tookOver {
                    inv.tookOver = true;
                    let msg: String = "Distraccion: tomamos el control del paseo de " + label + " hacia " + inv.deviceName
                        + " (" + (stalled ? "el nativo no avanza" : !inv.nativeSeen ? "el juego no empezo la investigacion en 2s tras liberar la pose" : "el nativo termino antes de llegar")
                        + ", a " + FloatToStringPrec(dist, 1) + "m)";
                    GRLog(msg);
                    GRPushDebugLine(this.GetGameInstance(), msg, "Stronghold");
                }
                GRMoveTo(puppet as NPCPuppet, inv.point, moveMovementType.Walk, 1.5);
                inv.nextMove = now + 4.0;
            }
        }
        return true;
    }

    // Preview half (see m_distractPreviewGuard): one of our guards got the device's DISTRACTION preview
    // outline while V is aiming Distract Enemies. Remembered per guard (latest device wins); only logged
    // when the guard/device pairing is new or stale, since the preview can re-fire while V keeps aiming.
    public func OnDistractPreview(npcID: EntityID, deviceID: EntityID) {
        if !this.IsOwnSpawn(npcID) {
            return;
        }
        let gi: GameInstance = this.GetGameInstance();
        let now: Float = this.Now();
        let n: Int32 = 0;
        let found: Int32 = -1;
        while n < ArraySize(this.m_distractPreviewGuard) {
            if this.m_distractPreviewGuard[n] == npcID {
                found = n;
            }
            n += 1;
        }
        let isNew: Bool = found < 0 || this.m_distractPreviewDevice[found] != deviceID || now - this.m_distractPreviewAt[found] > 10.0;
        if found < 0 {
            ArrayPush(this.m_distractPreviewGuard, npcID);
            ArrayPush(this.m_distractPreviewDevice, deviceID);
            ArrayPush(this.m_distractPreviewAt, now);
        } else {
            this.m_distractPreviewDevice[found] = deviceID;
            this.m_distractPreviewAt[found] = now;
        }
        if isNew {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, npcID) as ScriptedPuppet;
            let device: ref<GameObject> = GameInstance.FindEntityByID(gi, deviceID) as GameObject;
            if IsDefined(npc) {
                let gIdx: Int32 = this.IndexOf(npcID);
                let msg: String = "Distraccion: vista previa - el juego marca a " + (gIdx >= 0 ? this.GuardLabel(gIdx, npc) : EntityID.ToDebugString(npcID))
                    + " para " + (IsDefined(device) ? NameToString(device.GetClassName()) : "?")
                    + " (posado=" + ToString(GameInstance.GetWorkspotSystem(gi).IsActorInWorkspot(npc))
                    + (IsDefined(device) ? ", a " + FloatToStringPrec(Vector4.Distance2D(npc.GetWorldPosition(), device.GetWorldPosition()), 1) + "m" : "") + ")";
                GRLog(msg);
                GRPushDebugLine(gi, msg, "Stronghold");
            }
        }
    }

    // Hack half: Distract Enemies actually started on this device (wrapped Device.OnQuickHackDistraction).
    // Every guard this device previewed in the last 20s gets latched into a GRDeviceInvestigation with
    // native=false: TickDeviceInvestigation then releases its pose immediately (reactionBreak), gives the
    // game 2s (nextMove) to start its own investigate task now that the guard is free, and walks it to the
    // device itself if the game still hasn't. If the game does start, OnGuardDeviceInvestigate takes over the
    // same record as a normal native investigation.
    public func OnDeviceDistractStarted(device: ref<GameObject>) {
        if !IsDefined(device) {
            return;
        }
        let gi: GameInstance = this.GetGameInstance();
        let now: Float = this.Now();
        let deviceID: EntityID = device.GetEntityID();
        let deviceName: String = NameToString(device.GetClassName());
        let devicePos: Vector4 = device.GetWorldPosition();
        let latchedAny: Bool = false;
        let n: Int32 = ArraySize(this.m_distractPreviewGuard) - 1;
        while n >= 0 {
            if this.m_distractPreviewDevice[n] == deviceID {
                let npcID: EntityID = this.m_distractPreviewGuard[n];
                let fresh: Bool = now - this.m_distractPreviewAt[n] <= 20.0;
                ArrayErase(this.m_distractPreviewGuard, n);
                ArrayErase(this.m_distractPreviewDevice, n);
                ArrayErase(this.m_distractPreviewAt, n);
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, npcID) as ScriptedPuppet;
                let k: Int32 = -1;
                let w: Int32 = 0;
                while w < ArraySize(this.m_workspotGuardIDs) {
                    if this.m_workspotGuardIDs[w] == npcID {
                        k = w;
                    }
                    w += 1;
                }
                if fresh && IsDefined(npc) && k >= 0 {
                    let gIdx: Int32 = this.IndexOf(npcID);
                    let label: String = gIdx >= 0 ? this.GuardLabel(gIdx, npc) : EntityID.ToDebugString(npcID);
                    let inv: ref<GRDeviceInvestigation> = this.m_workspotInvest[k];
                    latchedAny = true;
                    if inv.until > now && inv.native {
                        GRLog("Distraccion: hack empieza en " + deviceName + " - " + label + " ya esta investigando por su cuenta");
                    } else {
                        let posed: Bool = GameInstance.GetWorkspotSystem(gi).IsActorInWorkspot(npc);
                        inv.until = now + 20.0;
                        inv.point = devicePos;
                        inv.deviceName = deviceName;
                        inv.native = false;
                        inv.nativeSeen = false;
                        inv.startedAt = now;
                        inv.startDist = Vector4.Distance2D(npc.GetWorldPosition(), devicePos);
                        inv.nextMove = now + 2.0;
                        inv.tookOver = false;
                        inv.arrived = false;
                        inv.endLogged = false;
                        let msg: String = "Distraccion: hack empieza en " + deviceName + " - se libera a " + label
                            + " (marcado en la vista previa, posado=" + ToString(posed) + ", a " + FloatToStringPrec(inv.startDist, 1) + "m); 2s para que el juego lo tome";
                        GRLog(msg);
                        GRPushDebugLine(gi, msg, "Stronghold");
                    }
                }
            }
            n -= 1;
        }
        if !latchedAny {
            // only worth a line if this happened near our own guards at all
            let near: Int32 = 0;
            let m: Int32 = 0;
            while m < ArraySize(this.m_workspotGuardIDs) {
                let g: ref<GameObject> = GameInstance.FindEntityByID(gi, this.m_workspotGuardIDs[m]) as GameObject;
                if IsDefined(g) && Vector4.Distance2D(g.GetWorldPosition(), devicePos) <= 25.0 {
                    near += 1;
                }
                m += 1;
            }
            if near > 0 {
                GRLog("Distraccion: hack empieza en " + deviceName + " sin vista previa de ningun guardia nuestro (" + IntToString(near) + " guardia(s) a 25m)");
            }
        }
    }

    public func RecordDirectHit(id: EntityID) {
        if this.IsOwnSpawn(id) {
            this.WatchOf(id).directHitPending = true;
        }
    }

    public func RecordHitBy(nemesisId: Int32, source: String) {
        let i: Int32 = ArrayFindFirst(this.m_lastHitIds, nemesisId);
        if i >= 0 {
            this.m_lastHitBy[i] = source;
        } else {
            ArrayPush(this.m_lastHitIds, nemesisId);
            ArrayPush(this.m_lastHitBy, source);
        }
        if NotEquals(source, "v") {
            ArrayRemove(this.m_finisherIds, nemesisId);
        }
    }

    private func TakeLastHit(nemesisId: Int32) -> String {
        let i: Int32 = ArrayFindFirst(this.m_lastHitIds, nemesisId);
        if i < 0 {
            return "";
        }
        let source: String = this.m_lastHitBy[i];
        ArrayErase(this.m_lastHitIds, i);
        ArrayErase(this.m_lastHitBy, i);
        return source;
    }

    public static func VTouchWindow() -> Float {
        return 10.0;
    }

    public func RecordVTouch(nemesisId: Int32) {
        if nemesisId <= 0 {
            return;
        }
        let i: Int32 = ArrayFindFirst(this.m_vTouchIds, nemesisId);
        if i >= 0 {
            this.m_vTouchAt[i] = this.Now();
        } else {
            ArrayPush(this.m_vTouchIds, nemesisId);
            ArrayPush(this.m_vTouchAt, this.Now());
        }
    }

    // Seconds since V last touched this Nemesis, or -1 if never this encounter. Consumes the entry.
    private func TakeVTouchAge(nemesisId: Int32) -> Float {
        let i: Int32 = ArrayFindFirst(this.m_vTouchIds, nemesisId);
        if i < 0 {
            return -1.0;
        }
        let age: Float = MaxF(0.0, this.Now() - this.m_vTouchAt[i]);
        ArrayErase(this.m_vTouchIds, i);
        ArrayErase(this.m_vTouchAt, i);
        return age;
    }

    public func RecordPlayerHit(nemesisId: Int32, finisher: Bool) {
        this.RecordVTouch(nemesisId);
        this.RecordHitBy(nemesisId, "v");
        if finisher {
            if !ArrayContains(this.m_finisherIds, nemesisId) {
                ArrayPush(this.m_finisherIds, nemesisId);
            }
        } else {
            ArrayRemove(this.m_finisherIds, nemesisId);
        }
    }

    private func CheckNeutralized() {
        let i: Int32 = ArraySize(this.m_entityIDs) - 1;
        while i >= 0 {
            if this.m_nemesisIDs[i] > 0 {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
                if IsDefined(npc) && (npc.IsDead() || ScriptedPuppet.IsDefeated(npc) || ScriptedPuppet.IsUnconscious(npc)) {
                    this.MarkDead(this.m_entityIDs[i]);
                } else {
                    if IsDefined(npc) {
                        this.StripGodMode(i, npc, false);
                    }
                }
            }
            i -= 1;
        }
    }

    private func CheckTaunts() {
        let taunts: ref<GRTaunts> = GRTaunts.Get(this.GetGameInstance());
        if !IsDefined(taunts) {
            return;
        }
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            if this.m_nemesisIDs[i] > 0 {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
                if IsDefined(npc) && !GRDetection.IsNeutralized(npc) {
                    taunts.CheckHealth(npc);
                }
            }
            i += 1;
        }
    }

    private func IsMachineNemesis(nemesisId: Int32, recordID: String, what: String) -> Bool {
        if !GRDetection.IsMachineRecordID(recordID) {
            return false;
        }
        let now: Float = this.Now();
        if this.m_machineLoggedId != nemesisId || this.m_machineLoggedAt <= 0.0 || now - this.m_machineLoggedAt > 60.0 || now < this.m_machineLoggedAt {
            this.m_machineLoggedId = nemesisId;
            this.m_machineLoggedAt = now;
            GRLog(what + ": Nemesis #" + IntToString(nemesisId) + " no se genera, su record es una maquina (drone/mech/robot): " + recordID);
        }
        return true;
    }

    public func IsMachineRecordID(recordID: String) -> Bool {
        return GRDetection.IsMachineRecordID(recordID);
    }

    public func SpawnNearPlayer(nemesisId: Int32, recordID: String, appearance: String, distance: Float, name: String) -> Bool {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) || this.IsNemesisSpawned(nemesisId) {
            return false;
        }
        if this.IsMachineNemesis(nemesisId, recordID, "Generar cerca") {
            return false;
        }
        let pos: Vector4 = this.FindReachableSpot(player, 0.0, distance);
        if !this.m_spotFound {
            return false;
        }
        let ok: Bool = this.SpawnAt(nemesisId, recordID, appearance, pos, this.GetFacingPlayer(player, pos), "", name);
        if ok {
            GRLog("Generando Nemesis #" + IntToString(nemesisId) + " (" + recordID + ")");
        }
        return ok;
    }

    public func GetLastSpawnFailReason() -> String {
        return this.m_lastSpawnFailReason;
    }

    // 2026-12-01 (RedFalcon: "strongholds should always spawn in, so let's remove those blockers specifically for
    // strongholds") - a stronghold is a place, not a random event: it ignores the ambush rules for combat, vehicle,
    // swimming and nearby quest objectives. Kept: the technical limits (a player, the one-encounter slot free, entity
    // system ready) plus no-combat zones, scenes, TWR, Drug Dealer jobs, excluded districts and quest locks.
    public func GetStrongholdBlocker() -> String {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) || player.IsDead() {
            return "no player";
        }
        if this.m_ambushActive {
            return "encounter active";
        }
        if !GameInstance.GetDynamicEntitySystem().IsReady() {
            return "entity system not ready";
        }
        // Same day, RedFalcon: "readd excluded districts and quest locks, no combat-zones and scenes, and the they
        // will remember stuff", then "drug dealer jobs too". Combat, vehicle, swimming and nearby quest objectives stay ignored.
        if StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"NoCombat") {
            return "no-combat zone";
        }
        if this.IsInScene() {
            return "scene (no weapons)";
        }
        if GRSpawner.IsTWRSquadActive() {
            return "They Will Remember squad";
        }
        if GRIntegrations.IsDDJobActive(this.GetGameInstance()) {
            return "Drug Dealer job";
        }
        if this.IsAmbushRaidExcludedHere() {
            return "excluded location";
        }
        if this.IsAmbushRaidQuestLockedHere() {
            return "quest not completed";
        }
        return "";
    }

    // 2026-12-07: the game's own "SAFE ZONE" (minimap "AREA: SAFE"; also PlayerStateMachine.Zones == Safe). Not the same as the
    // NoCombat tag: many Safe zones still let V draw a weapon. Blocks ambushes (and their threat text), car chases
    // and gang war events; strongholds ignore it (V goes there on purpose).
    public static func IsInSafeZone(player: ref<PlayerPuppet>) -> Bool {
        if !IsDefined(player) {
            return false;
        }
        let bb: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
        if !IsDefined(bb) {
            return false;
        }
        // The minimap's "AREA: SAFE" label reads SecurityZoneData (vanilla minimap.swift GetSecurityZoneBasedOnAreaData),
        // not Zones: RedFalcon was ambushed under "AREA: SAFE" while Zones didn't say Safe. Same test as the minimap.
        let data: Variant = bb.GetVariant(GetAllBlackboardDefs().PlayerStateMachine.SecurityZoneData);
        if IsDefined(data) {
            let area: SecurityAreaData = FromVariant<SecurityAreaData>(data);
            if !area.shouldHideOnMinimap && Equals(area.securityAreaType, ESecurityAreaType.SAFE) {
                return true;
            }
        }
        return bb.GetInt(GetAllBlackboardDefs().PlayerStateMachine.Zones) == EnumInt(gamePSMZones.Safe);
    }

    // forHunt: the hunt spawn itself (Stronghold.TryHunt) uses this gate too and must not be blocked by its own zone.
    public func GetAmbushBlocker(opt forHunt: Bool) -> String {
        let blocker: String = this.GetSpawnBlocker();
        if StrLen(blocker) > 0 {
            return blocker;
        }
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if player.IsInCombat() {
            return "in combat";
        }
        if StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"NoCombat") {
            return "no-combat zone";
        }
        if GRSpawner.IsInSafeZone(player) {
            return "safe zone";
        }
        if this.IsInScene() {
            return "scene (no weapons)";
        }
        if this.IsPlayerSwimming() {
            return "underwater";
        }
        if this.IsQuestObjectiveNearby() {
            return "quest objective nearby";
        }
        if !forHunt {
            let huntZone: String = GRBounties.HuntZoneBlocker(this.GetGameInstance());
            if StrLen(huntZone) > 0 {
                return huntZone;
            }
        }
        if GRSpawner.IsTWRSquadActive() {
            return "They Will Remember squad";
        }
        if GRIntegrations.IsDDJobActive(this.GetGameInstance()) {
            return "Drug Dealer job";
        }
        if this.IsAmbushRaidExcludedHere() {
            return "excluded location";
        }
        if this.IsAmbushRaidQuestLockedHere() {
            return "quest not completed";
        }
        return "";
    }

    // Ambush/raid LOCATION-suitability exclusion list (separate concern from gang TERRITORY - that's
    // GetDistrictGangs()/War.reds). User-curated 2026-11-25 from district_export2.csv, a per-district
    // Allow Ambush/Raids + Safe/No Weapon Zone breakdown (see Other/district_export2.csv): only locations
    // marked NO for both are listed here - a NO ambush / YES safe-zone location doesn't need a special
    // entry since the existing NoCombat/safe-zone check already blocks it. Checked by exact match against
    // the player's own current (leaf-most) district name - an entry for a parent-level district itself
    // (e.g. "MorroRock", "Langley_Clinic", "Dogtown_Brooklyn") excludes its entire sub-area, not just that
    // exact spot, since GetCurrentDistrict() resolves to the parent whenever you're not inside one of its
    // own more specific named children.
    private static func AmbushRaidExcludedDistricts() -> array<String> {
        return [
            "Badlands_DryCreek", "Badlands_NorthSunriseOilField", "Badlands_RattlesnakeCreek",
            "Badlands_SoCalBorderCrossing", "Badlands_Spaceport", "Badlands_Yucca", "Badlands_YuccaGarage",
            "Badlands_YuccaRadioTower", "CorpoPlaza_ArasakaTowerAtrium", "CorpoPlaza_ArasakaTowerCEOFloor",
            "CorpoPlaza_ArasakaTowerJenkins", "CorpoPlaza_ArasakaTowerJungle", "CorpoPlaza_ArasakaTowerLobby",
            "CorpoPlaza_ArasakaTowerNest", "CorpoPlaza_ArasakaTowerSaburoOffice",
            "CorpoPlaza_ArasakaTowerUnlistedFloors", "CorpoPlaza_ArasakaTowerUpperAtrium",
            "CorpoPlaza_q201Cyberspace", "Downtown_Jinguji", "Downtown_TheHammer", "Dogtown_Akebono",
            "Dogtown_Worldmap_Sub", "Dogtown_Brooklyn", "Glen_MusicStore", "Langley_Clinic", "MorroRock_NCX",
            "MorroRock", "Coastview_q110Cyberspace", "Coastview_VDBChapel", "Coastview_VDBMaglev",
            "Arroyo_Arasaka_Warehouse", "Arroyo_CytechFactory", "Arroyo_Kendachi", "SouthBadlands_EdgewoodFarm",
            "SouthBadlands_q201SpaceStation", "SouthBadlands_TrailerPark", "ArasakaWaterfront_AbandonedWarehouse",
            "ArasakaWaterfront_KonpekiPlaza", "LittleChina_Q101Cyberspace", "Northside_All_Foods",
            "Northside_WNS", "JapanTown_Clouds", "JapanTown_Fingers", "JapanTown_FourthWallBdStudio",
            "JapanTown_HiromisApartment", "JapanTown_VR_Tutorial", "NorthOaks_Arasaka_Estate"
        ];
    }

    // Districts where district_export2.csv marks ambush/raid as "YES - 50%" - open, legitimate spawn
    // locations that should just fire half as often as everywhere else, rather than being excluded
    // outright. Same exact-match-against-current-leaf-district semantics as the exclusion list above.
    private static func AmbushRaidHalfChanceDistricts() -> array<String> {
        return ["CorpoPlaza", "Downtown", "CityCenter", "NorthBadlands"];
    }

    public func IsAmbushRaidHalfChanceHere() -> Bool {
        let key: String = this.GetLeafDistrictKey();
        if StrLen(key) == 0 {
            return false;
        }
        for half in GRSpawner.AmbushRaidHalfChanceDistricts() {
            if Equals(half, key) {
                return true;
            }
        }
        return false;
    }

    // Districts where district_export2.csv marks ambush/raid as "YES - After <quest/gig>" - only open once
    // that quest/gig is completed. Quest resource paths resolved via wiki.redmodding.org's quest ID
    // reference (2026-11-26); className is always "gameJournalQuest" per CDPR's own JournalManager usage
    // (see vanilla_scripts_dump/cyberpunk/UI/fullscreen/notification/journalNotification.swift and
    // .../UI/quests/questListGameController.swift for confirmed className string + API shape).
    private func GetQuestGateRequirement(key: String) -> String {
        if Equals(key, "Dogtown_Cynosure") {
            return "ep1/quests/main_quest/q305_bunker"; // "Somewhat Damaged"
        }
        if Equals(key, "Glen_WichedTires") {
            return "quests/street_stories/heywood/glen/sts_hey_gle_06"; // "Life's Work"
        }
        if Equals(key, "Vista_del_Rey_Delamain") {
            return "quests/side_quest/sq025b_delamain_insurgence"; // "Don't Lose Your Mind"
        }
        if Equals(key, "Vista_del_Rey_LaCatrina") {
            return "quests/street_stories/heywood/vista_del_rey/sts_hey_rey_06"; // "Jeopardy"
        }
        if Equals(key, "Coastview_GrandImperialMall") {
            return "quests/main_quest/act_01/q110_voodoo"; // "I Walk the Line"
        }
        if Equals(key, "Northside_CleanCut") {
            return "quests/street_stories/watson/kabuki/sts_wat_kab_02"; // "Hippocratic Oath"
        }
        if Equals(key, "CharterHill_PowerPlant") {
            return "quests/main_quest/act_01/q105_03_braindance_studio"; // "Disasterpiece"
        }
        return "";
    }

    // Fails CLOSED (treated as still locked) if the journal entry can't be resolved, rather than silently
    // allowing ambushes before the gating quest/gig has actually run - a wrong/renamed path just means this
    // spot stays quiet instead of spawning early, which is the safer failure mode for a location nobody's
    // story has reached yet.
    private func IsQuestGateClear(questPath: String, key: String) -> Bool {
        let journal: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
        if !IsDefined(journal) {
            return false;
        }
        let entry: wref<JournalEntry> = journal.GetEntryByString(questPath, "gameJournalQuest");
        if !IsDefined(entry) {
            GRLog("Puerta de mision: no se pudo resolver \"" + questPath + "\" para " + key + " - se trata como bloqueado");
            return false;
        }
        return Equals(journal.GetEntryState(entry), gameJournalEntryState.Succeeded);
    }

    public func IsAmbushRaidQuestLockedHere() -> Bool {
        let key: String = this.GetLeafDistrictKey();
        if StrLen(key) == 0 {
            return false;
        }
        let questPath: String = this.GetQuestGateRequirement(key);
        if StrLen(questPath) == 0 {
            return false;
        }
        return !this.IsQuestGateClear(questPath, key);
    }

    // Debug tool: reports every quest-gated district's resolved completion state independent of the
    // player's current location, so the CSV-to-quest-path mapping can be sanity-checked against a known
    // save without needing to physically travel to each spot.
    public func DebugQuestGateReport() -> String {
        let lines: array<String> = [
            "Dogtown_Cynosure (Somewhat Damaged)",
            "Glen_WichedTires (Life's Work)",
            "Vista_del_Rey_Delamain (Don't Lose Your Mind)",
            "Vista_del_Rey_LaCatrina (Jeopardy)",
            "Coastview_GrandImperialMall (I Walk the Line)",
            "Northside_CleanCut (Hippocratic Oath)",
            "CharterHill_PowerPlant (Disasterpiece)"
        ];
        let keys: array<String> = [
            "Dogtown_Cynosure", "Glen_WichedTires", "Vista_del_Rey_Delamain", "Vista_del_Rey_LaCatrina",
            "Coastview_GrandImperialMall", "Northside_CleanCut", "CharterHill_PowerPlant"
        ];
        let report: String = "";
        let i: Int32 = 0;
        while i < ArraySize(keys) {
            let questPath: String = this.GetQuestGateRequirement(keys[i]);
            let clear: Bool = this.IsQuestGateClear(questPath, keys[i]);
            report = report + lines[i] + ": " + (clear ? "YES" : "NO") + "\n";
            i += 1;
        }
        return report;
    }

    // Exposed for debug tooling: shows the exact key IsAmbushRaidExcludedHere() checks against the list,
    // so a "not excluded when it should be" report can be diagnosed without guessing.
    public func GetLeafDistrictKey() -> String {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) {
            return "";
        }
        let district: wref<District_Record> = player.GetPreventionSystem().GetCurrentDistrict().GetDistrictRecord();
        if !IsDefined(district) {
            return "";
        }
        return district.EnumName();
    }

    private func IsAmbushRaidExcludedHere() -> Bool {
        let key: String = this.GetLeafDistrictKey();
        if StrLen(key) == 0 {
            return false;
        }
        // ArrayContains() on array<String> doesn't reliably do value equality in redscript (see
        // GRWar.IsCuratedWraithsDistrict for the same workaround) - compare with Equals() by hand instead.
        for excluded in GRSpawner.AmbushRaidExcludedDistricts() {
            if Equals(excluded, key) {
                return true;
            }
        }
        return false;
    }

    public func IsPlayerSwimming() -> Bool {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) {
            return false;
        }
        let swimming: Int32 = player.GetPlayerStateMachineBlackboard().GetInt(GetAllBlackboardDefs().PlayerStateMachine.Swimming);
        return swimming != EnumInt(gamePSMSwimming.Default);
    }

    public func IsQuestObjectiveNearby() -> Bool {
        let distance: Float = this.GetTrackedObjectiveDistance();
        return distance >= 0.0 && distance < 150.0;
    }

    public func GetExternalSquad() -> String {
        return GRIntegrations.GetExternalSquad(this.GetGameInstance());
    }

    public func GetHeatFactor() -> Float {
        return GRIntegrations.GetHeatFactor(this.GetGameInstance(), this.GetDistrictGangs());
    }

    public func DebugDD(action: Int32) -> String {
        switch action {
            case 0: return GRIntegrations.DebugCaptureRandomTurf();
            case 1: return GRIntegrations.DebugContestCurrentTurf();
            case 2: return GRIntegrations.DebugAddTerror();
            case 3: return GRIntegrations.DebugSurrenderAllTurfs();
            default: return "";
        }
    }

    public func DebugTWR(action: Int32) -> String {
        let watch: ref<GRTWRWatch> = GRTWRWatch.Get(this.GetGameInstance());
        return IsDefined(watch) ? watch.Debug(action) : "TWR watch not ready";
    }

    public func GetDDDebugInfo() -> String {
        let settings: ref<GRSettings> = GRSettings.Get(this.GetGameInstance());
        return GRIntegrations.GetDDDebugInfo(IsDefined(settings) ? settings.fleeHealthPercent : 35);
    }

    public static func IsTWRSquadActive() -> Bool {
        let des: ref<DynamicEntitySystem> = GameInstance.GetDynamicEntitySystem();
        if !IsDefined(des) {
            return false;
        }
        let squad: array<ref<Entity>> = des.GetTagged(n"TheyWillRemember.Squad");
        for member in squad {
            let npc: ref<ScriptedPuppet> = member as ScriptedPuppet;
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) {
                return true;
            }
        }
        return false;
    }

    public func IsInScene() -> Bool {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) {
            return false;
        }
        let tier: Int32 = player.GetPlayerStateMachineBlackboard().GetInt(GetAllBlackboardDefs().PlayerStateMachine.HighLevel);
        return tier >= 2 && tier <= 5;
    }

    public func GetTrackedObjectiveDistance() -> Float {
        let now: Float = this.Now();
        if this.m_objectiveCheckedAt > 0.0 && now >= this.m_objectiveCheckedAt && now - this.m_objectiveCheckedAt < 2.0 {
            return this.m_objectiveDistance;
        }
        this.m_objectiveCheckedAt = now;
        this.m_objectiveDistance = -1.0;
        this.m_objectivePins = 0;
        this.m_objectiveSource = "none";
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        let journal: ref<JournalManager> = GameInstance.GetJournalManager(gi);
        let mappins: ref<MappinSystem> = GameInstance.GetMappinSystem(gi);
        if !IsDefined(player) || !IsDefined(journal) || !IsDefined(mappins) {
            return -1.0;
        }
        let objective: ref<JournalQuestObjectiveBase> = journal.GetTrackedEntry() as JournalQuestObjectiveBase;
        if !IsDefined(objective) {
            this.m_objectiveSource = "not an objective";
            return -1.0;
        }
        // El encargo propio del Bounty Board (GigZone.reds, StreetStory gr_bounty_1) no cuenta como "objetivo de mision": su pin esta en el centro
        // de la zona de caza y bloqueaba al Nemesis (y las emboscadas) mientras V estuviera a menos de 150 m.
        if GRGigZone.IsGigObjective(gi, objective) {
            this.m_objectiveSource = "own gig (ignored)";
            return -1.0;
        }
        let positions: array<Vector3>;
        mappins.GetQuestMappinPositionsByObjective(Cast<Uint32>(journal.GetEntryHash(objective)), positions);
        this.m_objectivePins = ArraySize(positions);
        if this.m_objectivePins == 0 {
            return -1.0;
        }
        this.m_objectiveSource = "objective";
        let playerPos: Vector4 = player.GetWorldPosition();
        let nearest: Float = -1.0;
        for pos in positions {
            let dx: Float = pos.X - playerPos.X;
            let dy: Float = pos.Y - playerPos.Y;
            let d: Float = SqrtF(dx * dx + dy * dy);
            if nearest < 0.0 || d < nearest {
                nearest = d;
            }
        }
        this.m_objectiveDistance = nearest;
        return nearest;
    }

    public func GetTrackedObjectiveInfo() -> String {
        let quest: wref<JournalQuest> = this.GetTrackedQuest();
        let questType: String = IsDefined(quest) ? EnumValueToString("gameJournalQuestType", Cast<Int64>(EnumInt(quest.GetType()))) : "-";
        let distance: Float = this.GetTrackedObjectiveDistance();
        let where: String = distance < 0.0 ? "no pin" : IntToString(Cast<Int32>(distance)) + " m";
        return "objective: " + questType + ", " + where + " (" + IntToString(this.m_objectivePins) + " pins, " + this.m_objectiveSource + ")";
    }

    public func IsStoryQuestNearby() -> Bool {
        if !this.IsStoryQuestTracked() {
            return false;
        }
        let distance: Float = this.GetTrackedObjectiveDistance();
        return distance >= 0.0 && distance < 150.0;
    }

    public func IsStoryQuestTracked() -> Bool {
        let quest: wref<JournalQuest> = this.GetTrackedQuest();
        if !IsDefined(quest) {
            return false;
        }
        if GRGigZone.IsGigQuest(this.GetGameInstance(), quest) {
            return false;
        }
        let questType: gameJournalQuestType = quest.GetType();
        return Equals(questType, gameJournalQuestType.MainQuest) || Equals(questType, gameJournalQuestType.SideQuest)
            || Equals(questType, gameJournalQuestType.MinorQuest) || Equals(questType, gameJournalQuestType.StreetStory);
    }

    public func IsOwnSpawn(id: EntityID) -> Bool {
        return this.IndexOf(id) >= 0 || this.LeftoverIndex(id) >= 0;
    }

    private func GetSpawnBlocker() -> String {
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        if !IsDefined(player) || player.IsDead() {
            return "no player";
        }
        if this.m_ambushActive {
            return this.m_strongholdMode ? "stronghold active" : "ambush active";
        }
        if !GameInstance.GetDynamicEntitySystem().IsReady() {
            return "entity system not ready";
        }
        if VehicleComponent.IsMountedToVehicle(gi, player) {
            return "in vehicle";
        }
        return "";
    }

    public func GetReinforcementBlocker() -> String {
        let blocker: String = this.GetSpawnBlocker();
        if StrLen(blocker) > 0 {
            return blocker;
        }
        if !GetPlayer(this.GetGameInstance()).IsInCombat() {
            return "not in combat";
        }
        return "";
    }

    public func GetActiveGigId() -> String {
        let quest: wref<JournalQuest> = this.GetTrackedQuest();
        if !IsDefined(quest) || NotEquals(quest.GetType(), gameJournalQuestType.Contract) {
            return "";
        }
        return quest.GetId();
    }

    public func GetActiveGigTitle() -> String {
        let quest: wref<JournalQuest> = this.GetTrackedQuest();
        if !IsDefined(quest) {
            return "";
        }
        return quest.GetTitle(GameInstance.GetJournalManager(this.GetGameInstance()));
    }

    private func GetTrackedQuest() -> wref<JournalQuest> {
        let journal: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
        let entry: wref<JournalEntry> = journal.GetTrackedEntry();
        let depth: Int32 = 0;
        while IsDefined(entry) && depth < 6 {
            let quest: wref<JournalQuest> = entry as JournalQuest;
            if IsDefined(quest) {
                return quest;
            }
            entry = journal.GetParentEntry(entry);
            depth += 1;
        }
        return null;
    }

    // Only these 9 gangs are actually tracked/playable by Gang Retaliation (see e.g. Menu.reds'
    // ArsenalGangs()) - the vanilla District.Gangs() affiliation list includes others we don't support
    // at all (e.g. "Aldecados" in Nomad/Badlands territory), which would otherwise leak into
    // ambush/raid/stronghold/guard-preview code that blindly trusts whatever GetDistrictGangs() returns.
    private static func SupportedGangs() -> array<String> {
        return ["Maelstrom", "TygerClaws", "Valentinos", "SixthStreet", "Animals", "VoodooBoys", "Wraiths", "Scavengers", "Barghest"];
    }

    private static func IsSupportedGang(gang: String) -> Bool {
        let supported: array<String> = GRSpawner.SupportedGangs();
        for s in supported {
            if Equals(s, gang) {
                return true;
            }
        }
        return false;
    }

    public func GetDistrictGangs() -> String {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) {
            return "";
        }
        let district: wref<District_Record> = player.GetPreventionSystem().GetCurrentDistrict().GetDistrictRecord();
        let startDistrict: wref<District_Record> = district;
        let result: String = "";

        while IsDefined(district) && StrLen(result) == 0 {
            if district.GetGangsCount() > 0 {
                let gangs: array<wref<Affiliation_Record>>;
                district.Gangs(gangs);
                for gang in gangs {
                    let name: String = NameToString(gang.EnumName());
                    if GRSpawner.IsSupportedGang(name) {
                        result += (StrLen(result) > 0 ? "," : "") + name;
                    }
                }
            }
            district = district.ParentDistrict();
        }
        // The vanilla game never tags any Badlands district with a gang affiliation the way it does the
        // city gangs - Wraiths territory isn't modeled through District.Gangs() at all. Curated to an
        // exact, user-approved list of real neighborhoods (not a blanket "Badlands" match - e.g. plain
        // Badlands/NorthBadlands/SouthBadlands themselves, and unlisted sub-areas like Yucca or Dry
        // Creek, intentionally get nothing) so raids/ambushes scoped to "a gang with a foothold here"
        // only ever target Wraiths in exactly these neighborhoods.
        if StrLen(result) == 0 && IsDefined(startDistrict) && GRWar.IsCuratedWraithsDistrict(startDistrict.EnumName()) {
            result = "Wraiths";
        }
        return result;
    }

    public func GetDistrictName() -> String {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) {
            return "";
        }
        let district: wref<District_Record> = player.GetPreventionSystem().GetCurrentDistrict().GetDistrictRecord();
        return IsDefined(district) ? district.EnumName() : "";
    }

    // Full root-to-leaf parent chain of the player's current district (breadcrumb order: highest-level
    // parent first, current district last), for debugging the actual District.ParentDistrict()
    // hierarchy live (e.g. checking whether a named sub-area really nests under the top-level district
    // its name implies).
    public func GetDistrictChain() -> String {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) {
            return "";
        }
        let district: wref<District_Record> = player.GetPreventionSystem().GetCurrentDistrict().GetDistrictRecord();
        let names: array<String>;
        let depth: Int32 = 0;
        while IsDefined(district) && depth < 8 {
            ArrayPush(names, district.EnumName());
            district = district.ParentDistrict();
            depth += 1;
        }
        let result: String = "";
        let i: Int32 = ArraySize(names) - 1;
        while i >= 0 {
            result += (StrLen(result) > 0 ? " > " : "") + names[i];
            i -= 1;
        }
        return result;
    }

    public func StartAmbush(nemesisId: Int32, recordID: String, appearance: String, escortRecords: String, line: String, speaker: String) -> Bool {
        let blocker: String = this.GetAmbushBlocker();
        if StrLen(blocker) > 0 || this.IsNemesisSpawned(nemesisId) {
            GRLog("A pie: no se intenta para Nemesis #" + IntToString(nemesisId) + " (bloqueo=" + blocker + ", ya generado=" + ToString(this.IsNemesisSpawned(nemesisId)) + ")");
            this.m_lastSpawnFailReason = StrLen(blocker) > 0 ? ("blocked: " + blocker) : "already spawned";
            return false;
        }
        this.m_raidMode = false;
        if !this.SpawnGroup(nemesisId, recordID, appearance, escortRecords, line, speaker, 40.0) {
            return false;
        }
        this.m_ambushSawCombat = false;
        ArrayClear(this.m_sawVIds);
        GRLog("Emboscada: Nemesis #" + IntToString(nemesisId));
        return true;
    }

    public func StartVehicleAmbush(nemesisId: Int32, recordID: String, appearance: String, escortRecords: String, line: String, speaker: String, vehicleRecord: String) -> Bool {
        // "record|appearance" (Vehicles.pickFor: a raid car with its gang paint) or just the record.
        let carParts: array<String> = StrSplit(vehicleRecord, "|");
        let carRecord: String = carParts[0];
        let carLook: String = ArraySize(carParts) > 1 ? carParts[1] : "";
        let blocker: String = this.GetAmbushBlocker();
        if StrLen(blocker) > 0 || this.IsNemesisSpawned(nemesisId) {
            GRLog("Vehiculo: no se intenta para Nemesis #" + IntToString(nemesisId) + " (bloqueo=" + blocker + ", ya generado=" + ToString(this.IsNemesisSpawned(nemesisId)) + ")");
            this.m_lastSpawnFailReason = StrLen(blocker) > 0 ? ("blocked: " + blocker) : "already spawned";
            return false;
        }
        if this.IsMachineNemesis(nemesisId, recordID, "Vehiculo") {
            this.m_lastSpawnFailReason = "machine nemesis";
            return false;
        }
        if !IsDefined(TweakDBInterface.GetVehicleRecord(TDBID.Create(carRecord))) {
            GRLog("Vehiculo: record inexistente " + carRecord + " para Nemesis #" + IntToString(nemesisId));
            this.m_lastSpawnFailReason = "invalid vehicle record";
            return false;
        }
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        let pos: Vector4;
        let orientation: Quaternion;
        // 2026-12-11 dev lane car test (GR dev window): spawn on a real car lane from lanes.yaml instead.
        let laneTest: Bool = this.m_devLaneSpawn;
        let offRoad: Bool = false;
        if laneTest {
            this.m_devLaneSpawn = false;
            this.m_devDriveGang = this.m_devDrivePendingGang;
            this.m_devDrivePendingGang = "";
            let laneTarget: Vector4 = player.GetWorldPosition();
            if StrLen(this.m_devDriveGang) > 0 {
                let sh: ref<GRStronghold> = GRStronghold.Get(this.GetGameInstance());
                this.m_devDriveDest = IsDefined(sh) ? sh.GetGangSitePosition(this.m_devDriveGang) : Vector4.EmptyVector();
                if Vector4.IsZero(this.m_devDriveDest) {
                    GRDebugLog(this.GetGameInstance(), "Prueba carril: " + this.m_devDriveGang + " no tiene guarida", "Spawner");
                    this.m_devDriveGang = "";
                    this.m_lastSpawnFailReason = "lane test: gang has no stronghold";
                    return false;
                }
                laneTarget = this.m_devDriveDest;
                // 2026-12-11 (RedFalcon: the car drove to Pacifica, then "drove off the road into a tree" heading for
                // the off-road stronghold point): drive to the car-lane point nearest the stronghold instead, then
                // the crew get out and walk the rest (TickDevDriveWalk).
                this.m_devDriveHome = this.m_devDriveDest;
                this.m_devDriveWalking = false;
                this.m_devDriveWalkSent = false;
                let snapped: Vector4;
                let snapDist: Float = this.NearestLanePoint(this.m_devDriveHome, snapped);
                if snapDist >= 0.0 && snapDist <= 400.0 {
                    this.m_devDriveDest = snapped;
                    GRDebugLog(this.GetGameInstance(), "Prueba conducir: destino = carril mas cercano, a " + IntToString(Cast<Int32>(snapDist)) + " m de la guarida", "Spawner");
                } else {
                    GRDebugLog(this.GetGameInstance(), "Prueba conducir: sin carril a menos de 400 m de la guarida, va directo", "Spawner");
                }
            }
            // 2026-12-11: a 50-90 m ring with every spot in V's sight (12 of 12) failed; try 90-160 m next.
            // 2026-12-11 (RedFalcon: "for the test can we just make it spawn in front of me ... like 10m"): the stronghold
            // drive test spawns in view, in front of V ~10 m (5-30 m ring first; FindLaneSpot's devFront mode).
            let devFront: Bool = StrLen(this.m_devDriveGang) > 0;
            if !(devFront && this.FindLaneSpot(player, laneTarget, 5.0, 30.0, pos, orientation)) && !this.FindLaneSpot(player, laneTarget, 50.0, 90.0, pos, orientation) && !this.FindLaneSpot(player, laneTarget, 90.0, 160.0, pos, orientation) {
                // 2026-12-11 (RedFalcon: "for badlands its likely there may not be roads. we can then fall back to the
                // spawning logic for cars where it looks for a free spot in those areas"): the open-field spot search.
                if this.IsInBadlands() && this.FindOpenFieldVehicleSpot(player, pos, orientation) {
                    offRoad = true;
                    GRDebugLog(this.GetGameInstance(), "Prueba carril: sin carril util en Badlands, campo abierto a "
                        + IntToString(Cast<Int32>(Vector4.Distance(pos, player.GetWorldPosition()))) + " m", "Spawner");
                } else {
                    this.m_devDriveGang = "";
                    this.m_lastSpawnFailReason = "lane test: no usable lane spot";
                    return false;
                }
            }
        }
        // 2026-12-11 (RedFalcon: "but if it knows a road is nearby it should spawn on a road"): normal car ambushes try a
        // real car lane first (lanes.yaml; same checks as the dev test: out of V's view, room for the car, walkable path
        // to V), 50-90 m then 90-160 m; the old placement (traffic car / direct / Badlands open field) is the fallback.
        let laneSpot: Bool = false;
        if !laneTest && this.LoadCarLanes() {
            let atV: Vector4 = player.GetWorldPosition();
            laneSpot = this.FindLaneSpot(player, atV, 50.0, 90.0, pos, orientation) || this.FindLaneSpot(player, atV, 90.0, 160.0, pos, orientation);
        }
        if laneTest || laneSpot {
        } else if this.FindTrafficSpot(player, pos, orientation) {
            GRLog("Vehiculo: junto a un auto del trafico a " + FloatToString(Vector4.Distance(pos, player.GetWorldPosition())) + " m (zona "
                + this.AmbushZoneName(this.m_ambushSpotZone) + ")");
        } else if this.FindAmbushSpotDirect(player, pos, orientation) {
            GRLog("Vehiculo: sin trafico util, colocado directo a " + FloatToString(Vector4.Distance(pos, player.GetWorldPosition())) + " m (zona "
                + this.AmbushZoneName(this.m_ambushSpotZone) + ", " + IntToString(this.m_ambushDirectTried) + " puntos probados)");
        } else {
            if this.IsInBadlands() && this.FindOpenFieldVehicleSpot(player, pos, orientation) {
                offRoad = true;
                GRLog("Vehiculo: sin auto del trafico util, campo abierto en Badlands a "
                    + FloatToString(Vector4.Distance(pos, player.GetWorldPosition())) + " m");
            } else {
                // No real road nearby to piggyback on - FindSpot's fallback has no notion of "road" at all
                // (just reachable/open-sky/clear), which is how a vehicle ambush once spawned atop a
                // building. Bail out instead so launchAmbush's own on-foot fallback (init.lua) takes
                // over - except in Badlands (handled above), which is open enough that this risk doesn't
                // really apply.
                GRLog("Vehiculo: sin auto del trafico util, no se genera (cargados=" + IntToString(this.m_trafficFails[0])
                    + ", fuera de rango=" + IntToString(this.m_trafficFails[1]) + ", sin camino=" + IntToString(this.m_trafficFails[2])
                    + ", sin hueco=" + IntToString(this.m_trafficFails[3]) + ", a la vista=" + IntToString(this.m_trafficFails[4]) + ")");
                this.m_lastSpawnFailReason = "no traffic/road nearby to spawn a vehicle on";
                return false;
            }
        }
        let des: ref<DynamicEntitySystem> = GameInstance.GetDynamicEntitySystem();
        let spec: ref<DynamicEntitySpec> = new DynamicEntitySpec();
        spec.recordID = TDBID.Create(carRecord);
        if StrLen(carLook) > 0 {
            spec.appearanceName = StringToName(carLook);
        }
        spec.position = pos;
        spec.orientation = orientation;
        spec.persistState = false;
        spec.persistSpawn = false;
        spec.alwaysSpawned = false;
        spec.spawnInView = true;
        spec.active = true;
        ArrayPush(spec.tags, n"GangRetaliation");
        this.m_vehicleID = des.CreateEntity(spec);
        if !EntityID.IsDefined(this.m_vehicleID) {
            GRDebugLog(this.GetGameInstance(), "Vehiculo: CreateEntity fallo para " + vehicleRecord, "Spawner");
            this.m_lastSpawnFailReason = "vehicle CreateEntity failed";
            return false;
        }
        if laneTest {
            this.m_devCarWatchUntil = this.Now() + 12.0;
            this.m_devCarSpawn = pos;
            this.m_devCarLastLog = 0.0;
        }

        this.m_raidMode = false;
        this.m_vehicleChaseMode = false;
        this.m_vehicleOffRoad = offRoad;
        this.m_approachNearest = 9999.0;
        this.m_approachLastPos = pos;
        this.m_approachStillSince = 0.0;
        this.m_vehicleState = 1;
        this.m_vehicleStateTime = this.Now();
        this.SpawnAt(nemesisId, recordID, appearance, pos, spec.orientation, line, speaker);
        let escorts: array<String>;
        if StrLen(escortRecords) > 0 {
            escorts = StrSplit(escortRecords, ",");
        }
        let i: Int32 = 0;
        // 2026-12-29 (RedFalcon: "yeah that was a 2 seater"; a third Barghest had no seat and stood where she spawned):
        // never more escorts than the car has seats for. Vehicles.pickFor already looks for a car that fits them all.
        let carSeats: Int32 = this.CarSeats(carRecord);
        this.m_vehicleSeats = carSeats;
        this.m_vehicleRecordName = carRecord;
        this.m_vehicleSolo = ArraySize(escorts) == 0 || carSeats < 2;
        if ArraySize(escorts) > carSeats - 1 {
            GRDebugLog(this.GetGameInstance(), "Emboscada en vehiculo: " + IntToString(ArraySize(escorts)) + " escoltas, el auto solo tiene "
                + IntToString(carSeats) + " asientos", "Spawner");
        }
        while i < ArraySize(escorts) && i < 3 && i < carSeats - 1 {
            this.SpawnAt(0, escorts[i], "", this.EscortSpot(pos, i), spec.orientation, "", "");
            i += 1;
        }
        this.m_ambushActive = true;
        this.m_ambushStart = this.Now();
        this.m_ambushCalmSince = 0.0;
        this.m_ambushSawCombat = false;
        ArrayClear(this.m_sawVIds);
        this.m_stuckChecked = true;
        GRDebugLog(this.GetGameInstance(), "Emboscada en vehiculo: Nemesis #" + IntToString(nemesisId) + " (" + vehicleRecord + ")", "Spawner");
        return true;
    }

    // 2026-12-28 (RedFalcon: "just had a chase and the vehicle spawned in mid air and stayed there"): ground under a chase
    // car within `range` m of refZ (the road's own height, so bridges and overpasses count, unlike CarGroundIsReal), all
    // four corners on it within 0.6 m, and room for the car. `spot` is 0.3 m above that ground.
    private func ChaseCarSpot(xy: Vector4, refZ: Float, range: Float, fwd: Vector4, out spot: Vector4) -> Bool {
        let groundZ: Float;
        if !this.GroundNear(xy, refZ, range, groundZ) {
            return false;
        }
        let side: Vector4 = Vector4.RotateAxis(fwd, new Vector4(0.0, 0.0, 1.0, 0.0), Pi() / 2.0);
        if !this.CarSpotIsFlat(xy, groundZ, fwd, side, 0.6) {
            return false;
        }
        let spatial: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
        let box: Vector4 = new Vector4(1.2, 2.8, 0.9, 0.0);
        let query: Vector4 = new Vector4(xy.X, xy.Y, groundZ + box.Z + 0.5, 1.0);
        let rotation: EulerAngles = Quaternion.ToEulerAngles(Quaternion.BuildFromDirectionVector(fwd));
        let hitStatic: TraceResult;
        let hitVehicle: TraceResult;
        let hitTerrain: TraceResult;
        if spatial.Overlap(box, query, rotation, n"Static", hitStatic) || spatial.Overlap(box, query, rotation, n"Vehicle", hitVehicle)
            || spatial.Overlap(box, query, rotation, n"Terrain", hitTerrain) {
            return false;
        }
        spot = new Vector4(xy.X, xy.Y, groundZ + 0.3, 1.0);
        return true;
    }

    // Whether a lane of m_carLanes (first value p0, count points) passes within 12 m of V at V's height (3 m).
    private func LanePassesV(p0: Int32, count: Int32, vPos: Vector4) -> Bool {
        let k: Int32 = 0;
        while k < count - 1 {
            let o: Int32 = p0 + k * 3;
            let a: Vector4 = new Vector4(this.m_carLanes[o], this.m_carLanes[o + 1], this.m_carLanes[o + 2], 1.0);
            let b: Vector4 = new Vector4(this.m_carLanes[o + 3], this.m_carLanes[o + 4], this.m_carLanes[o + 5], 1.0);
            let dx: Float = b.X - a.X;
            let dy: Float = b.Y - a.Y;
            let len2: Float = dx * dx + dy * dy;
            let t: Float = len2 > 0.01 ? ClampF(((vPos.X - a.X) * dx + (vPos.Y - a.Y) * dy) / len2, 0.0, 1.0) : 0.0;
            let near: Vector4 = a + (b - a) * t;
            if Vector4.Distance2D(near, vPos) <= 12.0 && AbsF(near.Z - vPos.Z) <= 3.0 {
                return true;
            }
            k += 1;
        }
        return false;
    }

    // A chase car's spot from the lane map: a road point minD-maxD m from V, never ahead (over 75 deg off V's heading),
    // within 6 m of V's height and out of V's sight. Behind V the lane must run V's way, beside V it must run toward V
    // (AmbushFacing, within 45 deg), so the car never starts against the traffic. Behind first, then the nearest.
    // 2026-12-28 (#637 spawned beside V 123 m off, facing where V had been, and never got turned around; only 1 point within
    // 90 m qualified): diagonally behind (100+ deg off V's heading) a lane running V's way counts too, before the ones
    // pointing at V. Same evening (#568: V at the top of a ramp, the lane behind dropped 7 m in 46 m): the 6 m limit
    // doesn't apply to the lane V drives on.
    private func FindChaseLaneSpot(playerVehicle: ref<VehicleObject>, minD: Float, maxD: Float, out spawnPos: Vector4, out spawnOri: Quaternion) -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        if !IsDefined(player) || !this.LoadCarLanes() {
            return false;
        }
        let vPos: Vector4 = playerVehicle.GetWorldPosition();
        let vForward: Vector4 = this.FlatForward(playerVehicle);
        let candPos: array<Vector4>;
        let candDir: array<Vector4>;
        let candScore: array<Float>;
        let near: array<Int32> = this.LanesNear(vPos, maxD);
        for i in near {
            let count: Int32 = Cast<Int32>(this.m_carLanes[i + 1]);
            let p0: Int32 = i + 2;
            if count >= 2 {
                let ownLane: Int32 = -1; // is this the lane V drives on: -1 = not checked yet
                let k: Int32 = 0;
                while k < count - 1 {
                    let o: Int32 = p0 + k * 3;
                    let a: Vector4 = new Vector4(this.m_carLanes[o], this.m_carLanes[o + 1], this.m_carLanes[o + 2], 1.0);
                    let b: Vector4 = new Vector4(this.m_carLanes[o + 3], this.m_carLanes[o + 4], this.m_carLanes[o + 5], 1.0);
                    let len: Float = Vector4.Distance2D(a, b);
                    if len > 0.5 && (Vector4.Distance2D(a, vPos) < maxD + 110.0 || Vector4.Distance2D(b, vPos) < maxD + 110.0) {
                        let seg: Vector4 = b - a;
                        let dir: Vector4 = seg;
                        dir.Z = 0.0;
                        dir.W = 0.0;
                        dir = Vector4.Normalize(dir);
                        let steps: Int32 = Max(1, CeilF(len / 8.0));
                        let s: Int32 = 0;
                        while s < steps {
                            let p: Vector4 = a + seg * (Cast<Float>(s) / Cast<Float>(steps));
                            let d: Float = Vector4.Distance2D(p, vPos);
                            if d >= minD && d <= maxD {
                                let toSpot: Vector4 = p - vPos;
                                toSpot.Z = 0.0;
                                toSpot.W = 0.0;
                                let fromAhead: Float = Vector4.GetAngleBetween(vForward, toSpot);
                                let behind: Bool = fromAhead >= 140.0;
                                // 0 = behind, 500 = diagonally behind on a lane running V's way, 1000 = beside, toward V
                                let tier: Float = -1.0;
                                if fromAhead >= 100.0 && Vector4.GetAngleBetween(dir, vForward) <= 45.0 {
                                    tier = behind ? 0.0 : 500.0;
                                } else if !behind && fromAhead > 75.0 && Vector4.GetAngleBetween(dir, this.AmbushFacing(vForward, toSpot, 2)) <= 45.0 {
                                    tier = 1000.0;
                                }
                                // another level, unless it's V's own lane going up or down a ramp
                                if tier >= 0.0 && AbsF(p.Z - vPos.Z) > 6.0 {
                                    if tier < 1000.0 && ownLane < 0 {
                                        ownLane = this.LanePassesV(p0, count, vPos) ? 1 : 0;
                                    }
                                    if tier >= 1000.0 || ownLane != 1 {
                                        tier = -1.0;
                                    }
                                }
                                if tier >= 0.0 {
                                    ArrayPush(candPos, p);
                                    ArrayPush(candDir, dir);
                                    ArrayPush(candScore, d + tier);
                                }
                            }
                            s += 1;
                        }
                    }
                    k += 1;
                }
            }
        }
        let total: Int32 = ArraySize(candPos);
        let tried: array<Bool>;
        ArrayResize(tried, total);
        let range: Float = this.IsInBadlands() ? 6.0 : 2.5;
        let seen: Int32 = 0;
        let noRoom: Int32 = 0;
        let attempt: Int32 = 0;
        while attempt < total && attempt < 60 {
            let best: Int32 = -1;
            let c: Int32 = 0;
            while c < total {
                if !tried[c] && (best < 0 || candScore[c] < candScore[best]) {
                    best = c;
                }
                c += 1;
            }
            tried[best] = true;
            attempt += 1;
            let at: Vector4 = candPos[best];
            let eye: Vector4 = at;
            eye.Z += 1.0;
            let spot: Vector4;
            if this.PlayerSeesPos(player, eye) {
                seen += 1;
            } else if !this.ChaseCarSpot(at, at.Z, range, candDir[best], spot) {
                noRoom += 1;
            } else {
                spawnPos = spot;
                spawnOri = Quaternion.BuildFromDirectionVector(candDir[best]);
                GRDebugLog(gi, "Persecucion carril: a " + IntToString(Cast<Int32>(Vector4.Distance2D(spot, vPos))) + " m de V, " + (candScore[best] < 500.0 ? "detras" : (candScore[best] < 1000.0 ? "en diagonal, en el sentido de V" : "al costado, hacia V"))
                    + ", suelo " + FloatToStringPrec(spot.Z - 0.3 - at.Z, 2) + " m sobre el carril | " + IntToString(total) + " puntos, a la vista " + IntToString(seen)
                    + ", sin suelo o hueco " + IntToString(noRoom), "Spawner");
                return true;
            }
        }
        GRDebugLog(gi, "Persecucion carril: sin sitio a " + IntToString(Cast<Int32>(minD)) + "-" + IntToString(Cast<Int32>(maxD)) + " m | " + IntToString(total) + " puntos, probados "
            + IntToString(attempt) + ", a la vista " + IntToString(seen) + ", sin suelo o hueco " + IntToString(noRoom), "Spawner");
        return false;
    }

    // Diagnosis: the car's position and its height above the first ground below it.
    private func ChaseCarHeight(vehicle: ref<VehicleObject>) -> String {
        let spatial: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
        let pos: Vector4 = vehicle.GetWorldPosition();
        let from: Vector4 = new Vector4(pos.X, pos.Y, pos.Z + 0.5, 1.0);
        let to: Vector4 = new Vector4(pos.X, pos.Y, pos.Z - 30.0, 1.0);
        let best: Float = -9999.0;
        let hitStatic: TraceResult;
        if spatial.SyncRaycastByCollisionGroup(from, to, n"Static", hitStatic, true, false) {
            best = hitStatic.position.Z;
        }
        let hitTerrain: TraceResult;
        if spatial.SyncRaycastByCollisionGroup(from, to, n"Terrain", hitTerrain, true, false) && hitTerrain.position.Z > best {
            best = hitTerrain.position.Z;
        }
        return "auto en (" + FloatToStringPrec(pos.X, 1) + ", " + FloatToStringPrec(pos.Y, 1) + ", " + FloatToStringPrec(pos.Z, 1) + "), "
            + (best > -9000.0 ? FloatToStringPrec(pos.Z - best, 1) + " m sobre el suelo" : "sin suelo en 30 m");
    }

    // 2026-12-28 (#633, 22:25:19: reloaded and set hostile at once, still idle 5 m from V): an NPC the game loads far from V
    // comes with its senses off (LOD), like convoy riders (RaidWakeAll). Once a second until every living rider is in
    // combat: hostile, senses and tracker on; V as a threat only while V is in a vehicle within 80 m or in plain view
    // within 25 m, so hiding on foot still works.
    private func TickChaseWake(player: ref<PlayerPuppet>, now: Float) {
        if !this.m_vehicleChaseMode {
            this.m_chaseWake = false;
            return;
        }
        if now - this.m_chaseWakeAt < 1.0 && now >= this.m_chaseWakeAt {
            return;
        }
        this.m_chaseWakeAt = now;
        let gi: GameInstance = this.GetGameInstance();
        let mounted: Bool = VehicleComponent.IsMountedToVehicle(gi, player);
        let det: ref<GRDetection> = GRDetection.Get(gi);
        let waiting: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[i]) as ScriptedPuppet;
            if !IsDefined(npc) {
                waiting += 1;
            } else if !GRDetection.IsNeutralized(npc) && !NPCPuppet.IsInCombat(npc)
                && !(IsDefined(det) && det.IsRunningAway(this.m_entityIDs[i])) {
                waiting += 1;
                let pos: Vector4 = npc.GetWorldPosition();
                let dist: Float = Vector4.Distance(pos, player.GetWorldPosition());
                if this.m_chaseWakeTries % 5 == 0 {
                    GRDebugLog(gi, "Persecucion: ocupante " + IntToString(i) + " recargado sin combate a " + IntToString(Cast<Int32>(dist)) + " m | " + this.GuardStatus(npc, player, true), "Spawner");
                }
                if IsDefined(npc.GetAttitudeAgent()) && IsDefined(player.GetAttitudeAgent()) {
                    npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                }
                let senses: ref<SenseComponent> = npc.GetSensesComponent();
                if IsDefined(senses) {
                    senses.IgnoreLODChange(true);
                    senses.Toggle(true);
                }
                let tracker: ref<TargetTrackerComponent> = npc.GetTargetTrackerComponent();
                if IsDefined(tracker) && !tracker.IsEnabled() {
                    tracker.Toggle(true);
                }
                if (mounted && dist <= 80.0) || (dist <= 25.0 && this.HasLineOfSight(player, pos)) {
                    if IsDefined(tracker) {
                        tracker.AddThreat(player, true, player.GetWorldPosition(), 1.0, -1.0, false);
                    }
                    StimBroadcasterComponent.SendStimDirectly(player, gamedataStimType.CombatHit, npc);
                }
            }
            i += 1;
        }
        this.m_chaseWakeTries += 1;
        // V driving with the crew still on the way: not "V hid" yet (1 min at most)
        if waiting > 0 && mounted && this.m_chaseWakeTries < 60 {
            this.m_ambushCalmSince = 0.0;
        }
        // 3 s at least: the combat state can still be the one from before the reload
        if waiting == 0 && this.m_chaseWakeTries > 3 {
            this.m_chaseWake = false;
            GRDebugLog(gi, "Persecucion: los ocupantes recargados vuelven a estar en combate", "Spawner");
        }
    }

    private func ChaseCrewSeated() -> Bool {
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<GameObject> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as GameObject;
            if !IsDefined(npc) || !IsDefined(GetMountedVehicle(npc)) {
                return false;
            }
            i += 1;
        }
        return true;
    }

    // 2026-12-28 (RedFalcon: "consider that teleport at the start if its slow going and i'm so far ahead", "i'd even try to
    // make it 30-50m"): seating the crew takes 2-4 s, in which V got 120 m away from a car spawned at 30 m. Once, right
    // before the chase order: with V over 80 m away the car moves to a road spot 30-50 m off (50-90 if none), same rules as
    // a spawn (never ahead, out of V's sight). Not while V is looking at the car.
    private func ChaseCloseUp(vehicle: ref<VehicleObject>, player: ref<PlayerPuppet>) {
        let gi: GameInstance = this.GetGameInstance();
        let pos: Vector4 = vehicle.GetWorldPosition();
        let dist: Float = Vector4.Distance2D(pos, player.GetWorldPosition());
        let playerVehicle: ref<VehicleObject> = GetMountedVehicle(player) as VehicleObject;
        if dist <= 80.0 || !IsDefined(playerVehicle) || vehicle.IsDestroyed() {
            return;
        }
        let from: String = "Persecucion: V a " + IntToString(Cast<Int32>(dist)) + " m al arrancar, ";
        if !this.ChaseCrewSeated() {
            GRDebugLog(gi, from + "no se acerca el auto (ocupantes sin sentar)", "Spawner");
            return;
        }
        let eye: Vector4 = pos;
        eye.Z += 1.0;
        if this.PlayerSeesPos(player, eye) {
            GRDebugLog(gi, from + "no se acerca el auto (V lo ve)", "Spawner");
            return;
        }
        let spot: Vector4;
        let ori: Quaternion;
        if !this.FindChaseLaneSpot(playerVehicle, 30.0, 50.0, spot, ori) && !this.FindChaseLaneSpot(playerVehicle, 50.0, 90.0, spot, ori) {
            GRDebugLog(gi, from + "no se acerca el auto (sin sitio)", "Spawner");
            return;
        }
        GameInstance.GetTeleportationFacility(gi).Teleport(vehicle, spot, Quaternion.ToEulerAngles(ori));
        GRDebugLog(gi, from + "el auto se acerca a " + IntToString(Cast<Int32>(Vector4.Distance2D(spot, player.GetWorldPosition()))) + " m", "Spawner");
    }

    // 2026-12-28 (RedFalcon: "in a chase we can move fast. i'd give it 2 secs"): a chase car with a driver that never got
    // going (not 1 m in the 2 s after its chase order) is moved, once per chase, to another road spot out of V's sight and told to
    // chase again. Up to 3 searches (V is moving, so the next tick has other road around).
    private func TickChaseFrozen(vehicle: ref<VehicleObject>, player: ref<PlayerPuppet>, now: Float) {
        if this.m_chaseRescued || this.m_chaseRescueTries >= 3 || vehicle.IsDestroyed() {
            return;
        }
        let gi: GameInstance = this.GetGameInstance();
        let playerVehicle: ref<VehicleObject> = GetMountedVehicle(player) as VehicleObject;
        if !IsDefined(playerVehicle) || !this.CrewDriving() {
            this.m_chaseDriverSince = 0.0;
            return;
        }
        let pos: Vector4 = vehicle.GetWorldPosition();
        if this.m_chaseDriverSince == 0.0 {
            this.m_chaseDriverSince = now;
            this.m_chaseOrderPos = pos;
            return;
        }
        // it got going: never watched again, a car that stops or crashes later stays where it is (RedFalcon)
        if Vector4.Distance(pos, this.m_chaseOrderPos) >= 1.0 {
            this.m_chaseRescued = true;
            return;
        }
        // the chase order keeps 8-20 m from V: standing still that close is not frozen
        if now - this.m_chaseDriverSince < 1.9 || Vector4.Distance(pos, player.GetWorldPosition()) < 30.0 {
            return;
        }
        this.m_chaseRescueTries += 1;
        let height: String = this.ChaseCarHeight(vehicle);
        let spot: Vector4;
        let ori: Quaternion;
        if !this.FindChaseLaneSpot(playerVehicle, 35.0, 90.0, spot, ori) && !this.FindChaseLaneSpot(playerVehicle, 90.0, 150.0, spot, ori) {
            GRDebugLog(gi, "Persecucion: auto congelado, " + height + ", sin otro sitio (intento " + IntToString(this.m_chaseRescueTries) + "/3)", "Spawner");
            return;
        }
        this.m_chaseRescued = true;
        GameInstance.GetTeleportationFacility(gi).Teleport(vehicle, spot, Quaternion.ToEulerAngles(ori));
        this.m_vehicleStuckSince = 0.0;
        this.SendChaseCommand(vehicle, player);
        GRDebugLog(gi, "Persecucion: auto congelado, " + height + "; se lleva a otro punto de la carretera a " + IntToString(Cast<Int32>(Vector4.Distance2D(spot, player.GetWorldPosition()))) + " m de V", "Spawner");
    }

    // Same "piggyback on a real traffic vehicle's position" trick FindTrafficSpot uses to guarantee a
    // valid road spot, but anchored to V's own moving vehicle instead of V on foot, and preferring a
    // traffic vehicle roughly behind/beside V (never ahead) - this should read as "catching up to give
    // chase", not "waiting up the road".
    private func FindChaseSpot(playerVehicle: ref<VehicleObject>, out spawnPos: Vector4, out spawnOri: Quaternion) -> Bool {
        let traffic: ref<GRTraffic> = GRTraffic.Get(this.GetGameInstance());
        if !IsDefined(traffic) {
            return false;
        }
        let vehicles: array<ref<VehicleObject>> = traffic.GetVehicles();
        let vPos: Vector4 = playerVehicle.GetWorldPosition();
        let vForward: Vector4 = playerVehicle.GetWorldForward();
        vForward.Z = 0.0;
        vForward = Vector4.Normalize(vForward);
        this.m_chaseSpotFails = [ArraySize(vehicles), 0, 0, 0];
        // Sweep every qualifying candidate (closest-ish first isn't guaranteed, but the distance band
        // below already keeps it tight) and try each one for clearance in turn - trying only the single
        // nearest candidate (the original version of this) meant one blocked spot in dense traffic
        // (parked cars, buildings) failed the whole search even with plenty of road nearby.
        // 2026-12-01 (RedFalcon): never in front (within 75 deg of V's heading, unchanged); pass 0 prefers spots within
        // 40 deg of straight behind, pass 1 takes the rest of the behind/beside area.
        let passes: array<Int32> = [0, 1];
        for pass in passes {
        for vehicle in vehicles {
            if vehicle.GetEntityID() != playerVehicle.GetEntityID() && vehicle.GetEntityID() != this.m_vehicleID {
                let toVehicle: Vector4 = vehicle.GetWorldPosition() - vPos;
                let dist: Float = Vector4.Length(toVehicle);
                let fromAhead: Float = Vector4.GetAngleBetween(vForward, toVehicle);
                // 2026-11-24: 25-70m was far too tight - 77 of 78 real traffic vehicles failed on this
                // alone in one in-game test, with zero reaching the angle/space checks. Widened to match
                // the much broader range FindTrafficSpot (the on-foot version) already relies on.
                // 2026-12-01 (RedFalcon): minimum 15 -> 30 m.
                if (pass == 0 && fromAhead < 140.0) || (pass == 1 && fromAhead >= 140.0) {
                    // not this pass's area
                } else if dist <= 30.0 || dist >= 150.0 || AbsF(toVehicle.Z) > 6.0 {
                    this.m_chaseSpotFails[1] += 1;
                } else {
                    // > 75 degrees off V's own forward means behind or to the side, never ahead.
                    if fromAhead <= 75.0 {
                        this.m_chaseSpotFails[2] += 1;
                    } else {
                        // 2026-12-01 (RedFalcon: "side vehicles should spawn the 90 degrees as well ... likely on a side road,
                        // driveway or the like"): behind (>= 140 deg from ahead) -> on V's tail, heading V's way; beside ->
                        // at 90 deg pointing at V. The lane must run along that axis, and the space check uses that heading.
                        let chaseFacing: Vector4 = this.AmbushFacing(vForward, toVehicle, fromAhead >= 140.0 ? 1 : 2);
                        let laneAngle: Float = Vector4.GetAngleBetween(this.FlatForward(vehicle), chaseFacing);
                        if !(laneAngle <= 45.0 || laneAngle >= 135.0) || !this.HasOpenSpaceForCarAt(vehicle.GetWorldPosition(), chaseFacing, spawnPos) {
                            this.m_chaseSpotFails[3] += 1;
                        } else {
                            // Face the same way V is actually travelling, not the anchor traffic
                            // vehicle's own facing (could easily be the oncoming lane) - so the chase
                            // vehicle is already pointed the right way to catch up, not stuck doing a
                            // three-point turn first.
                            // 2026-12-28: the spot is 10 m from the traffic car and HasOpenSpaceForCarAt returns the centre of
                            // its test box (1.2 m up); it was only lowered when there was walkable navmesh, which roads
                            // often lack. Now there must be ground under the whole car, and it goes right on it.
                            let grounded: Vector4;
                            let trafficPos: Vector4 = vehicle.GetWorldPosition();
                            if this.ChaseCarSpot(spawnPos, trafficPos.Z, 2.5, chaseFacing, grounded) {
                                spawnPos = grounded;
                                spawnOri = Quaternion.BuildFromDirectionVector(chaseFacing);
                                return true;
                            }
                            this.m_chaseSpotFails[3] += 1;
                        }
                    }
                }
            }
        }
        }
        return false;
    }

    // Fallback for when FindChaseSpot() can't find a usable real traffic vehicle to anchor on -
    // GRTraffic's list is a rolling log of every vehicle that has ever attached this session (capped at
    // 120, pruned lazily), not a live "what's near V right now" feed, so in practice most entries are
    // stale/far away and the primary search can fail even sitting at a busy intersection (confirmed
    // in-game 2026-11-24: 107/108 candidates failed purely on distance). This instead picks a point
    // directly behind/beside V's own vehicle and only checks it for physical clearance (same box-overlap
    // check the Badlands open-field fallback already uses for the on-foot vehicle ambush) - no guarantee
    // it's literally on a drivable road the way piggybacking on real traffic is, but it's far more
    // reliable than depending on that stale list, and still restricted to behind/beside V, never ahead.
    private func FindChaseSpotDirect(playerVehicle: ref<VehicleObject>, out spawnPos: Vector4, out spawnOri: Quaternion) -> Bool {
        // 2026-11-24: FindChaseSpot()'s own diagnostic counters were the only ones ever surfaced in the
        // "spawn failed" message, so a failure of THIS method (the one that actually matters once the
        // traffic-anchored sweep has already failed) was a total black box - confirmed in game on a wide
        // open freeway, which should trivially have clearance/ground everywhere, still failing with no way
        // to tell why. Mirrors FindChaseSpot's [total, ...] layout: total tried, failed on physical
        // clearance, failed the human-navmesh ground snap, failed the path-back-to-V connectivity check.
        this.m_chaseSpotDirectFails = [0, 0, 0, 0];
        let vPos: Vector4 = playerVehicle.GetWorldPosition();
        let vForward: Vector4 = playerVehicle.GetWorldForward();
        vForward.Z = 0.0;
        vForward = Vector4.Normalize(vForward);
        let behind: Vector4 = vForward * -1.0;
        let distances: array<Float> = [35.0, 50.0, 65.0];
        let spatial: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
        // 2026-12-01: within 40 deg of straight behind first (all distances), then the wider angles.
        let groups: array<Int32> = [0, 1];
        for group in groups {
        let angles: array<Float> = group == 0 ? [0.0, 30.0, -30.0] : [60.0, -60.0, 90.0, -90.0];
        for distance in distances {
            for angle in angles {
                this.m_chaseSpotDirectFails[0] += 1;
                let dir: Vector4 = Vector4.RotateAxis(behind, new Vector4(0.0, 0.0, 1.0, 0.0), angle / 180.0 * Pi());
                let candidateXY: Vector4 = vPos + dir * distance;
                // 2026-11-24: found in game on a wide open freeway that's on a gradual incline - every
                // candidate used to reuse V's own flat current height with just a horizontal offset, so 35-
                // 65m up or down a sloped road it ends up floating in open air or buried underground
                // relative to the REAL road surface there, failing both the clearance check and the old
                // (straight-down-only, human-navmesh-only) ground probe even though the road is right
                // there. Find the real ground height FIRST via a physics raycast (works on any solid
                // surface - road, sidewalk, hillside - unlike the navmesh probe, which only recognizes
                // human-walkable ground and searches a narrow column straight down from the guessed point),
                // searching a generous vertical range around V's own height to catch the slope either way,
                // then clearance/path-check against that corrected point instead of the flat guess.
                let rayStart: Vector4 = candidateXY;
                rayStart.Z = vPos.Z + 15.0;
                let rayEnd: Vector4 = candidateXY;
                rayEnd.Z = vPos.Z - 15.0;
                let hit: TraceResult;
                let rayHit: Bool = spatial.SyncRaycastByCollisionGroup(rayStart, rayEnd, n"Static", hit, true, false);
                let heightDiff: Float = rayHit ? hit.position.Z - vPos.Z : 0.0;
                // 2026-11-24, user's call: per-candidate diagnostic (angle, distance, whether the ground
                // raycast hit anything, and the resulting height difference from V) so a search can be
                // watched live in game - this is what caught the bridge case below.
                GRDebugLog(this.GetGameInstance(), "Persecucion spot: angulo=" + FloatToString(angle) + " dist=" + FloatToString(distance) + " golpe=" + ToString(rayHit) + " V_Z=" + FloatToString(vPos.Z) + " alturaDif=" + FloatToString(heightDiff), "Spawner");
                // 2026-11-24, found in game on a bridge: V never saw the chase car at all, because a
                // side-angle candidate (60/90 degrees) can miss a narrower bridge deck's width entirely -
                // the raycast then finds no bridge surface at that XY and keeps going straight down to the
                // street far below instead, which the wide +-15m range above happily accepts as "the real
                // ground". Reject a hit that's implausibly far from V's own height to catch exactly this -
                // a genuine gradual incline stays well within this, but a multi-story drop to street level
                // under a bridge/overpass does not.
                if rayHit && AbsF(heightDiff) <= 6.0 {
                    let ground: Vector4 = new Vector4(hit.position.X, hit.position.Y, hit.position.Z, 1.0);
                    // 2026-12-01: same heading rule as FindChaseSpot (behind -> V's way, beside -> 90 deg toward V).
                    let toSpot: Vector4 = ground - vPos;
                    toSpot.Z = 0.0;
                    let chaseFacing: Vector4 = this.AmbushFacing(vForward, toSpot, Vector4.GetAngleBetween(vForward, toSpot) >= 140.0 ? 1 : 2);
                    let grounded: Vector4;
                    if this.HasOpenSpaceForCarAt(ground, chaseFacing, spawnPos) && this.ChaseCarSpot(spawnPos, ground.Z, 2.5, chaseFacing, grounded) {
                        spawnPos = grounded;
                        // Being real ground isn't the same as being connected ground - a separate rooftop
                        // terrace or an isolated courtyard can both pass the checks above. Same path-sanity
                        // check FindTrafficSpot uses for the on-foot case: a path must actually exist back
                        // to V, and not be a wild detour (capped at 2x straight-line distance).
                        let path: ref<NavigationPath> = GameInstance.GetNavigationSystem(this.GetGameInstance()).CalculatePathOnlyHumanNavmesh(ground, vPos, NavGenAgentSize.Human, 5.0);
                        let pathLength: Float = IsDefined(path) ? path.CalculateLength() : 0.0;
                        if pathLength > 0.0 && pathLength <= 2.0 * distance {
                            // Face the same way V is travelling, not back toward V's position - a side
                            // spawn facing "toward V" could point diagonally across the road instead of
                            // down it, so align with vForward instead to start ready to catch up.
                            spawnOri = Quaternion.BuildFromDirectionVector(chaseFacing);
                            return true;
                        } else {
                            this.m_chaseSpotDirectFails[3] += 1;
                        }
                    } else {
                        this.m_chaseSpotDirectFails[1] += 1;
                    }
                } else {
                    this.m_chaseSpotDirectFails[2] += 1;
                }
            }
        }
        }
        return false;
    }

    // Same gate as GetAmbushBlocker(), except it requires V to be in a vehicle instead of forbidding it,
    // and skips the on-foot-only checks (in combat, swimming) that don't apply while driving.
    public func GetVehicleChaseBlocker() -> String {
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        if !IsDefined(player) || player.IsDead() {
            return "no player";
        }
        if this.m_ambushActive {
            return this.m_strongholdMode ? "stronghold active" : "ambush active";
        }
        if !GameInstance.GetDynamicEntitySystem().IsReady() {
            return "entity system not ready";
        }
        if !VehicleComponent.IsMountedToVehicle(gi, player) {
            return "not in vehicle";
        }
        if StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"NoCombat") {
            return "no-combat zone";
        }
        if GRSpawner.IsInSafeZone(player) {
            return "safe zone";
        }
        if this.IsInScene() {
            return "scene (no weapons)";
        }
        if this.IsQuestObjectiveNearby() {
            return "quest objective nearby";
        }
        let huntZone: String = GRBounties.HuntZoneBlocker(gi);
        if StrLen(huntZone) > 0 {
            return huntZone;
        }
        if GRSpawner.IsTWRSquadActive() {
            return "They Will Remember squad";
        }
        if GRIntegrations.IsDDJobActive(gi) {
            return "Drug Dealer job";
        }
        if this.IsAmbushRaidExcludedHere() {
            return "excluded location";
        }
        if this.IsAmbushRaidQuestLockedHere() {
            return "quest not completed";
        }
        return "";
    }

    // Spawns a gang vehicle on the road behind/beside V's own moving vehicle and sends it after V with
    // AIVehicleChaseCommand (the same native command NCPD vehicle pursuits and vanilla's dynamic street
    // spawns use) instead of the drive-up-then-dismount flow StartVehicleAmbush uses for V on foot.
    // 2026-11-24, user's call: just a spawn behind (side is fine too) when there are roads, spawned
    // already hostile so they open fire right away - not yet confirmed in game, in particular whether a
    // seated occupant actually fires from a moving vehicle without further setup.
    public func StartVehicleChase(nemesisId: Int32, recordID: String, appearance: String, escortRecords: String, line: String, speaker: String, vehicleRecord: String) -> Bool {
        let blocker: String = this.GetVehicleChaseBlocker();
        if StrLen(blocker) > 0 {
            this.m_lastSpawnFailReason = "blocked: " + blocker;
            return false;
        }
        if this.IsNemesisSpawned(nemesisId) {
            this.m_lastSpawnFailReason = "already spawned";
            return false;
        }
        if this.IsMachineNemesis(nemesisId, recordID, "Persecucion") {
            this.m_lastSpawnFailReason = "machine nemesis";
            return false;
        }
        if !IsDefined(TweakDBInterface.GetVehicleRecord(TDBID.Create(vehicleRecord))) {
            this.m_lastSpawnFailReason = "invalid vehicle record";
            return false;
        }
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        let playerVehicle: ref<VehicleObject> = GetMountedVehicle(player) as VehicleObject;
        if !IsDefined(playerVehicle) {
            this.m_lastSpawnFailReason = "not in vehicle";
            return false;
        }
        // 2026-11-24: removed the GetNearestRoadFromPlayerInfo pre-check that used to live here - confirmed
        // in game it returns a zero point / pathLength=-1 (i.e. "no road found") even standing on an
        // ordinary street, almost certainly because that data is only reliably maintained while NCPD's own
        // PreventionSystem is actively tracking a real police pursuit, which this gang chase never is. It
        // was blocking perfectly valid chases, not just genuinely road-less ones. FindChaseSpot()/
        // FindChaseSpotDirect() already do their own real validation (ground + path-connectivity), so
        // this extra gate wasn't needed anyway - it was meant purely as a fast bail-out, not a safety net.
        let pos: Vector4;
        let orientation: Quaternion;
        // 2026-12-28: the lane map first (a point on a real road, in its direction), traffic and direct as fallbacks.
        if !this.FindChaseLaneSpot(playerVehicle, 30.0, 90.0, pos, orientation) && !this.FindChaseLaneSpot(playerVehicle, 90.0, 150.0, pos, orientation)
            && !this.FindChaseSpot(playerVehicle, pos, orientation) {
            if !this.FindChaseSpotDirect(playerVehicle, pos, orientation) {
                // 2026-11-24: used to report only FindChaseSpot's own counters, which only ever explain why
                // the traffic-anchored sweep failed - leaving FindChaseSpotDirect (the fallback that
                // actually matters once traffic has already failed) a total black box. Confirmed in game on
                // a wide open freeway - should trivially have clearance/ground everywhere, still failed
                // with zero visibility into why. Now reports both sets of counters.
                this.m_lastSpawnFailReason = "no traffic/road nearby to spawn a chase vehicle on (traffic: total=" + IntToString(this.m_chaseSpotFails[0])
                    + " out-of-band=" + IntToString(this.m_chaseSpotFails[1]) + " wrong-angle=" + IntToString(this.m_chaseSpotFails[2])
                    + " no-space=" + IntToString(this.m_chaseSpotFails[3])
                    + "; direct: total=" + IntToString(this.m_chaseSpotDirectFails[0]) + " no-space=" + IntToString(this.m_chaseSpotDirectFails[1])
                    + " no-ground=" + IntToString(this.m_chaseSpotDirectFails[2]) + " no-path=" + IntToString(this.m_chaseSpotDirectFails[3]) + ")";
                return false;
            }
        }
        // 2026-11-24, user's call: print V's own elevation alongside the chosen spawn point's elevation so
        // the two can be directly compared - this works regardless of which method (FindChaseSpot's
        // traffic-anchored sweep, or FindChaseSpotDirect's own candidates) actually found the spot, unlike
        // the per-candidate "Persecucion spot" diagnostic which only covers FindChaseSpotDirect.
        let chaseVPos: Vector4 = playerVehicle.GetWorldPosition();
        GRDebugLog(this.GetGameInstance(), "Persecucion spot elegido: V_Z=" + FloatToString(chaseVPos.Z) + " spot_Z=" + FloatToString(pos.Z) + " dif=" + FloatToString(pos.Z - chaseVPos.Z)
            + " en (" + FloatToStringPrec(pos.X, 1) + ", " + FloatToStringPrec(pos.Y, 1) + "), a " + IntToString(Cast<Int32>(Vector4.Distance2D(pos, chaseVPos))) + " m de V", "Spawner");
        this.m_chaseRescued = false;
        this.m_chaseWake = false;
        this.m_chaseRescueTries = 0;
        let des: ref<DynamicEntitySystem> = GameInstance.GetDynamicEntitySystem();
        let spec: ref<DynamicEntitySpec> = new DynamicEntitySpec();
        spec.recordID = TDBID.Create(vehicleRecord);
        spec.position = pos;
        spec.orientation = orientation;
        spec.persistState = false;
        spec.persistSpawn = false;
        // 2026-11-24, user's call after tracing the car-vanishes-behind-V issue to these very flags: a
        // chase vehicle is explicitly disposable/ambient content under the other three flags here, so the
        // engine is free to discard it the moment it's not relevant (same as ordinary street traffic,
        // confirmed by GRTraffic's own constant attach/detach churn) - script has no way to tell "briefly
        // occluded" from "already recycled" once that happens, which is exactly the ambiguity the evade
        // debounce above couldn't resolve. Forcing this one true keeps the chase vehicle genuinely alive
        // and simulating regardless of distance/view, so OUR OWN distance check (not opaque streaming) is
        // the only thing that ever decides the chase is over - see the literal distance check that
        // replaces the old "!IsDefined(vehicle)" evade condition below.
        spec.alwaysSpawned = true;
        spec.spawnInView = true;
        spec.active = true;
        ArrayPush(spec.tags, n"GangRetaliation");
        this.m_vehicleID = des.CreateEntity(spec);
        if !EntityID.IsDefined(this.m_vehicleID) {
            this.m_lastSpawnFailReason = "vehicle CreateEntity failed";
            return false;
        }
        this.m_raidMode = false;
        this.m_vehicleChaseMode = true;
        this.m_playerWasMounted = true;
        this.m_playerFarOnFoot = false;
        this.m_lastSeenAt = 0.0;
        this.m_footDrivePending = false;
        this.m_footDriveActive = false;
        this.m_ambushSawCombat = false;
        ArrayClear(this.m_sawVIds);
        this.m_ambushCalmSince = 0.0;
        this.m_vehicleState = 1;
        this.m_vehicleStateTime = this.Now();
        this.m_vehicleLostSince = 0.0;
        this.m_vehicleDebugAt = 0.0;
        this.m_vehicleStuckSince = 0.0;
        this.SpawnAt(nemesisId, recordID, appearance, pos, orientation, line, speaker);
        // 2026-11-24, user's call: fit as many of the already-rolled escorts as the car actually has room
        // for (reserving one seat for the Nemesis) rather than a flat cap - a 2-seater with 1 escort
        // rolled just gets the two of them, same as a 4-seater would.
        // 2026-12-29: real seats (CarSeats); MaxVehiclePassengersCount says 2 for every gang car, four-seaters too.
        let maxPassengers: Int32 = Max(1, this.CarSeats(vehicleRecord));
        let escortSeats: Int32 = Max(0, maxPassengers - 1);
        let escorts: array<String>;
        if StrLen(escortRecords) > 0 {
            escorts = StrSplit(escortRecords, ",");
        }
        this.m_vehicleSeats = maxPassengers;
        this.m_vehicleRecordName = vehicleRecord;
        this.m_vehicleSolo = ArraySize(escorts) == 0 || escortSeats == 0;
        let e: Int32 = 0;
        while e < ArraySize(escorts) && e < escortSeats {
            this.SpawnAt(0, escorts[e], "", this.EscortSpot(pos, e), orientation, "", "");
            e += 1;
        }
        this.m_ambushActive = true;
        this.m_ambushStart = this.Now();
        this.m_ambushCalmSince = 0.0;
        this.m_ambushSawCombat = false;
        ArrayClear(this.m_sawVIds);
        this.m_stuckChecked = true;
        GRDebugLog(this.GetGameInstance(), "Persecucion en vehiculo: Nemesis #" + IntToString(nemesisId) + " (" + vehicleRecord + ")", "Spawner");
        return true;
    }

    // 2026-11-24, user's call: the Nemesis always rides front passenger, never the driver's seat - seat
    // assignment by raw spawn-order index used to put whoever was spawned first (always the Nemesis) into
    // seat_front_left, which is the driver's seat (left-hand-drive convention, same as the rest of this
    // game). Role is derived from m_nemesisIDs (already set per-index by SpawnAt), not position, so this
    // works regardless of how many escorts there are or what order they were spawned in.
    // Real seats of a car record (GRConvoySeats: game data + in-game seat tests); also read by init.lua to pick a car.
    public func CarSeats(record: String) -> Int32 {
        let seats: array<CName> = GRConvoySeats(record);
        return ArraySize(seats);
    }

    private func SeatRoleFor(index: Int32) -> Int32 {
        if this.m_nemesisIDs[index] > 0 {
            return this.m_vehicleSolo ? 1 : 0;
        }
        let escortsBefore: Int32 = 0;
        let i: Int32 = 0;
        while i < index {
            if this.m_nemesisIDs[i] <= 0 {
                escortsBefore += 1;
            }
            i += 1;
        }
        return 1 + escortsBefore;
    }

    private func SeatNameForRole(role: Int32) -> CName {
        switch role {
            case 0: return n"seat_front_right"; // Nemesis - always front passenger
            case 1: return n"seat_front_left";  // first escort - drives
            case 2: return n"seat_back_left";
            default: return n"seat_back_right";
        }
    }

    private func MountData(index: Int32) -> ref<MountEventData> {
        return this.MountDataEx(index, true);
    }

    private func MountDataEx(index: Int32, instant: Bool) -> ref<MountEventData> {
        let data: ref<MountEventData> = new MountEventData();
        data.slotName = this.SeatNameForRole(this.SeatRoleFor(index));
        data.mountParentEntityId = this.m_vehicleID;
        data.isInstant = instant;
        data.ignoreHLS = true;
        return data;
    }

    // 2026-12-01 (RedFalcon: "getting back in is hit or miss, mostly miss ... If V is in a vehicle, get back in theirs.
    // just a single trigger so that the get back out action can still natively run", then "they need to make sure all
    // passengers are in before going unless of course they are dead or knocked out. Also if the driver is killed or
    // knocked out someone else needs to take over"). One animated mount order per crew member on foot (alive, within
    // 10 m of their car). Passengers first; the driver only once every ordered passenger is seated (or knocked out /
    // dead), or after 3 s - with no driver the car can't leave without them. A driver who gets back in early on their
    // own is left alone ("an overzealous gang member").
    private func CrewAlive(i: Int32) -> Bool {
        let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
        return IsDefined(npc) && !GRDetection.IsNeutralized(npc);
    }

    private func CrewIsNemesis(i: Int32) -> Bool {
        return i < ArraySize(this.m_wasNemesis) && this.m_wasNemesis[i];
    }

    // Seats for a remount. The usual layout (Nemesis front passenger, first escort drives) when the driver is alive;
    // if the driver is dead or knocked out, the Nemesis takes the wheel if alive, else the next living escort.
    // Everyone else alive fills the remaining seats (Nemesis keeps front passenger when possible). Returns the
    // driver's index (-1 if nobody can drive).
    private func RemountSeats(out seats: array<CName>) -> Int32 {
        let n: Int32 = ArraySize(this.m_entityIDs);
        ArrayClear(seats);
        let i: Int32 = 0;
        while i < n {
            ArrayPush(seats, n"");
            i += 1;
        }
        let originalDriver: Int32 = -1;
        i = 0;
        while i < n && originalDriver < 0 {
            if !this.CrewIsNemesis(i) {
                originalDriver = i;
            }
            i += 1;
        }
        let driver: Int32 = -1;
        if originalDriver >= 0 && this.CrewAlive(originalDriver) {
            driver = originalDriver;
        } else {
            i = 0;
            while i < n && driver < 0 {
                if this.CrewIsNemesis(i) && this.CrewAlive(i) {
                    driver = i;
                }
                i += 1;
            }
            i = 0;
            while i < n && driver < 0 {
                if this.CrewAlive(i) {
                    driver = i;
                }
                i += 1;
            }
        }
        if driver >= 0 {
            seats[driver] = n"seat_front_left";
        }
        let free: array<CName> = [n"seat_front_right", n"seat_back_left", n"seat_back_right"];
        while this.m_vehicleSeats > 0 && ArraySize(free) > 0 && ArraySize(free) > this.m_vehicleSeats - 1 {
            ArrayPop(free);
        }
        i = 0;
        while i < n {
            if i != driver && this.CrewIsNemesis(i) && this.CrewAlive(i) && ArraySize(free) > 0 {
                seats[i] = free[0];
                ArrayErase(free, 0);
            }
            i += 1;
        }
        i = 0;
        while i < n {
            if i != driver && !this.CrewIsNemesis(i) && this.CrewAlive(i) && ArraySize(free) > 0 {
                seats[i] = free[0];
                ArrayErase(free, 0);
            }
            i += 1;
        }
        return driver;
    }

    private func SendCrewMount(i: Int32, slot: CName, maxRange: Float) -> Bool {
        let vehicle: ref<VehicleObject> = this.GetVehicle();
        let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
        let fleeDet: ref<GRDetection> = GRDetection.Get(this.GetGameInstance());
        // A fleeing crew member is never ordered back into the car (e.g. the last man fled out of the passenger seat).
        if !IsDefined(vehicle) || !IsDefined(npc) || GRDetection.IsNeutralized(npc) || IsDefined(GetMountedVehicle(npc))
            || (IsDefined(fleeDet) && fleeDet.IsRunningAway(this.m_entityIDs[i])) || this.VInCrewCar()
            || !IsNameValid(slot) || Vector4.Distance(npc.GetWorldPosition(), vehicle.GetWorldPosition()) > maxRange {
            return false;
        }
        if !this.CanReachCar(npc, vehicle) {
            GRDebugLog(this.GetGameInstance(), "Vehiculo: tripulante " + IntToString(i + 1) + " sin camino a pie al auto, no se le manda subir", "Spawner");
            return false;
        }
        let data: ref<MountEventData> = new MountEventData();
        data.slotName = slot;
        data.mountParentEntityId = this.m_vehicleID;
        data.isInstant = false;
        data.ignoreHLS = true;
        let mount: ref<AIMountCommand> = new AIMountCommand();
        mount.mountData = data;
        npc.GetAIControllerComponent().SendCommand(mount);
        return true;
    }

    private func RemountCrew(reason: String, opt range: Float) {
        if !IsDefined(this.GetVehicle()) {
            return;
        }
        this.m_remountRange = range > 0.0 ? range : 10.0;
        let seats: array<CName>;
        let driver: Int32 = this.RemountSeats(seats);
        ArrayClear(this.m_remountWaitIDs);
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            if i != driver && this.SendCrewMount(i, seats[i], this.m_remountRange) {
                ArrayPush(this.m_remountWaitIDs, this.m_entityIDs[i]);
            }
            i += 1;
        }
        this.m_remountDriver = driver;
        this.m_remountDriverSlot = driver >= 0 ? seats[driver] : n"";
        GRLog("Persecucion: " + IntToString(ArraySize(this.m_remountWaitIDs)) + " acompanante(s) vuelven a subir primero (" + reason
            + "), conductor=" + (driver >= 0 ? IntToString(driver) : "nadie"));
        if ArraySize(this.m_remountWaitIDs) == 0 {
            this.SendRemountDriver("sin acompanantes que esperar");
        } else {
            this.m_remountPending = true;
            this.m_remountDriverDue = this.Now() + 3.0;
        }
    }

    private func SendRemountDriver(why: String) {
        this.m_remountPending = false;
        // RedFalcon: "if at least one passenger gets in the car the driver should run back" - the driver's range goes
        // from 10 m to 60 m once anyone is already in the car.
        let range: Float = this.AnyCrewMounted() ? 60.0 : MaxF(10.0, this.m_remountRange);
        if this.m_remountDriver >= 0 && this.m_remountDriver < ArraySize(this.m_entityIDs) {
            if this.AnyCrewMounted() {
                this.OrderDriver(this.m_remountDriver, why);
            } else if this.SendCrewMount(this.m_remountDriver, this.m_remountDriverSlot, range) {
                GRLog("Persecucion: el conductor sube (" + why + ")");
            }
        }
    }

    // Driver goes once every ordered passenger is seated or out of action, or after 3 s.
    private func TickRemountDriver() {
        if !this.m_remountPending {
            return;
        }
        let allIn: Bool = true;
        for id in this.m_remountWaitIDs {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as ScriptedPuppet;
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && !IsDefined(GetMountedVehicle(npc)) {
                allIn = false;
            }
        }
        if allIn {
            this.SendRemountDriver("acompanantes a bordo");
        } else if this.Now() >= this.m_remountDriverDue {
            this.SendRemountDriver("3 s, los que siguen afuera pelean a pie");
        }
    }

    // 2026-12-01 (RedFalcon: "If V is on foot either by running or leaving their car and are more than 50ft away from
    // the enemy car, if the enemies are already in their car they keep driving, if they are within the 10ft they get in
    // and drive to V", then "sorry i meant 50m"). "within" = the 10 m remount range. Edge trigger: once each time V (on
    // foot) goes from near to more than 50 m from the car - crew on foot within 10 m board (passengers first), and the chase order
    // is re-sent so whoever's driving keeps after V. Close to the car, the native get-out-and-fight is left alone.
    private func TickOnFootPursuit(player: ref<PlayerPuppet>) {
        let gi: GameInstance = this.GetGameInstance();
        let vehicle: ref<VehicleObject> = this.GetVehicle();
        if !IsDefined(vehicle) || VehicleComponent.IsMountedToVehicle(gi, player) {
            this.m_playerFarOnFoot = false;
            return;
        }
        let far: Bool = Vector4.Distance(vehicle.GetWorldPosition(), player.GetWorldPosition()) > 50.0;
        // A drive to the last sighting already under way isn't restarted by V crossing the 50 m line again (log 15:22:51).
        if far && !this.m_playerFarOnFoot && !this.m_footDrivePending && !this.m_footDriveActive {
            if this.m_lastSeenAt > 0.0 && this.Now() - this.m_lastSeenAt <= 5.0 {
                this.RemountCrew("V a pie a mas de 50 m del auto, visto hace "
                    + FloatToStringPrec(this.Now() - this.m_lastSeenAt, 1) + " s");
                this.m_footDrivePending = true;
            } else {
                GRLog("Persecucion: V a pie a mas de 50 m del auto pero nadie lo vio en 5 s, buscan a pie");
            }
        }
        this.m_playerFarOnFoot = far;
    }

    // Remembers where the crew last actually saw V (native tracked-and-visible, no script knowledge).
    private func TickCrewSighting(player: ref<PlayerPuppet>) {
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && GRDetection.IsAwareOfPlayer(npc, player) {
                this.m_lastSeenPos = player.GetWorldPosition();
                this.m_lastSeenAt = this.Now();
                return;
            }
            i += 1;
        }
    }

    private func SendDriveToLastSeen(vehicle: ref<VehicleObject>) {
        let drive: ref<AIVehicleDriveToPointAutonomousCommand> = new AIVehicleDriveToPointAutonomousCommand();
        drive.targetPosition = Vector4.Vector4To3(this.m_lastSeenPos);
        drive.minimumDistanceToTarget = 10.0;
        drive.maxSpeed = 40.0;
        drive.minSpeed = 10.0;
        drive.clearTrafficOnPath = true;
        drive.driveDownTheRoadIndefinitely = false;
        drive.needDriver = true;
        let evt: ref<AICommandEvent> = new AICommandEvent();
        evt.command = drive;
        vehicle.QueueEvent(evt);
        vehicle.GetAIComponent().SetInitCmd(drive);
        this.m_footDriveActive = true;
        this.m_footDriveAt = this.Now();
        GRLog("Persecucion: el auto va a donde vieron a V por ultima vez (a "
            + FloatToStringPrec(Vector4.Distance(vehicle.GetWorldPosition(), this.m_lastSeenPos), 0) + " m)");
    }

    // Drive-to-last-seen: once a driver is in, send the order; on arrival (15 m) or after 30 s, everyone gets out and
    // the native search takes over.
    private func TickFootDrive() {
        let gi: GameInstance = this.GetGameInstance();
        let vehicle: ref<VehicleObject> = this.GetVehicle();
        if !IsDefined(vehicle) {
            this.m_footDrivePending = false;
            this.m_footDriveActive = false;
            return;
        }
        if this.m_footDrivePending && this.CrewDriving() {
            this.m_footDrivePending = false;
            this.SendDriveToLastSeen(vehicle);
            return;
        }
        if !this.m_footDriveActive {
            return;
        }
        let arrived: Bool = Vector4.Distance(vehicle.GetWorldPosition(), this.m_lastSeenPos) <= 15.0;
        if !arrived && this.Now() - this.m_footDriveAt < 30.0 {
            return;
        }
        this.m_footDriveActive = false;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[i]) as ScriptedPuppet;
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && IsDefined(GetMountedVehicle(npc)) {
                let unmount: ref<AIUnmountCommand> = new AIUnmountCommand();
                unmount.mountData = this.MountData(i);
                unmount.mountData.isInstant = false;
                npc.GetAIControllerComponent().SendCommand(unmount);
            }
            i += 1;
        }
        GRLog("Persecucion: " + (arrived ? "llegaron a donde vieron a V" : "30 s sin llegar") + ", se bajan a buscar a pie");
    }

    // 2026-12-01 (RedFalcon: "The same hiding ending an ambush rules as regular ambush"): once there has been combat,
    // 30 s with V out of combat ends the chase (Nemeses get "chased you off", the rest become leftovers). No 300 s cap.
    private func TickChaseCalm(player: ref<PlayerPuppet>, now: Float) -> Bool {
        let lostV: Bool = this.AmbushLostV(player, now);
        if player.IsInCombat() {
            this.m_ambushSawCombat = true;
            this.m_ambushCalmSince = 0.0;
            if lostV {
                this.QueueHideSurvivors();
                this.StartAmbushGrudge();
                this.EndEncounter("Fin de persecucion (60 s sin que nadie vea a V)");
            }
            return lostV;
        }
        if this.m_ambushCalmSince == 0.0 {
            this.m_ambushCalmSince = now;
        }
        if this.m_ambushSawCombat && now - this.m_ambushCalmSince > GRSpawner.HideSeconds() {
            this.QueueHideSurvivors();
            this.StartAmbushGrudge();
            this.EndEncounter("Fin de persecucion (V se escondio)");
            return true;
        }
        return false;
    }

    // 2026-12-01 (RedFalcon: "can we do a check if the driver is beyond the 60m away and if so change the driver to the
    // closest passenger?"). Sends `driver` to the driver seat if within 60 m of the car; otherwise the living crew member
    // closest to the car takes over - straight to the seat if on foot, or out of their passenger seat and into the
    // driver seat 2.5 s later (m_seatSwapIdx / TickSeatSwap). The far driver stays on foot.
    private func OrderDriver(driver: Int32, why: String) {
        let gi: GameInstance = this.GetGameInstance();
        let vehicle: ref<VehicleObject> = this.GetVehicle();
        if !IsDefined(vehicle) || driver < 0 || driver >= ArraySize(this.m_entityIDs) {
            return;
        }
        let carPos: Vector4 = vehicle.GetWorldPosition();
        let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[driver]) as ScriptedPuppet;
        if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && Vector4.Distance(npc.GetWorldPosition(), carPos) <= 60.0 {
            if this.SendCrewMount(driver, n"seat_front_left", 60.0) {
                GRLog("Persecucion: el conductor corre al auto a manejar (" + why + ")");
            }
            return;
        }
        let best: Int32 = -1;
        let bestDist: Float = 0.0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            if i != driver && this.CrewAlive(i) {
                let other: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[i]) as ScriptedPuppet;
                let d: Float = Vector4.Distance(other.GetWorldPosition(), carPos);
                if best < 0 || d < bestDist {
                    best = i;
                    bestDist = d;
                }
            }
            i += 1;
        }
        if best < 0 {
            GRLog("Persecucion: el conductor esta a mas de 60 m y no hay nadie mas para manejar (" + why + ")");
            return;
        }
        let swap: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[best]) as ScriptedPuppet;
        if IsDefined(GetMountedVehicle(swap)) {
            let info: MountingInfo = GameInstance.GetMountingFacility(gi).GetMountingInfoSingleWithObjects(swap);
            let data: ref<MountEventData> = new MountEventData();
            data.slotName = info.slotId.id;
            data.mountParentEntityId = this.m_vehicleID;
            data.isInstant = false;
            data.ignoreHLS = true;
            let unmount: ref<AIUnmountCommand> = new AIUnmountCommand();
            unmount.mountData = data;
            swap.GetAIControllerComponent().SendCommand(unmount);
            this.m_seatSwapIdx = best;
            this.m_seatSwapPending = true;
            this.m_seatSwapAt = this.Now() + 2.5;
            GRLog("Persecucion: el conductor esta a mas de 60 m; el acompanante mas cercano baja y pasa al volante (" + why + ")");
        } else if this.SendCrewMount(best, n"seat_front_left", 60.0) {
            GRLog("Persecucion: el conductor esta a mas de 60 m; el mas cercano (a " + FloatToStringPrec(bestDist, 0) + " m) corre a manejar (" + why + ")");
        }
    }

    private func TickSeatSwap() {
        if !this.m_seatSwapPending || this.Now() < this.m_seatSwapAt {
            return;
        }
        let idx: Int32 = this.m_seatSwapIdx;
        this.m_seatSwapPending = false;
        if idx < ArraySize(this.m_entityIDs) && this.SendCrewMount(idx, n"seat_front_left", 60.0) {
            GRLog("Persecucion: el acompanante pasa al volante");
        }
    }

    // 2026-12-28 (RedFalcon took the crew's car, 22:31:47): V at the wheel is not the crew's driver.
    private func VInCrewCar() -> Bool {
        let ridden: ref<GameObject> = GetMountedVehicle(GetPlayer(this.GetGameInstance()));
        return IsDefined(ridden) && ridden.GetEntityID() == this.m_vehicleID;
    }

    private func CrewDriving() -> Bool {
        return !this.VInCrewCar() && VehicleComponent.HasActiveDriverMounted(this.GetGameInstance(), this.m_vehicleID);
    }

    private func AnyCrewMounted() -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        for id in this.m_entityIDs {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, id) as ScriptedPuppet;
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && IsDefined(GetMountedVehicle(npc)) {
                return true;
            }
        }
        return false;
    }

    private func OriginalDriverIndex() -> Int32 {
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            if !this.CrewIsNemesis(i) {
                return i;
            }
            i += 1;
        }
        return -1;
    }

    // 2026-12-01 (RedFalcon: "After the passenger got in the car i accidently ran over the driver killing him. The
    // passenger stayed in the car just shooting from there ... if theres a passenger in the car and no driver, we should
    // exit the vehicle and reset the driver"). Only when the original driver is dead/knocked out (a living driver out
    // fighting is native behavior, left alone) and the driver seat is empty (a body in the seat is TickDeadDriver's
    // case). Once per driver loss: the new driver (RemountSeats: Nemesis first, else next escort) - if they're sitting
    // in a passenger seat, everyone in the car gets out and the boarding sequence runs 2.5 s later; if they're on foot,
    // they're sent to the driver seat (60 m) and the passengers stay put.
    private func TickDriverReplacement() {
        let gi: GameInstance = this.GetGameInstance();
        let vehicle: ref<VehicleObject> = this.GetVehicle();
        if !IsDefined(vehicle) || this.VInCrewCar() {
            return;
        }
        if this.CrewDriving() {
            this.m_driverReplaced = false;
            return;
        }
        if this.m_driverSwapAt > 0.0 {
            if this.Now() >= this.m_driverSwapAt {
                this.m_driverSwapAt = 0.0;
                this.RemountCrew("nuevo conductor");
            }
            return;
        }
        if this.m_driverReplaced || this.m_remountPending || VehicleComponent.IsDriverSeatOccupiedByDeadNPC(gi, this.m_vehicleID) {
            return;
        }
        let original: Int32 = this.OriginalDriverIndex();
        if original >= 0 && this.CrewAlive(original) {
            return;
        }
        if !this.AnyCrewMounted() {
            return;
        }
        let seats: array<CName>;
        let driver: Int32 = this.RemountSeats(seats);
        if driver < 0 {
            return;
        }
        this.m_driverReplaced = true;
        let driverNpc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[driver]) as ScriptedPuppet;
        if IsDefined(driverNpc) && IsDefined(GetMountedVehicle(driverNpc)) {
            let out: Int32 = 0;
            let i: Int32 = 0;
            while i < ArraySize(this.m_entityIDs) {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[i]) as ScriptedPuppet;
                if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && IsDefined(GetMountedVehicle(npc)) {
                    let info: MountingInfo = GameInstance.GetMountingFacility(gi).GetMountingInfoSingleWithObjects(npc);
                    let data: ref<MountEventData> = new MountEventData();
                    data.slotName = info.slotId.id;
                    data.mountParentEntityId = this.m_vehicleID;
                    data.isInstant = false;
                    data.ignoreHLS = true;
                    let unmount: ref<AIUnmountCommand> = new AIUnmountCommand();
                    unmount.mountData = data;
                    npc.GetAIControllerComponent().SendCommand(unmount);
                    out += 1;
                }
                i += 1;
            }
            this.m_driverSwapAt = this.Now() + 2.5;
            GRLog("Persecucion: sin conductor y el nuevo conductor esta en otro asiento: se bajan " + IntToString(out) + " y vuelven a subir en 2.5 s");
        } else {
            this.OrderDriver(driver, "sin conductor");
        }
    }

    // Driver killed/knocked out in the seat. First version (RedFalcon: "just call the drive command and let the AI do
    // whatever it does") only re-sent the chase order - tested 2026-12-01: the car rolled to a stop and the passenger
    // just sat there, then climbed back into the passenger seat when V got back in. RedFalcon: "We need to have a
    // passenger to try to take the drivers seat if a driver dies while driving." The body blocks the seat and an AI
    // unmount order does nothing on a corpse, so the body is taken out with the same low-level MountingFacility.Unmount
    // vanilla uses for bodies (VehicleComponent.OnVehicleDumpBody) and moved ~2.5 m beside the car 0.5 s later - not
    // deleted. The empty seat then goes through TickDriverReplacement (new driver swaps in), and the chase order is
    // re-sent once someone's driving (m_needChaseOrder).
    private func TickDeadDriver(player: ref<PlayerPuppet>) {
        let gi: GameInstance = this.GetGameInstance();
        let vehicle: ref<VehicleObject> = this.GetVehicle();
        if this.m_bodyMovePending && this.Now() >= this.m_bodyMoveAt {
            this.m_bodyMovePending = false;
            let body: ref<GameObject> = GameInstance.FindEntityByID(gi, this.m_bodyID) as GameObject;
            if IsDefined(body) && IsDefined(vehicle) && !IsDefined(GetMountedVehicle(body)) {
                let side: Vector4 = Vector4.RotateAxis(this.FlatForward(vehicle), new Vector4(0.0, 0.0, 1.0, 0.0), Pi() / 2.0);
                let spot: Vector4 = vehicle.GetWorldPosition() + side * 2.5;
                let ground: Vector4 = GameInstance.GetNavigationSystem(gi).GetNearestNavmeshPointBelowOnlyHumanNavmesh(spot + new Vector4(0.0, 0.0, 1.0, 0.0), 2.0, 5);
                if !Vector4.IsZero(ground) {
                    spot = ground;
                }
                GameInstance.GetTeleportationFacility(gi).Teleport(body, spot, Vector4.ToRotation(this.FlatForward(vehicle)));
            }
        }
        if this.CrewDriving() {
            this.m_deadDriverHandled = false;
            if this.m_needChaseOrder && IsDefined(vehicle) {
                this.m_needChaseOrder = false;
                // V on foot: no live-target chase order (it gives V's position away) - back to the last sighting.
                if VehicleComponent.IsMountedToVehicle(gi, player) || this.m_vehicleState == 3 {
                    this.SendChaseCommand(vehicle, player);
                    GRLog("Persecucion: hay conductor nuevo al volante, se reanuda la persecucion");
                } else if this.m_footDriveActive {
                    this.SendDriveToLastSeen(vehicle);
                }
            }
            return;
        }
        if !this.m_deadDriverHandled && IsDefined(vehicle) && VehicleComponent.IsDriverSeatOccupiedByDeadNPC(gi, this.m_vehicleID) {
            this.m_deadDriverHandled = true;
            let corpse: ref<GameObject> = VehicleComponent.GetDriverMounted(gi, this.m_vehicleID);
            if IsDefined(corpse) {
                let mf: ref<IMountingFacility> = GameInstance.GetMountingFacility(gi);
                let req: ref<UnmountingRequest> = new UnmountingRequest();
                req.lowLevelMountingInfo = mf.GetMountingInfoSingleWithObjects(corpse);
                mf.Unmount(req);
                this.m_bodyID = corpse.GetEntityID();
                this.m_bodyMovePending = true;
                this.m_bodyMoveAt = this.Now() + 0.5;
                this.m_driverReplaced = false;
                this.m_needChaseOrder = true;
                GRLog("Persecucion: el conductor cayo en el asiento; se saca el cuerpo y otro ocupante toma el volante");
            }
        }
    }

    // Edge trigger for RemountCrew: fires only on the tick V goes from on foot to mounted.
    private func TickCrewRemount(player: ref<PlayerPuppet>) {
        let mounted: Bool = VehicleComponent.IsMountedToVehicle(this.GetGameInstance(), player);
        if mounted && !this.m_playerWasMounted && this.VInCrewCar() {
            GRLog("Persecucion: V tomo el auto de la banda, siguen a pie");
        } else if mounted && !this.m_playerWasMounted {
            this.RemountCrew("V subio a un vehiculo");
        }
        this.m_playerWasMounted = mounted;
        this.TickRemountDriver();
    }

    private func GetVehicle() -> ref<VehicleObject> {
        return GameInstance.FindEntityByID(this.GetGameInstance(), this.m_vehicleID) as VehicleObject;
    }

    // Drive-up ambush car straight at V across open ground (the chase order; the road drive order only follows roads).
    private func SendApproachCommand(vehicle: ref<VehicleObject>, player: ref<PlayerPuppet>) {
        let approach: ref<AIVehicleChaseCommand> = new AIVehicleChaseCommand();
        approach.target = player;
        approach.distanceMin = 8.0;
        approach.distanceMax = 20.0;
        approach.forcedStartSpeed = 10.0;
        approach.ignoreChaseVehiclesLimit = true;
        let approachEvt: ref<AICommandEvent> = new AICommandEvent();
        approachEvt.command = approach;
        vehicle.QueueEvent(approachEvt);
        vehicle.GetAIComponent().SetInitCmd(approach);
    }

    private func SendChaseCommand(vehicle: ref<VehicleObject>, player: ref<PlayerPuppet>, opt startSpeed: Float) {
        if this.VInCrewCar() {
            return;
        }
        let chase: ref<AIVehicleChaseCommand> = new AIVehicleChaseCommand();
        chase.target = player;
        chase.distanceMin = 8.0;
        chase.distanceMax = 20.0;
        chase.forcedStartSpeed = MaxF(15.0, startSpeed); // m/s
        chase.ignoreChaseVehiclesLimit = true;
        chase.boostDrivingStats = true;
        let chaseEvt: ref<AICommandEvent> = new AICommandEvent();
        chaseEvt.command = chase;
        vehicle.QueueEvent(chaseEvt);
        vehicle.GetAIComponent().SetInitCmd(chase);
        this.m_chaseDriverSince = 0.0;
        GRDebugLog(this.GetGameInstance(), "Vehiculo: persiguiendo a V, arranca a " + IntToString(Cast<Int32>(chase.forcedStartSpeed * 3.6)) + " km/h", "Spawner");
    }

    // Drive-up vehicle ambush -> vehicle chase, while the crew is still in the car (see TickVehicle). Same hostility
    // a chase applies when its crew mounts (attitude + CombatHit stim), and if the car is already driving (state 3)
    // its "drive to V" order is replaced by the chase order; in states 1-2, state 2 now sends the chase order itself.
    // From here on every chase rule applies: escape distance, stuck-car handoff, native mount/dismount.
    // Note: an ambush car is spawned alwaysSpawned=false (a chase car is true), so if it streams out the existing
    // "vehicle gone for 3 s" fallback ends the chase as evaded.
    private func ConvertAmbushToChase(player: ref<PlayerPuppet>, vehicle: ref<VehicleObject>, now: Float) {
        this.m_vehicleChaseMode = true;
        this.m_chaseRescued = false;
        this.m_chaseWake = false;
        this.m_chaseRescueTries = 0;
        this.m_playerFarOnFoot = false;
        this.m_ambushCalmSince = 0.0;
        this.m_lastSeenAt = 0.0;
        this.m_footDrivePending = false;
        this.m_footDriveActive = false;
        this.m_vehicleLostSince = 0.0;
        this.m_vehicleStuckSince = 0.0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
            if IsDefined(npc) && IsDefined(npc.GetAttitudeAgent()) && IsDefined(player.GetAttitudeAgent()) {
                npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                StimBroadcasterComponent.SendStimDirectly(player, gamedataStimType.CombatHit, npc);
            }
            i += 1;
        }
        if this.m_vehicleState == 3 && IsDefined(vehicle) {
            this.SendChaseCommand(vehicle, player);
        }
        GRLog("Vehiculo: V subio a un vehiculo antes de que bajaran, la emboscada pasa a persecucion (estado " + IntToString(this.m_vehicleState) + ")");
        this.m_playerWasMounted = true;
        this.RemountCrew("la emboscada pasa a persecucion", this.m_vehicleState == 4 ? 40.0 : 10.0);
    }

    private func TickVehicle(player: ref<PlayerPuppet>, now: Float) {
        let vehicle: ref<VehicleObject> = this.GetVehicle();
        let elapsed: Float = now - this.m_vehicleStateTime;
        // 2026-12-11 (Badlands: lane / open-field test cars vanished 7-8 s after spawning): first 12 s of a lane test car.
        if now < this.m_devCarWatchUntil && now - this.m_devCarLastLog >= 1.0 {
            this.m_devCarLastLog = now;
            if IsDefined(vehicle) {
                let vp: Vector4 = vehicle.GetWorldPosition();
                GRDebugLog(this.GetGameInstance(), "Prueba carril: auto a " + FloatToStringPrec(vp.Z - this.m_devCarSpawn.Z, 1) + " m de altura vs aparicion, movido "
                    + IntToString(Cast<Int32>(Vector4.Distance2D(vp, this.m_devCarSpawn))) + " m, a " + IntToString(Cast<Int32>(Vector4.Distance2D(vp, player.GetWorldPosition()))) + " m de V", "Spawner");
            } else {
                GRDebugLog(this.GetGameInstance(), "Prueba carril: el auto NO existe (estado " + IntToString(this.m_vehicleState) + ")", "Spawner");
            }
        }
        // 2026-11-24: found by the user driving off after killing a chase-mode Nemesis mid-fight - nothing
        // else ever moves m_vehicleState out of the 1-3 range once chase mode stopped scripting its own
        // dismount (native AI handles getting in/out now, see above), so Tick()'s normal
        // ambush-calm/180s-timeout end-of-encounter logic - which only runs once vehicle state is outside
        // 1-3 - never got a chance to fire, leaving m_ambushActive stuck true indefinitely. Once every
        // tracked occupant is dead/neutralized, hand off to that normal logic instead of staying wedged
        // here forever.
        // 2026-11-24: this used to be gated behind `ArraySize(this.m_entityIDs) > 0`, which seemed like a
        // reasonable "nothing to check" guard but was actually the opposite of correct - a confirmed kill
        // (not just a knockout) gets the corpse entity fully deleted, which empties m_entityIDs entirely
        // via the existing Deleted-event cleanup, and an empty array is the single clearest case of
        // "everyone's neutralized" there is. The guard was skipping right past the fix for exactly that
        // case. Scoped to state >= 2 (mounted/driving) rather than running from state 1 too - right after
        // spawning, an occupant legitimately isn't defined *yet* (still streaming in, same thing state 1's
        // own "ready" check below already waits out), not because they're gone; without this it could
        // misread "not loaded yet" as "neutralized" and end the encounter before it even properly starts.
        if this.m_vehicleState >= 2 {
            let allNeutralized: Bool = true;
            let n: Int32 = 0;
            while n < ArraySize(this.m_entityIDs) {
                let occupant: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[n]) as ScriptedPuppet;
                // 2026-11-24, user's hunch confirmed in game (a chase ended with "survives the encounter"
                // after ~30s with no kill, no evade message, no History entry, during a high-speed pursuit
                // where V never got out): `IsDefined(occupant)` can blip false for a tick purely from
                // distance/occlusion streaming, exactly the same false signal already fixed for the
                // vehicle itself above. The old `IsDefined(occupant) && !IsNeutralized(occupant)` treated
                // that blip as "neutralized" (nothing flips allNeutralized false), ending the whole
                // encounter on a perfectly healthy, still-chasing Nemesis. A real confirmed kill instead
                // fully removes the id from m_entityIDs via the existing Deleted-event cleanup - so if an
                // id is still in this array at all, an undefined occupant here can only be a streaming
                // blip, never a true death, and must be treated as "still active", not "neutralized".
                if !IsDefined(occupant) || !GRDetection.IsNeutralized(occupant) {
                    allNeutralized = false;
                }
                n += 1;
            }
            if allNeutralized {
                // 2026-11-24: switching m_vehicleState to 4 alone wasn't enough - confirmed in game it
                // still said "ambush active" a full minute later. Tick()'s normal combat-calm logic relies
                // on m_ambushSawCombat, which only ever gets set in the non-vehicle branch of Tick() (the
                // one that's skipped via an early return the whole time m_vehicleState is 1-3) - so it was
                // always false here, leaving nothing but the 180s absolute timeout to fall back on. End the
                // encounter directly instead of handing off to logic that can't actually fire yet.
                GRDebugLog(this.GetGameInstance(), "Vehiculo: todos los ocupantes neutralizados, se termina la emboscada", "Spawner");
                this.EndEncounter("Fin de persecucion");
                return;
            }
        }
        // 2026-12-01 (RedFalcon: "on the vehicle ambush, if V ends up in a vehicle before they get out, it should turn
        // into a chase"). States 1-3 of a drive-up ambush = crew still in the car (StartVehicleFight moves to 4).
        if !this.m_vehicleChaseMode && StrLen(this.m_devDriveGang) == 0 && VehicleComponent.IsMountedToVehicle(this.GetGameInstance(), player) {
            this.ConvertAmbushToChase(player, vehicle, now);
        }
        if this.m_vehicleState == 1 {
            let ready: Bool = IsDefined(vehicle);
            let i: Int32 = 0;
            while i < ArraySize(this.m_entityIDs) {
                if !IsDefined(GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet) {
                    ready = false;
                }
                i += 1;
            }
            if ready {
                let seat: Int32 = 0;
                while seat < ArraySize(this.m_entityIDs) {
                    let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[seat]) as ScriptedPuppet;
                    let mount: ref<AIMountCommand> = new AIMountCommand();
                    mount.mountData = this.MountData(seat);
                    npc.GetAIControllerComponent().SendCommand(mount);
                    // Chase mode skips the drive-up-then-dismount flow entirely, so there's no later
                    // point where hostility would normally get applied (StartVehicleFight) - set it here,
                    // right as they're mounting, so they're already aggressive once the chase starts.
                    // 2026-11-24: attitude alone wasn't enough - confirmed in game they didn't spawn in
                    // actually aggressive. Every other hostile-attitude call in this file also sends a
                    // CombatHit stim in the same breath (see StartVehicleFight/MakeHostile and the normal
                    // on-foot ambush spawn handler) - that stim is what actually triggers the AI's "aware
                    // of a threat, engage" perception; the attitude flag alone only governs who's hostile
                    // to whom, not immediate behavior.
                    if this.m_vehicleChaseMode && IsDefined(npc.GetAttitudeAgent()) && IsDefined(player.GetAttitudeAgent()) {
                        npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                        StimBroadcasterComponent.SendStimDirectly(player, gamedataStimType.CombatHit, npc);
                    }
                    seat += 1;
                }
                GRDebugLog(this.GetGameInstance(), "Vehiculo: montando " + IntToString(ArraySize(this.m_entityIDs)) + " NPC", "Spawner");
                this.SetVehicleState(2, now);
            } else {
                if elapsed > 15.0 {
                    GRDebugLog(this.GetGameInstance(), "Vehiculo: no cargo a tiempo, se bajan a pie", "Spawner");
                    this.StartVehicleFight(player, now);
                }
            }
        } else {
            // a chase waits up to 1 s more for the crew to be seated, so the car can be moved up with everyone in it
            if this.m_vehicleState == 2 && elapsed > 2.0 && (!this.m_vehicleChaseMode || elapsed > 3.0 || this.ChaseCrewSeated()) {
                if IsDefined(vehicle) {
                    if this.m_vehicleChaseMode {
                        this.ChaseCloseUp(vehicle, player);
                        // starts at V's speed (RedFalcon: "can you try to start it matching my current speed?")
                        let vCar: ref<VehicleObject> = GetMountedVehicle(player) as VehicleObject;
                        let vSpeed: Float = 0.0;
                        if IsDefined(vCar) {
                            let vel: Vector4 = vCar.GetLinearVelocity();
                            vSpeed = Vector4.Length(vel);
                        }
                        this.SendChaseCommand(vehicle, player, vSpeed);
                    } else if this.m_vehicleOffRoad && StrLen(this.m_devDriveGang) == 0 {
                        // 2026-12-11 (RedFalcon, Badlands: "the car spawn did not work this time"): from an open-field spot
                        // the road-following drive order headed for the nearest road, away from V (69 -> 139 m in 10 s),
                        // and the car unloaded. Chase cars follow V off-road fine, so the drive in uses the chase order;
                        // it stays a normal ambush (crew out within 20 m of V, as below).
                        this.SendApproachCommand(vehicle, player);
                        GRDebugLog(this.GetGameInstance(), "Vehiculo: campo abierto, va directo hacia V (orden de persecucion, sin carretera)", "Spawner");
                    } else {
                        let drive: ref<AIVehicleDriveToPointAutonomousCommand> = new AIVehicleDriveToPointAutonomousCommand();
                        let devHome: Bool = StrLen(this.m_devDriveGang) > 0;
                        drive.targetPosition = Vector4.Vector4To3(devHome ? this.m_devDriveDest : player.GetWorldPosition());
                        if devHome {
                            // Gang crews are hostile to V by faction: seeing V, the driver's combat AI swerved at V.
                            let crew: Int32 = 0;
                            while crew < ArraySize(this.m_entityIDs) {
                                let member: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[crew]) as ScriptedPuppet;
                                if IsDefined(member) && IsDefined(member.GetAttitudeAgent()) && IsDefined(player.GetAttitudeAgent()) {
                                    member.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Neutral);
                                }
                                crew += 1;
                            }
                            this.m_devDriveResent = 0;
                            this.m_devDriveStart = now;
                            this.m_devDriveLastLog = now;
                            this.m_devDriveLastPos = vehicle.GetWorldPosition();
                            this.m_devDriveStillSince = 0.0;
                            GRDebugLog(this.GetGameInstance(), "Prueba conducir: hacia la guarida " + this.m_devDriveGang + " a "
                                + IntToString(Cast<Int32>(Vector4.Distance2D(vehicle.GetWorldPosition(), this.m_devDriveDest))) + " m", "Spawner");
                        }
                        drive.minimumDistanceToTarget = 10.0;
                        drive.maxSpeed = 40.0;
                        drive.minSpeed = 10.0;
                        drive.clearTrafficOnPath = true;
                        drive.driveDownTheRoadIndefinitely = false;
                        drive.needDriver = true;
                        let evt: ref<AICommandEvent> = new AICommandEvent();
                        evt.command = drive;
                        vehicle.QueueEvent(evt);
                        vehicle.GetAIComponent().SetInitCmd(drive);
                        GRDebugLog(this.GetGameInstance(), "Vehiculo: conduciendo hacia V", "Spawner");
                    }
                }
                this.SetVehicleState(3, now);
            } else {
                // 2026-11-24: chase mode never dismounts on approach/elapsed/combat like the drive-up
                // ambush does below, nor on V dismounting their own vehicle - tried an explicit check for
                // that (V no longer mounted -> stop and get out) but confirmed in game the native AI
                // combat/vehicle behavior already handles getting in and out correctly entirely on its
                // own, with zero scripting from us. The explicit check was not just redundant but
                // conflicting with that - removed instead of left in, per the user's own test.
                if this.m_vehicleState == 3 {
                    if this.m_vehicleChaseMode {
                        if this.TickChaseCalm(player, now) {
                            return;
                        }
                        this.TickCrewRemount(player);
                        this.TickOnFootPursuit(player);
                        this.TickDeadDriver(player);
                        this.TickDriverReplacement();
                        this.TickSeatSwap();
                        // 2026-11-24, user's hunch after seeing the car vanish fast: the native AI that
                        // already handles mount/dismount on its own (confirmed earlier this session) might
                        // be getting the occupants OUT of the chase car to fight V on foot nearby - in
                        // which case the car can end up empty and get cleaned up/unloaded quickly, which
                        // would previously have been misread by the check below as "V outran them" even
                        // though the Nemesis is still right there, very much not evaded, just on foot now.
                        // Checked every tick: if every tracked occupant has left the vehicle, hand off to
                        // the normal on-foot combat state instead of touching the evade logic at all - same
                        // transition StartVehicleFight() does for the ordinary drive-up ambush, just
                        // without re-sending an unmount command (they're already out) or re-applying
                        // hostility (already hostile since they mounted, see the stim fix above).
                        // 2026-11-24, user's hunch confirmed in game (saw this handoff fire while far away
                        // from the chase, not from an up-close dismount): if the car ITSELF streams out
                        // from distance, the mount relationship can get severed right along with it - a
                        // genuine "got out to fight on foot" and "car just unloaded because V drove far
                        // away" look identical to GetMountedVehicle() alone. Only trust a "not mounted"
                        // reading when the occupant is still actually loaded to check in the first place;
                        // an undefined occupant (same streaming blip already handled elsewhere in this
                        // function) must NOT count as evidence of a real dismount, or this misfires exactly
                        // like the old vehicle-evade check used to.
                        let anyMounted: Bool = false;
                        let m: Int32 = 0;
                        while m < ArraySize(this.m_entityIDs) {
                            let occupant: ref<GameObject> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[m]) as GameObject;
                            if !IsDefined(occupant) || IsDefined(GetMountedVehicle(occupant)) {
                                anyMounted = true;
                            }
                            m += 1;
                        }
                        if !anyMounted && ArraySize(this.m_entityIDs) > 0 {
                            GRDebugLog(this.GetGameInstance(), "Vehiculo: los ocupantes se bajaron por su cuenta, pasando a combate a pie", "Spawner");
                            this.SetVehicleState(4, now);
                            this.m_ambushStart = now;
                            this.m_stuckChecked = false;
                            return;
                        }
                        let dist: Float = IsDefined(vehicle) ? Vector4.Distance(vehicle.GetWorldPosition(), player.GetWorldPosition()) : -1.0;
                        // 2026-11-24, user's call: on-screen diagnostic so the evade/stuck logic below can
                        // be watched live in game (defined?, distance, how long it's been lost, elapsed
                        // since state 3 started, anyone still mounted) - throttled to once a second so it
                        // doesn't flood the overlay.
                        if now - this.m_vehicleDebugAt > 1.0 {
                            this.m_vehicleDebugAt = now;
                            GRDebugLog(this.GetGameInstance(), "Persecucion debug: definido=" + ToString(IsDefined(vehicle)) + " dist=" + FloatToString(dist) + " perdido_desde=" + FloatToString(this.m_vehicleLostSince) + " transcurrido=" + FloatToString(elapsed) + " montado=" + ToString(anyMounted)
                                + (IsDefined(vehicle) ? " | " + this.ChaseCarHeight(vehicle) : ""), "Spawner");
                        }
                        // 2026-11-24, user's call: if V outruns the chase car, give up and despawn it
                        // cleanly instead of leaving it active forever, with a dedicated "evaded" message
                        // (see EvadeVehicleChase()). Originally a literal 600m distance check, but found in
                        // game it never fired - the vehicle entity itself gets streamed out/unloaded by the
                        // engine's own distance culling well before 600m, so `IsDefined(vehicle)` was
                        // already false long before a distance reading could ever happen - simplified at
                        // the time to just "is the vehicle gone at all", with a 3-second debounce added
                        // after that alone proved too eager (a single undefined tick can be an ordinary
                        // streaming/occlusion blip, not a real despawn, confirmed by seeing it fire with V
                        // "almost on top of" the car).
                        // 2026-11-24, user's call: traced the real root cause instead of keeping to guess
                        // around it - the chase vehicle was spawned with `alwaysSpawned = false`, the same
                        // "disposable ambient content" flag ordinary street traffic uses, so the engine was
                        // always free to discard it the moment it wasn't relevant (confirmed by GRTraffic's
                        // own constant attach/detach churn) - script has no way to tell "briefly occluded"
                        // from "already recycled" once that happens. Now spawned with `alwaysSpawned =
                        // true` instead (see StartVehicleChase), so the vehicle stays genuinely loaded
                        // regardless of distance/view, and a real distance reading (not vehicle-existence)
                        // is the primary "V outran them" signal again, same idea as the original 600m check
                        // but actually able to fire now that the vehicle isn't disappearing out from under
                        // it. The old "!IsDefined + 3s debounce" logic stays as a safety net underneath, in
                        // case the vehicle is ever lost for some other reason (destroyed, a crash, etc.).
                        // Threshold is now the user-configurable "Vehicle Chase Escape Distance" setting
                        // (settings.vehicleChaseEvadeDistance, 100-2000m, default 300m) instead of a fixed
                        // 600m, per the user's request.
                        if IsDefined(vehicle) {
                            this.m_vehicleLostSince = 0.0;
                            let settings: ref<GRSettings> = GRSettings.Get(this.GetGameInstance());
                            let evadeDistance: Float = Cast<Float>(IsDefined(settings) ? settings.vehicleChaseEvadeDistance : 300);
                            if dist > evadeDistance {
                                this.EvadeVehicleChase();
                                return;
                            }
                        } else {
                            if this.m_vehicleLostSince == 0.0 {
                                this.m_vehicleLostSince = now;
                            } else {
                                if now - this.m_vehicleLostSince > 3.0 {
                                    this.EvadeVehicleChase();
                                    return;
                                }
                            }
                        }
                        // 2026-11-24, user's call after a real in-game crash (occupants alive, still by
                        // the wrecked car): a car that can't move anymore trips none of the OTHER end
                        // conditions - not neutralized (alive), not dismounted (still mounted/by the car),
                        // not evaded (V can easily still be right there, within the escape distance). Runs
                        // AFTER the distance-evade check above, deliberately - per the user's own design
                        // call: if V just keeps driving away, the escape-distance check should be the one
                        // that ends it (a clean "evaded"), not this. This only matters for the case where V
                        // stays close/turns back - track how far the car has moved since the last check,
                        // and if it's gone basically nowhere for 10 seconds straight while still loaded and
                        // still within escape distance, treat it the same as a dismount: give up on the
                        // vehicle phase and hand off to normal combat (not an outright end - the fight can
                        // still resume normally if V comes back), since at that point it's functionally no
                        // different from an ordinary on-foot fight next to a dead car.
                        if IsDefined(vehicle) {
                            this.TickChaseFrozen(vehicle, player, now);
                            let vPosNow: Vector4 = vehicle.GetWorldPosition();
                            if this.m_vehicleStuckSince == 0.0 || Vector4.Distance(vPosNow, this.m_vehicleLastPos) > 3.0 {
                                this.m_vehicleStuckSince = now;
                                this.m_vehicleLastPos = vPosNow;
                            } else {
                                if now - this.m_vehicleStuckSince > 10.0 {
                                    GRDebugLog(this.GetGameInstance(), "Vehiculo: parece destrozado/atascado, pasando a combate a pie", "Spawner");
                                    this.SetVehicleState(4, now);
                                    this.m_ambushStart = now;
                                    this.m_stuckChecked = false;
                                    return;
                                }
                            }
                        }
                    } else {
                        if StrLen(this.m_devDriveGang) > 0 {
                            this.TickDevDriveHome(vehicle, player, now);
                            return;
                        }
                        // 2026-12-11 (RedFalcon, #423 passed at 29 m: "so it should stop a little sooner"): the check runs
                        // once a second, so the stop distance grows with speed: 20 m + 1.5 s of travel (~36 m at 11 m/s).
                        // Capped at 35 m (#476, 20:56: the chase-order start at ~23 m/s gave 54 m, crew out 1 s in, ~50 m away).
                        let stopAt: Float = IsDefined(vehicle) ? MinF(35.0, 20.0 + 1.5 * AbsF(vehicle.GetCurrentSpeed())) : 20.0;
                        let close: Bool = IsDefined(vehicle) && Vector4.Distance(vehicle.GetWorldPosition(), player.GetWorldPosition()) < stopAt;
                        // 2026-12-11 (RedFalcon, lane car #271: "went on the road ... but then just rolled past and
                        // stopped"): closest pass was 21 m at ~11 m/s with a once-a-second check, then the road drive
                        // stopped at the road point nearest V and the crew sat until the 35 s limit. Also get out when the
                        // car passed V (came within 35 m, now 8+ m further than its closest) or stopped 2 s within 60 m.
                        let passed: Bool = false;
                        let stoppedNear: Bool = false;
                        let stuckFar: Bool = false;
                        let carDist: Float = -1.0;
                        if IsDefined(vehicle) {
                            let vpos: Vector4 = vehicle.GetWorldPosition();
                            // Flat distance: 2026-12-11 (#493, "seems they still drove past") the road climbed a hill, 69 m flat
                            // from V but over 70 m in 3D with 18 m of height, so the switch never fired.
                            let vdist: Float = Vector4.Distance2D(vpos, player.GetWorldPosition());
                            let badlands: Bool = this.IsInBadlands();
                            // 2026-12-11 (RedFalcon: "i think it should allow offroad when close when in the badlands"): a
                            // road-driving car within 90 m (flat) of V in the Badlands switches to the off-road approach.
                            if !this.m_vehicleOffRoad && vdist < 90.0 && badlands {
                                this.m_vehicleOffRoad = true;
                                this.m_approachNearest = 9999.0;
                                this.m_approachStillSince = 0.0;
                                this.SendApproachCommand(vehicle, player);
                                GRDebugLog(this.GetGameInstance(), "Vehiculo: Badlands, a " + IntToString(Cast<Int32>(vdist)) + " m de V deja la carretera y va directo (orden de persecucion)", "Spawner");
                            }
                            if vdist < this.m_approachNearest {
                                this.m_approachNearest = vdist;
                            }
                            passed = this.m_approachNearest < 35.0 && vdist > this.m_approachNearest + 8.0;
                            if Vector4.Distance2D(vpos, this.m_approachLastPos) < 0.5 {
                                if this.m_approachStillSince <= 0.0 {
                                    this.m_approachStillSince = now;
                                }
                            } else {
                                this.m_approachStillSince = 0.0;
                            }
                            this.m_approachLastPos = vpos;
                            // Badlands roads can end up far from V (#493 stopped 95 m out); the city keeps 60 m (red lights).
                            stoppedNear = elapsed > 4.0 && vdist < (badlands ? 120.0 : 60.0) && this.m_approachStillSince > 0.0 && now - this.m_approachStillSince >= 2.0;
                            // 2026-12-11 (RedFalcon, Gauge III #495 stuck 86 m out until the 35 s limit: "30s is a long time.
                            // it should be quick"): a car that hasn't moved for 8 s gets the crew out at any distance.
                            stuckFar = !stoppedNear && elapsed > 4.0 && this.m_approachStillSince > 0.0 && now - this.m_approachStillSince >= 8.0;
                            carDist = vdist;
                        }
                        // 2026-12-11 (RedFalcon: "it looked like they tried to get in their car but stayed on foot"): on a re-drive
                        // (TickAmbushCarReturn) V's combat flag got them out 1 s after boarding, 92-100 m from V.
                        let combatOut: Bool = player.IsInCombat() && !this.m_carReturnDrive;
                        if close || passed || stoppedNear || stuckFar || !IsDefined(vehicle) || elapsed > 35.0 || combatOut {
                            GRDebugLog(this.GetGameInstance(), "Vehiculo: se bajan (cerca=" + ToString(close) + " a < " + IntToString(Cast<Int32>(stopAt)) + " m, " + FloatToString(elapsed) + " s"
                                + (combatOut ? ", V en combate" : "") + (this.m_carReturnDrive ? ", tras volver al auto" : "")
                                + (passed ? ", paso de largo (lo mas cerca " + IntToString(Cast<Int32>(this.m_approachNearest)) + " m)" : "")
                                + (stoppedNear ? ", parado cerca de V" : "") + (stuckFar ? ", atascado 8 s" : "")
                                + (carDist >= 0.0 ? ", auto a " + IntToString(Cast<Int32>(carDist)) + " m de V" : "") + ")", "Spawner");
                            this.m_vehicleDismountFar = !close && !passed && !stoppedNear;
                            this.m_vehicleDismountFarSince = now;
                            this.StartVehicleFight(player, now);
                        }
                    }
                }
            }
        }
    }

    // 2026-12-11 (RedFalcon: "if V gets far enough away, even on foot, car ambushes should get back in their car to
    // give chase"; agreed: 60 m to trigger, 40 m to board). A drive-up car ambush after the crew got out (state 4): when
    // V, on foot, goes from within 60 m to more than 60 m from the nearest crew member and someone saw V in the last 5 s,
    // crew within 40 m of the car board (passengers first, then the driver; RemountCrew), the car drives to where V was
    // last seen (Badlands off-road: straight at V) and the normal drive-up rules (state 3) get them out near V again.
    // Unseen V -> they keep searching on foot. V in a vehicle -> the ambush becomes a chase (ConvertAmbushToChase).
    // Returns true while boarding (the normal on-foot ambush tick is skipped then).
    private func TickAmbushCarReturn(player: ref<PlayerPuppet>, now: Float) -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        let vehicle: ref<VehicleObject> = this.GetVehicle();
        if !IsDefined(vehicle) || vehicle.IsDestroyed() {
            this.m_carReturnState = 0;
            return false;
        }
        this.TickCrewSighting(player);
        if VehicleComponent.IsMountedToVehicle(gi, player) {
            this.m_carReturnState = 0;
            this.ConvertAmbushToChase(player, vehicle, now);
            return true;
        }
        if this.m_carReturnState == 1 {
            this.TickRemountDriver();
            if this.CrewDriving() {
                this.m_carReturnState = 0;
                this.m_approachNearest = 9999.0;
                this.m_approachStillSince = 0.0;
                this.m_approachLastPos = vehicle.GetWorldPosition();
                if this.m_vehicleOffRoad {
                    this.SendApproachCommand(vehicle, player);
                } else {
                    let drive: ref<AIVehicleDriveToPointAutonomousCommand> = new AIVehicleDriveToPointAutonomousCommand();
                    drive.targetPosition = Vector4.Vector4To3(this.m_lastSeenPos);
                    drive.minimumDistanceToTarget = 10.0;
                    drive.maxSpeed = 40.0;
                    drive.minSpeed = 10.0;
                    drive.clearTrafficOnPath = true;
                    drive.driveDownTheRoadIndefinitely = false;
                    drive.needDriver = true;
                    let evt: ref<AICommandEvent> = new AICommandEvent();
                    evt.command = drive;
                    vehicle.QueueEvent(evt);
                    vehicle.GetAIComponent().SetInitCmd(drive);
                }
                GRDebugLog(gi, "Vehiculo: de vuelta al auto, conducen hacia donde vieron a V (a " + IntToString(Cast<Int32>(Vector4.Distance2D(vehicle.GetWorldPosition(), this.m_lastSeenPos)))
                    + " m)" + (this.m_vehicleOffRoad ? ", campo abierto: directo a V" : ""), "Spawner");
                this.m_carReturnDrive = true;
                this.SetVehicleState(3, now);
                return true;
            }
            if now - this.m_carReturnAt > 20.0 {
                GRDebugLog(gi, "Vehiculo: nadie tomo el volante en 20 s, siguen a pie", "Spawner");
                this.m_carReturnState = 0;
                this.StartVehicleFight(player, now);
                return false;
            }
            return true;
        }
        // Nearest living crew member to V, and whether anyone alive is within 40 m of the car.
        let carPos: Vector4 = vehicle.GetWorldPosition();
        let vPos: Vector4 = player.GetWorldPosition();
        let nearest: Float = -1.0;
        let nearCar: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[i]) as ScriptedPuppet;
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) {
                let d: Float = Vector4.Distance2D(npc.GetWorldPosition(), vPos);
                if nearest < 0.0 || d < nearest {
                    nearest = d;
                }
                if Vector4.Distance(npc.GetWorldPosition(), carPos) <= 40.0 {
                    nearCar += 1;
                }
            }
            i += 1;
        }
        let far: Bool = nearest > 60.0;
        if far && !this.m_carReturnFar {
            if this.m_lastSeenAt > 0.0 && this.Now() - this.m_lastSeenAt <= 5.0 && nearCar > 0 {
                this.RemountCrew("V a pie a " + IntToString(Cast<Int32>(nearest)) + " m del grupo, visto hace "
                    + FloatToStringPrec(this.Now() - this.m_lastSeenAt, 1) + " s", 40.0);
                this.m_carReturnState = 1;
                this.m_carReturnAt = now;
                GRDebugLog(gi, "Vehiculo: V a " + IntToString(Cast<Int32>(nearest)) + " m del grupo, " + IntToString(nearCar)
                    + " vuelven al auto (a menos de 40 m)", "Spawner");
            } else {
                GRDebugLog(gi, "Vehiculo: V a " + IntToString(Cast<Int32>(nearest)) + " m del grupo, siguen a pie ("
                    + (nearCar == 0 ? "nadie a menos de 40 m del auto" : "nadie vio a V en 5 s") + ")", "Spawner");
            }
        }
        this.m_carReturnFar = far;
        return this.m_carReturnState == 1;
    }

    // 2026-11-24, user's explicit design call ("I want it to stay open until I either drive the 300m from
    // the car or kill/finish him" - "just for vehicle ambushes, they are a special case"): once a chase
    // hands off to on-foot combat (dismount or stuck-vehicle), it should have NO arbitrary time limit at
    // all, unlike every other ambush type - only ending when V either gets away (the same escape-distance
    // idea the in-vehicle chase itself uses) or the Nemesis is actually neutralized.
    private func TickVehicleChaseAfterDismount(player: ref<PlayerPuppet>, now: Float) {
        this.ProvokeIdle(player, now);
        let gi: GameInstance = this.GetGameInstance();
        // 2026-12-01: V got back in a vehicle -> one remount order; once anyone is back in the car while V is still
        // in a vehicle, return to the in-vehicle chase (state 3) and re-issue the chase order.
        if this.TickChaseCalm(player, now) {
            return;
        }
        this.TickCrewSighting(player);
        this.TickCrewRemount(player);
        this.TickOnFootPursuit(player);
        this.TickDriverReplacement();
        this.TickSeatSwap();
        this.TickFootDrive();
        let chaseCar: ref<VehicleObject> = this.GetVehicle();
        // 2026-12-01: only a V in a vehicle gets the (live-target) chase order back; V on foot is TickFootDrive's job.
        let resumeChase: Bool = VehicleComponent.IsMountedToVehicle(gi, player);
        if IsDefined(chaseCar) && resumeChase && this.CrewDriving() {
            this.m_footDrivePending = false;
            this.m_footDriveActive = false;
            GRLog("Persecucion: hay conductor de nuevo con V en un vehiculo, se retoma la persecucion");
            this.SetVehicleState(3, now);
            this.m_vehicleLostSince = 0.0;
            this.m_vehicleStuckSince = 0.0;
            this.SendChaseCommand(chaseCar, player);
            return;
        }
        let allNeutralized: Bool = true;
        let n: Int32 = 0;
        while n < ArraySize(this.m_entityIDs) {
            let occupant: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[n]) as ScriptedPuppet;
            if !IsDefined(occupant) || !GRDetection.IsNeutralized(occupant) {
                allNeutralized = false;
            }
            n += 1;
        }
        if allNeutralized {
            GRDebugLog(gi, "Persecucion: todos los ocupantes neutralizados tras bajarse, fin de encuentro", "Spawner");
            this.EndEncounter("Fin de persecucion (a pie)");
            return;
        }
        // Anchor the escape-distance check to the actual chase car if it still exists (the clearest "how
        // far from where this started" reference); if it's gone (destroyed in the crash, or simply
        // unloaded), fall back to the Nemesis's own current position instead, so the chase can still
        // conclude properly even without a car left to measure from.
        let anchor: Vector4;
        let haveAnchor: Bool = false;
        let vehicle: ref<VehicleObject> = this.GetVehicle();
        if this.VInCrewCar() {
            // V drives their car: measured from the nearest living crew member, or where they last were if unloaded.
            let nearest: Float = -1.0;
            for id in this.m_entityIDs {
                let member: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, id) as ScriptedPuppet;
                if IsDefined(member) && !GRDetection.IsNeutralized(member) {
                    let memberPos: Vector4 = member.GetWorldPosition();
                    let d: Float = Vector4.Distance(memberPos, player.GetWorldPosition());
                    if nearest < 0.0 || d < nearest {
                        nearest = d;
                        this.m_crewLastPos = memberPos;
                    }
                }
            }
            anchor = this.m_crewLastPos;
            haveAnchor = !Vector4.IsZero(anchor);
        } else if IsDefined(vehicle) {
            anchor = vehicle.GetWorldPosition();
            haveAnchor = true;
        } else {
            let ni: Int32 = 0;
            while ni < ArraySize(this.m_nemesisIDs) {
                if this.m_nemesisIDs[ni] > 0 {
                    let nemesisNpc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[ni]) as ScriptedPuppet;
                    if IsDefined(nemesisNpc) {
                        anchor = nemesisNpc.GetWorldPosition();
                        haveAnchor = true;
                    }
                }
                ni += 1;
            }
        }
        if haveAnchor {
            let settings: ref<GRSettings> = GRSettings.Get(gi);
            let evadeDistance: Float = Cast<Float>(IsDefined(settings) ? settings.vehicleChaseEvadeDistance : 300);
            if Vector4.Distance(anchor, player.GetWorldPosition()) > evadeDistance {
                this.EvadeVehicleChase();
                return;
            }
        }
        // Deliberately no calm/stuck/180s timeout check here at all - stays open until one of the above
        // conditions fires, per the user's explicit request.
    }

    // 2026-11-24, user's call: ends a vehicle chase immediately (not the usual lazy "leftover, despawn
    // once V stops seeing them" flow - at 600m away V is nowhere near seeing them anyway) and queues the
    // nemesis id so Lua's periodic poll can fire the "evaded" message with their name/gang.
    private func EvadeVehicleChase() {
        if ArraySize(this.m_nemesisIDs) > 0 && ArraySize(this.m_entityIDs) > 0 {
            if this.NemesisSawV(this.m_entityIDs[0]) {
                ArrayPush(this.m_vehicleEvadedIds, this.m_nemesisIDs[0]);
                ArrayPush(this.m_vehicleEvadedKeys, "GR-MsgEvaded");
            } else {
                this.MarkCalledOff(this.m_entityIDs[0], this.m_nemesisIDs[0], "Persecucion evadida");
            }
        }
        let des: ref<DynamicEntitySystem> = GameInstance.GetDynamicEntitySystem();
        for id in this.m_entityIDs {
            des.DeleteEntity(id);
        }
        if this.VInCrewCar() {
            this.AddLeftover(this.m_vehicleID, 0, "");
        } else if EntityID.IsDefined(this.m_vehicleID) {
            des.DeleteEntity(this.m_vehicleID);
        }
        GRDebugLog(this.GetGameInstance(), "Persecucion: se evade la persecucion y se despawnea", "Spawner");
        this.ResetEncounter();
    }

    public func GetVehicleEvadedCount() -> Int32 {
        return ArraySize(this.m_vehicleEvadedIds);
    }

    public func GetVehicleEvadedId(index: Int32) -> Int32 {
        return this.m_vehicleEvadedIds[index];
    }

    public func GetVehicleEvadedKey(index: Int32) -> String {
        if index < ArraySize(this.m_vehicleEvadedKeys) {
            return this.m_vehicleEvadedKeys[index];
        }
        return "GR-MsgEvaded";
    }

    public func ClearVehicleEvadedIds() {
        ArrayClear(this.m_vehicleEvadedIds);
        ArrayClear(this.m_vehicleEvadedKeys);
    }

    // 2026-12-07: true if this crew member was natively aware of V (tracked + visible) during the current encounter.
    public func SawVThisEncounter(id: EntityID) -> Bool {
        for seen in this.m_sawVIds {
            if seen == id {
                return true;
            }
        }
        return false;
    }

    // 2026-12-07: a real hit with damage between V and a crew member, either direction (Traits.reds OnHit wrap),
    // counts as having seen V.
    public func RecordSawV(id: EntityID) {
        if !this.m_ambushActive || this.m_strongholdMode {
            return;
        }
        if this.SawVThisEncounter(id) {
            this.m_lostVSeenAt = this.Now();
            return;
        }
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            if this.m_entityIDs[i] == id {
                ArrayPush(this.m_sawVIds, id);
                if i < ArraySize(this.m_nemesisIDs) && this.m_nemesisIDs[i] > 0 {
                    GRDebugLog(this.GetGameInstance(), "Encuentro: Nemesis #" + IntToString(this.m_nemesisIDs[i]) + " vio a V (golpe)", "Spawner");
                }
                return;
            }
            i += 1;
        }
    }

    // 2026-12-07: saw V this encounter, or the Detection candidate's sticky wasAware.
    // 2026-12-11: every living, loaded Nemesis of this encounter walks 60 m away from V (5-minute cap, V watching).
    private func SendNemesesAway(player: ref<PlayerPuppet>) {
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            if i < ArraySize(this.m_nemesisIDs) && this.m_nemesisIDs[i] > 0 {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
                if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && !this.SendHome(npc, player) {
                    this.SendAway(npc, player);
                }
            }
            i += 1;
        }
    }

    // 2026-12-11 (RedFalcon: "would it be taxing to have him path to his stronghold?"; dev walk test the same day: a
    // far walk order routes around obstacles but stops after ~150 m - re-sent every 8 s it keeps going). Walks him toward
    // his gang's stronghold, neutral to V. False (caller falls back to SendAway) with no stronghold, or when home lies
    // back past V (more than 90 deg off "away from V").
    private func SendHome(npc: ref<ScriptedPuppet>, player: ref<PlayerPuppet>) -> Bool {
        let puppet: ref<NPCPuppet> = npc as NPCPuppet;
        let sh: ref<GRStronghold> = GRStronghold.Get(this.GetGameInstance());
        if !IsDefined(puppet) || !IsDefined(sh) {
            return false;
        }
        let home: Vector4 = sh.GetGangSitePosition(GRDetection.GetGang(npc));
        if Vector4.IsZero(home) {
            return false;
        }
        let toHome: Vector4 = home - npc.GetWorldPosition();
        toHome.Z = 0.0;
        let away: Vector4 = npc.GetWorldPosition() - player.GetWorldPosition();
        away.Z = 0.0;
        if Vector4.Length(toHome) < 5.0 || (Vector4.Length(away) > 0.5 && Vector4.GetAngleBetween(toHome, away) > 90.0) {
            return false;
        }
        this.LeaveAttitude(npc, player);
        GRMoveTo(puppet, home, moveMovementType.Walk, 3.0);
        return true;
    }

    // 2026-12-11: V has eyes on (PlayerSeesPos: 50 deg cone + line of sight) a living, loaded Nemesis of this encounter.
    private func PlayerSeesLivingNemesis(player: ref<PlayerPuppet>) -> Bool {
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            if i < ArraySize(this.m_nemesisIDs) && this.m_nemesisIDs[i] > 0 {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
                if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && this.PlayerSeesPos(player, npc.GetWorldPosition()) {
                    return true;
                }
            }
            i += 1;
        }
        return false;
    }

    // 2026-12-11: a living, loaded Nemesis of this encounter that hasn't seen V yet, within range of V.
    private func UnawareNemesisNear(player: ref<PlayerPuppet>, range: Float) -> Bool {
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            if i < ArraySize(this.m_nemesisIDs) && this.m_nemesisIDs[i] > 0 && !this.NemesisSawV(this.m_entityIDs[i]) {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
                if IsDefined(npc) && !GRDetection.IsNeutralized(npc)
                    && Vector4.Distance(npc.GetWorldPosition(), player.GetWorldPosition()) <= range {
                    return true;
                }
            }
            i += 1;
        }
        return false;
    }

    private func NemesisSawV(id: EntityID) -> Bool {
        if this.SawVThisEncounter(id) {
            return true;
        }
        let det: ref<GRDetection> = GRDetection.Get(this.GetGameInstance());
        return IsDefined(det) && det.WasAwareOfV(id);
    }

    public func WasCalledOff(id: EntityID) -> Bool {
        for c in this.m_calledOffIds {
            if c == id {
                return true;
            }
        }
        return false;
    }

    // Queues the "called off" message (no promotion, Lua skips the survival renown) for one living Nemesis.
    private func MarkCalledOff(id: EntityID, nemesisId: Int32, reason: String) {
        if this.WasCalledOff(id) {
            return;
        }
        ArrayPush(this.m_calledOffIds, id);
        if ArraySize(this.m_calledOffIds) > 32 {
            ArrayErase(this.m_calledOffIds, 0);
        }
        let det: ref<GRDetection> = GRDetection.Get(this.GetGameInstance());
        if IsDefined(det) {
            det.CancelHiding(id);
        }
        ArrayPush(this.m_vehicleEvadedIds, nemesisId);
        ArrayPush(this.m_vehicleEvadedKeys, "GR-MsgCalledOff");
        GRDebugLog(this.GetGameInstance(), reason + ": Nemesis #" + IntToString(nemesisId) + " nunca vio a V, cancela la emboscada (sin promocion)", "Spawner");
    }

    // 2026-12-07 (RedFalcon: "apply it to all endings where they never see V"): every ambush/chase ending.
    private func QueueCalledOff(reason: String) {
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let id: EntityID = this.m_entityIDs[i];
            if i < ArraySize(this.m_nemesisIDs) && this.m_nemesisIDs[i] > 0 && !this.NemesisSawV(id) {
                // Still listed = alive (MarkDead zeroes the id). Also covers a Nemesis the game already unloaded:
                // Lorna #444 (16:32:48 hide ending) got no ending at all because FindEntityByID found nothing.
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as ScriptedPuppet;
                if !IsDefined(npc) || !GRDetection.IsNeutralized(npc) {
                    this.MarkCalledOff(id, this.m_nemesisIDs[i], reason);
                }
            }
            i += 1;
        }
    }

    private func TickSawV(player: ref<PlayerPuppet>) {
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let id: EntityID = this.m_entityIDs[i];
            if !this.SawVThisEncounter(id) {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as ScriptedPuppet;
                let visible: Bool = IsDefined(npc) && !GRDetection.IsNeutralized(npc) && GRDetection.IsAwareOfPlayer(npc, player);
                // 2026-12-07 (RedFalcon, "i'd go with 10m"): Lorna #444 chased V with tracked.visible never true. Her AI
                // combat target can't be used - our own spawn/dismount/provoke CombatHit stim makes V everyone's target
                // without being seen. So: within 10 m with a clear line of sight counts too (real hits: RecordSawV).
                let close: Bool = !visible && IsDefined(npc) && !GRDetection.IsNeutralized(npc)
                    && Vector4.Distance(npc.GetWorldPosition(), player.GetWorldPosition()) <= 10.0
                    && this.HasLineOfSight(player, npc.GetWorldPosition());
                if visible || close {
                    ArrayPush(this.m_sawVIds, id);
                    if i < ArraySize(this.m_nemesisIDs) && this.m_nemesisIDs[i] > 0 {
                        GRDebugLog(this.GetGameInstance(), "Encuentro: Nemesis #" + IntToString(this.m_nemesisIDs[i]) + " vio a V (" + (visible ? "a la vista" : "a menos de 10 m") + ")", "Spawner");
                    }
                }
            }
            i += 1;
        }
    }

    private func SetVehicleState(state: Int32, now: Float) {
        this.m_vehicleState = state;
        this.m_vehicleStateTime = now;
    }

    private func StartVehicleFight(player: ref<PlayerPuppet>, now: Float) {
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
            if IsDefined(npc) {
                if this.m_vehicleState >= 2 {
                    let unmount: ref<AIUnmountCommand> = new AIUnmountCommand();
                    unmount.mountData = this.MountData(i);
                    unmount.mountData.isInstant = false;
                    npc.GetAIControllerComponent().SendCommand(unmount);
                }
                this.MakeHostile(i, npc, player);
                this.m_spawnPositions[i] = npc.GetWorldPosition();
            }
            i += 1;
        }
        this.SetVehicleState(4, now);
        this.m_ambushStart = now;
        this.m_stuckChecked = false;
        this.m_carReturnState = 0;
        this.m_carReturnDrive = false;
        // Counts as "already far": the car-return trigger needs V to come within 60 m of the crew first, so a crew that
        // got out far away (stuck car, 35 s limit) walks in instead of re-boarding the same car straight away.
        this.m_carReturnFar = true;
    }

    private func MakeHostile(index: Int32, npc: ref<ScriptedPuppet>, player: ref<PlayerPuppet>) {
        if !IsDefined(npc.GetAttitudeAgent()) || !IsDefined(player.GetAttitudeAgent()) {
            return;
        }
        npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
        StimBroadcasterComponent.SendStimDirectly(player, gamedataStimType.CombatHit, npc);
        if StrLen(this.m_lines[index]) > 0 {
            GRSpeech.Say(npc, this.m_speakers[index], this.m_lines[index], 5.0);
        }
    }

    public func StartReinforcement(nemesisId: Int32, recordID: String, appearance: String, escortRecords: String, line: String, speaker: String) -> Bool {
        let blocker: String = this.GetReinforcementBlocker();
        if StrLen(blocker) > 0 {
            this.m_lastSpawnFailReason = "blocked: " + blocker;
            return false;
        }
        if this.IsNemesisSpawned(nemesisId) {
            this.m_lastSpawnFailReason = "already spawned";
            return false;
        }
        this.m_raidMode = false;
        if !this.SpawnGroup(nemesisId, recordID, appearance, escortRecords, line, speaker, 20.0) {
            return false;
        }
        this.m_ambushSawCombat = true;
        GRLog("Refuerzo en gig: Nemesis #" + IntToString(nemesisId));
        return true;
    }

    private func SpawnGroup(nemesisId: Int32, recordID: String, appearance: String, escortRecords: String, line: String, speaker: String, distance: Float) -> Bool {
        if this.IsMachineNemesis(nemesisId, recordID, "A pie") {
            this.m_lastSpawnFailReason = "machine nemesis";
            return false;
        }
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());

        let angle: Float = RandRangeF(165.0, 195.0);
        let pos: Vector4 = this.FindSpot(player, angle, distance, 45.0, 0.7, false);
        if !this.m_spotFound {
            GRLog("Sin punto alcanzable detras de V: no se genera");
            this.m_lastSpawnFailReason = "no reachable point behind V (district: " + this.GetLeafDistrictKey() + ")";
            return false;
        }
        if !this.SpawnAt(nemesisId, recordID, appearance, pos, this.GetFacingPlayer(player, pos), line, speaker) {
            this.m_lastSpawnFailReason = "SpawnAt failed";
            return false;
        }

        let escorts: array<String>;
        if StrLen(escortRecords) > 0 {
            escorts = StrSplit(escortRecords, ",");
        }
        let i: Int32 = 0;
        while i < ArraySize(escorts) {
            let escortPos: Vector4 = this.EscortSpot(pos, i);
            this.SpawnAt(0, escorts[i], "", escortPos, this.GetFacingPlayer(player, escortPos), "", "");
            i += 1;
        }

        this.m_ambushActive = true;
        this.m_ambushStart = this.Now();
        this.m_ambushCalmSince = 0.0;
        this.m_stuckChecked = false;
        GRLog(IntToString(ArraySize(escorts)) + " escoltas");
        return true;
    }

    public func IsInDogtown() -> Bool {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) || !IsDefined(player.GetPreventionSystem()) {
            return false;
        }
        let current: wref<District> = player.GetPreventionSystem().GetCurrentDistrict();
        if !IsDefined(current) {
            return false;
        }
        let district: wref<District_Record> = current.GetDistrictRecord();
        let depth: Int32 = 0;
        while IsDefined(district) && depth < 6 {
            if StrBeginsWith(district.EnumName(), "Dogtown") {
                return true;
            }
            district = district.ParentDistrict();
            depth += 1;
        }
        return false;
    }

    public func SetForceMilitechRaid(on: Bool) {
        this.m_forceMilitechRaid = on;
    }

    public func SetConvoyRival(gang: String, cars: String, records: String) {
        this.m_convoyRivalGang = gang;
        this.m_convoyRivalCars = cars;
        this.m_convoyRivalRecords = records;
    }

    // Set right after SetConvoyRival; id 0 = the chasers have no Nemesis.
    public func SetConvoyRivalNemesis(nemesisId: Int32, recordID: String, appearance: String, speaker: String) {
        this.m_convoyRivalNemId = nemesisId;
        this.m_convoyRivalNemRecord = recordID;
        this.m_convoyRivalNemApp = appearance;
        this.m_convoyRivalNemSpeaker = speaker;
    }

    // Only while the raid encounter runs (m_raidMode); the leftover gang name is still read by RetreatDest afterwards.
    public func IsConvoyRivalMode() -> Bool {
        return StrLen(this.m_convoyRivalGang) > 0 && this.m_raidMode;
    }

    public func SetDebugRaidForce(force: String) {
        this.m_debugRaidForce = force;
    }

    public func GetRaidForce() -> String {
        if StrLen(this.m_debugRaidForce) > 0 {
            return this.m_debugRaidForce;
        }
        if this.m_forceMilitechRaid {
            return "Militech";
        }
        if this.IsInDogtown() {
            return "Barghest";
        }
        // 2026-12-14 (RedFalcon): the Badlands are Militech's beat, like Dogtown is Barghest's (RaidConvoy.reds).
        return this.IsInBadlands() ? "Militech" : "NCPD";
    }

    public func IsRaidForce(id: EntityID) -> Bool {
        let i: Int32 = 0;
        while i < ArraySize(this.m_raidForceIDs) {
            if this.m_raidForceIDs[i] == id {
                return true;
            }
            i += 1;
        }
        return false;
    }

    private func BarghestRaiders(policeRecords: String) -> String {
        let pool: array<String> = [
            "Character.bou_kurtz_grunt1_ranged1_handgun_ma",
            "Character.bou_kurtz_grunt1_ranged1_handgun_wa",
            "Character.bou_kurtz_grunt1_ranged1_saratoga_ma",
            "Character.bou_kurtz_grunt1_ranged1_saratoga_wa",
            "Character.high_kurtz_grunt1_ranged1_handgun_ma",
            "Character.high_kurtz_grunt1_ranged1_handgun_wa",
            "Character.high_kurtz_grunt1_ranged1_saratoga_ma",
            "Character.high_kurtz_grunt1_ranged1_saratoga_wa",
            "Character.combat_zone_gate_kurtz_grunt1_ranged1_handgun_ma",
            "Character.combat_zone_gate_kurtz_grunt1_ranged1_handgun_wa",
            "Character.combat_zone_gate_kurtz_grunt1_ranged1_saratoga_ma",
            "Character.combat_zone_gate_kurtz_grunt1_ranged1_saratoga_wa"
        ];
        let count: Int32 = 3;
        if StrLen(policeRecords) > 0 {
            let asked: array<String> = StrSplit(policeRecords, ",");
            count = ArraySize(asked);
        }
        let result: String = "";
        let i: Int32 = 0;
        while i < count {
            let pick: Int32 = Min(RandRange(0, ArraySize(pool)), ArraySize(pool) - 1);
            result += (i > 0 ? "," : "") + pool[pick];
            i += 1;
        }
        return result;
    }

    // Barghest car hunt: GR's Barghest roster fighters on the army templates (roster.yaml; Ganger_Aggressive reaction
    // preset, not the vanilla protectors' police one), same count as BarghestRaiders.
    // 2026-12-15 test 22:00 (RedFalcon: "i dont think those were the prevention look barghest" / "if you look at our
    // list there are ones named prevention" / "they cover a decent range of fighter templates"): gang__kurtz_army_ma
    // and _wa both carry __prevention__lvl1_01 / lvl2_01 (the protector look), so any fighter on those templates is
    // dressed as a protector ("record#look", SpawnAt). The _mb template has no such look; snipers left out (close
    // quarters, as Militech).
    private func BarghestHuntRaiders(policeRecords: String) -> String {
        let pool: array<String> = [
            "Character.gr_barghest_fastmelee_001_n_ma",
            "Character.gr_barghest_fastmelee_002_n_ma",
            "Character.gr_barghest_fastranged_003_n_ma",
            "Character.gr_barghest_genericranged_004_n_ma",
            "Character.gr_barghest_genericranged_006_n_ma",
            "Character.gr_barghest_genericranged_007_n_ma",
            "Character.gr_barghest_genericranged_008_n_ma",
            "Character.gr_barghest_genericranged_009_n_ma",
            "Character.gr_barghest_genericranged_010_n_ma",
            "Character.gr_barghest_genericranged_011_n_ma",
            "Character.gr_barghest_genericranged_012_n_ma",
            "Character.gr_barghest_genericranged_013_n_ma",
            "Character.gr_barghest_netrunner_014_n_ma",
            "Character.gr_barghest_shotgunner_015_n_ma",
            "Character.gr_barghest_shotgunner_016_n_ma",
            "Character.gr_barghest_shotgunner_017_n_ma",
            "Character.gr_barghest_genericranged_002_n_wa",
            "Character.gr_barghest_genericranged_004_n_wa",
            "Character.gr_barghest_genericranged_005_n_wa",
            "Character.gr_barghest_genericranged_006_n_wa",
            "Character.gr_barghest_genericranged_007_n_wa"
        ];
        // 2026-12-15 hunt sizing: Weak / Rare / Elite slots use vanilla kurtz_* troopers (Ganger_Aggressive preset, army
        // templates that carry the protector looks); Normals stay GR's roster copies (all Normal rarity).
        let weakPool: array<String> = [
            "Character.kurtz_grunt1_ranged1_saratoga_ma",
            "Character.kurtz_rifle_flashlight_ma",
            "Character.kurtz_grunt1_ranged1_saratoga_wa"
        ];
        let rarePool: array<String> = [
            "Character.kurtz_soldier2_shotgun2_shotgun_ma_rare",
            "Character.kurtz_tech_franged2_handgun_ma_rare",
            "Character.kurtz_soldier2_generic_ranged3_rifle_ma",
            "Character.kurtz_rifle_flashlight3_ma",
            "Character.kurtz_soldier1_generic_ranged2_rifle_wa"
        ];
        let elitePool: array<String> = ["Character.kurtz_soldier2_shotgun3_shotgun_ma"];
        let count: Int32 = 3;
        if StrLen(policeRecords) > 0 {
            let asked: array<String> = StrSplit(policeRecords, ",");
            count = ArraySize(asked);
        }
        let sized: Bool = this.m_huntSize > 0;
        if sized {
            count = this.m_huntSize;
        }
        let result: String = "";
        let i: Int32 = 0;
        while i < count {
            let tier: Int32 = sized ? this.HuntTier(i, count, this.m_huntBoss) : 1;
            let names: array<String> = tier == 0 ? weakPool : (tier == 1 ? pool : (tier == 2 ? rarePool : elitePool));
            let rec: String = names[Min(RandRange(0, ArraySize(names)), ArraySize(names) - 1)];
            let body: String = StrContains(rec, "_wa") ? "wa" : "ma";
            let lvl: String = RandRange(0, 2) == 0 ? "lvl1" : "lvl2";
            result += (i > 0 ? "," : "") + rec + "#gang__kurtz_army_" + body + "__prevention__" + lvl + "_01";
            i += 1;
        }
        return result;
    }

    // NCPD car hunt: GR's copies of the prevention_police officers (ncpd.yaml) in tiers, each with a look of its tier
    // from the NCPD templates (corpo__ncpd_ma / _wa; MaxTac and quest looks left out). Same count as Ambush.police
    // (2 + rank). Mix like Militech's: 1 Weak, Normals, 1 Rare, plus 1 Elite against a boss (5 officers).
    private func NcpdHuntRaiders(policeRecords: String) -> String {
        let maWeak: array<String> = [
            "corpo__ncpd_ma_constable__lvl1_01",
            "corpo__ncpd_ma_constable__lvl1_02",
            "corpo__ncpd_ma_constable__lvl1_03",
            "corpo__ncpd_ma_constable__lvl1_04",
            "corpo__ncpd_ma_constable__lvl1_05",
            "corpo__ncpd_ma_constable__lvl1_06"
        ];
        let maNormal: array<String> = [
            "corpo__ncpd_ma_inspector__lvl2_01",
            "corpo__ncpd_ma_inspector__lvl2_02",
            "corpo__ncpd_ma_inspector__lvl2_03",
            "corpo__ncpd_ma_enforcer__lvl2_01",
            "corpo__ncpd_ma_enforcer__lvl2_02",
            "corpo__ncpd_ma_ncpd_01",
            "corpo__ncpd_ma_ncpd_02",
            "corpo__ncpd_ma_ncpd_03",
            "corpo__ncpd_ma_ncpd_04",
            "corpo__ncpd_ma_ncpd_05",
            "corpo__ncpd_ma_ncpd_06"
        ];
        let maRare: array<String> = [
            "corpo__ncpd_ma_enforcer__lvl3_01",
            "corpo__ncpd_ma_enforcer__lvl3_02",
            "corpo__ncpd_ma_investigator__lvl3_01",
            "corpo__ncpd_ma_investigator__lvl3_02",
            "corpo__ncpd_ma_investigator__lvl3_03",
            "corpo__ncpd_ma_biker_patrol__lvl3_01",
            "corpo__ncpd_ma_biker_patrol__lvl3_02",
            "corpo__ncpd_ma_biker_patrol__lvl3_03"
        ];
        let maElite: array<String> = [
            "corpo__ncpd_ma_enforcer__lvl3_01",
            "corpo__ncpd_ma_enforcer__lvl3_02"
        ];
        let waPlain: array<String> = [
            "ncpd_police_wa_ncpd_police_wa_01",
            "ncpd_police_wa_ncpd_police_wa_02",
            "corpo__ncpd_wa_ncpd_police_wa_03",
            "corpo__ncpd_wa_ncpd_police_wa_04",
            "corpo__ncpd_wa_ncpd_police_wa_05",
            "corpo__ncpd_wa_ncpd_police_wa_06",
            "corpo__ncpd_wa_ncpd_police_wa_07",
            "corpo__ncpd_wa_ncpd_police_wa_08",
            "corpo__ncpd_wa_ncpd_police_wa_09",
            "corpo__ncpd_wa_ncpd_police_wa_10"
        ];
        let waInv: array<String> = [
            "corpo__ncpd_wa_investigator__lvl3_01",
            "corpo__ncpd_wa_investigator__lvl3_02",
            "corpo__ncpd_wa_investigator__lvl3_03",
            "corpo__ncpd_wa_investigator__lvl3_04",
            "corpo__ncpd_wa_investigator__lvl3_05",
            "corpo__ncpd_wa_investigator__lvl3_06",
            "corpo__ncpd_wa_investigator__lvl3_07",
            "corpo__ncpd_wa_investigator__lvl3_08",
            "corpo__ncpd_wa_investigator__lvl3_09",
            "corpo__ncpd_wa_investigator__lvl3_10"
        ];
        let weak: array<String> = ["handgun_wa", "rifle_ma_weak"];
        let normal: array<String> = ["rifle_ma", "rifle_wa", "shotgun_ma", "shotgun_wa"];
        let rare: array<String> = ["rifle_ma_rare", "shotgun_ma_rare", "rifle_wa_rare", "shotgun_wa_rare"];
        let elite: array<String> = ["rifle_ma_elite", "shotgun_ma_elite", "shotgun_wa_elite"];
        let count: Int32 = 3;
        if StrLen(policeRecords) > 0 {
            let asked: array<String> = StrSplit(policeRecords, ",");
            count = ArraySize(asked);
        }
        let boss: Bool = count >= 5;
        let sized: Bool = this.m_huntSize > 0;
        if sized {
            count = this.m_huntSize;
            boss = this.m_huntBoss;
        }
        let result: String = "";
        let i: Int32 = 0;
        while i < count {
            let tier: Int32 = 1;
            if sized {
                tier = this.HuntTier(i, count, boss);
            } else if i == 0 {
                tier = 0;
            } else if boss && i == count - 1 {
                tier = 3;
            } else if i == count - 1 || (boss && i == count - 2) {
                tier = 2;
            }
            let names: array<String> = tier == 0 ? weak : (tier == 1 ? normal : (tier == 2 ? rare : elite));
            let name: String = names[Min(RandRange(0, ArraySize(names)), ArraySize(names) - 1)];
            let woman: Bool = StrContains(name, "_wa");
            let pool: array<String>;
            if woman {
                pool = tier <= 1 ? waPlain : waInv;
            } else {
                pool = tier == 0 ? maWeak : (tier == 1 ? maNormal : (tier == 2 ? maRare : maElite));
            }
            let look: String = pool[Min(RandRange(0, ArraySize(pool)), ArraySize(pool) - 1)];
            result += (i > 0 ? "," : "") + "Character.gr_ncpd_hunt_" + name + "#" + look;
            i += 1;
        }
        return result;
    }

    private func IsBarghestRecord(recordID: String) -> Bool {
        let record: wref<Character_Record> = TweakDBInterface.GetCharacterRecord(TDBID.Create(recordID));
        return IsDefined(record) && IsDefined(record.Affiliation()) && Equals(record.Affiliation().Type(), gamedataAffiliation.Barghest);
    }

    public func StartRaid(nemesisId: Int32, recordID: String, appearance: String, escortRecords: String, speaker: String, policeRecords: String) -> Bool {
        let blocker: String = this.GetAmbushBlocker();
        if StrLen(blocker) > 0 {
            this.m_lastSpawnFailReason = "blocked: " + blocker;
            return false;
        }
        if this.IsNemesisSpawned(nemesisId) {
            this.m_lastSpawnFailReason = "already spawned";
            return false;
        }
        // A raid that isn't a rival-gang request drops any rival mode left from the last one.
        if StrLen(this.m_convoyRivalRecords) == 0 {
            this.m_convoyRivalGang = "";
            this.m_convoyRivalCars = "";
            this.m_convoyRivalNemId = 0;
        }
        if this.m_convoyRivalNemId > 0 && (this.IsNemesisSpawned(this.m_convoyRivalNemId) || this.IsMachineNemesis(this.m_convoyRivalNemId, this.m_convoyRivalNemRecord, "Guerra en convoy")) {
            GRLog("Guerra en convoy: Nemesis rival #" + IntToString(this.m_convoyRivalNemId) + " ya generado o maquina, los perseguidores van sin Nemesis");
            this.m_convoyRivalNemId = 0;
        }
        let force: String = this.GetRaidForce();
        let label: String = "Redada " + force;
        if this.IsMachineNemesis(nemesisId, recordID, label) {
            this.m_lastSpawnFailReason = "machine nemesis";
            return false;
        }
        let raiders: String = policeRecords;
        if Equals(force, "Barghest") {
            if this.IsBarghestRecord(recordID) {
                GRLog(label + ": Nemesis #" + IntToString(nemesisId) + " es de Barghest, no se genera");
                this.m_lastSpawnFailReason = "Nemesis is Barghest, skipped";
                return false;
            }
            // 2026-12-15: car hunts briefly used the police-style prevention_dogtown troopers; the 21:48 test had both
            // Barghest cars turn the wrong way (RedFalcon: "let's set them back to regular, i'm afraid that wrong turn may
            // be the same issue we saw before", the Police_Aggressive veer). Then "we could still use our version of the
            // protector barghest": a car hunt brings GR's roster copies of the protectors (Ganger_Aggressive preset).
            raiders = StrLen(this.m_convoyGangCars) > 0 ? this.BarghestHuntRaiders(policeRecords) : this.BarghestRaiders(policeRecords);
        }
        this.m_convoyForce = force;
        // 2026-12-15 test 22:49 (#477; RedFalcon: "yeah the ncpd did NOT behave" / "yes i think thats the ticket"): the
        // real officers' police reaction drove both NCPD cars off the chase. A car hunt brings GR's copies
        // (r6/tweaks/GangRetaliation/ncpd.yaml, gang reaction preset); on-foot raids keep the real officers.
        if Equals(force, "NCPD") && StrLen(this.m_convoyGangCars) > 0 {
            raiders = this.NcpdHuntRaiders(policeRecords);
        }
        if Equals(force, "Militech") {
            raiders = StrLen(this.m_convoyRivalRecords) > 0 ? this.m_convoyRivalRecords : this.MilitechRaiders(policeRecords, escortRecords);
            if StrLen(this.m_convoyRivalRecords) > 0 {
                label = "Guerra en convoy (" + this.m_convoyRivalGang + ")";
                this.m_convoyForce = this.m_convoyRivalGang;
            }
            this.m_convoyRivalRecords = "";
        }
        this.m_huntSize = 0;
        // 2026-12-14: both sides drive in (RaidConvoy.reds); if the cars can't be placed, the on-foot raid below.
        // 2026-12-15 (RedFalcon: "build an equivalent of militech for NCPD and barghest as well"): NCPD (city) and
        // Barghest (Dogtown) raids arrive the same way, in their own cars; init.lua now hands over the gang's cars for
        // every raid force. Their raiders stay as before (Ambush.police / BarghestRaiders).
        if StrLen(raiders) > 0 && this.StartRaidConvoy(nemesisId, recordID, appearance, escortRecords, speaker, raiders, label) {
            GRLog(label + ": Nemesis #" + IntToString(nemesisId) + ", " + IntToString(ArraySize(this.m_entityIDs)) + " NPC en autos ("
                + IntToString(ArraySize(this.m_raidForceIDs)) + " de " + this.m_convoyForce + ")");
            return true;
        }
        this.m_convoyGangCars = "";
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        // 2026-12-11 (RedFalcon: "i'm trying to trigger an ncpd raid and its not working" / "i am on a wide open area" /
        // "yes do all 3"): the strict hidden rule (out of view AND a wall in the way) failed every spot in open ground,
        // and only 5 directions at 55 m were tried. Now: loose hidden rule (V doesn't see it), behind/sides first then
        // every 30 deg all round, at 55 m, then 40 m and 75 m (those at full distance only, to keep the search short),
        // and the failure log says what failed.
        let angles: array<Float> = [180.0, 135.0, -135.0, 100.0, -100.0, 150.0, -150.0, 120.0, -120.0, 90.0, -90.0, 60.0, -60.0, 30.0, -30.0, 0.0];
        let dists: array<Float> = [55.0, 40.0, 75.0];
        let fails: array<Int32> = [0, 0, 0, 0];
        let pairClose: Int32 = 0;
        let pairApart: Int32 = 0;
        for dist in dists {
        for angle in angles {
            let posA: Vector4 = this.FindSpot(player, angle - 10.0, dist, 15.0, dist == 55.0 ? 0.75 : 1.0, true, true);
            let k: Int32 = 0;
            while k < 4 {
                fails[k] += this.m_spotFails[k];
                k += 1;
            }
            if !this.m_spotFound {
                posA = Vector4.EmptyVector();
            }
            let posB: Vector4 = Vector4.EmptyVector();
            if !Vector4.IsZero(posA) {
                posB = this.FindSpot(player, angle + 10.0, dist, 15.0, dist == 55.0 ? 0.75 : 1.0, true, true);
                k = 0;
                while k < 4 {
                    fails[k] += this.m_spotFails[k];
                    k += 1;
                }
                if !this.m_spotFound {
                    posB = Vector4.EmptyVector();
                }
            }
            let pairOk: Bool = false;
            if !Vector4.IsZero(posA) && !Vector4.IsZero(posB) {
                if Vector4.Distance(posA, posB) <= 6.0 {
                    pairClose += 1;
                } else {
                    if this.IsConnected(posA, posB) {
                        pairOk = true;
                    } else {
                        pairApart += 1;
                    }
                }
            }
            if pairOk {
                this.m_raidMode = true;
                this.m_raidHitGang = false;
                this.m_raidHitPolice = false;
                this.m_raidOutcome = "";
                this.m_raidHeat = 0;
                this.m_policeImmune = true;
                this.m_immuneRaidEnd = 0.0;
                this.m_raidPoliceOnV = false;
                ArrayClear(this.m_raidForceIDs);
                this.m_spawnSide = 0;
                let facing: Quaternion = EulerAngles.ToQuat(Vector4.ToRotation(posB - posA));
                if !this.SpawnAt(nemesisId, recordID, appearance, posA, facing, "", speaker) {
                    this.m_raidMode = false;
                    this.m_lastSpawnFailReason = "SpawnAt failed";
                    return false;
                }
                this.SpawnRaidSide(escortRecords, posA, posB);
                this.m_spawnSide = 1;
                if this.m_convoyRivalNemId > 0 && StrLen(this.m_convoyRivalGang) > 0 {
                    let rivalFacing: Quaternion = EulerAngles.ToQuat(Vector4.ToRotation(posA - posB));
                    this.SpawnAt(this.m_convoyRivalNemId, this.m_convoyRivalNemRecord, this.m_convoyRivalNemApp, posB, rivalFacing, "", this.m_convoyRivalNemSpeaker);
                    this.m_convoyRivalNemId = 0;
                }
                this.SpawnRaidSide(raiders, posB, posA);
                this.m_spawnSide = 0;

                this.m_ambushActive = true;
                this.m_ambushSawCombat = true;
                this.m_ambushStart = this.Now();
                this.m_ambushCalmSince = 0.0;
                this.m_stuckChecked = false;
                GRLog(label + ": Nemesis #" + IntToString(nemesisId) + ", " + IntToString(ArraySize(this.m_entityIDs)) + " NPC ("
                    + IntToString(ArraySize(this.m_raidForceIDs)) + " de " + force + ")");
                return true;
            }
        }
        }
        let why: String = "not walkable to V " + IntToString(fails[0]) + ", no open sky " + IntToString(fails[1]) + ", crowded " + IntToString(fails[2])
            + ", V sees it " + IntToString(fails[3]) + ", pair too close " + IntToString(pairClose) + ", pair not connected " + IntToString(pairApart);
        GRLog(label + ": sin sitio cerca de V (" + why + ")");
        this.m_lastSpawnFailReason = "no site near V (district: " + this.GetLeafDistrictKey() + "; " + why + ")";
        return false;
    }

    private func SpawnRaidSide(records: String, at: Vector4, facing: Vector4) {
        if StrLen(records) == 0 {
            return;
        }
        let list: array<String> = StrSplit(records, ",");
        let orientation: Quaternion = EulerAngles.ToQuat(Vector4.ToRotation(facing - at));
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        let i: Int32 = 0;
        while i < ArraySize(list) {
            // 2026-12-01: 1 m spacing from everyone already spawned (both sides), see GroupSpot.
            let pos: Vector4 = this.GroupSpot(at, 2.0, 1.0, this.m_spawnPositions, player);
            this.SpawnAt(0, list[i], "", pos, orientation, "", "");
            i += 1;
        }
    }

    // How long nobody may see V before a crew gives up (2026-12-29, RedFalcon: "increase the time to 60s, 30 is too short").
    public static func HideSeconds() -> Float {
        return 60.0;
    }

    public func RecordRaidHitByV(id: EntityID) {
        this.NoteLeftoverHit(id);
        if ArrayContains(this.m_grudgeIDs, id) {
            this.m_grudgeSeenAt = this.Now();
        }
        let l: Int32 = 0;
        while l < ArraySize(this.m_leaveIDs) {
            if this.m_leaveIDs[l] == id && (this.m_leaveSide[l] == 0 || this.m_leaveSide[l] == 3 || this.m_leaveRival) {
                this.m_leaveHit = this.m_leaveSide[l] + 1;
            }
            l += 1;
        }
        if !this.m_raidMode {
            return;
        }
        let index: Int32 = this.IndexOf(id);
        if index < 0 {
            return;
        }
        if this.m_sides[index] == 0 {
            let first: Bool = !this.m_raidHitGang;
            this.m_raidHitGang = true;
            if first {
                this.RaidSideOnV(0, true);
            }
        } else {
            let firstP: Bool = !this.m_raidHitPolice;
            this.m_raidHitPolice = true;
            if firstP && this.IsConvoyRivalMode() {
                this.RaidSideOnV(1, true);
            }
        }
    }

    // 2026-12-15 (RedFalcon: "until i start shit leave me alone" / "if i started shit, then they should keep fighting
    // me"): raids leave V alone until V hits someone; from then on that whole side is Hostile to V, and any of it
    // within 60 m that isn't fighting is pointed back at V (every 2 s from TickRaid; the raiding force only in a
    // gang convoy war - NCPD / Barghest / Militech keep their own rules).
    private func RaidSideOnV(side: Int32, log: Bool) {
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        if !IsDefined(player) || !IsDefined(player.GetAttitudeAgent()) {
            return;
        }
        // Once the other side is down only their own senses find V (2026-12-29, TickRaid), so V can hide.
        let aimed: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            if this.m_sides[i] == side && !GRDetection.Runs(gi, this.m_entityIDs[i]) {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[i]) as ScriptedPuppet;
                if IsDefined(npc) && IsDefined(npc.GetAttitudeAgent()) && !GRDetection.IsNeutralized(npc) {
                    npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                    if this.SideAlive(1 - side) > 0 && !NPCPuppet.IsInCombat(npc) && Vector4.Distance(npc.GetWorldPosition(), player.GetWorldPosition()) < 60.0 {
                        TargetTrackingExtension.InjectThreat(npc, player);
                        aimed += 1;
                    }
                }
            }
            i += 1;
        }
        if log {
            GRDebugLog(gi, "Redada: V ataco al bando " + IntToString(side) + ", ahora hostil a V (" + IntToString(aimed) + " apuntados a V)", "Spawner");
        }
    }

    private func KeepRaidSidesOnV(now: Float) {
        if now - this.m_raidVKeepAt < 2.0 {
            return;
        }
        this.m_raidVKeepAt = now;
        if this.m_raidHitGang {
            this.RaidSideOnV(0, false);
        }
        if this.m_raidHitPolice && this.IsConvoyRivalMode() {
            this.RaidSideOnV(1, false);
        }
    }

    public func TakeRaidOutcome() -> String {
        let outcome: String = this.m_raidOutcome;
        this.m_raidOutcome = "";
        return outcome;
    }

    public func GiveMoney(amount: Int32) -> Bool {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) || amount <= 0 {
            return false;
        }
        return GameInstance.GetTransactionSystem(this.GetGameInstance()).GiveItem(player, MarketSystem.Money(), amount);
    }

    public func IsRaidActive() -> Bool {
        return this.m_ambushActive && this.m_raidMode;
    }

    private func SideAlive(side: Int32) -> Int32 {
        let count: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            // 2026-12-11 (RedFalcon: "is this true for raids too?" / "yes"): a fleer removed as escaped (Vanish ->
            // m_confirmedDead) counted as alive (entity not found), so the raid ran its full 180 s.
            if this.m_sides[i] == side && !ArrayContains(this.m_confirmedDead, this.m_entityIDs[i]) {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
                if !IsDefined(npc) || !GRDetection.IsNeutralized(npc) {
                    count += 1;
                }
            }
            i += 1;
        }
        return count;
    }

    private func KeepPoliceFriendly() {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) || !IsDefined(player.GetAttitudeAgent()) {
            return;
        }
        let onV: Bool = false;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            if this.m_sides[i] == 1 {
                let cop: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
                if IsDefined(cop) && IsDefined(cop.GetAttitudeAgent()) && !GRDetection.IsNeutralized(cop) {
                    if NotEquals(GameObject.GetAttitudeBetween(cop, player), EAIAttitude.AIA_Friendly) {
                        onV = true;
                    }
                    cop.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Friendly);
                }
            }
            i += 1;
        }
        let heat: Int32 = Cast<Int32>(player.GetPreventionSystem().GetHeatStageAsInt());
        if heat != this.m_raidHeat || NotEquals(onV, this.m_raidPoliceOnV) {
            GRLog("Redada: busqueda=" + IntToString(heat) + " policia no amistosa con V=" + ToString(onV)
                + " (V golpeo banda=" + ToString(this.m_raidHitGang) + " policia=" + ToString(this.m_raidHitPolice) + ")");
            this.m_raidHeat = heat;
            this.m_raidPoliceOnV = onV;
        }
    }

    // V has attacked this side of the raid (the raiding force only in a gang war: police and Militech keep their own rules).
    private func IsGrudgeSide(side: Int32) -> Bool {
        return side == 0 ? this.m_raidHitGang : (this.m_raidHitPolice && this.IsConvoyRivalMode());
    }

    private func GrudgeSideAlive() -> Bool {
        return (this.IsGrudgeSide(0) && this.SideAlive(0) > 0) || (this.IsGrudgeSide(1) && this.SideAlive(1) > 0);
    }

    private func GrudgeSideSeesV() -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            if this.IsGrudgeSide(this.m_sides[i]) {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[i]) as ScriptedPuppet;
                if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && !GRDetection.Runs(gi, this.m_entityIDs[i]) && this.GuardSeesPlayer(npc, player) {
                    return true;
                }
            }
            i += 1;
        }
        return false;
    }

    // Raid over: everyone left of a side V attacked stays hostile to V on the way home, calm until he notices V himself.
    private func StartGrudge() {
        let gi: GameInstance = this.GetGameInstance();
        ArrayClear(this.m_grudgeIDs);
        ArrayClear(this.m_grudgeSide);
        ArrayClear(this.m_grudgeCalm);
        ArrayClear(this.m_leaveIDs);
        ArrayClear(this.m_leaveSide);
        this.m_leaveRival = this.IsConvoyRivalMode();
        this.m_leaveHit = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[i]) as ScriptedPuppet;
            if !this.IsGrudgeSide(this.m_sides[i]) && IsDefined(npc) && !GRDetection.IsNeutralized(npc) && !GRDetection.Runs(gi, this.m_entityIDs[i]) {
                ArrayPush(this.m_leaveIDs, this.m_entityIDs[i]);
                ArrayPush(this.m_leaveSide, this.m_sides[i] == 0 ? 0 : 1);
            }
            if this.IsGrudgeSide(this.m_sides[i]) && IsDefined(npc) && !GRDetection.IsNeutralized(npc) && !GRDetection.Runs(gi, this.m_entityIDs[i]) {
                ArrayPush(this.m_grudgeIDs, this.m_entityIDs[i]);
                ArrayPush(this.m_grudgeSide, this.m_sides[i] == 0 ? 0 : 1);
                ArrayPush(this.m_grudgeCalm, -1.0);
            }
            i += 1;
        }
        if ArraySize(this.m_grudgeIDs) > 0 {
            GRDebugLog(gi, "Redada: " + IntToString(ArraySize(this.m_grudgeIDs)) + " supervivientes siguen hostiles a V mientras se van", "Spawner");
        }
    }

    // 2026-12-29 (car ambush #665; RedFalcon: "i feel like i've been hiding for a while but they arent calming down"): the
    // game can keep V in combat for minutes while they search. True once nobody has seen V for 30 s, as in a raid; not
    // before any of them has found V. V may watch them (RedFalcon: "its only them not seeing me").
    private func AmbushLostV(player: ref<PlayerPuppet>, now: Float) -> Bool {
        if now - this.m_lostVTick > 3.0 || this.m_footDrivePending || this.m_footDriveActive {
            this.m_lostVSeenAt = now;
        }
        this.m_lostVTick = now;
        let gi: GameInstance = this.GetGameInstance();
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[i]) as ScriptedPuppet;
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && !GRDetection.Runs(gi, this.m_entityIDs[i]) && this.GuardSeesPlayer(npc, player) {
                this.m_lostVSeenAt = now;
            }
            i += 1;
        }
        return ArraySize(this.m_sawVIds) > 0 && now - this.m_lostVSeenAt >= GRSpawner.HideSeconds()
            && !this.UnawareNemesisNear(player, 60.0);
    }

    // 2026-12-29 (RedFalcon: "i jumped in front of the one of the enemies after they calmed and they didnt react"): an ambush
    // crew that gives up stays hostile to V too, calm until one of them notices V. Side -1 = no raid car, walks off with the
    // leftovers; a survivor GRDetection already tracks is handled there (KeepGrudge).
    private func StartAmbushGrudge() {
        let gi: GameInstance = this.GetGameInstance();
        let det: ref<GRDetection> = GRDetection.Get(gi);
        let kept: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let id: EntityID = this.m_entityIDs[i];
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, id) as ScriptedPuppet;
            // A Nemesis who never saw V calls the ambush off (EndEncounter).
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && (this.m_nemesisIDs[i] == 0 || this.SawVThisEncounter(id)) {
                let tracked: Bool = IsDefined(det) && det.KeepGrudge(id);
                if tracked || !GRDetection.Runs(gi, id) {
                    if this.NeedsCombatWipe(npc) {
                        StatusEffectHelper.ApplyStatusEffect(npc, t"BaseStatusEffect.MemoryWipeExitCombat");
                        this.RetreatCalm(npc);
                    }
                    if !tracked && !ArrayContains(this.m_grudgeIDs, id) {
                        ArrayPush(this.m_grudgeIDs, id);
                        ArrayPush(this.m_grudgeSide, -1);
                        ArrayPush(this.m_grudgeCalm, -1.0);
                    }
                    kept += 1;
                }
            }
            i += 1;
        }
        if kept > 0 {
            GRDebugLog(gi, "Emboscada: " + IntToString(kept) + " supervivientes siguen hostiles a V mientras se van", "Spawner");
        }
    }

    // 2026-12-29 (car war #688 vs #686): V hit one of the neutral survivors after the raid; they fought back, but were still
    // ordered to their cars and after 60 s sent home neutral, mid-fight. Now his side goes on as if V had hit it in the raid.
    private func TurnLeavers() {
        if this.m_leaveHit == 0 {
            return;
        }
        let side: Int32 = this.m_leaveHit - 1;
        this.m_leaveHit = 0;
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        let det: ref<GRDetection> = GRDetection.Get(gi);
        if !IsDefined(player) || !IsDefined(det) {
            return;
        }
        let turned: Int32 = 0;
        let i: Int32 = ArraySize(this.m_leaveIDs) - 1;
        while i >= 0 {
            if this.m_leaveSide[i] == side {
                let id: EntityID = this.m_leaveIDs[i];
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, id) as ScriptedPuppet;
                if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && (det.EndCalmRetreat(id) || !GRDetection.Runs(gi, id))
                    && !ArrayContains(this.m_grudgeIDs, id) {
                    ArrayPush(this.m_grudgeIDs, id);
                    ArrayPush(this.m_grudgeSide, side == 3 ? -1 : side);
                    ArrayPush(this.m_grudgeCalm, -1.0);
                    if !VehicleComponent.IsMountedToVehicle(gi, npc) {
                        this.LeaveAttitude(npc, player);
                    }
                    turned += 1;
                }
                ArrayErase(this.m_leaveIDs, i);
                ArrayErase(this.m_leaveSide, i);
            }
            i -= 1;
        }
        this.m_grudgeSeenAt = this.Now();
        GRDebugLog(gi, "Redada: V ataca al bando " + IntToString(side) + " que ya se iba, " + IntToString(turned) + " vuelven a ser hostiles a V", "Spawner");
    }

    // V shot a car (Traits.reds: OnHit and the punctured tire event). Handled in the next tick.
    public func OnCarHitByV(id: EntityID) {
        // 2026-12-30 (war #660 vs #687): V shot a leaving car's body and nothing here reacted. No line = the hit never got here.
        if ArraySize(this.m_retreatCars) > 0 && id != this.m_carHitLogged {
            this.m_carHitLogged = id;
            GRDebugLog(this.GetGameInstance(), "Auto tiroteado: V le da al auto " + EntityID.ToDebugString(id) + ", se va="
                + ToString(ArrayContains(this.m_retreatCars, id)) + ", de los nuestros=" + ToString(ArrayContains(this.m_heldCars, id)), "Spawner");
        }
        if ArrayContains(this.m_retreatCars, id) || (this.IsRaidActive() && ArrayContains(this.m_convoyCars, id)) {
            this.m_carHitID = id;
            this.m_carHitPending = true;
        }
    }

    // 2026-12-29 (RedFalcon: "we need to add some sort of detection when V shoots the car as they didnt respond as i blew out
    // the tire"): seated crew is neutral so the car leaves, and only hits on people counted. A leaving car V shoots within
    // 60 m, or with a flat tire at any distance, brakes; everyone of its crew gets out and fights, and their side with them.
    // Police and Militech keep their own rules. In a raid, shooting a manned car counts as hitting its crew.
    private func TickCarHit() {
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        if !IsDefined(player) || !IsDefined(player.GetAttitudeAgent()) {
            return;
        }
        if this.m_carHitPending {
            this.m_carHitPending = false;
            this.CrewCarHit(player);
        }
        let now: Float = this.Now();
        let i: Int32 = ArraySize(this.m_carOutIDs) - 1;
        while i >= 0 {
            let id: EntityID = this.m_carOutIDs[i];
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, id) as ScriptedPuppet;
            let done: Bool = !IsDefined(npc) || GRDetection.IsNeutralized(npc) || !IsDefined(npc.GetAttitudeAgent()) || now - this.m_carOutAt[i] > 15.0;
            if !done && VehicleComponent.IsMountedToVehicle(gi, npc) {
                let info: MountingInfo = GameInstance.GetMountingFacility(gi).GetMountingInfoSingleWithObjects(npc);
                let car: ref<VehicleObject> = GameInstance.FindEntityByID(gi, info.parentId) as VehicleObject;
                if !this.m_carOutSent[i] && (!IsDefined(car) || AbsF(car.GetCurrentSpeed()) < 3.0 || now - this.m_carOutAt[i] >= 4.0) {
                    this.m_carOutSent[i] = true;
                    let data: ref<MountEventData> = new MountEventData();
                    data.slotName = info.slotId.id;
                    data.mountParentEntityId = info.parentId;
                    data.isInstant = false;
                    data.ignoreHLS = true;
                    let unmount: ref<AIUnmountCommand> = new AIUnmountCommand();
                    unmount.mountData = data;
                    npc.GetAIControllerComponent().SendCommand(unmount);
                }
            } else if !done {
                if this.m_carOutOnFoot[i] <= 0.0 {
                    this.m_carOutOnFoot[i] = now;
                }
                // Counts as hit by V, so TickGrudge and GRDetection.UpdateReengaged take the fight as one with V.
                this.NoteLeftoverHit(id);
                npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                if NPCPuppet.IsInCombat(npc) || now - this.m_carOutOnFoot[i] > 10.0 {
                    done = true;
                } else {
                    let outTracker: ref<TargetTrackerComponent> = npc.GetTargetTrackerComponent();
                    if IsDefined(outTracker) {
                        outTracker.AddThreat(player, true, player.GetWorldPosition(), 1.0, -1.0, false);
                    }
                    StimBroadcasterComponent.SendStimDirectly(player, gamedataStimType.CombatHit, npc);
                }
            }
            if done {
                if IsDefined(npc) && !GRDetection.IsNeutralized(npc) {
                    GRDebugLog(gi, "Auto tiroteado: " + EntityID.ToDebugString(id) + " fuera del auto=" + ToString(!VehicleComponent.IsMountedToVehicle(gi, npc))
                        + ", en combate=" + ToString(NPCPuppet.IsInCombat(npc)), "Spawner");
                }
                ArrayErase(this.m_carOutIDs, i);
                ArrayErase(this.m_carOutAt, i);
                ArrayErase(this.m_carOutSent, i);
                ArrayErase(this.m_carOutOnFoot, i);
            }
            i -= 1;
        }
    }

    private func CrewCarHit(player: ref<PlayerPuppet>) {
        let gi: GameInstance = this.GetGameInstance();
        let car: ref<VehicleObject> = GameInstance.FindEntityByID(gi, this.m_carHitID) as VehicleObject;
        let det: ref<GRDetection> = GRDetection.Get(gi);
        if !IsDefined(car) || !IsDefined(det) {
            return;
        }
        let k: Int32 = -1;
        let q: Int32 = 0;
        while q < ArraySize(this.m_retreatCars) {
            if this.m_retreatCars[q] == this.m_carHitID {
                k = q;
            }
            q += 1;
        }
        if k < 0 {
            let m: Int32 = 0;
            while m < ArraySize(this.m_entityIDs) {
                let member: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[m]) as ScriptedPuppet;
                if IsDefined(member) && !GRDetection.IsNeutralized(member) && VehicleComponent.IsMountedToVehicle(gi, member) {
                    let seat: MountingInfo = GameInstance.GetMountingFacility(gi).GetMountingInfoSingleWithObjects(member);
                    if seat.parentId == this.m_carHitID {
                        this.RecordRaidHitByV(this.m_entityIDs[m]);
                        return;
                    }
                }
                m += 1;
            }
            return;
        }
        let side: Int32 = this.m_retreatSide[k];
        if side == 1 && !this.m_leaveRival {
            GRDebugLog(gi, "Auto tiroteado: auto " + IntToString(k + 1) + " es de la policia o Militech, sin cambios", "Spawner");
            return;
        }
        let crew: array<EntityID>;
        let r: Int32 = 0;
        while r < ArraySize(this.m_retreatRiders) {
            let rider: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_retreatRiders[r]) as ScriptedPuppet;
            if this.m_retreatRiderCar[r] == k && IsDefined(rider) && !GRDetection.IsNeutralized(rider) {
                ArrayPush(crew, this.m_retreatRiders[r]);
            }
            r += 1;
        }
        if ArraySize(crew) == 0 {
            GRDebugLog(gi, "Auto tiroteado: auto " + IntToString(k + 1) + " sin gente en la lista (estado " + IntToString(this.m_retreatState[k]) + ")", "Spawner");
            return;
        }
        let dist: Float = Vector4.Distance(car.GetWorldPosition(), player.GetWorldPosition());
        let flat: Bool = VehicleComponent.HasFlatTire(gi, this.m_carHitID);
        if dist > 60.0 && !flat {
            GRDebugLog(gi, "Auto tiroteado: a " + IntToString(Cast<Int32>(dist)) + " m de V y sin rueda pinchada, sigue su camino", "Spawner");
            return;
        }
        this.m_leaveHit = side + 1;
        this.TurnLeavers();
        car.ForceBrakesUntilStoppedOrFor(4.0);
        let now: Float = this.Now();
        for id in crew {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, id) as ScriptedPuppet;
            this.StopBoarding(npc);
            this.RestartLeftClock(id);
            if !det.KeepGrudge(id) && !ArrayContains(this.m_grudgeIDs, id) {
                ArrayPush(this.m_grudgeIDs, id);
                ArrayPush(this.m_grudgeSide, side == 3 ? -1 : side);
                ArrayPush(this.m_grudgeCalm, 0.0);
            }
            // 2026-12-30 (ambush #655, RedFalcon: "they stood there"): her seat is dropped below, so she counts as fighting
            // even if she never gets into combat. At -1 (on the way home) nothing ever sent her off again.
            let g: Int32 = ArrayFindFirst(this.m_grudgeIDs, id);
            if g >= 0 {
                this.m_grudgeCalm[g] = 0.0;
            }
            if !ArrayContains(this.m_carOutIDs, id) {
                ArrayPush(this.m_carOutIDs, id);
                ArrayPush(this.m_carOutAt, now);
                ArrayPush(this.m_carOutSent, false);
                ArrayPush(this.m_carOutOnFoot, 0.0);
            }
        }
        this.m_retreatState[k] = 2;
        GRDebugLog(gi, "Auto tiroteado: V a " + IntToString(Cast<Int32>(dist)) + " m, rueda pinchada=" + ToString(flat) + ", "
            + IntToString(ArraySize(crew)) + " se bajan a pelear", "Spawner");
    }

    // A leaving survivor fights V again: his 5 min clean-up limit starts over (ambush #682 was deleted 85 s into the new fight).
    public func RestartLeftClock(id: EntityID) {
        let left: Int32 = this.LeftoverIndex(id);
        if left >= 0 {
            this.m_leftSince[left] = this.Now();
        }
    }

    // Neutral to V for the way home, or hostile if V attacked his side.
    private func LeaveAttitude(npc: ref<ScriptedPuppet>, player: ref<PlayerPuppet>) {
        if IsDefined(npc.GetAttitudeAgent()) && IsDefined(player.GetAttitudeAgent())
            && NotEquals(GameObject.GetAttitudeBetween(npc, player), EAIAttitude.AIA_Friendly) {
            npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(),
                ArrayContains(this.m_grudgeIDs, npc.GetEntityID()) ? EAIAttitude.AIA_Hostile : EAIAttitude.AIA_Neutral);
        }
    }

    // Once a second. On foot: if his own senses put him in combat he drops the way home and fights; 10 s out of combat and
    // he leaves again. In a car: neutral, so the car leaves instead of turning on V.
    // 2026-12-29 (convoy war #659 vs #657; RedFalcon: "being seen a second time keeps them on me"): the game kept him in
    // combat for minutes with V out of his reach. Same rule as the first time: nobody fighting V saw V for 30 s = calm, leave.
    private func TickGrudge() {
        this.TurnLeavers();
        this.CatchLeaverFights();
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        if ArraySize(this.m_grudgeIDs) == 0 || !IsDefined(player) || !IsDefined(player.GetAttitudeAgent()) {
            return;
        }
        let now: Float = this.Now();
        let fighting: Bool = false;
        let seen: Bool = false;
        let f: Int32 = 0;
        while f < ArraySize(this.m_grudgeIDs) {
            let fighter: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_grudgeIDs[f]) as ScriptedPuppet;
            if this.m_grudgeCalm[f] >= 0.0 && IsDefined(fighter) && !GRDetection.IsNeutralized(fighter) && !GRDetection.Runs(gi, this.m_grudgeIDs[f]) {
                fighting = true;
                if this.GuardSeesPlayer(fighter, player) {
                    seen = true;
                }
            }
            f += 1;
        }
        if seen {
            this.m_grudgeSeenAt = now;
        }
        if fighting && NotEquals(seen, this.m_grudgeSeen) {
            GRDebugLog(gi, seen ? "Redada: los supervivientes que pelean ven a V" : "Redada: ningun superviviente que pelea ve ya a V", "Spawner");
        }
        this.m_grudgeSeen = seen;
        let i: Int32 = ArraySize(this.m_grudgeIDs) - 1;
        while i >= 0 {
            let id: EntityID = this.m_grudgeIDs[i];
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, id) as ScriptedPuppet;
            let puppet: ref<NPCPuppet> = npc as NPCPuppet;
            if !IsDefined(puppet) || GRDetection.IsNeutralized(npc) || GRDetection.Runs(gi, id) {
                let det: ref<GRDetection> = GRDetection.Get(gi);
                if this.m_grudgeSide[i] < 0 && IsDefined(puppet) && IsDefined(det) {
                    det.KeepGrudge(id);
                }
                ArrayErase(this.m_grudgeIDs, i);
                ArrayErase(this.m_grudgeSide, i);
                ArrayErase(this.m_grudgeCalm, i);
            } else if VehicleComponent.IsMountedToVehicle(gi, npc) {
                if IsDefined(npc.GetAttitudeAgent()) && Equals(GameObject.GetAttitudeBetween(npc, player), EAIAttitude.AIA_Hostile) {
                    npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Neutral);
                }
            } else if NPCPuppet.IsInCombat(puppet) && this.m_grudgeCalm[i] < 0.0 && !this.GuardSeesPlayer(npc, player) && !this.HitByVLately(id) {
                // 2026-12-29: in someone else's fight (a shootout started 11 s after the ambush). He defends himself; only
                // seeing V or being hit by V counts as noticing V.
            } else if NPCPuppet.IsInCombat(puppet) {
                if this.m_grudgeCalm[i] < 0.0 {
                    this.m_grudgeSeenAt = now;
                    this.RestartLeftClock(id);
                    this.StopRunHome(id);
                    this.DropRider(id);
                    puppet.GetAIControllerComponent().CancelOrInterruptCommand(n"AIMountCommand", true, false);
                    puppet.GetAIControllerComponent().CancelOrInterruptCommand(n"AIMoveToCommand", true, false);
                    GRDebugLog(gi, "Redada: superviviente detecta a V y vuelve a pelear: " + TDBID.ToStringDEBUG(npc.GetRecordID()) + "#" + EntityID.ToDebugString(id)
                        + " a " + IntToString(Cast<Int32>(Vector4.Distance(npc.GetWorldPosition(), player.GetWorldPosition()))) + " m", "Spawner");
                }
                this.m_grudgeCalm[i] = 0.0;
                if now - this.m_grudgeSeenAt >= GRSpawner.HideSeconds() {
                    StatusEffectHelper.ApplyStatusEffect(npc, t"BaseStatusEffect.MemoryWipeExitCombat");
                    this.RetreatCalm(npc);
                    this.GrudgeLeave(npc, i, "60 s sin ver a V");
                }
            } else {
                this.LeaveAttitude(npc, player);
                // The run ended (arrived, or stuck for good) and he is still here: again from where he stands.
                let homeRoutes: ref<GRWalkRoutes> = GRWalkRoutes.Get(gi);
                if this.m_grudgeCalm[i] < 0.0 && ArrayContains(this.m_runHomeIDs, id) && IsDefined(homeRoutes) && !homeRoutes.IsWalking(id) {
                    this.RunHome(npc, this.m_grudgeSide[i]);
                }
                if this.m_grudgeCalm[i] == 0.0 {
                    this.m_grudgeCalm[i] = now;
                } else if this.m_grudgeCalm[i] > 0.0 && this.m_grudgeSide[i] < 0 && now - this.m_grudgeSeenAt < GRSpawner.HideSeconds() && this.CrewMateFights(id) {
                    // Out of the fight while the rest of the car's crew is still in it: they leave together.
                    this.m_grudgeCalm[i] = now;
                } else if this.m_grudgeCalm[i] > 0.0 && now - this.m_grudgeCalm[i] >= 10.0 {
                    this.GrudgeLeave(npc, i, "10 s fuera de combate");
                }
            }
            i -= 1;
        }
    }

    // 2026-12-30 (convoy war #660 vs #687; RedFalcon: "i hid from tyger claws and they seem stuck"): the winners, neutral and
    // driving home, got out and fought V without a hit by V on record. On no list, so hiding from them never ended it.
    // Whoever is on foot and really fights V joins the hostile ones; police and Militech keep their own rules.
    private func CatchLeaverFights() {
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        if !IsDefined(player) {
            return;
        }
        let i: Int32 = ArraySize(this.m_leaveIDs) - 1;
        while i >= 0 {
            let id: EntityID = this.m_leaveIDs[i];
            let side: Int32 = this.m_leaveSide[i];
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, id) as ScriptedPuppet;
            if (side != 1 || this.m_leaveRival) && IsDefined(npc) && !GRDetection.IsNeutralized(npc) && !GRDetection.Runs(gi, id)
                && !ArrayContains(this.m_grudgeIDs, id) && !VehicleComponent.IsMountedToVehicle(gi, npc) && this.FightsV(npc, player) {
                GRDebugLog(gi, "Redada: uno que ya se iba pelea con V sin que V le diera, se sigue hasta que lo pierda: "
                    + TDBID.ToStringDEBUG(npc.GetRecordID()) + "#" + EntityID.ToDebugString(id) + " (bando " + IntToString(side) + ", a "
                    + IntToString(Cast<Int32>(Vector4.Distance(npc.GetWorldPosition(), player.GetWorldPosition()))) + " m)", "Spawner");
                this.StopRunHome(id);
                this.StopBoarding(npc);
                this.RestartLeftClock(id);
                ArrayPush(this.m_grudgeIDs, id);
                ArrayPush(this.m_grudgeSide, side == 3 ? -1 : side);
                ArrayPush(this.m_grudgeCalm, 0.0);
                this.m_grudgeSeenAt = this.Now();
                ArrayErase(this.m_leaveIDs, i);
                ArrayErase(this.m_leaveSide, i);
            }
            i -= 1;
        }
    }

    // In combat, hostile to V and V is among his threats.
    private func FightsV(npc: ref<ScriptedPuppet>, player: ref<PlayerPuppet>) -> Bool {
        let tracker: ref<TargetTrackerComponent> = npc.GetTargetTrackerComponent();
        if !IsDefined(tracker) || !NPCPuppet.IsInCombat(npc)
            || NotEquals(GameObject.GetAttitudeBetween(npc, player), EAIAttitude.AIA_Hostile) {
            return false;
        }
        let foes: array<TrackedLocation> = tracker.GetHostileThreats(false);
        for foe in foes {
            let target: ref<GameObject> = foe.entity as GameObject;
            if IsDefined(target) && target.IsPlayer() {
                return true;
            }
        }
        return false;
    }

    private func CrewMateFights(id: EntityID) -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        for mateID in this.m_carCrewIDs {
            if mateID != id {
                let mate: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, mateID) as ScriptedPuppet;
                if IsDefined(mate) && !GRDetection.IsNeutralized(mate) && !GRDetection.Runs(gi, mateID) && NPCPuppet.IsInCombat(mate) {
                    return true;
                }
            }
        }
        return false;
    }

    // Survivor `i` heads home again: back to a car of his side, or on foot.
    private func GrudgeLeave(npc: ref<ScriptedPuppet>, i: Int32, why: String) {
        // Calm again: the grace before he may vanish starts over.
        let again: Int32 = this.LeftoverIndex(npc.GetEntityID());
        if again >= 0 {
            this.m_leftSince[again] = this.Now();
        }
        this.m_grudgeCalm[i] = -1.0;
        this.StopRunHome(npc.GetEntityID());
        if this.m_grudgeSide[i] < 0 {
            // Ambush crew: back to their car, else TickLeftovers sends him off again.
            if this.BoardOwnCar(npc) {
                GRDebugLog(this.GetGameInstance(), "Emboscada: superviviente pierde a V y vuelve a su auto (" + why + "): " + EntityID.ToDebugString(npc.GetEntityID()), "Spawner");
                return;
            }
            let left: Int32 = this.LeftoverIndex(npc.GetEntityID());
            if left >= 0 {
                this.m_leftSent[left] = false;
            }
            GRDebugLog(this.GetGameInstance(), "Emboscada: superviviente pierde a V y se va otra vez (" + why + "): " + EntityID.ToDebugString(npc.GetEntityID()), "Spawner");
            return;
        }
        let car: Int32 = this.GrudgeBoard(npc, this.m_grudgeSide[i]);
        if car < 0 {
            this.RetreatOnFoot(npc, this.m_grudgeSide[i]);
        }
        GRDebugLog(this.GetGameInstance(), "Redada: superviviente pierde a V y se va otra vez (" + why + ", "
            + (car < 0 ? "a pie" : "al auto " + IntToString(car + 1)) + "): " + EntityID.ToDebugString(npc.GetEntityID()), "Spawner");
    }

    // Sends him to the nearest car of his side from this raid within 60 m that still runs, has a free seat and hasn't left
    // (one that gave up for want of a crew boards again). Its index in m_retreatCars, -1 if there is none.
    private func GrudgeBoard(npc: ref<ScriptedPuppet>, side: Int32) -> Int32 {
        let gi: GameInstance = this.GetGameInstance();
        let id: EntityID = npc.GetEntityID();
        // m_heldCars can still be an older raid's if this one had no cars.
        if !ArrayContains(this.m_heldNPCs, id) {
            return -1;
        }
        let best: Int32 = -1;
        let bestK: Int32 = -1;
        let bestSeat: CName;
        let bestD: Float = 60.0;
        let h: Int32 = 0;
        while h < ArraySize(this.m_heldCars) {
            let car: ref<VehicleObject> = GameInstance.FindEntityByID(gi, this.m_heldCars[h]) as VehicleObject;
            if this.m_heldCarSide[h] == side && IsDefined(car) && !car.IsDestroyed() && !this.CarIsFlipped(car) {
                let k: Int32 = -1;
                let q: Int32 = 0;
                while q < ArraySize(this.m_retreatCars) {
                    if this.m_retreatCars[q] == this.m_heldCars[h] {
                        k = q;
                    }
                    q += 1;
                }
                let free: Bool = k < 0 || this.m_retreatState[k] == 0
                    || (this.m_retreatState[k] == 2 && !IsDefined(VehicleComponent.GetDriverMounted(gi, this.m_heldCars[h])));
                let d: Float = Vector4.Distance(car.GetWorldPosition(), npc.GetWorldPosition());
                if free && d < bestD {
                    let seats: array<CName> = GRConvoySeats(this.m_heldCarRecord[h]);
                    let n: Int32 = 0;
                    let found: Bool = false;
                    while n < ArraySize(seats) && !found {
                        let taken: Bool = false;
                        let t: Int32 = 0;
                        while t < ArraySize(this.m_retreatRiders) {
                            if k >= 0 && this.m_retreatRiderCar[t] == k && Equals(this.m_retreatRiderSeat[t], seats[n]) {
                                taken = true;
                            }
                            t += 1;
                        }
                        if !taken {
                            found = true;
                            best = h;
                            bestK = k;
                            bestSeat = seats[n];
                            bestD = d;
                        }
                        n += 1;
                    }
                }
            }
            h += 1;
        }
        if best < 0 {
            return -1;
        }
        if bestK < 0 {
            bestK = ArraySize(this.m_retreatCars);
            ArrayPush(this.m_retreatCars, this.m_heldCars[best]);
            ArrayPush(this.m_retreatSide, side);
            ArrayPush(this.m_retreatState, 0);
            ArrayPush(this.m_retreatSince, this.Now());
            ArrayPush(this.m_retreatNudge, 0);
            ArrayPush(this.m_retreatFlipAt, 0.0);
            ArrayPush(this.m_retreatFrom, Vector4.EmptyVector());
        } else if this.m_retreatState[bestK] == 2 {
            this.m_retreatState[bestK] = 0;
            this.m_retreatSince[bestK] = this.Now();
            this.m_retreatNudge[bestK] = 0;
            this.m_retreatFlipAt[bestK] = 0.0;
        }
        this.DropRider(id);
        ArrayPush(this.m_retreatRiders, id);
        ArrayPush(this.m_retreatRiderCar, bestK);
        ArrayPush(this.m_retreatRiderSeat, bestSeat);
        this.OrderBoard(npc, this.m_heldCars[best], bestSeat);
        return bestK;
    }

    // Walkable points beside a car (both sides, behind, ahead).
    private func CarSideSpots(car: ref<VehicleObject>) -> array<Vector4> {
        let spots: array<Vector4>;
        let nav: ref<NavigationSystem> = GameInstance.GetNavigationSystem(this.GetGameInstance());
        let pos: Vector4 = car.GetWorldPosition();
        let ahead: Vector4 = car.GetWorldForward();
        let side: Vector4 = car.GetWorldRight();
        let offs: array<Vector4> = [side * -2.5, side * 2.5, ahead * -4.0, ahead * 4.0];
        for off in offs {
            let raw: Vector4 = pos + off;
            raw.Z = pos.Z + 1.5;
            let spot: Vector4 = nav.GetNearestNavmeshPointBelowOnlyHumanNavmesh(raw, 2.0, 5);
            if !Vector4.IsZero(spot) && AbsF(spot.Z - pos.Z) < 2.5 {
                ArrayPush(spots, spot);
            }
        }
        return spots;
    }

    // 2026-12-29 (ambush #581, RedFalcon: "he froze on top of a shpping container and just teleported in"): an order to
    // board a car the NPC can't walk to makes the game teleport him into the seat, like any unreachable move order.
    // True too when he is right beside it, or when there is no walking map around the car to judge by.
    private func CanReachCar(npc: ref<ScriptedPuppet>, car: ref<VehicleObject>) -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        let from: Vector4 = npc.GetWorldPosition();
        let carPos: Vector4 = car.GetWorldPosition();
        if Vector4.Distance2D(from, carPos) < 6.0 && AbsF(from.Z - carPos.Z) < 1.5 {
            return true;
        }
        let spots: array<Vector4> = this.CarSideSpots(car);
        if ArraySize(spots) == 0 {
            return true;
        }
        for spot in spots {
            if GRCanWalk(gi, from, spot) {
                return true;
            }
        }
        return false;
    }

    // The order to walk to a retreat car and get in; someone who can't walk there waits for TickCutOffRiders instead.
    private func OrderBoard(npc: ref<ScriptedPuppet>, carID: EntityID, seat: CName) {
        let car: ref<VehicleObject> = GameInstance.FindEntityByID(this.GetGameInstance(), carID) as VehicleObject;
        let cutOff: Bool = IsDefined(car) && !this.CanReachCar(npc, car);
        this.MarkCutOff(npc.GetEntityID(), cutOff);
        if cutOff {
            GRDebugLog(this.GetGameInstance(), "Retirada: sin camino a pie al auto (a "
                + IntToString(Cast<Int32>(Vector4.Distance(npc.GetWorldPosition(), car.GetWorldPosition()))) + " m), se espera a que V no mire: "
                + EntityID.ToDebugString(npc.GetEntityID()), "Spawner");
            return;
        }
        let i: Int32 = ArraySize(this.m_boardAtIDs) - 1;
        while i >= 0 {
            if this.m_boardAtIDs[i] == npc.GetEntityID() {
                ArrayErase(this.m_boardAtIDs, i);
                ArrayErase(this.m_boardAtPos, i);
                ArrayErase(this.m_boardAtStalls, i);
            }
            i -= 1;
        }
        if !IsDefined(car) || !this.RunToCar(npc, car) {
            this.SendBoard(npc, carID, seat, false);
        }
    }

    // 2026-12-30 (RedFalcon: "maybe we should have them run to the car too instead of walking"): the game's boarding order
    // only walks (43 m took ambush #655 54 s). From 8 m on they sprint to the nearest side of the car; TickCarRunners sends
    // the boarding order there. NCPD, Militech and Barghest raid forces still walk. False = he walks with the plain order.
    private func RunToCar(npc: ref<ScriptedPuppet>, car: ref<VehicleObject>) -> Bool {
        let id: EntityID = npc.GetEntityID();
        ArrayRemove(this.m_runCarIDs, id);
        let h: Int32 = ArrayFindFirst(this.m_heldNPCs, id);
        if h >= 0 && this.m_heldNPCSide[h] == 1 && !this.IsConvoyRivalMode() && !this.m_leaveRival {
            return false;
        }
        let from: Vector4 = npc.GetWorldPosition();
        if Vector4.Distance(from, car.GetWorldPosition()) < 8.0 {
            return false;
        }
        let best: Vector4 = Vector4.EmptyVector();
        let bestD: Float = 99999.0;
        let spots: array<Vector4> = this.CarSideSpots(car);
        for spot in spots {
            let d: Float = Vector4.Distance(from, spot);
            if d < bestD && GRCanWalk(this.GetGameInstance(), from, spot) {
                bestD = d;
                best = spot;
            }
        }
        if Vector4.IsZero(best) {
            return false;
        }
        this.RetreatCalm(npc);
        this.DropBoardOrder(npc);
        GRMoveTo(npc as NPCPuppet, best, moveMovementType.Sprint, 1.0);
        ArrayPush(this.m_runCarIDs, id);
        return true;
    }

    // Every second: whoever ran to the car and is there gets the boarding order.
    private func TickCarRunners() {
        let gi: GameInstance = this.GetGameInstance();
        let i: Int32 = ArraySize(this.m_runCarIDs) - 1;
        while i >= 0 {
            let id: EntityID = this.m_runCarIDs[i];
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, id) as ScriptedPuppet;
            let r: Int32 = ArrayFindFirst(this.m_retreatRiders, id);
            let k: Int32 = r >= 0 ? this.m_retreatRiderCar[r] : -1;
            if !IsDefined(npc) || GRDetection.IsNeutralized(npc) || k < 0 || k >= ArraySize(this.m_retreatState)
                || this.m_retreatState[k] != 0 || VehicleComponent.IsMountedToVehicle(gi, npc) {
                ArrayErase(this.m_runCarIDs, i);
            } else {
                let car: ref<VehicleObject> = GameInstance.FindEntityByID(gi, this.m_retreatCars[k]) as VehicleObject;
                if IsDefined(car) && Vector4.Distance(npc.GetWorldPosition(), car.GetWorldPosition()) < 6.0 {
                    ArrayErase(this.m_runCarIDs, i);
                    npc.GetAIControllerComponent().CancelOrInterruptCommand(n"AIMoveToCommand", true, false);
                    this.SendBoard(npc, this.m_retreatCars[k], this.m_retreatRiderSeat[r], false);
                }
            }
            i -= 1;
        }
    }

    private func SendBoard(npc: ref<ScriptedPuppet>, carID: EntityID, seat: CName, instant: Bool) {
        let data: ref<MountEventData> = new MountEventData();
        data.slotName = seat;
        data.mountParentEntityId = carID;
        data.isInstant = instant;
        data.ignoreHLS = true;
        let mount: ref<AIMountCommand> = new AIMountCommand();
        mount.mountData = data;
        npc.GetAIControllerComponent().SendCommand(mount);
    }

    private func DropBoardOrder(npc: ref<ScriptedPuppet>) {
        if IsDefined(npc.GetAIControllerComponent()) {
            npc.GetAIControllerComponent().CancelOrInterruptCommand(n"AIMountCommand", true, false);
        }
    }

    private func WalkToCar(npc: ref<ScriptedPuppet>, car: ref<VehicleObject>) {
        let spots: array<Vector4> = this.CarSideSpots(car);
        let from: Vector4 = npc.GetWorldPosition();
        let best: Vector4 = car.GetWorldPosition();
        let bestD: Float = 99999.0;
        for spot in spots {
            let d: Float = Vector4.Distance(from, spot);
            if d < bestD && GRCanWalk(this.GetGameInstance(), from, spot) {
                bestD = d;
                best = spot;
            }
        }
        GRMoveTo(npc as NPCPuppet, best, moveMovementType.Walk, 1.0);
    }

    // Boarding rounds (6 s apart) in a row in which he moved less than 2 m. Call once per round.
    private func RiderStalls(npc: ref<ScriptedPuppet>) -> Int32 {
        let id: EntityID = npc.GetEntityID();
        let pos: Vector4 = npc.GetWorldPosition();
        let i: Int32 = 0;
        while i < ArraySize(this.m_boardAtIDs) {
            if this.m_boardAtIDs[i] == id {
                this.m_boardAtStalls[i] = Vector4.Distance(pos, this.m_boardAtPos[i]) < 2.0 ? this.m_boardAtStalls[i] + 1 : 0;
                this.m_boardAtPos[i] = pos;
                return this.m_boardAtStalls[i];
            }
            i += 1;
        }
        ArrayPush(this.m_boardAtIDs, id);
        ArrayPush(this.m_boardAtPos, pos);
        ArrayPush(this.m_boardAtStalls, 0);
        return 0;
    }

    private func MarkCutOff(id: EntityID, cutOff: Bool) {
        let i: Int32 = ArraySize(this.m_cutOffIDs) - 1;
        while i >= 0 {
            if this.m_cutOffIDs[i] == id {
                if cutOff {
                    return;
                }
                ArrayErase(this.m_cutOffIDs, i);
                ArrayErase(this.m_cutOffUnseen, i);
            }
            i -= 1;
        }
        if cutOff {
            ArrayPush(this.m_cutOffIDs, id);
            ArrayPush(this.m_cutOffUnseen, 0.0);
        }
    }

    // Riders who can't walk to their car: seated at once when V hasn't seen them for 1 s (5 s while V faces them) and
    // doesn't see the car from close by. If V never looks away, the car leaves or gives up as usual and they stay put.
    private func TickCutOffRiders() {
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        let i: Int32 = ArraySize(this.m_cutOffIDs) - 1;
        while i >= 0 {
            let id: EntityID = this.m_cutOffIDs[i];
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, id) as ScriptedPuppet;
            let rider: Int32 = -1;
            let r: Int32 = 0;
            while r < ArraySize(this.m_retreatRiders) {
                if this.m_retreatRiders[r] == id {
                    rider = r;
                }
                r += 1;
            }
            let k: Int32 = rider >= 0 ? this.m_retreatRiderCar[rider] : -1;
            let done: Bool = !IsDefined(npc) || !IsDefined(player) || k < 0 || k >= ArraySize(this.m_retreatState);
            if !done {
                done = this.m_retreatState[k] != 0 || GRDetection.IsNeutralized(npc) || VehicleComponent.IsMountedToVehicle(gi, npc);
            }
            if done {
                ArrayErase(this.m_cutOffIDs, i);
                ArrayErase(this.m_cutOffUnseen, i);
            } else {
                let car: ref<VehicleObject> = GameInstance.FindEntityByID(gi, this.m_retreatCars[k]) as VehicleObject;
                let pos: Vector4 = npc.GetWorldPosition();
                if !IsDefined(car) || this.IsBodySeen(player, pos) {
                    this.m_cutOffUnseen[i] = 0.0;
                } else {
                    if this.m_cutOffUnseen[i] <= 0.0 {
                        this.m_cutOffUnseen[i] = this.Now();
                    }
                    let carPos: Vector4 = car.GetWorldPosition();
                    let carNear: Bool = Vector4.Distance(carPos, player.GetWorldPosition()) < 25.0 && this.IsBodySeen(player, carPos);
                    if this.Now() - this.m_cutOffUnseen[i] >= (this.IsInView(player, pos) ? 5.0 : 1.0) && !carNear {
                        this.m_cutOffUnseen[i] = 0.0;
                        this.RetreatCalm(npc);
                        this.SendBoard(npc, this.m_retreatCars[k], this.m_retreatRiderSeat[rider], true);
                        GRDebugLog(gi, "Retirada: sin camino a pie o quieto, se lo sienta sin que V mire (" + NameToString(this.m_retreatRiderSeat[rider]) + "): "
                            + EntityID.ToDebugString(id), "Spawner");
                    }
                }
            }
            i -= 1;
        }
    }

    private func DropRider(id: EntityID) {
        let r: Int32 = ArraySize(this.m_retreatRiders) - 1;
        while r >= 0 {
            if this.m_retreatRiders[r] == id {
                ArrayErase(this.m_retreatRiders, r);
                ArrayErase(this.m_retreatRiderCar, r);
                ArrayErase(this.m_retreatRiderSeat, r);
            }
            r -= 1;
        }
    }

    // 2026-12-29 (convoy war #674 vs #642; RedFalcon: "that last wraith was not near the fighting"): log only, every 6 s,
    // who is more than 20 m from V and from the nearest enemy.
    private func LogStragglers() {
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        if !IsDefined(player) {
            return;
        }
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[i]) as ScriptedPuppet;
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && !GRDetection.Runs(gi, this.m_entityIDs[i]) {
                let pos: Vector4 = npc.GetWorldPosition();
                let toV: Float = Vector4.Distance(pos, player.GetWorldPosition());
                let toEnemy: Float = 9999.0;
                let j: Int32 = 0;
                while j < ArraySize(this.m_entityIDs) {
                    if this.m_sides[j] != this.m_sides[i] {
                        let enemy: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[j]) as ScriptedPuppet;
                        if IsDefined(enemy) && !GRDetection.IsNeutralized(enemy) {
                            toEnemy = MinF(toEnemy, Vector4.Distance(pos, enemy.GetWorldPosition()));
                        }
                    }
                    j += 1;
                }
                if toV > 20.0 && toEnemy > 20.0 {
                    let weapon: ref<WeaponObject> = ScriptedPuppet.GetWeaponRight(npc);
                    let speed: Vector4 = npc.GetVelocity();
                    GRDebugLog(gi, (this.m_raidMode ? "Redada" : "Emboscada") + ": lejos de la pelea: " + TDBID.ToStringDEBUG(npc.GetRecordID()) + "#" + EntityID.ToDebugString(this.m_entityIDs[i])
                        + " (bando " + IntToString(this.m_sides[i]) + "), a " + IntToString(Cast<Int32>(toV)) + " m de V, enemigo mas cercano "
                        + (toEnemy < 9999.0 ? "a " + IntToString(Cast<Int32>(toEnemy)) + " m" : "ninguno") + ", " + FloatToStringPrec(Vector4.Length(speed), 1)
                        + " m/s, en combate=" + ToString(NPCPuppet.IsInCombat(npc as NPCPuppet)) + ", estado "
                        + EnumValueToString("gamedataNPCHighLevelState", Cast<Int64>(EnumInt(npc.GetHighLevelStateFromBlackboard())))
                        + ", hostil a V=" + ToString(Equals(GameObject.GetAttitudeTowards(npc, player), EAIAttitude.AIA_Hostile))
                        + ", ve a V=" + ToString(this.GuardSeesPlayer(npc, player)) + ", arma "
                        + (IsDefined(weapon) ? TDBID.ToStringDEBUG(ItemID.GetTDBID(weapon.GetItemID())) : "ninguna"), "Spawner");
                }
            }
            i += 1;
        }
    }

    private func ProvokeRaid(now: Float) {
        if this.m_provokeAmbush != this.m_ambushStart {
            this.m_provokeAmbush = this.m_ambushStart;
            this.m_provokeCount = 0;
            this.m_provokeAt = now;
        }
        if this.m_provokeCount >= 10 || now - this.m_provokeAt < 3.0 {
            return;
        }
        this.m_provokeAt = now;
        let provoked: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
            if IsDefined(npc) && IsDefined(npc.GetAttitudeAgent()) && !GRDetection.IsNeutralized(npc) && !NPCPuppet.IsInCombat(npc)
                && !GRDetection.Runs(this.GetGameInstance(), this.m_entityIDs[i]) {
                let nearest: ref<ScriptedPuppet>;
                let best: Float = 9999.0;
                let j: Int32 = 0;
                while j < ArraySize(this.m_entityIDs) {
                    if this.m_sides[j] != this.m_sides[i] {
                        let enemy: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[j]) as ScriptedPuppet;
                        if IsDefined(enemy) && IsDefined(enemy.GetAttitudeAgent()) && !GRDetection.IsNeutralized(enemy)
                            && !GRDetection.RunsForGood(this.GetGameInstance(), this.m_entityIDs[j]) {
                            npc.GetAttitudeAgent().SetAttitudeTowards(enemy.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                            enemy.GetAttitudeAgent().SetAttitudeTowards(npc.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                            let d: Float = Vector4.Distance(npc.GetWorldPosition(), enemy.GetWorldPosition());
                            if d < best {
                                best = d;
                                nearest = enemy;
                            }
                        }
                    }
                    j += 1;
                }
                if IsDefined(nearest) {
                    // 2026-12-14 (RedFalcon: raid #507 stood "behind some half walls and hills" near each other):
                    // InjectThreat does nothing for a threat already listed, so the enemy's current position is
                    // added straight to the tracker instead.
                    let tracker: ref<TargetTrackerComponent> = npc.GetTargetTrackerComponent();
                    if IsDefined(tracker) {
                        tracker.AddThreat(nearest, true, nearest.GetWorldPosition(), 1.0, -1.0, false);
                    } else {
                        TargetTrackingExtension.InjectThreat(npc, nearest);
                    }
                    StimBroadcasterComponent.SendStimDirectly(nearest, gamedataStimType.CombatHit, npc);
                    provoked += 1;
                }
            }
            i += 1;
        }
        if provoked > 0 {
            this.m_provokeCount += 1;
            GRLog("Redada: " + IntToString(provoked) + " NPC fuera de combate, provocados contra el otro bando (" + IntToString(this.m_provokeCount) + "/10)");
        }
    }

    // Convoy riders spawn ~160 m out, where the game switches NPC senses off (LOD); the stronghold guards needed the
    // same fix (KeepSensesAwake). For every living raid NPC: senses on (and kept on), target tracker on, and the nearest
    // enemy of the other side added straight to its threat list (AddThreat, not InjectThreat, which skips a threat that
    // is already listed) plus a CombatHit stim. The log counts what was off, to confirm the cause.
    private func RaidWakeAll(step: Int32) {
        let gi: GameInstance = this.GetGameInstance();
        let sensesOff: Int32 = 0;
        let trackerOff: Int32 = 0;
        let fighting: Int32 = 0;
        let threats: Int32 = 0;
        let alive: Int32 = 0;
        let sideAlive: array<Int32> = [0, 0];
        let sideCombat: array<Int32> = [0, 0];
        let sideNoThreat: array<Int32> = [0, 0];
        let closest: Float = 9999.0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[i]) as ScriptedPuppet;
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && !GRDetection.Runs(gi, this.m_entityIDs[i]) {
                alive += 1;
                let sd: Int32 = this.m_sides[i] == 0 ? 0 : 1;
                sideAlive[sd] += 1;
                let senses: ref<SenseComponent> = npc.GetSensesComponent();
                if IsDefined(senses) {
                    if !senses.IsEnabled() {
                        sensesOff += 1;
                    }
                    senses.IgnoreLODChange(true);
                    senses.Toggle(true);
                }
                let tracker: ref<TargetTrackerComponent> = npc.GetTargetTrackerComponent();
                if IsDefined(tracker) && !tracker.IsEnabled() {
                    tracker.Toggle(true);
                    trackerOff += 1;
                }
                if NPCPuppet.IsInCombat(npc) {
                    fighting += 1;
                    sideCombat[sd] += 1;
                }
                if IsDefined(tracker) {
                    let listed: array<TrackedLocation> = tracker.GetHostileThreats(false);
                    if ArraySize(listed) == 0 {
                        sideNoThreat[sd] += 1;
                    }
                }
                let nearest: ref<ScriptedPuppet>;
                let best: Float = 9999.0;
                let j: Int32 = 0;
                while j < ArraySize(this.m_entityIDs) {
                    if this.m_sides[j] != this.m_sides[i] {
                        let enemy: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[j]) as ScriptedPuppet;
                        if IsDefined(enemy) && !GRDetection.IsNeutralized(enemy) && !GRDetection.RunsForGood(gi, this.m_entityIDs[j]) {
                            let d: Float = Vector4.Distance(npc.GetWorldPosition(), enemy.GetWorldPosition());
                            if d < best {
                                best = d;
                                nearest = enemy;
                            }
                        }
                    }
                    j += 1;
                }
                if best < closest {
                    closest = best;
                }
                if IsDefined(nearest) && IsDefined(tracker) {
                    if IsDefined(npc.GetAttitudeAgent()) && IsDefined(nearest.GetAttitudeAgent()) {
                        npc.GetAttitudeAgent().SetAttitudeTowards(nearest.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                        nearest.GetAttitudeAgent().SetAttitudeTowards(npc.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                    }
                    tracker.AddThreat(nearest, true, nearest.GetWorldPosition(), 1.0, -1.0, false);
                    StimBroadcasterComponent.SendStimDirectly(nearest, gamedataStimType.CombatHit, npc);
                    threats += 1;
                }
            }
            i += 1;
        }
        if step <= 3 {
            GRDebugLog(gi, "Redada: despertar " + IntToString(step) + "/3 | vivos " + IntToString(alive) + ", sentidos apagados " + IntToString(sensesOff)
                + ", rastreador apagado " + IntToString(trackerOff) + ", en combate " + IntToString(fighting) + ", amenazas puestas " + IntToString(threats), "Spawner");
        } else if sideAlive[0] > 0 && sideAlive[1] > 0 && (fighting < alive || sideNoThreat[0] + sideNoThreat[1] > 0) {
            // Refresh passes log only when someone is idle: per side alive / in combat / with no enemy listed (before
            // this pass re-added one), and the closest pair of opposing NPCs.
            GRDebugLog(gi, "Redada: refresco | banda vivos " + IntToString(sideAlive[0]) + ", en combate " + IntToString(sideCombat[0])
                + ", sin enemigo en la lista " + IntToString(sideNoThreat[0]) + " | fuerza vivos " + IntToString(sideAlive[1])
                + ", en combate " + IntToString(sideCombat[1]) + ", sin enemigo en la lista " + IntToString(sideNoThreat[1])
                + " | pareja mas cercana a " + IntToString(Cast<Int32>(closest)) + " m", "Spawner");
        }
    }

    // 2026-12-16 jump detector (RedFalcon: "they just appeared next to me, i could actually see their circle flying real
    // fast accross the mini map"): a raid NPC on foot that moves 8+ m at over 25 m/s (3x a sprint) between two ticks is
    // logged (who, side,
    // how far, how close to V it landed, whether V is in a car). Riders in cars are skipped.
    private func DetectRaidJumps(now: Float) {
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        if !IsDefined(player) {
            return;
        }
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let id: EntityID = this.m_entityIDs[i];
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, id) as ScriptedPuppet;
            if IsDefined(npc) {
                let pos: Vector4 = npc.GetWorldPosition();
                let k: Int32 = -1;
                let j: Int32 = 0;
                while j < ArraySize(this.m_jumpIDs) && k < 0 {
                    if this.m_jumpIDs[j] == id {
                        k = j;
                    }
                    j += 1;
                }
                if k < 0 {
                    ArrayPush(this.m_jumpIDs, id);
                    ArrayPush(this.m_jumpPos, pos);
                    ArrayPush(this.m_jumpAt, now);
                } else {
                    let moved: Float = Vector4.Distance(pos, this.m_jumpPos[k]);
                    let dt: Float = MaxF(now - this.m_jumpAt[k], 0.01);
                    if moved >= 8.0 && moved / dt > 25.0 && !VehicleComponent.IsMountedToVehicle(gi, npc) {
                        GRDebugLog(gi, "Redada: SALTO " + TDBID.ToStringDEBUG(npc.GetRecordID()) + " (bando " + IntToString(this.m_sides[i]) + ") "
                            + IntToString(Cast<Int32>(moved)) + " m en " + FloatToStringPrec(dt, 1) + " s, ahora a "
                            + IntToString(Cast<Int32>(Vector4.Distance(pos, player.GetWorldPosition()))) + " m de V (antes a "
                            + IntToString(Cast<Int32>(Vector4.Distance(this.m_jumpPos[k], player.GetWorldPosition()))) + " m), V en auto="
                            + ToString(VehicleComponent.IsMountedToVehicle(gi, player)), "Spawner");
                    }
                    this.m_jumpPos[k] = pos;
                    this.m_jumpAt[k] = now;
                }
            }
            i += 1;
        }
        // Keep the lists from growing across raids.
        if ArraySize(this.m_jumpIDs) > 64 {
            ArrayClear(this.m_jumpIDs);
            ArrayClear(this.m_jumpPos);
            ArrayClear(this.m_jumpAt);
        }
    }

    private func AnyOwnInCombat() -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        for id in this.m_entityIDs {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, id) as ScriptedPuppet;
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && NPCPuppet.IsInCombat(npc) {
                return true;
            }
        }
        return false;
    }

    // 2026-12-29 (RedFalcon, convoy war #642 vs #661: "a car or its passengers ended up inside the wall"): three Wraiths got
    // out of their car into a wall and stood there, in combat but unreachable, until the fight was over. FlipRescue only
    // helps people still seated. Every raid refresh (6 s), only while both sides have someone up: a fighter on foot who
    // hasn't moved for two checks in a row, has no walkable path to any living enemy and no line to one either is put on
    // open ground by the own side's car or the meeting point. Never within 25 m of V; in view of V only when inside a wall.
    private func RescueStranded() {
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        if !IsDefined(player) || this.SideAlive(0) == 0 || this.SideAlive(1) == 0 {
            return;
        }
        let det: ref<GRDetection> = GRDetection.Get(gi);
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let id: EntityID = this.m_entityIDs[i];
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, id) as ScriptedPuppet;
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && !VehicleComponent.IsMountedToVehicle(gi, npc)
                && !(IsDefined(det) && det.IsRunningAway(id)) {
                let pos: Vector4 = npc.GetWorldPosition();
                let k: Int32 = -1;
                let j: Int32 = 0;
                while j < ArraySize(this.m_strandIDs) && k < 0 {
                    if this.m_strandIDs[j] == id {
                        k = j;
                    }
                    j += 1;
                }
                if k < 0 {
                    ArrayPush(this.m_strandIDs, id);
                    ArrayPush(this.m_strandPos, pos);
                    ArrayPush(this.m_strandCount, 0);
                } else {
                    let still: Bool = Vector4.Distance(pos, this.m_strandPos[k]) < 1.5;
                    this.m_strandPos[k] = pos;
                    if still && this.IsCutOff(i, pos) {
                        this.m_strandCount[k] += 1;
                        if this.m_strandCount[k] >= 2 {
                            this.MoveStranded(i, k, npc, player);
                        }
                    } else {
                        this.m_strandCount[k] = 0;
                    }
                }
            }
            i += 1;
        }
    }

    // No line to and no walkable path to any living enemy of the other side. The line runs from the enemy to the NPC: a
    // ray that starts inside a wall doesn't hit that wall.
    private func IsCutOff(index: Int32, pos: Vector4) -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        let spatial: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(gi);
        let up: Vector4 = new Vector4(0.0, 0.0, 1.5, 0.0);
        let enemies: array<Vector4>;
        let j: Int32 = 0;
        while j < ArraySize(this.m_entityIDs) {
            if this.m_sides[j] != this.m_sides[index] {
                let enemy: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[j]) as ScriptedPuppet;
                if IsDefined(enemy) && !GRDetection.IsNeutralized(enemy) {
                    let at: Vector4 = enemy.GetWorldPosition();
                    let hit: TraceResult;
                    if !spatial.SyncRaycastByCollisionGroup(at + up, pos + up, n"Static", hit, true, false) {
                        return false;
                    }
                    ArrayPush(enemies, at);
                }
            }
            j += 1;
        }
        if ArraySize(enemies) == 0 {
            return false;
        }
        for target in enemies {
            if this.CanWalkTo(pos, target) {
                return false;
            }
        }
        return true;
    }

    // A path that ends by the target and starts where the NPC really is: from inside a wall the path starts at the nearest
    // walkable point, on the other side of that wall.
    private func CanWalkTo(from: Vector4, to: Vector4) -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        let path: ref<NavigationPath> = GameInstance.GetNavigationSystem(gi).CalculatePathOnlyHumanNavmesh(from, to, NavGenAgentSize.Human, 1.0);
        if !IsDefined(path) || ArraySize(path.path) < 2 {
            return false;
        }
        let last: Vector4 = path.path[ArraySize(path.path) - 1];
        if Vector4.Distance(last, to) >= 3.0 {
            return false;
        }
        let first: Vector4 = path.path[0];
        let chest: Vector4 = new Vector4(0.0, 0.0, 1.2, 0.0);
        let hit: TraceResult;
        return Vector4.Distance2D(first, from) < 0.2
            || !GameInstance.GetSpatialQueriesSystem(gi).SyncRaycastByCollisionGroup(first + chest, from + chest, n"Static", hit, true, false);
    }

    // Inside geometry: rays from 1.5 m out back to the chest are blocked on 3+ sides, while rays going out from the chest
    // are not (they don't hit the wall they start in). In a tight corner both kinds are blocked.
    private func IsInsideWall(pos: Vector4) -> Bool {
        let spatial: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
        let chest: Vector4 = pos + new Vector4(0.0, 0.0, 1.2, 0.0);
        let dirs: array<Vector4> = [new Vector4(1.5, 0.0, 0.0, 0.0), new Vector4(-1.5, 0.0, 0.0, 0.0), new Vector4(0.0, 1.5, 0.0, 0.0), new Vector4(0.0, -1.5, 0.0, 0.0)];
        let into: Int32 = 0;
        let out: Int32 = 0;
        for dir in dirs {
            let a: TraceResult;
            if spatial.SyncRaycastByCollisionGroup(chest + dir, chest, n"Static", a, true, false) {
                into += 1;
            }
            let b: TraceResult;
            if spatial.SyncRaycastByCollisionGroup(chest, chest + dir, n"Static", b, true, false) {
                out += 1;
            }
        }
        return into >= 3 && out <= 1;
    }

    private func MoveStranded(index: Int32, k: Int32, npc: ref<ScriptedPuppet>, player: ref<PlayerPuppet>) {
        let gi: GameInstance = this.GetGameInstance();
        let pos: Vector4 = npc.GetWorldPosition();
        let inWall: Bool = this.IsInsideWall(pos);
        let who: String = TDBID.ToStringDEBUG(npc.GetRecordID()) + " (bando " + IntToString(this.m_sides[index]) + ", a "
            + IntToString(Cast<Int32>(Vector4.Distance(pos, player.GetWorldPosition()))) + " m de V, en pared=" + ToString(inWall) + ")";
        if !inWall && this.PlayerSeesPos(player, pos) {
            GRDebugLog(gi, "Redada: aislado " + who + ", V lo ve, se espera", "Spawner");
            return;
        }
        let spot: Vector4 = this.StrandedSpot(index, player, inWall);
        if Vector4.IsZero(spot) {
            GRDebugLog(gi, "Redada: aislado " + who + ", sin sitio libre, se reintenta", "Spawner");
            return;
        }
        // His old order goes first, and the move goes through his AI: the plain teleport is undone in combat (in #655 the
        // netrunner was back at her old spot 1 s later; same finding as the stronghold line snap).
        let puppet: ref<NPCPuppet> = npc as NPCPuppet;
        if !IsDefined(puppet) || !IsDefined(puppet.GetAIControllerComponent()) {
            return;
        }
        puppet.GetAIControllerComponent().CancelOrInterruptCommand(n"AIMoveToCommand", true, false);
        let tp: ref<AITeleportCommand> = new AITeleportCommand();
        tp.position = spot;
        tp.rotation = npc.GetWorldYaw();
        tp.doNavTest = false;
        puppet.GetAIControllerComponent().SendCommand(tp);
        this.m_strandPos[k] = spot;
        this.m_strandCount[k] = 0;
        // Our own move, not a jump to report (DetectRaidJumps).
        let j: Int32 = 0;
        while j < ArraySize(this.m_jumpIDs) {
            if this.m_jumpIDs[j] == this.m_entityIDs[index] {
                this.m_jumpPos[j] = spot;
            }
            j += 1;
        }
        GRDebugLog(gi, "Redada: aislado " + who + ", movido " + IntToString(Cast<Int32>(Vector4.Distance(pos, spot))) + " m a terreno libre, a "
            + IntToString(Cast<Int32>(Vector4.Distance(spot, player.GetWorldPosition()))) + " m de V", "Spawner");
    }

    // Walkable ground by one of the own side's cars, else by the meeting point, from which a living enemy can be reached.
    private func StrandedSpot(index: Int32, player: ref<PlayerPuppet>, inWall: Bool) -> Vector4 {
        let gi: GameInstance = this.GetGameInstance();
        let nav: ref<NavigationSystem> = GameInstance.GetNavigationSystem(gi);
        let side: Int32 = this.m_sides[index] == 0 ? 0 : 1;
        let centers: array<Vector4>;
        let c: Int32 = 0;
        while c < ArraySize(this.m_convoyCars) {
            let car: ref<VehicleObject> = this.ConvoyCar(c);
            if this.m_convoyCarSide[c] == side && IsDefined(car) {
                ArrayPush(centers, car.GetWorldPosition());
            }
            c += 1;
        }
        if !Vector4.IsZero(this.m_convoyMarkerPos) {
            ArrayPush(centers, this.m_convoyMarkerPos);
        }
        let taken: array<Vector4>;
        let enemies: array<Vector4>;
        let j: Int32 = 0;
        while j < ArraySize(this.m_entityIDs) {
            let other: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[j]) as ScriptedPuppet;
            if IsDefined(other) {
                ArrayPush(taken, other.GetWorldPosition());
                if this.m_sides[j] != this.m_sides[index] && !GRDetection.IsNeutralized(other) {
                    ArrayPush(enemies, other.GetWorldPosition());
                }
            }
            j += 1;
        }
        let seenSpot: Vector4 = Vector4.EmptyVector();
        for center in centers {
            let t: Int32 = 0;
            while t < 24 {
                let angle: Float = Cast<Float>(t) * 0.5236;
                let radius: Float = t < 12 ? (t % 2 == 0 ? 3.0 : 5.0) : (t % 2 == 0 ? 9.0 : 14.0);
                let raw: Vector4 = center + new Vector4(CosF(angle) * radius, SinF(angle) * radius, 1.0, 0.0);
                let spot: Vector4 = nav.GetNearestNavmeshPointBelowOnlyHumanNavmesh(raw, 1.0, 5);
                if !Vector4.IsZero(spot) && AbsF(spot.Z - center.Z) <= 1.5 && Vector4.Distance(spot, player.GetWorldPosition()) >= 25.0
                    && this.IsSpaced(spot, taken) && this.IsClearSpot(spot) && !this.IsInsideWall(spot) {
                    let seen: Bool = this.PlayerSeesPos(player, spot);
                    if !seen || (inWall && Vector4.IsZero(seenSpot)) {
                        let reaches: Bool = false;
                        for target in enemies {
                            if !reaches && this.CanWalkTo(spot, target) {
                                reaches = true;
                            }
                        }
                        if reaches {
                            if !seen {
                                return spot;
                            }
                            seenSpot = spot;
                        }
                    }
                }
                t += 1;
            }
        }
        return seenSpot;
    }

    // 2026-12-29 (RedFalcon saw a Maelstrom car speed off mid-fight; nothing in the log said who or why): anyone living seen
    // in a raid car once the crews are out is logged getting in, every 5 s while inside, and getting out.
    private func LogRaidRides(now: Float) {
        // Not in the first 5 s: some are still climbing out.
        if this.m_convoyActive || ArraySize(this.m_convoyCars) == 0 || (this.m_convoyOutAt > 0.0 && now - this.m_convoyOutAt < 5.0) {
            return;
        }
        let gi: GameInstance = this.GetGameInstance();
        let mf: ref<IMountingFacility> = GameInstance.GetMountingFacility(gi);
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let id: EntityID = this.m_entityIDs[i];
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, id) as ScriptedPuppet;
            let inCar: Int32 = -1;
            let seat: String = "";
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) {
                let info: MountingInfo = mf.GetMountingInfoSingleWithObjects(npc);
                let c: Int32 = 0;
                while c < ArraySize(this.m_convoyCars) {
                    if info.parentId == this.m_convoyCars[c] {
                        inCar = c;
                        seat = NameToString(info.slotId.id);
                    }
                    c += 1;
                }
            }
            let k: Int32 = -1;
            let j: Int32 = 0;
            while j < ArraySize(this.m_rideIDs) {
                if this.m_rideIDs[j] == id {
                    k = j;
                }
                j += 1;
            }
            if inCar >= 0 && (k < 0 || now - this.m_rideAt[k] >= 5.0) {
                let car: ref<VehicleObject> = this.ConvoyCar(inCar);
                let mode: String = GRDetection.RunsForGood(gi, id) ? "huyendo" : (GRDetection.Runs(gi, id) ? "asustado por Combat Evolved" : "peleando");
                let line: String = "Redada: en pleno combate " + (k < 0 ? "sube al auto " : "sigue en el auto ") + IntToString(inCar + 1)
                    + " (bando " + IntToString(this.m_convoyCarSide[inCar]) + "): " + TDBID.ToStringDEBUG(npc.GetRecordID()) + "#" + EntityID.ToDebugString(id)
                    + " (bando " + IntToString(this.m_sides[i]) + "), " + mode + ", asiento " + seat;
                if IsDefined(car) {
                    line += ", auto a " + IntToString(Cast<Int32>(AbsF(car.GetCurrentSpeed()))) + " m/s";
                }
                if IsDefined(player) {
                    line += ", a " + IntToString(Cast<Int32>(Vector4.Distance(npc.GetWorldPosition(), player.GetWorldPosition()))) + " m de V";
                }
                GRDebugLog(gi, line, "Spawner");
                if k < 0 {
                    ArrayPush(this.m_rideIDs, id);
                    ArrayPush(this.m_rideCar, inCar);
                    ArrayPush(this.m_rideAt, now);
                } else {
                    this.m_rideAt[k] = now;
                }
            } else if inCar < 0 && k >= 0 {
                GRDebugLog(gi, "Redada: ya no va en el auto " + IntToString(this.m_rideCar[k] + 1) + ": " + EntityID.ToDebugString(id)
                    + (IsDefined(npc) ? (GRDetection.IsNeutralized(npc) ? " (fuera de combate)" : " (se bajo)") : " (ya no esta en el mundo)"), "Spawner");
                ArrayErase(this.m_rideIDs, k);
                ArrayErase(this.m_rideCar, k);
                ArrayErase(this.m_rideAt, k);
            }
            i += 1;
        }
    }

    private func TickRaid(now: Float) {
        // 2026-12-15 (RedFalcon: "one side is still friendly to V ... in a war, both sides should be aggressive"):
        // a gang convoy war has no friendly force.
        if !this.IsConvoyRivalMode() {
            this.KeepPoliceFriendly();
        }
        this.KeepRaidSidesOnV(now);
        this.DetectRaidJumps(now);
        this.LogRaidRides(now);
        // 2026-12-15: nearby game NPCs of a side's own faction join it once everyone is on the ground (Allies.reds).
        if !this.m_convoyActive && this.SideAlive(0) > 0 && this.SideAlive(1) > 0 {
            let allies: ref<GRAllies> = GRAllies.Get(this.GetGameInstance());
            if IsDefined(allies) {
                allies.Pull(this.m_entityIDs, this.m_sides, "Redada " + this.m_convoyForce);
            }
        }
        if this.m_convoyOutAt > 0.0 && this.m_convoyWakeStep < 3 {
            let wakeAt: array<Float> = [1.0, 4.0, 8.0];
            if now - this.m_convoyOutAt >= wakeAt[this.m_convoyWakeStep] {
                this.m_convoyWakeStep += 1;
                this.RaidWakeAll(this.m_convoyWakeStep);
                if this.m_convoyWakeStep >= 3 {
                    this.m_convoyOutAt = 0.0;
                    this.m_raidRefreshAt = now;
                }
            }
        }
        // 2026-12-14 test 23:14 (raid #514, Animals vs 6 troopers; RedFalcon: "why did everyone stop fighting" / "they are
        // literally right next to each other"): after the 3 wake passes most stood idle while still flagged in combat, so
        // ProvokeRaid (out-of-combat only, 10 tries) never touched them; the 180 s cap ended the raid with 9 alive. The
        // wake pass now repeats every 6 s for the whole raid, for everyone.
        if this.m_raidRefreshAt > 0.0 && now - this.m_raidRefreshAt >= 6.0 && ArraySize(this.m_convoyCars) > 0 {
            this.m_raidRefreshAt = now;
            // 2026-12-16 (RedFalcon, Militech hunt #545: "one of them ended up not fully upside down, but they couldnt get
            // out"): 2 troopers stayed seated in a tilted Hellhound the whole fight (under the 70-degree flip rule, and the
            // flip check only runs while driving in). Mid-fight nobody of ours should be seated, so anyone still in a convoy
            // car is pulled out beside it (FlipRescue), however the car lies.
            let ci: Int32 = 0;
            while ci < ArraySize(this.m_convoyCars) {
                let stuckCar: ref<VehicleObject> = this.ConvoyCar(ci);
                // 2026-12-29 (RedFalcon: "a group ran away using a car", "i dont necessarily dislike it"): a car on the move is
                // left alone (hunting or getting away), and so are runners and bodies in a parked one.
                if IsDefined(stuckCar) && AbsF(stuckCar.GetCurrentSpeed()) < 2.0 {
                    let upright: Float = Vector4.Dot(stuckCar.GetWorldUp(), new Vector4(0.0, 0.0, 1.0, 0.0));
                    let pulled: Int32 = this.FlipRescue(stuckCar, true);
                    if pulled > 0 {
                        GRDebugLog(this.GetGameInstance(), "Redada: " + IntToString(pulled) + " seguian dentro del auto " + IntToString(ci + 1)
                            + " en plena pelea (vertical " + IntToString(Cast<Int32>(upright * 100.0)) + "%), sacados junto al auto", "Spawner");
                    }
                }
                ci += 1;
            }
            this.RescueStranded();
            this.LogStragglers();
            this.RaidWakeAll(4);
        }
        this.ProvokeRaid(now);
        let fighting: Bool = this.SideAlive(0) > 0 && this.SideAlive(1) > 0;
        // 2026-12-29 (RedFalcon: "they should stay/turn hostile if they can detect me, similar to hiding"): V attacked this side
        // and the other one is gone: they go on for as long as one of them sees V, and 60 s after that, as in an ambush (the 180 s cap doesn't cut that short).
        let onV: Bool = !fighting && this.GrudgeSideAlive();
        let seesV: Bool = onV && this.GrudgeSideSeesV();
        if fighting || seesV {
            this.m_ambushCalmSince = 0.0;
        } else {
            if this.m_ambushCalmSince == 0.0 {
                this.m_ambushCalmSince = now;
            }
        }
        if (!fighting && !seesV && now - this.m_ambushCalmSince > (onV ? GRSpawner.HideSeconds() : 20.0)) || (!onV && now - this.m_ambushStart > 180.0) {
            if this.SideAlive(0) == 0 && this.m_raidHitGang {
                this.m_raidOutcome = this.m_raidHitPolice ? "helpedPoliceHurtCops" : "helpedPolice";
            }
            GRLog("Fin de redada (V gang=" + ToString(this.m_raidHitGang) + " police=" + ToString(this.m_raidHitPolice) + ")");
            let leaving: array<EntityID>;
            this.StartGrudge();
            if ArraySize(this.m_convoyCars) > 0 {
                leaving = this.ConvoyRetreat();
            }
            this.EndEncounter("Fin de redada");
            // Retreating survivors are already on their way: the leftover cleanup must not send them off elsewhere.
            for leaver in leaving {
                let left: Int32 = this.LeftoverIndex(leaver);
                if left >= 0 {
                    this.m_leftSent[left] = true;
                }
            }
        }
    }

    public func BeginStronghold() {
        this.m_raidMode = false;
        this.m_strongholdMode = true;
        this.m_vehicleState = 0;
        this.m_vehicleChaseMode = false;
        this.m_vehicleLostSince = 0.0;
        this.m_vehicleStuckSince = 0.0;
        this.m_ambushActive = true;
        this.m_ambushStart = this.Now();
        this.m_ambushSawCombat = false;
        ArrayClear(this.m_sawVIds);
        ArrayClear(this.m_watch);
        this.m_wakeLogs = 0;
    }

    // A member of the ambush/chase/raid still running (not a stronghold or leftover).
    public func IsRunningEncounterCrew(id: EntityID) -> Bool {
        return this.m_ambushActive && !this.m_strongholdMode && this.IndexOf(id) >= 0;
    }

    public func IsStrongholdActive() -> Bool {
        return this.m_ambushActive && this.m_strongholdMode;
    }

    public func PostSpot(center: Vector4, angle: Float, radius: Float) -> Vector4 {
        let raw: Vector4 = center + new Vector4(CosF(angle) * radius, SinF(angle) * radius, 1.0, 0.0);
        let pos: Vector4 = GameInstance.GetNavigationSystem(this.GetGameInstance()).GetNearestNavmeshPointBelowOnlyHumanNavmesh(raw, 2.0, 5);
        if Vector4.IsZero(pos) || AbsF(pos.Z - center.Z) > 3.0 || !this.IsClearSpot(pos) {
            return Vector4.EmptyVector();
        }
        if radius > 0.5 && !this.IsConnected(center, pos) {
            return Vector4.EmptyVector();
        }
        return pos;
    }

    // Debug-only (2026-12-21, RedFalcon): runs the guard-post steps (FindPost -> PostSpot, then FillPosts' ground check) on
    // one exact spot, one PASS/FAIL line per step, first line = verdict. English: shown in the dev panel, not the log.
    // The "inside geometry" lines are NOT game rules: IsClearSpot casts 4 rays OUT from chest height, and a ray that starts
    // inside a wall doesn't hit that wall, so a point inside geometry can pass. The reverse rays (from 1.5 m out, back in)
    // do hit it.
    // strict (2026-12-21, RedFalcon: "check as if the fix is in place"): the path rule becomes the PROPOSED IsConnected fix -
    // path ends within 0.75 m of the post, less than 1 m height difference, and no wall between the path's end and the post
    // (same length limit). Not used by the game yet.
    public func DevCheckPost(center: Vector4, at: Vector4, label: String, strict: Bool) -> String {
        let gi: GameInstance = this.GetGameInstance();
        let spatial: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(gi);
        let lines: String = "";
        let fails: Int32 = 0;
        let ok: Bool;
        let dist: Float = Vector4.Distance2D(center, at);
        lines += "\nINFO stronghold: " + label + ", centre " + FloatToStringPrec(dist, 1) + " m away, height diff "
            + FloatToStringPrec(at.Z - center.Z, 2) + " m";
        if dist > GRStronghold.WideRadius() {
            // Guards are only placed within WideRadius of the centre; the other checks are relative to it, so they mean nothing here.
            return "INFO too far: guards only spawn within " + FloatToStringPrec(GRStronghold.WideRadius(), 0) + " m of a stronghold centre" + lines
                + "\nINFO V at " + FloatToStringPrec(at.X, 2) + ", " + FloatToStringPrec(at.Y, 2) + ", " + FloatToStringPrec(at.Z, 2);
        }
        lines += "\nPASS inside the post area (" + FloatToStringPrec(GRStronghold.WideRadius(), 0) + " m from centre)";
        let raw: Vector4 = at + new Vector4(0.0, 0.0, 1.0, 0.0);
        let pos: Vector4 = GameInstance.GetNavigationSystem(gi).GetNearestNavmeshPointBelowOnlyHumanNavmesh(raw, 2.0, 5);
        let hasNav: Bool = !Vector4.IsZero(pos);
        if !hasNav {
            fails += 1;
            lines += "\nFAIL navmesh point within 2 m (none: the game can't put a post here)";
            pos = at;
        } else {
            lines += "\nPASS navmesh point within 2 m (" + FloatToStringPrec(Vector4.Distance2D(pos, at), 2) + " m from V, Z "
                + FloatToStringPrec(pos.Z - at.Z, 2) + "); checks below use that point";
        }
        let deltaZ: Float = AbsF(pos.Z - center.Z);
        ok = deltaZ <= 3.0;
        if !ok { fails += 1; }
        lines += "\n" + (ok ? "PASS" : "FAIL") + " height within 3 m of centre (" + FloatToStringPrec(deltaZ, 2) + ")";
        let chest: Vector4 = pos + new Vector4(0.0, 0.0, 1.2, 0.0);
        let dirs: array<Vector4> = [new Vector4(0.6, 0.0, 0.0, 0.0), new Vector4(-0.6, 0.0, 0.0, 0.0), new Vector4(0.0, 0.6, 0.0, 0.0), new Vector4(0.0, -0.6, 0.0, 0.0)];
        let outHits: Int32 = 0;
        let inHits: Int32 = 0;
        for dir in dirs {
            let r1: TraceResult;
            if spatial.SyncRaycastByCollisionGroup(chest, chest + dir, n"Static", r1, true, false) {
                outHits += 1;
            }
            let r2: TraceResult;
            if spatial.SyncRaycastByCollisionGroup(chest + dir * 2.5, chest, n"Static", r2, true, false) {
                inHits += 1;
            }
        }
        ok = outHits < 3;
        if !ok { fails += 1; }
        lines += "\n" + (ok ? "PASS" : "FAIL") + " clear spot: " + IntToString(outHits) + " of 4 outward 0.6 m rays blocked (game fails at 3)";
        if hasNav && dist > 0.5 {
            let path: ref<NavigationPath> = GameInstance.GetNavigationSystem(gi).CalculatePathOnlyHumanNavmesh(center, pos, NavGenAgentSize.Human, 1.0);
            if strict {
                ok = false;
                if IsDefined(path) && ArraySize(path.path) >= 2 {
                    let end: Vector4 = path.path[ArraySize(path.path) - 1];
                    let endWall: TraceResult;
                    ok = Vector4.Distance2D(end, pos) <= 0.75 && AbsF(end.Z - pos.Z) < 1.0
                        && path.CalculateLength() < Vector4.Distance(center, pos) * 2.0 + 10.0
                        && !(Vector4.Distance(end, pos) > 0.3 && GameInstance.GetSpatialQueriesSystem(gi).SyncRaycastByCollisionGroup(end + new Vector4(0.0, 0.0, 1.0, 0.0),
                            pos + new Vector4(0.0, 0.0, 1.0, 0.0), n"Static", endWall, true, false));
                }
                lines += "\n" + (ok ? "PASS" : "FAIL") + " navmesh path to the centre (FIX rule: ends within 0.75 m and 1 m height of the post, no wall between, length under 2x straight + 10 m)";
            } else {
                ok = this.IsConnected(center, pos);
                lines += "\n" + (ok ? "PASS" : "FAIL") + " navmesh path to the centre (game rule: path ends within 3 m of the post, length under 2x straight + 10 m)";
            }
            if !ok { fails += 1; }
            if !IsDefined(path) || ArraySize(path.path) < 2 {
                lines += "\nINFO   path: none found";
            } else {
                let last: Vector4 = path.path[ArraySize(path.path) - 1];
                let gap: Float = Vector4.Distance(last, pos);
                let straight: Float = Vector4.Distance(center, pos);
                lines += "\n" + (gap > 0.75 ? "WARN" : "INFO") + "   path ends " + FloatToStringPrec(gap, 2) + " m from the post (Z "
                    + FloatToStringPrec(last.Z - pos.Z, 2) + ")" + (gap > 0.75 ? ": it stops short - the post may be on navmesh the centre can't reach (inside a building)" : "");
                let blocked: TraceResult;
                let wall: Bool = gap > 0.3 && GameInstance.GetSpatialQueriesSystem(gi).SyncRaycastByCollisionGroup(last + new Vector4(0.0, 0.0, 1.0, 0.0),
                    pos + new Vector4(0.0, 0.0, 1.0, 0.0), n"Static", blocked, true, false);
                if wall {
                    lines += "\nWARN   a wall stands between the path's end and the post";
                }
                lines += "\nINFO   path " + FloatToStringPrec(path.CalculateLength(), 1) + " m, " + IntToString(ArraySize(path.path)) + " points; straight "
                    + FloatToStringPrec(straight, 1) + " m, limit " + FloatToStringPrec(straight * 2.0 + 10.0, 1) + " m";
            }
        } else {
            lines += "\nINFO navmesh path to the centre: not checked (no navmesh or at the centre)";
        }
        let groundZ: Float = 0.0;
        let ground: Bool = this.GroundBelow(pos, groundZ);
        lines += "\n" + (ground ? "PASS ground under the post (" + FloatToStringPrec(pos.Z - groundZ, 2) + " m below)"
            : "WARN no ground under the post (the game waits for it, then spawns anyway)");
        // Not game rules: is the point inside geometry?
        lines += "\n" + (inHits >= 2 ? "WARN" : "INFO") + " inside geometry? " + IntToString(inHits) + " of 4 rays from 1.5 m out hit something before the post"
            + (inHits > outHits ? " (more than the outward rays: the post may be inside a wall)" : "");
        let head: TraceResult;
        let lowCeiling: Bool = spatial.SyncRaycastByCollisionGroup(pos + new Vector4(0.0, 0.0, 0.2, 0.0), pos + new Vector4(0.0, 0.0, 1.8, 0.0), n"Static", head, true, false);
        lines += "\n" + (lowCeiling ? "WARN something solid within 1.8 m above the post" : "INFO head room 1.8 m clear");
        let who: String = strict ? "WITH THE FIX the game" : "the game";
        let verdict: String = fails == 0 ? "PASS " + who + " WOULD accept this spot as a guard post"
            : "FAIL " + who + " would NOT use this spot (" + IntToString(fails) + " failed)";
        return verdict + lines + "\nINFO V at " + FloatToStringPrec(at.X, 2) + ", " + FloatToStringPrec(at.Y, 2) + ", " + FloatToStringPrec(at.Z, 2);
    }

    // Debug-only diagnostic twin of PostSpot() - reports WHY a candidate point failed instead of just an
    // empty vector, so a chronically-low TestSite() count at a site the user confirms has plenty of real
    // physical room (2026-11-27, Tyger Claws garage stuck at 1/20 across many sessions/restarts, navmesh
    // confirmed loaded) can be root-caused instead of guessed at.
    public func PostSpotReason(center: Vector4, angle: Float, radius: Float) -> String {
        let raw: Vector4 = center + new Vector4(CosF(angle) * radius, SinF(angle) * radius, 1.0, 0.0);
        let pos: Vector4 = GameInstance.GetNavigationSystem(this.GetGameInstance()).GetNearestNavmeshPointBelowOnlyHumanNavmesh(raw, 2.0, 5);
        if Vector4.IsZero(pos) {
            return "sin navmesh cerca";
        }
        let deltaZ: Float = AbsF(pos.Z - center.Z);
        if deltaZ > 3.0 {
            return "filtro de altura (deltaZ=" + FloatToStringPrec(deltaZ, 2) + ")";
        }
        if !this.IsClearSpot(pos) {
            return "bloqueado (IsClearSpot)";
        }
        if radius > 0.5 && !this.IsConnected(center, pos) {
            return "sin camino de navmesh al centro";
        }
        return "ok";
    }

    // The entity id of the most recent spawn (used by the stronghold's groundless-guard height check).
    public func LastSpawnedID() -> EntityID {
        let none: EntityID;
        let n: Int32 = ArraySize(this.m_entityIDs);
        return n > 0 ? this.m_entityIDs[n - 1] : none;
    }

    public func SpawnPosted(nemesisId: Int32, recordID: String, appearance: String, pos: Vector4, center: Vector4, speaker: String) -> Bool {
        let out: Vector4 = pos - center;
        if Vector4.Length(out) < 0.5 {
            out = new Vector4(RandRangeF(-1.0, 1.0), RandRangeF(-1.0, 1.0), 0.0, 0.0);
        }
        out.Z = 0.0;
        return this.SpawnAt(nemesisId, recordID, appearance, pos, EulerAngles.ToQuat(Vector4.ToRotation(out)), "", speaker);
    }

    // 2026-12-28: moves a guard sunk in the floor up to dest (GRStronghold.CheckLowered). A posed one leaves his pose first,
    // gets no new pose for 3 s, and his home spot is raised too. False while V holds him or a takedown is playing.
    public func LiftGuard(npc: ref<NPCPuppet>, dest: Vector4) -> Bool {
        if !IsDefined(npc) || !IsDefined(npc.GetAIControllerComponent()) || npc.HasWorkspotTag(n"FinisherWorkspot")
            || StatusEffectSystem.ObjectHasStatusEffect(npc, t"WorkspotStatus.SyncAnimation")
            || StatusEffectSystem.ObjectHasStatusEffect(npc, t"BaseStatusEffect.Grappled") {
            return false;
        }
        let k: Int32 = 0;
        while k < ArraySize(this.m_workspotGuardIDs) {
            if this.m_workspotGuardIDs[k] == npc.GetEntityID() {
                this.m_workspotRetryAt[k] = this.Now() + 3.0;
                if Vector4.Distance2D(this.m_workspotHomePos[k], dest) < 1.0 {
                    this.m_workspotHomePos[k] = dest;
                }
            }
            k += 1;
        }
        let ws: ref<WorkspotGameSystem> = GameInstance.GetWorkspotSystem(this.GetGameInstance());
        if ws.IsActorInWorkspot(npc) {
            ws.StopNpcInWorkspot(npc);
        }
        let tp: ref<AITeleportCommand> = new AITeleportCommand();
        tp.position = dest;
        tp.rotation = npc.GetWorldYaw();
        tp.doNavTest = false;
        npc.GetAIControllerComponent().SendCommand(tp);
        return true;
    }

    public func GroundBelow(pos: Vector4, out groundZ: Float) -> Bool {
        let spatial: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
        let from: Vector4 = pos + new Vector4(0.0, 0.0, 1.0, 0.0);
        let to: Vector4 = pos + new Vector4(0.0, 0.0, -3.0, 0.0);
        let found: Bool = false;
        let best: Float = 0.0;
        let hitStatic: TraceResult;
        if spatial.SyncRaycastByCollisionGroup(from, to, n"Static", hitStatic, true, false) && this.IsGroundHit(hitStatic.position.Z, from.Z, to.Z) {
            best = hitStatic.position.Z;
            found = true;
        }
        let hitTerrain: TraceResult;
        if spatial.SyncRaycastByCollisionGroup(from, to, n"Terrain", hitTerrain, true, false) && this.IsGroundHit(hitTerrain.position.Z, from.Z, to.Z)
            && (!found || hitTerrain.position.Z > best) {
            best = hitTerrain.position.Z;
            found = true;
        }
        let hitWorld: TraceResult;
        spatial.SyncRaycastByCollisionPreset(from, to, n"World Static", hitWorld);
        if TraceResult.IsValid(hitWorld) && this.IsGroundHit(hitWorld.position.Z, from.Z, to.Z) && (!found || hitWorld.position.Z > best) {
            best = hitWorld.position.Z;
            found = true;
        }
        if found {
            groundZ = best;
        }
        return found;
    }

    private func IsGroundHit(z: Float, top: Float, bottom: Float) -> Bool {
        return z <= top + 0.1 && z >= bottom - 0.1;
    }

    // 2026-12-06 (first in-game run: every snap-back logged "sin navmesh dentro"; one point 5 m inside the line at the
    // guard's own height, 2 m search, missed on a two-level site). Tries points 5/10/15/20/25 m inside the line toward
    // the center, at the guard's height and at the center's, 3 m search, then the guard's own post. First spot that is
    // on the navmesh and out of V's sight wins; zero vector if none.
    // 2026-12-06 (RedFalcon: "you'll want to give it similar wiggle room since he could be runningup a hill"): each point
    // is also tried at the height on the straight slope between the guard and the center, probes start 3 m above the
    // tried height, and any ground within 4 m of the range between the guard's and the center's heights is accepted.
    private func LineSnapSpot(player: ref<PlayerPuppet>, npc: ref<ScriptedPuppet>, center: Vector4, lineDist: Float) -> Vector4 {
        let nav: ref<NavigationSystem> = GameInstance.GetNavigationSystem(this.GetGameInstance());
        let npcPos: Vector4 = npc.GetWorldPosition();
        let out: Vector4 = npcPos - center;
        out.Z = 0.0;
        let dir: Vector4 = Vector4.Normalize(out);
        let npcZ: Float = npcPos.Z;
        let lowZ: Float = MinF(npcZ, center.Z) - 4.0;
        let highZ: Float = MaxF(npcZ, center.Z) + 4.0;
        let guardDist: Float = MaxF(Vector4.Length2D(out), 1.0);
        // 2026-12-06 (RedFalcon: after a snap-back, Lieutenant #280 Ken Takahashi was nowhere to be seen; the log had him
        // stuck 40-45 m from the center, "heading back to his post" without moving): a navmesh point can sit in a pocket
        // he can't walk out of (under the road / inside a structure on this two-level site). A spot now also needs room
        // around it (IsClearSpot) and a walkable path to his post (the center if his post isn't known).
        let home: Vector4;
        let k: Int32 = 0;
        while k < ArraySize(this.m_workspotGuardIDs) {
            if this.m_workspotGuardIDs[k] == npc.GetEntityID() {
                home = this.m_workspotHomePos[k];
            }
            k += 1;
        }
        let target: Vector4 = Vector4.IsZero(home) ? center : home;
        let inset: Float = 5.0;
        while inset <= 25.0 && inset < lineDist {
            let r: Float = lineDist - inset;
            let heights: array<Float>;
            ArrayPush(heights, center.Z + (npcZ - center.Z) * MinF(r / guardDist, 1.0));
            ArrayPush(heights, npcZ);
            ArrayPush(heights, center.Z);
            for z in heights {
                let raw: Vector4 = center + dir * r;
                raw.Z = z + 3.0;
                let spot: Vector4 = nav.GetNearestNavmeshPointBelowOnlyHumanNavmesh(raw, 3.0, 5);
                if !Vector4.IsZero(spot) && spot.Z >= lowZ && spot.Z <= highZ && !this.IsSeenInCone(player, spot, 80.0)
                    && this.IsClearSpot(spot) && this.IsConnected(spot, target) {
                    return spot;
                }
            }
            inset += 5.0;
        }
        if !Vector4.IsZero(home) && !this.IsSeenInCone(player, home, 80.0) {
            return home;
        }
        return Vector4.EmptyVector();
    }

    // Highest Static / Terrain surface in the 60 m column around pos (30 m up, 30 m down); false if none.
    private func TopSurface(pos: Vector4, out topZ: Float) -> Bool {
        let spatial: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
        let from: Vector4 = pos + new Vector4(0.0, 0.0, 30.0, 0.0);
        let to: Vector4 = pos + new Vector4(0.0, 0.0, -30.0, 0.0);
        let found: Bool = false;
        let hitStatic: TraceResult;
        if spatial.SyncRaycastByCollisionGroup(from, to, n"Static", hitStatic, true, false) {
            topZ = hitStatic.position.Z;
            found = true;
        }
        let hitTerrain: TraceResult;
        if spatial.SyncRaycastByCollisionGroup(from, to, n"Terrain", hitTerrain, true, false) && (!found || hitTerrain.position.Z > topZ) {
            topZ = hitTerrain.position.Z;
            found = true;
        }
        return found;
    }

    // 2026-12-06 (RedFalcon: a lieutenant was "floating in the void underground"; "the only ones teleporting are lieutenants
    // and boses. so really we just need to monitor them"; "add rescue"). Every tick for a boss / lieutenant: no ground
    // within 1 m above / 3 m below his feet counts as off the ground (under the map, or floating). Logged once when it
    // starts ("fuera del suelo", with his height, the highest surface above/below him and the nearest navmesh) and when it
    // ends. After 2 s off the ground, and only while V can't see him (3 m / 80 deg cone), he is moved with the AI teleport
    // to the navmesh on the surface above him (or below, if floating), else to his post; retried every 3 s.
    private func CheckLeaderFooting(npc: ref<ScriptedPuppet>, watch: ref<GRGuardWatch>, label: String, player: ref<PlayerPuppet>, distance: Float, crew: Bool) {
        let pos: Vector4 = npc.GetWorldPosition();
        let groundZ: Float = 0.0;
        // crew (2026-12-21, a passenger stepped out of a car tilted on a canal slope and ended up inside the concrete):
        // ground more than 0.6 m above his feet also counts as off the ground (buried in a slope), and the rescue doesn't
        // wait for V to look away - a visible 1 m pop beats a gang member stuck in a wall.
        let hasGround: Bool = this.GroundBelow(pos, groundZ);
        if hasGround && (!crew || groundZ - pos.Z < 0.6) {
            if watch.offGroundSince > 0.0 {
                watch.offGroundSince = 0.0;
                GRLog(label + " vuelve al suelo (Z=" + FloatToStringPrec(pos.Z, 1) + " suelo=" + FloatToStringPrec(groundZ, 1) + ")");
            }
            return;
        }
        let topZ: Float = 0.0;
        let hasTop: Bool = this.TopSurface(pos, topZ);
        let nav: ref<NavigationSystem> = GameInstance.GetNavigationSystem(this.GetGameInstance());
        let raw: Vector4 = pos;
        if hasGround {
            // Buried crew member: aim at the slope surface right above his feet, not the top of the column (an overpass).
            raw.Z = groundZ + 1.0;
        } else if hasTop && topZ > pos.Z + 1.0 {
            raw.Z = topZ + 1.0;
        } else {
            raw.Z = pos.Z + 1.0;
        }
        let spot: Vector4 = nav.GetNearestNavmeshPointBelowOnlyHumanNavmesh(raw, 3.0, 10);
        if watch.offGroundSince <= 0.0 {
            watch.offGroundSince = this.Now();
            GRLog(label + " fuera del suelo: Z=" + FloatToStringPrec(pos.Z, 1)
                + " superficie=" + (hasTop ? FloatToStringPrec(topZ, 1) + (topZ > pos.Z + 1.0 ? " (encima, bajo el mapa)" : " (debajo, flotando)") : "ninguna")
                + " navmesh=" + (Vector4.IsZero(spot) ? "ninguno" : FloatToStringPrec(spot.Z, 1)) + " V a " + FloatToStringPrec(distance, 0) + " m");
            return;
        }
        if this.Now() - watch.offGroundSince < 2.0 || this.Now() - watch.rescueAt < 3.0 {
            return;
        }
        if distance < 3.0 || (!crew && this.IsSeenInCone(player, pos, 80.0)) {
            return;
        }
        watch.rescueAt = this.Now();
        let dest: Vector4 = spot;
        let toPost: Bool = false;
        if crew {
            dest = this.CrewRescueSpot(pos, raw, spot, hasGround, player);
            if Vector4.IsZero(dest) {
                GRLog(label + " sigue fuera del suelo, sin sitio desde el que pueda caminar hasta V o el auto");
                return;
            }
        } else if Vector4.IsZero(dest) || !this.IsClearSpot(dest) || (!crew && this.IsSeenInCone(player, dest, 80.0)) {
            dest = Vector4.EmptyVector();
            toPost = true;
            let k: Int32 = 0;
            while k < ArraySize(this.m_workspotGuardIDs) {
                if this.m_workspotGuardIDs[k] == npc.GetEntityID() && !this.IsSeenInCone(player, this.m_workspotHomePos[k], 80.0) {
                    dest = this.m_workspotHomePos[k];
                }
                k += 1;
            }
        }
        if Vector4.IsZero(dest) {
            GRLog(label + " sigue fuera del suelo, sin sitio para rescatarlo que V no vea");
            return;
        }
        let tp: ref<AITeleportCommand> = new AITeleportCommand();
        tp.position = dest;
        tp.rotation = npc.GetWorldYaw();
        tp.doNavTest = false;
        let tpNpc: ref<NPCPuppet> = npc as NPCPuppet;
        if IsDefined(tpNpc) && IsDefined(tpNpc.GetAIControllerComponent()) {
            tpNpc.GetAIControllerComponent().SendCommand(tp);
        }
        GRLog(label + " rescate: fuera del suelo " + FloatToStringPrec(this.Now() - watch.offGroundSince, 0) + " s, se lo lleva a Z="
            + FloatToStringPrec(dest.Z, 1) + (toPost ? " (su puesto)" : " (navmesh)"));
    }

    // 2026-12-29 (ambush #581: a Scavenger clipped into a shipping container at V's own height was "rescued" onto its roof
    // and stood there): a crew member only goes where he can walk to V or beside his car from. Someone with no ground at all
    // is first looked for a spot at his own height, up to 9 m off; then the surface above and around it. Zero = nowhere.
    private func CrewRescueSpot(pos: Vector4, above: Vector4, spot: Vector4, buried: Bool, player: ref<PlayerPuppet>) -> Vector4 {
        let nav: ref<NavigationSystem> = GameInstance.GetNavigationSystem(this.GetGameInstance());
        let goals: array<Vector4>;
        let car: ref<VehicleObject> = this.GetVehicle();
        if IsDefined(car) {
            goals = this.CarSideSpots(car);
        }
        let vGround: Vector4 = nav.GetNearestNavmeshPointBelowOnlyHumanNavmesh(player.GetWorldPosition() + new Vector4(0.0, 0.0, 1.0, 0.0), 2.0, 5);
        if !Vector4.IsZero(vGround) {
            ArrayPush(goals, vGround);
        }
        if buried && this.IsRescueSpot(spot, goals) {
            return spot;
        }
        let radii: array<Float> = [0.0, 2.0, 4.0, 6.0, 9.0];
        let pass: Int32 = 0;
        while pass < 2 {
            for radius in radii {
                let turn: Int32 = 0;
                while turn < (radius > 0.0 ? 8 : 1) {
                    let dir: Vector4 = Vector4.RotateAxis(new Vector4(radius, 0.0, 0.0, 0.0), new Vector4(0.0, 0.0, 1.0, 0.0), Cast<Float>(turn) * Pi() / 4.0);
                    let raw: Vector4 = pos + dir;
                    raw.Z = pass == 0 ? pos.Z + 1.0 : above.Z;
                    let found: Vector4 = nav.GetNearestNavmeshPointBelowOnlyHumanNavmesh(raw, 1.5, 5);
                    if (pass == 1 || AbsF(found.Z - pos.Z) < 1.5) && this.IsRescueSpot(found, goals) {
                        return found;
                    }
                    turn += 1;
                }
            }
            pass += 1;
        }
        return Vector4.EmptyVector();
    }

    private func IsRescueSpot(spot: Vector4, goals: array<Vector4>) -> Bool {
        let groundZ: Float = 0.0;
        if Vector4.IsZero(spot) || !this.GroundBelow(spot, groundZ) || AbsF(groundZ - spot.Z) > 0.6 || !this.IsClearSpot(spot) {
            return false;
        }
        for goal in goals {
            if Vector4.Distance(spot, goal) < 3.0 || GRCanWalk(this.GetGameInstance(), spot, goal) {
                return true;
            }
        }
        return false;
    }

    // 2026-12-21 (RedFalcon: an enemy got out of a car that sat at an angle and clipped under the road): the same footing
    // check + rescue as stronghold bosses / lieutenants, for every living crew member of an ambush, chase, convoy or raid
    // once out of the car. 2 s with no ground under him (and V not seeing him, or the spot he goes to) moves him onto the
    // navmesh of the road above.
    private func TickCrewFooting(player: ref<PlayerPuppet>) {
        let gi: GameInstance = this.GetGameInstance();
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let id: EntityID = this.m_entityIDs[i];
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, id) as ScriptedPuppet;
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && !IsDefined(GetMountedVehicle(npc)) {
                let watch: ref<GRGuardWatch>;
                let k: Int32 = 0;
                while k < ArraySize(this.m_crewFootIDs) {
                    if this.m_crewFootIDs[k] == id {
                        watch = this.m_crewFootWatch[k];
                    }
                    k += 1;
                }
                if !IsDefined(watch) {
                    watch = new GRGuardWatch();
                    watch.id = id;
                    ArrayPush(this.m_crewFootIDs, id);
                    ArrayPush(this.m_crewFootWatch, watch);
                }
                let distance: Float = Vector4.Distance(npc.GetWorldPosition(), player.GetWorldPosition());
                this.CheckLeaderFooting(npc, watch, "Emboscada: " + NameToString(npc.GetCurrentAppearanceName()), player, distance, true);
            }
            i += 1;
        }
    }

    // 2026-12-21 (RedFalcon: guards ending up inside buildings after a pose; "if a fight starts after the pose, that means
    // it never checks again"): every stronghold guard, posed or fighting. At most every 3 s and only after moving 1 m+,
    // a navmesh path from the centre to the guard: if it stops more than 0.75 m short of him with a wall in between, he
    // is cut off (an interior behind a wall). After 2 s cut off, and only while V doesn't see him, his pose is stopped
    // and he is moved to where the path ended (reachable from the centre). No path at all is left alone (could be
    // navmesh not loaded); falling through the floor is CheckLeaderFooting's job.
    private func CheckGuardReach(npc: ref<ScriptedPuppet>, watch: ref<GRGuardWatch>, label: String, player: ref<PlayerPuppet>, distance: Float, center: Vector4) {
        if Vector4.IsZero(center) || IsDefined(GetMountedVehicle(npc)) {
            return;
        }
        let gi: GameInstance = this.GetGameInstance();
        let now: Float = this.Now();
        let pos: Vector4 = npc.GetWorldPosition();
        if watch.cutOffSince <= 0.0 {
            if now - watch.reachCheckAt < 3.0 || (watch.reachCheckAt > 0.0 && Vector4.Distance(pos, watch.reachCheckPos) < 1.0) {
                return;
            }
        }
        watch.reachCheckAt = now;
        watch.reachCheckPos = pos;
        let nav: ref<NavigationSystem> = GameInstance.GetNavigationSystem(gi);
        let cut: Bool = false;
        let gap: Float = 0.0;
        let end: Vector4;
        if Vector4.Distance2D(pos, center) > 1.0 {
            let snap: Vector4 = nav.GetNearestNavmeshPointBelowOnlyHumanNavmesh(pos + new Vector4(0.0, 0.0, 1.0, 0.0), 2.0, 5);
            if !Vector4.IsZero(snap) {
                let path: ref<NavigationPath> = nav.CalculatePathOnlyHumanNavmesh(center, snap, NavGenAgentSize.Human, 1.0);
                if IsDefined(path) && ArraySize(path.path) >= 2 {
                    end = path.path[ArraySize(path.path) - 1];
                    gap = Vector4.Distance(end, snap);
                    if gap > 0.75 {
                        let hit: TraceResult;
                        cut = GameInstance.GetSpatialQueriesSystem(gi).SyncRaycastByCollisionGroup(end + new Vector4(0.0, 0.0, 1.0, 0.0),
                            pos + new Vector4(0.0, 0.0, 1.0, 0.0), n"Static", hit, true, false);
                    }
                }
            }
        }
        if !cut {
            if watch.cutOffSince > 0.0 {
                watch.cutOffSince = 0.0;
                this.WallLog(label + " vuelve a una zona alcanzable desde el centro (en " + this.XYZ(pos) + ")");
            }
            return;
        }
        if watch.cutOffSince <= 0.0 {
            watch.cutOffSince = now;
            this.WallLog(label + " aislado tras una pared: el camino desde el centro se queda a " + FloatToStringPrec(gap, 1) + " m (en "
                + this.XYZ(pos) + ", V a " + FloatToStringPrec(distance, 0) + " m)");
            return;
        }
        if now - watch.cutOffSince < 2.0 || now - watch.reachRescueAt < 3.0 {
            return;
        }
        if distance < 3.0 || this.IsSeenInCone(player, pos, 80.0) {
            return;
        }
        let ws: ref<WorkspotGameSystem> = GameInstance.GetWorkspotSystem(gi);
        if ws.IsActorInWorkspot(npc) {
            // Out of the pose first; the move goes on the next check (1 s later).
            ws.StopInDevice(npc);
            this.WallLog(label + " aislado: se le quita la pose para moverlo");
            return;
        }
        watch.reachRescueAt = now;
        let tp: ref<AITeleportCommand> = new AITeleportCommand();
        tp.position = end;
        tp.rotation = npc.GetWorldYaw();
        tp.doNavTest = false;
        let tpNpc: ref<NPCPuppet> = npc as NPCPuppet;
        if IsDefined(tpNpc) && IsDefined(tpNpc.GetAIControllerComponent()) {
            tpNpc.GetAIControllerComponent().SendCommand(tp);
        }
        this.WallLog(label + " rescate: aislado " + FloatToStringPrec(now - watch.cutOffSince, 0) + " s tras una pared, movido de " + this.XYZ(pos)
            + " a " + this.XYZ(end) + " (" + FloatToStringPrec(gap, 1) + " m)");
    }

    // 2026-12-21: the guard preview's pose test gets the same wall-reach check as a real stronghold (CheckGuardReach),
    // measured from where the preview ring was spawned. Only while the pose loop runs.
    private func TickPreviewReach() {
        if Vector4.IsZero(this.m_previewCenter) || ArraySize(this.m_previewIDs) == 0 {
            return;
        }
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        if !IsDefined(player) {
            return;
        }
        let i: Int32 = 0;
        while i < ArraySize(this.m_previewIDs) {
            let id: EntityID = this.m_previewIDs[i];
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, id) as ScriptedPuppet;
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) {
                let watch: ref<GRGuardWatch>;
                let k: Int32 = 0;
                while k < ArraySize(this.m_previewWatchIDs) {
                    if this.m_previewWatchIDs[k] == id {
                        watch = this.m_previewWatch[k];
                    }
                    k += 1;
                }
                if !IsDefined(watch) {
                    watch = new GRGuardWatch();
                    watch.id = id;
                    ArrayPush(this.m_previewWatchIDs, id);
                    ArrayPush(this.m_previewWatch, watch);
                }
                let distance: Float = Vector4.Distance(npc.GetWorldPosition(), player.GetWorldPosition());
                this.CheckGuardReach(npc, watch, "Vista previa: " + this.m_previewRecords[i], player, distance, this.m_previewCenter);
            }
            i += 1;
        }
    }

    public func IsPostSeen(player: ref<PlayerPuppet>, pos: Vector4) -> Bool {
        return this.IsSeenInCone(player, pos, 60.0);
    }

    // Within maxAngle degrees of V's facing and a clear static line from V's eyes.
    public func IsSeenInCone(player: ref<PlayerPuppet>, pos: Vector4, maxAngle: Float) -> Bool {
        let toPos: Vector4 = pos - player.GetWorldPosition();
        toPos.Z = 0.0;
        if Vector4.GetAngleBetween(player.GetWorldForward(), toPos) > maxAngle {
            return false;
        }
        return this.HasLineOfSight(player, pos);
    }

    // 2026-12-06 (RedFalcon: Lieutenant Ken Takahashi #280 "got away" while still visibly running, logged unseen from
    // 32 m): one ray to head height counted him hidden behind any rail or post, and V's body facing can differ from the
    // camera. Used for fleers: within 60 deg of where the camera looks, and a clear static line to his head, chest or knees.
    public func IsBodySeen(player: ref<PlayerPuppet>, pos: Vector4) -> Bool {
        let toPos: Vector4 = pos - player.GetWorldPosition();
        toPos.Z = 0.0;
        if !this.IsInView(player, pos) {
            return false;
        }
        let result: TraceResult;
        // 2026-12-29 (RedFalcon: "they disappeared right in front of me", ambush #598): V looks from the camera, not from
        // 1.7 m above the feet. Peeking round or over cover, that point can be behind the wall. Either line counts.
        let eyes: array<Vector4>;
        ArrayPush(eyes, player.GetWorldPosition() + new Vector4(0.0, 0.0, 1.7, 0.0));
        let camera: Transform;
        if GameInstance.GetCameraSystem(this.GetGameInstance()).GetActiveCameraWorldTransform(camera) {
            ArrayPush(eyes, Transform.GetPosition(camera));
        }
        let heights: array<Float> = [1.6, 1.1, 0.5];
        for eye in eyes {
            for h in heights {
                if !GameInstance.GetSpatialQueriesSystem(this.GetGameInstance()).SyncRaycastByCollisionGroup(eye, pos + new Vector4(0.0, 0.0, h, 0.0), n"Static", result, true, false) {
                    return true;
                }
            }
        }
        return false;
    }

    // How long leaving crew stays around after calming down, seen or not (up to 200 m away).
    public static func GraceSeconds() -> Float {
        return 60.0;
    }

    // V faces `pos` (camera, 60 deg to each side), whatever stands in between.
    private func IsInView(player: ref<PlayerPuppet>, pos: Vector4) -> Bool {
        let toPos: Vector4 = pos - player.GetWorldPosition();
        toPos.Z = 0.0;
        let facing: Vector4 = GameInstance.GetCameraSystem(this.GetGameInstance()).GetActiveCameraForward();
        facing.Z = 0.0;
        if Vector4.IsZero(facing) {
            facing = player.GetWorldForward();
        }
        return Vector4.GetAngleBetween(facing, toPos) <= 60.0;
    }

    // Seconds someone must go unseen before they may vanish: 5, or 15 while V faces them within 120 m (a fence, glass or a
    // pole can block our line though V sees them fine).
    public func UnseenNeed(player: ref<PlayerPuppet>, pos: Vector4) -> Float {
        return IsDefined(player) && Vector4.Distance(player.GetWorldPosition(), pos) <= 120.0 && this.IsInView(player, pos) ? 15.0 : 5.0;
    }

    private func WatchOf(id: EntityID) -> ref<GRGuardWatch> {
        for watch in this.m_watch {
            if watch.id == id {
                return watch;
            }
        }
        let created: ref<GRGuardWatch> = new GRGuardWatch();
        created.id = id;
        ArrayPush(this.m_watch, created);
        return created;
    }

    private func GuardLabel(index: Int32, npc: ref<ScriptedPuppet>) -> String {
        if this.m_nemesisIDs[index] > 0 {
            return "Nemesis #" + IntToString(this.m_nemesisIDs[index]) + " (" + this.m_speakers[index] + ")";
        }
        return "guardia [" + IntToString(index) + "] " + TDBID.ToStringDEBUG(npc.GetRecordID());
    }

    private func AIStateName(state: gamedataNPCHighLevelState) -> String {
        if Equals(state, gamedataNPCHighLevelState.Relaxed) { return "relajado"; }
        if Equals(state, gamedataNPCHighLevelState.Alerted) { return "alerta"; }
        if Equals(state, gamedataNPCHighLevelState.Combat) { return "combate"; }
        if Equals(state, gamedataNPCHighLevelState.Stealth) { return "sigilo"; }
        if Equals(state, gamedataNPCHighLevelState.Fear) { return "miedo"; }
        if Equals(state, gamedataNPCHighLevelState.Unconscious) { return "inconsciente"; }
        if Equals(state, gamedataNPCHighLevelState.Dead) { return "muerto"; }
        return "otro(" + IntToString(EnumInt(state)) + ")";
    }

    private func AttitudeName(attitude: EAIAttitude) -> String {
        if Equals(attitude, EAIAttitude.AIA_Hostile) { return "hostil"; }
        if Equals(attitude, EAIAttitude.AIA_Friendly) { return "AMIGO"; }
        return "NEUTRAL";
    }

    // 2026-12-05 (RedFalcon): a guard's spawn report, from 5 s after it spawned, once its position is real
    // (not exactly 0 or garbage). Retried every tick; after 30 s with no real position it logs that instead
    // (two Scavengers guards at 15:19 never got one). Guards gone from the encounter are dropped.
    private func CheckPlacement(player: ref<PlayerPuppet>) {
        let now: Float = this.Now();
        let i: Int32 = 0;
        while i < ArraySize(this.m_placeCheckIDs) {
            let age: Float = now - this.m_placeCheckAt[i];
            let finished: Bool = false;
            let index: Int32 = this.IndexOf(this.m_placeCheckIDs[i]);
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_placeCheckIDs[i]) as ScriptedPuppet;
            if index < 0 || !IsDefined(npc) {
                finished = true;
            } else if age >= 5.0 {
                let pos: Vector4 = npc.GetWorldPosition();
                if AbsF(pos.Z) > 0.01 && AbsF(pos.Z) < 100000.0 {
                    GRLog("Guarida: " + this.GuardLabel(index, npc) + " colocado a los " + FloatToStringPrec(age, 0) + " s, V a "
                        + FloatToStringPrec(Vector4.Distance(pos, player.GetWorldPosition()), 0) + " m | " + this.GuardStatus(npc, player, false));
                    finished = true;
                } else if age >= 30.0 {
                    GRLog("Guarida: " + this.GuardLabel(index, npc) + " sin posicion valida 30 s despues de aparecer (Z " + FloatToStringPrec(pos.Z, 2) + ")");
                    finished = true;
                }
            }
            if finished {
                ArrayErase(this.m_placeCheckIDs, i);
                ArrayErase(this.m_placeCheckAt, i);
            } else {
                i += 1;
            }
        }
    }

    private func GuardStatus(npc: ref<ScriptedPuppet>, player: ref<PlayerPuppet>, settled: Bool) -> String {
        let pos: Vector4 = npc.GetWorldPosition();
        let groundZ: Float = 0.0;
        let text: String = "Z=" + FloatToStringPrec(pos.Z, 2);
        if this.GroundBelow(pos, groundZ) {
            text += " suelo=" + FloatToStringPrec(groundZ, 2) + " dif=" + FloatToStringPrec(pos.Z - groundZ, 2);
        } else {
            text += " suelo=SIN COLISION (3 m)";
        }
        text += " | estado=" + this.AIStateName(npc.GetHighLevelStateFromBlackboard()) + " combate=" + ToString(NPCPuppet.IsInCombat(npc))
            + " actitud=" + this.AttitudeName(GameObject.GetAttitudeBetween(npc, player));
        let senses: ref<SenseComponent> = npc.GetSensesComponent();
        if IsDefined(senses) {
            text += " | sensor=" + (senses.IsEnabled() ? "on" : "OFF");
            if settled {
                text += " detectaV=" + (senses.GetShouldStartDetectingPlayerCached() ? "si" : "NO");
            }
        } else {
            text += " | sensor=NO HAY";
        }
        let tracker: ref<TargetTrackerComponent> = npc.GetTargetTrackerComponent();
        text += " rastreador=" + (IsDefined(tracker) ? (tracker.IsEnabled() ? "on" : "OFF") : "NO HAY");
        if settled {
            text += " agresivo=" + ToString(npc.IsAggressive()) + " activo=" + ToString(npc.IsActive());
        }
        let ai: ref<AIHumanComponent> = npc.GetAIControllerComponent();
        if IsDefined(ai) {
            text += " | LOD=" + IntToString(ai.GetLOD()) + " ticksIA=" + IntToString(Cast<Int32>(ai.GetUpdateTickCount()));
        } else {
            text += " | IA=NO HAY";
        }
        return text;
    }

    // 2026-12-05 (RedFalcon: "memory wipe instead of neutral"): calming down drops the fight with the game's own
    // MemoryWipeExitCombat (clears the threat list and exits combat; attitude untouched, already used for fleers and
    // encounter cleanup), so the guard stays Hostile and the game's stealth detection keeps working.
    private func WipeGuardCombat(watch: ref<GRGuardWatch>, npc: ref<ScriptedPuppet>) {
        StatusEffectHelper.ApplyStatusEffect(npc, t"BaseStatusEffect.MemoryWipeExitCombat");
        watch.lastWipeAt = this.Now();
    }

    // 2026-12-06 (RedFalcon: "as im fighting i'm hearing the brain zap of memory erase"): MemoryWipeExitCombat plays a
    // sound, and two rules re-applied it every second (a calming guard pulled back into the squad's fight, a fresh guard
    // seeing V past his line), plus the "strays too far in the group fight" cut-loose. Those now only clear his threat
    // list (silent, as the fleers' repeats do); the audible wipe stays for the one-off calm-down after losing V.
    private func ClearGuardThreats(watch: ref<GRGuardWatch>, npc: ref<ScriptedPuppet>) {
        let tracker: ref<TargetTrackerComponent> = npc.GetTargetTrackerComponent();
        if IsDefined(tracker) {
            tracker.ClearThreats();
        }
        watch.lastWipeAt = this.Now();
    }

    // 2026-12-05 (RedFalcon: "it keeps flickering in and out of combat when they are calming"; "yah that seems like a
    // good compromise"): a calming guard, or a fresh one with V past the 50 m defense line, still saw V, so the game kept
    // putting him back in combat and our once-a-second memory wipe took him out again - V's combat state flickered
    // (and the wipe is audible). Now his senses are off while V is outside his zone, so the game can't re-detect V:
    // - calming: off unless V is within 3 m of him or V is within 30 m of the center (the re-engage gate);
    // - fresh: off while V is more than 50 m from the center.
    // A few meters of hysteresis so V standing on a boundary doesn't toggle it every tick. A direct hit re-engages as
    // before (hit event, not senses). Trade-off: meanwhile he doesn't react to noise or Distract from outside the zone.
    private func UpdateGuardSenses(npc: ref<ScriptedPuppet>, watch: ref<GRGuardWatch>, label: String, distance: Float, centerDistance: Float) {
        let wantOff: Bool = false;
        let why: String = "";
        if watch.holdingNeutral {
            wantOff = distance > (watch.sensesOff ? 3.0 : 4.0) && centerDistance > (watch.sensesOff ? 30.0 : 33.0);
            why = "se calma";
        } else if !watch.engaged {
            wantOff = centerDistance > (watch.sensesOff ? 50.0 : 55.0);
            why = "V fuera de la linea de defensa";
        }
        if Equals(wantOff, watch.sensesOff) {
            return;
        }
        let senses: ref<SenseComponent> = npc.GetSensesComponent();
        if !IsDefined(senses) {
            return;
        }
        watch.sensesOff = wantOff;
        if wantOff {
            senses.IgnoreLODChange(true);
            senses.Toggle(false);
            GRLog("Guarida: " + label + " sentidos apagados (" + why + ", V a " + FloatToStringPrec(centerDistance, 0) + " m del centro)");
        } else {
            senses.IgnoreLODChange(true);
            senses.Toggle(true);
            GRLog("Guarida: " + label + " sentidos encendidos (V vuelve a su zona, a " + FloatToStringPrec(centerDistance, 0) + " m del centro)");
        }
    }

    private func KeepSensesAwake(npc: ref<ScriptedPuppet>, player: ref<PlayerPuppet>) -> Bool {
        if ArraySize(this.m_wakeCounts) < 4 {
            this.m_wakeCounts = [0, 0, 0, 0];
        }
        let senses: ref<SenseComponent> = npc.GetSensesComponent();
        if !IsDefined(senses) {
            return false;
        }
        let blind: Bool = false;
        if !senses.IsEnabled() {
            senses.IgnoreLODChange(true);
            senses.Toggle(true);
            this.m_wakeCounts[0] += 1;
            blind = true;
        }
        let tracker: ref<TargetTrackerComponent> = npc.GetTargetTrackerComponent();
        if IsDefined(tracker) && !tracker.IsEnabled() {
            tracker.Toggle(true);
            this.m_wakeCounts[1] += 1;
        }
        // 2026-12-05 (RedFalcon, option 2): on purpose. Guards are hostile-but-unaware, like vanilla gang hideouts, so
        // the game's own stealth detection (and its detection meter) runs against V; they only fight once they see V,
        // are hit, or a squadmate alerts them (TickGuards). This is what flipped them hostile 1-2 s after spawning.
        if IsDefined(npc.GetAttitudeAgent()) && IsDefined(player.GetAttitudeAgent())
            && NotEquals(GameObject.GetAttitudeBetween(npc, player), EAIAttitude.AIA_Hostile) {
            npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
            this.m_wakeCounts[2] += 1;
            blind = true;
        }
        if !senses.GetShouldStartDetectingPlayerCached() {
            SenseComponent.RequestDetectionOverwriteReevaluation(npc, player);
            this.m_wakeCounts[3] += 1;
            blind = true;
        }
        return blind;
    }

    private func ScriptSight(npc: ref<ScriptedPuppet>, player: ref<PlayerPuppet>, distance: Float) -> Bool {
        let crouched: Bool = player.GetPlayerStateMachineBlackboard().GetInt(GetAllBlackboardDefs().PlayerStateMachine.Locomotion) == EnumInt(gamePSMLocomotionStates.Crouch);
        if distance > (crouched ? 5.0 : 12.0) {
            return false;
        }
        if ScriptedPuppet.IsBlinded(npc) || StatusEffectSystem.ObjectHasStatusEffectOfType(player, gamedataStatusEffectType.Cloaked) {
            return false;
        }
        if !IsDefined(npc.GetAttitudeAgent()) || !IsDefined(player.GetAttitudeAgent()) {
            return false;
        }
        let toPlayer: Vector4 = player.GetWorldPosition() - npc.GetWorldPosition();
        toPlayer.Z = 0.0;
        if Vector4.GetAngleBetween(npc.GetWorldForward(), toPlayer) > 60.0 || !this.HasLineOfSight(player, npc.GetWorldPosition()) {
            return false;
        }
        npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
        TargetTrackingExtension.InjectThreat(npc, player);
        StimBroadcasterComponent.SendStimDirectly(player, gamedataStimType.CombatHit, npc);
        return true;
    }

    // 2026-12-06 (RedFalcon: "bosses at cautious, lieutenants at defensive, soldiers at balanced, and the mooks at
    // default"): a fixed combat style by Nemesis rank. Replaces the same day's "one step toward Cautious for bosses and
    // lieutenants" and its floors (leaders stop at Defensive, melee/shotgun at Balanced): those came from Voodoo Boys
    // fighters that wouldn't attack, which turned out to be a stuck Much Better AI state; tested afterwards with the dev
    // Test spawn, melee and the Sandevistan shotgunner both fight at Defensive and Cautious ("cautious tries to keep him at
    // more of a distance"). Styles: 0 Reckless, 1 Aggressive, 2 Balanced, 3 Defensive, 4 Cautious. Non-Nemesis guards keep
    // their record's style. Returns "from -> to" for the log ("" for a non-Nemesis guard).
    private func SetRankPreset(npc: ref<ScriptedPuppet>, nemesis: Bool, rank: Int32) -> String {
        if !nemesis {
            return "";
        }
        let to: Int32 = rank >= 3 ? 4 : rank == 2 ? 3 : 2;
        let from: Int32 = this.PresetIndex(npc);
        if from != to {
            this.ApplyPreset(npc, to);
        }
        return this.PresetName(from) + " -> " + this.PresetName(this.PresetIndex(npc));
    }

    // 2026-12-05 (walls/floors): the game's tracked-visible flag AND a clear line from V to the guard (static geometry).
    private func GuardSeesPlayer(npc: ref<ScriptedPuppet>, player: ref<PlayerPuppet>) -> Bool {
        return GRDetection.IsAwareOfPlayer(npc, player) && this.HasLineOfSight(player, npc.GetWorldPosition());
    }

    // Squad alert without giving away V's position: a Distract stim from the nearest alerting teammate, pointing at
    // the spot where the squad last saw V (same stim type devices use for Distract Enemies).
    private func SendSquadInvestigate(npc: ref<ScriptedPuppet>, sources: array<ref<ScriptedPuppet>>, positions: array<Vector4>) {
        let best: Int32 = -1;
        let bestDist: Float = 0.0;
        let k: Int32 = 0;
        while k < ArraySize(sources) {
            let d: Float = Vector4.Distance(npc.GetWorldPosition(), positions[k]);
            if best < 0 || d < bestDist {
                best = k;
                bestDist = d;
            }
            k += 1;
        }
        if best < 0 {
            return;
        }
        let data: stimInvestigateData;
        ArrayPush(data.investigationSpots, this.m_guardLastSeenPos);
        data.distrationPoint = this.m_guardLastSeenPos;
        StimBroadcasterComponent.SendStimDirectly(sources[best], gamedataStimType.Distract, npc, data);
    }

    private func TickGuards(player: ref<PlayerPuppet>) {
        let gi: GameInstance = this.GetGameInstance();
        let det: ref<GRDetection> = GRDetection.Get(gi);
        let playerPos: Vector4 = player.GetWorldPosition();
        this.m_wakeCounts = [0, 0, 0, 0];
        // 2026-11-30 (user's call: "make the 100m chase locked on the centerpoint... once V is more than
        // 100m from the center of the stronghold spawn, they begin deescalation") - distance from the
        // site's own anchor (GRStronghold.GetActivePos()), not from each guard's current position (which
        // can have wandered during patrol/combat repositioning) - one shared distance for the whole squad
        // this tick, not recomputed per guard.
        let strongholdSys: ref<GRStronghold> = GRStronghold.Get(gi);
        let centerDistance: Float = IsDefined(strongholdSys) ? Vector4.Distance(playerPos, strongholdSys.GetActivePos()) : 0.0;
        // 2026-12-01 (real crash, twice, caught close to a stronghold - gamelog.log showed 7+ guards calling
        // "IA SIN AVANZAR: se fuerza un tick" in the same single second, right before each crash, with the
        // same native call stack both times and corrupted deltaZ values in nearby workspot logging) -
        // RecheckGuard's ai.ForceTickNextFrame() had no per-tick cap at all, unlike pose-anchor creation
        // (already throttled to 3/tick after the earlier REDGraph.dll crash). Every guard within 40m first
        // crosses watch.nearLogged in roughly the same tick when V first approaches a stronghold, so a large
        // roster could force-tick most of itself simultaneously - the same "too many simultaneous native
        // engine calls in one tick" crash class, just via a different, unthrottled call this time. Capped
        // the same way: a handful per tick, the rest simply retry next tick (RecheckGuard isn't called at
        // all when over the cap, so watch.rechecked stays false and it's picked up again below).
        let recheckedThisTick: Int32 = 0;
        // User's call 2026-11-29: "if one guard is on alert, they all should be" - a guard facing away (or
        // just out of this method's own 90m/sight checks below) could otherwise stay oblivious forever even
        // while a teammate right next to them is already shooting at V, since each guard's own perception is
        // normally checked independently.
        //
        // 2026-12-01 (user's call: "can we do a radius on who is notified when V is seen" / "put a short
        // delay on the team alert, this will give V time to defuse an alert before it spreads, lets make it
        // 3s") - reworked from a single boolean (any guard anywhere on the site aware -> alert everyone) into
        // a position-scoped, delayed cascade: a first pass finds every guard who has been continuously
        // aware/in-combat (own perception, not the cascade) for at least ALERT_DELAY seconds, and collects
        // their positions. A guard only gets force-alerted by the main pass below if one of those positions
        // is within ALERT_RADIUS of it - a spotter clear across the site no longer wakes the whole roster,
        // and killing the spotter (or breaking line of sight) inside the delay window stops the alert from
        // ever reaching anyone else.
        // 2026-11-30 (user: "i thought it was a single toggle, that does change how i want to approach
        // it. I would reduce it to 3 meters, or 9 feet" - after learning this is a hop-by-hop CHAIN, not a
        // single site-wide broadcast, 25m per hop was wider than intended) - reduced from 25.0 to 3.0,
        // matching NearbyGuardIsAware's own radius below so the cosmetic pose-break and the real hostility
        // cascade now agree on the same close-quarters-only reach.
        // 2026-12-05 (RedFalcon: "if the alert is raised and any other enemies are [2 m] away they go into full combat,
        // anyone past that goes to tracking"): teammates within ENGAGE_RADIUS of the alerting guard fight (exact
        // threat); those out to SEARCH_RADIUS go search where V was last seen and only fight if they spot V themselves.
        let ENGAGE_RADIUS: Float = 2.0;
        let SEARCH_RADIUS: Float = 30.0;
        let ALERT_DELAY: Float = 3.0;
        let alertPositions: array<Vector4>;
        let alertSources: array<ref<ScriptedPuppet>>;
        // 2026-12-05 (RedFalcon: "seems like they can see through walls and floors"): "sees V" now needs a clear
        // line from V to the guard (GRSpawner.HasLineOfSight), not only the game's tracked-visible flag, which
        // squad-mates share. squadSees = some guard outside the calm-down sees V right now; engaged guards keep
        // the fight only while that holds (or they are hit), so hiding from all of them works.
        let squadSees: Bool = false;
        let anySees: Bool = false;
        let j: Int32 = 0;
        while j < ArraySize(this.m_entityIDs) {
            let watchId: EntityID = this.m_entityIDs[j];
            let watchNpc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, watchId) as ScriptedPuppet;
            if IsDefined(watchNpc) && !GRDetection.IsNeutralized(watchNpc) {
                let watchGuard: ref<GRGuardWatch> = this.WatchOf(watchId);
                // 2026-12-01 (real in-game bug, confirmed from gamelog.log: a full 18-guard roster calmed
                // down correctly at 52m, then got re-alerted one by one starting 1s later, dragging the
                // whole squad out past 100m+ with zero shots fired) - GRDetection.IsAwareOfPlayer is a raw
                // vision check (TargetTrackingExtension's tracked-visible flag), independent of attitude.
                // A guard that just calmed back to Neutral but still has line of sight on V kept reading
                // selfAware=true forever, kept satisfying the 3s streak, and kept broadcasting its own
                // position as a valid alert source - re-triggering the cascade on any nearby guard the
                // instant THAT guard's own squadAlerted reset from calming down, rippling outward through
                // the whole roster with no distance limit at all. A guard that's merely watching isn't
                // "alert" in the sense this cascade is supposed to model - only one that's still genuinely
                // Hostile (hasn't itself calmed down) should count as a source.
                // 2026-12-05 (calm-down by memory wipe): every guard is Hostile now (hostile-but-unaware), so attitude
                // no longer marks "still in the fight". A source is a guard in combat, or one that sees V and isn't
                // calming down.
                let watchSees: Bool = this.GuardSeesPlayer(watchNpc, player);
                if watchSees {
                    anySees = true;
                    if !watchGuard.holdingNeutral {
                        squadSees = true;
                    }
                }
                // 2026-12-06 (RedFalcon: "they saw V but werent fully alerted yet... in game it only counts once the red !
                // appears"): seeing V while the detection meter is still filling doesn't alert the squad; only a guard in
                // combat (the red "!") counts as a source.
                let selfAware: Bool = watchSees && NPCPuppet.IsInCombat(watchNpc);
                if selfAware {
                    if watchGuard.awareStart <= 0.0 {
                        watchGuard.awareStart = this.Now();
                    }
                    if this.Now() - watchGuard.awareStart >= ALERT_DELAY {
                        ArrayPush(alertPositions, watchNpc.GetWorldPosition());
                        ArrayPush(alertSources, watchNpc);
                    }
                } else {
                    watchGuard.awareStart = 0.0;
                }
            }
            j += 1;
        }
        if anySees {
            this.m_guardLastSeenPos = playerPos;
        }
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let id: EntityID = this.m_entityIDs[i];
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, id) as ScriptedPuppet;
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && !(IsDefined(det) && det.IsRunningAway(id)) {
                let distance: Float = Vector4.Distance(npc.GetWorldPosition(), playerPos);
                let watch: ref<GRGuardWatch> = this.WatchOf(id);
                let inCombat: Bool = NPCPuppet.IsInCombat(npc);
                let nearestAlert: Float = this.NearestDistance(npc.GetWorldPosition(), alertPositions);
                let scriptSightFired: Bool = false;
                // 2026-11-30 (user: "its the visual thing thats an issue because inevitably they will be
                // looking at V when it stops. Perhaps a distance limiter. If they see V but V is more
                // than 3m away, do not alert or go hostile unless they are, say 30m from the center of
                // their stronghold. That way if V comes back they can retrigger") - a held guard's own
                // lingering vision (native IsAwareOfPlayer, or this guard's own ScriptSight at up to 12m)
                // can keep "seeing" V long after V has run off, and a nearby ally's cascade alert doesn't
                // care how far away V actually is either - together they were dragging held guards back
                // into real, undistance-checked combat (the holdingNeutral branch below never re-applies
                // the distance rule once cascade-pulled) far past any reasonable boundary. Gates both
                // paths: a HELD guard only goes back to real combat via sight/cascade if V is right on top
                // of it (point-blank) or it's still defending close to its own post - a direct hit
                // (tookHit, below) is unaffected, since an actual attack is unambiguous regardless of
                // distance.
                let CLOSE_CONTACT_DIST: Float = 3.0;
                let NEAR_HOME_DIST: Float = 30.0;
                // 2026-11-30 (bug caught by the user, twice over: first a held guard's native AI
                // re-asserting Hostile via lingering pursuit/perception with no actual attack, misread as
                // a direct hit by a health-percent-drop poll; then melee guards falsely reading "golpe
                // directo, personal" from incidental damage in a scrum or the user's own car running
                // someone over, neither a deliberate weapon attack - "that is a consideration we need to
                // make, i know the game can differentiate that") - tookHit is now a real event signal
                // (GRGuardWatch.directHitPending, set by GRTraits's hit hook in Traits.reds only for a
                // genuine player-wielded-weapon hit, explicitly excluding vehicle hits) instead of a
                // health-poll, which couldn't tell a deliberate attack apart from any other source of
                // damage. Consumed and reset here so it reflects "a real hit landed since my last tick."
                let tookHit: Bool = watch.directHitPending;
                watch.directHitPending = false;
                // 2026-12-01 (user: "A notified guard should also fight, but only the direct attacked enemy
                // should lose its deescalate") - a held guard CAN still be pulled into the fight by a nearby
                // teammate's alert (it goes Hostile and actually fights, same as any cascaded guard), but
                // that alone must not cost it its deescalate status - watch.cascadeNotified marks that this
                // guard's current hostility (if any) traces back to being notified, not to a direct hit or
                // its own ScriptSight, so the de-escalation block below knows not to treat it as a real
                // re-engagement.
                // 2026-12-05 (RedFalcon, "they were still on me"): a guard not already in the fight isn't pulled in while V
                // is past the 50 m defense line (same as DEESCALATE_DIST below).
                if nearestAlert >= 0.0 && nearestAlert <= SEARCH_RADIUS && !inCombat && !watch.squadAlerted
                    && (!watch.holdingNeutral || distance <= CLOSE_CONTACT_DIST || centerDistance <= NEAR_HOME_DIST)
                    && (centerDistance <= 50.0 || (watch.engaged && !watch.holdingNeutral)) {
                    watch.squadAlerted = true;
                    watch.cascadeNotified = true;
                    if IsDefined(npc.GetAttitudeAgent()) && IsDefined(player.GetAttitudeAgent()) {
                        npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                    }
                    if nearestAlert <= ENGAGE_RADIUS {
                        TargetTrackingExtension.InjectThreat(npc, player);
                        StimBroadcasterComponent.SendStimDirectly(player, gamedataStimType.CombatHit, npc);
                        GRLog("Guarida: " + this.GuardLabel(i, npc) + " alertado por el grupo (compañero a "
                            + FloatToStringPrec(nearestAlert, 1) + " m) a " + FloatToStringPrec(distance, 1) + " m de V, entra en combate");
                    } else {
                        // 2026-12-05 (walls/floors): no InjectThreat / CombatHit past ENGAGE_RADIUS (they hand over V's
                        // exact position): sent to search where the squad last saw V; his own detection does the rest.
                        this.SendSquadInvestigate(npc, alertSources, alertPositions);
                        GRLog("Guarida: " + this.GuardLabel(i, npc) + " alertado por el grupo (compañero a "
                            + FloatToStringPrec(nearestAlert, 1) + " m) a " + FloatToStringPrec(distance, 1) + " m de V, va a investigar donde lo vieron");
                    }
                }
                this.UpdateGuardSenses(npc, watch, this.GuardLabel(i, npc), distance, centerDistance);
                if this.GetNemesisRank(id) >= 2 {
                    this.CheckLeaderFooting(npc, watch, "Guarida: " + this.GuardLabel(i, npc), player, distance, false);
                }
                if IsDefined(strongholdSys) {
                    this.CheckGuardReach(npc, watch, "Guarida: " + this.GuardLabel(i, npc), player, distance, strongholdSys.GetActivePos());
                }
                if watch.sensesOff {
                    watch.blindTicks = 0;
                } else if distance < 90.0 && !inCombat {
                    if this.KeepSensesAwake(npc, player) {
                        watch.blindTicks += 1;
                    } else {
                        watch.blindTicks = 0;
                    }
                    if watch.blindTicks >= 3 && watch.scriptSights < 3 && this.ScriptSight(npc, player, distance) {
                        watch.scriptSights += 1;
                        scriptSightFired = true;
                        GRLog("Guarida: " + this.GuardLabel(i, npc) + " lleva " + IntToString(watch.blindTicks) + " s sin deteccion del motor: ve a V por script a "
                            + FloatToStringPrec(distance, 1) + " m (" + IntToString(watch.scriptSights) + "/3)");
                    }
                }
                // 2026-11-29 (user: "V should be able to hide and drop the alertness down on the enemies
                // until they return back to their original spots") - everything above only ever escalates;
                // nothing ever reverted a forced-Hostile attitude once V actually lost them, so a guard
                // could stay permanently locked onto a threat it can no longer perceive at all (vanilla's
                // own "give up searching" behavior only works while attitude stays non-hostile - an actual
                // standing Hostile relationship doesn't decay on its own). aware covers both "genuinely
                // fighting" and "currently sees V" (GRDetection.IsAwareOfPlayer, same native vision check
                // used throughout this session) - the clock only starts once hostility is first noticed
                // (covers a guard that went hostile via ScriptSight/native combat, not just this loop's own
                // squad-alert cascade) and only reverts after a sustained stretch with neither.
                let sees: Bool = this.GuardSeesPlayer(npc, player);
                let aware: Bool = inCombat || sees;
                let hostile: Bool = IsDefined(npc.GetAttitudeAgent()) && IsDefined(player.GetAttitudeAgent())
                    && Equals(GameObject.GetAttitudeBetween(npc, player), EAIAttitude.AIA_Hostile);
                // 2026-11-30 (user's call: "they should start deescalating if V gets 100m away from them",
                // then: "make the 100m chase locked on the centerpoint... once V is more than 100m from
                // the center of the stronghold spawn") - distance from the SITE's anchor (centerDistance,
                // computed once above), not from this individual guard's current position.
                //
                // 2026-12-01 (user's call: "reduce the distance some... 100, with a 30m band, lets make it
                // 50... that way they dont abandon their base" / "reduce the alert time for deescalation to
                // 10s") - DEESCALATE_DIST is the single trigger for calming down, both the first time and
                // any time after. No separate tighter "re-engage" distance: once a held guard is DIRECTLY
                // re-engaged - its own ScriptSight spotting V, or going hostile for any reason other than
                // this tick's squad-cascade notification above (i.e. a genuine native hit-reaction) - that's
                // "all bets are off and they should restore to regular combat but never return to calm until
                // the previous distance separation limit" (50m, same rule as the original calm-down, not a
                // tighter one).
                //
                // 2026-12-01 (further correction: "A notified guard should also fight, but only the direct
                // attacked enemy should lose its deescalate") - being pulled in by the squad cascade alone
                // (watch.cascadeNotified, set above) lets the guard actually fight - its attitude is already
                // Hostile from the cascade block - but must NOT by itself strip its deescalate status; only
                // this specific guard's OWN direct detection/hit does that.
                //
                // 2026-12-01 (final refinement: "scriptsight is good there, but direct hit removes the
                // center limit and returns to the 50m from V rule instead. Look at it as if it's a personal
                // slight and they wont have that") - the two "direct" causes now behave differently once
                // re-engaged: ScriptSight spotting V keeps the normal site-defense rule (calms again once V
                // is 50m from the STRONGHOLD'S CENTER, same as any notified/first-time guard). An actual hit
                // (tookHit, computed above from a real health-percent drop - NOT just "hostile is true for
                // some reason other than our own cascade/ScriptSight call," which also matched a held
                // guard's native AI simply re-asserting Hostile on lingering pursuit with no attack behind
                // it at all) is personal - watch.personalPursuit switches this one guard onto "calms again
                // once V is 50m from ME specifically" instead, dropping the site-anchored limit entirely;
                // it'll chase V on its own terms until V is genuinely far from IT, not just far from the
                // stronghold. Cleared once it calms down again, so the next escalation is judged fresh.
                //
                // Earlier version of this forced Neutral back onto the guard EVERY tick while held, which
                // actually recreated the exact flicker it was meant to fix: native AI re-asserting Hostile
                // and this code re-asserting Neutral, back and forth, every tick, with no real fight ever
                // happening. Now a held guard is simply left alone (no repeated forcing) until something
                // real happens - the only action taken is at the moment of a state change (calming down, or
                // snapping out of being held), not every tick in between.
                let DEESCALATE_DIST: Float = 50.0;
                if watch.holdingNeutral {
                    // 2026-12-05 (RedFalcon: memory wipe instead of Neutral): a calming guard stays Hostile, so the
                    // game's own detection keeps running. Native detection now counts for re-engaging, with the same
                    // proximity gate as ScriptSight (V within 3 m, or the guard's post area within 30 m of the center)
                    // so a guard that still sees V running off doesn't bounce straight back into the fight.
                    let gateOk: Bool = distance <= CLOSE_CONTACT_DIST || centerDistance <= NEAR_HOME_DIST;
                    let directHit: Bool = tookHit;
                    // 2026-12-06 (RedFalcon, red "!"): seeing V only counts once he is in combat, not while his meter fills.
                    let sightReengage: Bool = (scriptSightFired || (sees && inCombat)) && gateOk;
                    if sightReengage || directHit {
                        watch.holdingNeutral = false;
                        watch.squadAlerted = true;
                        watch.cascadeNotified = false;
                        watch.personalPursuit = directHit;
                        watch.lastAwareAt = this.Now();
                        GRLog("Guarida: " + this.GuardLabel(i, npc) + " se reengancha ("
                            + (directHit ? "golpe directo, personal" : scriptSightFired ? "ScriptSight" : "deteccion") + ")");
                    } else if watch.cascadeNotified && distance > CLOSE_CONTACT_DIST && centerDistance > NEAR_HOME_DIST {
                        // A squad-alerted calming guard dragged past both V (3 m) and its post area (30 m from the
                        // center): cut it loose again and restart the calm-down.
                        this.ClearGuardThreats(watch, npc);
                        watch.cascadeNotified = false;
                        watch.calmAt = this.Now();
                        watch.returnedHome = false;
                        GRLog("Guarida: " + this.GuardLabel(i, npc) + " se aleja demasiado durante el combate de grupo, empieza a calmarse (centro="
                            + FloatToStringPrec(centerDistance, 0) + "m V=" + FloatToStringPrec(distance, 0) + "m)");
                    } else if inCombat && !watch.cascadeNotified && this.Now() - watch.lastWipeAt >= 1.0 {
                        // The game put him back in combat without him seeing V inside the gate (V in view far from the
                        // post, or combat shared by the squad): wipe again, at most once a second.
                        this.ClearGuardThreats(watch, npc);
                    }
                } else if !watch.engaged {
                    // A guard that has never genuinely engaged is handled here: real detection/hit/cascade escalates
                    // it for the first time. Until then it is hostile-but-unaware (KeepSensesAwake sets Hostile so
                    // the game's own stealth detection runs) and stays out of the calm-down path below.
                    // 2026-12-05 (RedFalcon: "i want them to aggressive when they see or are affected by v"): the
                    // reset back to Neutral that used to live here is gone. It was fighting our own KeepSensesAwake
                    // (Hostile every second vs Neutral every 3 s), not the game.
                    // 2026-12-05 (RedFalcon, "they were still on me"): fresh guards re-spotted V at 75-108 m from the
                    // center right after a calm-down, engaged, and chasers far from home kept fighting. A sighting
                    // while V is past the 50 m defense line doesn't start a fight: if the game put him in combat anyway,
                    // wipe it (at most once a second). A direct hit always counts.
                    let pastLine: Bool = centerDistance > DEESCALATE_DIST && !tookHit;
                    if pastLine && (aware || scriptSightFired || watch.cascadeNotified) {
                        watch.cascadeNotified = false;
                        if inCombat && this.Now() - watch.lastWipeAt >= 1.0 {
                            this.ClearGuardThreats(watch, npc);
                            if !watch.farSightLogged {
                                watch.farSightLogged = true;
                                // 2026-12-06 (RedFalcon: "that means they saw me through an entire building"): this fires on
                                // combat, not sight; the old text always said "ve a V". Now it says which one it was.
                                GRLog("Guarida: " + this.GuardLabel(i, npc) + (sees ? " ve a V" : " en combate por el grupo del juego sin ver a V")
                                    + " con V fuera de la linea de defensa (V a " + FloatToStringPrec(centerDistance, 0) + " m del centro): no entra en combate");
                            }
                        }
                    } else if (inCombat && sees) || scriptSightFired || tookHit || watch.cascadeNotified {
                        // 2026-12-06 (RedFalcon: "they saw V but werent fully alerted yet. Thats an important distinction.
                        // in game it only counts once the red ! appears"): the first escalation used "sees V" (the game's
                        // tracked-visible flag), which is already true while the detection meter is filling; a whole squad
                        // logged "nota a V por primera vez" and then calmed 10 s later. Now only combat (the red "!"),
                        // ScriptSight, a hit or the squad cascade count.
                        if !hostile && IsDefined(npc.GetAttitudeAgent()) && IsDefined(player.GetAttitudeAgent()) {
                            npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                        }
                        watch.engaged = true;
                        watch.farSightLogged = false;
                        watch.gameCombatLogged = false;
                        watch.lastAwareAt = this.Now();
                        watch.squadAlerted = true;
                        watch.personalPursuit = tookHit;
                        // 2026-12-06 (RedFalcon: "the definition of seeing vs alerting is that they got the red ! from directly
                        // seeing V"): his own alert is combat while he sees V. Combat without seeing V (the game sharing the
                        // squad's fight, or a noise) counts as alerted by the group: 30 s search.
                        let ownAlert: Bool = (inCombat && sees) || scriptSightFired || tookHit;
                        watch.cascadeJoin = !ownAlert;
                        GRLog("Guarida: " + this.GuardLabel(i, npc) + " nota a V por primera vez y se pone hostil ("
                            + (tookHit ? "golpe directo" : scriptSightFired ? "ScriptSight" : ownAlert ? "deteccion" : "grupo") + ")");
                    } else if inCombat && this.Now() - watch.lastWipeAt >= 1.0 {
                        // 2026-12-06 (RedFalcon: "i dont think the calm is working"): the whole squad calmed and walked home,
                        // then the game's shared squad combat put every guard at his post back in combat at once (V 36 m from
                        // the center, 43-46 m from them, nobody seeing him) and they all engaged. Not an alert by RedFalcon's
                        // definition (red "!" from seeing V): clear it, at most once a second. Our squad alert above is the
                        // only way the squad pulls him in.
                        this.ClearGuardThreats(watch, npc);
                        if !watch.gameCombatLogged {
                            watch.gameCombatLogged = true;
                            GRLog("Guarida: " + this.GuardLabel(i, npc) + " en combate por el grupo del juego sin ver a V: se le borra, sigue en su puesto");
                        }
                    }
                } else {
                    // 2026-11-30 (user: "at this juncture that honestly seems more logical. it sort of
                    // feels like we've been building everything backwards frankly. working against
                    // something that didnt need to be done in the first place") - stronghold guards used
                    // to be forced Hostile the instant they spawned (OnEntityEvent's Spawned handler),
                    // before ever getting a real chance to notice V - the de-escalation framework built
                    // this whole session only ever handled calming an ALREADY-hostile guard back down and
                    // possibly re-engaging it; nothing ever handled the other half, a fresh guard's first
                    // real escalation from Neutral. That gap is also exactly why Distract Enemies/Bait
                    // never did anything useful pre-combat: a guard that's already Hostile by the time it
                    // exists has nothing left for those hacks to meaningfully change. Spawning Neutral
                    // instead (see OnEntityEvent) and escalating HERE - the first time a genuinely fresh,
                    // never-held, not-yet-hostile guard actually detects V (aware, the same real
                    // GRDetection.IsAwareOfPlayer/IsInCombat check used everywhere else this session) or
                    // takes a direct hit - means a guard that's still Neutral when Distract/Bait affects
                    // it can now actually be influenced by them before the fight even starts, instead of
                    // uselessly tickling an NPC that was already locked into Hostile from birth.
                    // scriptSightFired included per the user's call - the same engine-blind-spot backup
                    // vision check already used for re-engaging held guards, so a guard facing away from
                    // V isn't permanently blind to a first detection either. squadAlerted=true mirrors the
                    // existing sightReengage/directHit re-engage pattern, so this guard doesn't
                    // immediately get redundantly "notified" by its own squad-cascade check later in the
                    // same tick.
                    // 2026-12-05 (walls/floors): the "vuelve a ponerse hostil" re-hostile step is gone. It fired on the
                    // game's combat / shared tracking with no line of sight, in batches of 7-8 guards while V hid upstairs.
                    // Guards are kept Hostile by KeepSensesAwake anyway.
                    // 2026-12-05 (RedFalcon: "remove the leash until they no longer see V. so if v wants to play with them
                    // and lead them on a run, it is what it is. but once V hides, those guys walk back if within the limits
                    // otherwise treat it like when V shoots them and it becomes a vendetta"; "cant we do both?"; "lets drop
                    // that to 10 as well"). Replaces the distance leash (50 m from the center for home defenders, 50 m from V
                    // for a shot guard, the 150 m hard cap): while a guard keeps contact with V (his own sight, ScriptSight, a
                    // hit, or a squadmate seeing V) nothing calms him; past the reset distance (150 m from the center) the stronghold still resets
                    // and he becomes a chaser (ReleaseStronghold). Once contact has been lost for 10 s:
                    // - within the limits (guard within 50 m of the center, not shot): he calms down and walks home;
                    // - shot (personalPursuit) or out past the limits: vendetta - he keeps hunting with his senses on, and
                    //   gives up when V is more than 50 m from him or after 10 more seconds without contact, whichever first.
                    //   Contact again ends the vendetta (back in the fight, no leash).
                    let usedPersonal: Bool = watch.personalPursuit;
                    let guardCenterDistance: Float = IsDefined(strongholdSys) ? Vector4.Distance2D(npc.GetWorldPosition(), strongholdSys.GetActivePos()) : 0.0;
                    let homeDefender: Bool = guardCenterDistance <= DEESCALATE_DIST;
                    // 2026-12-05 (RedFalcon, "what happened with this guard chase"): own contact only. Counting "a squadmate
                    // sees V" kept the whole squad in the fight while one guard chased V 140 m out (ultimoConsciente=0s on
                    // all of them, V 150 m away); the cascade still pulls guards in when a squadmate spots V.
                    let contact: Bool = sees || scriptSightFired || tookHit || watch.lastAwareAt == 0.0;
                    if contact {
                        watch.lastAwareAt = this.Now();
                        if sees || scriptSightFired || tookHit {
                            watch.cascadeJoin = false;
                        }
                        if watch.vendettaAt > 0.0 {
                            watch.vendettaAt = 0.0;
                            GRLog("Guarida: " + this.GuardLabel(i, npc) + " vuelve a encontrar a V durante la venganza: sigue el combate");
                        }
                    }
                    if this.Now() - watch.lastDiagAt > 5.0 {
                        watch.lastDiagAt = this.Now();
                        GRLog("Guarida DIAG: " + this.GuardLabel(i, npc) + " personal=" + (usedPersonal ? "si" : "no")
                            + " venganza=" + (watch.vendettaAt > 0.0 ? "si" : "no")
                            + " centro=" + FloatToStringPrec(centerDistance, 0) + "m guardiaCentro=" + FloatToStringPrec(guardCenterDistance, 0)
                            + "m V=" + FloatToStringPrec(distance, 0) + "m enCombate(jugador)=" + (player.IsInCombat() ? "si" : "no")
                            + " ultimoConsciente=" + FloatToStringPrec(watch.lastAwareAt > 0.0 ? this.Now() - watch.lastAwareAt : -1.0, 1) + "s");
                        GRPushDebugLine(gi, "DIAG " + this.GuardLabel(i, npc) + ": personal=" + (usedPersonal ? "si" : "no")
                            + " venganza=" + (watch.vendettaAt > 0.0 ? "si" : "no")
                            + " centro=" + FloatToStringPrec(centerDistance, 0) + "m V=" + FloatToStringPrec(distance, 0) + "m", "Spawner");
                    }
                    // 2026-12-05 (RedFalcon: "can we prevent the boss from passing the 30m line? seems like he would want to
                    // avoid being murdered. also potentially keeps him around his soldiers"; "50 seems good for lieutenants").
                    // The game's own restricted-movement area needs an area node placed in the world (AIAssignGuardAreaCommand
                    // takes a NodeRef), so it can't be made for our sites. Instead: an engaged boss past 30 m from the
                    // center (lieutenant: 50 m) is ordered back to a point 5 m inside his line, at most every 3 s; he fights
                    // again from there. No vendetta for them (below).
                    // 2026-12-06 (RedFalcon: the lieutenant "did seem to rubberband at the limit"; "if V looses sight of them
                    // while they are outside their limits then rubberband them back. then at least its not a visual bounce";
                    // "like 2s"): while V can see him past his line nothing is done; once V hasn't seen him for 2 s he is
                    // teleported to the navmesh 5 m inside his line, if V can't see that spot either (else the old run-back
                    // order, still out of V's sight).
                    let rank: Int32 = this.GetNemesisRank(id);
                    let lineDist: Float = rank == 3 ? 30.0 : (rank == 2 ? 50.0 : 0.0);
                    if lineDist > 0.0 && IsDefined(strongholdSys) {
                        if watch.lineSnapAt > 0.0 && this.Now() - watch.lineSnapAt >= 1.0 {
                            watch.lineSnapAt = 0.0;
                            GRLog("Guarida: " + this.GuardLabel(i, npc) + " 1 s despues de devolverlo: a " + FloatToStringPrec(guardCenterDistance, 0)
                                + " m del centro (antes " + FloatToStringPrec(watch.lineSnapFrom, 0) + " m)");
                        }
                        if guardCenterDistance > lineDist + 2.0 {
                            if !watch.lineLogged {
                                watch.lineLogged = true;
                                GRLog("Guarida: " + this.GuardLabel(i, npc) + " pasa su linea (" + FloatToStringPrec(lineDist, 0) + " m, esta a "
                                    + FloatToStringPrec(guardCenterDistance, 0) + " m del centro): vuelve dentro cuando V lo pierda de vista 2 s");
                            }
                            // 2026-12-06: V 1 m from him still counted as "not seen" (outside the 60 deg cone in melee), and the
                            // snap would happen in front of V. RedFalcon: "if he's outside the vision cone let's do 3 m like the
                            // others. let's widen the cone to 80 degrees": within 3 m of V, or within 80 deg of V's facing with
                            // a clear line, counts as seen.
                            if distance < 3.0 || this.IsSeenInCone(player, npc.GetWorldPosition(), 80.0) {
                                watch.lineUnseenAt = 0.0;
                            } else if watch.lineUnseenAt <= 0.0 {
                                watch.lineUnseenAt = this.Now();
                            } else if this.Now() - watch.lineUnseenAt >= 2.0 {
                                watch.lineUnseenAt = 0.0;
                                let center: Vector4 = strongholdSys.GetActivePos();
                                let out: Vector4 = npc.GetWorldPosition() - center;
                                out.Z = 0.0;
                                let back: Vector4 = center + Vector4.Normalize(out) * (lineDist - 5.0);
                                let spot: Vector4 = this.LineSnapSpot(player, npc, center, lineDist);
                                if !Vector4.IsZero(spot) {
                                    // 2026-12-06: TeleportationFacility.Teleport logged "se lo devuelve dentro" but the guard stayed
                                    // 80-90 m out (in combat it is ignored or undone); the AI's own teleport command goes through his
                                    // behavior tree like the run-back order, which does work in combat.
                                    let tp: ref<AITeleportCommand> = new AITeleportCommand();
                                    tp.position = spot;
                                    tp.rotation = npc.GetWorldYaw();
                                    tp.doNavTest = false;
                                    let tpNpc: ref<NPCPuppet> = npc as NPCPuppet;
                                    if IsDefined(tpNpc) && IsDefined(tpNpc.GetAIControllerComponent()) {
                                        tpNpc.GetAIControllerComponent().SendCommand(tp);
                                    }
                                    watch.lineSnapAt = this.Now();
                                    watch.lineSnapFrom = guardCenterDistance;
                                    GRLog("Guarida: " + this.GuardLabel(i, npc) + " fuera de su linea y sin que V lo vea 2 s (a "
                                        + FloatToStringPrec(guardCenterDistance, 0) + " m del centro): se lo devuelve dentro");
                                } else {
                                    let backPos: Vector4 = npc.GetWorldPosition();
                                    back.Z = backPos.Z;
                                    GRMoveTo(npc as NPCPuppet, back, moveMovementType.Run, 2.0);
                                    GRLog("Guarida: " + this.GuardLabel(i, npc) + " fuera de su linea y sin que V lo vea 2 s, "
                                        + "sin sitio en navmesh dentro que V no vea: se le manda volver corriendo");
                                }
                            }
                        } else {
                            watch.lineUnseenAt = 0.0;
                            if guardCenterDistance <= lineDist {
                                watch.lineLogged = false;
                            }
                        }
                    }
                    // 2026-12-06 (RedFalcon: "if triggered by the cascade make it 30s but if triggered by stealth make it
                    // 10s"): a guard pulled in by the squad alert who hasn't found V himself yet searches 30 s before
                    // giving up (13 squad-alerted guards gave up 10 s after joining at 22-35 m from V); once he has seen
                    // or been hit by V himself, 10 s.
                    let searchFor: Float = watch.cascadeJoin ? 20.0 : 10.0; // 2026-12-06 RedFalcon: "30s is too long. let's reduce it to 20"
                    let lostContact: Bool = watch.lastAwareAt > 0.0 && this.Now() - watch.lastAwareAt > searchFor;
                    let calmWhy: String = "";
                    if watch.vendettaAt > 0.0 {
                        if distance > DEESCALATE_DIST {
                            calmWhy = "fin de la venganza: V a " + FloatToStringPrec(distance, 0) + " m de el";
                        } else if this.Now() - watch.vendettaAt > 10.0 {
                            calmWhy = "fin de la venganza: 10 s mas sin encontrar a V";
                        }
                    } else if lostContact {
                        if (usedPersonal || !homeDefender) && lineDist <= 0.0 {
                            watch.vendettaAt = this.Now();
                            GRLog("Guarida: " + this.GuardLabel(i, npc) + " pierde a V " + (usedPersonal ? "tras un golpe" : "lejos de la guarida (a "
                                + FloatToStringPrec(guardCenterDistance, 0) + " m del centro)") + ": venganza, lo busca 10 s mas");
                        } else {
                            calmWhy = "perdio a V hace " + FloatToStringPrec(searchFor, 0) + " s" + (watch.cascadeJoin ? ", alertado por el grupo sin verlo" : "");
                        }
                    }
                    if StrLen(calmWhy) > 0 {
                        // 2026-12-05 (RedFalcon): drop the fight with the game's memory wipe and stay Hostile, instead of
                        // going Neutral (which switched the game's own detection off).
                        this.WipeGuardCombat(watch, npc);
                        watch.cascadeJoin = false;
                        watch.squadAlerted = false;
                        watch.lastAwareAt = 0.0;
                        watch.holdingNeutral = true;
                        watch.personalPursuit = false;
                        // 2026-11-30 (bug: "over 100m away and none calmed") - cascadeNotified was never
                        // cleared here, only inside the holdingNeutral branch itself. A guard pulled into
                        // the fight by the squad cascade kept cascadeNotified=true straight through calming
                        // down, so if native AI's own lingering combat/pursuit flipped it back Hostile on
                        // its own the very next tick (the same drift this hold exists to suppress), the
                        // holdingNeutral branch's "no legitimate cause, snap back to Neutral" check
                        // (!watch.cascadeNotified) never fired - it looked like an still-active cascade
                        // notification, not stale leftover state, so the guard stayed genuinely Hostile and
                        // kept chasing indefinitely with no distance check ever consulted again.
                        watch.cascadeNotified = false;
                        // 2026-11-30 (user: "let's add it on a 10s timer to make hiding feel more
                        // important. So begin calmdown with 10s timer to allow them to look around a
                        // little bit, and then head back after that") - same as the cascade-drift cutoff
                        // above: mark the moment, don't force the walk-home/relaxed-state transition yet.
                        watch.calmAt = this.Now();
                        watch.returnedHome = false;
                        watch.vendettaAt = 0.0;
                        GRLog("Guarida: " + this.GuardLabel(i, npc) + " empieza a calmarse (" + calmWhy + ")");
                    }
                }
                // 2026-11-30 (user: "let's add it on a 10s timer to make hiding feel more important...
                // of course if they go hostile again, dont override it, begin the loop again") - runs
                // every tick regardless of which branch above set calmAt, but only ever acts once per
                // calm episode (returnedHome). Gated on watch.holdingNeutral specifically - if the guard
                // re-engages before the 10s is up, holdingNeutral flips false (via sightReengage/directHit
                // above) and this check simply stops firing on its own, no override needed; the NEXT time
                // it calms down again, the calm-down code above resets calmAt/returnedHome fresh, so the
                // look-around delay naturally restarts rather than picking up where the interrupted one
                // left off.
                if watch.holdingNeutral && !watch.returnedHome && watch.calmAt > 0.0 && this.Now() - watch.calmAt >= 10.0 {
                    watch.returnedHome = true;
                    watch.lastHomeMoveAt = this.Now();
                    NPCPuppet.ChangeHighLevelState(npc as NPCPuppet, gamedataNPCHighLevelState.Relaxed);
                    // 2026-12-01 (RedFalcon: "we can use the idle pose system for both"): the walk home is now
                    // TickWorkspotLoop's job - it already walks a guard more than 3 m from its post back (with a
                    // travel timeout that re-sends the walk), then poses it. This used to send its own GRMoveTo to
                    // m_spawnPositions and re-send it every 5 s, a second copy of the same job.
                    this.HandHomeToPoseLoop(i, npc);
                    GRLog("Guarida: " + this.GuardLabel(i, npc) + " termina de investigar y vuelve a su puesto (sistema de poses)");
                }
                // 2026-12-05 (RedFalcon, "they were still on me"): he stays in the calming state (re-engage gate, wipes)
                // until he is actually back - within 4 m of his post, posed, or 45 s after heading home. Becoming a
                // fresh guard at the hand-off let chasers 100+ m out re-spot V and keep fighting.
                if watch.holdingNeutral && watch.returnedHome
                    && (Vector4.Distance(npc.GetWorldPosition(), this.m_spawnPositions[i]) <= 4.0
                        || GameInstance.GetWorkspotSystem(gi).IsActorInWorkspot(npc)
                        || this.Now() - watch.lastHomeMoveAt > 45.0) {
                    watch.holdingNeutral = false;
                    watch.engaged = false;
                    watch.squadAlerted = false;
                    watch.cascadeNotified = false;
                    watch.personalPursuit = false;
                    watch.farSightLogged = false;
                    watch.lastAwareAt = 0.0;
                    GRLog("Guarida: " + this.GuardLabel(i, npc) + " de vuelta en su puesto, vuelve a vigilar");
                }
                if !watch.nearLogged {
                    if distance < 40.0 {
                        this.LogGuardNear(watch, i, npc, player, distance, inCombat);
                    }
                } else if !watch.rechecked && recheckedThisTick < 3 {
                    recheckedThisTick += 1;
                    this.RecheckGuard(watch, i, npc, player);
                }
            }
            i += 1;
        }
        let touched: Int32 = this.m_wakeCounts[0] + this.m_wakeCounts[1] + this.m_wakeCounts[2] + this.m_wakeCounts[3];
        if touched > 0 && this.m_wakeLogs < 10 {
            this.m_wakeLogs += 1;
            GRLog("Guarida: percepcion revisada (" + IntToString(this.m_wakeLogs) + "/10): sensor apagado " + IntToString(this.m_wakeCounts[0])
                + ", rastreador apagado " + IntToString(this.m_wakeCounts[1]) + ", no hostil " + IntToString(this.m_wakeCounts[2])
                + ", motor sin detectar a V " + IntToString(this.m_wakeCounts[3]));
        }
    }

    private func LogGuardNear(watch: ref<GRGuardWatch>, index: Int32, npc: ref<ScriptedPuppet>, player: ref<PlayerPuppet>, distance: Float, inCombat: Bool) {
        let label: String = this.GuardLabel(index, npc);
        watch.nearLogged = true;
        let ai: ref<AIHumanComponent> = npc.GetAIControllerComponent();
        watch.nearTicks = IsDefined(ai) ? Cast<Int32>(ai.GetUpdateTickCount()) : 0;
        GRLog("Guarida: " + label + " con V a " + FloatToStringPrec(distance, 0) + " m | " + this.GuardStatus(npc, player, true));
        let pos: Vector4 = npc.GetWorldPosition();
        let groundZ: Float = 0.0;
        if !inCombat && this.GroundBelow(pos, groundZ) && pos.Z - groundZ > 0.5 {
            watch.moved = true;
            GameInstance.GetTeleportationFacility(this.GetGameInstance()).Teleport(npc, new Vector4(pos.X, pos.Y, groundZ, 1.0), Quaternion.ToEulerAngles(npc.GetWorldOrientation()));
            GRLog("Guarida: " + label + " FLOTANDO a " + FloatToStringPrec(pos.Z - groundZ, 2) + " m del suelo: se lo baja");
        }
    }

    private func RecheckGuard(watch: ref<GRGuardWatch>, index: Int32, npc: ref<ScriptedPuppet>, player: ref<PlayerPuppet>) {
        watch.rechecked = true;
        let ai: ref<AIHumanComponent> = npc.GetAIControllerComponent();
        let frozen: Bool = IsDefined(ai) && Cast<Int32>(ai.GetUpdateTickCount()) == watch.nearTicks;
        if frozen {
            ai.ForceTickNextFrame();
        }
        if frozen || watch.moved {
            GRLog("Guarida: " + this.GuardLabel(index, npc) + " un tick despues" + (frozen ? " | IA SIN AVANZAR (ticksIA igual): se fuerza un tick" : "")
                + (watch.moved ? " | tras bajarlo" : "") + " | " + this.GuardStatus(npc, player, true));
        }
    }

    // Crew members present and still up (GRDetection's last-one-standing check).
    public func GetStandingCrew() -> array<EntityID> {
        let up: array<EntityID>;
        for id in this.m_entityIDs {
            if !ArrayContains(this.m_confirmedDead, id) {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as ScriptedPuppet;
                if !GRDetection.IsNeutralized(npc) {
                    ArrayPush(up, id);
                }
            }
        }
        return up;
    }

    public func CountStanding() -> Int32 {
        let alive: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            if !ArrayContains(this.m_confirmedDead, this.m_entityIDs[i]) {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
                if !IsDefined(npc) || !GRDetection.IsNeutralized(npc) {
                    alive += 1;
                }
            }
            i += 1;
        }
        return alive;
    }

    // 2026-11-30 stronghold overhaul (user request: "a stronghold should be considered fallen once all
    // nemeses are killed, not just everyone"): true once every spawned guard with a real roster nemesisId
    // (m_nemesisIDs[i] != 0, same field AddMember/SpawnAt already tag a promoted member with) is
    // neutralized - plain mooks (nemesisId == 0) are ignored entirely, so they can keep fighting/fleeing
    // after the site is already "cleared" for relocation/intel-reset purposes.
    public func AllNemesesNeutralized() -> Bool {
        let sawNemesis: Bool = false;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            // Use m_wasNemesis, not m_nemesisIDs[i] > 0 - MarkDead() zeroes the latter back to 0 the
            // instant this Nemesis actually dies, which used to make an already-dead Nemesis invisible to
            // this very check (see m_wasNemesis's declaration comment).
            if this.m_wasNemesis[i] {
                sawNemesis = true;
                if !ArrayContains(this.m_confirmedDead, this.m_entityIDs[i]) {
                    let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
                    if !IsDefined(npc) || !GRDetection.IsNeutralized(npc) {
                        return false;
                    }
                }
            }
            i += 1;
        }
        // No actual roster Nemesis was ever part of this fight (e.g. the gang currently has none alive) -
        // nothing to single out, so fall back to the old "everyone down" rule instead of vacuously
        // reporting cleared the instant guards spawn.
        return sawNemesis || this.CountStanding() == 0;
    }

    public func IsAmbushActive() -> Bool {
        return this.m_ambushActive;
    }

    public func IsPoliceImmune() -> Bool {
        return this.m_policeImmune;
    }

    private func IsWeaponDrawn(player: ref<PlayerPuppet>) -> Bool {
        return IsDefined(GameInstance.GetTransactionSystem(this.GetGameInstance()).GetItemInSlot(player, t"AttachmentSlots.WeaponRight"));
    }

    private func TickImmunity() {
        if !this.m_policeImmune || this.IsRaidActive() {
            return;
        }
        let now: Float = this.Now();
        if this.m_immuneRaidEnd == 0.0 {
            this.m_immuneRaidEnd = now;
        }
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) || !this.IsWeaponDrawn(player) || now - this.m_immuneRaidEnd > 60.0 {
            this.m_policeImmune = false;
            GRLog("Redada: fin de la inmunidad ante la policia");
        }
    }

    // 2026-12-11 (RedFalcon, "let's do 1"): dev test - can an NPC on foot path all the way to a stronghold (hundreds of
    // metres, past the loaded navmesh)? Orders the looked-at NPC to walk there (GRMoveTo, navigation on) and logs progress
    // every 5 s until it arrives, stalls for 30 s, or unloads. GR Spawn Studio button "Test: walk target to <gang> stronghold".
    private let m_devWalkId: EntityID;
    private let m_devWalkDest: Vector4;
    private let m_devWalkLastPos: Vector4;
    private let m_devWalkStartDist: Float;
    private let m_devWalkLastLog: Float;
    private let m_devWalkStillSince: Float;
    private let m_devWalkActive: Bool;

    public func DevWalkHome(gang: String) -> String {
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        let sh: ref<GRStronghold> = GRStronghold.Get(gi);
        if !IsDefined(player) || !IsDefined(sh) {
            return "sin jugador/guarida";
        }
        let npc: ref<NPCPuppet> = GameInstance.GetTargetingSystem(gi).GetLookAtObject(player, false, false) as NPCPuppet;
        if !IsDefined(npc) || npc.IsDead() {
            return "mira a un NPC vivo";
        }
        let dest: Vector4 = sh.GetGangSitePosition(gang);
        if Vector4.IsZero(dest) {
            return gang + " no tiene guarida";
        }
        // 2026-12-11 (RedFalcon: "make the walking test be a scared fleer so we can test that too"): the target panics
        // (the game's own flee reaction: panic animation and sounds), then after 3 s sprints home along the sidewalks
        // (GRWalkRoutes, Sidewalks.reds), which logs "Ruta acera: Prueba huida: ...".
        let routes: ref<GRWalkRoutes> = GRWalkRoutes.Get(gi);
        if !IsDefined(routes) {
            return "sin sistema de rutas";
        }
        if IsDefined(npc.GetAttitudeAgent()) && IsDefined(player.GetAttitudeAgent()) {
            npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Neutral);
        }
        let reactions: ref<ReactionManagerComponent> = npc.GetStimReactionComponent();
        let panicked: Bool = IsDefined(reactions) && reactions.GRForceFlee(player);
        routes.StartRoute(npc.GetEntityID(), dest, moveMovementType.Sprint, true, 3.0, "Prueba huida");
        this.m_devWalkActive = false;
        let msg: String = "Prueba huida a guarida " + gang + ": " + EntityID.ToDebugString(npc.GetEntityID()) + (panicked ? " entra en panico" : " (sin reaccion de panico)")
            + " y corre por la acera, " + IntToString(Cast<Int32>(Vector4.Distance2D(npc.GetWorldPosition(), dest))) + " m en linea recta";
        GRDebugLog(gi, msg, "Spawner");
        return msg;
    }

    private func TickDevWalkHome() {
        if !this.m_devWalkActive {
            return;
        }
        let gi: GameInstance = this.GetGameInstance();
        let now: Float = this.Now();
        if now - this.m_devWalkLastLog < 5.0 {
            return;
        }
        this.m_devWalkLastLog = now;
        let npc: ref<NPCPuppet> = GameInstance.FindEntityByID(gi, this.m_devWalkId) as NPCPuppet;
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        if !IsDefined(npc) {
            this.m_devWalkActive = false;
            GRDebugLog(gi, "Prueba caminar: el NPC se descargo (ultima posicion a " + IntToString(Cast<Int32>(Vector4.Distance2D(this.m_devWalkLastPos, this.m_devWalkDest)))
                + " m de la guarida)", "Spawner");
            return;
        }
        let pos: Vector4 = npc.GetWorldPosition();
        let left: Float = Vector4.Distance2D(pos, this.m_devWalkDest);
        let moved: Float = Vector4.Distance2D(pos, this.m_devWalkLastPos);
        this.m_devWalkLastPos = pos;
        let fromV: Int32 = IsDefined(player) ? Cast<Int32>(Vector4.Distance2D(pos, player.GetWorldPosition())) : -1;
        if left <= 6.0 {
            this.m_devWalkActive = false;
            GRDebugLog(gi, "Prueba caminar: LLEGO a la guarida (" + IntToString(Cast<Int32>(this.m_devWalkStartDist)) + " m recorridos en linea recta)", "Spawner");
            return;
        }
        if moved < 1.0 {
            if this.m_devWalkStillSince == 0.0 {
                this.m_devWalkStillSince = now;
            }
        } else {
            this.m_devWalkStillSince = 0.0;
        }
        let still: Float = this.m_devWalkStillSince == 0.0 ? 0.0 : now - this.m_devWalkStillSince;
        GRDebugLog(gi, "Prueba caminar: faltan " + IntToString(Cast<Int32>(left)) + " m, se movio " + FloatToStringPrec(moved, 1) + " m en 5 s, a "
            + IntToString(fromV) + " m de V" + (still > 0.0 ? ", parado " + IntToString(Cast<Int32>(still)) + " s" : ""), "Spawner");
        if still >= 30.0 {
            this.m_devWalkActive = false;
            GRDebugLog(gi, "Prueba caminar: SE RINDE, parado 30 s a " + IntToString(Cast<Int32>(left)) + " m de la guarida", "Spawner");
        }
    }

    // 2026-12-11 (RedFalcon: "lets build a car spawn test then using the lane info"): dev test of the lane map
    // (r6/tweaks/GangRetaliation/lanes.yaml, build/build_lanes.py). Car lanes, each stored in its direction of travel:
    // flags, pointCount, then x, y, z per point. Loaded once, on the first test.
    private let m_carLanes: array<Float>;
    private let m_carLanesLoaded: Bool;
    // 2026-12-30 (RedProfiler: one lookup read all 15,906 lanes, ~80 ms; a car raid froze the game 6 s): the lanes by 50 m
    // square, built by build_lanes.py. m_laneCell = where each square's list starts in m_laneCellLane (lane numbers,
    // ascending), m_laneOff = where each lane starts in m_carLanes.
    private let m_laneOff: array<Int32>;
    private let m_laneCell: array<Int32>;
    private let m_laneCellLane: array<Int32>;
    private let m_laneSeen: array<Int32>;
    private let m_laneStamp: Int32;
    private let m_laneCols: Int32;
    private let m_laneRows: Int32;
    private let m_laneSize: Float;
    private let m_laneMinX: Float;
    private let m_laneMinY: Float;
    private let m_laneLoadGroup: Int32;
    private let m_laneLoadBlock: Int32;
    private let m_devLaneSpawn: Bool;
    private let m_devCarWatchUntil: Float;
    private let m_devCarSpawn: Vector4;
    private let m_devCarLastLog: Float;
    private let m_devDrivePendingGang: String;
    private let m_devDriveGang: String;
    private let m_devDriveDest: Vector4;
    private let m_devDriveLastPos: Vector4;
    private let m_devDriveLastLog: Float;
    private let m_devDriveStillSince: Float;
    private let m_devDriveStart: Float;
    private let m_devDriveResent: Int32;
    private let m_devDriveHome: Vector4;
    private let m_devDriveWalking: Bool;
    private let m_devDriveWalkSent: Bool;

    // Closest point on any car lane to `target` (3D, so an overpass above doesn't win over the street below).
    // Returns the distance, or -1 if there are no lanes.
    private func NearestLanePoint(target: Vector4, out best: Vector4) -> Float {
        let radius: Float = 100.0;
        let d: Float = this.NearestLanePointIn(target, radius, best);
        while (d < 0.0 || d > radius) && radius < 30000.0 {
            radius *= 4.0;
            d = this.NearestLanePointIn(target, radius, best);
        }
        return d;
    }

    private func NearestLanePointIn(target: Vector4, radius: Float, out best: Vector4) -> Float {
        let bestD: Float = -1.0;
        let near: array<Int32> = this.LanesNear(target, radius);
        for i in near {
            let count: Int32 = Cast<Int32>(this.m_carLanes[i + 1]);
            let p0: Int32 = i + 2;
            if count >= 2 {
                let k: Int32 = 0;
                while k < count - 1 {
                    let o: Int32 = p0 + k * 3;
                    let a: Vector4 = new Vector4(this.m_carLanes[o], this.m_carLanes[o + 1], this.m_carLanes[o + 2], 1.0);
                    let b: Vector4 = new Vector4(this.m_carLanes[o + 3], this.m_carLanes[o + 4], this.m_carLanes[o + 5], 1.0);
                    let seg: Vector4 = b - a;
                    let len2: Float = Vector4.Dot(seg, seg);
                    let t: Float = len2 > 0.01 ? ClampF(Vector4.Dot(target - a, seg) / len2, 0.0, 1.0) : 0.0;
                    let p: Vector4 = a + seg * t;
                    let d: Float = Vector4.Distance(p, target);
                    if bestD < 0.0 || d < bestD {
                        bestD = d;
                        best = p;
                    }
                    k += 1;
                }
            }
        }
        return bestD;
    }

    // Walk phase of the drive-home test: crew out at the lane point, walk to the stronghold; the Nemesis
    // (slot 0) is tracked. Ends on arrival (6 m), 30 s without moving, or unload.
    private func TickDevDriveWalk(player: ref<PlayerPuppet>, now: Float) {
        let gi: GameInstance = this.GetGameInstance();
        let lead: ref<NPCPuppet>;
        if ArraySize(this.m_entityIDs) > 0 {
            lead = GameInstance.FindEntityByID(gi, this.m_entityIDs[0]) as NPCPuppet;
        }
        if !IsDefined(lead) {
            GRDebugLog(gi, "Prueba conducir: el Nemesis se descargo caminando (ultima posicion a " + IntToString(Cast<Int32>(Vector4.Distance2D(this.m_devDriveLastPos, this.m_devDriveHome))) + " m de la guarida)", "Spawner");
            this.EndEncounter("Prueba conducir: descargado a pie");
            return;
        }
        let pos: Vector4 = lead.GetWorldPosition();
        let left: Float = Vector4.Distance2D(pos, this.m_devDriveHome);
        if !this.m_devDriveWalkSent {
            this.m_devDriveWalkSent = true;
            this.SendDevDriveWalk();
            this.m_devDriveLastPos = pos;
            this.m_devDriveStillSince = 0.0;
            this.m_devDriveResent = 0;
            GRDebugLog(gi, "Prueba conducir: caminando a la guarida, faltan " + IntToString(Cast<Int32>(left)) + " m", "Spawner");
            return;
        }
        let moved: Float = Vector4.Distance2D(pos, this.m_devDriveLastPos);
        this.m_devDriveLastPos = pos;
        if left <= 6.0 {
            GRDebugLog(gi, "Prueba conducir: LLEGO a la guarida a pie en " + IntToString(Cast<Int32>(now - this.m_devDriveStart)) + " s en total", "Spawner");
            this.EndEncounter("Prueba conducir: llego");
            return;
        }
        if moved < 1.0 {
            if this.m_devDriveStillSince == 0.0 {
                this.m_devDriveStillSince = now;
            }
        } else {
            this.m_devDriveStillSince = 0.0;
        }
        let still: Float = this.m_devDriveStillSince == 0.0 ? 0.0 : now - this.m_devDriveStillSince;
        GRDebugLog(gi, "Prueba conducir: a pie, faltan " + IntToString(Cast<Int32>(left)) + " m, se movio " + FloatToStringPrec(moved, 1) + " m en 5 s, a "
            + IntToString(Cast<Int32>(Vector4.Distance2D(pos, player.GetWorldPosition()))) + " m de V" + (still > 0.0 ? ", parado " + IntToString(Cast<Int32>(still)) + " s" : ""), "Spawner");
        if still >= 45.0 {
            GRDebugLog(gi, "Prueba conducir: SE RINDE a pie, parado 45 s a " + IntToString(Cast<Int32>(left)) + " m de la guarida", "Spawner");
            this.EndEncounter("Prueba conducir: atascado a pie");
        }
    }

    // 2026-12-11: along the sidewalks (GRWalkRoutes, Sidewalks.reds); it re-sends and skips stuck legs itself.
    private func SendDevDriveWalk() {
        let routes: ref<GRWalkRoutes> = GRWalkRoutes.Get(this.GetGameInstance());
        let c: Int32 = 0;
        while c < ArraySize(this.m_entityIDs) {
            let member: ref<NPCPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[c]) as NPCPuppet;
            if IsDefined(member) && !member.IsDead() {
                if IsDefined(routes) {
                    if c == 0 {
                        routes.StartRoute(member.GetEntityID(), this.m_devDriveHome, moveMovementType.Walk, false, 0.0, "Prueba conducir (Nemesis)");
                    } else {
                        routes.FollowRoute(member.GetEntityID(), this.m_entityIDs[0], moveMovementType.Walk, "Prueba conducir (escolta)");
                    }
                } else {
                    GRMoveTo(member, this.m_devDriveHome, moveMovementType.Walk, 3.0);
                }
            }
            c += 1;
        }
    }

    private func LoadCarLanes() -> Bool {
        while !this.m_carLanesLoaded {
            this.LoadCarLanesStep();
        }
        return ArraySize(this.m_carLanes) > 0;
    }

    // One block of the lane map (2026-12-30: Tick loads one a second in the background, so the first car event after a load
    // doesn't have to read it all at once).
    private func LoadCarLanesStep() {
        if this.m_carLanesLoaded {
            return;
        }
        let name: String = this.m_laneLoadGroup == 0 ? "car" : (this.m_laneLoadGroup == 1 ? "carOff" : (this.m_laneLoadGroup == 2 ? "carCell" : "carCellLane"));
        let blocks: Int32 = TweakDBInterface.GetInt(TDBID.Create("GRLanes." + name + "Blocks"), 0);
        if this.m_laneLoadBlock < blocks {
            let part: array<Float> = TweakDBInterface.GetFloatArray(TDBID.Create("GRLanes." + name + "_" + IntToString(this.m_laneLoadBlock)));
            if this.m_laneLoadGroup == 0 {
                for v in part {
                    ArrayPush(this.m_carLanes, v);
                }
            } else if this.m_laneLoadGroup == 1 {
                for v in part {
                    ArrayPush(this.m_laneOff, Cast<Int32>(v));
                }
            } else if this.m_laneLoadGroup == 2 {
                for v in part {
                    ArrayPush(this.m_laneCell, Cast<Int32>(v));
                }
            } else {
                for v in part {
                    ArrayPush(this.m_laneCellLane, Cast<Int32>(v));
                }
            }
            this.m_laneLoadBlock += 1;
            return;
        }
        this.m_laneLoadBlock = 0;
        this.m_laneLoadGroup += 1;
        if this.m_laneLoadGroup < 4 {
            return;
        }
        this.m_carLanesLoaded = true;
        this.m_laneCols = TweakDBInterface.GetInt(t"GRLanes.gridCols", 0);
        this.m_laneRows = TweakDBInterface.GetInt(t"GRLanes.gridRows", 0);
        this.m_laneSize = Cast<Float>(TweakDBInterface.GetInt(t"GRLanes.gridCell", 50));
        this.m_laneMinX = Cast<Float>(TweakDBInterface.GetInt(t"GRLanes.gridMinX", 0));
        this.m_laneMinY = Cast<Float>(TweakDBInterface.GetInt(t"GRLanes.gridMinY", 0));
        let squares: Int32 = this.m_laneCols * this.m_laneRows;
        if squares == 0 || ArraySize(this.m_laneCell) != squares + 1 || ArraySize(this.m_laneCellLane) != this.m_laneCell[squares] {
            GRDebugLog(this.GetGameInstance(), "Carriles: datos incompletos (lanes.yaml viejo o sin TweakXL), no se usan", "Spawner");
            ArrayClear(this.m_carLanes);
            return;
        }
        ArrayResize(this.m_laneSeen, ArraySize(this.m_laneOff));
        GRDebugLog(this.GetGameInstance(), "Carriles: " + IntToString(ArraySize(this.m_laneOff)) + " carriles, " + IntToString(ArraySize(this.m_carLanes)) + " valores, "
            + IntToString(squares) + " cuadros cargados", "Spawner");
    }

    // Where each lane that comes within `radius` m of `center` (flat) starts in m_carLanes, in the lane map's own order. Goes by
    // whole squares, so lanes a bit further off are in it too: callers still check the distance.
    private func LanesNear(center: Vector4, radius: Float) -> array<Int32> {
        let found: array<Int32>;
        if ArraySize(this.m_laneSeen) == 0 {
            return found;
        }
        let r: Float = radius + 1.0;
        let x0: Int32 = Max(0, FloorF((center.X - r - this.m_laneMinX) / this.m_laneSize));
        let x1: Int32 = Min(this.m_laneCols - 1, FloorF((center.X + r - this.m_laneMinX) / this.m_laneSize));
        let y0: Int32 = Max(0, FloorF((center.Y - r - this.m_laneMinY) / this.m_laneSize));
        let y1: Int32 = Min(this.m_laneRows - 1, FloorF((center.Y + r - this.m_laneMinY) / this.m_laneSize));
        this.m_laneStamp += 1;
        let lanes: array<Int32>;
        let low: Int32 = ArraySize(this.m_laneSeen);
        let high: Int32 = -1;
        let y: Int32 = y0;
        while y <= y1 {
            let x: Int32 = x0;
            while x <= x1 {
                let square: Int32 = y * this.m_laneCols + x;
                let k: Int32 = this.m_laneCell[square];
                let end: Int32 = this.m_laneCell[square + 1];
                while k < end {
                    let lane: Int32 = this.m_laneCellLane[k];
                    if this.m_laneSeen[lane] != this.m_laneStamp {
                        this.m_laneSeen[lane] = this.m_laneStamp;
                        ArrayPush(lanes, lane);
                        low = Min(low, lane);
                        high = Max(high, lane);
                    }
                    k += 1;
                }
                x += 1;
            }
            y += 1;
        }
        // Back in lane order, as the whole-map loops had it (it decides ties): a few by insertion, many by reading the marks.
        if ArraySize(lanes) <= 120 {
            let a: Int32 = 1;
            while a < ArraySize(lanes) {
                let v: Int32 = lanes[a];
                let b: Int32 = a - 1;
                while b >= 0 && lanes[b] > v {
                    lanes[b + 1] = lanes[b];
                    b -= 1;
                }
                lanes[b + 1] = v;
                a += 1;
            }
            for sorted in lanes {
                ArrayPush(found, this.m_laneOff[sorted]);
            }
            return found;
        }
        let m: Int32 = low;
        while m <= high {
            if this.m_laneSeen[m] == this.m_laneStamp {
                ArrayPush(found, this.m_laneOff[m]);
            }
            m += 1;
        }
        return found;
    }

    // mode 0 = lane-spawned vehicle ambush (drives to V), 1 = lane-spawned car drives to `gang`'s stronghold, -1 = clear.
    public func DevLaneCarTest(mode: Int32, gang: String) -> String {
        if mode < 0 {
            this.m_devLaneSpawn = false;
            this.m_devDrivePendingGang = "";
            return "";
        }
        if !this.LoadCarLanes() {
            return "sin datos de carriles (falta lanes.yaml o TweakXL)";
        }
        this.m_devLaneSpawn = true;
        this.m_devDrivePendingGang = mode == 1 ? gang : "";
        return "ok";
    }

    // Every point (every 8 m along each segment) on a car lane 50-90 m from V, within 6 m of V's height. Tried best
    // first by how well the lane's travel direction points at `target` (V, or the stronghold), so the car spawns
    // in the lane flowing that way (one-way streets included). Checks: out of V's sight, room for a car, and for an
    // ambush a walkable path back to V no longer than 2x the distance (first 12 only, it's the costly one).
    // A convoy retry skips road points within 40 m of a spot that already failed (m_convoyLaneAvoid, empty otherwise).
    private func LaneSpotAvoided(p: Vector4) -> Bool {
        for a in this.m_convoyLaneAvoid {
            if Vector4.Distance2D(a, p) < 40.0 {
                return true;
            }
        }
        return false;
    }

    private func FindLaneSpot(player: ref<PlayerPuppet>, target: Vector4, minD: Float, maxD: Float, out spawnPos: Vector4, out spawnOri: Quaternion) -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        let playerPos: Vector4 = player.GetWorldPosition();
        let toV: Bool = Vector4.Distance2D(target, playerPos) < 1.0;
        // Stronghold drive test (target is not V): spawn in view, in front of V, nearest to 10 m first.
        let devFront: Bool = !toV;
        let fwd: Vector4 = player.GetWorldForward();
        fwd.Z = 0.0;
        let candPos: array<Vector4>;
        let candDir: array<Vector4>;
        let candAngle: array<Float>;
        let candFlags: array<Int32>;
        let ringHigh: Int32 = 0;
        let ringPastV: Int32 = 0;
        let near: array<Int32> = this.LanesNear(playerPos, maxD);
        for i in near {
            let flags: Int32 = Cast<Int32>(this.m_carLanes[i]);
            let count: Int32 = Cast<Int32>(this.m_carLanes[i + 1]);
            let p0: Int32 = i + 2;
            if count >= 2 {
                let k: Int32 = 0;
                while k < count - 1 {
                    let o: Int32 = p0 + k * 3;
                    let a: Vector4 = new Vector4(this.m_carLanes[o], this.m_carLanes[o + 1], this.m_carLanes[o + 2], 1.0);
                    let b: Vector4 = new Vector4(this.m_carLanes[o + 3], this.m_carLanes[o + 4], this.m_carLanes[o + 5], 1.0);
                    // cheap reject: both ends far outside the ring (segments are short after thinning, < ~100 m)
                    let da: Float = Vector4.Distance2D(a, playerPos);
                    let db: Float = Vector4.Distance2D(b, playerPos);
                    if (da < maxD + 110.0 || db < maxD + 110.0) && Vector4.Distance2D(a, b) > 0.5 {
                        let seg: Vector4 = b - a;
                        let dir: Vector4 = seg;
                        dir.Z = 0.0;
                        dir = Vector4.Normalize(dir);
                        let steps: Int32 = Max(1, CeilF(Vector4.Distance2D(a, b) / 8.0));
                        let s: Int32 = 0;
                        while s < steps {
                            let p: Vector4 = a + seg * (Cast<Float>(s) / Cast<Float>(steps));
                            let d: Float = Vector4.Distance2D(p, playerPos);
                            let toTarget: Vector4 = target - p;
                            toTarget.Z = 0.0;
                            let fromV: Vector4 = p - playerPos;
                            fromV.Z = 0.0;
                            // 2026-12-11 (RedFalcon: the stronghold car "swerved towards me and then crashed into a post"):
                            // V was between the car and the stronghold. Driving off, the way to the target must not run
                            // back past V (same 90 deg rule as SendHome).
                            let pastV: Bool = !toV && Vector4.GetAngleBetween(toTarget, fromV) > 90.0;
                            if d >= minD && d <= maxD && AbsF(p.Z - playerPos.Z) > 6.0 {
                                ringHigh += 1;
                            } else if d >= minD && d <= maxD && pastV {
                                ringPastV += 1;
                            }
                            if d >= minD && d <= maxD && AbsF(p.Z - playerPos.Z) <= 6.0 && !pastV && !this.LaneSpotAvoided(p) {
                                ArrayPush(candPos, p);
                                ArrayPush(candDir, dir);
                                if devFront {
                                    let front: Bool = Vector4.GetAngleBetween(fwd, fromV) <= 40.0;
                                    ArrayPush(candAngle, (front ? 0.0 : 1000.0) + AbsF(d - 10.0));
                                } else {
                                    ArrayPush(candAngle, Vector4.GetAngleBetween(dir, toTarget));
                                }
                                ArrayPush(candFlags, flags);
                            }
                            s += 1;
                        }
                    }
                    k += 1;
                }
            }
        }
        let total: Int32 = ArraySize(candPos);
        let tried: array<Bool>;
        ArrayResize(tried, total);
        let spatial: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(gi);
        let box: Vector4 = new Vector4(2.5, 4.0, 1.0, 0.0);
        let seen: Int32 = 0;
        let blocked: Int32 = 0;
        let noPath: Int32 = 0;
        let pathChecks: Int32 = 0;
        let attempt: Int32 = 0;
        while attempt < total && attempt < 80 {
            let best: Int32 = -1;
            let c: Int32 = 0;
            while c < total {
                if !tried[c] && (best < 0 || candAngle[c] < candAngle[best]) {
                    best = c;
                }
                c += 1;
            }
            if best < 0 {
                attempt = total;
            } else {
                tried[best] = true;
                attempt += 1;
                let p: Vector4 = candPos[best];
                let eye: Vector4 = p;
                eye.Z += 1.0;
                let query: Vector4 = p;
                query.Z += box.Z + 0.2;
                let rotation: EulerAngles = Quaternion.ToEulerAngles(Quaternion.BuildFromDirectionVector(candDir[best]));
                let hitStatic: TraceResult;
                let hitVehicle: TraceResult;
                // 2026-12-11 (RedFalcon: "can we adjust it to include the facing direction"): on an open street every lane
                // point had a clear line to V, even straight behind V (12 of 12 "seen"). Now seen = within V's view
                // (PlayerSeesPos: 50 deg cone + line of sight), as the ambush walk-off uses.
                if !devFront && this.PlayerSeesPos(player, eye) {
                    seen += 1;
                } else if spatial.Overlap(box, query, rotation, n"Static", hitStatic) || spatial.Overlap(box, query, rotation, n"Vehicle", hitVehicle) {
                    blocked += 1;
                } else {
                    let pathOk: Bool = true;
                    if toV && !this.m_laneSkipPath {
                        if pathChecks >= 12 {
                            pathOk = false;
                        } else {
                            pathChecks += 1;
                            let path: ref<NavigationPath> = GameInstance.GetNavigationSystem(gi).CalculatePathOnlyHumanNavmesh(p, playerPos, NavGenAgentSize.Human, 5.0);
                            let pathLength: Float = IsDefined(path) ? path.CalculateLength() : 0.0;
                            pathOk = pathLength > 0.0 && pathLength <= 2.0 * Vector4.Distance2D(p, playerPos);
                        }
                    }
                    if !pathOk {
                        noPath += 1;
                    } else {
                        spawnPos = p;
                        spawnPos.Z += 0.2;
                        // 2026-12-11 (Badlands: the lane car vanished ~7 s after spawning): Badlands roads lie on the
                        // terrain and the lane height can sit inside it. There only (RedFalcon: "in the badlands its not an
                        // issue" - no overpasses; city lane cars spawned fine as they were): drop onto the real ground
                        // (highest hit within 6 m) + 0.3 m.
                        let laneGround: Float;
                        if this.IsInBadlands() && this.GroundNear(p, p.Z, 6.0, laneGround) {
                            spawnPos.Z = laneGround + 0.3;
                        }
                        spawnOri = Quaternion.BuildFromDirectionVector(candDir[best]);
                        GRDebugLog(gi, "Carril: auto en carril (flags " + IntToString(candFlags[best]) + ") a " + IntToString(Cast<Int32>(Vector4.Distance2D(p, playerPos)))
                            + " m de V, sentido a " + IntToString(Cast<Int32>(candAngle[best])) + " grados del objetivo | " + IntToString(total) + " puntos, a la vista "
                            + IntToString(seen) + ", sin hueco " + IntToString(blocked) + ", sin camino " + IntToString(noPath)
                            + ", suelo " + FloatToStringPrec(spawnPos.Z - 0.3 - p.Z, 2) + " m sobre el carril", "Spawner");
                        return true;
                    }
                }
            }
        }
        GRDebugLog(gi, "Carril: sin sitio | " + IntToString(total) + " puntos en el anillo " + IntToString(Cast<Int32>(minD)) + "-" + IntToString(Cast<Int32>(maxD)) + " m (descartados: altura +-6 m de V "
            + IntToString(ringHigh) + ", pasado V " + IntToString(ringPastV) + "), probados " + IntToString(attempt) + ", a la vista "
            + IntToString(seen) + ", sin hueco " + IntToString(blocked) + ", sin camino " + IntToString(noPath) + (pathChecks >= 12 ? " (tope de 12 caminos calculados)" : ""), "Spawner");
        return false;
    }

    private func DevDriveGetOut(carPos: Vector4, now: Float, why: String) {
        let gi: GameInstance = this.GetGameInstance();
        let c: Int32 = 0;
        while c < ArraySize(this.m_entityIDs) {
            let member: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[c]) as ScriptedPuppet;
            if IsDefined(member) {
                let unmount: ref<AIUnmountCommand> = new AIUnmountCommand();
                unmount.mountData = this.MountData(c);
                unmount.mountData.isInstant = false;
                member.GetAIControllerComponent().SendCommand(unmount);
            }
            c += 1;
        }
        this.m_devDriveWalking = true;
        this.m_devDriveWalkSent = false;
        this.m_devDriveLastLog = now;
        GRDebugLog(gi, "Prueba conducir: " + why + "; se bajan y caminan " + IntToString(Cast<Int32>(Vector4.Distance2D(carPos, this.m_devDriveHome))) + " m hasta la guarida", "Spawner");
    }

    // Drive-home test: progress every 5 s; ends on arrival (30 m), 30 s without moving, unload, or 15 min.
    private func TickDevDriveHome(vehicle: ref<VehicleObject>, player: ref<PlayerPuppet>, now: Float) {
        let gi: GameInstance = this.GetGameInstance();
        // 2026-12-11 (RedFalcon: "they drove past the valentinos stronghold and just stopped"): arrival is checked every
        // tick (it was every 5 s, up to ~70 m late at 50 km/h), and the crew always get out and walk unless the car is
        // already within 8 m of the stronghold (the lane point was exactly 30 m out, which skipped the walk).
        if !this.m_devDriveWalking && IsDefined(vehicle) && Vector4.Distance2D(vehicle.GetWorldPosition(), this.m_devDriveDest) <= 30.0 {
            let carPos: Vector4 = vehicle.GetWorldPosition();
            if Vector4.Distance2D(carPos, this.m_devDriveHome) > 8.0 {
                this.DevDriveGetOut(carPos, now, "LLEGO al carril en " + IntToString(Cast<Int32>(now - this.m_devDriveStart)) + " s");
                return;
            }
            GRDebugLog(gi, "Prueba conducir: LLEGO a la guarida en " + IntToString(Cast<Int32>(now - this.m_devDriveStart)) + " s", "Spawner");
            this.EndEncounter("Prueba conducir: llego");
            return;
        }
        if now - this.m_devDriveLastLog < 5.0 {
            return;
        }
        this.m_devDriveLastLog = now;
        if this.m_devDriveWalking {
            this.TickDevDriveWalk(player, now);
            return;
        }
        if !IsDefined(vehicle) {
            GRDebugLog(gi, "Prueba conducir: el auto se descargo (ultima posicion a " + IntToString(Cast<Int32>(Vector4.Distance2D(this.m_devDriveLastPos, this.m_devDriveDest))) + " m de la guarida)", "Spawner");
            this.EndEncounter("Prueba conducir: descargado");
            return;
        }
        let pos: Vector4 = vehicle.GetWorldPosition();
        let left: Float = Vector4.Distance2D(pos, this.m_devDriveDest);
        let moved: Float = Vector4.Distance2D(pos, this.m_devDriveLastPos);
        this.m_devDriveLastPos = pos;
        if moved < 1.0 {
            if this.m_devDriveStillSince == 0.0 {
                this.m_devDriveStillSince = now;
            }
        } else {
            this.m_devDriveStillSince = 0.0;
        }
        let still: Float = this.m_devDriveStillSince == 0.0 ? 0.0 : now - this.m_devDriveStillSince;
        // After a crash the native drive can just sit there: re-send the order once at 10 s stuck.
        if still >= 10.0 && this.m_devDriveResent == 0 {
            this.m_devDriveResent += 1;
            let again: ref<AIVehicleDriveToPointAutonomousCommand> = new AIVehicleDriveToPointAutonomousCommand();
            again.targetPosition = Vector4.Vector4To3(this.m_devDriveDest);
            again.minimumDistanceToTarget = 10.0;
            again.maxSpeed = 40.0;
            again.minSpeed = 10.0;
            again.clearTrafficOnPath = true;
            again.driveDownTheRoadIndefinitely = false;
            again.needDriver = true;
            let againEvt: ref<AICommandEvent> = new AICommandEvent();
            againEvt.command = again;
            vehicle.QueueEvent(againEvt);
            GRDebugLog(gi, "Prueba conducir: atascado " + IntToString(Cast<Int32>(still)) + " s, se reenvia la orden de conducir (" + IntToString(this.m_devDriveResent) + ")", "Spawner");
        }
        GRDebugLog(gi, "Prueba conducir: faltan " + IntToString(Cast<Int32>(left)) + " m, " + IntToString(Cast<Int32>(moved / 5.0 * 3.6)) + " km/h, a "
            + IntToString(Cast<Int32>(Vector4.Distance2D(pos, player.GetWorldPosition()))) + " m de V" + (still > 0.0 ? ", parado " + IntToString(Cast<Int32>(still)) + " s" : ""), "Spawner");
        // 2026-12-11 (RedFalcon: "and if the spot is further than 30m? if it stops them then, just have them get out and walk
        // also"): stopped 20 s anywhere (short of the lane point, crashed, jammed) -> out and walk home by sidewalk.
        if still >= 20.0 {
            this.DevDriveGetOut(pos, now, "el auto quedo parado 20 s a " + IntToString(Cast<Int32>(left)) + " m del carril destino");
        } else if now - this.m_devDriveStart > 900.0 {
            GRDebugLog(gi, "Prueba conducir: 15 min sin llegar, se termina (faltan " + IntToString(Cast<Int32>(left)) + " m)", "Spawner");
            this.EndEncounter("Prueba conducir: limite");
        }
    }

    // 2026-12-24: see GRCompat.KnowsV (Street Sense). Not in raids: that crew leaves V alone until V joins in.
    private func TickKnowsV(now: Float) {
        if !GRCompat.HasStreetSense() || this.m_raidMode || AbsF(now - this.m_knowsVAt) < 5.0 {
            return;
        }
        this.m_knowsVAt = now;
        for id in this.m_entityIDs {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as ScriptedPuppet;
            if IsDefined(npc) {
                GRCompat.KnowsV(npc, now);
            }
        }
    }

    public func Tick() {
        let gi: GameInstance = this.GetGameInstance();
        this.TickDevWalkHome();
        this.LoadCarLanesStep();
        let twr: ref<GRTWRWatch> = GRTWRWatch.Get(gi);
        if IsDefined(twr) {
            twr.Tick();
        }
        let bounties: ref<GRBounties> = GRBounties.Get(gi);
        if IsDefined(bounties) {
            bounties.Tick();
        }
        this.CheckNeutralized();
        this.CheckTaunts();
        this.TickImmunity();
        this.TickBossBar();
        this.TickCarriedDeaths();
        this.TickTrunkDeletes();
        this.TickLeftovers();
        this.TickCarHit();
        this.TickRaidRetreat();
        this.TickGrudge();
        // 2026-12-01 (user's diagnosis: opening any menu/overlay freezes the game, and if that happens
        // mid-way through creating pose anchors/spawning guards, the resume crashes the script) - skip the
        // workspot pipeline entirely while a menu/overlay is open, rather than issuing a fresh
        // CreateEntity/verify call right as the game is about to freeze or just as it's unfreezing.
        if !GRIsInMenu(gi) {
            this.TickPendingDeletes();
            if ArraySize(this.m_workspotPendingIDs) > 0 {
                this.TickWorkspotPending();
            }
            if ArraySize(this.m_workspotVerifyActorIDs) > 0 {
                this.TickWorkspotVerify();
            }
            if this.m_workspotLoopOn {
                this.TickWorkspotLoop();
                this.TickWorkspotYield();
                this.TickPreviewReach();
            }
        }
        if !this.m_ambushActive {
            return;
        }
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) {
            return;
        }
        let now: Float = this.Now();
        this.TickKnowsV(now);
        if !this.m_strongholdMode {
            this.TickSawV(player);
            this.TickCrewFooting(player);
        }
        if this.m_convoyActive {
            this.TickConvoy(player, now);
            return;
        }
        if this.m_chaseWake {
            this.TickChaseWake(player, now);
        }
        if this.m_vehicleState >= 1 && this.m_vehicleState <= 3 {
            this.TickVehicle(player, now);
            return;
        }
        // 2026-11-24, user's explicit call ("right, just for vehicle ambushes - they are a special case"):
        // a vehicle-chase encounter shouldn't be subject to the generic 20s-calm/180s-timeout rules below
        // at all, even after the dismount/stuck handoff moves it out of TickVehicle()'s own 1-3 range -
        // it should stay open until V either gets away (the same escape-distance check the chase itself
        // uses) or actually finishes the Nemesis, with no arbitrary time limit. Ordinary ambush/raid/
        // skirmish encounters are untouched - this only ever applies to m_vehicleChaseMode.
        // 2026-12-15: one-sided fights against V (ambush, chase on foot, reinforcement, stronghold, bounty hunt): once one
        // of ours is in combat, nearby locals of the gang join it and the local authority's locals join against it
        // (Allies.reds). Raids run their own two-sided version in TickRaid.
        if !this.m_raidMode && this.AnyOwnInCombat() {
            let allies: ref<GRAllies> = GRAllies.Get(gi);
            if IsDefined(allies) {
                allies.PullOnV(this.m_entityIDs, this.m_strongholdMode ? "Bastion" : "Emboscada", this.GetRaidForce());
            }
        }
        if this.m_vehicleChaseMode && this.m_vehicleState == 4 {
            this.TickVehicleChaseAfterDismount(player, now);
            return;
        }
        if !this.m_vehicleChaseMode && this.m_vehicleState == 4 && StrLen(this.m_devDriveGang) == 0 && EntityID.IsDefined(this.m_vehicleID) {
            if this.TickAmbushCarReturn(player, now) {
                return;
            }
        }
        if this.m_strongholdMode {
            this.CheckPlacement(player);
            this.TickGuards(player);
            return;
        }
        if !this.m_stuckChecked && now - this.m_ambushStart > 40.0 {
            this.m_stuckChecked = true;
            if this.IsStuck() {
                this.EndEncounter("Emboscada atascada (nadie se movio ni cayo en 40 s)");
                return;
            }
        }
        if this.m_vehicleDismountFar {
            if this.IsPlayerNearAnyTracked(player, 60.0) {
                this.m_vehicleDismountFar = false;
            } else if now - this.m_vehicleDismountFarSince > 30.0 {
                this.EndEncounter("Emboscada en vehiculo: bajaron lejos de V y nunca se encontraron (30 s)");
                return;
            }
        }
        if this.m_raidMode {
            this.TickRaid(now);
            return;
        }
        // Confirmed in game 2026-11-26: this used to sit after the player.IsInCombat() early return below,
        // which meant a player combat flag stuck true (seen happen with no enemies left at all - see the
        // EndEncounter/DespawnAll player-side MemoryWipeExitCombat fix) made the 180s hard cap unreachable
        // forever, not just the 20s-calm path. The hard cap has to fire unconditionally - that's the whole
        // point of it being a hard cap - so it's checked first now, before anything that could return early.
        // Raised 180s -> 300s, 2026-11-27 (user's call): if V tucks away out of sight, Nemesis/escorts can
        // spend a while genuinely searching before giving up, and 180s was ending the encounter out from
        // under that search too early. Raid's own hard cap (TickRaid, above) is untouched - ambush only.
        // 2026-12-11 (RedFalcon, "at the 5 minute mark it should be instant ending if eyesight is lost"): while V can
        // see a living Nemesis of the ambush the cap waits; the first tick V can't, it ends. Doesn't read the combat flag.
        let seesNemesis: Bool = this.PlayerSeesLivingNemesis(player);
        if now - this.m_ambushStart > 300.0 {
            if !seesNemesis {
                this.StartAmbushGrudge();
                this.EndEncounter("Fin de emboscada (limite de tiempo)");
                return;
            }
            // ("can we make it so that he walks away at that 5m to try to get out of sight" / "keep him going until line
            // of sight is broken"): every 8 s, a fresh 60 m walk away from V (SendAway: neutral to V). V attacking him
            // stops the re-sends (a fight again); the ending still comes the first tick V can't see him. No ProvokeIdle.
            if !player.IsInCombat() && (this.m_ambushWalkAwayAt < this.m_ambushStart || now - this.m_ambushWalkAwayAt >= 8.0) {
                if this.m_ambushWalkAwayAt < this.m_ambushStart {
                    GRDebugLog(this.GetGameInstance(), "Emboscada: limite de tiempo con V mirando a un Nemesis, se aleja hasta perderse de vista", "Spawner");
                    this.StartAmbushGrudge();
                }
                this.m_ambushWalkAwayAt = now;
                this.SendNemesesAway(player);
            }
            return;
        }
        this.ProvokeIdle(player, now);
        if now < this.m_crewLogAt || now - this.m_crewLogAt >= 6.0 {
            this.m_crewLogAt = now;
            this.LogStragglers();
        }
        let lostV: Bool = this.AmbushLostV(player, now);
        if player.IsInCombat() {
            this.m_ambushSawCombat = true;
            this.m_ambushCalmSince = 0.0;
            if lostV {
                this.QueueHideSurvivors();
                this.StartAmbushGrudge();
                this.EndEncounter("Fin de emboscada (60 s sin que nadie vea a V)");
            }
            return;
        }
        // 2026-12-11 (RedFalcon, "add 60m"): Arkady Bogdanov #416 was called off while still walking toward V (V had
        // only fought his escort). A living Nemesis who hasn't seen V yet and is within 60 m is still coming: the calm
        // clock waits for him. The 300 s hard cap above still ends it if V stays hidden.
        // 2026-12-29 (RedFalcon: "i should be able to watch them while i hide, its only them not seeing me"): V seeing a
        // Nemesis no longer holds the clock, one of them seeing V does.
        if now - this.m_lostVSeenAt < 1.0 || this.UnawareNemesisNear(player, 60.0) {
            this.m_ambushCalmSince = 0.0;
            return;
        }
        if this.m_ambushCalmSince == 0.0 {
            this.m_ambushCalmSince = now;
        }

        let calm: Float = now - this.m_ambushCalmSince;
        // 2026-12-01 (RedFalcon): 20 -> 30 s "so if wanted the player can try one last stealth kill"; survivors get the
        // stronghold "chased you off" ending.
        if this.m_ambushSawCombat && calm > GRSpawner.HideSeconds() {
            this.QueueHideSurvivors();
            this.StartAmbushGrudge();
            this.EndEncounter("Fin de emboscada (V se escondio)");
        }
    }

    // 2026-12-01: when V hides out of an ambush/chase, every living Nemesis in it (plus any badly hurt survivor already
    // being tracked) gets the stronghold "chased you off" treatment (GRDetection.QueueChasedOff), then the rest become
    // leftovers as before. Call right before EndEncounter.
    private func QueueHideSurvivors() {
        let det: ref<GRDetection> = GRDetection.Get(this.GetGameInstance());
        if !IsDefined(det) {
            return;
        }
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
            if this.m_nemesisIDs[i] > 0 && this.NemesisSawV(this.m_entityIDs[i]) {
                // 2026-12-07 (RedFalcon): a Nemesis that never saw V gets "called off" from EndEncounter instead.
                // Unloaded (V drove off; Omar #406, Lorna #444) used to get no ending at all.
                if IsDefined(npc) {
                    det.QueueChasedOff(npc);
                } else {
                    let lastPos: Vector4 = i < ArraySize(this.m_spawnPositions) ? this.m_spawnPositions[i] : GetPlayer(this.GetGameInstance()).GetWorldPosition();
                    det.QueueChasedOffUnloaded(this.m_entityIDs[i], this.m_nemesisIDs[i], lastPos);
                }
            }
            i += 1;
        }
        // Hurt (escape health %) or fled crew held back at combat end.
        det.ReleaseDeferred(true, false);
    }

    private func ProvokeIdle(player: ref<PlayerPuppet>, now: Float) {
        if this.m_raidMode {
            return;
        }
        if this.m_provokeAmbush != this.m_ambushStart {
            this.m_provokeAmbush = this.m_ambushStart;
            this.m_provokeCount = 0;
            this.m_provokeAt = now;
        }
        // 2026-12-01 (RedFalcon: "we shouldnt be retriggering that if possible, it makes it very hard to stealth
        // escape"): provoking only gets an idle ambush going - once there has been combat, never again.
        if this.m_ambushSawCombat || this.m_provokeCount >= 6 || now - this.m_provokeAt < 3.0 {
            return;
        }
        this.m_provokeAt = now;
        let provoked: Int32 = 0;
        let det: ref<GRDetection> = GRDetection.Get(this.GetGameInstance());
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && !NPCPuppet.IsInCombat(npc)
                && !(IsDefined(det) && det.IsRunningAway(this.m_entityIDs[i]))
                && Vector4.Distance(npc.GetWorldPosition(), player.GetWorldPosition()) < 60.0
                && IsDefined(npc.GetAttitudeAgent()) && IsDefined(player.GetAttitudeAgent()) {
                npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                TargetTrackingExtension.InjectThreat(npc, player);
                StimBroadcasterComponent.SendStimDirectly(player, gamedataStimType.CombatHit, npc);
                provoked += 1;
            }
            i += 1;
        }
        if provoked > 0 {
            this.m_provokeCount += 1;
            GRLog("Emboscada: " + IntToString(provoked) + " NPC fuera de combate, provocados de nuevo (" + IntToString(this.m_provokeCount) + "/6)");
        }
    }

    public func SetBossBar(bar: ref<BossHealthBarGameController>) {
        this.m_bossBar = bar;
    }

    private func TickBossBar() {
        if IsDefined(this.m_bossBar) {
            this.m_bossBar.GRCleanupBossBar(GetPlayer(this.GetGameInstance()));
        }
    }

    private func IsStuck() -> Bool {
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
            if IsDefined(npc) {
                if GRDetection.IsNeutralized(npc) || Vector4.Distance(npc.GetWorldPosition(), this.m_spawnPositions[i]) > 3.0 {
                    return false;
                }
            }
            i += 1;
        }
        return true;
    }

    private func IsPlayerNearAnyTracked(player: ref<PlayerPuppet>, range: Float) -> Bool {
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
            if IsDefined(npc) && Vector4.Distance(npc.GetWorldPosition(), player.GetWorldPosition()) < range {
                return true;
            }
            i += 1;
        }
        return false;
    }

    public func DespawnAll() {
        let des: ref<DynamicEntitySystem> = GameInstance.GetDynamicEntitySystem();
        for id in this.m_leftIDs {
            des.DeleteEntity(id);
        }
        ArrayClear(this.m_leftIDs);
        ArrayClear(this.m_leftNemesis);
        ArrayClear(this.m_leftSince);
        ArrayClear(this.m_leftSent);
        ArrayClear(this.m_leftUnseen);
        ArrayClear(this.m_leftNames);
        ArrayClear(this.m_leftChaser);
        ArrayClear(this.m_leftChaseOver);
        ArrayClear(this.m_leftCarried);
        ArrayClear(this.m_deadNameIDs);
        ArrayClear(this.m_deadNameValues);
        des.DeleteTagged(n"GangRetaliation");
        ArrayClear(this.m_pendingDelete);
        ArrayClear(this.m_crewFootIDs);
        ArrayClear(this.m_crewFootWatch);
        this.ResetEncounter();
    }

    // 2026-12-29 (RedFalcon: "i would think if they showed up in a car theyd leave in one"): the living crew of a car ambush or
    // chase boards its own car again and drives home, through the raid retreat code (side 3). Whoever is running away,
    // called off or over 60 m from the car leaves on foot as before.
    private func BoardAmbushCar(reason: String) {
        let gi: GameInstance = this.GetGameInstance();
        let car: ref<VehicleObject> = GameInstance.FindEntityByID(gi, this.m_vehicleID) as VehicleObject;
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        let det: ref<GRDetection> = GRDetection.Get(gi);
        if !this.m_raidMode && !this.m_strongholdMode && EntityID.IsDefined(this.m_vehicleID) {
            this.m_carCrewIDs = this.m_entityIDs;
            let l: Int32 = ArraySize(this.m_leaveIDs) - 1;
            while l >= 0 {
                if this.m_leaveSide[l] == 3 {
                    ArrayErase(this.m_leaveIDs, l);
                    ArrayErase(this.m_leaveSide, l);
                }
                l -= 1;
            }
        }
        if this.m_raidMode || this.m_strongholdMode || !IsDefined(car) || !IsDefined(player) || !IsDefined(det) || car.IsDestroyed()
            || this.VInCrewCar() || StrBeginsWith(reason, "Prueba") {
            return;
        }
        // Only one ambush car at a time; a raid's own cars and people stay listed.
        let h: Int32 = ArraySize(this.m_heldCars) - 1;
        while h >= 0 {
            if this.m_heldCarSide[h] == 3 {
                ArrayErase(this.m_heldCars, h);
                ArrayErase(this.m_heldCarSide, h);
                ArrayErase(this.m_heldCarRecord, h);
            }
            h -= 1;
        }
        let n: Int32 = ArraySize(this.m_heldNPCs) - 1;
        while n >= 0 {
            if this.m_heldNPCSide[n] == 3 {
                ArrayErase(this.m_heldNPCs, n);
                ArrayErase(this.m_heldNPCSide, n);
            }
            n -= 1;
        }
        ArrayPush(this.m_heldCars, this.m_vehicleID);
        ArrayPush(this.m_heldCarSide, 3);
        ArrayPush(this.m_heldCarRecord, this.m_vehicleRecordName);
        let boarding: Int32 = 0;
        let living: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let id: EntityID = this.m_entityIDs[i];
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, id) as ScriptedPuppet;
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) {
                living += 1;
                if !this.WasCalledOff(id) && !VehicleComponent.IsMountedToVehicle(gi, npc) && (!det.IsRunningAway(id) || det.MayBoard(id)) {
                    this.m_ambushCarGang = GRDetection.GetGang(npc);
                    ArrayPush(this.m_heldNPCs, id);
                    ArrayPush(this.m_heldNPCSide, 3);
                    if this.BoardOwnCar(npc) {
                        boarding += 1;
                    }
                }
            }
            i += 1;
        }
        if living > 0 {
            GRDebugLog(gi, "Emboscada: " + IntToString(boarding) + " de " + IntToString(living) + " vuelven a su auto para irse", "Spawner");
        }
    }

    // 2026-12-29 (RedFalcon: "he also walked away when they should be running" / "the others run when they cant find a car"):
    // crew that came by car and can't leave in it runs off, like raid survivors.
    public func RunsOffOnFoot(id: EntityID) -> Bool {
        return ArrayContains(this.m_carCrewIDs, id);
    }

    // Sends a leaving ambush crew member back to the crew's car. False = no free seat within 60 m, he walks.
    public func BoardOwnCar(npc: ref<ScriptedPuppet>) -> Bool {
        let id: EntityID = npc.GetEntityID();
        let k: Int32 = 0;
        let mine: Bool = false;
        while k < ArraySize(this.m_heldNPCs) {
            if this.m_heldNPCs[k] == id && this.m_heldNPCSide[k] == 3 {
                mine = true;
            }
            k += 1;
        }
        if !mine || this.GrudgeBoard(npc, 3) < 0 {
            return false;
        }
        let left: Int32 = this.LeftoverIndex(id);
        if left >= 0 {
            this.m_leftSent[left] = true;
        }
        let det: ref<GRDetection> = GRDetection.Get(this.GetGameInstance());
        if IsDefined(det) && det.IsRunningAway(id) {
            det.NoteBoarding(id);
        } else {
            this.LeaveAttitude(npc, GetPlayer(this.GetGameInstance()));
        }
        return true;
    }

    // On his way to a retreat car that is still waiting for its crew.
    public func IsBoarding(id: EntityID) -> Bool {
        let r: Int32 = 0;
        while r < ArraySize(this.m_retreatRiders) {
            if this.m_retreatRiders[r] == id {
                let k: Int32 = this.m_retreatRiderCar[r];
                // The first 3 s after setting off too: a driver who dropped out goes back in (TickRaidRetreat).
                return k >= 0 && k < ArraySize(this.m_retreatState) && (this.m_retreatState[k] == 0
                    || (this.m_retreatState[k] == 1 && this.Now() - this.m_retreatSince[k] < 3.0));
            }
            r += 1;
        }
        return false;
    }

    public func StopBoarding(npc: ref<ScriptedPuppet>) {
        this.DropRider(npc.GetEntityID());
        if ArrayContains(this.m_runCarIDs, npc.GetEntityID()) {
            ArrayRemove(this.m_runCarIDs, npc.GetEntityID());
            npc.GetAIControllerComponent().CancelOrInterruptCommand(n"AIMoveToCommand", true, false);
        }
        npc.GetAIControllerComponent().CancelOrInterruptCommand(n"AIMountCommand", true, false);
    }

    private func EndEncounter(reason: String) {
        this.CheckNeutralized();
        if !this.m_strongholdMode && !this.m_raidMode {
            this.QueueCalledOff(reason);
        }
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            // 2026-12-11 (RedFalcon, "when the call off happens make sure they despawn right away"): Arkady Bogdanov
            // #416 got "called off" (V hid) while still walking toward V, and V knocked him out 15 s later. A
            // called-off Nemesis is deleted on the spot instead of lingering as a leftover - unless V can see him
            // ("i cant see them"): then he stays a leftover and TickLeftovers deletes him the moment V looks away.
            let calledOffNpc: ref<GameObject> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as GameObject;
            let calledOffPlayer: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
            if this.m_nemesisIDs[i] > 0 && this.WasCalledOff(this.m_entityIDs[i])
                && !(IsDefined(calledOffNpc) && IsDefined(calledOffPlayer)
                    && Vector4.Distance(calledOffNpc.GetWorldPosition(), calledOffPlayer.GetWorldPosition()) <= 60.0
                    && this.PlayerSeesPos(calledOffPlayer, calledOffNpc.GetWorldPosition())) {
                // ("beyond the 60m instant despawn is fine"): seen or not, past 60 m he goes at once.
                GRDebugLog(this.GetGameInstance(), "Cancelada: Nemesis #" + IntToString(this.m_nemesisIDs[i]) + " se despawnea al instante", "Spawner");
                this.Vanish(this.m_entityIDs[i]);
            } else {
                this.AddLeftover(this.m_entityIDs[i], this.m_nemesisIDs[i], this.m_speakers[i]);
            }
            i += 1;
        }
        if EntityID.IsDefined(this.m_vehicleID) {
            this.AddLeftover(this.m_vehicleID, 0, "");
        }
        this.BoardAmbushCar(reason);
        this.ConvoyLeaveCars();
        GRLog(reason + ": " + IntToString(ArraySize(this.m_leftIDs)) + " se borran cuando V no los vea");
        this.ResetEncounter();
    }

    public func AddLeftover(id: EntityID, nemesisId: Int32, name: String) {
        if !EntityID.IsDefined(id) || this.LeftoverIndex(id) >= 0 {
            return;
        }
        ArrayPush(this.m_leftIDs, id);
        ArrayPush(this.m_leftNemesis, nemesisId);
        ArrayPush(this.m_leftSince, this.Now());
        ArrayPush(this.m_leftSent, false);
        ArrayPush(this.m_leftUnseen, 0.0);
        ArrayPush(this.m_leftNames, name);
        ArrayPush(this.m_leftChaser, false);
        ArrayPush(this.m_leftChaseOver, false);
        ArrayPush(this.m_leftCarried, false);
    }

    public func IsChaser(id: EntityID) -> Bool {
        let left: Int32 = this.LeftoverIndex(id);
        return left >= 0 && left < ArraySize(this.m_leftChaser) && this.m_leftChaser[left];
    }

    // True while this NPC is still fighting V, judged from the GAME's own state: in combat OR hostile toward V.
    // (2026-12-01: was "in combat AND hostile" plus our own holdingNeutral flag at the reset - a guard our calm-down
    // had set Neutral on paper while native combat AI kept fighting V was wrongly removed instead of kept chasing.)
    // 2026-12-12: who gets the (audible) MemoryWipeExitCombat on removal: alive, not downed, actually in combat.
    private func NeedsCombatWipe(npc: ref<ScriptedPuppet>) -> Bool {
        let puppet: ref<NPCPuppet> = npc as NPCPuppet;
        return IsDefined(puppet) && !GRDetection.IsNeutralized(puppet) && NPCPuppet.IsInCombat(puppet);
    }

    private func IsFightingPlayer(npc: ref<NPCPuppet>, player: ref<PlayerPuppet>) -> Bool {
        if !IsDefined(npc) || !IsDefined(player) || GRDetection.IsNeutralized(npc) {
            return false;
        }
        return NPCPuppet.IsInCombat(npc) || Equals(GameObject.GetAttitudeBetween(npc, player), EAIAttitude.AIA_Hostile);
    }

    // 2026-12-01 (RedFalcon: "shrink the reset to 100m" / "not reset stronghold members still in combat but not
    // tie them to the stronghold anymore"). Ends the stronghold encounter and frees
    // the encounter slot (so ambushes etc. can happen again), but every guard still fighting V stays in the world as
    // a "chaser" leftover under native combat AI - kills still tracked (TickLeftovers -> MarkDead). The promotion check
    // runs just before this (GRStronghold.Tick). Everyone else (calm guards, corpses) is deleted like DespawnAll did.
    // Returns the number of chasers.
    // RedFalcon, same day: "Any hostile enemy within that 50m radius of the stronghold should despawn. We only want
    // closer enemies to keep chasing" - a guard still fighting but within 50 m of the site's center is removed like
    // everyone else (no promotion either: it was still fighting); only fighters already out past 50 m, i.e. actually
    // chasing V, are kept.
    // Set by GRStronghold only around the promotion pass that runs right before ReleaseStronghold, so Detection can
    // tell which guards are about to become chasers (and skip them) - never true at any other time.
    private let m_releaseCenter: Vector4;
    private let m_releasing: Bool;

    public func BeginRelease(center: Vector4) {
        this.m_releaseCenter = center;
        this.m_releasing = true;
    }

    public func EndRelease() {
        this.m_releasing = false;
    }

    // Same rule ReleaseStronghold uses to pick chasers: a stronghold guard still fighting V, more than 50 m from the center.
    public func WillBecomeChaser(id: EntityID) -> Bool {
        if !this.m_releasing || this.IndexOf(id) < 0 {
            return false;
        }
        let gi: GameInstance = this.GetGameInstance();
        let npc: ref<NPCPuppet> = GameInstance.FindEntityByID(gi, id) as NPCPuppet;
        return IsDefined(npc) && Vector4.Distance2D(npc.GetWorldPosition(), this.m_releaseCenter) > 50.0
            && this.IsFightingPlayer(npc, GetPlayer(gi));
    }

    public func ReleaseStronghold(center: Vector4) -> Int32 {
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        let chasers: Int32 = 0;
        let stoppedPoses: Int32 = this.StopAllPoses();
        let deferred: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let id: EntityID = this.m_entityIDs[i];
            let npc: ref<NPCPuppet> = GameInstance.FindEntityByID(gi, id) as NPCPuppet;
            let outside: Bool = IsDefined(npc) && Vector4.Distance2D(npc.GetWorldPosition(), center) > 50.0;
            if outside && this.IsFightingPlayer(npc, player) {
                this.AddLeftover(id, this.m_nemesisIDs[i], this.m_speakers[i]);
                let left: Int32 = this.LeftoverIndex(id);
                if left >= 0 {
                    this.m_leftChaser[left] = true;
                    this.m_leftSent[left] = true;
                }
                chasers += 1;
                GRLog("Guarida: " + this.GuardLabel(i, npc) + " sigue peleando con V: queda suelto como perseguidor");
            } else {
                // Wipe combat first so a removed fighter doesn't leave V's own combat flag stuck (see ResetEncounter).
                // 2026-12-12: in combat only (hostile-but-unaware guards were wiped too, each with the zap sound).
                if IsDefined(npc) && this.NeedsCombatWipe(npc) {
                    StatusEffectHelper.ApplyStatusEffect(npc, t"BaseStatusEffect.MemoryWipeExitCombat");
                }
                // Step 2 happens 1 s later (TickPendingDeletes), never in the same tick the poses are stopped.
                ArrayPush(this.m_pendingDelete, id);
                deferred += 1;
            }
            i += 1;
        }
        this.m_pendingDeleteAt = this.Now() + 1.0;
        this.ResetEncounter();
        GRLog("Guarida: retirada en dos pasos - " + IntToString(stoppedPoses) + " poses detenidas y anclas borradas ahora, "
            + IntToString(deferred) + " guardias se borran en 1 s, " + IntToString(chasers) + " perseguidores");
        return chasers;
    }

    private func TickPendingDeletes() {
        if ArraySize(this.m_pendingDelete) == 0 || this.Now() < this.m_pendingDeleteAt {
            return;
        }
        let des: ref<DynamicEntitySystem> = GameInstance.GetDynamicEntitySystem();
        for id in this.m_pendingDelete {
            des.DeleteEntity(id);
        }
        GRLog("Guarida: " + IntToString(ArraySize(this.m_pendingDelete)) + " guardias retirados (paso 2)");
        ArrayClear(this.m_pendingDelete);
    }

    // 2026-12-05 (RedFalcon): deletes a stronghold guard the game never placed (GRStronghold.CheckGroundless), so
    // its post can be filled again. Forgets it first, so the Deleted event and the crew-loss count ignore it.
    public func RemoveUnplaced(id: EntityID) -> Bool {
        let index: Int32 = this.IndexOf(id);
        if index < 0 {
            return false;
        }
        this.RemoveMappin(index);
        if this.m_nemesisIDs[index] > 0 {
            GRNotifyBossBar(GetPlayer(this.GetGameInstance()), null, true);
        }
        ArrayErase(this.m_entityIDs, index);
        ArrayErase(this.m_spawnPositions, index);
        ArrayErase(this.m_nemesisIDs, index);
        ArrayErase(this.m_lines, index);
        ArrayErase(this.m_speakers, index);
        ArrayErase(this.m_mappins, index);
        ArrayErase(this.m_hasMappin, index);
        ArrayErase(this.m_sides, index);
        let c: Int32 = 0;
        while c < ArraySize(this.m_crewIDs) {
            if this.m_crewIDs[c] == id {
                ArrayErase(this.m_crewIDs, c);
                ArrayErase(this.m_crewTags, c);
            } else {
                c += 1;
            }
        }
        GameInstance.GetDynamicEntitySystem().DeleteEntity(id);
        return true;
    }

    public func Vanish(id: EntityID) {
        this.HideMarkers(id);
        GameInstance.GetDynamicEntitySystem().DeleteEntity(id);
        // 2026-11-29 (user: "everyone is dead in this stronghold but still no stronghold has fallen
        // message") - root cause traced via gamelog: two Nemeses at that site didn't die, they fled and
        // got here (the own-spawn flee-completion path in Detection.reds, "distance > 50m"/"unseen 3s+
        // distance > 25m") - this just deletes the world entity, it never touched m_confirmedDead, so their
        // stale m_entityIDs/m_wasNemesis slot stuck around forever: AllNemesesNeutralized() found the
        // entity undefined (just deleted) and not confirmed dead, and returned false permanently - nothing
        // ever revisits that slot again once vanished. A Nemesis who got away is no longer defending this
        // site, so for every "is the fight over" check (CountStanding/AllNemesesNeutralized), a deliberate
        // vanish needs to count the same way an actual kill does.
        if !ArrayContains(this.m_confirmedDead, id) {
            ArrayPush(this.m_confirmedDead, id);
        }
    }

    public func HideMarkers(id: EntityID) {
        let isNemesis: Bool = false;
        let index: Int32 = this.IndexOf(id);
        if index >= 0 {
            this.RemoveMappin(index);
            isNemesis = this.m_nemesisIDs[index] > 0;
        } else {
            let left: Int32 = this.LeftoverIndex(id);
            isNemesis = left >= 0 && this.m_leftNemesis[left] > 0;
        }
        if isNemesis {
            GRNotifyBossBar(GetPlayer(this.GetGameInstance()), null, true);
        }
    }

    public func IsLeftover(id: EntityID) -> Bool {
        return this.LeftoverIndex(id) >= 0;
    }

    // 2026-12-29 (RedFalcon: "a shootout happened while the VDB ambush had just stopped noticing me. that overlap can be a
    // problem"): why a random event has to wait ("" = go). A street shootout is on, or living crew of the last event are
    // still within 100 m; at most 2 min after it ended, so one stuck straggler can't hold everything up. Read by
    // init.lua for random events only: dev buttons and strongholds don't wait.
    public func GetEventHold() -> String {
        let gi: GameInstance = this.GetGameInstance();
        let war: ref<GRWar> = GRWar.Get(gi);
        if IsDefined(war) && war.IsActive() {
            return "skirmish active";
        }
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        if !IsDefined(player) {
            return "";
        }
        let now: Float = this.Now();
        let i: Int32 = 0;
        while i < ArraySize(this.m_leftIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_leftIDs[i]) as ScriptedPuppet;
            if IsDefined(npc) && now - this.m_leftSince[i] < 120.0 && !GRDetection.IsNeutralized(npc)
                && Vector4.Distance(npc.GetWorldPosition(), player.GetWorldPosition()) <= 100.0 {
                return "last crew still leaving";
            }
            i += 1;
        }
        return "";
    }

    // V hit this leaving crew member in the last 10 s.
    public func HitByVLately(id: EntityID) -> Bool {
        let i: Int32 = 0;
        while i < ArraySize(this.m_leftHitIDs) {
            if this.m_leftHitIDs[i] == id {
                return this.Now() - this.m_leftHitAt[i] <= 10.0;
            }
            i += 1;
        }
        return false;
    }

    private func NoteLeftoverHit(id: EntityID) {
        if this.LeftoverIndex(id) < 0 {
            return;
        }
        let i: Int32 = 0;
        while i < ArraySize(this.m_leftHitIDs) {
            if this.m_leftHitIDs[i] == id {
                this.m_leftHitAt[i] = this.Now();
                return;
            }
            i += 1;
        }
        ArrayPush(this.m_leftHitIDs, id);
        ArrayPush(this.m_leftHitAt, this.Now());
    }

    private func LeftoverIndex(id: EntityID) -> Int32 {
        let i: Int32 = 0;
        while i < ArraySize(this.m_leftIDs) {
            if this.m_leftIDs[i] == id {
                return i;
            }
            i += 1;
        }
        return -1;
    }

    private func RemoveLeftover(i: Int32) {
        if this.m_leftNemesis[i] > 0 {
            this.TakeVTouchAge(this.m_leftNemesis[i]);
        }
        ArrayErase(this.m_leftIDs, i);
        ArrayErase(this.m_leftNemesis, i);
        ArrayErase(this.m_leftSince, i);
        ArrayErase(this.m_leftSent, i);
        ArrayErase(this.m_leftUnseen, i);
        ArrayErase(this.m_leftNames, i);
        ArrayErase(this.m_leftChaser, i);
        ArrayErase(this.m_leftChaseOver, i);
        ArrayErase(this.m_leftCarried, i);
    }

    private func PlayerSeesPos(player: ref<PlayerPuppet>, pos: Vector4) -> Bool {
        let toPos: Vector4 = pos - player.GetWorldPosition();
        toPos.Z = 0.0;
        if Vector4.GetAngleBetween(player.GetWorldForward(), toPos) > 50.0 {
            return false;
        }
        return this.HasLineOfSight(player, pos);
    }

    private func SendAway(npc: ref<ScriptedPuppet>, player: ref<PlayerPuppet>) {
        let puppet: ref<NPCPuppet> = npc as NPCPuppet;
        if !IsDefined(puppet) {
            return;
        }
        let det: ref<GRDetection> = GRDetection.Get(this.GetGameInstance());
        let id: EntityID = npc.GetEntityID();
        if this.RunsOffOnFoot(id) && IsDefined(det) && !this.WasCalledOff(id) && !det.IsRunningAway(id)
            && !VehicleComponent.IsMountedToVehicle(this.GetGameInstance(), npc) {
            // The single order below ended after 150 m at most, and with V following he stood there for good (ambush #691).
            if ArrayContains(this.m_grudgeIDs, id) {
                this.RunHome(npc, -1);
                return;
            }
            // Not hostile to V: the same calm run home as raid survivors V left alone.
            this.LeaveAttitude(npc, player);
            if !ArrayContains(this.m_leaveIDs, id) {
                ArrayPush(this.m_leaveIDs, id);
                ArrayPush(this.m_leaveSide, 3);
            }
            this.RetreatCalm(npc);
            det.StartCalmRetreat(npc, Vector4.EmptyVector(), "retirada");
            GRDebugLog(this.GetGameInstance(), "Emboscada: sin auto, se va corriendo a pie: " + EntityID.ToDebugString(id), "Spawner");
            return;
        }
        this.LeaveAttitude(npc, player);
        // 2026-12-11 (RedFalcon: "pick a spot far away the opposite direction if they have to pass me"): 150 m, was 60 m.
        GRMoveTo(puppet, GRAwayFrom(npc, player, 150.0), moveMovementType.Walk, 2.0);
    }

    private func TickLeftovers() {
        if ArraySize(this.m_leftIDs) == 0 {
            ArrayClear(this.m_leftHitIDs);
            ArrayClear(this.m_leftHitAt);
            return;
        }
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        if !IsDefined(player) {
            return;
        }
        let det: ref<GRDetection> = GRDetection.Get(gi);
        let ridden: wref<GameObject> = GetMountedVehicle(player);
        let now: Float = this.Now();
        let i: Int32 = ArraySize(this.m_leftIDs) - 1;
        while i >= 0 {
            let id: EntityID = this.m_leftIDs[i];
            let entity: ref<GameObject> = GameInstance.FindEntityByID(gi, id) as GameObject;
            let age: Float = now - this.m_leftSince[i];
            let remove: Bool = !IsDefined(entity);
            if IsDefined(entity) {
                let distance: Float = Vector4.Distance(entity.GetWorldPosition(), player.GetWorldPosition());
                let seen: Bool = this.PlayerSeesPos(player, entity.GetWorldPosition()) || this.IsBodySeen(player, entity.GetWorldPosition());
                // 2026-12-11 (RedFalcon): a body V is carrying is never removed (it counts as seen, so the unseen
                // clock restarts when V puts it down). A carried body is mounted to V (vanilla carriedObject.swift);
                // a body in a car trunk is mounted to the car instead, and is still removed as before.
                let carried: Bool = this.IsCarriedByPlayer(id, player);
                if NotEquals(carried, this.m_leftCarried[i]) {
                    this.m_leftCarried[i] = carried;
                    GRLog("Sobrante: " + EntityID.ToDebugString(id) + (this.m_leftNemesis[i] > 0 ? " (Nemesis #" + IntToString(this.m_leftNemesis[i]) + ")" : "")
                        + (carried ? " lo carga V: no se borra mientras lo lleve" : " V lo suelta"));
                    // 2026-12-24 (RedFalcon: the body vanished during the load-into-trunk animation): the age kept running
                    // while V carried it, and vanilla takes the body off V about 2 s before the trunk closes, so a long
                    // carry got it deleted before OnBodyTrunked could record it. The clocks restart on release.
                    if !carried {
                        this.m_leftSince[i] = now;
                        this.m_leftUnseen[i] = 0.0;
                        age = 0.0;
                    }
                }
                let npc: ref<ScriptedPuppet> = entity as ScriptedPuppet;
                if carried {
                    seen = true;
                } else if !seen && IsDefined(npc) && GRDetection.IsNeutralized(npc) {
                    // 2026-12-24: a body's position is at ground level, where a kerb can block the sight line.
                    seen = this.PlayerSeesPos(player, entity.GetWorldPosition() + new Vector4(0.0, 0.0, 0.6, 0.0));
                }
                if seen {
                    this.m_leftUnseen[i] = 0.0;
                } else {
                    this.m_leftUnseen[i] += 1.0;
                }
                if IsDefined(npc) {
                    if GRDetection.IsNeutralized(npc) {
                        if this.m_leftNemesis[i] > 0 {
                            this.MarkDead(id);
                        }
                        let settings: ref<GRSettings> = GRSettings.Get(gi);
                        let corpseSeconds: Float = Cast<Float>(IsDefined(settings) ? settings.corpseRemovalSeconds : 30);
                        remove = !seen && (distance > 20.0 || age > corpseSeconds || this.m_leftUnseen[i] >= 15.0);
                    } else if IsDefined(npc as NPCPuppet) && NPCPuppet.IsInCombat(npc as NPCPuppet) {
                        // 2026-12-01: any leftover actively fighting V (a released stronghold chaser, or a
                        // sent-away leftover V attacked again) is left to native combat and never deleted
                        // mid-fight. Safety net only: gone if unseen and the fight has dragged on past 5 min.
                        remove = !seen && distance > 30.0 && age > 300.0;
                    } else {
                        if this.m_leftChaser[i] && !this.m_leftChaseOver[i] {
                            // The chase is over (native combat lost V or gave up): from here on it's an ordinary
                            // leftover - walks off and is cleaned up when unseen. Clocks restart now.
                            this.m_leftChaseOver[i] = true;
                            this.m_leftSent[i] = false;
                            this.m_leftSince[i] = now;
                            age = 0.0;
                            GRLog("Guarida: perseguidor " + EntityID.ToDebugString(id) + " deja de pelear con V, vuelve a ser un sobrante normal");
                        }
                        if !this.m_leftSent[i] && !(IsDefined(det) && det.IsRunningAway(id)) {
                            this.m_leftSent[i] = true;
                            this.SendAway(npc, player);
                        }
                        // 2026-12-29: was gone the moment our line to him broke past 30 m, and past 80 m in plain view.
                        remove = (!seen && age >= GRSpawner.GraceSeconds() && this.m_leftUnseen[i] >= this.UnseenNeed(player, entity.GetWorldPosition()) && (distance > 30.0 || age > 120.0))
                            || distance > 200.0 || (!seen && age > 300.0);
                        // 2026-12-24 (RedFalcon, see GRDetection.UpdateReengaged): sent off neutral but hostile again and
                        // watching V = he turned on V, so he isn't deleted before the fight starts.
                        if remove && age <= 300.0 && this.m_leftSent[i] && GRDetection.IsAwareOfPlayer(npc, player)
                            && Equals(GameObject.GetAttitudeBetween(npc, player), EAIAttitude.AIA_Hostile) {
                            remove = false;
                        }
                        // 2026-12-11: a called-off Nemesis V could still see at the call-off goes the moment V looks away.
                        if !remove && (!seen || distance > 60.0) && this.m_leftNemesis[i] > 0 && this.WasCalledOff(id) {
                            remove = true;
                            GRDebugLog(gi, "Cancelada: Nemesis #" + IntToString(this.m_leftNemesis[i]) + " se despawnea (V dejo de verlo)", "Spawner");
                        }
                        // 2026-12-01: a fleeing leftover, or a hurt survivor walking off, is removed by GRDetection
                        // (unseen 5 s past 40 m, or past 200 m); only the 5 min unseen safety net applies here.
                        if IsDefined(det) && det.IsRunningAway(id) {
                            remove = !seen && age > 300.0;
                        }
                    }
                } else {
                    let inside: Bool = IsDefined(ridden) && ridden.GetEntityID() == id;
                    // 2026-12-14 (RedFalcon: "i think the cars are despawning but dont disappear til i look away"): the
                    // sight line went to the car's base at ground level, which small bumps or the car's own body can
                    // block, so a car in plain view could count as unseen. Aim 1.2 m up as well.
                    let carSeen: Bool = seen || this.PlayerSeesPos(player, entity.GetWorldPosition() + new Vector4(0.0, 0.0, 1.2, 0.0));
                    remove = !inside && !carSeen && distance > 30.0;
                }
                // A raid retreat car still boarding or just setting off, and the living crew assigned to it, stay
                // until the car is confirmed driving away or the crew gives up and walks (state 2).
                if remove && this.RetreatHolds(id) {
                    remove = false;
                }
            }
            if remove {
                if this.m_leftNemesis[i] > 0 {
                    let settings: ref<GRSettings> = GRSettings.Get(gi);
                    let limitSeconds: Int32 = IsDefined(settings) ? settings.corpseRemovalSeconds : 30;
                    GRDebugLog(gi, "Sobrante: Nemesis #" + IntToString(this.m_leftNemesis[i]) + " retirado (vivo o muerto) - edad=" + FloatToStringPrec(age, 1)
                        + "s limite=" + IntToString(limitSeconds) + "s sin ver=" + FloatToStringPrec(this.m_leftUnseen[i], 1) + "s", "Spawner");
                    GRNotifyBossBar(player, null, true);
                    this.TakeLastHit(this.m_leftNemesis[i]);
                }
                GameInstance.GetDynamicEntitySystem().DeleteEntity(id);
                this.RemoveLeftover(i);
            }
            i -= 1;
        }
    }

    private func ResetEncounter() {
        this.m_devDriveGang = "";
        this.m_devDriveWalking = false;
        let deferDet: ref<GRDetection> = GRDetection.Get(this.GetGameInstance());
        if IsDefined(deferDet) {
            deferDet.ReleaseDeferred(false, false);
        }
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            this.RemoveMappin(i);
            i += 1;
        }
        let taunts: ref<GRTaunts> = GRTaunts.Get(this.GetGameInstance());
        if IsDefined(taunts) {
            taunts.Reset();
        }
        // Confirmed in game 2026-11-26: the player's own IsInCombat() can stay stuck true after every
        // tracked NPC is dead or vanished, with nothing left to justify it - Vanish()/DeleteEntity() is an
        // abrupt removal, not a clean death or a vanilla flee-out-of-range, so the engine's combat tracking
        // on the player's side may never get the normal "target is gone" signal. V's own IsInCombat() is
        // NPC-driven (true because some NPC still considers V a threat), so the fix has to target the NPCs,
        // not V - confirmed against the actual vanilla usage (player.swift's Optical Camo exit-combat
        // handler applies this same effect to evt.npc, never to the player). An earlier version of this
        // fix applied it to the player instead, which has no vanilla precedent and plausibly caused a
        // separate bug (a freshly spawned Nemesis unable to perceive/track V) - reverted in favor of this.
        // Entities here are still alive at this point for the EndEncounter() path (they become leftovers,
        // not deleted yet); for the DespawnAll() path they're already deleted, so this is a no-op for them.
        i = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
            // 2026-12-01: never wipe a released chaser out of combat - it's meant to keep fighting.
            // 2026-12-12 (RedFalcon: "I've heard it even when the enemies are downed" / "it'll remove a lot of annoying
            // buzz sounds"): the wipe plays its brain-zap sound, and it ran on everyone incl. bodies. Only a living,
            // conscious fighter still in combat can hold V's combat flag, so only those are wiped.
            if IsDefined(npc) && !this.IsChaser(this.m_entityIDs[i]) && this.NeedsCombatWipe(npc) {
                StatusEffectHelper.ApplyStatusEffect(npc, t"BaseStatusEffect.MemoryWipeExitCombat");
            }
            i += 1;
        }
        ArrayClear(this.m_entityIDs);
        ArrayClear(this.m_confirmedDead);
        ArrayClear(this.m_spawnPositions);
        ArrayClear(this.m_nemesisIDs);
        ArrayClear(this.m_wasNemesis);
        ArrayClear(this.m_lines);
        ArrayClear(this.m_speakers);
        ArrayClear(this.m_mappins);
        ArrayClear(this.m_hasMappin);
        ArrayClear(this.m_sides);
        ArrayClear(this.m_watch);
        // Real stronghold guards enrolled in the ambient-pose loop (SpawnAt, see EnrollWorkspotGuard) never
        // got their own anchor/enrollment cleaned up anywhere before 2026-11-27's "loop it into the real
        // stronghold/bounty code" - this is the one choke point both EndEncounter and DespawnAll already
        // run through, so it's the right place to tear down anything still enrolled (anchors + bookkeeping)
        // regardless of which path ended the encounter. Harmless no-op if nothing's enrolled.
        this.DespawnWorkspotTest();
        this.m_ambushActive = false;
        this.m_raidMode = false;
        this.m_strongholdMode = false;
        this.m_vehicleState = 0;
        this.m_vehicleChaseMode = false;
        this.m_vehicleLostSince = 0.0;
        this.m_vehicleStuckSince = 0.0;
        this.m_vehicleDismountFar = false;
        this.m_vehicleDismountFarSince = 0.0;
        this.m_carReturnState = 0;
        this.m_carReturnFar = false;
        this.m_carReturnDrive = false;
        this.m_lastSeenAt = 0.0;
        let none: EntityID;
        this.m_vehicleID = none;
        this.m_crewLastPos = new Vector4(0.0, 0.0, 0.0, 0.0);
        this.ConvoyClear();
    }

    public func GetSpawnedCount() -> Int32 {
        return ArraySize(this.m_entityIDs);
    }

    private func RankOfSpeaker(speaker: String) -> Int32 {
        let loc: ref<LocalizationSystem> = LocalizationSystem.GetInstance(this.GetGameInstance());
        let bossKeys: array<String> = ["GR-RankBoss", "GR-RankBossF"];
        for key in bossKeys {
            let label: String = loc.GetText(key);
            if StrLen(label) > 0 && StrBeginsWith(speaker, label + " ") {
                return 3;
            }
        }
        let lieutenant: String = loc.GetText("GR-RankLieutenant");
        if StrLen(lieutenant) > 0 && StrBeginsWith(speaker, lieutenant + " ") {
            return 2;
        }
        return 1;
    }

    // 2026-12-14 (RedFalcon: "militech still wiped them out" / "i just shot after it was obvious they were outclassed"):
    // 2026-12-14: logged at spawn every NPC read the same (health 460, rarity Invalid), stats weren't set up yet, so
    // it's logged when a convoy crew gets out, and the rarity comes from the record.
    // one line per raid NPC with its real level, rarity, health, armor and accuracy, to compare the two sides.
    private func RecordRarity(npc: ref<ScriptedPuppet>) -> String {
        let record: wref<Character_Record> = TweakDBInterface.GetCharacterRecord(npc.GetRecordID());
        if !IsDefined(record) || !IsDefined(record.Rarity()) {
            return "?";
        }
        return ToString(record.Rarity().Type());
    }

    private func LogRaidStats(index: Int32, npc: ref<ScriptedPuppet>, player: ref<PlayerPuppet>) {
        let stats: ref<StatsSystem> = GameInstance.GetStatsSystem(this.GetGameInstance());
        if !IsDefined(stats) {
            return;
        }
        let id: StatsObjectID = Cast<StatsObjectID>(npc.GetEntityID());
        let side: String = this.m_sides[index] == 0 ? (this.m_nemesisIDs[index] > 0 ? "Nemesis" : "banda") : "fuerza";
        GRDebugLog(this.GetGameInstance(), "Stats redada (" + side + "): " + TDBID.ToStringDEBUG(npc.GetRecordID())
            + " | rareza " + this.RecordRarity(npc)
            + " | nivel " + FloatToStringPrec(stats.GetStatValue(id, gamedataStatType.Level), 0)
            + " poder " + FloatToStringPrec(stats.GetStatValue(id, gamedataStatType.PowerLevel), 1)
            + " (V " + FloatToStringPrec(stats.GetStatValue(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatType.PowerLevel), 1) + ")"
            + " | vida " + FloatToStringPrec(stats.GetStatValue(id, gamedataStatType.Health), 0)
            + " | armadura " + FloatToStringPrec(stats.GetStatValue(id, gamedataStatType.Armor), 0)
            + " | precision " + FloatToStringPrec(stats.GetStatValue(id, gamedataStatType.Accuracy), 2), "Spawner");
    }

    private func ApplyToughness(index: Int32, npc: ref<ScriptedPuppet>) {
        let gi: GameInstance = this.GetGameInstance();
        let settings: ref<GRSettings> = GRSettings.Get(gi);
        let stats: ref<StatsSystem> = GameInstance.GetStatsSystem(gi);
        if !IsDefined(settings) || !IsDefined(stats) {
            return;
        }
        let rank: Int32 = this.RankOfSpeaker(this.m_speakers[index]);
        let id: StatsObjectID = Cast<StatsObjectID>(npc.GetEntityID());
        // Extra over the rank's rarity record (roster step 3): 1 = the record's own health.
        let health: Float = rank == 3 ? settings.rankHealthBoss : (rank == 2 ? settings.rankHealthLieutenant : settings.rankHealthSoldier);
        if AbsF(health - 1.0) > 0.01 {
            stats.AddModifier(id, RPGManager.CreateStatModifier(gamedataStatType.Health, gameStatModifierType.Multiplier, health));
        }
        let level: String = "district";
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        if settings.levelMatchV && IsDefined(player) {
            let playerId: StatsObjectID = Cast<StatsObjectID>(player.GetEntityID());
            let extra: Float = Cast<Float>((rank - 1) * settings.levelPerRank);
            let powerLevel: Float = stats.GetStatValue(playerId, gamedataStatType.PowerLevel) + extra;
            stats.RemoveAllModifiers(id, gamedataStatType.PowerLevel);
            stats.AddModifier(id, RPGManager.CreateStatModifier(gamedataStatType.PowerLevel, gameStatModifierType.Additive, powerLevel));
            stats.RemoveAllModifiers(id, gamedataStatType.Level);
            stats.AddModifier(id, RPGManager.CreateStatModifier(gamedataStatType.Level, gameStatModifierType.Additive, stats.GetStatValue(playerId, gamedataStatType.Level) + extra));
            level = FloatToStringPrec(powerLevel, 0);
        }
        GRLog("Nemesis #" + IntToString(this.m_nemesisIDs[index]) + ": rango " + IntToString(rank) + ", vida x" + FloatToStringPrec(health, 2) + ", nivel " + level);
    }

    private func StripGodMode(index: Int32, npc: ref<ScriptedPuppet>, withStat: Bool) {
        let gi: GameInstance = this.GetGameInstance();
        let god: ref<GodModeSystem> = GameInstance.GetGodModeSystem(gi);
        if !IsDefined(god) {
            return;
        }
        let id: EntityID = npc.GetEntityID();
        let inv: Bool = god.HasGodMode(id, gameGodModeType.Invulnerable);
        let imm: Bool = god.HasGodMode(id, gameGodModeType.Immortal);
        let stats: ref<StatsSystem> = GameInstance.GetStatsSystem(gi);
        let statInv: Float = withStat && IsDefined(stats) ? stats.GetStatValue(Cast<StatsObjectID>(id), gamedataStatType.IsInvulnerable) : 0.0;
        if !inv && !imm && statInv <= 0.0 {
            return;
        }
        let sources: array<CName> = god.GetGodModeSources(id, gameGodModeType.Invulnerable);
        let immSources: array<CName> = god.GetGodModeSources(id, gameGodModeType.Immortal);
        for source in immSources {
            ArrayPush(sources, source);
        }
        let names: String = "";
        for source in sources {
            names += " " + NameToString(source);
            god.ClearGodMode(id, source);
        }
        if statInv > 0.0 {
            stats.RemoveAllModifiers(Cast<StatsObjectID>(id), gamedataStatType.IsInvulnerable);
        }
        if this.m_godModeLogs < 30 {
            this.m_godModeLogs += 1;
            let after: String = "inv=" + ToString(god.HasGodMode(id, gameGodModeType.Invulnerable))
                + " imm=" + ToString(god.HasGodMode(id, gameGodModeType.Immortal));
            if withStat && IsDefined(stats) {
                after += " stat=" + FloatToStringPrec(stats.GetStatValue(Cast<StatsObjectID>(id), gamedataStatType.IsInvulnerable), 1);
            }
            GRLog("Modo dios quitado: Nemesis #" + IntToString(this.m_nemesisIDs[index]) + " " + TDBID.ToStringDEBUG(npc.GetRecordID())
                + (withStat ? " (al aparecer)" : " (tick)") + " | antes inv=" + ToString(inv) + " imm=" + ToString(imm)
                + " stat=" + FloatToStringPrec(statInv, 1) + " fuentes=[" + names + " ] | despues " + after);
        }
    }

    private cb func OnEntityEvent(event: ref<DynamicEntityEvent>) {
        let index: Int32 = this.IndexOf(event.GetEntityID());
        if index < 0 {
            let left: Int32 = this.LeftoverIndex(event.GetEntityID());
            if left >= 0 && Equals(event.GetEventType(), DynamicEntityEventType.Dead) {
                this.MarkDead(event.GetEntityID());
            }
            return;
        }
        let eventType: DynamicEntityEventType = event.GetEventType();

        if Equals(eventType, DynamicEntityEventType.Spawned) {
            let npc: ref<ScriptedPuppet> = GameInstance.GetDynamicEntitySystem().GetEntity(event.GetEntityID()) as ScriptedPuppet;
            let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
            if IsDefined(npc) && this.m_nemesisIDs[index] > 0 {
                this.ApplyToughness(index, npc);
            }
            if IsDefined(npc) {
                this.StripGodMode(index, npc, true);
            }
            if IsDefined(npc) && IsDefined(player) && this.m_raidMode {
                // 2026-12-14: convoy riders turn hostile when they get out (ConvoyUnload), not in the car.
                if !this.ConvoyHoldsHostility(event.GetEntityID()) {
                    this.SetRaidHostility(index, npc);
                }
                if this.m_nemesisIDs[index] > 0 && !this.m_hasMappin[index] {
                    ArrayPush(this.m_appearanceReports, IntToString(this.m_nemesisIDs[index]) + ":" + NameToString(npc.GetCurrentAppearanceName()));
                }
            } else if IsDefined(npc) && IsDefined(player) && this.m_strongholdMode {
                // 2026-11-30 (user: "at this juncture that honestly seems more logical... we've been
                // building everything backwards... working against something that didnt need to be done
                // in the first place") - used to force Hostile immediately here, before the guard ever
                // had a real chance to notice V. That's the actual root cause of Distract Enemies/Bait
                // never doing anything meaningful pre-combat (an NPC already Hostile from birth has
                // nothing left for a "notice something" hack to change), and it's also why this whole
                // session's de-escalation framework (holdingNeutral, squad cascade, ScriptSight
                // re-engagement, 10s look-around, walk-home) only ever had to handle calming an
                // ALREADY-hostile guard back down - never the mirror case of a fresh guard's first real
                // escalation. Removed: the guard now keeps whatever default attitude its archetype
                // naturally has (expected Neutral) until TickGuards' new first-escalation check (see
                // there) sets it Hostile on genuine detection. KeepSensesAwake stays - unrelated to
                // attitude, just forces perception to start ticking immediately.
                this.KeepSensesAwake(npc, player);
                // 2026-12-06 (RedFalcon): combat style by Nemesis rank (see SetRankPreset); other guards keep their record's.
                let styleLog: String = "";
                let guardIndex: Int32 = this.IndexOf(event.GetEntityID());
                let isNemesis: Bool = guardIndex >= 0 && guardIndex < ArraySize(this.m_nemesisIDs) && this.m_nemesisIDs[guardIndex] > 0;
                let step: String = this.SetRankPreset(npc, isNemesis, this.GetNemesisRank(event.GetEntityID()));
                if StrLen(step) > 0 {
                    styleLog = " | combate " + step;
                }
                // 2026-12-05 (RedFalcon): at this moment the game hasn't placed the guard yet - its position reads
                // Z=0, about 2,400 m from V, on every guard. Log only the state now; CheckPlacement logs the
                // distance and height once the position is real.
                let spawnStatus: String = this.GuardStatus(npc, player, false);
                let stateAt: Int32 = StrFindFirst(spawnStatus, " | estado=");
                if stateAt >= 0 {
                    spawnStatus = StrRight(spawnStatus, StrLen(spawnStatus) - stateAt - 3);
                }
                GRLog("Guarida: " + this.GuardLabel(index, npc) + " aparece | " + spawnStatus + styleLog);
                ArrayPush(this.m_placeCheckIDs, event.GetEntityID());
                ArrayPush(this.m_placeCheckAt, this.Now());
                if this.m_nemesisIDs[index] > 0 && !this.m_hasMappin[index] {
                    ArrayPush(this.m_appearanceReports, IntToString(this.m_nemesisIDs[index]) + ":" + NameToString(npc.GetCurrentAppearanceName()));
                }
            } else if IsDefined(npc) && IsDefined(player) {
                if this.m_vehicleState == 0 {
                    // 2026-12-15 (RedFalcon: "once they saw me both gangs forgot about each other and attacked me. i feel like
                    // a regular gang war doesnt behave like that" / "should be like that with raids too" / "until i start shit
                    // leave me alone"): raids (and the gang convoy war, a raid underneath) leave V's attitude alone, like GRWar;
                    // V hitting someone brings the game's own reaction.
                    if !this.m_raidMode {
                        npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                        StimBroadcasterComponent.SendStimDirectly(player, gamedataStimType.CombatHit, npc);
                    }
                    if StrLen(this.m_lines[index]) > 0 {
                        GRSpeech.Say(npc, this.m_speakers[index], this.m_lines[index], 5.0);
                    }
                } else if this.m_vehicleChaseMode && this.m_vehicleState >= 2 && !GRDetection.IsNeutralized(npc) {
                    // 2026-12-28 (#520, 22:11:56: "despite being next to the car, the VDB dont seem to be aggressive with me"):
                    // with V ~180 m off the game unloaded the crew and loaded it back, no longer hostile (that was only set
                    // when they got in), and 30 s without combat then ended the chase as "V hid". Hostile again, and the
                    // 30 s start over. V on foot: no stim, it would give V's position away.
                    if IsDefined(npc.GetAttitudeAgent()) && IsDefined(player.GetAttitudeAgent()) {
                        npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                        if VehicleComponent.IsMountedToVehicle(this.GetGameInstance(), player) {
                            StimBroadcasterComponent.SendStimDirectly(player, gamedataStimType.CombatHit, npc);
                        }
                    }
                    this.m_ambushCalmSince = 0.0;
                    this.m_chaseWakeTries = 0;
                    this.m_chaseWake = true;
                    GRLog("Persecucion: un ocupante se recargo en plena persecucion, vuelve a ser hostil a V");
                }
                if this.m_nemesisIDs[index] > 0 && !this.m_hasMappin[index] {
                    ArrayPush(this.m_appearanceReports, IntToString(this.m_nemesisIDs[index]) + ":" + NameToString(npc.GetCurrentAppearanceName()));
                    if GRIsBossBarNemesis(npc as NPCPuppet) {
                        GRNotifyBossBar(player, npc, false);
                    }
                }
            }
        }

        if Equals(eventType, DynamicEntityEventType.Dead) {
            if !ArrayContains(this.m_confirmedDead, event.GetEntityID()) {
                ArrayPush(this.m_confirmedDead, event.GetEntityID());
            }
            this.MarkDead(event.GetEntityID());
        }

        if Equals(eventType, DynamicEntityEventType.Deleted) {
            if this.m_nemesisIDs[index] > 0 {
                GRNotifyBossBar(GetPlayer(this.GetGameInstance()), null, true);
                this.TakeLastHit(this.m_nemesisIDs[index]);
                this.TakeVTouchAge(this.m_nemesisIDs[index]);
            }
            this.RemoveMappin(index);
            ArrayErase(this.m_entityIDs, index);
            ArrayErase(this.m_spawnPositions, index);
            ArrayErase(this.m_nemesisIDs, index);
            ArrayErase(this.m_lines, index);
            ArrayErase(this.m_speakers, index);
            ArrayErase(this.m_mappins, index);
            ArrayErase(this.m_hasMappin, index);
            ArrayErase(this.m_sides, index);
        }
    }

    private cb func OnPreviewEntityEvent(event: ref<DynamicEntityEvent>) {
        if Equals(event.GetEventType(), DynamicEntityEventType.Spawned) {
            let npc: ref<ScriptedPuppet> = GameInstance.GetDynamicEntitySystem().GetEntity(event.GetEntityID()) as ScriptedPuppet;
            let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
            if IsDefined(npc) && IsDefined(player) && IsDefined(npc.GetAttitudeAgent()) && IsDefined(player.GetAttitudeAgent()) {
                npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Friendly);
            }
            let d: Int32 = 0;
            while d < ArraySize(this.m_devStyleIDs) {
                if Equals(this.m_devStyleIDs[d], event.GetEntityID()) {
                    if IsDefined(npc) {
                        let before: Int32 = this.PresetIndex(npc);
                        if this.m_devStyles[d] >= 0 {
                            this.ApplyPreset(npc, this.m_devStyles[d]);
                        }
                        if this.m_devHostile[d] && IsDefined(player) && IsDefined(npc.GetAttitudeAgent()) && IsDefined(player.GetAttitudeAgent()) {
                            npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                        }
                        this.m_devLast = TDBID.ToStringDEBUG(npc.GetRecordID()) + ": " + this.PresetName(before) + " -> " + this.PresetName(this.PresetIndex(npc))
                            + (this.m_devHostile[d] ? ", hostile" : ", friendly");
                        GRLog("Prueba dev: " + this.m_devLast);
                    }
                    ArrayErase(this.m_devStyleIDs, d);
                    ArrayErase(this.m_devStyles, d);
                    ArrayErase(this.m_devHostile, d);
                } else {
                    d += 1;
                }
            }
        }
    }

    // Dev window "Test spawn": one enemy of a record (optionally "record#look") 8-12 m from V, given combat style
    // (0 Reckless .. 4 Cautious, -1 = the record's own) and hostile or friendly once it loads. Tagged GRPreview, so
    // "Despawn" (DespawnGuardPreview) removes it with the rest of the preview.
    public func DevSpawnStyled(entry: String, style: Int32, hostile: Bool) -> String {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        let des: ref<DynamicEntitySystem> = GameInstance.GetDynamicEntitySystem();
        if !IsDefined(player) || !IsDefined(des) || !des.IsReady() {
            return "not ready";
        }
        let center: Vector4 = player.GetWorldPosition();
        let angle: Float = RandRangeF(0.0, 2.0 * Pi());
        let pos: Vector4 = this.PostSpot(center, angle, RandRangeF(8.0, 12.0));
        if Vector4.IsZero(pos) {
            pos = this.PostSpot(center, angle, 4.0);
        }
        if !this.SpawnPreviewAt(des, entry, pos, player) {
            return "spawn failed (no spot or bad record)";
        }
        ArrayPush(this.m_devStyleIDs, this.m_previewIDs[ArraySize(this.m_previewIDs) - 1]);
        ArrayPush(this.m_devStyles, style);
        ArrayPush(this.m_devHostile, hostile);
        this.m_devLast = "spawning " + GRRecordOf(entry) + "...";
        return "spawned " + GRRecordOf(entry);
    }

    public func DevLastResult() -> String {
        return this.m_devLast;
    }

    // Index of the NPC's combat style (0 Reckless .. 4 Cautious) read from its stat, -1 if none.
    private func PresetIndex(npc: ref<ScriptedPuppet>) -> Int32 {
        let stats: array<gamedataStatType> = [gamedataStatType.IsReckless, gamedataStatType.IsAggressive, gamedataStatType.IsBalanced, gamedataStatType.IsDefensive, gamedataStatType.IsCautious];
        let statsSys: ref<StatsSystem> = GameInstance.GetStatsSystem(npc.GetGame());
        let k: Int32 = 0;
        while k < ArraySize(stats) {
            if statsSys.GetStatValue(Cast<StatsObjectID>(npc.GetEntityID()), stats[k]) > 0.0 {
                return k;
            }
            k += 1;
        }
        return -1;
    }

    private func PresetName(index: Int32) -> String {
        let names: array<String> = ["temerario", "agresivo", "equilibrado", "defensivo", "cauteloso"];
        return index >= 0 && index < 5 ? names[index] : "sin estilo";
    }

    // Same steps as the game's AISetCombatPresetTask: drop every preset ability, apply the new one, pick cover again.
    private func ApplyPreset(npc: ref<ScriptedPuppet>, index: Int32) {
        let ids: array<TweakDBID> = [t"Ability.IsReckless", t"Ability.IsAggressive", t"Ability.IsBalanced", t"Ability.IsDefensive", t"Ability.IsCautious"];
        if index < 0 || index >= ArraySize(ids) {
            return;
        }
        let k: Int32 = 0;
        while k < ArraySize(ids) {
            RPGManager.RemoveAbility(npc, TweakDBInterface.GetGameplayAbilityRecord(ids[k]));
            k += 1;
        }
        RPGManager.ApplyAbility(npc, TweakDBInterface.GetGameplayAbilityRecord(ids[index]));
        ScriptedPuppet.SendActionSignal(npc, n"InterruptCoverSelection", 0.50);
    }

    private func SpawnPreviewAt(des: ref<DynamicEntitySystem>, entry: String, pos: Vector4, player: ref<PlayerPuppet>) -> Bool {
        if Vector4.IsZero(pos) {
            return false;
        }
        let recordID: String = GRRecordOf(entry);
        let look: String = GRLookOf(entry);
        let spec: ref<DynamicEntitySpec> = new DynamicEntitySpec();
        spec.recordID = TDBID.Create(recordID);
        spec.appearanceName = StrLen(look) > 0 ? StringToName(look) : n"random";
        spec.position = pos;
        spec.orientation = this.GetFacingPlayer(player, pos);
        spec.persistState = false;
        spec.persistSpawn = false;
        spec.alwaysSpawned = false;
        spec.spawnInView = true;
        spec.active = true;
        ArrayPush(spec.tags, n"GRPreview");
        let id: EntityID = des.CreateEntity(spec);
        if !EntityID.IsDefined(id) {
            return false;
        }
        ArrayPush(this.m_previewIDs, id);
        ArrayPush(this.m_previewRecords, recordID);
        return true;
    }

    // Debug-only: spawns every record in a gang's guard roster (no Nemeses) around the player in a ring,
    // plus one extra grunt (a stand-in for the roster's own first record, not an actual Nemesis) right at
    // the player's own position - the anchor slot a real Nemesis would normally occupy - so the full
    // formation layout is visible without touching Nemesis tracking at all. Everything here is tagged
    // "GRPreview", entirely invisible to the real ambush/raid/stronghold bookkeeping, and set Friendly toward
    // V as soon as it loads (OnPreviewEntityEvent above), so whatever they do next - idle, wander, use a
    // workspot - is pure vanilla AI with nothing to fight.
    public func SpawnGuardPreview(recordsCsv: String) -> Int32 {
        let guards: array<String>;
        if StrLen(recordsCsv) > 0 {
            guards = StrSplit(recordsCsv, ",");
        }
        let count: Int32 = ArraySize(guards);
        if count == 0 {
            return 0;
        }
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) {
            return 0;
        }
        let des: ref<DynamicEntitySystem> = GameInstance.GetDynamicEntitySystem();
        if !IsDefined(des) || !des.IsReady() {
            return 0;
        }
        let center: Vector4 = player.GetWorldPosition();
        this.m_previewCenter = center;
        ArrayClear(this.m_previewWatchIDs);
        ArrayClear(this.m_previewWatch);
        let placed: Int32 = 0;
        if this.SpawnPreviewAt(des, guards[0], this.PostSpot(center, 0.0, 0.0), player) {
            placed += 1;
        }
        let i: Int32 = 0;
        while i < count {
            let angle: Float = 2.0 * Pi() * Cast<Float>(i) / Cast<Float>(count);
            let pos: Vector4 = this.PostSpot(center, angle, RandRangeF(8.0, 15.0));
            if Vector4.IsZero(pos) {
                pos = this.PostSpot(center, angle, 4.0);
            }
            if this.SpawnPreviewAt(des, guards[i], pos, player) {
                placed += 1;
            }
            i += 1;
        }
        GRLog("Vista previa de guardias: " + IntToString(placed) + " de " + IntToString(count + 1) + " generados (no hostiles, incluye 1 soldado en el puesto del Nemesis)");
        return placed;
    }

    // 2026-12-14 (RedFalcon: "can you make a command that spawns one of each and captures it?"): dev stat sheet.
    // Spawns each record once in a ring 6-12 m around V as a GRPreview NPC (friendly to V, outside all encounter
    // bookkeeping; cleared by DespawnGuardPreview). LogStatSheet, called a few seconds later once stats are set
    // up, writes one line per NPC.
    public func SpawnStatSheet(recordsCsv: String) -> Int32 {
        let records: array<String>;
        if StrLen(recordsCsv) > 0 {
            records = StrSplit(recordsCsv, ",");
        }
        let count: Int32 = ArraySize(records);
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        let des: ref<DynamicEntitySystem> = GameInstance.GetDynamicEntitySystem();
        if count == 0 || !IsDefined(player) || !IsDefined(des) || !des.IsReady() {
            return 0;
        }
        des.DeleteTagged(n"GRPreview");
        ArrayClear(this.m_previewIDs);
        ArrayClear(this.m_previewRecords);
        this.m_previewCenter = Vector4.EmptyVector();
        let center: Vector4 = player.GetWorldPosition();
        let placed: Int32 = 0;
        let i: Int32 = 0;
        while i < count {
            let angle: Float = 2.0 * Pi() * Cast<Float>(i) / Cast<Float>(count);
            let pos: Vector4 = this.PostSpot(center, angle, RandRangeF(6.0, 12.0));
            if Vector4.IsZero(pos) {
                pos = this.PostSpot(center, angle, 4.0);
            }
            if this.SpawnPreviewAt(des, records[i], pos, player) {
                placed += 1;
            } else {
                GRDebugLog(this.GetGameInstance(), "Ficha: " + records[i] + " no se pudo generar (sin sitio o registro invalido)", "Spawner");
            }
            i += 1;
        }
        GRDebugLog(this.GetGameInstance(), "Ficha: " + IntToString(placed) + " de " + IntToString(count) + " generados, datos en unos segundos", "Spawner");
        return placed;
    }

    public func LogStatSheet() -> Int32 {
        let gi: GameInstance = this.GetGameInstance();
        let stats: ref<StatsSystem> = GameInstance.GetStatsSystem(gi);
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        if !IsDefined(stats) || !IsDefined(player) {
            return 0;
        }
        let playerId: StatsObjectID = Cast<StatsObjectID>(player.GetEntityID());
        GRDebugLog(gi, "Ficha: V nivel " + FloatToStringPrec(stats.GetStatValue(playerId, gamedataStatType.Level), 0)
            + " poder " + FloatToStringPrec(stats.GetStatValue(playerId, gamedataStatType.PowerLevel), 1), "Spawner");
        let logged: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_previewIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_previewIDs[i]) as ScriptedPuppet;
            if !IsDefined(npc) {
                GRDebugLog(gi, "Ficha: " + this.m_previewRecords[i] + " | no cargado (registro inexistente o fuera de rango)", "Spawner");
            } else {
                let id: StatsObjectID = Cast<StatsObjectID>(npc.GetEntityID());
                let weapon: wref<WeaponObject> = ScriptedPuppet.GetActiveWeapon(npc);
                let weaponName: String = IsDefined(weapon) ? TDBID.ToStringDEBUG(weapon.GetItemID().GetTDBID()) : "ninguna a mano";
                GRDebugLog(gi, "Ficha: " + this.m_previewRecords[i]
                    + " | rareza " + this.RecordRarity(npc)
                    + " | nivel " + FloatToStringPrec(stats.GetStatValue(id, gamedataStatType.Level), 0)
                    + " poder " + FloatToStringPrec(stats.GetStatValue(id, gamedataStatType.PowerLevel), 1)
                    + " | vida " + FloatToStringPrec(stats.GetStatValue(id, gamedataStatType.Health), 0)
                    + " | armadura " + FloatToStringPrec(stats.GetStatValue(id, gamedataStatType.Armor), 0)
                    + " | precision " + FloatToStringPrec(stats.GetStatValue(id, gamedataStatType.Accuracy), 2)
                    + " | arma " + weaponName, "Spawner");
                logged += 1;
            }
            i += 1;
        }
        return logged;
    }

    public func DespawnGuardPreview() -> Int32 {
        let removed: Int32 = ArraySize(this.m_previewIDs);
        GameInstance.GetDynamicEntitySystem().DeleteTagged(n"GRPreview");
        ArrayClear(this.m_previewIDs);
        ArrayClear(this.m_previewRecords);
        this.m_previewCenter = Vector4.EmptyVector();
        ArrayClear(this.m_previewWatchIDs);
        ArrayClear(this.m_previewWatch);
        ArrayClear(this.m_devStyleIDs);
        ArrayClear(this.m_devStyles);
        ArrayClear(this.m_devHostile);
        GRLog("Vista previa de guardias: " + IntToString(removed) + " eliminados");
        return removed;
    }

    // Rank-and-file guard poses that need no particular weapon in hand - safe as a fallback for any guard
    // regardless of what they're actually holding. Mostly the purpose-built patrolling poses, pulled from
    // a full WolvenKit workspot export the user provided (Other/workspots.csv.txt) - confirmed real depot
    // paths, not guessed. Excludes the sibling "guard_temp_do_not_use" prototypes (named that way by CDPR
    // themselves) and anything wall/furniture-dependent, same furniture-free rule as the rest of this file.
    // Includes a few "natively a lot of them tend to be on their phones or smoking" flavor poses too
    // (user's call) - not just tough/on-duty ones, so unarmed moments don't all look the same either.
    private func WorkspotGuardNeutralPoses() -> array<ResRef> {
        let paths: array<ResRef>;
        ArrayPush(paths, r"base/workspots/patrolling/guard_stand.workspot");
        ArrayPush(paths, r"base/workspots/patrolling/patrolling_stand.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_arms_crossed__stand_around__02.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_cellphone__talk__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_cellphone__check_phone__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_cigarette__smoke__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_cigarette__smoke__02.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_cigarette__smoke__04.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_can__drink__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_bottle__drink__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stretch__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__think__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__guard__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__guard__02.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_cup__drink__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_coffee__drink__01.workspot");
        ArrayPush(paths, r"base/workspots/bar/ground/generic__stand_burger__eat__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_asian_takeout__eat__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_fries_cone__eat__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_hotdog__eat__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_snack__eat__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_takeout__eat__01.workspot");
        ArrayPush(paths, r"base/workspots/archetype/dirtboy/dirt__stand__rh_cigarette__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_music__listen__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_music__listen__02.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__02.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__03.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__04.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__05.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__06.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__07.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__08.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__09.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__10.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__11.workspot");
        return paths;
    }

    // New 2026-11-27: dedicated sit/kneel pool for the "sitting/kneeling" gate branch (see
    // AssignWorkspotActivity) - built from the user's strongholdposes.csv kneel/sit section. Deliberately
    // excludes the one quest-specific entry from that csv
    // (quest/side_quests/sq017/.../generic__sit_ground__cute__01.workspot) since it lives under a cutscene's
    // own quest folder, unconfirmed safe to reuse standalone - and the ep1 "synced" kneel-observing pose
    // (ep1__synced__generic__kneel_ground__observing__01__npc2.workspot), since "synced"/"__npc2"-suffixed
    // workspots are built for a two-actor paired animation, not the single-actor PlayInDeviceSimple pattern
    // every other pose in this file uses.
    private func WorkspotGuardSitKneelPoses() -> array<ResRef> {
        let paths: array<ResRef>;
        ArrayPush(paths, r"base/workspots/street/ground/generic__sit_ground__slavic_squat__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__sit_ground_lean_front__sit_around__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__sit_ground_lean_back__sit_around__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__sit_ground_cigarette__smoke__01.workspot");
        ArrayPush(paths, r"base/workspots/street/ground/generic__sit_ground_bottle__drink__01.workspot");
        ArrayPush(paths, r"base/workspots/master/master_generic__sit_ground__sit_around__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__kneel_ground__cover__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__kneel_ground__kneel_around__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__kneel_ground__inspect__01.workspot");
        return paths;
    }

    // The rest only look right if the guard is actually holding a matching weapon category - picked by
    // ActorWeaponType()/IsXFamily() below rather than assigned blind, so a knife-wielder never ends up in
    // a two-handed rifle stance or vice versa.
    private func WorkspotGuardRiflePoses() -> array<ResRef> {
        let paths: array<ResRef>;
        ArrayPush(paths, r"base/workspots/archetype/dirtboy/dirtboy__stand_rifle__stand_around__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/dirtboy__stand_ground_rifle__guard__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/dirtboy__stand_ground_rifle__guard__02.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_rifle__hold__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_shotgun__stand_around__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/dirt__stand_ground_shotgun__hold__01.workspot");
        ArrayPush(paths, r"base/workspots/encounter/generic__stand_rifle_protect__01.workspot");
        return paths;
    }

    private func WorkspotGuardLmgPoses() -> array<ResRef> {
        let paths: array<ResRef>;
        ArrayPush(paths, r"base/workspots/archetype/dirtboy/dirtboy__stand_lmg__stand_around__01.workspot");
        return paths;
    }

    private func WorkspotGuardHandgunPoses() -> array<ResRef> {
        let paths: array<ResRef>;
        ArrayPush(paths, r"base/workspots/common/ground/bodyguard__stand_ground_pistol__alerted__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/female__stand_ground__pistol_fingers__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_gun__show_off__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_gun__nervous__01.workspot");
        return paths;
    }

    private func WorkspotGuardBladePoses() -> array<ResRef> {
        let paths: array<ResRef>;
        ArrayPush(paths, r"base/workspots/archetype/dirt/common/ground/dirt__stand_ground_knife__show_off__01.workspot");
        return paths;
    }

    private func WorkspotGuardBluntPoses() -> array<ResRef> {
        let paths: array<ResRef>;
        ArrayPush(paths, r"base/workspots/archetype/dirtgirl/dirtgirl__stand_ground_baseball_bat__stand_around__01.workspot");
        ArrayPush(paths, r"base/workspots/archetype/dirtgirl/dirtgirl__stand_ground_baseball_bat__stand_around__02.workspot");
        ArrayPush(paths, r"base/workspots/archetype/dirtgirl/dirtgirl__stand_ground_baseball_bat__stand_around__03.workspot");
        ArrayPush(paths, r"base/workspots/archetype/dirtgirl/dirtgirl__stand_ground_baseball_bat__stand_around__04.workspot");
        return paths;
    }

    // Netrunners lean into tech instead of a weapon stance (user's call) - checked by record name, not
    // weapon type, since a netrunner's "weapon" is usually a quickhack/monowire, not something with its
    // own stand-around pose.
    // 2026-12-04 (RedFalcon: "anyone techie should also be treated like a netrunner"): techies get the netrunner
    // pose treatment. Roster records carry the role in their name (gr_<gang>_techie_...).
    private func IsTechRecord(record: String) -> Bool {
        return StrContains(record, "netrunner") || StrContains(record, "techie");
    }

    private func WorkspotNetrunnerPoseCatalog() -> array<ResRef> {
        let paths: array<ResRef>;
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_tablet__use__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_tablet__use__02.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_tablet__use__04.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_tablet__stand_around__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__kneel_ground_tablet__use__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_tablet__scanning_ground__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_tablet__stand_around__03.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_tablet__use__03.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_tablet__use__05.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__sit_ground_laptop__use__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__sit_ground_lean_front_laptop__type__01.workspot");
        return paths;
    }

    // Lieutenant/boss poses - relaxed, not weapon-ready, on the idea that leaders lean on their guards to
    // actually watch for trouble (so these are never weapon-matched, unlike the guard poses above). Plain
    // "generic" common-ground poses, same furniture-free rule.
    private func WorkspotLeaderPoseCatalog() -> array<ResRef> {
        let paths: array<ResRef>;
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__02.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__03.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__04.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__05.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__06.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__07.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__08.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__09.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__10.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stand_around__11.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_cigarette__smoke__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_cigarette__smoke__02.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_cigarette__smoke__04.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_cellphone__talk__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_cellphone__check_phone__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_cellphone__talk_nervous__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_can__drink__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_bottle__drink__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__think__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__stretch__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__guard__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground__guard__02.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_cup__drink__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_coffee__drink__01.workspot");
        ArrayPush(paths, r"base/workspots/bar/ground/generic__stand_burger__eat__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_asian_takeout__eat__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_fries_cone__eat__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_hotdog__eat__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_snack__eat__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_takeout__eat__01.workspot");
        ArrayPush(paths, r"base/workspots/archetype/dirtboy/dirt__stand__rh_cigarette__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_music__listen__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/generic__stand_ground_music__listen__02.workspot");
        return paths;
    }

    // ScriptedPuppet.GetActiveWeapon()/WeaponObject.GetItemID()/RPGManager.GetItemType() all confirmed
    // against real vanilla usage (scriptedPuppet.swift, weapon.swift, rpgManager.swift) before use here.
    private func ActorWeaponType(actor: ref<GameObject>) -> gamedataItemType {
        let weapon: wref<WeaponObject> = ScriptedPuppet.GetActiveWeapon(actor);
        if !IsDefined(weapon) {
            return gamedataItemType.Invalid;
        }
        return RPGManager.GetItemType(weapon.GetItemID());
    }

    private func IsRifleFamily(t: gamedataItemType) -> Bool {
        return Equals(t, gamedataItemType.Wea_AssaultRifle) || Equals(t, gamedataItemType.Wea_Rifle)
            || Equals(t, gamedataItemType.Wea_PrecisionRifle) || Equals(t, gamedataItemType.Wea_SniperRifle)
            || Equals(t, gamedataItemType.Wea_SubmachineGun) || Equals(t, gamedataItemType.Wea_Shotgun)
            || Equals(t, gamedataItemType.Wea_ShotgunDual) || Equals(t, gamedataItemType.Wea_GrenadeLauncher);
    }

    private func IsLmgFamily(t: gamedataItemType) -> Bool {
        return Equals(t, gamedataItemType.Wea_LightMachineGun) || Equals(t, gamedataItemType.Wea_HeavyMachineGun);
    }

    private func IsBladeFamily(t: gamedataItemType) -> Bool {
        return Equals(t, gamedataItemType.Wea_Knife) || Equals(t, gamedataItemType.Wea_ShortBlade)
            || Equals(t, gamedataItemType.Wea_LongBlade) || Equals(t, gamedataItemType.Wea_Sword)
            || Equals(t, gamedataItemType.Wea_Katana) || Equals(t, gamedataItemType.Wea_Machete)
            || Equals(t, gamedataItemType.Wea_Axe) || Equals(t, gamedataItemType.Wea_Chainsword);
    }

    private func IsBluntFamily(t: gamedataItemType) -> Bool {
        return Equals(t, gamedataItemType.Wea_Hammer) || Equals(t, gamedataItemType.Wea_OneHandedClub)
            || Equals(t, gamedataItemType.Wea_TwoHandedClub) || Equals(t, gamedataItemType.Wea_Melee);
    }

    private func IsHandgunFamily(t: gamedataItemType) -> Bool {
        return Equals(t, gamedataItemType.Wea_Handgun) || Equals(t, gamedataItemType.Wea_Revolver);
    }

    // Weapon-family pool for a guard's equipped weapon, or the neutral pool if nothing matches (unarmed,
    // fists, cyberware melee, etc.) - this is the "50%" weapon branch's pool, picked by actual equipped
    // weapon (ActorWeaponType()/IsXFamily()) rather than blind, so a knife-wielder never ends up in a
    // two-handed rifle stance or vice versa.
    private func WorkspotWeaponPoolFor(actor: ref<GameObject>) -> array<ResRef> {
        let weaponType: gamedataItemType = this.ActorWeaponType(actor);
        if this.IsLmgFamily(weaponType) {
            return this.WorkspotGuardLmgPoses();
        }
        if this.IsRifleFamily(weaponType) {
            return this.WorkspotGuardRiflePoses();
        }
        if this.IsHandgunFamily(weaponType) {
            return this.WorkspotGuardHandgunPoses();
        }
        if this.IsBladeFamily(weaponType) {
            return this.WorkspotGuardBladePoses();
        }
        if this.IsBluntFamily(weaponType) {
            return this.WorkspotGuardBluntPoses();
        }
        return this.WorkspotGuardNeutralPoses();
    }

    // Gender-gated poses only - everything else (the "All"/"M/W Base" tags in strongholdposes.csv) is
    // unrestricted here since M/W Base's actual restriction is body-type (Big vs Base rig), not gender, and
    // body-type filtering is explicitly deferred (user's call, 2026-11-27) until GetBodyType()'s exact
    // return strings are confirmed against WolvenKit. Listed by real depot path, not guessed, straight from
    // the csv's Woman/Man tags.
    private func PoseGenderRestriction(path: ResRef) -> CName {
        if Equals(path, r"base/workspots/common/ground/female__stand_ground__pistol_fingers__01.workspot")
            || Equals(path, r"base/workspots/archetype/dirtgirl/dirtgirl__stand_ground_baseball_bat__stand_around__03.workspot") {
            return n"Woman";
        }
        if Equals(path, r"base/workspots/archetype/dirtboy/dirtboy__stand_lmg__stand_around__01.workspot") {
            return n"Man";
        }
        return n"None";
    }

    // gamePuppet::GetResolvedGenderName() confirmed real native (base class of ScriptedPuppet/NPCPuppet,
    // used across vanilla UI code) - returns n"Male"/n"Female" directly, but PoseGenderRestriction tags use
    // n"Man"/n"Woman" to match the csv's own wording, so the two are mapped here rather than compared raw.
    // Falls back to returning the pool unfiltered if filtering would empty it out entirely (shouldn't happen
    // given how few entries are gender-locked, but a pose anchor with nothing to play is worse than a
    // mismatched one).
    private func FilterPoseGenderForActor(paths: array<ResRef>, actor: ref<GameObject>) -> array<ResRef> {
        let puppet: ref<ScriptedPuppet> = actor as ScriptedPuppet;
        let rawGender: CName = IsDefined(puppet) ? puppet.GetResolvedGenderName() : n"";
        let actorGender: CName = n"None";
        if Equals(rawGender, n"Female") {
            actorGender = n"Woman";
        } else if Equals(rawGender, n"Male") {
            actorGender = n"Man";
        }
        let out: array<ResRef>;
        let i: Int32 = 0;
        while i < ArraySize(paths) {
            let restriction: CName = this.PoseGenderRestriction(paths[i]);
            if Equals(restriction, n"None") || Equals(restriction, actorGender) {
                ArrayPush(out, paths[i]);
            }
            i += 1;
        }
        if ArraySize(out) == 0 {
            return paths;
        }
        return out;
    }

    // guards[0]/m_previewIDs[0] is always the stand-in planted at the player's own position - "the anchor
    // slot a real Nemesis would normally occupy" (see SpawnGuardPreview above) - so it's the nearest thing
    // this preview tool has to a lieutenant/boss stand-in, always posed from the relaxed leader catalog,
    // never weapon-matched, sit/kneeling, or patrolling. Every other index rolls 70% weapon-matched pose /
    // 20% neutral / 5% sit-kneel / 5% patrol instead of a pose (user's split, 2026-11-27, revised from the
    // original 50/40/10) - except netrunners, who skip the weapon branch entirely (no weapon stand-around
    // pose makes sense for them) and instead get their own separate 50/50 roll between the tech pool and
    // the regular neutral pool (user's call, 2026-11-27, revised from always-tech) whenever they land in
    // that 90% non-sit-kneel/non-patrol band; the sit-kneel and patrol rolls are untouched for them. Every
    // pool is gender-filtered (FilterPoseGenderForActor) right before the final pick, so a Woman-only/
    // Man-only pose never lands on the wrong actor.
    private func AssignWorkspotActivity(index: Int32, actorID: EntityID, actor: ref<GameObject>) {
        if index < ArraySize(this.m_workspotSettled) && !this.m_workspotSettled[index] {
            this.m_workspotSettled[index] = true;
            this.SettleGuard(index, actor);
            return;
        }
        let body: CName = GRSpawner.GuardBody(actor);
        if NotEquals(body, n"Base") {
            this.AssignBigBodyActivity(index, actorID, actor, body);
            return;
        }
        if index == 0 {
            let leaderPoses: array<ResRef> = this.FilterPoseGenderForActor(this.WorkspotLeaderPoseCatalog(), actor);
            let leaderPick: Int32 = RandRange(0, ArraySize(leaderPoses));
            this.LogPoseChoice(index, ArraySize(this.m_workspotGuardRecords) > 0 ? this.m_workspotGuardRecords[0] : "", "lider", leaderPick, ArraySize(leaderPoses));
            this.SpawnPoseAnchor(index, actor, actorID, leaderPoses[leaderPick]);
            return;
        }
        let roll: Int32 = RandRange(0, 100);
        if roll >= 95 {
            if this.StartGuardPatrol(index, actor) {
                return;
            }
            roll = 80; // couldn't start a patrol - fall back into the neutral band below
        } else if roll >= 90 {
            let sitKneelPoses: array<ResRef> = this.FilterPoseGenderForActor(this.WorkspotGuardSitKneelPoses(), actor);
            let skPick: Int32 = RandRange(0, ArraySize(sitKneelPoses));
            this.LogPoseChoice(index, index < ArraySize(this.m_workspotGuardRecords) ? this.m_workspotGuardRecords[index] : "", "sentado/arrodillado", skPick, ArraySize(sitKneelPoses));
            this.SpawnPoseAnchor(index, actor, actorID, sitKneelPoses[skPick]);
            return;
        }
        let record: String = index < ArraySize(this.m_workspotGuardRecords) ? this.m_workspotGuardRecords[index] : "";
        let pool: array<ResRef>;
        let kind: String;
        if this.IsTechRecord(record) {
            // 50/50 tech vs neutral (user's call, 2026-11-27, revised from always-tech) - a separate roll
            // from the weapon/neutral split above since netrunners don't go through that band at all.
            if RandRange(0, 100) < 50 { pool = this.WorkspotNetrunnerPoseCatalog(); kind = "tech"; }
            else { pool = this.WorkspotGuardNeutralPoses(); kind = "neutral"; }
        } else if roll < 70 {
            pool = this.WorkspotWeaponPoolFor(actor);
            kind = "arma";
        } else if roll < 72 {
            // 2026-12-01 (RedFalcon: "a low chance for a regular enemy to do a netrunner pose. like 2% taken from the
            // regular pose percentage"): 2 of the 20 neutral points go to the tech/tablet catalog.
            pool = this.WorkspotNetrunnerPoseCatalog();
            kind = "tech";
        } else {
            pool = this.WorkspotGuardNeutralPoses();
            kind = "neutral";
        }
        pool = this.FilterPoseGenderForActor(pool, actor);
        let pick: Int32 = RandRange(0, ArraySize(pool));
        this.LogPoseChoice(index, record, kind, pick, ArraySize(pool));
        this.SpawnPoseAnchor(index, actor, actorID, pool[pick]);
    }

    // 2026-12-05 (RedFalcon): log which pose family each guard got, so the techie 50/50 tech/neutral split can be
    // checked from the log. "tecnico" marks a netrunner/techie record (those roll 50/50 tech vs neutral).
    private func LogPoseChoice(index: Int32, record: String, kind: String, pick: Int32, poolSize: Int32) {
        GRDebugLog(this.GetGameInstance(), "Pose: guardia " + IntToString(index) + " " + record + " -> " + kind
            + " (" + IntToString(pick + 1) + "/" + IntToString(poolSize) + ")" + (this.IsTechRecord(record) ? " [tecnico 50/50]" : ""), "Spawner");
    }

    // 2026-12-01 (RedFalcon: "the animals who are male_big were Tposing due to lack of appropriate poses"): the poses
    // strongholdposes.csv tags "M/W Base" (and Man/Woman) only exist for the regular skeleton, so a big or massive body
    // T-poses in them (see IsBaseOnlyPose / AssignBigBodyActivity). Body check, same as vanilla: NPCManager.InitializeNPC adds the IsManBig stat for the
    // "Big" visual tag, and ScriptedPuppet.IsMassive() is the "Sumo" / "ManMassive" visual tags.
    // Returns n"Massive", n"Big" or n"Base".
    public static func GuardBody(actor: ref<GameObject>) -> CName {
        let puppet: ref<ScriptedPuppet> = actor as ScriptedPuppet;
        if !IsDefined(puppet) {
            return n"Base";
        }
        if puppet.IsMassive() {
            return n"Massive";
        }
        if NPCManager.HasVisualTag(puppet, n"Big") {
            return n"Big";
        }
        return n"Base";
    }

    // Big-skeleton poses: the game's own big__ workspots from base/workspots/common (single actor, no furniture or
    // vehicle, no quest folders), from Other/workspots.csv.txt.
    private func WorkspotBigNeutralPoses() -> array<ResRef> {
        let paths: array<ResRef>;
        ArrayPush(paths, r"base/workspots/common/ground/big__stand_ground__stand_around__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/big__stand_ground__stand_around__02.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/big__stand_ground__stand_around__03.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/big__stand__stand_around__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/big__stand_cellphone__talk__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/big__stand__spit__01.workspot");
        ArrayPush(paths, r"ep1/workspots/common/ground/ep1__big__stand_ground_lean_front__inspect__01.workspot");
        return paths;
    }

    private func WorkspotBigKneelPoses() -> array<ResRef> {
        let paths: array<ResRef>;
        ArrayPush(paths, r"base/workspots/common/ground/big__kneel_ground__kneel_around__01.workspot");
        ArrayPush(paths, r"base/workspots/common/ground/big__kneel_ground__kneel_around__02.workspot");
        return paths;
    }

    private func WorkspotBigWeaponPoses(actor: ref<GameObject>) -> array<ResRef> {
        let paths: array<ResRef>;
        let weaponType: gamedataItemType = this.ActorWeaponType(actor);
        if this.IsHandgunFamily(weaponType) {
            ArrayPush(paths, r"base/workspots/common/ground/big__stand_ground_gun__aim__01.workspot");
            ArrayPush(paths, r"base/workspots/common/ground/big__stand_ground_gun__aim__02.workspot");
        } else if this.IsRifleFamily(weaponType) || this.IsLmgFamily(weaponType) {
            ArrayPush(paths, r"base/workspots/common/ground/big__stand_ground_rifle__aim__01.workspot");
        }
        return paths;
    }

    // Massive bodies (Sumo / ManMassive) have a single common pose of their own.
    private func WorkspotMassivePoses() -> array<ResRef> {
        let paths: array<ResRef>;
        ArrayPush(paths, r"base/workspots/common/ground/massive__stand_ground__phone_talk__01.workspot");
        return paths;
    }

    // Poses RedFalcon's Other/strongholdposes.csv tags as NOT for every body type: "M/W Base" (regular male/female
    // skeleton only), "Woman" or "Man". Everything else in our catalogs is tagged "All" (every body type).
    // generic__stand_ground_cigarette__smoke__04 is tagged both "All" and "M/W Base" in the csv; treated as base-only
    // to be safe.
    private func IsBaseOnlyPose(path: ResRef) -> Bool {
        return Equals(path, r"base/workspots/common/ground/generic__stand_ground_cigarette__smoke__04.workspot")
            || Equals(path, r"base/workspots/street/ground/generic__sit_ground_bottle__drink__01.workspot")
            || Equals(path, r"base/workspots/master/master_generic__sit_ground__sit_around__01.workspot")
            || Equals(path, r"base/workspots/common/ground/generic__kneel_ground__cover__01.workspot")
            || Equals(path, r"base/workspots/common/ground/dirtboy__stand_ground_rifle__guard__02.workspot")
            || Equals(path, r"base/workspots/common/ground/generic__stand_ground_rifle__hold__01.workspot")
            || Equals(path, r"base/workspots/common/ground/dirt__stand_ground_shotgun__hold__01.workspot")
            || Equals(path, r"base/workspots/encounter/generic__stand_rifle_protect__01.workspot")
            || Equals(path, r"base/workspots/archetype/dirtboy/dirtboy__stand_lmg__stand_around__01.workspot")
            || Equals(path, r"base/workspots/common/ground/bodyguard__stand_ground_pistol__alerted__01.workspot")
            || Equals(path, r"base/workspots/common/ground/female__stand_ground__pistol_fingers__01.workspot")
            || Equals(path, r"base/workspots/archetype/dirtgirl/dirtgirl__stand_ground_baseball_bat__stand_around__01.workspot")
            || Equals(path, r"base/workspots/archetype/dirtgirl/dirtgirl__stand_ground_baseball_bat__stand_around__02.workspot")
            || Equals(path, r"base/workspots/archetype/dirtgirl/dirtgirl__stand_ground_baseball_bat__stand_around__03.workspot")
            || Equals(path, r"base/workspots/archetype/dirtgirl/dirtgirl__stand_ground_baseball_bat__stand_around__04.workspot")
            || Equals(path, r"base/workspots/common/ground/generic__stand_ground_tablet__stand_around__03.workspot")
            || Equals(path, r"base/workspots/common/ground/generic__stand_ground_tablet__use__03.workspot")
            || Equals(path, r"base/workspots/common/ground/generic__sit_ground_laptop__use__01.workspot")
            || Equals(path, r"base/workspots/common/ground/generic__sit_ground_lean_front_laptop__type__01.workspot");
    }

    // A catalog pool for a big or massive body: the "All" poses from it, plus that body's own poses (extra).
    private func PoolForBody(pool: array<ResRef>, extra: array<ResRef>) -> array<ResRef> {
        let out: array<ResRef>;
        for path in pool {
            if !this.IsBaseOnlyPose(path) {
                ArrayPush(out, path);
            }
        }
        for path in extra {
            ArrayPush(out, path);
        }
        return out;
    }

    // Big/massive version of AssignWorkspotActivity: same split (leader relaxed; 5% patrol, 5% sit/kneel, then
    // netrunner 50/50 tech/neutral, else 70% weapon / 20% neutral), but every pool keeps only the csv's "All" poses
    // and adds the body's own poses (big__ for Big, the one massive__ pose for Massive). A weapon pool left empty
    // falls back to neutral.
    private func AssignBigBodyActivity(index: Int32, actorID: EntityID, actor: ref<GameObject>, body: CName) {
        let puppet: ref<gamePuppet> = actor as gamePuppet;
        GRDebugLog(this.GetGameInstance(), "Pose: guardia " + IntToString(index) + " cuerpo " + NameToString(body) + " (GetBodyType="
            + (IsDefined(puppet) ? NameToString(puppet.GetBodyType()) : "?") + "), solo poses 'All' + las de su esqueleto", "Spawner");
        let massive: Bool = Equals(body, n"Massive");
        let none: array<ResRef>;
        let ownNeutral: array<ResRef> = massive ? this.WorkspotMassivePoses() : this.WorkspotBigNeutralPoses();
        let pool: array<ResRef>;
        let kind: String;
        let bigRecord: String = index < ArraySize(this.m_workspotGuardRecords) ? this.m_workspotGuardRecords[index] : "";
        let roll: Int32 = RandRange(0, 100);
        if index == 0 {
            pool = this.PoolForBody(this.WorkspotLeaderPoseCatalog(), ownNeutral);
            kind = "lider";
        } else {
            if roll >= 95 {
                if this.StartGuardPatrol(index, actor) {
                    return;
                }
                roll = 80;
            }
            let record: String = index < ArraySize(this.m_workspotGuardRecords) ? this.m_workspotGuardRecords[index] : "";
            let isNetrunner: Bool = this.IsTechRecord(record);
            if roll >= 90 {
                pool = this.PoolForBody(this.WorkspotGuardSitKneelPoses(), massive ? none : this.WorkspotBigKneelPoses());
                kind = "sentado/arrodillado";
            } else if (isNetrunner && RandRange(0, 100) < 50) || (!isNetrunner && roll >= 70 && roll < 72) {
                let tablet: array<ResRef>;
                if !massive {
                    ArrayPush(tablet, r"base/workspots/common/ground/big__stand_tablet__use__01.workspot");
                }
                pool = this.PoolForBody(this.WorkspotNetrunnerPoseCatalog(), tablet);
                kind = "tech";
            } else if roll < 70 && !isNetrunner {
                let weaponPool: array<ResRef> = this.WorkspotWeaponPoolFor(actor);
                pool = this.PoolForBody(weaponPool, massive ? none : this.WorkspotBigWeaponPoses(actor));
                kind = "arma";
            }
        }
        if ArraySize(pool) == 0 {
            pool = this.PoolForBody(this.WorkspotGuardNeutralPoses(), ownNeutral);
            kind = "neutral";
        }
        let pick: Int32 = RandRange(0, ArraySize(pool));
        this.LogPoseChoice(index, bigRecord, kind, pick, ArraySize(pool));
        this.SpawnPoseAnchor(index, actor, actorID, pool[pick]);
    }

    // Simple out-and-back walk, not a shared/claimed route (unlike the pose anchors) - good enough for one
    // guard at a time rolling the 10% patrol branch. GRMoveTo is GR's own existing helper (Detection.reds),
    // already used elsewhere for flee movement - reused as-is rather than rebuilding AIMoveToCommand here.
    // Tries a few candidate points, each required to be >=5m from the guard's own origin and >=5m from
    // every other guard's currently-in-progress patrol destination (user's call, after an initial version
    // walked too short a distance) - falls back to the last candidate tried if none fully clear both after
    // MinSeparationTries, so a patrol is never blocked outright, just occasionally a bit closer than ideal.
    // Short one-off nudge used only to ground a just-spawned guard before its first pose (see
    // m_workspotSettled) - deliberately much shorter than a real patrol (0.5-1m, not 5-10m) and only holds
    // "patrolling" for 3s, not 15-30s, since all it needs to do is trigger the same AI-movement ground
    // correction a real patrol does, not actually go anywhere. Confirmed in game 2026-11-27: sending a
    // full-length settle walk through a location with a known navmesh height fault (see SpawnPoseAnchor's
    // height-gate log, deltaZ~21m at that spot) coincided with a crash - keeping this short limits how far
    // into bad geometry a guard can walk during the one movement we can't skip.
    // Same AIMoveToCommand construction as GRMoveTo (Detection.reds:1492), but returns the command ref so
    // the yield-pause logic below (TickWorkspotYield) can cancel this exact command later via
    // AIComponent.CancelCommand - confirmed real native API (aiComponent.swift), the actual stop/interrupt
    // path for an in-progress command rather than relying on a second MoveTo silently overriding the first.
    private func WorkspotMoveTo(puppet: ref<NPCPuppet>, pos: Vector4, distance: Float) -> ref<AIMoveToCommand> {
        if !IsDefined(puppet) || !IsDefined(puppet.GetAIControllerComponent()) || Vector4.IsZero(pos) {
            return null;
        }
        let wp: WorldPosition;
        WorldPosition.SetVector4(wp, pos);
        let target: AIPositionSpec;
        AIPositionSpec.SetWorldPosition(target, wp);
        let move: ref<AIMoveToCommand> = new AIMoveToCommand();
        move.movementTarget = target;
        move.movementType = moveMovementType.Walk;
        move.ignoreNavigation = false;
        move.finishWhenDestinationReached = true;
        move.desiredDistanceFromTarget = distance;
        // Confirmed real usage, 2026-11-27 (NightCityAllies, Npc/Behavior/MoveToPositionBehavior.reds) -
        // we'd never set these, leaving them at their default false. They almost certainly gate whether
        // the NPC gets a proper accelerate/decelerate blend at the start/end of the walk instead of
        // snapping straight into motion and stopping dead - a shipped companion mod sets both true for
        // exactly this kind of scripted point-to-point walk.
        move.useStart = true;
        move.useStop = true;
        puppet.GetAIControllerComponent().SendCommand(move);
        return move;
    }

    // Confirmed real native function, 2026-11-27 (used directly in NightCityAllies'
    // Npc/Behavior/RoamBehavior.reds Reachable()) - verifies an actual walkable navmesh PATH exists
    // between two points, not just that the destination point itself is clear. Closes a gap none of our
    // existing checks (IsPointBlocked, the SyncRaycastByCollisionGroup path check) cover: a destination
    // can be perfectly valid on its own and still be unreachable if nothing connects it to the actor's
    // current position (e.g. across a gap, behind an unrelated obstruction the straight-line raycast
    // doesn't catch because it's not directly between the two points).
    private func HasNavPath(actor: ref<GameObject>, from: Vector4, to: Vector4) -> Bool {
        return AINavigationSystem.HasPathFromAtoB(actor, this.GetGameInstance(), from, to);
    }

    // Checked each tick (TickWorkspotYield) for every guard currently mid-patrol/settle-walk. The scripted
    // AIMoveToCommand walks straight at its target with none of the player-avoidance steering normal
    // ambient AI has - confirmed in game 2026-11-27: a guard that bumped into the player mid-patrol got
    // launched a long distance, consistent with the physics engine resolving deep penetration violently
    // rather than a gentle push. Pausing the command before contact (instead of after) is the real fix.
    // Hysteresis (pause inside 1.5m, only resume past 2.5m) so this doesn't flicker on/off at one fixed
    // radius as the guard and player both drift slightly tick to tick.
    // Collision look-ahead, same pattern as IsPointBlocked (confirmed via vanilla's own Overlap usage,
    // spatialQueriesSystem.swift/aiStatusEffectTask.swift) but checked a short distance in front of the
    // actor rather than at its own current position, so it catches an obstruction before contact instead
    // of after. group is n"Dynamic" for other characters (any NPC, spawned by us or ambient, plus the
    // player) or n"Static" for geometry/walls - same two groups vanilla itself queries side by side.
    private func IsAheadBlocked(actor: ref<GameObject>, group: CName) -> Bool {
        let boxDims: Vector4 = new Vector4(0.35, 0.35, 0.9, 0.0);
        let aheadPos: Vector4 = actor.GetWorldPosition() + actor.GetWorldForward() * 1.0;
        aheadPos.Z += boxDims.Z + 0.05;
        let euler: EulerAngles;
        let trace: TraceResult;
        return GameInstance.GetSpatialQueriesSystem(this.GetGameInstance()).Overlap(boxDims, aheadPos, euler, group, trace);
    }

    // User's report 2026-11-27: guards walking into each other/ambient NPCs and getting stuck, and
    // separately walking into a wall and getting physics-bounced - the scripted AIMoveToCommand has no
    // right-of-way logic and no live wall-awareness once it's already underway (SpawnPoseAnchor/
    // StartGuardPatrol only validate the destination up front, not the path to it). Checked every tick for
    // every patrolling/settling guard: Dynamic covers any other actor ahead (player, another GR guard, or
    // an ambient NPC) - pauses the move and resumes once clear, or gives up after a timeout if two actors
    // are mutually deadlocked and neither ever clears. Static covers a wall ahead - a wall never "clears",
    // so that case gives up on the destination immediately instead of waiting out the timeout.
    private func TickWorkspotYield() {
        let now: Float = this.Now();
        let i: Int32 = 0;
        while i < ArraySize(this.m_workspotGuardIDs) {
            if now < this.m_workspotPatrolUntil[i] {
                let actor: ref<GameObject> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_workspotGuardIDs[i]) as GameObject;
                let puppet: ref<NPCPuppet> = actor as NPCPuppet;
                if IsDefined(puppet) {
                    let blockedByWall: Bool = this.IsAheadBlocked(actor, n"Static");
                    let blockedByActor: Bool = this.IsAheadBlocked(actor, n"Dynamic");
                    if blockedByWall {
                        if IsDefined(puppet.GetAIControllerComponent()) {
                            puppet.GetAIControllerComponent().CancelOrInterruptCommand(n"AIMoveToCommand", true, false);
                        }
                        GRLog("Prueba de workspot: patrulla bloqueada por una pared, se abandona el destino");
                        this.m_workspotYieldPaused[i] = false;
                        this.m_workspotPatrolUntil[i] = now;
                    } else if !this.m_workspotYieldPaused[i] && blockedByActor {
                        if IsDefined(puppet.GetAIControllerComponent()) {
                            puppet.GetAIControllerComponent().CancelOrInterruptCommand(n"AIMoveToCommand", true, false);
                        }
                        this.m_workspotYieldPaused[i] = true;
                        this.m_workspotYieldSince[i] = now;
                    } else if this.m_workspotYieldPaused[i] {
                        if !blockedByActor {
                            this.m_workspotMoveCmd[i] = this.WorkspotMoveTo(puppet, this.m_workspotPatrolDest[i], 1.0);
                            this.m_workspotYieldPaused[i] = false;
                        } else if now - this.m_workspotYieldSince[i] > 6.0 {
                            GRLog("Prueba de workspot: patrulla bloqueada 6s+ por otro actor, se abandona el destino");
                            this.m_workspotYieldPaused[i] = false;
                            this.m_workspotPatrolUntil[i] = now;
                        }
                    }
                }
            }
            i += 1;
        }
    }

    private func SettleGuard(index: Int32, actor: ref<GameObject>) {
        let puppet: ref<NPCPuppet> = actor as NPCPuppet;
        if !IsDefined(puppet) {
            return;
        }
        let origin: Vector4 = actor.GetWorldPosition();
        let raw: Vector4 = origin + actor.GetWorldForward() * RandRangeF(0.5, 1.0);
        let dest: Vector4 = this.SnapPoseSpot(raw, actor);
        let badHeight: Bool = AbsF(dest.Z - origin.Z) > 0.4;
        let badDistance: Bool = Vector4.Distance2D(dest, raw) > 2.0;
        if badHeight || badDistance || this.IsPointBlocked(dest) || !this.HasNavPath(actor, origin, dest) {
            dest = origin;
        }
        this.m_workspotMoveCmd[index] = this.WorkspotMoveTo(puppet, dest, 1.0);
        this.m_workspotYieldPaused[index] = false;
        this.m_workspotPatrolDest[index] = dest;
        this.m_workspotPatrolUntil[index] = this.Now() + 3.0;
    }

    // Returns whether a valid patrol point was found and the walk was actually started - false means the
    // caller should fall back to a regular pose instead (user's call: no point stalling on an empty patrol
    // slot just because this one spot has no legal destination nearby).
    private func StartGuardPatrol(index: Int32, actor: ref<GameObject>) -> Bool {
        let puppet: ref<NPCPuppet> = actor as NPCPuppet;
        if !IsDefined(puppet) {
            return false;
        }
        let origin: Vector4 = actor.GetWorldPosition();
        let now: Float = this.Now();
        let dest: Vector4 = origin;
        let found: Bool = false;
        let tries: Int32 = 0;
        while tries < 8 {
            let raw: Vector4 = origin + actor.GetWorldForward() * RandRangeF(5.0, 10.0);
            raw = Vector4.RotateAxis(raw - origin, new Vector4(0.0, 0.0, 1.0, 0.0), RandRangeF(0.0, 2.0 * Pi())) + origin;
            let candidate: Vector4 = this.SnapPoseSpot(raw, actor);
            // Same bad-snap check as SpawnPoseAnchor's gate (confirmed in game 2026-11-27: guards walking
            // into walls during patrol) - FindPointInBoxForCharacter can return the nearest navmesh point
            // anywhere when nothing legal exists near the candidate, which can land on a different
            // floor/level or across an obstacle. Height tolerance is a bit looser than the pose anchor's (a
            // patrol target 5-10m away can legitimately be on a short flight of stairs/a curb, unlike a
            // stationary pose 1.5m from the actor) but still small - a real patrol route has some
            // verticality, not a huge amount, so 3m+ still means a different floor/level, not stairs.
            // A candidate that fails this is never used, even as a last resort - better to skip the patrol
            // entirely (fallback below) than knowingly walk a guard into a wall or off a ledge.
            // Capped against the guard's "home" post (captured once at enrollment), not just its current
            // position - without this, each patrol only had to clear 5m from wherever the guard currently
            // stood, so repeated patrols had nothing pulling them back and could random-walk further and
            // further from their actual post over time.
            let home: Vector4 = index < ArraySize(this.m_workspotHomePos) ? this.m_workspotHomePos[index] : origin;
            let withinHome: Bool = Vector4.IsZero(home) || Vector4.Distance2D(candidate, home) <= 15.0;
            // Same real collision check as SpawnPoseAnchor's gate - a patrol destination can pass the
            // height/distance/home checks above while still sitting inside a wall (small drift, same floor,
            // still blocked), which none of those actually test for.
            // HasNavPath (2026-11-27, confirmed real via NightCityAllies RoamBehavior.reds) closes a
            // different gap: a destination can be clear on its own and still be unreachable (across a gap,
            // behind something the straight-line checks above don't cross) - this actually verifies the
            // navmesh connects the two points, not just that each point individually looks fine.
            let validSnap: Bool = AbsF(candidate.Z - origin.Z) <= 1.5 && Vector4.Distance2D(candidate, raw) <= 3.0 && withinHome && !this.IsPointBlocked(candidate) && this.HasNavPath(actor, origin, candidate);
            if validSnap && Vector4.Distance2D(candidate, origin) >= 5.0 {
                let clear: Bool = true;
                let j: Int32 = 0;
                while j < ArraySize(this.m_workspotGuardIDs) {
                    if j != index && now < this.m_workspotPatrolUntil[j] && Vector4.Distance2D(candidate, this.m_workspotPatrolDest[j]) < 5.0 {
                        clear = false;
                    }
                    j += 1;
                }
                dest = candidate;
                found = true;
                if clear {
                    tries = 8;
                }
            }
            tries += 1;
        }
        if !found {
            GRLog("Prueba de workspot: patrulla sin punto valido tras 8 intentos, se usa una pose en su lugar");
            return false;
        }
        // Confirmed in game 2026-11-27 (user: "i still dont think its removing unused workspots when
        // done") - SpawnPoseAnchor only ever deletes a guard's previous anchor right before creating its
        // OWN next one, but this patrol branch never calls SpawnPoseAnchor at all. A guard that was posed,
        // then rolls into patrol on its next cycle, left that anchor (and its WorkspotResourceComponent)
        // parked in the world with nothing ever cleaning it up until the guard happened to get posed again
        // or the whole test was despawned. Delete it here too, on the success path only - a failed patrol
        // falls through to the caller's own pose pick, which still goes through SpawnPoseAnchor's own
        // delete-then-create.
        if index < ArraySize(this.m_workspotCurrentAnchorID) && EntityID.IsDefined(this.m_workspotCurrentAnchorID[index]) {
            GameInstance.GetDynamicEntitySystem().DeleteEntity(this.m_workspotCurrentAnchorID[index]);
            this.EraseWorkspotRecord(this.m_workspotCurrentAnchorID[index]);
            let noAnchor: EntityID;
            this.m_workspotCurrentAnchorID[index] = noAnchor;
        }
        this.m_workspotMoveCmd[index] = this.WorkspotMoveTo(puppet, dest, 1.0);
        this.m_workspotYieldPaused[index] = false;
        this.m_workspotPatrolDest[index] = dest;
        this.m_workspotPatrolUntil[index] = now + RandRangeF(15.0, 30.0);
        return true;
    }

    // A calmed stronghold guard (TickGuards, after the 10 s look-around) is walked home and re-posed by the pose
    // loop: clear its grace window so the loop acts on the next tick. A guard that spawned mid-fight was never
    // enrolled (SpawnAt skips enrolling while the squad is in combat), so enroll it now with its post as home.
    private func HandHomeToPoseLoop(i: Int32, npc: ref<ScriptedPuppet>) {
        let id: EntityID = npc.GetEntityID();
        let w: Int32 = 0;
        while w < ArraySize(this.m_workspotGuardIDs) {
            if this.m_workspotGuardIDs[w] == id {
                this.m_workspotDistractedUntil[w] = this.Now();
                this.m_workspotPatrolUntil[w] = 0.0;
                return;
            }
            w += 1;
        }
        this.EnrollWorkspotGuard(id, TDBID.ToStringDEBUG(npc.GetRecordID()), this.m_spawnPositions[i]);
        GRLog("Guarida: " + this.GuardLabel(i, npc) + " entra al sistema de poses al calmarse (aparecio en combate)");
    }

    // 2026-12-01 (RedFalcon: "can we look for a new home?"): rings 2/4/6/8 m around the unreachable post, 8 directions
    // each; a spot needs walkable floor, height within 3 m of the post, IsClearSpot, and a walkable path from where
    // the guard stands now. Closest ring wins. Empty vector if nothing passes.
    private func FindNewHome(actor: ref<GameObject>, home: Vector4) -> Vector4 {
        let gi: GameInstance = this.GetGameInstance();
        let nav: ref<NavigationSystem> = GameInstance.GetNavigationSystem(gi);
        let from: Vector4 = actor.GetWorldPosition();
        let rings: array<Float> = [2.0, 4.0, 6.0, 8.0];
        let base: Float = RandRangeF(0.0, 2.0 * Pi());
        for radius in rings {
            let k: Int32 = 0;
            while k < 8 {
                let angle: Float = base + 2.0 * Pi() * Cast<Float>(k) / 8.0;
                let raw: Vector4 = home + new Vector4(CosF(angle) * radius, SinF(angle) * radius, 1.0, 0.0);
                let pos: Vector4 = nav.GetNearestNavmeshPointBelowOnlyHumanNavmesh(raw, 2.0, 5);
                if !Vector4.IsZero(pos) && AbsF(pos.Z - home.Z) <= 3.0 && this.IsClearSpot(pos) {
                    let path: ref<NavigationPath> = nav.CalculatePathOnlyHumanNavmesh(from, pos, NavGenAgentSize.Human, 1.0);
                    if IsDefined(path) && ArraySize(path.path) >= 2 && Vector4.Distance(path.path[ArraySize(path.path) - 1], pos) < 1.0 {
                        return pos;
                    }
                }
                k += 1;
            }
        }
        return Vector4.EmptyVector();
    }

    private func FindWorkspotIndex(id: EntityID) -> Int32 {
        let i: Int32 = 0;
        while i < ArraySize(this.m_workspotAnchorIDs) {
            if Equals(this.m_workspotAnchorIDs[i], id) {
                return i;
            }
            i += 1;
        }
        return -1;
    }

    // Confirmed in game 2026-11-27 (user: "there were still 45 test anchors after i despawned", "immediately
    // after spawning in and letting them get their first pose it was at 17") - m_workspotAnchorIDs (and its
    // three parallel arrays below) only ever grew via ArrayPush in SpawnPoseAnchor, with nothing ever
    // erasing the old slot when an anchor got deleted-and-replaced (the anchor-leak fixes only ever deleted
    // the actual game-world entity, never this bookkeeping record) - only a full ArrayClear on despawn. So
    // the count DespawnWorkspotTest reported was "every anchor ever created this run" (17 guards, each
    // re-posed repeatedly over time -> 45), not "anchors currently alive" - no actual leak of the reported
    // size, but a real, misleading bug in what this array (and the linear search above) was carrying
    // forever. Called wherever an anchor is deleted-and-replaced so these arrays stay bounded to the number
    // of anchors actually alive right now.
    private func EraseWorkspotRecord(id: EntityID) {
        let idx: Int32 = this.FindWorkspotIndex(id);
        if idx >= 0 {
            ArrayErase(this.m_workspotAnchorIDs, idx);
            ArrayErase(this.m_workspotActorIDs, idx);
            ArrayErase(this.m_workspotPosePaths, idx);
            ArrayErase(this.m_workspotAnchorPos, idx);
        }
    }

    // Attaches the anchor's pose as soon as it exists. n"gr_spot" is our own component name, not one from a resource.
    // Runs on a worker thread (2026-12-22, thread ids in gamelog.log): only reads m_poseJob, never the arrays.
    private cb func OnWorkspotTestInit(event: ref<EntityLifecycleEvent>) {
        let entity: ref<Entity> = event.GetEntity();
        let job: ref<GRPoseJob> = this.m_poseJob;
        if !IsDefined(entity) || !IsDefined(job) {
            return;
        }
        // The id isn't known yet if this runs before CreateEntity has returned; then it can only be this job's anchor.
        if EntityID.IsDefined(job.id) && !Equals(job.id, entity.GetEntityID()) {
            return;
        }
        let comp: ref<WorkspotResourceComponent> = new WorkspotResourceComponent();
        comp.name = n"gr_spot";
        ResourceAsyncRef.SetPath(comp.workspotResource, job.pose);
        entity.AddComponent(comp);
        GRLog("Prueba de workspot: componente de pose anadido al ancla " + EntityID.ToDebugString(entity.GetEntityID()));
    }

    // The last anchor is still being created. One that never spawns stops blocking the others after 10 s.
    private func PoseAnchorInFlight() -> Bool {
        let des: ref<DynamicEntitySystem> = GameInstance.GetDynamicEntitySystem();
        return IsDefined(this.m_poseJob) && EntityID.IsDefined(this.m_poseJob.id) && des.IsManaged(this.m_poseJob.id)
            && !des.IsSpawned(this.m_poseJob.id) && this.Now() - this.m_poseJob.at < 10.0;
    }

    // Polls queued anchors (SpawnPoseAnchor) each tick until the anchor has spawned and the device's own GetWorldPosition
    // actually matches where we spawned it (m_workspotAnchorPos), then plays the pose. Falls back to playing
    // anyway once the 2s give-up timer passes, so a genuinely stuck anchor doesn't hang forever.
    private func TickWorkspotPending() {
        let i: Int32 = ArraySize(this.m_workspotPendingIDs) - 1;
        while i >= 0 {
            let id: EntityID = this.m_workspotPendingIDs[i];
            let idx: Int32 = this.FindWorkspotIndex(id);
            let device: ref<GameObject> = GameInstance.GetDynamicEntitySystem().GetEntity(id) as GameObject;
            let actor: ref<GameObject> = idx >= 0 ? GameInstance.FindEntityByID(this.GetGameInstance(), this.m_workspotActorIDs[idx]) as GameObject : null;
            let giveUp: Bool = this.Now() >= this.m_workspotPendingGiveUp[i];
            if idx < 0 || !IsDefined(actor) || GRDetection.IsNeutralized(actor as ScriptedPuppet)
                || !GameInstance.GetDynamicEntitySystem().IsManaged(id) {
                ArrayErase(this.m_workspotPendingIDs, i);
                ArrayErase(this.m_workspotPendingGiveUp, i);
            } else if !IsDefined(device) || !GameInstance.GetDynamicEntitySystem().IsSpawned(id) {
                // Not in the world yet: the 2 s give-up only counts from when it is.
                this.m_workspotPendingGiveUp[i] = this.Now() + 2.0;
            } else if GameInstance.GetWorkspotSystem(this.GetGameInstance()).IsActorInWorkspot(actor) {
                // 2026-11-30 (real crash, confirmed from gamelog.log: as V walked toward the stronghold,
                // 22 anchors re-initialized within 3s - streaming reloads, not new anchors - and every one
                // re-ran PlayInDeviceSimple on a guard that was ALREADY posed, right before the crash).
                // Anchors are now alwaysSpawned (see SpawnPoseAnchor) so this shouldn't happen anymore;
                // safety net in case one still re-fires: never re-play into an already-posed actor.
                GRLog("Prueba de workspot: ancla " + IntToString(idx) + " recargada con el actor ya posado, no se repite la pose");
                ArrayErase(this.m_workspotPendingIDs, i);
                ArrayErase(this.m_workspotPendingGiveUp, i);
            } else {
                // Matches the real pattern from the shipped mod "Crowd Gangers" (Population/Teams.reds,
                // Settle()/BeginSettle()) as closely as our structure allows, found 2026-11-27 after their
                // approach turned out to differ from ours in a way our own diagnostic data couldn't have
                // caught: they check the ACTOR's own real distance to the target spot before posing
                // (Vector4.Distance2D(npc.GetWorldPosition(), team.slots[k])), not whether the anchor/
                // device entity itself exists yet - our old check compared the device's position against
                // the position we ourselves recorded when spawning it, which is trivially true immediately
                // and never actually verified the actor had arrived. They also scale slideTime by that
                // remaining distance (dist > 0.6 ? 0.8 : 0.5 in their code, matched exactly here) rather
                // than a fixed 0.8 always, and they use PlayAtResourcePosition, not
                // DontPlayAtResourcePosition - two confirmed-real, independently-shipped mods (this one and
                // the earlier SONC reference) both use PlayAtResourcePosition, so reverting back to it.
                let dist: Float = Vector4.Distance2D(actor.GetWorldPosition(), this.m_workspotAnchorPos[idx]);
                let ready: Bool = dist < 1.3;
                if ready || giveUp {
                    // Real, confirmed-working pattern found 2026-11-27 in NightCityAllies
                    // (Animation/AnimationHandle.reds TryBind()) - a companion mod that poses its own
                    // custom-spawned NPCs at arbitrary locations, the closest real analogue to what we're
                    // doing of anything found this session. Two things we had backwards:
                    // 1. WorkspotSlidingBehaviour.SlideActorAndRotateDevice - a third enum value neither the
                    //    decompiled dump nor either prior shipped-mod reference used. NCA picks it whenever
                    //    there's a specific named target anim to jump to afterward, PlayAtResourcePosition
                    //    only for the unnamed/default case - matched exactly here.
                    // 2. The follow-up SendJumpToAnimEnt call uses instant: FALSE, not true. Every earlier
                    //    attempt this session used instant=true on the theory that "instant" meant "skip the
                    //    ugly transition" - backwards. NCA's working implementation deliberately lets the
                    //    jump be non-instant so the engine can play its own proper curated transition clip
                    //    into the named target (the "stand__2h_on_sides__ow__01__to__stand__X__turn0__01"
                    //    style clips confirmed earlier in mastergen.json), instead of forcing an abrupt snap
                    //    that bypasses that transition entirely. slideTime dropped to 0.0 (NCA's own value)
                    //    since PlayInDeviceSimple's own entry no longer needs to cover any real distance -
                    //    SendJumpToAnimEnt is what carries the actual pose-to-pose transition now.
                    let hasNamedTarget: Bool = Equals(this.m_workspotPosePaths[idx], r"base/workspots/common/ground/generic__stand_ground_cigarette__smoke__01.workspot")
                        || Equals(this.m_workspotPosePaths[idx], r"base/workspots/common/ground/generic__stand_ground_arms_crossed__stand_around__02.workspot");
                    let sliding: WorkspotSlidingBehaviour = hasNamedTarget
                        ? WorkspotSlidingBehaviour.SlideActorAndRotateDevice
                        : WorkspotSlidingBehaviour.PlayAtResourcePosition;
                    GameInstance.GetWorkspotSystem(this.GetGameInstance()).PlayInDeviceSimple(device, actor, false, n"gr_spot", n"", n"", 0.0, sliding);
                    if Equals(this.m_workspotPosePaths[idx], r"base/workspots/common/ground/generic__stand_ground_cigarette__smoke__01.workspot") {
                        GameInstance.GetWorkspotSystem(this.GetGameInstance()).SendJumpToAnimEnt(actor, n"stand__rh_cigarette__ow__01", false);
                    } else if Equals(this.m_workspotPosePaths[idx], r"base/workspots/common/ground/generic__stand_ground_arms_crossed__stand_around__02.workspot") {
                        GameInstance.GetWorkspotSystem(this.GetGameInstance()).SendJumpToAnimEnt(actor, n"stand__arms_crossed_front__ow__01", false);
                    }
                    GRLog("Prueba de workspot: PlayInDeviceSimple llamado para indice " + IntToString(idx) + " (listo=" + ToString(ready) + " agotado=" + ToString(giveUp) + " dist=" + FloatToStringPrec(dist, 2) + ")");
                    ArrayPush(this.m_workspotVerifyActorIDs, this.m_workspotActorIDs[idx]);
                    ArrayPush(this.m_workspotVerifyAnchorPos, this.m_workspotAnchorPos[idx]);
                    ArrayPush(this.m_workspotVerifyAt, this.Now() + 1.0);
                    ArrayErase(this.m_workspotPendingIDs, i);
                    ArrayErase(this.m_workspotPendingGiveUp, i);
                }
            }
            i -= 1;
        }
    }

    // Diagnostic only, 2026-11-27: one second after each successful PlayInDeviceSimple call, logs how far
    // (if at all) the actor's real position has drifted from the anchor - direct measurement instead of
    // theory. Extended same day to also log XY drift and whether the actor's FINAL resting spot is itself
    // blocked (IsPointBlocked) - user reported guards "sliding around" into walls despite the anchor point
    // itself passing the collision check, which points at PlayInDeviceSimple's own slideTime (0.8s) carrying
    // the actor from the anchor to the pose's baked slot position, a point we never separately validate.
    private func TickWorkspotVerify() {
        let now: Float = this.Now();
        let i: Int32 = ArraySize(this.m_workspotVerifyActorIDs) - 1;
        while i >= 0 {
            if now >= this.m_workspotVerifyAt[i] {
                let actor: ref<GameObject> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_workspotVerifyActorIDs[i]) as GameObject;
                if IsDefined(actor) {
                    let finalPos: Vector4 = actor.GetWorldPosition();
                    let anchor: Vector4 = this.m_workspotVerifyAnchorPos[i];
                    let posed: Bool = GameInstance.GetWorkspotSystem(this.GetGameInstance()).IsActorInWorkspot(actor);
                    let blocked: Bool = this.IsPointBlocked(finalPos);
                    GRLog("Prueba de workspot VERIFY: posado=" + ToString(posed) + " bloqueado=" + ToString(blocked)
                        + " actorZ=" + FloatToStringPrec(finalPos.Z, 2) + " anclaZ=" + FloatToStringPrec(anchor.Z, 2)
                        + " deltaZ=" + FloatToStringPrec(finalPos.Z - anchor.Z, 2) + " deltaXY=" + FloatToStringPrec(Vector4.Distance2D(finalPos, anchor), 2));
                }
                ArrayErase(this.m_workspotVerifyActorIDs, i);
                ArrayErase(this.m_workspotVerifyAnchorPos, i);
                ArrayErase(this.m_workspotVerifyAt, i);
            }
            i -= 1;
        }
    }

    // Snaps a raw candidate point onto the real navmesh near that actor before anchoring a pose there -
    // without this, the anchor can land inside a wall/object (observed in game) since it's just offset
    // from the actor's own position/facing with no collision awareness. Confirmed real pattern/signature
    // from the same shipped mod (SONC_AmbientPoses.Snap).
    private func SnapPoseSpot(raw: Vector4, who: ref<GameObject>) -> Vector4 {
        let res = GameInstance.GetAINavigationSystem(this.GetGameInstance()).FindPointInBoxForCharacter(raw, new Vector4(1.0, 1.0, 2.0, 1.0), who);
        if !Equals(res.status, worldNavigationRequestStatus.OK) {
            return raw;
        }
        // Z taken from the nav query's own result, not the input - confirmed against SONC_AmbientPoses.Snap
        // (the same shipped mod this whole anchor pattern is based on), which does the same. An earlier guess
        // that the input Z was safer (reasoning a stationary anchor can't self-correct like a walked-to point)
        // turned out to be backwards and was part of why every pose floated.
        let snapped: Vector4 = res.point;
        snapped.W = 1.0;
        return snapped;
    }

    // Real engine collision check, confirmed against vanilla's own SpatialQueriesHelper.HasSpaceInFront
    // (same system/collision group) - height/distance gates alone (SpawnPoseAnchor, StartGuardPatrol) can
    // pass while the point still sits inside a wall, since neither actually tests for an obstruction, only
    // how far the point drifted from where we meant it to land. Confirmed in game 2026-11-27: guards still
    // ending up "inside walls" on the right floor/level, which the height gate can't catch at all and the
    // distance gate missed too (small drift, still inside geometry) - this tests for the obstruction itself.
    private func IsPointBlocked(pos: Vector4) -> Bool {
        let boxDims: Vector4 = new Vector4(0.4, 0.4, 0.45, 0.0);
        let queryPos: Vector4 = pos;
        queryPos.Z += boxDims.Z + 0.1;
        let euler: EulerAngles;
        let trace: TraceResult;
        return GameInstance.GetSpatialQueriesSystem(this.GetGameInstance()).Overlap(boxDims, queryPos, euler, n"Static", trace);
    }

    // 2026-12-21 (RedFalcon: "log when it runs the rule ... so we know which were caught and moved"): always to
    // gamelog.log (GRLog) and, when the on-screen debug log is on (Spawner category), to the live panel too.
    private func WallLog(msg: String) {
        GRLog(msg);
        let settings: ref<GRSettings> = GRSettings.Get(this.GetGameInstance());
        if IsDefined(settings) && (settings.debugOnScreen || settings.eventLog) && GRDebugOnScreenCategoryEnabled(settings, "Spawner") {
            let hud: ref<GRHud> = GRHud.Get(this.GetGameInstance());
            if IsDefined(hud) {
                hud.PushDebugLine(msg);
            }
        }
    }

    private func XYZ(p: Vector4) -> String {
        return FloatToStringPrec(p.X, 1) + ", " + FloatToStringPrec(p.Y, 1) + ", " + FloatToStringPrec(p.Z, 1);
    }

    // 2026-12-21 (RedFalcon: a boss behind a dumpster ended up inside the building; "we fixed the backward walk, but that
    // means that sometimes the walk forward instead"): the anchor copied the guard's facing, and guards spawn facing away
    // from the centre - at the edge, into a wall - so a pose's forward step could carry them through it. The anchor now
    // faces the first of 8 directions (current first, then +-45, +-90, +-135, 180 deg) with 1.5 m clear at knee and
    // chest height; if none is, the most open one.
    private func OpenFacing(pos: Vector4, actor: ref<GameObject>) -> Quaternion {
        let fwd: Vector4 = actor.GetWorldForward();
        fwd.Z = 0.0;
        if Vector4.Length(fwd) < 0.01 {
            return actor.GetWorldOrientation();
        }
        fwd = Vector4.Normalize(fwd);
        let offsets: array<Float> = [0.0, 0.785, -0.785, 1.571, -1.571, 2.356, -2.356, 3.1416];
        let bestClear: Float = -1.0;
        let bestDir: Vector4 = fwd;
        let bestOffset: Float = 0.0;
        let firstClear: Float = 0.0;
        let k: Int32 = 0;
        while k < ArraySize(offsets) {
            let a: Float = offsets[k];
            let dir: Vector4 = new Vector4(fwd.X * CosF(a) - fwd.Y * SinF(a), fwd.X * SinF(a) + fwd.Y * CosF(a), 0.0, 0.0);
            let clear: Float = this.Clearance(pos, dir, 1.5);
            if k == 0 {
                firstClear = clear;
            }
            if clear >= 1.5 {
                if k == 0 {
                    return actor.GetWorldOrientation();
                }
                this.WallLog("Pose: " + EntityID.ToDebugString(actor.GetEntityID()) + " miraba a una pared a " + FloatToStringPrec(firstClear, 2)
                    + " m, el ancla se gira " + IntToString(Cast<Int32>(a * 57.3)) + " grados (en " + this.XYZ(pos) + ")");
                return EulerAngles.ToQuat(Vector4.ToRotation(dir));
            }
            if clear > bestClear {
                bestClear = clear;
                bestDir = dir;
                bestOffset = a;
            }
            k += 1;
        }
        this.WallLog("Pose: " + EntityID.ToDebugString(actor.GetEntityID()) + " sin 1,5 m libres en ninguna direccion, el ancla mira al lado mas abierto ("
            + FloatToStringPrec(bestClear, 2) + " m, " + IntToString(Cast<Int32>(bestOffset * 57.3)) + " grados, en " + this.XYZ(pos) + ")");
        return EulerAngles.ToQuat(Vector4.ToRotation(bestDir));
    }

    // Free distance (up to maxDist) along dir from pos, the shorter of knee (0.4 m) and chest (1.2 m) height.
    private func Clearance(pos: Vector4, dir: Vector4, maxDist: Float) -> Float {
        let spatial: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
        let heights: array<Float> = [0.4, 1.2];
        let best: Float = maxDist;
        for h in heights {
            let from: Vector4 = pos + new Vector4(0.0, 0.0, h, 0.0);
            let hit: TraceResult;
            if spatial.SyncRaycastByCollisionGroup(from, from + dir * maxDist, n"Static", hit, true, false) {
                let dx: Float = hit.position.X - from.X;
                let dy: Float = hit.position.Y - from.Y;
                let d: Float = SqrtF(dx * dx + dy * dy);
                if d < best {
                    best = d;
                }
            }
        }
        return best;
    }

    // Spawns one invisible anchor for one actor with one pose, appending to the three parallel arrays
    // above. Shared by the initial batch (TestWorkspotNearPlayer) and the re-pose loop (TickWorkspotLoop).
    private func SpawnPoseAnchor(index: Int32, actor: ref<GameObject>, actorID: EntityID, pose: ResRef) -> Bool {
        let des: ref<DynamicEntitySystem> = GameInstance.GetDynamicEntitySystem();
        if !IsDefined(des) || !des.IsReady() || this.PoseAnchorInFlight() {
            return false;
        }
        if index < ArraySize(this.m_workspotCurrentAnchorID) && EntityID.IsDefined(this.m_workspotCurrentAnchorID[index]) {
            des.DeleteEntity(this.m_workspotCurrentAnchorID[index]);
            this.EraseWorkspotRecord(this.m_workspotCurrentAnchorID[index]);
        }
        // Back to zero offset (2026-11-27) - tried 0.4m then 1.0m on the theory that the backward settle
        // and the forward step to reach the anchor would net out, but confirmed in game the backward
        // amount is a FIXED distance completely independent of anchor placement (identical at 0.4m and
        // 1.0m) - it's baked into the pose entry animation's own root motion, not something our offset
        // can cancel or compensate for. Increasing the offset only added more total travel on top of that
        // fixed backward amount, which is what put a guard into a wall at 1.0m (that extra forward travel
        // isn't covered by SpawnPoseAnchor's path raycast either - that only checks the straight line to
        // the anchor, not whatever path the animation's own baked root motion actually takes). No
        // component flag exists to suppress a clip's own root motion (WorkspotResourceComponent only
        // exposes shouldCrouch) - see TickWorkspotPending for the real "skip to a specific anim/tag
        // instantly" native functions being investigated as the actual fix instead.
        // 2026-12-22: the anchor goes exactly where the actor stands. That is what every pose already did: the old
        // height check read .Z straight off GetWorldPosition(), which gives 0, so it rejected every navmesh spot
        // (431 of 431 in one log). Reading it properly would accept them, and they sit 0.2-0.5 m above the floor.
        let pos: Vector4 = actor.GetWorldPosition();
        pos.W = 1.0;
        let spec: ref<DynamicEntitySpec> = new DynamicEntitySpec();
        spec.templatePath = r"base/quest/minor_quests/mq061/entities/mq061_empty_entity.ent";
        spec.position = pos;
        spec.orientation = this.OpenFacing(pos, actor);
        spec.persistState = false;
        spec.persistSpawn = false;
        // 2026-11-30 (real crash, three times, all as V moved toward the stronghold - gamelog.log showed
        // nearly every anchor slot re-initializing at once with only ~2 real re-pose requests behind it):
        // with alwaysSpawned=false the engine streams these anchors out and back in with V's distance, and
        // every stream-in re-ran Entity/Initialize (AddComponent) and Spawned (PlayInDeviceSimple) for the
        // whole roster in the same second. Likely also behind guards silently falling out of long-held poses
        // (anchor streamed out from under them). We already delete every anchor ourselves on re-pose,
        // release and despawn, so keeping them always spawned doesn't leak.
        spec.alwaysSpawned = true;
        spec.spawnInView = true;
        spec.active = true;
        ArrayPush(spec.tags, n"GRWorkspotTest");
        let job: ref<GRPoseJob> = new GRPoseJob();
        job.pose = pose;
        job.at = this.Now();
        this.m_poseJob = job;
        let id: EntityID = des.CreateEntity(spec);
        if !EntityID.IsDefined(id) {
            return false;
        }
        job.id = id;
        ArrayPush(this.m_workspotPendingIDs, id);
        ArrayPush(this.m_workspotPendingGiveUp, this.Now() + 2.0);
        ArrayPush(this.m_workspotAnchorIDs, id);
        ArrayPush(this.m_workspotActorIDs, actorID);
        ArrayPush(this.m_workspotPosePaths, pose);
        ArrayPush(this.m_workspotAnchorPos, pos);
        if index < ArraySize(this.m_workspotCurrentAnchorID) {
            this.m_workspotCurrentAnchorID[index] = id;
        }
        return true;
    }

    // Proof-of-concept only: spawn a preview guard first (SpawnGuardPreview), then call this to enroll
    // every currently-spawned preview guard in the re-posing loop (TickWorkspotLoop, called from Tick()
    // below) - each gets a pose/patrol assignment (AssignWorkspotActivity) immediately, then a fresh one
    // the instant it's neither posed nor patrolling anymore, indefinitely for as long as the loop stays
    // on - no fixed cooldown gating that, unlike an earlier version, which left a visible gap where guards
    // fell back to searching for V between poses (no Community/crowd membership to land in instead - see
    // NOTES.md for why).
    public func TestWorkspotNearPlayer() -> String {
        if ArraySize(this.m_previewIDs) == 0 {
            return "spawn a guard preview first";
        }
        this.DespawnWorkspotTest();
        let i: Int32 = 0;
        let noHome: Vector4;
        while i < ArraySize(this.m_previewIDs) {
            this.EnrollWorkspotGuard(this.m_previewIDs[i], this.m_previewRecords[i], noHome);
            i += 1;
        }
        return "enrolled " + IntToString(ArraySize(this.m_workspotGuardIDs)) + " guard(s) in the re-pose loop";
    }

    // Generalized 2026-11-27 ("lets loop it into the real stronghold/bounty code") from what used to be
    // TestWorkspotNearPlayer's own enrollment loop, so a real stronghold guard (SpawnAt, gated to
    // m_strongholdMode - see there) goes through the exact same re-posing loop as a debug preview guard,
    // minus the AIA_Friendly override those get (see SpawnPreviewAt/OnPreviewEntityEvent) - a real guard
    // keeps whatever attitude the real spawn path already sets. Sets m_workspotLoopOn so Tick() actually
    // runs TickWorkspotLoop/TickWorkspotYield for whoever's enrolled, debug or real.
    // 2026-11-30 (real bug, found via the new "vuelve a posar" diagnostic log itself: every single
    // homeDist came back ~1900m+ - roughly the real guard's distance from world origin) - the real
    // spawn-site call (FillPosts, below) enrolls a guard immediately after des.CreateEntity(spec), but
    // dynamic entity creation is ASYNC (this same file's own TickWorkspotPending/Verify machinery exists
    // specifically because an entity isn't resolvable via FindEntityByID right after CreateEntity
    // returns an ID - it streams in over later ticks). FindEntityByID here was therefore reliably
    // returning undefined at enrollment time for every real stronghold guard, silently pushing a zero
    // Vector4 into m_workspotHomePos forever - invisible until just now because the only other consumer
    // (StartGuardPatrol's withinHome check) treats Vector4.IsZero(home) as "always within home" rather
    // than failing, masking it completely. homePos lets the caller hand over the ALREADY-KNOWN intended
    // position (FillPosts already has it as `position`, the exact same value m_spawnPositions stores) -
    // falls back to the old FindEntityByID resolve only when the caller doesn't have one on hand (the
    // debug preview call site, where the actor is already fully spawned and resolvable).
    private func EnrollWorkspotGuard(id: EntityID, record: String, homePos: Vector4) {
        ArrayPush(this.m_workspotGuardIDs, id);
        ArrayPush(this.m_workspotGuardRecords, record);
        ArrayPush(this.m_workspotPatrolUntil, 0.0);
        let none: Vector4;
        ArrayPush(this.m_workspotPatrolDest, none);
        ArrayPush(this.m_workspotSettled, false);
        let resolvedHome: Vector4 = homePos;
        if Vector4.IsZero(resolvedHome) {
            let actor: ref<GameObject> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as GameObject;
            resolvedHome = IsDefined(actor) ? actor.GetWorldPosition() : none;
        }
        ArrayPush(this.m_workspotHomePos, resolvedHome);
        let noCmd: ref<AIMoveToCommand>;
        ArrayPush(this.m_workspotMoveCmd, noCmd);
        ArrayPush(this.m_workspotYieldPaused, false);
        let noAnchor: EntityID;
        ArrayPush(this.m_workspotCurrentAnchorID, noAnchor);
        ArrayPush(this.m_workspotYieldSince, 0.0);
        ArrayPush(this.m_workspotPoseAttempts, 0);
        ArrayPush(this.m_workspotGaveUp, false);
        ArrayPush(this.m_workspotPoseStableSince, 0.0);
        ArrayPush(this.m_workspotDistractedUntil, 0.0);
        ArrayPush(this.m_workspotRetryAt, 0.0);
        ArrayPush(this.m_workspotSilentDrops, 0);
        ArrayPush(this.m_workspotInvest, new GRDeviceInvestigation());
        ArrayPush(this.m_workspotParked, false);
        ArrayPush(this.m_workspotReactSince, 0.0);
        ArrayPush(this.m_workspotAlertMuteUntil, 0.0);
        ArrayPush(this.m_workspotHomeWalks, 0);
        ArrayPush(this.m_workspotFastExitAt, 0.0);
        this.m_workspotLoopOn = true;
    }

    // Drops a guard out of the re-pose loop entirely - its own anchor deleted and pruned from the
    // bookkeeping arrays (EraseWorkspotRecord, see "45 test anchors" fix above), every m_workspot*[i]
    // array erased at the same index. Called from TickWorkspotLoop whenever the actor is no longer
    // resolvable (dead/despawned/neutralized) - a real guard can vanish mid-encounter in ways a debug
    // preview guard never did (killed, encounter ended, V walked far enough away), so this loop can no
    // longer assume every enrolled id stays valid forever like the preview-only version could.
    // 2026-12-23 (player report + RedFalcon: headshots and quickhacks on a posed guard waited for the animation to end):
    // StopInDevice lets the current clip play out (debug_onscreen.log: 85% of 1,280 releases were still posed a second
    // later, up to 32 s). Called from the hit, death and status effect hooks, so it doesn't wait for the 1 s tick.
    public func BreakPoseNow(npc: ref<NPCPuppet>, why: String) -> Void {
        if !IsDefined(npc) || ArraySize(this.m_workspotGuardIDs) == 0 {
            return;
        }
        let id: EntityID = npc.GetEntityID();
        let i: Int32 = 0;
        while i < ArraySize(this.m_workspotGuardIDs) {
            if this.m_workspotGuardIDs[i] == id {
                this.LeavePoseFast(i, npc, why);
                // A hack like Sonic Shock can leave the guard calm: no new pose while it lasts.
                this.m_workspotDistractedUntil[i] = MaxF(this.m_workspotDistractedUntil[i], this.Now() + 10.0 + RandRangeF(0.0, 4.0));
                this.m_workspotPoseStableSince[i] = 0.0;
                return;
            }
            i += 1;
        }
    }

    // 2026-12-23 (RedFalcon: a Cyberpsychosis target took ~5 s to fight; "should happen on any member so it affects the
    // ambushes, etc as well"): vanilla's MadnessEffector already hands the target its squadmates as threats
    // (AIActionHelper.TargetAllSquadMembers; the log shows 17 of 17 guards in its squad), but nothing tells the others,
    // who stayed in their poses until attacked. Here every spawn of the encounter within 25 m gets the target as a threat
    // and leaves its pose; the target's own threats are repeated in case a crew has no squad. V is never added.
    public func OnCyberpsychosis(npc: ref<NPCPuppet>) -> Void {
        let gi: GameInstance = this.GetGameInstance();
        if !IsDefined(npc) || this.IndexOf(npc.GetEntityID()) < 0 || !ScriptedPuppet.IsActive(npc)
            || VehicleComponent.IsMountedToVehicle(gi, npc) {
            return;
        }
        let id: EntityID = npc.GetEntityID();
        let now: Float = this.Now();
        // One cast can apply several effects.
        if Equals(this.m_psychosisID, id) && now >= this.m_psychosisAt && now - this.m_psychosisAt < 3.0 {
            return;
        }
        this.m_psychosisID = id;
        this.m_psychosisAt = now;
        let squad: array<wref<Entity>>;
        AISquadHelper.GetSquadmates(npc, squad);
        let det: ref<GRDetection> = GRDetection.Get(gi);
        let tracker: ref<TargetTrackerComponent> = npc.GetTargetTrackerComponent();
        let agent: ref<AttitudeAgent> = npc.GetAttitudeAgent();
        let count: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let mate: ref<NPCPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[i]) as NPCPuppet;
            if IsDefined(mate) && mate != npc && ScriptedPuppet.IsActive(mate) && !VehicleComponent.IsMountedToVehicle(gi, mate)
                && !(IsDefined(det) && det.IsRunningAway(this.m_entityIDs[i]))
                && Vector4.Distance(npc.GetWorldPosition(), mate.GetWorldPosition()) <= 25.0 {
                let mateAgent: ref<AttitudeAgent> = mate.GetAttitudeAgent();
                if IsDefined(agent) && IsDefined(mateAgent) {
                    agent.SetAttitudeTowards(mateAgent, EAIAttitude.AIA_Hostile);
                    mateAgent.SetAttitudeTowards(agent, EAIAttitude.AIA_Hostile);
                }
                if IsDefined(tracker) {
                    tracker.AddThreat(mate, true, mate.GetWorldPosition(), 1.0, -1.0, false);
                }
                this.BreakPoseNow(mate, "psicosis cerca");
                let mateTracker: ref<TargetTrackerComponent> = mate.GetTargetTrackerComponent();
                if IsDefined(mateTracker) {
                    mateTracker.AddThreat(npc, true, npc.GetWorldPosition(), 1.0, -1.0, false);
                }
                StimBroadcasterComponent.SendStimDirectly(npc, gamedataStimType.CombatHit, mate);
                count += 1;
            }
            i += 1;
        }
        let line: String = "Ciberpsicosis: " + TDBID.ToStringDEBUG(npc.GetRecordID()) + " " + EntityID.ToDebugString(id)
            + " contra " + IntToString(count) + " de los nuestros a 25 m (escuadra del juego: " + IntToString(ArraySize(squad)) + ")";
        GRLog(line);
        GRPushDebugLine(gi, line, "Spawner");
    }

    // Alive: the game's fast exit, then a hard stop if the guard is still posed 0.5 s later. Down: hard stop + ragdoll,
    // because the game skips the fall animation for anyone it thinks is in a workspot. Takedowns and finishers are
    // workspots too and are left alone. Only touches array values, never sizes (the hooks can run at any time).
    private func LeavePoseFast(i: Int32, npc: ref<NPCPuppet>, why: String) -> Void {
        let ws: ref<WorkspotGameSystem> = GameInstance.GetWorkspotSystem(this.GetGameInstance());
        if !IsDefined(npc) || !ws.IsActorInWorkspot(npc) || npc.HasWorkspotTag(n"FinisherWorkspot")
            || StatusEffectSystem.ObjectHasStatusEffect(npc, t"WorkspotStatus.SyncAnimation")
            || StatusEffectSystem.ObjectHasStatusEffect(npc, t"BaseStatusEffect.Grappled") {
            return;
        }
        let now: Float = this.Now();
        let how: String = "";
        if GRDetection.IsNeutralized(npc) || StatusEffectSystem.ObjectHasStatusEffectWithTag(npc, n"SystemCollapse") {
            ws.StopNpcInWorkspot(npc);
            if !npc.IsRagdolling() && ScriptedPuppet.CanRagdoll(npc) {
                npc.QueueEvent(CreateForceRagdollEvent(n"GRPoseBreak"));
            }
            how = "caido: pose cortada";
        } else if this.m_workspotFastExitAt[i] <= 0.0 {
            this.m_workspotFastExitAt[i] = now;
            ws.SendFastExitSignal(npc, new Vector3(0.0, 0.0, 0.0), false, false, true, false);
            how = "salida rapida";
        } else if now - this.m_workspotFastExitAt[i] >= 0.5 {
            ws.StopNpcInWorkspot(npc);
            how = "seguia posado a los " + FloatToStringPrec(now - this.m_workspotFastExitAt[i], 1) + " s: pose cortada";
        }
        if StrLen(how) > 0 {
            let line: String = "Guarida: pose [" + why + "] " + how + " (" + TDBID.ToStringDEBUG(npc.GetRecordID()) + " "
                + EntityID.ToDebugString(npc.GetEntityID()) + ")";
            GRLog(line);
            GRPushDebugLine(this.GetGameInstance(), line, "Stronghold");
        }
    }

    private func UnenrollWorkspotGuard(i: Int32) {
        if i < 0 || i >= ArraySize(this.m_workspotGuardIDs) {
            return;
        }
        if EntityID.IsDefined(this.m_workspotCurrentAnchorID[i]) {
            GameInstance.GetDynamicEntitySystem().DeleteEntity(this.m_workspotCurrentAnchorID[i]);
            this.EraseWorkspotRecord(this.m_workspotCurrentAnchorID[i]);
        }
        ArrayErase(this.m_workspotGuardIDs, i);
        ArrayErase(this.m_workspotGuardRecords, i);
        ArrayErase(this.m_workspotPatrolUntil, i);
        ArrayErase(this.m_workspotPatrolDest, i);
        ArrayErase(this.m_workspotSettled, i);
        ArrayErase(this.m_workspotHomePos, i);
        ArrayErase(this.m_workspotMoveCmd, i);
        ArrayErase(this.m_workspotYieldPaused, i);
        ArrayErase(this.m_workspotCurrentAnchorID, i);
        ArrayErase(this.m_workspotYieldSince, i);
        ArrayErase(this.m_workspotPoseAttempts, i);
        ArrayErase(this.m_workspotGaveUp, i);
        ArrayErase(this.m_workspotPoseStableSince, i);
        ArrayErase(this.m_workspotDistractedUntil, i);
        ArrayErase(this.m_workspotRetryAt, i);
        ArrayErase(this.m_workspotSilentDrops, i);
        ArrayErase(this.m_workspotInvest, i);
        ArrayErase(this.m_workspotParked, i);
        ArrayErase(this.m_workspotReactSince, i);
        ArrayErase(this.m_workspotAlertMuteUntil, i);
        ArrayErase(this.m_workspotHomeWalks, i);
        ArrayErase(this.m_workspotFastExitAt, i);
    }

    // Called every Tick() while the loop is on. For each enrolled guard neither currently posed nor
    // currently patrolling, assigns a fresh activity right away (see AssignWorkspotActivity). Iterates
    // backward so UnenrollWorkspotGuard's ArrayErase calls don't skip/misalign the next index. Real guards
    // (2026-11-27) can enter actual combat - NPCPuppet.IsInCombat(), the same check TickGuards already uses
    // to decide when to force-wake a nearby guard's senses - at which point this loop releases whatever
    // pose/patrol it was running (deletes the anchor, cancels any in-flight move command) and stops
    // reassigning entirely, so nothing we're doing here ever competes with the engine's own combat AI. A
    // guard that drops back out of combat (rare, but IsInCombat can go false again) simply gets a fresh
    // pose assigned next tick like normal, same as finishing a patrol.
    private func TickWorkspotLoop() {
        let now: Float = this.Now();
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        // 2026-11-30: confirmed in game - a real engine crash (ACCESS VIOLATION in REDGraph.dll, the scene
        // graph, caught by a third-party mod's own crash probe) right as a freshly-approached 18-guard
        // Maelstrom stronghold had most of its roster assigned a pose anchor within the same ~1s window -
        // every AssignWorkspotActivity call below creates a brand-new dynamic entity (its own scene-graph
        // node) for the anchor, and this loop previously had nothing stopping it from doing that for every
        // not-yet-posed guard in a single tick. Capped the same way FillPosts already staggers guard
        // SPAWNING itself - only a few new anchors created per tick, the rest wait for the next tick(s).
        let newPosesThisTick: Int32 = 0;
        let poseDet: ref<GRDetection> = GRDetection.Get(this.GetGameInstance());
        let i: Int32 = ArraySize(this.m_workspotGuardIDs) - 1;
        while i >= 0 {
            let actorID: EntityID = this.m_workspotGuardIDs[i];
            let actor: ref<GameObject> = GameInstance.FindEntityByID(this.GetGameInstance(), actorID) as GameObject;
            let puppet: ref<ScriptedPuppet> = actor as ScriptedPuppet;
            // 2026-12-06 (RedFalcon, Lieutenant Haruto Yamada #289 fleeing maimed): the pose loop took the fleer for a
            // distracted guard and sent him walking back to his post 7 times, fighting the flee. A fleer leaves the
            // pose loop for good (he escapes and is removed, or goes down).
            if !IsDefined(actor) || !IsDefined(puppet) || GRDetection.IsNeutralized(puppet)
                || (IsDefined(poseDet) && poseDet.IsRunningAway(actorID)) {
                this.LeavePoseFast(i, actor as NPCPuppet, "revision");
                this.UnenrollWorkspotGuard(i);
            } else if !this.ParkWorkspotGuard(i, actor, player, now) {
            if this.m_workspotFastExitAt[i] > 0.0 {
                if GameInstance.GetWorkspotSystem(this.GetGameInstance()).IsActorInWorkspot(actor) {
                    this.LeavePoseFast(i, actor as NPCPuppet, "revision");
                } else {
                    this.m_workspotFastExitAt[i] = 0.0;
                }
            }
            // 2026-11-30 (real in-game bug + crash, user: "i did distract enemies, and instead of going
            // to the machine, the enemy walked over to where I was (not alerted) and then it crashed") -
            // this branch used to treat every release the same way, including an unconditional
            // ai.CancelOrInterruptCommand(n"AIMoveToCommand", ...) meant to cancel OUR OWN workspot patrol
            // move. "AIMoveToCommand" is a generic native command name, not something unique to us - the
            // native investigate-walk toward a distraction device is ALSO an AIMoveToCommand, so that same
            // cancel call was killing the guard's own walk-to-device order mid-flight, after which it
            // fell back to heading toward V instead. Split into two cases: genuine combat (real fight,
            // should hand off cleanly to the engine's own combat AI - keep the full release including the
            // move-cancel) vs. a pure reaction/investigate/quickhack break (should let the native AI's own
            // walk finish undisturbed - release the pose/anchor so the guard can actually move, but never
            // touch its in-flight move command). The crash itself was very likely the same workspot
            // anchor create/delete churn as the earlier "menu freeze" crash saga, just via a window
            // GRIsInMenu doesn't cover (the quickhack targeting/upload UI isn't flagged the same way a
            // real menu/overlay is) - not calling CancelOrInterruptCommand mid-investigate removes the
            // extra churn that window exposed.
            let combatBreak: Bool = NPCPuppet.IsInCombat(puppet) || GRDetection.IsAwareOfPlayer(puppet, player)
                || this.NearbyGuardIsAware(actor.GetWorldPosition(), player);
            // 2026-11-30 (user: "the problem isnt they were posing far away... they never leave
            // investigate mode, so that trigger never fires to even try to pose them") - root cause of
            // the broadened check added earlier: GetActiveReactionData() apparently never clears back to
            // null once a guard has reacted even once - it holds onto the LAST reaction permanently, not
            // just the current one, so a plain IsDefined(...) check latched true forever the first time
            // any reaction fired. AIReactionData actually carries its own real expiry
            // (validTillTimeStamp: Float, confirmed via the vanilla scripts dump) - comparing against
            // this.Now() instead of just checking IsDefined is the real "is this reaction still active"
            // test, so the guard genuinely falls out of reactionBreak once its investigate reaction
            // actually expires.
            // GameObject.IsInvestigating() (used by earlier fixes this session) is built on the exact
            // same un-expiring GetActiveReactionData() with no validTillTimeStamp check of its own -
            // likely carries the identical "stuck forever" flaw, so it's dropped here rather than kept
            // as a redundant, possibly-just-as-stale OR clause; the expiry-aware check below already
            // covers a DeviceInvestigate reaction correctly.
            let activeReaction: ref<AIReactionData> = IsDefined(puppet.GetStimReactionComponent()) ? puppet.GetStimReactionComponent().GetActiveReactionData() : null;
            // 2026-11-30 (user ran a CET console probe on a native NPC per our request, real ground
            // truth rather than another guess: "1 BaseStatusEffect.WhistleLvl4 remaining: 10.553642272949
            // / 2 BaseStatusEffect.WasQuickHacked remaining: -1") - Bait's actual pull-toward-V mechanism
            // turned out to be a genuine, real-duration status effect ("Whistle", one of the native
            // gamedataStimType values, leveled 1-5 matching the hack's own upgrade tiers and the user's
            // "different levels have different amounts of time it takes effect for"), completely separate
            // from the AIReactionData/stim-reaction system every earlier attempt this session was built
            // on - explains why nothing we tried ever caught it. WasQuickHacked is a permanent marker
            // (remaining=-1, never expires) - the exact same "latches forever" trap GetActiveReactionData
            // had, so deliberately NOT keyed on. Checks every applied status effect's record ID for a
            // "Whistle" substring (same StrContains-on-record-id pattern already used elsewhere in this
            // file, e.g. the netrunner pose-pool check) rather than hardcoding one level's exact ID.
            let whistled: Bool = false;
            let statusEffects: array<ref<StatusEffect>>;
            GameInstance.GetStatusEffectSystem(this.GetGameInstance()).GetAppliedEffects(puppet.GetEntityID(), statusEffects);
            let se: Int32 = 0;
            while se < ArraySize(statusEffects) {
                if IsDefined(statusEffects[se]) && IsDefined(statusEffects[se].GetRecord())
                    && StrContains(TDBID.ToStringDEBUG(statusEffects[se].GetRecord().GetID()), "Whistle") {
                    whistled = true;
                }
                se += 1;
            }
            // Distract Enemies (see OnGuardDeviceInvestigate) - ticked unconditionally, before the OR chain
            // below, so its own arrival/takeover/end logic still runs even when another condition is true.
            let investigating: Bool = this.TickDeviceInvestigation(i, puppet, now, combatBreak);
            let reactionBreak: Bool = Equals(puppet.GetHighLevelStateFromBlackboard(), gamedataNPCHighLevelState.Alerted)
                || (IsDefined(puppet.GetStimReactionComponent()) && puppet.GetStimReactionComponent().IsAlertedByDeadBody())
                || (IsDefined(activeReaction) && now <= activeReaction.validTillTimeStamp)
                || puppet.HasActiveQuickHackUpload() || whistled || investigating;
            // 2026-12-01 (RedFalcon: "it feels like these guys (bounty) have been searching for a while" -> cap at 10 s):
            // a guard that only heard something (alerted / dead body / native reaction - not Bait, Distract or a hack
            // upload, and not combat) and never went hostile had nothing to end its search: the game can keep an NPC
            // Alerted for minutes, and this loop never re-posed it meanwhile. After 10 s of that it's set Relaxed,
            // sent home to pose, and alert-only signals are ignored for 30 s (the dead-body flag never clears).
            let alertOnly: Bool = reactionBreak && !combatBreak && !whistled && !investigating && !puppet.HasActiveQuickHackUpload();
            if alertOnly && now < this.m_workspotAlertMuteUntil[i] {
                reactionBreak = false;
            } else if alertOnly {
                if this.m_workspotReactSince[i] <= 0.0 {
                    this.m_workspotReactSince[i] = now;
                } else if now - this.m_workspotReactSince[i] >= 10.0 {
                    NPCPuppet.ChangeHighLevelState(puppet as NPCPuppet, gamedataNPCHighLevelState.Relaxed);
                    this.m_workspotAlertMuteUntil[i] = now + 30.0;
                    this.m_workspotReactSince[i] = 0.0;
                    this.m_workspotDistractedUntil[i] = now;
                    this.m_workspotHomeWalks[i] = 0;
                    reactionBreak = false;
                    GRLog("Guarida: " + EntityID.ToDebugString(actorID) + " deja de investigar tras 10 s sin ver a V, vuelve a su puesto");
                }
            } else {
                this.m_workspotReactSince[i] = 0.0;
            }
            if combatBreak || reactionBreak {
                this.m_workspotHomeWalks[i] = 0;
                // 2026-11-30 (user: "distract enemies isnt cast directly on the enemy its cast on a
                // nearby object that affects the enemy") - explains why HasActiveQuickHackUpload() (which
                // only ever reads true on the NPC that's directly being hacked) could never catch it, and
                // suggests whatever reaction Distract triggers doesn't match IsInvestigating()'s narrow
                // DeviceInvestigate-only check either. Broadened to
                // IsDefined(GetStimReactionComponent().GetActiveReactionData()) - true the instant the NPC
                // has ANY active native reaction at all, regardless of which specific behavior it maps
                // to, so a distraction object's stim is caught the same way as Bait/dead-body/anything
                // else, not just the one exact reaction type IsInvestigating() checks for.
                // 2026-11-30 (user: "if i do a cyberhack like distract enemies or bait etc, that should
                // take them out of their pose as well so they can react to it", then "there are other
                // hacks like one that makes them shoot themselves and act like backup support") - rather
                // than chasing each quickhack's own specific native aftereffect one at a time (Suicide,
                // Request Backup, Overheat, etc. likely each behave differently once applied),
                // ScriptedPuppet.HasActiveQuickHackUpload() is true for ANY quickhack being cast on this
                // NPC during its upload/cast window, regardless of which one - a single general check that
                // covers the whole category of "a quickhack is happening to this guard right now," not
                // just Distract/Bait specifically.
                // 2026-11-30 (user: "if i do a cyberhack like distract enemies or bait etc, that should
                // take them out of their pose as well so they can react to it") - a Distract/Bait-style
                // quickhack broadcasts a stim that makes the NPC react with the native DeviceInvestigate
                // behavior without necessarily flipping HighLevelState to Alerted the same tick, so the
                // existing Alerted check alone could miss it. GameObject.IsInvestigating() (confirmed via
                // the vanilla scripts dump - gameplayRoleComponent uses the exact same check for "is this
                // NPC currently distracted") is the real native signal for exactly this, regardless of
                // which stim caused it.
                // 2026-11-29: also breaks the pose the instant vanilla's OWN reaction system has already
                // decided this guard is Alerted (noticed a nearby corpse/gunshot/etc. via its real native
                // vision/hearing, MarkDead() above now broadcasts DeadBody same as vanilla death handling
                // does) or specifically IsAlertedByDeadBody() - this only releases the pose so the guard can
                // actually get up and react/investigate; it does NOT force hostile attitude or engage V the
                // way the IsAwareOfPlayer/IsInCombat branches below do; "alerted" just means "something's
                // wrong", not "I see the shooter", matching real vanilla squad behavior (go investigate,
                // don't blindly attack).
                // 2026-11-29 (user: "i killed people right in front of the others and they never even went
                // on alert" / "is there any form of trigger that can use the game's vision/hearing for
                // alerting") - a guard fully absorbed in a long workspot pose can apparently never flip its
                // OWN IsInCombat() true on its own, even point-blank: confirmed in game, guards sat at
                // combate=false/actitud=hostil/agresivo=true for 7+ seconds and never progressed. Don't gate
                // the pose-break on each guard's own combat flag alone - GRDetection.IsAwareOfPlayer (the
                // engine's own vision truth) breaks THIS guard's own pose the instant it's genuinely seen V,
                // and NearbyGuardIsAware (2026-12-01: radius-scoped, replaces the old blanket "any guard
                // anywhere" check so a posed guard only wakes early for a teammate actually nearby) covers a
                // guard who hasn't personally noticed yet but one close by has - this just makes sure the
                // pose itself doesn't keep that guard visually frozen in the single tick before its own
                // IsInCombat() catches up.
                // Confirmed in game 2026-11-27 (user: "i have a nemesis soldier that even when in combat
                // mode is just standing in a pose") - deleting the anchor DEVICE entity alone doesn't tell
                // the actor's own animation/AI state to actually leave the workspot; the engine keeps
                // playing the pose since nothing ever called the real "stop" entry point. StopInDevice
                // (gameWorkspotGameSystem, confirmed real via nativedb's RTTI dump - WorkspotGameSystem's
                // own native function list) is that entry point, found right next to PlayInDevice/
                // PlayInDeviceSimple in the same class. Called before deleting the anchor so the actor's
                // own state releases first - gated on IsActorInWorkspot so it's a no-op for a guard that
                // was already mid-patrol (no device to stop) rather than a wasted native call every tick.
                let wasPosed: Bool = GameInstance.GetWorkspotSystem(this.GetGameInstance()).IsActorInWorkspot(actor);
                // 2026-12-23: a fight, a hack or a distraction gets the fast exit; a mere noise keeps the slow, natural one.
                if wasPosed && (combatBreak || whistled || investigating || this.m_workspotFastExitAt[i] > 0.0) {
                    this.LeavePoseFast(i, puppet as NPCPuppet, combatBreak ? "combate" : "distraccion");
                } else if wasPosed {
                    GameInstance.GetWorkspotSystem(this.GetGameInstance()).StopInDevice(actor);
                }
                // 2026-11-29: user reported several VoodooBoys stronghold guards either never noticing V at
                // all, or noticing but staying stuck in their pose - no logging existed here to confirm
                // whether this release branch was actually being reached for them. Only logged the one tick
                // there's an actual pose/anchor to release, not every tick they stay in combat afterward.
                if wasPosed || EntityID.IsDefined(this.m_workspotCurrentAnchorID[i]) {
                    // 2026-11-30 (user: "he said hey and it looked like a walk jitter before moving to a
                    // new pose" - needed to tell exactly which condition fired and whether it was treated
                    // as combat or a mere reaction, since gamelog.log only reliably flushes on exit and
                    // the single generic message here couldn't distinguish the two cases after the fact).
                    let breakReason: String = combatBreak ? "combate" : "reaccion (sin tocar movimiento)";
                    GRLog("Guarida: pose liberada [" + breakReason + "] (" + TDBID.ToStringDEBUG(puppet.GetRecordID())
                        + " " + EntityID.ToDebugString(actorID) + ")");
                    GRPushDebugLine(this.GetGameInstance(), "Guarida: pose liberada [" + breakReason + "] ("
                        + TDBID.ToStringDEBUG(puppet.GetRecordID()) + " " + EntityID.ToDebugString(actorID) + ")", "Stronghold");
                }
                if EntityID.IsDefined(this.m_workspotCurrentAnchorID[i]) {
                    GameInstance.GetDynamicEntitySystem().DeleteEntity(this.m_workspotCurrentAnchorID[i]);
                    this.EraseWorkspotRecord(this.m_workspotCurrentAnchorID[i]);
                    let noAnchor: EntityID;
                    this.m_workspotCurrentAnchorID[i] = noAnchor;
                }
                // 2026-11-30: only cancel the in-flight move command for a genuine combat hand-off - see
                // the comment above combatBreak/reactionBreak. A pure reaction/investigate/quickhack
                // break still releases the pose/anchor so the guard CAN move, but leaves whatever move
                // command (ours or the native investigate-walk) is already running alone.
                if combatBreak {
                    let ai: ref<AIHumanComponent> = puppet.GetAIControllerComponent();
                    if IsDefined(ai) {
                        ai.CancelOrInterruptCommand(n"AIMoveToCommand", true, false);
                    }
                }
                this.m_workspotYieldPaused[i] = false;
                this.m_workspotPatrolUntil[i] = 0.0;
                // Leaving combat can leave the guard standing somewhere entirely different from where it
                // last gave up trying to pose - worth a fresh attempt count rather than staying permanently
                // given-up from an unrelated earlier spot.
                this.m_workspotPoseAttempts[i] = 0;
                this.m_workspotGaveUp[i] = false;
                this.m_workspotPoseStableSince[i] = 0.0;
                // 2026-11-30 (user: "bait got them to go 'whats that?' and they slipped back into a
                // pose" / "not sure if something is fighting it") - refreshed every tick the break
                // condition above is true, so a brief one-tick gap in a multi-phase native reaction (the
                // "say a line" beat, then walking over to actually look) doesn't let the re-pose check
                // below think the distraction is over before the guard has actually finished reacting.
                // 2026-11-30 (retested, still snapped back to pose right after the line - user: "perhaps
                // 3s isnt long enough") - raised from 3.0 to 10.0, matching the same 10s "look around"
                // weight TickGuards' own calm-down delay uses elsewhere in this mod, so a distraction
                // reads as a deliberate, visible beat rather than an instant blip.
                // 2026-11-30 (real crash: a mass de-escalation event after a chase lined up 20+ guards'
                // grace windows almost exactly together, since they share the same calm-down trigger and
                // therefore roughly the same `now` - producing a huge simultaneous anchor-creation burst
                // once they all became re-pose-eligible together. User: "that would also look more
                // realistic" - a few seconds of random jitter per guard spreads a mass event out over
                // real time instead of everyone settling back into a pose in the same instant, which
                // reduces the crash-causing churn AND reads more naturally in-game.
                this.m_workspotDistractedUntil[i] = now + 10.0 + RandRangeF(0.0, 4.0);
            } else {
                let posed: Bool = GameInstance.GetWorkspotSystem(this.GetGameInstance()).IsActorInWorkspot(actor);
                let patrolling: Bool = now < this.m_workspotPatrolUntil[i];
                if posed {
                    // 2026-12-01 (real bug in the attempt-counter itself, caught via a later crash at the
                    // same site: guards were flickering posado=true/punto-rechazado every couple seconds,
                    // not just failing outright - resetting the counter on any single momentary "posed=true"
                    // meant it never reached WORKSPOT_MAX_ATTEMPTS, so the churn never actually stopped).
                    // Only reset once the guard has stayed posed continuously for a while - a bounce back
                    // out moments later restarts the stability clock instead of wiping the counter.
                    // 2026-11-30 (real crash: guards held 3-4s, dropped, reset anyway - raised 3s -> 20s so
                    // a pose has to genuinely stick before the counter/backoff are forgiven).
                    if this.m_workspotPoseStableSince[i] <= 0.0 {
                        this.m_workspotPoseStableSince[i] = now;
                    } else if now - this.m_workspotPoseStableSince[i] > 20.0 {
                        this.m_workspotPoseAttempts[i] = 0;
                        this.m_workspotSilentDrops[i] = 0;
                    }
                } else {
                    // Silent drop: posed last tick, not posed now, and the combat/reaction release branch
                    // above did NOT fire (that branch zeroes m_workspotPoseStableSince itself, so it never
                    // reaches here as a drop). Something native pulled the guard out - log what state it
                    // was in so we can find out what, and back off before re-posing it.
                    if this.m_workspotPoseStableSince[i] > 0.0 {
                        this.m_workspotSilentDrops[i] += 1;
                        let backoff: Float = 5.0;
                        let d: Int32 = 1;
                        while d < this.m_workspotSilentDrops[i] && backoff < 40.0 {
                            backoff *= 2.0;
                            d += 1;
                        }
                        if backoff > 40.0 {
                            backoff = 40.0;
                        }
                        this.m_workspotRetryAt[i] = now + backoff;
                        GRLog("Guarida: " + EntityID.ToDebugString(actorID) + " sale de la pose sin causa nuestra tras "
                            + FloatToStringPrec(now - this.m_workspotPoseStableSince[i], 1) + "s | estado="
                            + this.AIStateName(puppet.GetHighLevelStateFromBlackboard())
                            + " actitud=" + (IsDefined(player) ? this.AttitudeName(GameObject.GetAttitudeBetween(puppet, player)) : "?")
                            + " combate=" + ToString(NPCPuppet.IsInCombat(puppet))
                            + " | caida " + IntToString(this.m_workspotSilentDrops[i]) + ", espera " + FloatToStringPrec(backoff, 0) + "s");
                    }
                    this.m_workspotPoseStableSince[i] = 0.0;
                }
                // 2026-11-30 (real crash, confirmed from gamelog.log: 20+ different guards calling
                // "componente de pose anadido al ancla" within a few seconds of a mass de-escalation
                // event - a chase ending sent a large fraction of the roster through calm-down ->
                // walk-home -> re-pose nearly together, now that guards genuinely cycle through this
                // pipeline instead of mostly staying Hostile the whole encounter) - 3/tick still adds up
                // to a lot of total churn across a few seconds at the game's frame rate. Tightened to
                // 1/tick - combined with the staggered grace window below, spreads a mass re-pose event
                // out over visibly more real time instead of bunching it into a couple seconds, which
                // also reads as more natural in-game (guards settling back into place one at a time,
                // not all at once).
                // 2026-12-04 (RedFalcon: "super long at the start" - test half a second): up to 2 new poses per 1 s
                // tick (was 1 tick + 2 s apart, so an 18-guard site took ~36 s); the first of a tick still waits
                // 0.5 s after the last anchor. Was the crash guard (see newPosesThisTick above) - watch for crashes.
                // 2026-12-22 (player crash report): back to one per tick, and only once the last anchor has spawned.
                if !posed && !patrolling && !this.m_workspotGaveUp[i] && newPosesThisTick < 1 && !this.PoseAnchorInFlight()
                    && now >= this.m_workspotDistractedUntil[i] && now >= this.m_workspotRetryAt[i] {
                    // 2026-11-30 (user: "it seems once they are triggered to investigate, either by the
                    // device or bait, they go to investigate, but since their native state seems to be
                    // investigate, there is no trigger to stop and go back") - confirmed: SpawnPoseAnchor
                    // poses a guard exactly wherever it currently stands (actor.GetWorldPosition()), not
                    // at its original post, so once the grace window above passes a distracted guard just
                    // settled into a fresh idle pose right next to the bait device/distraction object
                    // instead of ever walking back. Mirrors TickGuards' own hostile-calm-down walk-home
                    // (GRMoveTo toward m_spawnPositions[i]) for this separate idle-pose system: if the
                    // guard has drifted more than 3m from its enrollment-time home position
                    // (m_workspotHomePos[i]), send it there first and let the existing patrol-timeout
                    // bookkeeping (m_workspotPatrolUntil/Dest, already used for the random patrol branch)
                    // hold off posing until it arrives or the walk times out.
                    let home: Vector4 = i < ArraySize(this.m_workspotHomePos) ? this.m_workspotHomePos[i] : actor.GetWorldPosition();
                    let homeDist: Float = Vector4.Distance2D(actor.GetWorldPosition(), home);
                    if !Vector4.IsZero(home) && homeDist > 3.0 && this.m_workspotHomeWalks[i] >= 2 {
                        // Two walks home already ended more than 3 m short: the post can't be reached from here.
                        let moved: Vector4 = this.FindNewHome(actor, home);
                        this.m_workspotHomeWalks[i] = 0;
                        if Vector4.IsZero(moved) {
                            this.m_workspotHomePos[i] = actor.GetWorldPosition();
                            GRLog("Guarida: " + EntityID.ToDebugString(actorID) + " no llega a su puesto ni a otro cercano: posa donde esta (a "
                                + FloatToStringPrec(homeDist, 1) + " m del puesto)");
                        } else {
                            this.m_workspotHomePos[i] = moved;
                            GRLog("Guarida: " + EntityID.ToDebugString(actorID) + " no llega a su puesto (" + FloatToStringPrec(homeDist, 1)
                                + " m): nuevo puesto a " + FloatToStringPrec(Vector4.Distance2D(moved, home), 1) + " m del original");
                        }
                        home = this.m_workspotHomePos[i];
                        homeDist = Vector4.Distance2D(actor.GetWorldPosition(), home);
                    }
                    if homeDist <= 3.0 {
                        this.m_workspotHomeWalks[i] = 0;
                    }
                    if !Vector4.IsZero(home) && homeDist > 3.0 {
                        this.m_workspotHomeWalks[i] += 1;
                        let travelTime: Float = homeDist / 1.2 + 5.0;
                        if travelTime < 8.0 {
                            travelTime = 8.0;
                        } else if travelTime > 30.0 {
                            travelTime = 30.0;
                        }
                        this.m_workspotMoveCmd[i] = this.WorkspotMoveTo(actor as NPCPuppet, home, 1.0);
                        this.m_workspotYieldPaused[i] = false;
                        this.m_workspotPatrolDest[i] = home;
                        this.m_workspotPatrolUntil[i] = now + travelTime;
                        GRLog("Guarida: " + EntityID.ToDebugString(actorID) + " vuelve a su puesto tras distraerse (a "
                            + FloatToStringPrec(homeDist, 0) + "m)");
                    } else {
                        // 2026-12-01 (real crash, confirmed from gamelog.log: anchor slots 0 and 1
                        // recreated every tick, nonstop, for 30+ seconds right up to the crash) - a guard
                        // whose point keeps getting rejected never actually lands in the workspot
                        // (IsActorInWorkspot stays false even after the fallback-position anchor), so this
                        // branch kept re-firing every tick forever. WORKSPOT_MAX_ATTEMPTS caps how many
                        // times we'll keep trying before giving up on this guard entirely - it just stands
                        // wherever it is from then on, no more anchor create/delete churn, rather than
                        // hammering the same failing call forever.
                        let WORKSPOT_MAX_ATTEMPTS: Int32 = 10;
                        this.m_workspotPoseAttempts[i] += 1;
                        if (newPosesThisTick == 0 && now - this.m_workspotLastAnchorAt < 0.5) || this.NoNewPosesNow() {
                            // Roster-wide spacing (see m_workspotLastAnchorAt): another guard got an anchor
                            // under 2s ago - wait, and don't count this as a spent attempt.
                            // 2026-12-01 (crash driving away: a re-pose anchor was created 3 s before the 100 m reset
                            // deleted every guard): no new poses at all once V is past 80 m from the stronghold's
                            // center - those guards are about to be parked or removed anyway.
                            this.m_workspotPoseAttempts[i] -= 1;
                        } else if this.m_workspotPoseAttempts[i] > WORKSPOT_MAX_ATTEMPTS {
                            this.m_workspotGaveUp[i] = true;
                            GRLog("Prueba de workspot: " + IntToString(WORKSPOT_MAX_ATTEMPTS) + " intentos fallidos, se abandona definitivamente ("
                                + EntityID.ToDebugString(actorID) + ")");
                        } else {
                            // 2026-11-30 (user: "he said hey and it looked like a walk jitter before
                            // moving to a new pose" - need hard evidence of whether THIS is what fired,
                            // and how long after the break, rather than guessing from what it looked like
                            // on screen) - this is the direct "pose assigned again" moment; homeDist here
                            // is whatever distance the walk-home branch above didn't think was worth a
                            // walk (<=3m), so a jitter-then-pose right on top of the device would show up
                            // as this firing with a small homeDist very soon after the break log above.
                            GRLog("Guarida: " + EntityID.ToDebugString(actorID) + " vuelve a posar tras distraerse (homeDist="
                                + FloatToStringPrec(homeDist, 1) + "m, intento " + IntToString(this.m_workspotPoseAttempts[i]) + ")");
                            this.AssignWorkspotActivity(i, actorID, actor);
                            this.m_workspotLastAnchorAt = now;
                            newPosesThisTick += 1;
                            // 2026-12-05 (RedFalcon: "add the wait"): the anchor's PlayInDeviceSimple only runs on the next
                            // tick, so 1 s later the guard read as not posed and got a second anchor + pose pick (log showed
                            // every re-pose in pairs; the second anchor then reported "recargada con el actor ya posado").
                            // Give the pose 3 s to start before this guard is checked again.
                            this.m_workspotRetryAt[i] = MaxF(this.m_workspotRetryAt[i], now + 3.0);
                        }
                    }
                }
            }
            }
            i -= 1;
        }
    }

    public func DespawnWorkspotTest() -> String {
        let removed: Int32 = ArraySize(this.m_workspotAnchorIDs);
        GameInstance.GetDynamicEntitySystem().DeleteTagged(n"GRWorkspotTest");
        ArrayClear(this.m_workspotAnchorIDs);
        ArrayClear(this.m_workspotActorIDs);
        ArrayClear(this.m_workspotPosePaths);
        ArrayClear(this.m_workspotAnchorPos);
        ArrayClear(this.m_workspotPendingIDs);
        ArrayClear(this.m_workspotPendingGiveUp);
        ArrayClear(this.m_workspotVerifyActorIDs);
        ArrayClear(this.m_workspotVerifyAnchorPos);
        ArrayClear(this.m_workspotVerifyAt);
        this.m_workspotLoopOn = false;
        ArrayClear(this.m_workspotGuardIDs);
        ArrayClear(this.m_workspotGuardRecords);
        ArrayClear(this.m_workspotPatrolUntil);
        ArrayClear(this.m_workspotPatrolDest);
        ArrayClear(this.m_workspotSettled);
        ArrayClear(this.m_workspotHomePos);
        ArrayClear(this.m_workspotMoveCmd);
        ArrayClear(this.m_workspotYieldPaused);
        ArrayClear(this.m_workspotCurrentAnchorID);
        ArrayClear(this.m_workspotYieldSince);
        ArrayClear(this.m_workspotPoseAttempts);
        ArrayClear(this.m_workspotGaveUp);
        ArrayClear(this.m_workspotPoseStableSince);
        ArrayClear(this.m_workspotDistractedUntil);
        ArrayClear(this.m_workspotRetryAt);
        ArrayClear(this.m_workspotSilentDrops);
        ArrayClear(this.m_workspotInvest);
        ArrayClear(this.m_workspotParked);
        ArrayClear(this.m_workspotReactSince);
        ArrayClear(this.m_workspotAlertMuteUntil);
        ArrayClear(this.m_workspotHomeWalks);
        ArrayClear(this.m_workspotFastExitAt);
        return IntToString(removed) + " test anchor(s) removed";
    }

    // Debug-only: toggles whether V is visible to AI (PlayerPuppet.SetInvisible, a real vanilla method -
    // confirmed via player.swift's own GracePeriodAfterSpawn(), which uses it so nothing reacts to V in the
    // instant after loading a save). Lets us test whether these guards would behave calmly with nothing to
    // react to at all, rather than needing V to physically hide. Visual detection only, not hearing/other
    // stims - a guard could still react to noise while this is on.
    public func ToggleVInvisible() -> String {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) {
            return "no player";
        }
        let makeInvisible: Bool = !player.IsInvisible();
        player.SetInvisible(makeInvisible);
        return makeInvisible ? "V is now invisible to AI (sight only)" : "V is visible again";
    }

    private func SetRaidHostility(index: Int32, npc: ref<ScriptedPuppet>) {
        if !IsDefined(npc.GetAttitudeAgent()) {
            return;
        }
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        // 2026-12-15 ("until i start shit leave me alone"): the gang's attitude to V is left alone (see the spawn event);
        // the raiding force (NCPD / Barghest / Militech) stays friendly to V; a gang convoy war's rival is left alone too.
        if IsDefined(player) && IsDefined(player.GetAttitudeAgent()) && this.m_sides[index] == 1 && !this.IsConvoyRivalMode() {
            npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Friendly);
        }
        // 2026-12-15 12:55 convoy war (#533 vs #532, 7 a side; RedFalcon: "this one was messed up too"): when gang car 1
        // unloaded, this made its crew hostile to every chaser still driving in and stimmed them, so 10 riders went into
        // combat inside moving cars, their drivers dropped the drive order (vanilla InVehicleCombatDecorator) and three
        // cars stopped 48-124 m out. Riders still in a car are skipped; their own unload runs this for them, both ways.
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            if this.m_sides[i] != this.m_sides[index] && !this.ConvoyHoldsHostility(this.m_entityIDs[i]) {
                let enemy: ref<ScriptedPuppet> = GameInstance.GetDynamicEntitySystem().GetEntity(this.m_entityIDs[i]) as ScriptedPuppet;
                if IsDefined(enemy) && IsDefined(enemy.GetAttitudeAgent()) {
                    npc.GetAttitudeAgent().SetAttitudeTowards(enemy.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                    enemy.GetAttitudeAgent().SetAttitudeTowards(npc.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                    StimBroadcasterComponent.SendStimDirectly(enemy, gamedataStimType.CombatHit, npc);
                    StimBroadcasterComponent.SendStimDirectly(npc, gamedataStimType.CombatHit, enemy);
                }
            }
            i += 1;
        }
    }

    public func GetDeathCount() -> Int32 {
        return ArraySize(this.m_deaths);
    }

    public func GetDeath(index: Int32) -> Int32 {
        return this.m_deaths[index];
    }

    public func GetDeathKind(index: Int32) -> String {
        return index < ArraySize(this.m_deathKinds) ? this.m_deathKinds[index] : "normal";
    }

    public func GetDeathCause(index: Int32) -> String {
        return index < ArraySize(this.m_deathCauses) ? this.m_deathCauses[index] : "v";
    }

    // How long ago this death was recorded - lets Lua hold off resolving return/no-return for a fixed
    // window (processDeaths), so a decapitation landed after the kill (MarkHeadRemoved) still has a
    // chance to flip m_deathKinds[index] to "confirmed" before the outcome is locked in.
    public func GetDeathAge(index: Int32) -> Float {
        return index < ArraySize(this.m_deathSince) ? this.Now() - this.m_deathSince[index] : 999.0;
    }

    public func RemoveDeathAt(index: Int32) {
        if index < ArraySize(this.m_deathKinds) && index < ArraySize(this.m_deathEntityIDs)
            && (Equals(this.m_deathKinds[index], "knockout") || Equals(this.m_deathKinds[index], "normal")) {
            ArrayPush(this.m_downedBodyIds, this.m_deathEntityIDs[index]);
            ArrayPush(this.m_downedNemesisIds, this.m_deaths[index]);
            ArrayPush(this.m_downedKinds, this.m_deathKinds[index]);
            if ArraySize(this.m_downedBodyIds) > 16 {
                this.ForgetDowned(0);
            }
        }
        ArrayErase(this.m_deaths, index);
        ArrayErase(this.m_deathKinds, index);
        ArrayErase(this.m_deathCauses, index);
        ArrayErase(this.m_deathEntityIDs, index);
        ArrayErase(this.m_deathSince, index);
    }

    public func GetLateConfirmCount() -> Int32 {
        return ArraySize(this.m_lateConfirmIds);
    }

    public func GetLateConfirm(index: Int32) -> Int32 {
        return this.m_lateConfirmIds[index];
    }

    public func ClearLateConfirms() {
        ArrayClear(this.m_lateConfirmIds);
    }

    // 2026-12-11: true while a knockout/death of this Nemesis waits to be settled (checkEncounter skips the survivor
    // renown then - a knockout held while V carries the body used to count as surviving the encounter).
    public func HasPendingDeath(nemesisId: Int32) -> Bool {
        return ArrayContains(this.m_deaths, nemesisId);
    }

    public func GetLateArrestCount() -> Int32 {
        return ArraySize(this.m_lateArrestIds);
    }

    public func GetLateArrest(index: Int32) -> Int32 {
        return this.m_lateArrestIds[index];
    }

    public func ClearLateArrests() {
        ArrayClear(this.m_lateArrestIds);
    }

    private func ForgetDowned(index: Int32) {
        ArrayErase(this.m_downedBodyIds, index);
        ArrayErase(this.m_downedNemesisIds, index);
        if index < ArraySize(this.m_downedKinds) {
            ArrayErase(this.m_downedKinds, index);
        }
    }

    // A body V carries is mounted to V (vanilla carriedObject.swift); one in a car trunk is mounted to the car instead.
    public func IsCarriedByPlayer(id: EntityID, player: ref<PlayerPuppet>) -> Bool {
        if !IsDefined(player) || !EntityID.IsDefined(id) {
            return false;
        }
        let info: MountingInfo = GameInstance.GetMountingFacility(this.GetGameInstance()).GetMountingInfoSingleWithIds(id);
        return EntityID.IsDefined(info.parentId) && info.parentId == player.GetEntityID();
    }

    // 2026-12-11 (RedFalcon: "waiting: same as we discussed"): a Nemesis death waiting to be resolved is held while V
    // carries the body - its clock restarts every tick, so the normal window only runs once V puts the body down.
    private func TickCarriedDeaths() {
        if ArraySize(this.m_deathEntityIDs) == 0 {
            return;
        }
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        let i: Int32 = 0;
        while i < ArraySize(this.m_deathEntityIDs) && i < ArraySize(this.m_deathSince) {
            if NotEquals(this.m_deathKinds[i], "confirmed") && NotEquals(this.m_deathKinds[i], "arrest")
                && this.IsCarriedByPlayer(this.m_deathEntityIDs[i], player) {
                this.m_deathSince[i] = this.Now();
            }
            i += 1;
        }
    }

    // 2026-12-11 (RedFalcon: "as soon as placed in trunk, record and remove. it should apply to strongholds as well. Also
    // Dead and put in trunk should count as for good"): called by the VehicleComponent trunk-close wrap (end of this file)
    // with the body V just put in a trunk. A knocked-out Nemesis is arrested (Lua: Hierarchy.arrest), a dead one is dead
    // for good; an ordinary gang member is just dead (GRDetection drops any knockout promotion). Returns true for our own
    // spawns (ambush, raid, skirmish, stronghold guard), which the caller takes out of the trunk for deletion.
    public func OnBodyTrunked(id: EntityID) -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        let det: ref<GRDetection> = GRDetection.Get(gi);
        if IsDefined(det) {
            det.OnBodyTrunked(id);
        }
        let own: Bool = this.IsOwnSpawn(id);
        // A Nemesis whose knockout/death the tick hasn't recorded yet gets recorded now.
        let index: Int32 = this.IndexOf(id);
        let left: Int32 = this.LeftoverIndex(id);
        if (index >= 0 && this.m_nemesisIDs[index] > 0) || (left >= 0 && this.m_leftNemesis[left] > 0) {
            this.MarkDead(id);
        }
        let label: String = EntityID.ToDebugString(id);
        let i: Int32 = ArraySize(this.m_deathEntityIDs) - 1;
        while i >= 0 {
            if Equals(this.m_deathEntityIDs[i], id) {
                let nemesisId: Int32 = this.m_deaths[i];
                if Equals(this.m_deathKinds[i], "knockout") {
                    this.m_deathKinds[i] = "arrest";
                    GRDebugLog(this.GetGameInstance(), "Maletero: Nemesis #" + IntToString(nemesisId) + " noqueado y metido en el maletero: arrestado", "Spawner");
                } else {
                    if NotEquals(this.m_deathKinds[i], "confirmed") {
                        this.m_deathKinds[i] = "confirmed";
                    }
                    GRDebugLog(this.GetGameInstance(), "Maletero: Nemesis #" + IntToString(nemesisId) + " muerto y metido en el maletero: muerto para siempre", "Spawner");
                }
                return own;
            }
            i -= 1;
        }
        let d: Int32 = ArraySize(this.m_downedBodyIds) - 1;
        while d >= 0 {
            if Equals(this.m_downedBodyIds[d], id) {
                let downedId: Int32 = this.m_downedNemesisIds[d];
                let downedKind: String = d < ArraySize(this.m_downedKinds) ? this.m_downedKinds[d] : "knockout";
                this.ForgetDowned(d);
                if Equals(downedKind, "knockout") {
                    ArrayPush(this.m_lateArrestIds, downedId);
                    GRDebugLog(this.GetGameInstance(), "Maletero: Nemesis #" + IntToString(downedId) + " (derribo ya resuelto) metido en el maletero: arrestado", "Spawner");
                } else {
                    ArrayPush(this.m_lateConfirmIds, downedId);
                    GRDebugLog(this.GetGameInstance(), "Maletero: Nemesis #" + IntToString(downedId) + " (muerte ya resuelta) metido en el maletero: muerto para siempre", "Spawner");
                }
                return own;
            }
            d -= 1;
        }
        if own {
            GRDebugLog(this.GetGameInstance(), "Maletero: " + label + " (pandillero comun, spawn propio) metido en el maletero: cuenta como muerto, se borra", "Spawner");
        }
        return own;
    }

    public func ScheduleTrunkDelete(id: EntityID) {
        if !ArrayContains(this.m_trunkDeleteIds, id) {
            ArrayPush(this.m_trunkDeleteIds, id);
            ArrayPush(this.m_trunkDeleteAt, this.Now());
        }
    }

    // Deletes the own spawns OnBodyTrunked took out of a trunk: once the body is no longer mounted (the unmount went
    // through, so the car's trunk slot is free again), or after 3 s regardless.
    private func TickTrunkDeletes() {
        let i: Int32 = ArraySize(this.m_trunkDeleteIds) - 1;
        if i < 0 {
            return;
        }
        let facility: ref<IMountingFacility> = GameInstance.GetMountingFacility(this.GetGameInstance());
        while i >= 0 {
            let id: EntityID = this.m_trunkDeleteIds[i];
            let waited: Float = this.Now() - this.m_trunkDeleteAt[i];
            let mounted: Bool = facility.IsMountedToAnything(id);
            if !mounted || waited >= 3.0 {
                let left: Int32 = this.LeftoverIndex(id);
                // TickLeftovers may already have removed it once it left the trunk.
                if IsDefined(GameInstance.FindEntityByID(this.GetGameInstance(), id)) {
                    GameInstance.GetDynamicEntitySystem().DeleteEntity(id);
                }
                if left >= 0 {
                    this.RemoveLeftover(left);
                }
                // 2026-12-11 (RedFalcon: the Animals stronghold never fell after Wrecker #207 was arrested in a trunk):
                // same trap as Vanish (2026-11-29). A knocked-out body gets no Dead event, so once deleted it was neither
                // found nor confirmed dead, and AllNemesesNeutralized / CountStanding waited on it forever.
                if !ArrayContains(this.m_confirmedDead, id) {
                    ArrayPush(this.m_confirmedDead, id);
                }
                GRDebugLog(this.GetGameInstance(), "Maletero: " + EntityID.ToDebugString(id) + " borrado" + (mounted ? " (seguia montado tras 3 s)" : ""), "Spawner");
                ArrayErase(this.m_trunkDeleteIds, i);
                ArrayErase(this.m_trunkDeleteAt, i);
            }
            i -= 1;
        }
    }

    public func DrainBountyDeaths(bounties: ref<GRBounties>) {
        while ArraySize(this.m_bountyIds) > 0 {
            let id: Int32 = this.m_bountyIds[0];
            let kind: String = this.m_bountyKinds[0];
            let cause: String = this.m_bountyCauses[0];
            let lair: Bool = this.m_bountyLairs[0];
            ArrayErase(this.m_bountyIds, 0);
            ArrayErase(this.m_bountyKinds, 0);
            ArrayErase(this.m_bountyCauses, 0);
            ArrayErase(this.m_bountyLairs, 0);
            bounties.OnDeath(id, kind, cause, lair);
        }
    }

    public func ClearDeaths() {
        ArrayClear(this.m_deaths);
        ArrayClear(this.m_deathKinds);
        ArrayClear(this.m_deathCauses);
        ArrayClear(this.m_deathEntityIDs);
        ArrayClear(this.m_deathSince);
    }

    public func GetAppearanceReportCount() -> Int32 {
        return ArraySize(this.m_appearanceReports);
    }

    public func GetAppearanceReport(index: Int32) -> String {
        return this.m_appearanceReports[index];
    }

    public func ClearAppearanceReports() {
        ArrayClear(this.m_appearanceReports);
    }

    // ---- 2026-12-14 raid convoy (Badlands Militech raids). Seat table + overview: RaidConvoy.reds. ----
    public func SetRaidGang(gang: String) {
        this.m_raidGang = gang;
    }

    public func SetHuntSize(size: Int32, boss: Bool) {
        this.m_huntSize = size;
        this.m_huntBoss = boss;
    }

    // Hunt tiers, the shape of a gang convoy fight's side: 2 Weak, 1 tougher lead last (standing in for the rival
    // Nemesis: Rare, Elite against a boss), the rest Normal. 0 Weak, 1 Normal, 2 Rare, 3 Elite.
    private func HuntTier(i: Int32, total: Int32, boss: Bool) -> Int32 {
        if i == total - 1 {
            return boss ? 3 : 2;
        }
        return i < 2 ? 0 : 1;
    }

    public func SetRaidConvoyCars(cars: String) {
        // "record|appearance,record|appearance" for the gang side (init.lua, Vehicles.raidCars).
        this.m_convoyGangCars = cars;
    }

    // 2026-12-14 Militech stat sheet (dev button, level 59): ranger1 Weak 345 hp / 0.75; ranger2, androids Normal 460 /
    // 0.90; tech, shotgunner, officer Rare/Officer 690 / 1.10; crusher shotgunner Elite 924 / 50 armor / 1.25; HMG
    // gunner Elite 690 / 100 armor / 0.83. RedFalcon: "no sniper as these tend to be close quarters. otherwise sounds
    // good": base troopers are Normal (matching the gang's escorts), random from the ajax / omaha rangers and the two
    // androids; the tougher one is a random Rare (tech, shotgunner, officer); against a boss one Rare + one Elite
    // (crusher shotgunner or HMG gunner). All plain vanilla records (the police-reaction copies made the SUVs veer).
    private func MilitechRaiders(policeRecords: String, escortRecords: String) -> String {
        let count: Int32 = 3;
        if StrLen(policeRecords) > 0 {
            // A local first: ArraySize() on a call result silently returns 0 (see War.reds GangCount).
            let asked: array<String> = StrSplit(policeRecords, ",");
            count = ArraySize(asked);
        }
        // 2026-12-14 (RedFalcon: "let's match the number of gangmembers -1 minimum 4 and 1 tougher type and 2 for
        // boss"): troopers = gang size (Nemesis + escorts) - 1, at least 4. The NCPD list is 2 + rank, so 5+ = boss.
        let gang: Int32 = 1;
        if StrLen(escortRecords) > 0 {
            let escorts: array<String> = StrSplit(escortRecords, ",");
            gang += ArraySize(escorts);
        }
        // 2026-12-14 (RedFalcon: "let's add one more normal to each militech roll"): +1, and it lands in the Normal
        // slots (Weak first, the tougher ones last). Usual raid: 2 Weak + 3 Normal + 1 Rare = 6, 3 per SUV.
        let total: Int32 = Max(4, gang - 1) + 1;
        let boss: Bool = count >= 5;
        let sized: Bool = this.m_huntSize > 0;
        if sized {
            total = this.m_huntSize;
            boss = this.m_huntBoss;
        }
        let basePool: array<String> = [
            "Character.bls_se_militech_ranger2_ranged2_ajax_ma",
            "Character.bls_se_militech_ranger2_ranged2_omaha_ma",
            "Character.bls_se_militech_android_android2_ajax_ma",
            "Character.bls_se_militech_android_android2_crusher_ma"
        ];
        let rarePool: array<String> = [
            "Character.bls_se_militech_tech_franged2_omaha_ma_rare",
            "Character.bls_se_militech_enforcer2_shotgun2_tactician_mah_rare",
            "Character.militech_officer_officer_omaha_ma"
        ];
        // 2026-12-14 (RedFalcon: "now militech is too strong, barely. maybe we can mix in a couple weaks as well?"):
        // the first 2 base troopers (1 against a boss) are Weak rangers (345 hp, 0.75 accuracy).
        let weakPool: array<String> = [
            "Character.bls_se_militech_ranger1_ranged1_saratoga_ma",
            "Character.militech_ranger1_ranged1_lexington_ma"
        ];
        let weak: Int32 = sized ? 2 : (boss ? 1 : 2);
        let elitePool: array<String> = [
            "Character.bls_se_militech_soldier3_shotgun3_crusher_mah_elite",
            "Character.bls_se_militech_enforcer3_gunner3_HMG_mb_elite"
        ];
        let tougher: Int32 = sized ? 1 : (boss ? 2 : 1);
        // 2026-12-14 (RedFalcon: "it was a lot of androids. Let's limit it to max 2 androids. 1 on smaller groups"):
        // at most 2 androids, 1 when there are only 4 troopers. The androids are the last two entries of basePool.
        let androidCap: Int32 = total >= 5 ? 2 : 1;
        let androids: Int32 = 0;
        let result: String = "";
        let i: Int32 = 0;
        while i < total {
            let rec: String;
            if i < Min(weak, total - tougher) {
                rec = weakPool[Min(RandRange(0, ArraySize(weakPool)), ArraySize(weakPool) - 1)];
            } else if i < total - tougher {
                let pick: Int32 = Min(RandRange(0, ArraySize(basePool)), ArraySize(basePool) - 1);
                if pick >= 2 {
                    if androids >= androidCap {
                        pick = Min(RandRange(0, 2), 1);
                    } else {
                        androids += 1;
                    }
                }
                rec = basePool[pick];
            } else if boss && i == total - 1 {
                rec = elitePool[Min(RandRange(0, ArraySize(elitePool)), ArraySize(elitePool) - 1)];
            } else {
                rec = rarePool[Min(RandRange(0, ArraySize(rarePool)), ArraySize(rarePool) - 1)];
            }
            result += (i > 0 ? "," : "") + rec;
            i += 1;
        }
        return result;
    }

    // The chasers' car model for a car raid (both cars the same model, like Militech's SUVs). NCPD / Barghest records
    // from the CET vehicle export (Other/gang vehicles/gang_vehicles_export.csv), plain variants, all 4-seaters
    // (Supron per the seat test, GRConvoySeats).
    private func RaidCarRecord(force: String) -> String {
        if Equals(force, "NCPD") {
            let police: array<String> = [
                "Vehicle.v_standard2_villefort_cortes_police",
                "Vehicle.v_standard2_archer_hella_police",
                "Vehicle.v_standard3_chevalier_emperor_police"
            ];
            return police[Min(RandRange(0, ArraySize(police)), ArraySize(police) - 1)];
        }
        if Equals(force, "Barghest") {
            let kurtz: array<String> = [
                "Vehicle.v_standard2_archer_hella_kurtz",
                "Vehicle.v_standard3_mahir_supron_kurtz"
            ];
            return kurtz[Min(RandRange(0, ArraySize(kurtz)), ArraySize(kurtz) - 1)];
        }
        return this.MilitechCarRecord();
    }

    private func MilitechCarRecord() -> String {
        let pool: array<String> = [
            "Vehicle.v_standard3_chevalier_emperor_militech",
            "Vehicle.v_standard3_chevalier_emperor_militech_wasteland_prevention",
            "Vehicle.v_standard3_chevalier_emperor_militech_wasteland_prevention_2",
            "Vehicle.v_standard3_chevalier_emperor_militech_wasteland_heavy_prevention",
            "Vehicle.v_standard3_chevalier_emperor_militech_border_prevention"
        ];
        return pool[Min(RandRange(0, ArraySize(pool)), ArraySize(pool) - 1)];
    }

    public func IsConvoyActive() -> Bool {
        return this.m_convoyActive;
    }

    // True while this NPC is still riding in a convoy car: its raid hostility waits until it gets out (combat in the car
    // would make the crew bail out straight away).
    private func ConvoyHoldsHostility(id: EntityID) -> Bool {
        if !this.m_convoyActive {
            return false;
        }
        let i: Int32 = 0;
        while i < ArraySize(this.m_convoyRiderIDs) {
            if this.m_convoyRiderIDs[i] == id {
                return !this.m_convoyRiderOut[i];
            }
            i += 1;
        }
        return false;
    }

    // A free spot for a car at `pos` facing `fwd`: no static or vehicle overlap, on the ground. Tries the point, then 4 m
    // to either side.
    // 2026-12-14 test 23:01 (raid #519, RedFalcon: "one of the scavs spawned on the roof of a trailer. we need similar
    // checks as we do for strongholds"): GroundNear takes the highest hit, so a trailer roof counted as ground; gang car 3
    // spawned on it, never moved, and its crew got out up there. The ground under a car spot must now be (1) no more than
    // 1.5 m above the terrain below it, where there is terrain (roads sit right on it; roofs, trailers and containers
    // don't), and (2) on the human navmesh within 1.5 m, the same navmesh the stronghold guard spots use (objects have
    // none).
    // 0 = fine, 1 = raised (roof/trailer: 1.5+ m above the terrain), 2 = no human navmesh there (only checked if `needNav`).
    // 2026-12-15 (raid at 00:44, all 9 open-field rejects were here): spawns skip the navmesh part; rescues keep it.
    private func CarGroundIsReal(xy: Vector4, refZ: Float, groundZ: Float, needNav: Bool) -> Int32 {
        let spatial: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
        let from: Vector4 = new Vector4(xy.X, xy.Y, MaxF(refZ, groundZ) + 6.0, 1.0);
        let to: Vector4 = new Vector4(xy.X, xy.Y, MinF(refZ, groundZ) - 10.0, 1.0);
        let hitTerrain: TraceResult;
        this.m_spotDetail = "";
        if spatial.SyncRaycastByCollisionGroup(from, to, n"Terrain", hitTerrain, true, false) && groundZ - hitTerrain.position.Z > 1.5 {
            this.m_spotDetail = "superficie " + FloatToStringPrec(groundZ - hitTerrain.position.Z, 1) + " m sobre el terreno (max 1.5)";
            return 1;
        }
        if !needNav {
            return 0;
        }
        let probe: Vector4 = new Vector4(xy.X, xy.Y, groundZ + 1.0, 1.0);
        let nav: Vector4 = GameInstance.GetNavigationSystem(this.GetGameInstance()).GetNearestNavmeshPointBelowOnlyHumanNavmesh(probe, 2.5, 5);
        if Vector4.IsZero(nav) || AbsF(nav.Z - groundZ) > 1.5 || Vector4.Distance2D(nav, xy) > 2.0 {
            this.m_spotDetail = Vector4.IsZero(nav) ? "sin navmesh a 2.5 m" : "navmesh a " + FloatToStringPrec(Vector4.Distance2D(nav, xy), 1) + " m de lado, " + FloatToStringPrec(nav.Z - groundZ, 1) + " m de alto";
            return 2;
        }
        return 0;
    }

    // True if the ground under the car's four corners (2.4 m ahead/behind, 1.0 m to each side) is found and within `tolerance`
    // of the centre's ground height: no corner over a drop or dug into a rise.
    private func CarSpotIsFlat(xy: Vector4, groundZ: Float, fwd: Vector4, side: Vector4, tolerance: Float) -> Bool {
        let f: Vector4 = Vector4.Normalize(fwd);
        let s: Vector4 = Vector4.Normalize(side);
        let along: array<Float> = [2.4, -2.4];
        let across: array<Float> = [1.0, -1.0];
        for a in along {
            for c in across {
                let corner: Vector4 = xy + f * a + s * c;
                let cz: Float;
                if !this.GroundNear(corner, groundZ, tolerance + 1.5, cz) {
                    this.m_spotDetail = "esquina (" + FloatToStringPrec(a, 1) + ", " + FloatToStringPrec(c, 1) + ") sin suelo";
                    return false;
                }
                if AbsF(cz - groundZ) > tolerance {
                    this.m_spotDetail = "esquina (" + FloatToStringPrec(a, 1) + ", " + FloatToStringPrec(c, 1) + ") a " + FloatToStringPrec(cz - groundZ, 2) + " m (max " + FloatToStringPrec(tolerance, 1) + ")";
                    return false;
                }
            }
        }
        return true;
    }

    private func SpotRejectNote(kind: String, xy: Vector4, refZ: Float, detail: String) {
        if ArraySize(this.m_spotRejectLog) >= 15 {
            this.m_spotRejectMore += 1;
            return;
        }
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        let dv: String = IsDefined(player) ? IntToString(Cast<Int32>(Vector4.Distance2D(xy, player.GetWorldPosition()))) + " m de V, " : "";
        ArrayPush(this.m_spotRejectLog, "[" + this.m_spotStage + "] " + kind + " en (" + IntToString(Cast<Int32>(xy.X)) + ", " + IntToString(Cast<Int32>(xy.Y)) + ") "
            + dv + "altura ref " + FloatToStringPrec(refZ, 1) + (StrLen(detail) > 0 ? " | " + detail : ""));
    }

    // Why GroundNear found nothing: looks 40 m up and down. Nothing at all = collision not loaded (or a hole); a hit =
    // the ground is at another level than the lane/reference height.
    private func SpotNoGroundDetail(xy: Vector4, refZ: Float) -> String {
        let spatial: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
        let from: Vector4 = new Vector4(xy.X, xy.Y, refZ + 40.0, 1.0);
        let to: Vector4 = new Vector4(xy.X, xy.Y, refZ - 40.0, 1.0);
        let hitStatic: TraceResult;
        let hitTerrain: TraceResult;
        let s: Bool = spatial.SyncRaycastByCollisionGroup(from, to, n"Static", hitStatic, true, false);
        let t: Bool = spatial.SyncRaycastByCollisionGroup(from, to, n"Terrain", hitTerrain, true, false);
        if !s && !t {
            return "nada en +-40 m (colision sin cargar o hueco)";
        }
        return "a +-40 m: estatico " + (s ? FloatToStringPrec(hitStatic.position.Z - refZ, 1) + " m" : "no") + ", terreno " + (t ? FloatToStringPrec(hitTerrain.position.Z - refZ, 1) + " m" : "no")
            + " (otro nivel)";
    }

    private func SpotRejectPrint(label: String) {
        let gi: GameInstance = this.GetGameInstance();
        for line in this.m_spotRejectLog {
            GRDebugLog(gi, label + ": rechazo " + line, "Spawner");
        }
        if this.m_spotRejectMore > 0 {
            GRDebugLog(gi, label + ": ... y " + IntToString(this.m_spotRejectMore) + " rechazos mas", "Spawner");
        }
    }

    private func ConvoyCarSpot(pos: Vector4, refZ: Float, fwd: Vector4, strict: Bool, out spot: Vector4) -> Bool {
        let spatial: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
        let side: Vector4 = Vector4.RotateAxis(fwd, new Vector4(0.0, 0.0, 1.0, 0.0), Pi() / 2.0);
        let offsets: array<Float> = [0.0, 4.0, -4.0];
        let box: Vector4 = new Vector4(1.2, 2.6, 0.9, 0.0);
        let rotation: EulerAngles = Quaternion.ToEulerAngles(Quaternion.BuildFromDirectionVector(fwd));
        for off in offsets {
            let xy: Vector4 = pos + side * off;
            let groundZ: Float;
            if ArraySize(this.m_spotRejects) < 6 {
                ArrayResize(this.m_spotRejects, 6);
            }
            let real: Int32 = -1;
            if this.GroundNear(xy, refZ, 6.0, groundZ) {
                real = this.CarGroundIsReal(xy, refZ, groundZ, strict);
            }
            if real < 0 {
                this.m_spotRejects[0] += 1;
                this.SpotRejectNote("sin suelo", xy, refZ, this.SpotNoGroundDetail(xy, refZ));
            } else if real == 1 {
                this.m_spotRejects[1] += 1;
                this.SpotRejectNote("suelo elevado", xy, refZ, this.m_spotDetail);
            } else if real == 2 {
                this.m_spotRejects[5] += 1;
                this.SpotRejectNote("sin navmesh", xy, refZ, this.m_spotDetail);
            } else {
                let query: Vector4 = new Vector4(xy.X, xy.Y, groundZ + box.Z + 0.3, 1.0);
                let hitStatic: TraceResult;
                let hitVehicle: TraceResult;
                // 2026-12-15 raid #525 (RedFalcon: "it seemed like it teleported it somewhere unsafe and killed them all"):
                // the box test skipped the Terrain group and only the centre's ground was measured, so on a Badlands slope
                // a rescued SUV could land partly inside the hill and wreck its crew. Now the box must also clear the
                // terrain, and the ground under all four corners must be within 0.6 m of the centre's.
                // 2026-12-15 (RedFalcon: "let's get rid of or loosen that .6 limit because where i could spawn offroad
                // before they spawned on foot"): strict (rescue teleports, crew inside) keeps the box 0.3 m up and corners
                // within 0.6 m; spawns raise the terrain box to 0.8 m up and allow 1.5 m at the corners.
                let hitTerrain: TraceResult;
                let terrainQuery: Vector4 = new Vector4(xy.X, xy.Y, groundZ + box.Z + (strict ? 0.3 : 0.8), 1.0);
                if !spatial.Overlap(box, query, rotation, n"Static", hitStatic) && !spatial.Overlap(box, query, rotation, n"Vehicle", hitVehicle)
                    && !spatial.Overlap(box, terrainQuery, rotation, n"Terrain", hitTerrain) && this.CarSpotIsFlat(xy, groundZ, fwd, side, strict ? 0.6 : 1.5) {
                    spot = new Vector4(xy.X, xy.Y, groundZ + 0.3, 1.0);
                    return true;
                }
                let gz: String = "suelo " + FloatToStringPrec(groundZ - refZ, 1) + " m";
                if spatial.Overlap(box, query, rotation, n"Static", hitStatic) {
                    this.m_spotRejects[2] += 1;
                    this.SpotRejectNote("bloqueado (estatico)", xy, refZ, gz);
                } else if spatial.Overlap(box, query, rotation, n"Vehicle", hitVehicle) {
                    this.m_spotRejects[2] += 1;
                    this.SpotRejectNote("bloqueado (vehiculo)", xy, refZ, gz);
                } else if spatial.Overlap(box, terrainQuery, rotation, n"Terrain", hitTerrain) {
                    this.m_spotRejects[3] += 1;
                    this.SpotRejectNote("terreno en la caja", xy, refZ, gz);
                } else {
                    this.m_spotRejects[4] += 1;
                    this.SpotRejectNote("pendiente", xy, refZ, gz + ", " + this.m_spotDetail);
                }
            }
        }
        return false;
    }

    private func ConvoySpawnCar(record: String, appearance: String, pos: Vector4, orientation: Quaternion) -> EntityID {
        let spec: ref<DynamicEntitySpec> = new DynamicEntitySpec();
        spec.recordID = TDBID.Create(record);
        if StrLen(appearance) > 0 {
            spec.appearanceName = StringToName(appearance);
        }
        spec.position = pos;
        spec.orientation = orientation;
        spec.persistState = false;
        spec.persistSpawn = false;
        // Like the chase car: kept loaded while it drives in from 90-160 m.
        spec.alwaysSpawned = true;
        spec.spawnInView = true;
        spec.active = true;
        ArrayPush(spec.tags, n"GangRetaliation");
        return GameInstance.GetDynamicEntitySystem().CreateEntity(spec);
    }

    private func ConvoyAddCar(id: EntityID, side: Int32, name: String, pos: Vector4) -> Int32 {
        ArrayPush(this.m_convoyCars, id);
        ArrayPush(this.m_convoyCarSide, side);
        ArrayPush(this.m_convoyCarState, 1);
        ArrayPush(this.m_convoyCarTime, this.Now());
        ArrayPush(this.m_convoyCarNearest, 9999.0);
        ArrayPush(this.m_convoyCarLastPos, pos);
        ArrayPush(this.m_convoyCarStill, 0.0);
        ArrayPush(this.m_convoyCarBestTo, 99999.0);
        ArrayPush(this.m_convoyCarFollowMode, false);
        ArrayPush(this.m_convoyCarChainOff, false);
        ArrayPush(this.m_convoyCarChainAt, 0.0);
        ArrayPush(this.m_convoyCarRam, false);
        ArrayPush(this.m_convoyCarLeadNow, -1);
        ArrayPush(this.m_convoyCarDetour, 0.0);
        let noPrey: EntityID;
        ArrayPush(this.m_convoyCarPrey, noPrey);
        ArrayPush(this.m_convoyCarRamAhead, 0.0);
        ArrayPush(this.m_convoyCarAim, noPrey);
        ArrayPush(this.m_convoyCarFanSpot, Vector4.EmptyVector());
        ArrayPush(this.m_convoyCarBarrel, false);
        ArrayPush(this.m_convoyCarFlipAt, 0.0);
        ArrayPush(this.m_convoyCarBestAt, this.Now());
        ArrayPush(this.m_convoyCarName, name);
        ArrayPush(this.m_convoyCarCheckAt, 0.0);
        ArrayPush(this.m_convoyCarWaitWhy, "");
        ArrayPush(this.m_convoyCarRescues, 0);
        ArrayPush(this.m_convoyCarCheckDist, 9999.0);
        return ArraySize(this.m_convoyCars) - 1;
    }

    private func ConvoyAddRider(car: Int32, seat: CName) {
        let n: Int32 = ArraySize(this.m_entityIDs);
        if n == 0 {
            return;
        }
        ArrayPush(this.m_convoyRiderIDs, this.m_entityIDs[n - 1]);
        ArrayPush(this.m_convoyRiderCar, car);
        ArrayPush(this.m_convoyRiderSeat, seat);
        ArrayPush(this.m_convoyRiderOut, false);
    }

    private func ConvoyClear() {
        this.ConvoyDeleteMarker();
        this.m_convoyActive = false;
        ArrayClear(this.m_convoyCars);
        ArrayClear(this.m_convoyCarSide);
        ArrayClear(this.m_convoyCarState);
        ArrayClear(this.m_convoyCarTime);
        ArrayClear(this.m_convoyCarNearest);
        ArrayClear(this.m_convoyCarLastPos);
        ArrayClear(this.m_convoyCarStill);
        ArrayClear(this.m_convoyCarBestTo);
        ArrayClear(this.m_convoyCarFollowMode);
        ArrayClear(this.m_convoyCarChainOff);
        ArrayClear(this.m_convoyCarChainAt);
        ArrayClear(this.m_convoyCarRam);
        ArrayClear(this.m_convoyCarLeadNow);
        ArrayClear(this.m_convoyCarDetour);
        ArrayClear(this.m_convoyCarPrey);
        ArrayClear(this.m_convoyCarRamAhead);
        ArrayClear(this.m_convoyCarAim);
        ArrayClear(this.m_convoyCarFanSpot);
        ArrayClear(this.m_convoyCarBarrel);
        ArrayClear(this.m_convoyCarFlipAt);
        ArrayClear(this.m_convoyCarBestAt);
        ArrayClear(this.m_convoyCarName);
        ArrayClear(this.m_convoyCarCheckAt);
        ArrayClear(this.m_convoyCarWaitWhy);
        ArrayClear(this.m_convoyCarRescues);
        ArrayClear(this.m_convoyRescueSpots);
        ArrayClear(this.m_convoyRescueSpotCar);
        ArrayClear(this.m_convoyCarCheckDist);
        ArrayClear(this.m_convoyRiderIDs);
        ArrayClear(this.m_convoyRiderCar);
        ArrayClear(this.m_convoyRiderSeat);
        ArrayClear(this.m_convoyRiderOut);
        ArrayClear(this.m_convoyFootRecords);
        ArrayClear(this.m_convoyFootCar);
    }

    // Cars stay behind as leftovers (deleted once V doesn't see them), like the ambush car.
    private func ConvoyLeaveCars() {
        for id in this.m_convoyCars {
            if EntityID.IsDefined(id) {
                this.AddLeftover(id, 0, "");
            }
        }
        this.ConvoyClear();
    }

    // How many of `carRecords` one side needs for `people` riders (seat counts from GRConvoySeats, at most all of them).
    private func ConvoyCarsNeeded(carRecords: array<String>, people: Int32) -> Int32 {
        let left: Int32 = people;
        let used: Int32 = 0;
        while used < ArraySize(carRecords) && left > 0 {
            let seats: array<CName> = GRConvoySeats(carRecords[used]);
            left -= ArraySize(seats);
            used += 1;
        }
        return used;
    }

    // 2026-12-15 (RedFalcon: "so we can use 2-3 seaters with a 4 seater if the count is like 5 or 6" / "wraiths and tyger
    // claws could use their two seaters also for raids 5 or under"): picks the 1-2 cars of `records` (shuffled by
    // init.lua, each model listed twice) that seat `people`: one car if any fits, else two; among those the fewest
    // seats (2 riders take a 2-seater, 5-6 a 4-seater + a 2-seater). Nothing fits: the two biggest. Returns indices.
    private func ConvoyFitPick(records: array<String>, people: Int32) -> array<Int32> {
        let n: Int32 = ArraySize(records);
        let seats: array<Int32>;
        for rec in records {
            let list: array<CName> = GRConvoySeats(rec);
            ArrayPush(seats, ArraySize(list));
        }
        let best: array<Int32>;
        let bestSeats: Int32 = 1000;
        let i: Int32 = 0;
        while i < n {
            if seats[i] >= people && seats[i] < bestSeats {
                best = [i];
                bestSeats = seats[i];
            }
            i += 1;
        }
        if ArraySize(best) > 0 {
            return best;
        }
        let big: array<Int32>;
        let bigSeats: Int32 = -1;
        i = 0;
        while i < n {
            let j: Int32 = i + 1;
            while j < n {
                let t: Int32 = seats[i] + seats[j];
                if t >= people && t < bestSeats {
                    best = [i, j];
                    bestSeats = t;
                }
                if t > bigSeats {
                    big = [i, j];
                    bigSeats = t;
                }
                j += 1;
            }
            i += 1;
        }
        if ArraySize(best) > 0 {
            return best;
        }
        if ArraySize(big) > 0 {
            return big;
        }
        return [0];
    }

    // Finds a free spot for each of `count` cars along the line behind `anchor` (from `back` m, 6 m steps, 3 tries per
    // car, 12 m between cars). Nothing is spawned here. 2026-12-14: the first version spawned car by car and deleted
    // everything again when a later car didn't fit; the game crashed right then (RedFalcon's first test), so now every
    // spot is found before anything spawns.
    // 2026-12-15 (RedFalcon: "should there be a little wiggle room on where they spawn behind instead of in a straight
    // line?" / "makes sense to me"): on a road the column now follows the lane back from the first car (each car on the
    // lane, facing along it), since the cars that froze at spawn were the rear ones, which a straight line puts off the
    // road on any bend. Off the lane (or off-road raids) it falls back to the straight line.
    private func ConvoyPlanSpots(count: Int32, anchor: Vector4, fwd: Vector4, back: Float, onLane: Bool, avoid: array<Vector4>, out spots: array<Vector4>, out dirs: array<Vector4>) -> Float {
        let at: Float = back;
        let c: Int32 = 0;
        while c < count {
            let spot: Vector4;
            let dir: Vector4 = fwd;
            let placed: Bool = false;
            let tries: Int32 = 0;
            let viaLane: Bool = false;
            while !placed && tries < 3 {
                let lanePos: Vector4;
                let laneDir: Vector4;
                if onLane && this.LaneWalkBack(anchor, fwd, at, lanePos, laneDir) {
                    dir = laneDir;
                    viaLane = true;
                    placed = this.ConvoyCarSpot(lanePos, lanePos.Z, laneDir, false, spot);
                    // 2026-12-16 convoy war #469 vs #301 (RedFalcon: "gang vs gang cars didnt feel as reckless"): the
                    // clearance check can shift a car 4 m sideways, and Tyger Claws car 3 ended up off its lane, sat
                    // still with a calm driver and held the whole fight up. A lane spot must still be on a lane.
                    if placed {
                        let laneOff: Float = this.LaneOffset(spot, laneDir);
                        if laneOff < 0.0 || laneOff > 2.5 {
                            this.SpotRejectNote("fuera de carril", spot, spot.Z, laneOff < 0.0 ? "el hueco libre cae fuera de todo carril" : "a " + FloatToStringPrec(laneOff, 1) + " m del carril");
                            placed = false;
                        }
                    }
                } else if onLane {
                    // 2026-12-15 17:28 test (RedFalcon: "yes"): gang car 2 placed off the lane on the straight line never
                    // moved (obstacle ahead, nose 84 deg off). On a road a car goes on its lane or the plan fails, so the
                    // move-forward and other-spot retries take over.
                    this.SpotRejectNote("carril termina", anchor - fwd * at, anchor.Z, "sin carril " + IntToString(Cast<Int32>(at)) + " m atras, no se usa linea recta en carretera");
                    placed = false;
                    tries = 3;
                } else {
                    dir = fwd;
                    viaLane = false;
                    placed = this.ConvoyCarSpot(anchor - fwd * at, anchor.Z, fwd, false, spot);
                }
                // On a hairpin, cars 12 m apart along the road can sit side by side: keep 7 m from every planned spot.
                if placed && (this.ConvoyTooClose(spot, spots) || this.ConvoyTooClose(spot, avoid)) {
                    this.SpotRejectNote("muy cerca de otro auto", spot, spot.Z, "menos de 7 m");
                    placed = false;
                }
                if !placed {
                    at += 6.0;
                }
                tries += 1;
            }
            if !placed {
                return -1.0;
            }
            if viaLane {
                this.m_convoyLanePlaced += 1;
            } else {
                this.m_convoyLineplaced += 1;
            }
            ArrayPush(spots, spot);
            ArrayPush(dirs, dir);
            at += 12.0;
            c += 1;
        }
        return at;
    }

    // Sideways distance from `pos` to the lane it's on (heading within 45 deg of `dir`); -1 = on no lane.
    private func LaneOffset(pos: Vector4, dir: Vector4) -> Float {
        let p0: Int32;
        let count: Int32;
        let seg: Int32;
        if !this.LaneFind(pos, dir, p0, count, seg) {
            return -1.0;
        }
        let a: Vector4 = this.LaneVertex(p0, seg);
        let b: Vector4 = this.LaneVertex(p0, seg + 1);
        let ab: Vector4 = b - a;
        let len2: Float = ab.X * ab.X + ab.Y * ab.Y;
        let t: Float = ClampF(((pos.X - a.X) * ab.X + (pos.Y - a.Y) * ab.Y) / len2, 0.0, 1.0);
        return Vector4.Distance2D(a + ab * t, pos);
    }

    // 2026-12-15 (RedFalcon: "figure out the no spawn tho"): convoy cars in four runs (11:33, 12:22, 12:45, 12:53) drove
    // 30-40 m and stopped while the car ahead kept going. What is in front of a stopped car: a ray 1 m up along its nose
    // (Static / Vehicle, 10 m), the nearest other convoy car, the lane offset, the driver's state and heading vs the marker.
    private func ConvoyStallProbe(car: Int32, vehicle: ref<VehicleObject>) -> String {
        let gi: GameInstance = this.GetGameInstance();
        let spatial: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(gi);
        let pos: Vector4 = vehicle.GetWorldPosition();
        let fwd: Vector4 = vehicle.GetWorldForward();
        fwd.Z = 0.0;
        fwd = Vector4.Normalize(fwd);
        let from: Vector4 = pos + fwd * 2.6;
        from.Z += 1.0;
        // 2026-12-15: 25 m (was 10; the packed-street stalls all read "nada a 10 m"), and a vehicle hit says whose it is.
        let to: Vector4 = from + fwd * 25.0;
        let hitS: TraceResult;
        let hitV: TraceResult;
        let ahead: String = "";
        if spatial.SyncRaycastByCollisionGroup(from, to, n"Static", hitS, true, false) {
            ahead += "objeto a " + FloatToStringPrec(Vector4.Distance(from, Cast<Vector4>(hitS.position)), 1) + " m";
        }
        if spatial.SyncRaycastByCollisionGroup(from, to, n"Vehicle", hitV, true, false) {
            let hitPos: Vector4 = Cast<Vector4>(hitV.position);
            let whose: String = "trafico";
            let o: Int32 = 0;
            while o < ArraySize(this.m_convoyCars) {
                let ov: ref<VehicleObject> = this.ConvoyCar(o);
                if o != car && IsDefined(ov) && Vector4.Distance2D(ov.GetWorldPosition(), hitPos) < 3.5 {
                    whose = "auto " + IntToString(o + 1) + " del convoy";
                }
                o += 1;
            }
            ahead += (StrLen(ahead) > 0 ? ", " : "") + "vehiculo (" + whose + ") a " + FloatToStringPrec(Vector4.Distance(from, hitPos), 1) + " m";
        }
        if StrLen(ahead) == 0 {
            ahead = "nada a 25 m";
        }
        let nearest: Float = 9999.0;
        let nearestCar: Int32 = -1;
        let c: Int32 = 0;
        while c < ArraySize(this.m_convoyCars) {
            if c != car {
                let other: ref<VehicleObject> = this.ConvoyCar(c);
                if IsDefined(other) {
                    let d: Float = Vector4.Distance2D(other.GetWorldPosition(), pos);
                    if d < nearest {
                        nearest = d;
                        nearestCar = c;
                    }
                }
            }
            c += 1;
        }
        let driverObj: ref<GameObject> = VehicleComponent.GetDriverMounted(gi, vehicle.GetEntityID());
        let driverNpc: ref<NPCPuppet> = driverObj as NPCPuppet;
        let driverState: String = !IsDefined(driverObj) ? "sin conductor" : (IsDefined(driverNpc) && NPCPuppet.IsInCombat(driverNpc) ? "conductor en combate" : "conductor tranquilo");
        let lane: Float = this.LaneOffset(pos, fwd);
        let toMarker: Vector4 = this.m_convoyMarkerPos - pos;
        toMarker.Z = 0.0;
        return "delante: " + ahead + " | auto del convoy mas cercano: " + (nearestCar >= 0 ? IntToString(nearestCar + 1) + " a " + IntToString(Cast<Int32>(nearest)) + " m" : "ninguno")
            + " | " + (lane < 0.0 ? "fuera de carril" : "a " + FloatToStringPrec(lane, 1) + " m del carril") + " | " + driverState
            + " | morro a " + IntToString(Cast<Int32>(Vector4.GetAngleBetween(fwd, toMarker))) + " grados del marcador";
    }

    private func ConvoyTooClose(spot: Vector4, others: array<Vector4>) -> Bool {
        for o in others {
            if Vector4.Distance2D(o, spot) < 7.0 {
                return true;
            }
        }
        return false;
    }

    // The lane segment `pos` lies on (within 3 m, heading within 45 deg of `fwd`): first point index, point count, segment.
    private func LaneFind(pos: Vector4, fwd: Vector4, out p0: Int32, out count: Int32, out seg: Int32) -> Bool {
        let best: Float = 3.0;
        let found: Bool = false;
        let near: array<Int32> = this.LanesNear(pos, 3.0);
        for i in near {
            let cnt: Int32 = Cast<Int32>(this.m_carLanes[i + 1]);
            let q0: Int32 = i + 2;
            if cnt >= 2 {
                let k: Int32 = 0;
                while k < cnt - 1 {
                    let a: Vector4 = this.LaneVertex(q0, k);
                    let b: Vector4 = this.LaneVertex(q0, k + 1);
                    let ab: Vector4 = b - a;
                    ab.Z = 0.0;
                    let len2: Float = ab.X * ab.X + ab.Y * ab.Y;
                    if len2 > 0.25 && AbsF(a.Z - pos.Z) < 4.0 && Vector4.GetAngleBetween(ab, fwd) < 45.0 {
                        let t: Float = ClampF(((pos.X - a.X) * ab.X + (pos.Y - a.Y) * ab.Y) / len2, 0.0, 1.0);
                        let proj: Vector4 = a + (b - a) * t;
                        let d: Float = Vector4.Distance2D(proj, pos);
                        if d < best {
                            best = d;
                            p0 = q0;
                            count = cnt;
                            seg = k;
                            found = true;
                        }
                    }
                    k += 1;
                }
            }
        }
        return found;
    }

    private func LaneVertex(p0: Int32, k: Int32) -> Vector4 {
        let o: Int32 = p0 + k * 3;
        return new Vector4(this.m_carLanes[o], this.m_carLanes[o + 1], this.m_carLanes[o + 2], 1.0);
    }

    // A lane whose last point is where `cur` is (within 3 m across, 3 m up/down) and whose last segment keeps roughly the
    // same heading (within 60 deg of `dir`): the lane that feeds into this one.
    private func LaneFindPrev(cur: Vector4, dir: Vector4, skip: Int32, out p0: Int32, out count: Int32) -> Bool {
        let best: Float = 3.0;
        let found: Bool = false;
        let near: array<Int32> = this.LanesNear(cur, 3.0);
        for i in near {
            let cnt: Int32 = Cast<Int32>(this.m_carLanes[i + 1]);
            let q0: Int32 = i + 2;
            if cnt >= 2 {
                if q0 != skip {
                    let last: Vector4 = this.LaneVertex(q0, cnt - 1);
                    let d: Float = Vector4.Distance2D(last, cur);
                    if d < best && AbsF(last.Z - cur.Z) < 3.0 {
                        let lastDir: Vector4 = last - this.LaneVertex(q0, cnt - 2);
                        lastDir.Z = 0.0;
                        if Vector4.Length2D(lastDir) > 0.5 && Vector4.GetAngleBetween(lastDir, dir) < 60.0 {
                            best = d;
                            p0 = q0;
                            count = cnt;
                            found = true;
                        }
                    }
                }
            }
        }
        return found;
    }

    // The point `dist` m back along the road from `anchor` (driving direction `fwd`), following the lane and up to 4
    // lanes feeding into it, with the lane's heading there. False if the road can't be followed that far.
    private func LaneWalkBack(anchor: Vector4, fwd: Vector4, dist: Float, out pos: Vector4, out dir: Vector4) -> Bool {
        let p0: Int32;
        let count: Int32;
        let seg: Int32;
        if !this.LaneFind(anchor, fwd, p0, count, seg) {
            return false;
        }
        let a0: Vector4 = this.LaneVertex(p0, seg);
        let b0: Vector4 = this.LaneVertex(p0, seg + 1);
        let ab: Vector4 = b0 - a0;
        let len2: Float = ab.X * ab.X + ab.Y * ab.Y;
        let t: Float = ClampF(((anchor.X - a0.X) * ab.X + (anchor.Y - a0.Y) * ab.Y) / len2, 0.0, 1.0);
        let cur: Vector4 = a0 + ab * t;
        let remaining: Float = dist;
        let hops: Int32 = 0;
        let guard: Int32 = 0;
        while guard < 400 {
            guard += 1;
            let a: Vector4 = this.LaneVertex(p0, seg);
            let b: Vector4 = this.LaneVertex(p0, seg + 1);
            let segDir: Vector4 = b - a;
            segDir.Z = 0.0;
            segDir = Vector4.Normalize(segDir);
            let back: Float = Vector4.Distance2D(cur, a);
            if remaining <= back {
                let f: Float = back > 0.01 ? remaining / back : 0.0;
                pos = cur + (a - cur) * f;
                pos.W = 1.0;
                dir = segDir;
                return true;
            }
            remaining -= back;
            cur = a;
            seg -= 1;
            if seg < 0 {
                let np0: Int32;
                let ncount: Int32;
                if hops >= 4 || !this.LaneFindPrev(cur, segDir, p0, np0, ncount) {
                    return false;
                }
                p0 = np0;
                count = ncount;
                seg = count - 2;
                hops += 1;
            }
        }
        return false;
    }

    // A lane whose first point is where `cur` is (within 3 m across, 3 m up/down) and whose first segment keeps roughly
    // the same heading (within 60 deg of `dir`): the lane this one feeds into.
    private func LaneFindNext(cur: Vector4, dir: Vector4, skip: Int32, out p0: Int32, out count: Int32) -> Bool {
        let best: Float = 3.0;
        let found: Bool = false;
        let near: array<Int32> = this.LanesNear(cur, 3.0);
        for i in near {
            let cnt: Int32 = Cast<Int32>(this.m_carLanes[i + 1]);
            let q0: Int32 = i + 2;
            if cnt >= 2 {
                if q0 != skip {
                    let first: Vector4 = this.LaneVertex(q0, 0);
                    let d: Float = Vector4.Distance2D(first, cur);
                    if d < best && AbsF(first.Z - cur.Z) < 3.0 {
                        let firstDir: Vector4 = this.LaneVertex(q0, 1) - first;
                        firstDir.Z = 0.0;
                        if Vector4.Length2D(firstDir) > 0.5 && Vector4.GetAngleBetween(firstDir, dir) < 60.0 {
                            best = d;
                            p0 = q0;
                            count = cnt;
                            found = true;
                        }
                    }
                }
            }
        }
        return found;
    }

    // The point `dist` m ahead along the road from `anchor` (driving direction `fwd`), following up to 4 lanes it feeds
    // into, with the lane's heading there. LaneWalkBack the other way.
    private func LaneWalkForward(anchor: Vector4, fwd: Vector4, dist: Float, out pos: Vector4, out dir: Vector4) -> Bool {
        let p0: Int32;
        let count: Int32;
        let seg: Int32;
        if !this.LaneFind(anchor, fwd, p0, count, seg) {
            return false;
        }
        let a0: Vector4 = this.LaneVertex(p0, seg);
        let b0: Vector4 = this.LaneVertex(p0, seg + 1);
        let ab: Vector4 = b0 - a0;
        let len2: Float = ab.X * ab.X + ab.Y * ab.Y;
        let t: Float = ClampF(((anchor.X - a0.X) * ab.X + (anchor.Y - a0.Y) * ab.Y) / len2, 0.0, 1.0);
        let cur: Vector4 = a0 + ab * t;
        let remaining: Float = dist;
        let hops: Int32 = 0;
        let guard: Int32 = 0;
        while guard < 400 {
            guard += 1;
            let a: Vector4 = this.LaneVertex(p0, seg);
            let b: Vector4 = this.LaneVertex(p0, seg + 1);
            let segDir: Vector4 = b - a;
            segDir.Z = 0.0;
            segDir = Vector4.Normalize(segDir);
            let ahead: Float = Vector4.Distance2D(cur, b);
            if remaining <= ahead {
                let f: Float = ahead > 0.01 ? remaining / ahead : 0.0;
                pos = cur + (b - cur) * f;
                pos.W = 1.0;
                dir = segDir;
                return true;
            }
            remaining -= ahead;
            cur = b;
            seg += 1;
            if seg > count - 2 {
                let np0: Int32;
                let ncount: Int32;
                if hops >= 4 || !this.LaneFindNext(cur, segDir, p0, np0, ncount) {
                    return false;
                }
                p0 = np0;
                count = ncount;
                seg = 0;
                hops += 1;
            }
        }
        return false;
    }

    // Plans the chasing side on a side road: walks the gang's lane ahead of its first car (20-170 m, every 10 m) and, at
    // each point 35-75 m from V, looks for a lane that crosses the route (50-130 deg) and ends within 14 m of it, heading
    // toward it, its end 40 m+ from V. Tries the candidates in random order; the cars go back along that lane from its
    // end (ConvoyPlanSpots). 2026-12-15 (RedFalcon: "closer is ok as if theyre in wait"): junctions only near the
    // drop-off (which sits 25-40 m from V); the first version took any junction 20-70 m ahead of the gang and the
    // chasers drove 130+ m and wandered off.
    private func ConvoyPlanSideRoad(count: Int32, anchor: Vector4, fwd: Vector4, avoid: array<Vector4>, out spots: array<Vector4>, out dirs: array<Vector4>) -> Bool {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        let ends: array<Vector4>;
        let endDirs: array<Vector4>;
        let juncs: array<Vector4>;
        let juncDirs: array<Vector4>;
        let vPos: Vector4 = IsDefined(player) ? player.GetWorldPosition() : anchor;
        let ahead: Float = 20.0;
        while ahead <= 170.0 {
            let p: Vector4;
            let d: Vector4;
            let pv: Float = 0.0;
            let walked: Bool = this.LaneWalkForward(anchor, fwd, ahead, p, d);
            if walked {
                pv = Vector4.Distance2D(p, vPos);
            }
            if walked && pv >= 35.0 && pv <= 75.0 {
                let near: array<Int32> = this.LanesNear(p, 14.0);
                for i in near {
                    let cnt: Int32 = Cast<Int32>(this.m_carLanes[i + 1]);
                    let q0: Int32 = i + 2;
                    if cnt >= 2 {
                        let last: Vector4 = this.LaneVertex(q0, cnt - 1);
                        if Vector4.Distance2D(last, p) < 14.0 && AbsF(last.Z - p.Z) < 3.0 {
                            let ld: Vector4 = last - this.LaneVertex(q0, cnt - 2);
                            ld.Z = 0.0;
                            let toJ: Vector4 = p - last;
                            toJ.Z = 0.0;
                            let cross: Float = Vector4.GetAngleBetween(ld, d);
                            if Vector4.Length2D(ld) > 0.5 && cross > 50.0 && cross < 130.0
                                && (Vector4.Length2D(toJ) < 2.0 || Vector4.GetAngleBetween(ld, toJ) < 60.0)
                                && Vector4.Distance2D(last, vPos) >= 40.0 {
                                ArrayPush(ends, last);
                                ArrayPush(endDirs, Vector4.Normalize(ld));
                                ArrayPush(juncs, p);
                                ArrayPush(juncDirs, d);
                            }
                        }
                    }
                }
            }
            ahead += 10.0;
        }
        let tried: Int32 = 0;
        while ArraySize(ends) > 0 && tried < 6 {
            let k: Int32 = Min(RandRange(0, ArraySize(ends)), ArraySize(ends) - 1);
            ArrayClear(spots);
            ArrayClear(dirs);
            if this.ConvoyPlanSpots(count, ends[k], endDirs[k], 6.0, true, avoid, spots, dirs) >= 0.0 {
                this.m_convoySideRoad = true;
                this.m_convoySideReleased = false;
                this.m_convoySideJunction = juncs[k];
                this.m_convoySideDir = juncDirs[k];
                GRDebugLog(this.GetGameInstance(), "Convoy: perseguidores en calle lateral (cruce a " + IntToString(Cast<Int32>(Vector4.Distance2D(juncs[k], anchor)))
                    + " m por delante de la banda y a " + IntToString(Cast<Int32>(Vector4.Distance2D(juncs[k], vPos))) + " m de V, " + IntToString(ArraySize(ends)) + " calles candidatas, intento " + IntToString(tried + 1) + ")", "Spawner");
                return true;
            }
            ArrayErase(ends, k);
            ArrayErase(endDirs, k);
            ArrayErase(juncs, k);
            ArrayErase(juncDirs, k);
            tried += 1;
        }
        GRDebugLog(this.GetGameInstance(), "Convoy: sin calle lateral (" + (tried == 0 ? "ningun carril cruza la ruta a 35-75 m de V" : IntToString(tried) + " calles probadas, ninguna cabe") + ")", "Spawner");
        ArrayClear(spots);
        ArrayClear(dirs);
        return false;
    }

    // Side-road chasers pull out once a gang car has passed the junction (6 m+) or arrived/got out, AND no gang car still
    // driving is within 40 m short of the junction (so they don't cut into the column); 20 s after the convoy start at
    // the latest. History, 2026-12-15: "every gang car past" (30 s cap) waited out two stalled cars and set off far too
    // late (12:22, cars "all over the place"); "first car past" pulled out into gang cars 2-3 and jammed the junction
    // (12:33, #531 Sixth Street vs #481 Scavengers, nearest gang car 4-11 m, everyone at 0-3 m/s).
    private func ConvoySideRoadHold(car: Int32, now: Float) -> Bool {
        if this.m_convoyCarSide[car] != 1 {
            return false;
        }
        // 2026-12-15 13:01 convoy war (#531 Sixth Street vs #390 Valentinos; RedFalcon: "what happened on this one"): both
        // columns set off together 12 m apart; the chasers caught up (chaser car 3 8 m behind gang car 2 after 6 s), gang
        // car 2 and chaser cars 3 and 5 jammed at ~1 m/s ~100 m from the marker, and gang car 2's crew bailed "fighting on
        // the move", likely rammed. Column chasers now set off 3 s after the first gang car (15 s cap if none does).
        if !this.m_convoySideRoad {
            let goAt: Float = -1.0;
            let g: Int32 = 0;
            while g < ArraySize(this.m_convoyCars) {
                if this.m_convoyCarSide[g] == 0 && this.m_convoyCarState[g] >= 3 && (goAt < 0.0 || this.m_convoyCarTime[g] < goAt) {
                    goAt = this.m_convoyCarTime[g];
                }
                g += 1;
            }
            return goAt < 0.0 ? now - this.m_convoyStart < 15.0 : now < goAt + 3.0;
        }
        if this.m_convoySideReleased {
            return false;
        }
        let passed: Bool = false;
        let closing: Int32 = 0;
        let nearest: Float = 9999.0;
        let g: Int32 = 0;
        while g < ArraySize(this.m_convoyCars) {
            if this.m_convoyCarSide[g] == 0 {
                if this.m_convoyCarState[g] == 4 || StrLen(this.m_convoyCarWaitWhy[g]) > 0 {
                    passed = true;
                } else {
                    let v: ref<VehicleObject> = this.ConvoyCar(g);
                    if IsDefined(v) {
                        let rel: Vector4 = v.GetWorldPosition() - this.m_convoySideJunction;
                        let along: Float = rel.X * this.m_convoySideDir.X + rel.Y * this.m_convoySideDir.Y;
                        if along >= 6.0 {
                            passed = true;
                        } else if along > -40.0 {
                            closing += 1;
                            nearest = MinF(nearest, -along);
                        }
                    }
                }
            }
            g += 1;
        }
        let why: String = "";
        if passed && closing == 0 {
            why = "la banda paso el cruce y no viene nadie a menos de 40 m";
        } else if now - this.m_convoyStart > 20.0 {
            why = "20 s (" + (passed ? "" : "nadie paso, ") + IntToString(closing) + " autos de la banda a menos de 40 m del cruce" + (closing > 0 ? ", el mas cercano a " + IntToString(Cast<Int32>(nearest)) + " m" : "") + ")";
        }
        if StrLen(why) == 0 {
            return true;
        }
        this.m_convoySideReleased = true;
        GRDebugLog(this.GetGameInstance(), "Convoy: perseguidores salen de la calle lateral (" + why + ")", "Spawner");
        return false;
    }

    // Spawns one side: its cars at the planned `spots`, and the riders. `people` = records ("" for the Nemesis slot):
    // the Nemesis sits front right (alone: he drives), the first escort drives, then the back seats. Whoever doesn't fit
    // waits as an on-foot spawn for the side's first car.
    private func ConvoySide(side: Int32, carRecords: array<String>, carApps: array<String>, people: array<String>, nemesisId: Int32,
        nemesisRecord: String, nemesisApp: String, speaker: String, spots: array<Vector4>, dirs: array<Vector4>, fwd: Vector4, maxPerCar: Int32) {
        let orientation: Quaternion = Quaternion.BuildFromDirectionVector(fwd);
        let left: array<String> = people;
        let firstCar: Int32 = -1;
        let c: Int32 = 0;
        while c < ArraySize(spots) && ArraySize(left) > 0 {
            let spot: Vector4 = spots[c];
            let seats: array<CName> = GRConvoySeats(carRecords[c]);
            let carOri: Quaternion = c < ArraySize(dirs) ? Quaternion.BuildFromDirectionVector(dirs[c]) : orientation;
            let id: EntityID = this.ConvoySpawnCar(carRecords[c], carApps[c], spot, carOri);
            let spawnDir: Vector4 = c < ArraySize(dirs) ? dirs[c] : fwd;
            let laneOff: Float = this.LaneOffset(spot, spawnDir);
            GRDebugLog(this.GetGameInstance(), "Convoy: lado " + IntToString(side) + " auto " + carRecords[c] + " creado=" + ToString(EntityID.IsDefined(id))
                + ", " + IntToString(ArraySize(left)) + " por sentar, " + (laneOff < 0.0 ? "fuera de carril" : "a " + FloatToStringPrec(laneOff, 1) + " m del carril"), "Spawner");
            if EntityID.IsDefined(id) {
                let car: Int32 = this.ConvoyAddCar(id, side, carRecords[c], spot);
                if firstCar < 0 {
                    firstCar = car;
                }
                let riders: Int32 = Min(ArraySize(seats), ArraySize(left));
                if maxPerCar > 0 {
                    riders = Min(riders, maxPerCar);
                }
                // 2026-12-14 (RedFalcon: "i'd say no android drivers tho"): the first rider seated takes the driver's
                // seat, so an android there swaps places with the next non-android still waiting.
                if StrContains(left[0], "android") {
                    let sw: Int32 = 1;
                    while sw < ArraySize(left) {
                        if !Equals(left[sw], "") && !StrContains(left[sw], "android") {
                            let droid: String = left[0];
                            left[0] = left[sw];
                            left[sw] = droid;
                            sw = ArraySize(left);
                        }
                        sw += 1;
                    }
                }
                let hasNemesis: Bool = Equals(left[0], "");
                let escortSeats: array<CName>;
                let allSeats: array<CName> = [n"seat_front_left", n"seat_front_right", n"seat_back_left", n"seat_back_right"];
                for seatName in allSeats {
                    if GRHasSeat(seats, seatName) && !(hasNemesis && Equals(seatName, n"seat_front_right")) {
                        ArrayPush(escortSeats, seatName);
                    }
                }
                let k: Int32 = 0;
                let escortSeat: Int32 = 0;
                while k < riders {
                    let who: String = left[0];
                    ArrayErase(left, 0);
                    let seat: CName;
                    if Equals(who, "") {
                        seat = riders == 1 ? n"seat_front_left" : n"seat_front_right";
                    } else {
                        seat = escortSeats[Min(escortSeat, ArraySize(escortSeats) - 1)];
                        escortSeat += 1;
                    }
                    let at: Vector4 = this.EscortSpot(spot, k);
                    let ok: Bool = Equals(who, "") ? this.SpawnAt(nemesisId, nemesisRecord, nemesisApp, at, orientation, "", speaker)
                        : this.SpawnAt(0, who, "", at, orientation, "", "");
                    if ok {
                        this.ConvoyAddRider(car, seat);
                    }
                    k += 1;
                }
            }
            c += 1;
        }
        // No car spawned at all (CreateEntity refused): they all go on foot near the first planned spot via car 0's slot.
        for rest in left {
            ArrayPush(this.m_convoyFootRecords, rest);
            ArrayPush(this.m_convoyFootCar, Max(firstCar, 0));
        }
    }

    // Called from StartRaid for a Militech raid. Picks the arrival line (a car lane 90-160 m from V, else open ground),
    // finds every car's spot, then spawns both sides in their cars and starts the convoy. Returns false (nothing spawned)
    // if it can't; StartRaid then does the ordinary on-foot raid.
    private func StartRaidConvoy(nemesisId: Int32, recordID: String, appearance: String, escortRecords: String, speaker: String, raiders: String, label: String) -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        let carsIn: String = this.m_convoyGangCars;
        let rivalIn: String = this.m_convoyRivalCars;
        let gangCars: array<String>;
        let gangApps: array<String>;
        if StrLen(this.m_convoyGangCars) > 0 {
            for entry in StrSplit(this.m_convoyGangCars, ",") {
                let parts: array<String> = StrSplit(entry, "|");
                if ArraySize(parts) > 0 && IsDefined(TweakDBInterface.GetVehicleRecord(TDBID.Create(parts[0]))) {
                    ArrayPush(gangCars, parts[0]);
                    ArrayPush(gangApps, ArraySize(parts) > 1 ? parts[1] : "");
                }
            }
        }
        this.m_convoyGangCars = "";
        if ArraySize(gangCars) == 0 {
            GRDebugLog(gi, label + ": convoy sin autos de la banda, redada a pie", "Spawner");
            return false;
        }
        let gang: array<String> = [""];
        if StrLen(escortRecords) > 0 {
            for e in StrSplit(escortRecords, ",") {
                ArrayPush(gang, e);
            }
        }
        let militech: array<String>;
        if StrLen(raiders) > 0 {
            militech = StrSplit(raiders, ",");
            // The rival Nemesis rides first ("" = the Nemesis slot in ConvoySide, front passenger seat).
            if this.m_convoyRivalNemId > 0 && StrLen(this.m_convoyRivalCars) > 0 {
                ArrayInsert(militech, 0, "");
            }
        }
        // 2026-12-14 (RedFalcon): the weaker GR troopers come in two SUVs of the same model, at most 6, split evenly.
        // 2026-12-14: was 6; the roll ends with the Rare/Elite troopers, so a trim would drop those first. 8 = both SUVs full.
        while ArraySize(militech) > 8 {
            ArrayPop(militech);
        }
        let suvRecord: String = this.RaidCarRecord(this.m_convoyForce);
        let suvs: array<String> = [suvRecord, suvRecord];
        let suvApps: array<String> = ["", ""];
        let maxPerSuv: Int32 = (ArraySize(militech) + 1) / 2;
        let rivalMode: Bool = false;
        // Rival gang mode: their own cars, as many as their crew needs, filled seat by seat.
        if StrLen(this.m_convoyRivalCars) > 0 {
            let rivalCars: array<String>;
            let rivalApps: array<String>;
            for entry in StrSplit(this.m_convoyRivalCars, ",") {
                let parts: array<String> = StrSplit(entry, "|");
                if ArraySize(parts) > 0 && IsDefined(TweakDBInterface.GetVehicleRecord(TDBID.Create(parts[0]))) {
                    ArrayPush(rivalCars, parts[0]);
                    ArrayPush(rivalApps, ArraySize(parts) > 1 ? parts[1] : "");
                }
            }
            if ArraySize(rivalCars) > 0 {
                rivalMode = true;
                ArrayClear(suvs);
                ArrayClear(suvApps);
                let rivalPick: array<Int32> = this.ConvoyFitPick(rivalCars, ArraySize(militech));
                let fitCars: array<String>;
                let fitApps: array<String>;
                for ri in rivalPick {
                    ArrayPush(fitCars, rivalCars[ri]);
                    ArrayPush(fitApps, rivalApps[ri]);
                }
                rivalCars = fitCars;
                rivalApps = fitApps;
                let need: Int32 = Min(this.ConvoyCarsNeeded(rivalCars, ArraySize(militech)), 2);
                // 2026-12-15 (RedFalcon: "the last ones still struggle. we may just want to limit max vehicles to 2 each"):
                // at most 2 cars a side; the crew is trimmed to their seats (the Nemesis slot stays first).
                let cap: Int32 = 0;
                let rc: Int32 = 0;
                while rc < need {
                    // ArraySize straight on a call result reads 0 in redscript (memory: reference-redscript-arraysize-call-
                    // result); that cut a crew of 8 to 1 on 2026-12-15 16:22. Local first.
                    let rcSeats: array<CName> = GRConvoySeats(rivalCars[rc % ArraySize(rivalCars)]);
                    cap += ArraySize(rcSeats);
                    rc += 1;
                }
                if ArraySize(militech) > cap {
                    GRDebugLog(gi, label + ": convoy limitado a 2 autos, el rival pasa de " + IntToString(ArraySize(militech)) + " a " + IntToString(cap), "Spawner");
                }
                while ArraySize(militech) > cap && ArraySize(militech) > 1 {
                    ArrayPop(militech);
                }
                let r: Int32 = 0;
                while r < need {
                    ArrayPush(suvs, rivalCars[r % ArraySize(rivalCars)]);
                    ArrayPush(suvApps, rivalApps[r % ArraySize(rivalApps)]);
                    r += 1;
                }
                maxPerSuv = 0;
            }
        }
        this.m_convoyRivalCars = "";
        // 2 cars at most for the gang too, picked to fit the crew (ConvoyFitPick); crew trimmed to their seats (the
        // Nemesis, slot 0, stays).
        let gangPick: array<Int32> = this.ConvoyFitPick(gangCars, ArraySize(gang));
        let gangFit: array<String>;
        let gangFitApps: array<String>;
        for gi2 in gangPick {
            ArrayPush(gangFit, gangCars[gi2]);
            ArrayPush(gangFitApps, gangApps[gi2]);
        }
        gangCars = gangFit;
        gangApps = gangFitApps;
        let gangCap: Int32 = 0;
        for gcRec in gangCars {
            let gcSeats: array<CName> = GRConvoySeats(gcRec);
            gangCap += ArraySize(gcSeats);
        }
        if ArraySize(gang) > gangCap {
            GRDebugLog(gi, label + ": convoy limitado a 2 autos, la banda pasa de " + IntToString(ArraySize(gang)) + " a " + IntToString(gangCap), "Spawner");
        }
        while ArraySize(gang) > gangCap && ArraySize(gang) > 1 {
            ArrayPop(gang);
        }

        let pos: Vector4;
        let ori: Quaternion;
        let place: String = "";
        // Roads only when one runs close to V (25-60 m): then the cars start on a road and the marker sits on a road.
        // V well off-road: both on open ground, as before.
        // 2026-12-15 17:18 test (RedFalcon: "perhaps open ground isnt a good choice" / "yup"): open ground in the city is
        // a plaza or lot (curbs, props); the gang car wedged and the chaser wandered off, the fight ended 80-125 m out.
        // Open ground only in the Badlands (16:45 off-road run was clean); elsewhere a road out to 100 m, else on foot.
        let badlands: Bool = this.IsInBadlands();
        this.m_convoyRoadMarker = false;
        this.m_convoyRoadMax = 60.0;
        let roadNear: Bool = false;
        if this.LoadCarLanes() {
            let near: array<Vector4>;
            this.RoadPointsNear(player.GetWorldPosition(), 25.0, 60.0, near);
            roadNear = ArraySize(near) > 0;
            if !roadNear && !badlands {
                let far: array<Vector4>;
                this.RoadPointsNear(player.GetWorldPosition(), 25.0, 100.0, far);
                roadNear = ArraySize(far) > 0;
                if roadNear {
                    this.m_convoyRoadMax = 100.0;
                    GRDebugLog(gi, label + ": ninguna carretera a 25-60 m de V, se usa una a 60-100 m", "Spawner");
                }
            }
            if !roadNear {
                GRDebugLog(gi, label + ": ninguna carretera a 25-" + (badlands ? "60" : "100") + " m de V" + (badlands ? ", se busca campo abierto" : ""), "Spawner");
            }
        } else {
            GRDebugLog(gi, label + ": mapa de carriles no cargado" + (badlands ? ", se busca campo abierto" : ""), "Spawner");
        }
        this.m_laneSkipPath = true;
        let laneOk: Bool = roadNear && (this.m_convoyTry < 3 || !badlands) && this.FindLaneSpot(player, player.GetWorldPosition(), 90.0, 160.0, pos, ori);
        this.m_laneSkipPath = false;
        if laneOk {
            place = "carril";
            this.m_convoyRoadMarker = true;
        } else if badlands && this.FindOpenFieldVehicleSpot(player, pos, ori) {
            place = "campo abierto";
        } else {
            GRDebugLog(gi, label + ": convoy sin sitio para los autos" + (badlands ? "" : " (fuera de las Badlands no se usa campo abierto)") + ", redada a pie", "Spawner");
            return false;
        }
        let fwd: Vector4 = Quaternion.GetForward(ori);
        fwd.Z = 0.0;
        fwd = Vector4.Normalize(fwd);
        let gangSpots: array<Vector4>;
        let suvSpots: array<Vector4>;
        let gangDirs: array<Vector4>;
        let suvDirs: array<Vector4>;
        let onLane: Bool = Equals(place, "carril");
        let none: array<Vector4>;
        this.m_convoyLanePlaced = 0;
        this.m_convoyLineplaced = 0;
        ArrayClear(this.m_spotRejects);
        ArrayResize(this.m_spotRejects, 6);
        ArrayClear(this.m_spotRejectLog);
        this.m_spotRejectMore = 0;
        this.m_spotStage = "banda";
        let gangEnd: Float = this.ConvoyPlanSpots(this.ConvoyCarsNeeded(gangCars, ArraySize(gang)), pos, fwd, 0.0, onLane, none, gangSpots, gangDirs);
        // Plain if, not a ternary: an `out` argument inside a ternary branch may not write back.
        let suvEnd: Float = -1.0;
        this.m_convoySideRoad = false;
        this.m_convoySideReleased = false;
        // Side road: only the fallback when the column behind doesn't fit. 2026-12-15 (RedFalcon: "let's change that up to
        // side street as fall back instead of random every 3"): the 1-in-3 roll is gone.
        if gangEnd >= 0.0 && !this.m_convoySideRoad {
            this.m_spotStage = "columna";
            suvEnd = this.ConvoyPlanSpots(ArraySize(suvs), pos, fwd, MaxF(26.0, gangEnd + 8.0), onLane, gangSpots, suvSpots, suvDirs);
            if suvEnd < 0.0 && onLane {
                ArrayClear(suvSpots);
                ArrayClear(suvDirs);
                this.m_spotStage = "lateral";
                if this.ConvoyPlanSideRoad(ArraySize(suvs), pos, fwd, gangSpots, suvSpots, suvDirs) {
                    suvEnd = 0.0;
                    GRDebugLog(gi, label + ": la columna detras no cabia, perseguidores en calle lateral", "Spawner");
                    this.SpotRejectPrint(label);
                }
            }
        }
        // 2026-12-15 (#390 Valentinos vs Voodoo Boys, gang 134 m out, the column behind it ~185 m out failed on "no ground"
        // nine times; RedFalcon: "i feel like there was room for a proper car spawn"): the ground that far from V may not be
        // loaded yet. Last try on a road: move the whole convoy 30 m (then 60 m) forward along its lane (staying 70 m+ from
        // V) and plan the gang and the column behind it again.
        // 2026-12-15 16:51 (#532 vs #534 Wraiths, every gang spot 149-162 m out "sin suelo", nothing within 40 m: collision
        // not streamed in a dense block): also when the gang's own cars don't fit, and a second step 60 m forward.
        let steps: array<Float> = [30.0, 60.0];
        for step in steps {
            if onLane && (gangEnd < 0.0 || suvEnd < 0.0) {
                let fpos: Vector4;
                let fdir: Vector4;
                let walked: Bool = this.LaneWalkForward(pos, fwd, step, fpos, fdir);
                let stepTxt: String = IntToString(Cast<Int32>(step));
                if !walked || Vector4.Distance2D(fpos, player.GetWorldPosition()) < 70.0 {
                    GRDebugLog(gi, label + ": convoy no se puede adelantar " + stepTxt + " m (" + (walked ? "quedaria a menos de 70 m de V" : "el carril no sigue") + ")", "Spawner");
                }
                if walked && Vector4.Distance2D(fpos, player.GetWorldPosition()) >= 70.0 {
                    let gangSpots2: array<Vector4>;
                    let gangDirs2: array<Vector4>;
                    let suvSpots2: array<Vector4>;
                    let suvDirs2: array<Vector4>;
                    this.m_spotStage = "adelantado";
                    let gangEnd2: Float = this.ConvoyPlanSpots(this.ConvoyCarsNeeded(gangCars, ArraySize(gang)), fpos, fdir, 0.0, true, none, gangSpots2, gangDirs2);
                    let suvEnd2: Float = -1.0;
                    if gangEnd2 >= 0.0 {
                        suvEnd2 = this.ConvoyPlanSpots(ArraySize(suvs), fpos, fdir, MaxF(26.0, gangEnd2 + 8.0), true, gangSpots2, suvSpots2, suvDirs2);
                    }
                    GRDebugLog(gi, label + ": convoy adelantado " + stepTxt + " m por el carril (a " + IntToString(Cast<Int32>(Vector4.Distance2D(fpos, player.GetWorldPosition()))) + " m de V): "
                        + (suvEnd2 >= 0.0 ? "cabe" : (gangEnd2 < 0.0 ? "tampoco caben los autos de la banda" : "tampoco caben los perseguidores")), "Spawner");
                    if suvEnd2 >= 0.0 {
                        this.SpotRejectPrint(label);
                        ArrayClear(this.m_spotRejectLog);
                        this.m_spotRejectMore = 0;
                        pos = fpos;
                        fwd = fdir;
                        ori = Quaternion.BuildFromDirectionVector(fdir);
                        gangEnd = gangEnd2;
                        suvEnd = suvEnd2;
                        gangSpots = gangSpots2;
                        gangDirs = gangDirs2;
                        suvSpots = suvSpots2;
                        suvDirs = suvDirs2;
                    }
                }
            }
        }
        GRDebugLog(gi, label + ": convoy plan | banda " + IntToString(ArraySize(gang)) + " personas, " + IntToString(ArraySize(gangSpots)) + " autos | " + this.m_convoyForce + " "
            + IntToString(ArraySize(militech)) + " soldados (" + raiders + "), " + IntToString(ArraySize(suvs)) + " SUV, " + IntToString(ArraySize(suvSpots)) + " sitios | autos siguiendo la carretera "
            + IntToString(this.m_convoyLanePlaced) + ", en linea recta " + IntToString(this.m_convoyLineplaced), "Spawner");
        if gangEnd < 0.0 || suvEnd < 0.0 {
            GRDebugLog(gi, label + ": convoy sin hueco para " + (gangEnd < 0.0 ? "los autos de la banda" : "los autos de " + this.m_convoyForce) + " (" + place + "), redada a pie | rechazos: sin suelo "
                + IntToString(this.m_spotRejects[0]) + ", suelo elevado (techo) " + IntToString(this.m_spotRejects[1]) + ", sin navmesh "
                + IntToString(this.m_spotRejects[5]) + ", bloqueado "
                + IntToString(this.m_spotRejects[2]) + ", terreno " + IntToString(this.m_spotRejects[3]) + ", pendiente " + IntToString(this.m_spotRejects[4]), "Spawner");
            this.SpotRejectPrint(label);
            // Sweep, don't give up on the first pick: up to 2 more road spots (40 m+ from the failed ones), then open ground.
            if this.m_convoyTry < 3 {
                ArrayPush(this.m_convoyLaneAvoid, pos);
                this.m_convoyTry += 1;
                let nextOpen: Bool = Equals(place, "campo abierto") || (this.m_convoyTry >= 3 && this.IsInBadlands());
                GRDebugLog(gi, label + ": convoy reintento " + IntToString(this.m_convoyTry) + "/3 (" + (nextOpen ? "otro sitio en campo abierto" : "otro sitio en carretera") + ")", "Spawner");
                this.m_convoyGangCars = carsIn;
                this.m_convoyRivalCars = rivalIn;
                let again: Bool = this.StartRaidConvoy(nemesisId, recordID, appearance, escortRecords, speaker, raiders, label);
                this.m_convoyTry -= 1;
                if this.m_convoyTry == 0 {
                    ArrayClear(this.m_convoyLaneAvoid);
                }
                return again;
            }
            return false;
        }

        // 2026-12-15 (RedFalcon: "use basic player. its basic black but still says militech on the back. those would be
        // perfect for offroad hunts, while their regular one is good for regular hunts. the hellhound does require ep1
        // installed tho"): a Militech hunt on open ground comes in two Hellhounds (EP1 template, look player_01; seat-
        // tested 4, GRConvoySeats). Roads, or no Phantom Liberty: the Emperors as before. Same count, so the spots
        // planned above still hold.
        if !rivalMode && Equals(this.m_convoyForce, "Militech") && Equals(place, "campo abierto") && IsEP1() {
            suvs = ["Vehicle.v_standard3_militech_hellhound", "Vehicle.v_standard3_militech_hellhound"];
            suvApps = ["militech_hellhound__basic_player_01", "militech_hellhound__basic_player_01"];
        }
        this.ConvoyClear();
        this.m_raidMode = true;
        this.m_raidHitGang = false;
        this.m_raidHitPolice = false;
        this.m_raidOutcome = "";
        this.m_raidHeat = 0;
        this.m_policeImmune = true;
        this.m_immuneRaidEnd = 0.0;
        this.m_raidPoliceOnV = false;
        ArrayClear(this.m_raidForceIDs);
        this.m_convoyActive = true;
        this.m_spawnSide = 0;
        this.m_spawnAlways = true;
        this.ConvoySide(0, gangCars, gangApps, gang, nemesisId, recordID, appearance, speaker, gangSpots, gangDirs, fwd, 0);
        this.m_spawnSide = 1;
        this.ConvoySide(1, suvs, suvApps, militech, this.m_convoyRivalNemId, this.m_convoyRivalNemRecord, this.m_convoyRivalNemApp, this.m_convoyRivalNemSpeaker,
            suvSpots, suvDirs, fwd, maxPerSuv);
        this.m_spawnSide = 0;
        this.m_spawnAlways = false;
        if ArraySize(gangSpots) > 0 {
            this.ConvoySpawnMarker(player, gangSpots[0]);
        }
        this.m_convoyStart = this.Now();
        this.m_convoyFirstArrival = 0.0;
        this.m_convoyChaserArrival = 0.0;
        this.m_convoyChaseAt = 0.0;
        ArrayClear(this.m_convoyRunners);
        ArrayClear(this.m_convoyRunSent);
        this.m_convoyOutAt = 0.0;
        this.m_convoyWakeStep = 0;
        this.m_raidRefreshAt = 0.0;
        ArrayClear(this.m_rideIDs);
        ArrayClear(this.m_rideCar);
        ArrayClear(this.m_rideAt);
        ArrayClear(this.m_strandIDs);
        ArrayClear(this.m_strandPos);
        ArrayClear(this.m_strandCount);
        this.m_ambushActive = true;
        this.m_ambushSawCombat = true;
        this.m_ambushStart = this.Now();
        this.m_ambushCalmSince = 0.0;
        this.m_stuckChecked = true;
        let log: String = label + " en convoy (" + place + ", a " + IntToString(Cast<Int32>(Vector4.Distance2D(pos, player.GetWorldPosition()))) + " m de V): ";
        let i: Int32 = 0;
        while i < ArraySize(this.m_convoyCars) {
            let riders: Int32 = 0;
            for car in this.m_convoyRiderCar {
                if car == i {
                    riders += 1;
                }
            }
            log += (i > 0 ? ", " : "") + (this.m_convoyCarSide[i] == 0 ? "banda " : this.m_convoyForce + " ") + this.m_convoyCarName[i] + " (" + IntToString(riders) + " dentro)";
            i += 1;
        }
        log += ", a pie al bajar " + IntToString(ArraySize(this.m_convoyFootRecords));
        GRDebugLog(this.GetGameInstance(), log, "Spawner");
        return true;
    }

    // 2026-12-14 (RedFalcon: "can we make it so the cars drive past V (not directly at) and stop in front?" / "spawn an
    // invisible NPC?"): the off-road chase order only follows an object, so the gang cars chase a hidden NPC placed past
    // V. CET test 2026-12-14: a Galena chasing a standing NPC drove past V across open ground and stopped ~5 m short of
    // it ("take into consideration how far away it stops"), so the marker goes 25 m past V along the cars' approach and
    // 8 m to a side; the car stops ~20 m past V. No marker spot -> the cars head straight at V as before.
    private func ConvoySpawnMarker(player: ref<PlayerPuppet>, from: Vector4) {
        let none: EntityID;
        this.m_convoyMarkerID = none;
        let vPos: Vector4 = player.GetWorldPosition();
        let dir: Vector4 = vPos - from;
        dir.Z = 0.0;
        dir.W = 0.0;
        dir = Vector4.Normalize(dir);
        let side: Vector4 = new Vector4(-dir.Y, dir.X, 0.0, 0.0);
        let sign: Float = RandRange(0, 2) == 0 ? 1.0 : -1.0;
        let nav: ref<NavigationSystem> = GameInstance.GetNavigationSystem(this.GetGameInstance());
        let tries: array<Vector4>;
        // 2026-12-14 (RedFalcon: "stop further away, diagonal could be ok too"): ~43 m out on a diagonal past V, so the
        // two sides meet each other before V (like the on-foot police raid at 55 m). Closer/straight tries as fallback.
        // Road mode: up to 6 road points 25-60 m from V first, best = past V about 40 deg off the approach line, near 40 m,
        // 8+ m apart; the diagonal tries below stay as the fallback.
        let roadTries: Int32 = 0;
        if this.m_convoyRoadMarker {
            let pts: array<Vector4>;
            this.RoadPointsNear(vPos, 25.0, this.m_convoyRoadMax, pts);
            let picked: array<Vector4>;
            while ArraySize(picked) < 6 {
                let bestScore: Float = -999.0;
                let bestIdx: Int32 = -1;
                let p: Int32 = 0;
                while p < ArraySize(pts) {
                    let rel: Vector4 = pts[p] - vPos;
                    rel.Z = 0.0;
                    rel.W = 0.0;
                    let d: Float = Vector4.Length2D(rel);
                    let past: Float = d > 0.1 ? Vector4.Dot2D(rel, dir) / d : 0.0;
                    let farEnough: Bool = true;
                    for q in picked {
                        if Vector4.Distance2D(q, pts[p]) < 8.0 {
                            farEnough = false;
                        }
                    }
                    // RedFalcon: "the target doesnt have to be precisely the same diagonal from me, i just didnt always
                    // want it directly in front of me": best around 40 deg off the approach line (cos 0.75), either side;
                    // straight ahead only scores low, it isn't excluded.
                    let score: Float = -AbsF(past - 0.75) - AbsF(d - 40.0) / 30.0;
                    if farEnough && past > -0.2 && score > bestScore {
                        bestScore = score;
                        bestIdx = p;
                    }
                    p += 1;
                }
                if bestIdx < 0 {
                    break;
                }
                ArrayPush(picked, pts[bestIdx]);
                let rel2: Vector4 = pts[bestIdx] - vPos;
                ArrayPush(tries, new Vector4(Vector4.Dot2D(rel2, dir), Vector4.Dot2D(rel2, side), 0.0, 0.0));
                roadTries += 1;
            }
        }
        ArrayPush(tries, new Vector4(35.0, 25.0 * sign, 0.0, 0.0));
        ArrayPush(tries, new Vector4(35.0, -25.0 * sign, 0.0, 0.0));
        ArrayPush(tries, new Vector4(42.0, 0.0, 0.0, 0.0));
        ArrayPush(tries, new Vector4(30.0, 15.0 * sign, 0.0, 0.0));
        ArrayPush(tries, new Vector4(25.0, 8.0 * sign, 0.0, 0.0));
        // 2026-12-14 (RedFalcon: "could it be the placement of the civilian target? inside a rock or something"): first
        // pass only takes a spot where a car fits (ConvoyCarSpot: car-sized box free of statics/vehicles, ground within
        // 6 m of V's height, or 4 m to either side); the second pass is the old ground-only rule.
        let pass: Int32 = 0;
        while pass < 2 {
        let i: Int32 = 0;
        while i < ArraySize(tries) {
            let t: Vector4 = tries[i];
            let xy: Vector4 = vPos + dir * t.X + side * t.Y;
            let groundZ: Float;
            let found: Bool = false;
            if pass == 0 {
                let carSpot: Vector4;
                found = this.ConvoyCarSpot(xy, vPos.Z, dir, false, carSpot);
                if found {
                    xy = carSpot;
                    groundZ = carSpot.Z - 0.3;
                }
            } else {
                found = this.GroundNear(xy, vPos.Z, 10.0, groundZ);
            }
            if found {
                let spot: Vector4 = new Vector4(xy.X, xy.Y, groundZ, 1.0);
                let navSpot: Vector4 = nav.GetNearestNavmeshPointBelowOnlyHumanNavmesh(new Vector4(xy.X, xy.Y, groundZ + 1.0, 1.0), 1.5, 5);
                if !Vector4.IsZero(navSpot) && AbsF(navSpot.Z - groundZ) <= 1.0 {
                    spot = navSpot;
                }
                let spec: ref<DynamicEntitySpec> = new DynamicEntitySpec();
                // 2026-12-14 (RedFalcon): a gang NPC showed the yellow minimap arrow and the grey marker even hidden;
                // a plain crowd civilian doesn't get those.
                spec.recordID = t"Character.HomelessMan";
                spec.position = spot;
                spec.orientation = Quaternion.BuildFromDirectionVector(dir * -1.0);
                spec.persistState = false;
                spec.persistSpawn = false;
                spec.alwaysSpawned = true;
                ArrayPush(spec.tags, n"GangRetaliation");
                this.m_convoyMarkerID = GameInstance.GetDynamicEntitySystem().CreateEntity(spec);
                this.m_convoyMarkerPos = spot;
                this.m_convoyMarkerHiddenAt = 0.0;
                GRDebugLog(this.GetGameInstance(), "Convoy: marcador a " + IntToString(Cast<Int32>(Vector4.Distance2D(spot, vPos))) + " m de V (intento "
                    + IntToString(i + 1) + ": " + IntToString(Cast<Int32>(t.X)) + " m adelante, " + IntToString(Cast<Int32>(AbsF(t.Y))) + " m al lado; "
                    + (pass == 0 ? "cabe un auto" : "solo suelo, sin sitio para auto") + (i < roadTries ? ", en carretera" : (this.m_convoyRoadMarker ? ", fuera de carretera" : "")) + ", altura " + FloatToStringPrec(spot.Z - vPos.Z, 1) + " m respecto a V)", "Spawner");
                return;
            }
            i += 1;
        }
        pass += 1;
        }
        GRDebugLog(this.GetGameInstance(), "Convoy: sin sitio para el marcador, los autos van directo a V", "Spawner");
    }

    // Where each side heads after a car raid: Militech to its downtown building (RedFalcon's CET position, 2026-12-14),
    // the gang to its stronghold; no stronghold known -> zero vector (the caller drives/walks away from V instead).
    private func RetreatDest(side: Int32) -> Vector4 {
        if side == 3 {
            let shA: ref<GRStronghold> = GRStronghold.Get(this.GetGameInstance());
            return IsDefined(shA) && StrLen(this.m_ambushCarGang) > 0 ? shA.GetGangSitePosition(this.m_ambushCarGang) : Vector4.EmptyVector();
        }
        if side == 1 && StrLen(this.m_convoyRivalGang) > 0 {
            let shR: ref<GRStronghold> = GRStronghold.Get(this.GetGameInstance());
            return IsDefined(shR) ? shR.GetGangSitePosition(this.m_convoyRivalGang) : Vector4.EmptyVector();
        }
        if side == 1 && Equals(this.m_convoyForce, "Militech") {
            return new Vector4(-1263.7231, 19.262611, 7.7323837, 1.0);
        }
        // 2026-12-15 (RedFalcon's CET positions): NCPD to a precinct, Barghest to its Dogtown base.
        if side == 1 && Equals(this.m_convoyForce, "NCPD") {
            return new Vector4(-1833.8971, -960.7291, 7.4054, 1.0);
        }
        if side == 1 && Equals(this.m_convoyForce, "Barghest") {
            return new Vector4(-1807.4243, -2317.6873, 39.5332, 1.0);
        }
        if side == 1 {
            return Vector4.EmptyVector();
        }
        let sh: ref<GRStronghold> = GRStronghold.Get(this.GetGameInstance());
        if !IsDefined(sh) || StrLen(this.m_raidGang) == 0 {
            return Vector4.EmptyVector();
        }
        return sh.GetGangSitePosition(this.m_raidGang);
    }

    // On foot: the calm retreat run (GRDetection.StartCalmRetreat): Militech toward its building, the gang by the usual
    // flee target (its stronghold unless that lies past V). Removed by the flee rules (unseen 5 s past 40 m, or 200 m).
    private func RetreatOnFoot(npc: ref<ScriptedPuppet>, side: Int32) {
        // A boarding order still running may hold back the order to walk off.
        this.DropBoardOrder(npc);
        if side == 3 {
            // Ambush crew: TickLeftovers (or GRDetection, for one it tracks) walks him off.
            let left: Int32 = this.LeftoverIndex(npc.GetEntityID());
            if left >= 0 {
                this.m_leftSent[left] = false;
            }
            return;
        }
        let det: ref<GRDetection> = GRDetection.Get(this.GetGameInstance());
        if ArrayContains(this.m_grudgeIDs, npc.GetEntityID()) {
            this.RunHome(npc, side);
        } else if IsDefined(det) {
            det.StartCalmRetreat(npc, side == 1 ? this.RetreatDest(1) : Vector4.EmptyVector(), side == 1 ? (Equals(this.m_convoyForce, "Militech") ? "retirada al edificio de Militech" : "retirada de " + this.m_convoyForce + " a su base") : "retirada");
        } else {
            let puppet: ref<NPCPuppet> = npc as NPCPuppet;
            if IsDefined(puppet) {
                GRMoveTo(puppet, this.RetreatWalkPoint(npc, side, 150.0), moveMovementType.Sprint, 2.0);
            }
        }
    }

    // 2026-12-29 (RedFalcon: "if we make it like the others it shouldnt be an issue" / "if they see me again they should
    // reengage tho"): a survivor hostile to V sprints home along the sidewalks, orders repeated like a fleer's, but with his
    // senses on: noticing V ends the run and he fights (TickGrudge). Never past V: own stronghold, else the nearest one, else away.
    private func RunHome(npc: ref<ScriptedPuppet>, side: Int32) {
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        let routes: ref<GRWalkRoutes> = GRWalkRoutes.Get(gi);
        let sh: ref<GRStronghold> = GRStronghold.Get(gi);
        if !IsDefined(player) {
            return;
        }
        let id: EntityID = npc.GetEntityID();
        let pos: Vector4 = npc.GetWorldPosition();
        let away: Vector4 = pos - player.GetWorldPosition();
        away.Z = 0.0;
        let dest: Vector4 = side == 1 ? this.RetreatDest(1) : (IsDefined(sh) ? sh.GetGangSitePosition(GRDetection.GetGang(npc)) : Vector4.EmptyVector());
        let toDest: Vector4 = dest - pos;
        toDest.Z = 0.0;
        if Vector4.IsZero(dest) || Vector4.Length(toDest) < 5.0
            || (Vector4.Length(away) > 0.5 && Vector4.GetAngleBetween(toDest, away) > 90.0) {
            let site: Int32 = IsDefined(sh) ? sh.NearestSiteNotPastV(pos, away, 5.0) : -1;
            dest = site >= 0 ? sh.GetSitePosAt(site) : GRAwayFrom(npc, player, 150.0);
        }
        if !ArrayContains(this.m_runHomeIDs, id) {
            ArrayPush(this.m_runHomeIDs, id);
        }
        this.LeaveAttitude(npc, player);
        this.RetreatCalm(npc);
        if IsDefined(routes) && !Vector4.IsZero(dest) {
            routes.StartRoute(id, dest, moveMovementType.Sprint, false, 0.0, "Vuelta a casa " + EntityID.ToDebugString(id));
        } else {
            GRMoveTo(npc as NPCPuppet, dest, moveMovementType.Sprint, 2.0);
        }
        GRDebugLog(gi, "Superviviente hostil se va corriendo a pie (a " + IntToString(Cast<Int32>(Vector4.Distance2D(pos, dest))) + " m): "
            + EntityID.ToDebugString(id), "Spawner");
    }

    // For a hostile survivor GRDetection tracks (called every 8 s): starts the run home, or lets it go on.
    public func KeepRunningHome(npc: ref<ScriptedPuppet>) {
        let routes: ref<GRWalkRoutes> = GRWalkRoutes.Get(this.GetGameInstance());
        if !IsDefined(routes) || !routes.IsWalking(npc.GetEntityID()) {
            this.RunHome(npc, -1);
        }
    }

    public func StopRunHome(id: EntityID) {
        if !ArrayContains(this.m_runHomeIDs, id) {
            return;
        }
        ArrayRemove(this.m_runHomeIDs, id);
        let routes: ref<GRWalkRoutes> = GRWalkRoutes.Get(this.GetGameInstance());
        if IsDefined(routes) {
            routes.Stop(id);
        }
    }

    // A point `dist` m from `from` toward the side's destination (away from V if it has none), for walkers.
    private func RetreatWalkPoint(npc: ref<GameObject>, side: Int32, dist: Float) -> Vector4 {
        let dest: Vector4 = this.RetreatDest(side);
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if Vector4.IsZero(dest) {
            return GRAwayFrom(npc, player, dist);
        }
        let dir: Vector4 = dest - npc.GetWorldPosition();
        dir.Z = 0.0;
        dir.W = 0.0;
        if Vector4.Length2D(dir) <= dist {
            return dest;
        }
        return npc.GetWorldPosition() + Vector4.Normalize(dir) * dist;
    }

    // Raid end (car raid): every survivor not fleeing calms down (neutral to V unless friendly, neutral to the other
    // side), then boards the nearest car of its own side within 60 m that still runs and has a free seat (driver seat
    // first), or walks toward its destination. Returns everyone handled, so their leftover entries aren't sent away.
    private func ConvoyRetreat() -> array<EntityID> {
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        let det: ref<GRDetection> = GRDetection.Get(gi);
        let handled: array<EntityID>;
        ArrayClear(this.m_retreatCars);
        ArrayClear(this.m_retreatSide);
        ArrayClear(this.m_retreatState);
        ArrayClear(this.m_retreatSince);
        ArrayClear(this.m_retreatNudge);
        ArrayClear(this.m_retreatFlipAt);
        ArrayClear(this.m_retreatFrom);
        ArrayClear(this.m_boardAtIDs);
        ArrayClear(this.m_boardAtPos);
        ArrayClear(this.m_boardAtStalls);
        ArrayClear(this.m_retreatRiders);
        ArrayClear(this.m_retreatRiderCar);
        ArrayClear(this.m_retreatRiderSeat);
        // 2026-12-14 (RedFalcon: "cars should be despawned until all gang members or militech are dead or despawned
        // themselves", i.e. not before): each side's raid cars are kept out of the leftover cleanup while anyone of that
        // side from this raid is still alive and present (RetreatHolds).
        ArrayClear(this.m_heldCars);
        ArrayClear(this.m_heldCarSide);
        ArrayClear(this.m_heldCarRecord);
        ArrayClear(this.m_heldNPCs);
        ArrayClear(this.m_heldNPCSide);
        let hc: Int32 = 0;
        while hc < ArraySize(this.m_convoyCars) {
            ArrayPush(this.m_heldCars, this.m_convoyCars[hc]);
            ArrayPush(this.m_heldCarSide, this.m_convoyCarSide[hc]);
            ArrayPush(this.m_heldCarRecord, this.m_convoyCarName[hc]);
            hc += 1;
        }
        let hn: Int32 = 0;
        while hn < ArraySize(this.m_entityIDs) {
            let held: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[hn]) as ScriptedPuppet;
            if IsDefined(held) && !GRDetection.IsNeutralized(held) {
                ArrayPush(this.m_heldNPCs, this.m_entityIDs[hn]);
                ArrayPush(this.m_heldNPCSide, this.m_sides[hn] == 0 ? 0 : 1);
            }
            hn += 1;
        }
        if !IsDefined(player) {
            return handled;
        }
        let used: array<Int32>;
        let slot: array<Int32>;
        let c: Int32 = 0;
        while c < ArraySize(this.m_convoyCars) {
            ArrayPush(used, 0);
            ArrayPush(slot, -1);
            c += 1;
        }
        let riders: Int32 = 0;
        let walkers: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[i]) as ScriptedPuppet;
            let puppet: ref<NPCPuppet> = npc as NPCPuppet;
            if IsDefined(puppet) && !GRDetection.IsNeutralized(npc) && !(IsDefined(det) && det.IsRunningAway(this.m_entityIDs[i])) {
                let side: Int32 = this.m_sides[i];
                this.LeaveAttitude(npc, player);
                let j: Int32 = 0;
                while j < ArraySize(this.m_entityIDs) {
                    if this.m_sides[j] != side {
                        let other: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[j]) as ScriptedPuppet;
                        if IsDefined(other) && IsDefined(other.GetAttitudeAgent()) && IsDefined(npc.GetAttitudeAgent()) {
                            npc.GetAttitudeAgent().SetAttitudeTowards(other.GetAttitudeAgent(), EAIAttitude.AIA_Neutral);
                        }
                    }
                    j += 1;
                }
                let best: Int32 = -1;
                let bestD: Float = 60.0;
                c = 0;
                while c < ArraySize(this.m_convoyCars) {
                    let car: ref<VehicleObject> = this.ConvoyCar(c);
                    if this.m_convoyCarSide[c] == side && IsDefined(car) && !car.IsDestroyed() {
                        let seats: array<CName> = GRConvoySeats(this.m_convoyCarName[c]);
                        let d: Float = Vector4.Distance(car.GetWorldPosition(), npc.GetWorldPosition());
                        if used[c] < ArraySize(seats) && d < bestD {
                            bestD = d;
                            best = c;
                        }
                    }
                    c += 1;
                }
                if best >= 0 {
                    let seats2: array<CName> = GRConvoySeats(this.m_convoyCarName[best]);
                    let seat: CName = seats2[used[best]];
                    used[best] += 1;
                    if slot[best] < 0 {
                        slot[best] = ArraySize(this.m_retreatCars);
                        ArrayPush(this.m_retreatCars, this.m_convoyCars[best]);
                        ArrayPush(this.m_retreatSide, side);
                        ArrayPush(this.m_retreatState, 0);
                        ArrayPush(this.m_retreatSince, this.Now());
                        ArrayPush(this.m_retreatNudge, 0);
                        ArrayPush(this.m_retreatFlipAt, 0.0);
                        ArrayPush(this.m_retreatFrom, Vector4.EmptyVector());
                    }
                    this.RetreatCalm(npc);
                    this.OrderBoard(npc, this.m_convoyCars[best], seat);
                    ArrayPush(this.m_retreatRiders, this.m_entityIDs[i]);
                    ArrayPush(this.m_retreatRiderCar, slot[best]);
                    ArrayPush(this.m_retreatRiderSeat, seat);
                    riders += 1;
                } else {
                    this.RetreatOnFoot(npc, side);
                    walkers += 1;
                }
                ArrayPush(handled, this.m_entityIDs[i]);
            }
            i += 1;
        }
        let gangDest: Vector4 = this.RetreatDest(0);
        GRDebugLog(gi, "Redada: retirada | " + IntToString(riders) + " suben a " + IntToString(ArraySize(this.m_retreatCars)) + " autos, " + IntToString(walkers)
            + " a pie | banda " + this.m_raidGang + (Vector4.IsZero(gangDest) ? " sin guarida conocida (se alejan de V)" : " a su guarida (a "
            + IntToString(Cast<Int32>(Vector4.Distance2D(gangDest, player.GetWorldPosition()))) + " m)") + (Equals(this.m_convoyForce, "Militech") ? ", Militech al edificio del centro" : ", " + this.m_convoyForce + " a su base"), "Spawner");
        return handled;
    }

    // 2026-12-29 (convoy war #655: Isnel Beauvais lost a hand during the retreat and ran, but the boarding order sent every
    // 6 s walked him back to the car, up to V): a rider who is running away is no longer a rider. A car nobody is left for
    // is done.
    private func DropRunningRiders() {
        let gi: GameInstance = this.GetGameInstance();
        let det: ref<GRDetection> = GRDetection.Get(gi);
        if !IsDefined(det) {
            return;
        }
        let r: Int32 = ArraySize(this.m_retreatRiders) - 1;
        while r >= 0 {
            let id: EntityID = this.m_retreatRiders[r];
            let k: Int32 = this.m_retreatRiderCar[r];
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, id) as ScriptedPuppet;
            if IsDefined(npc) && det.IsRunningAway(id) && !det.MayBoard(id) && !VehicleComponent.IsMountedToVehicle(gi, npc) {
                let puppet: ref<NPCPuppet> = npc as NPCPuppet;
                if IsDefined(puppet) && IsDefined(puppet.GetAIControllerComponent()) {
                    puppet.GetAIControllerComponent().CancelOrInterruptCommand(n"AIMountCommand", true, false);
                }
                ArrayErase(this.m_retreatRiders, r);
                ArrayErase(this.m_retreatRiderCar, r);
                ArrayErase(this.m_retreatRiderSeat, r);
                GRDebugLog(gi, "Redada: retirada, un pasajero del auto " + IntToString(k + 1) + " huye, ya no se le manda subir", "Spawner");
                if k >= 0 && k < ArraySize(this.m_retreatState) && this.m_retreatState[k] == 0 && !ArrayContains(this.m_retreatRiderCar, k) {
                    this.m_retreatState[k] = 2;
                }
            }
            r -= 1;
        }
    }

    // Someone of car `k` is still walking to it and getting there. 2026-12-30 (ambush #655): the car gave up at 60 s with its
    // driver 6 m away, after a 43 m walk.
    private func RiderOnHisWay(k: Int32) -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        let r: Int32 = 0;
        while r < ArraySize(this.m_retreatRiders) {
            if this.m_retreatRiderCar[r] == k && !ArrayContains(this.m_cutOffIDs, this.m_retreatRiders[r]) {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_retreatRiders[r]) as ScriptedPuppet;
                let b: Int32 = ArrayFindFirst(this.m_boardAtIDs, this.m_retreatRiders[r]);
                if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && b >= 0 && this.m_boardAtStalls[b] == 0 {
                    return true;
                }
            }
            r += 1;
        }
        return false;
    }

    // 2026-12-30 (ambush #655, RedFalcon: "one ran the other was in the passenger seat"): the car had just set off when its
    // driver was out of it again (why is not known), ran home on foot and left the other in a car nobody drove. Nobody at the
    // wheel and the car hasn't moved: everyone gets the boarding order again, at most twice per car.
    private func DriverDroppedOut(k: Int32, car: ref<VehicleObject>) -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        if !IsDefined(car) || IsDefined(VehicleComponent.GetDriverMounted(gi, this.m_retreatCars[k]))
            || Vector4.Distance(car.GetWorldPosition(), this.m_retreatFrom[k]) > 3.0 {
            return false;
        }
        if this.m_reseatCarID != this.m_retreatCars[k] {
            this.m_reseatCarID = this.m_retreatCars[k];
            this.m_reseatCount = 0;
        }
        if this.m_reseatCount >= 2 {
            return false;
        }
        let living: Int32 = 0;
        let who: String = "";
        let r: Int32 = 0;
        while r < ArraySize(this.m_retreatRiders) {
            if this.m_retreatRiderCar[r] == k {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_retreatRiders[r]) as ScriptedPuppet;
                if IsDefined(npc) && !GRDetection.IsNeutralized(npc) {
                    living += 1;
                    let inside: Bool = VehicleComponent.IsMountedToVehicle(gi, npc);
                    who += " | " + EntityID.ToDebugString(this.m_retreatRiders[r]) + " " + NameToString(this.m_retreatRiderSeat[r])
                        + (inside ? " dentro" : " fuera") + ", en combate=" + ToString(NPCPuppet.IsInCombat(npc)) + this.FoeText(npc);
                    if !inside {
                        this.StopRunHome(this.m_retreatRiders[r]);
                    }
                }
            }
            r += 1;
        }
        if living == 0 {
            return false;
        }
        this.m_reseatCount += 1;
        this.m_retreatState[k] = 0;
        this.m_retreatSince[k] = this.Now();
        this.m_retreatNudge[k] = 0;
        this.RetreatRemount(k, car, false);
        GRDebugLog(gi, "Redada: retirada, auto " + IntToString(k + 1) + " sin conductor nada mas arrancar, vuelven a subir" + who, "Spawner");
        return true;
    }

    // For the log: who he is fighting (first listed threat).
    private func FoeText(npc: ref<ScriptedPuppet>) -> String {
        let tracker: ref<TargetTrackerComponent> = npc.GetTargetTrackerComponent();
        if !IsDefined(tracker) || !NPCPuppet.IsInCombat(npc) {
            return "";
        }
        let foes: array<TrackedLocation> = tracker.GetHostileThreats(false);
        if ArraySize(foes) == 0 {
            return " (sin amenaza en la lista)";
        }
        let foe: ref<GameObject> = foes[0].entity as GameObject;
        if !IsDefined(foe) {
            return " (contra ?)";
        }
        return " (contra " + (foe.IsPlayer() ? "V" : EntityID.ToDebugString(foe.GetEntityID())) + ", " + IntToString(ArraySize(foes)) + " en la lista)";
    }

    // Per retreat car: 0 boarding (drive once the driver is in and everyone alive is mounted, or 12 s after that; no
    // driver after 20 s -> the riders walk), 1 driving to the destination by road (not 10 m further after 12 s -> out
    // and walk), 2 done. The car and its riders are ordinary leftovers, removed by TickLeftovers at the usual distance.
    private func TickRaidRetreat() {
        let gi: GameInstance = this.GetGameInstance();
        let now: Float = this.Now();
        this.DropRunningRiders();
        this.TickCutOffRiders();
        this.TickCarRunners();
        let k: Int32 = 0;
        while k < ArraySize(this.m_retreatCars) {
            let car: ref<VehicleObject> = GameInstance.FindEntityByID(gi, this.m_retreatCars[k]) as VehicleObject;
            if IsDefined(car) && k < ArraySize(this.m_retreatFlipAt) {
                if this.CarIsFlipped(car) {
                    if this.m_retreatFlipAt[k] <= 0.0 {
                        this.m_retreatFlipAt[k] = now;
                    } else if now - this.m_retreatFlipAt[k] >= 2.0 {
                        let out: Int32 = this.FlipRescue(car, false);
                        if out > 0 {
                            GRDebugLog(gi, "Redada: retirada, auto " + IntToString(k + 1) + " volcado, " + IntToString(out) + " sacados junto al auto", "Spawner");
                            this.RetreatWalkOff(k, "auto volcado");
                        }
                        this.m_retreatFlipAt[k] = now;
                    }
                } else {
                    this.m_retreatFlipAt[k] = 0.0;
                }
            }
            if !IsDefined(car) {
                this.m_retreatState[k] = 2;
            }
            let state: Int32 = this.m_retreatState[k];
            let elapsed: Float = now - this.m_retreatSince[k];
            if state == 0 {
                let driver: Bool = IsDefined(VehicleComponent.GetDriverMounted(gi, this.m_retreatCars[k]));
                let waiting: Int32 = 0;
                let living: Int32 = 0;
                let r: Int32 = 0;
                while r < ArraySize(this.m_retreatRiders) {
                    if this.m_retreatRiderCar[r] == k {
                        let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_retreatRiders[r]) as ScriptedPuppet;
                        if IsDefined(npc) && !GRDetection.IsNeutralized(npc) {
                            living += 1;
                        }
                        if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && !VehicleComponent.IsMountedToVehicle(gi, npc) {
                            waiting += 1;
                        }
                    }
                    r += 1;
                }
                // 2026-12-14 test 23:23 (raid #519; RedFalcon: "no, they all ran off", "yes"): both gang cars got no
                // driver in 20 s and their crews walked off; the mount order (sent right after the fight) doesn't always
                // take. Resend it at 6 s and 12 s; at 18 s seat anyone still out instantly if within 25 m of the car and
                // V is 40+ m away or can't see them. Walk-off moved from 20 to 22 s.
                // 2026-12-14 test 23:44 (RedFalcon: "they both eventually had a driver"): the orders do take, just slowly;
                // SUV B's driver got in after the 22 s walk-off. Instant-seat tries now repeat every 6 s from 18 s, and
                // the crew waits up to 60 s for a driver.
                // 2026-12-29: the only rider was knocked out 5 s in and the car kept calling nobody for a minute.
                if living == 0 && !driver {
                    this.m_retreatState[k] = 2;
                    GRDebugLog(gi, "Redada: retirada, auto " + IntToString(k + 1) + " se queda, ya no le queda nadie", "Spawner");
                }
                if living > 0 && !driver && elapsed >= 6.0 && this.RetreatClaimDriverSeat(k) {
                    waiting += 1;
                }
                if this.m_retreatState[k] == 0 && (!driver || waiting > 0) && elapsed >= 6.0 * Cast<Float>(this.m_retreatNudge[k] + 1) {
                    this.m_retreatNudge[k] += 1;
                    let instant: Bool = this.m_retreatNudge[k] >= 3;
                    let sent: Int32 = this.RetreatRemount(k, car, instant);
                    GRDebugLog(gi, "Redada: retirada, auto " + (this.m_retreatSide[k] != 1 ? "de la banda" : "de " + this.m_convoyForce)
                        + (instant ? " sienta al instante a " : " reenvia la orden de subir a ") + IntToString(sent)
                        + " (conductor=" + ToString(driver) + ", sin subir " + IntToString(waiting) + ")", "Spawner");
                }
                // 2026-12-14 test 23:51 (RedFalcon: "when the one car was leaving it hit the other guys and interupted
                // their walk and now theyre just standing there"): the driver got in at 29 s and the car left at once with
                // 3 still walking over (the old rule: driver + 12 s), ran into them, and they stood there, still tied to
                // the car. Now the driver waits for the crew until 50 s, and anyone still outside when it leaves goes on
                // foot right away.
                if driver && (waiting == 0 || elapsed > 50.0) {
                    this.RetreatDrive(k, car);
                    this.m_retreatNudge[k] = 0;
                    this.m_retreatState[k] = 1;
                    let lr: Int32 = 0;
                    while lr < ArraySize(this.m_retreatRiders) {
                        if this.m_retreatRiderCar[lr] == k {
                            let left: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_retreatRiders[lr]) as ScriptedPuppet;
                            if IsDefined(left) && !GRDetection.IsNeutralized(left) && !VehicleComponent.IsMountedToVehicle(gi, left)
                                && !this.RetreatOtherCar(lr, left) {
                                this.RetreatOnFoot(left, this.m_retreatSide[k]);
                            }
                        }
                        lr += 1;
                    }
                    this.m_retreatSince[k] = now;
                    this.m_retreatFrom[k] = car.GetWorldPosition();
                    GRDebugLog(gi, "Redada: retirada, auto " + (this.m_retreatSide[k] != 1 ? "de la banda" : "de " + this.m_convoyForce) + " en marcha ("
                        + IntToString(waiting) + " sin subir)", "Spawner");
                } else if living > 0 && !driver && elapsed > 60.0 && !(elapsed < 120.0 && this.RiderOnHisWay(k)) {
                    // RedFalcon: "with it being the end of a raid their isnt as much of a rush": 60 s.
                    this.RetreatWalkOff(k, "sin conductor en 60 s");
                }
            } else if state == 1 && elapsed <= 30.0 && this.DriverDroppedOut(k, car) {
                // Back to boarding.
            } else if state == 1 && elapsed > 10.0 * Cast<Float>(this.m_retreatNudge[k] + 1) && this.m_retreatNudge[k] < 2
                && Vector4.Distance(car.GetWorldPosition(), this.m_retreatFrom[k]) < 3.0 {
                // 2026-12-14 test 23:44 (RedFalcon: "it takes a second to get going so the driver gets in and immediately
                // everyone gets out"): the 12 s "is it moving" check fired while the car was still getting going. Barely
                // moved after 10 s: the drive order is sent again; the walk-off check is now at 25 s.
                this.m_retreatNudge[k] += 1;
                this.RetreatDrive(k, car);
                GRDebugLog(gi, "Redada: retirada, auto " + (this.m_retreatSide[k] != 1 ? "de la banda" : "de " + this.m_convoyForce) + " no arranca, orden de conducir reenviada", "Spawner");
            } else if state == 1 && elapsed > 30.0 {
                if Vector4.Distance(car.GetWorldPosition(), this.m_retreatFrom[k]) < 10.0 {
                    this.RetreatWalkOff(k, "el auto no avanza");
                } else {
                    this.m_retreatState[k] = 2;
                }
            }
            k += 1;
        }
    }

    // 2026-12-14 (RedFalcon: "theres another car. can they look for that first before running"): rider `r`, left
    // behind or whose car gave up, boards the nearest other car of the same side from the raid within 60 m that has a
    // free seat and hasn't left yet (a car nobody picked joins the retreat list in state 0). False if there is none.
    private func RetreatOtherCar(r: Int32, npc: ref<ScriptedPuppet>) -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        let from: Int32 = this.m_retreatRiderCar[r];
        let side: Int32 = this.m_retreatSide[from];
        let best: Int32 = -1;
        let bestK: Int32 = -1;
        let bestSeat: CName;
        let bestD: Float = 60.0;
        let h: Int32 = 0;
        while h < ArraySize(this.m_heldCars) {
            let car: ref<VehicleObject> = GameInstance.FindEntityByID(gi, this.m_heldCars[h]) as VehicleObject;
            if this.m_heldCarSide[h] == side && IsDefined(car) && !car.IsDestroyed() {
                let kk: Int32 = -1;
                let q: Int32 = 0;
                while q < ArraySize(this.m_retreatCars) {
                    if this.m_retreatCars[q] == this.m_heldCars[h] {
                        kk = q;
                    }
                    q += 1;
                }
                let d: Float = Vector4.Distance(car.GetWorldPosition(), npc.GetWorldPosition());
                // 2026-12-15 raid #500: the walk-off sent 3 troopers to the other SUV, which had no driver either and gave
                // up the same second. A car still waiting for its crew after 30 s is skipped.
                if kk != from && (kk < 0 || (this.m_retreatState[kk] == 0 && this.Now() - this.m_retreatSince[kk] < 30.0)) && d < bestD {
                    let seats: array<CName> = GRConvoySeats(this.m_heldCarRecord[h]);
                    for seat in seats {
                        if best != h || bestK != kk {
                            let taken: Bool = false;
                            let t: Int32 = 0;
                            while t < ArraySize(this.m_retreatRiders) {
                                if kk >= 0 && this.m_retreatRiderCar[t] == kk && Equals(this.m_retreatRiderSeat[t], seat) {
                                    taken = true;
                                }
                                t += 1;
                            }
                            if !taken {
                                best = h;
                                bestK = kk;
                                bestSeat = seat;
                                bestD = d;
                            }
                        }
                    }
                }
            }
            h += 1;
        }
        if best < 0 {
            return false;
        }
        if bestK < 0 {
            bestK = ArraySize(this.m_retreatCars);
            ArrayPush(this.m_retreatCars, this.m_heldCars[best]);
            ArrayPush(this.m_retreatSide, side);
            ArrayPush(this.m_retreatState, 0);
            ArrayPush(this.m_retreatSince, this.Now());
            ArrayPush(this.m_retreatNudge, 0);
                        ArrayPush(this.m_retreatFlipAt, 0.0);
            ArrayPush(this.m_retreatFrom, Vector4.EmptyVector());
        }
        this.m_retreatRiderCar[r] = bestK;
        this.m_retreatRiderSeat[r] = bestSeat;
        this.OrderBoard(npc, this.m_heldCars[best], bestSeat);
        GRDebugLog(gi, "Redada: retirada, " + (side != 1 ? "uno de la banda" : "un soldado") + " va a otro auto a "
            + IntToString(Cast<Int32>(bestD)) + " m (" + NameToString(bestSeat) + ")", "Spawner");
        return true;
    }

    // Drive order for retreat car `k`: by road to its side's destination (stronghold / Militech building), else 600 m away.
    private func RetreatDrive(k: Int32, car: ref<VehicleObject>) {
        let dest: Vector4 = this.RetreatDest(this.m_retreatSide[k]);
        if Vector4.IsZero(dest) {
            dest = GRAwayFrom(car, GetPlayer(this.GetGameInstance()), 600.0);
        }
        let drive: ref<AIVehicleDriveToPointAutonomousCommand> = new AIVehicleDriveToPointAutonomousCommand();
        drive.targetPosition = Vector4.Vector4To3(dest);
        drive.minimumDistanceToTarget = 10.0;
        drive.maxSpeed = 25.0;
        drive.minSpeed = 5.0;
        drive.clearTrafficOnPath = false;
        drive.driveDownTheRoadIndefinitely = false;
        drive.needDriver = true;
        let evt: ref<AICommandEvent> = new AICommandEvent();
        evt.command = drive;
        car.QueueEvent(evt);
        car.GetAIComponent().SetInitCmd(drive);
        // 2026-12-15 (RedFalcon: "the sirens should stay on until the cops get back in to leave, then they turn them
        // off"): vanilla only switches them off when V gets out (OnUnmountingEvent, inside IsPlayer()), so they run
        // through the fight; the NCPD car leaving the raid switches them off here.
        if this.m_retreatSide[k] == 1 && Equals(this.m_convoyForce, "NCPD") && IsDefined(car.GetVehicleComponent()) {
            car.GetVehicleComponent().ToggleLightsAndSirens(false, false);
        }
    }

    // True for a raid car while anyone of its side from that raid is still alive and present, or for a living rider
    // assigned to a retreat car that is still boarding or just setting off (state 0/1).
    private func RetreatHolds(id: EntityID) -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        let k: Int32 = 0;
        while k < ArraySize(this.m_heldCars) {
            if this.m_heldCars[k] == id {
                let n: Int32 = 0;
                while n < ArraySize(this.m_heldNPCs) {
                    if this.m_heldNPCSide[n] == this.m_heldCarSide[k] {
                        let member: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_heldNPCs[n]) as ScriptedPuppet;
                        if IsDefined(member) && !GRDetection.IsNeutralized(member) {
                            return true;
                        }
                    }
                    n += 1;
                }
                return false;
            }
            k += 1;
        }
        let r: Int32 = 0;
        while r < ArraySize(this.m_retreatRiders) {
            if this.m_retreatRiders[r] == id {
                let c: Int32 = this.m_retreatRiderCar[r];
                if c >= 0 && c < ArraySize(this.m_retreatState) && this.m_retreatState[c] < 2 {
                    let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as ScriptedPuppet;
                    return IsDefined(npc) && !GRDetection.IsNeutralized(npc);
                }
            }
            r += 1;
        }
        return false;
    }

    // 2026-12-15 raid #500 (RedFalcon: "three got into the car, but no driver"): the SUV's own driver ran off and three
    // troopers sent over from the other SUV took the passenger seats. If no living rider of car `k` holds the driver seat,
    // the nearest one not yet in gets it; if all are already in as passengers, one gets out (instantly) to be re-seated as
    // driver on the next round. True if a seat changed hands.
    private func RetreatClaimDriverSeat(k: Int32) -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        let car: ref<VehicleObject> = GameInstance.FindEntityByID(gi, this.m_retreatCars[k]) as VehicleObject;
        if !IsDefined(car) {
            return false;
        }
        let pick: Int32 = -1;
        let pickMounted: Int32 = -1;
        let holder: Int32 = -1;
        let best: Float = 99999.0;
        let r: Int32 = 0;
        while r < ArraySize(this.m_retreatRiders) {
            if this.m_retreatRiderCar[r] == k {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_retreatRiders[r]) as ScriptedPuppet;
                if IsDefined(npc) && !GRDetection.IsNeutralized(npc) {
                    let cutOff: Bool = ArrayContains(this.m_cutOffIDs, this.m_retreatRiders[r]);
                    if Equals(this.m_retreatRiderSeat[r], n"seat_front_left") {
                        if !cutOff {
                            return false;
                        }
                        holder = r;
                    } else if cutOff {
                        // Can't walk there: not a candidate.
                    } else if VehicleComponent.IsMountedToVehicle(gi, npc) {
                        pickMounted = r;
                    } else {
                        let d: Float = Vector4.Distance(npc.GetWorldPosition(), car.GetWorldPosition());
                        if d < best {
                            best = d;
                            pick = r;
                        }
                    }
                }
            }
            r += 1;
        }
        if pick < 0 && pickMounted >= 0 {
            pick = pickMounted;
            let npc2: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_retreatRiders[pick]) as ScriptedPuppet;
            let data: ref<MountEventData> = new MountEventData();
            data.slotName = this.m_retreatRiderSeat[pick];
            data.mountParentEntityId = this.m_retreatCars[k];
            data.isInstant = true;
            data.ignoreHLS = true;
            let unmount: ref<AIUnmountCommand> = new AIUnmountCommand();
            unmount.mountData = data;
            npc2.GetAIControllerComponent().SendCommand(unmount);
        }
        if pick < 0 {
            return false;
        }
        if holder >= 0 {
            this.m_retreatRiderSeat[holder] = this.m_retreatRiderSeat[pick];
        }
        this.m_retreatRiderSeat[pick] = n"seat_front_left";
        GRDebugLog(gi, "Redada: retirada, auto " + (this.m_retreatSide[k] != 1 ? "de la banda" : "de " + this.m_convoyForce) + " sin conductor: "
            + (pick == pickMounted ? "un pasajero baja para conducir" : "el mas cercano pasa a conducir"), "Spawner");
        return true;
    }

    // 2026-12-15 raid #500 (RedFalcon: "seemed like the driver ran right away. never got to the car"): the retreat set
    // attitudes to neutral but left riders in combat with their threat list (two Animals were only knocked out), and
    // combat behaviour overrides the walk-to-seat order. Clear the threats and drop to Relaxed before each mount order.
    private func RetreatCalm(npc: ref<ScriptedPuppet>) {
        let tracker: ref<TargetTrackerComponent> = npc.GetTargetTrackerComponent();
        if IsDefined(tracker) {
            tracker.ClearThreats();
        }
        let puppet: ref<NPCPuppet> = npc as NPCPuppet;
        if IsDefined(puppet) {
            NPCPuppet.ChangeHighLevelState(puppet, gamedataNPCHighLevelState.Relaxed);
        }
    }

    // Sends the mount order again to every living, unmounted rider of retreat car `k`. With `instant`, only riders within
    // 25 m of the car whom V can't see or who are 40+ m from V, and they are seated at once. Returns how many got it.
    private func RetreatRemount(k: Int32, car: ref<VehicleObject>, instantRound: Bool) -> Int32 {
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        let sent: Int32 = 0;
        let r: Int32 = 0;
        while r < ArraySize(this.m_retreatRiders) {
            if this.m_retreatRiderCar[r] == k {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_retreatRiders[r]) as ScriptedPuppet;
                if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && !VehicleComponent.IsMountedToVehicle(gi, npc) {
                    let ok: Bool = true;
                    let noWay: Bool = !this.CanReachCar(npc, car);
                    let stalls: Int32 = this.RiderStalls(npc);
                    // Two rounds on the same spot: he also gets the seat once V isn't looking, but keeps getting orders.
                    let cutOff: Bool = noWay || stalls >= 2;
                    this.MarkCutOff(this.m_retreatRiders[r], cutOff);
                    // 2026-12-29 (ambush #691, RedFalcon: "they just kinda stood there after being calmed"): from the third
                    // round on, someone 25+ m from the car got no order at all and stood 43 m off until the car gave up.
                    let instant: Bool = instantRound && Vector4.Distance(npc.GetWorldPosition(), car.GetWorldPosition()) < 25.0;
                    if noWay {
                        ok = false;
                    } else if instant {
                        let pos: Vector4 = npc.GetWorldPosition();
                        ok = Vector4.Distance(pos, car.GetWorldPosition()) < 25.0;
                        // A rider within 6 m of the car is seated even in view (a short hop). Never from further off while V
                        // watches (2026-12-29: #682 was still seated from 22 m in plain view after 5 ignored rounds).
                        if ok && IsDefined(player) && Vector4.Distance(pos, car.GetWorldPosition()) >= 6.0 {
                            ok = Vector4.Distance(pos, player.GetWorldPosition()) >= 40.0 || !this.PlayerSeesPos(player, pos);
                        }
                        if !ok {
                            // V is watching: keep him walking instead.
                            instant = false;
                            ok = true;
                        }
                    }
                    // 2026-12-15 (12:32 convoy war: the last Valentinos survivor "walked off" instead of getting in; the log
                    // only said "sienta al instante a 0" = instantly seats 0). Every rider still out now gets a line saying
                    // where they are and why an instant seat was skipped.
                    let rpos: Vector4 = npc.GetWorldPosition();
                    let dCar: Float = Vector4.Distance(rpos, car.GetWorldPosition());
                    let dV: Float = IsDefined(player) ? Vector4.Distance(rpos, player.GetWorldPosition()) : -1.0;
                    let seen: Bool = IsDefined(player) && this.PlayerSeesPos(player, rpos);
                    let hp: Float = GameInstance.GetStatPoolsSystem(gi).GetStatPoolValue(Cast<StatsObjectID>(npc.GetEntityID()), gamedataStatPoolType.Health, true);
                    let inCombat: Bool = NPCPuppet.IsInCombat(npc);
                    let skip: String = "";
                    if noWay {
                        skip = "sin camino a pie, se espera a que V no mire";
                    } else if !ok {
                        skip = dCar >= 25.0 ? "a 25 m o mas del auto" : "V cerca (" + IntToString(Cast<Int32>(dV)) + " m) y lo ve";
                    }
                    GRDebugLog(gi, "Redada: retirada, auto " + IntToString(k + 1) + " pasajero " + IntToString(r + 1) + " sin subir: a " + IntToString(Cast<Int32>(dCar)) + " m del auto, V a "
                        + IntToString(Cast<Int32>(dV)) + " m (lo ve=" + ToString(seen) + "), vida " + FloatToStringPrec(hp, 1) + "%, en combate=" + ToString(inCombat) + this.FoeText(npc)
                        + (ok ? (instant ? ", sentado al instante" : ", orden de subir reenviada") : ", no se sienta: " + skip)
                        + (stalls > 0 ? ", quieto " + IntToString(stalls) + " rondas" : ""), "Spawner");
                    if ok {
                        this.RetreatCalm(npc);
                        ArrayRemove(this.m_runCarIDs, this.m_retreatRiders[r]);
                        if !instant && stalls % 2 == 0 && this.RunToCar(npc, car) {
                            // Running; TickCarRunners boards him there. After a round on the same spot the orders below get a turn.
                        } else if !instant && stalls > 0 && dCar >= 10.0 {
                            // The boarding order isn't moving him: drop it and walk him to the car with a plain move order.
                            this.DropBoardOrder(npc);
                            this.WalkToCar(npc, car);
                        } else {
                            this.SendBoard(npc, this.m_retreatCars[k], this.m_retreatRiderSeat[r], instant);
                        }
                        sent += 1;
                    }
                }
            }
            r += 1;
        }
        return sent;
    }

    // A retreat car that can't go: whoever is in it gets out, and everyone of its crew walks toward the destination.
    private func RetreatWalkOff(k: Int32, why: String) {
        let gi: GameInstance = this.GetGameInstance();
        let r: Int32 = 0;
        while r < ArraySize(this.m_retreatRiders) {
            if this.m_retreatRiderCar[r] == k {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_retreatRiders[r]) as ScriptedPuppet;
                let puppet: ref<NPCPuppet> = npc as NPCPuppet;
                if IsDefined(puppet) && !GRDetection.IsNeutralized(npc) {
                    if VehicleComponent.IsMountedToVehicle(gi, npc) {
                        let data: ref<MountEventData> = new MountEventData();
                        data.slotName = this.m_retreatRiderSeat[r];
                        data.mountParentEntityId = this.m_retreatCars[k];
                        data.isInstant = false;
                        data.ignoreHLS = true;
                        let unmount: ref<AIUnmountCommand> = new AIUnmountCommand();
                        unmount.mountData = data;
                        npc.GetAIControllerComponent().SendCommand(unmount);
                    }
                    this.m_retreatState[k] = 2;
                    if !this.RetreatOtherCar(r, npc) {
                        this.RetreatOnFoot(npc, this.m_retreatSide[k]);
                    }
                }
            }
            r += 1;
        }
        this.m_retreatState[k] = 2;
        GRDebugLog(gi, "Redada: retirada, auto " + (this.m_retreatSide[k] != 1 ? "de la banda" : "de " + this.m_convoyForce) + " se queda (" + why + "), van a pie", "Spawner");
    }

    // Car-lane points (every ~5 m along each lane segment) between minD and maxD from `center` and within 6 m of its
    // height (no overpasses), from the lane data LoadCarLanes keeps (flags, count, then count x/y/z).
    private func RoadPointsNear(center: Vector4, minD: Float, maxD: Float, out pts: array<Vector4>) {
        let near: array<Int32> = this.LanesNear(center, maxD);
        for i in near {
            let count: Int32 = Cast<Int32>(this.m_carLanes[i + 1]);
            let p0: Int32 = i + 2;
            if count >= 2 {
                let k: Int32 = 0;
                while k < count - 1 {
                    let o: Int32 = p0 + k * 3;
                    let a: Vector4 = new Vector4(this.m_carLanes[o], this.m_carLanes[o + 1], this.m_carLanes[o + 2], 1.0);
                    let b: Vector4 = new Vector4(this.m_carLanes[o + 3], this.m_carLanes[o + 4], this.m_carLanes[o + 5], 1.0);
                    let segLen: Float = Vector4.Distance2D(a, b);
                    if Vector4.Distance2D(a, center) < maxD + segLen && segLen > 0.5 {
                        let steps: Int32 = Max(1, Cast<Int32>(segLen / 5.0));
                        let s: Int32 = 0;
                        while s <= steps {
                            let f: Float = Cast<Float>(s) / Cast<Float>(steps);
                            let pt: Vector4 = a + (b - a) * f;
                            let d: Float = Vector4.Distance2D(pt, center);
                            if d >= minD && d <= maxD && AbsF(pt.Z - center.Z) < 6.0 {
                                ArrayPush(pts, pt);
                            }
                            s += 1;
                        }
                    }
                    k += 1;
                }
            }
        }
    }

    // Keeps the marker hidden (invisible, no collision, silent, senses/scanning off, neutral to V; redone every 5 s for
    // LOD swaps) and on its spot. Deleted once every car (gang and Militech) is unloaded.
    private func TickConvoyMarker(now: Float) {
        if !EntityID.IsDefined(this.m_convoyMarkerID) {
            return;
        }
        let driving: Bool = false;
        let c: Int32 = 0;
        while c < ArraySize(this.m_convoyCars) {
            if this.m_convoyCarState[c] != 4 {
                driving = true;
            }
            c += 1;
        }
        if !driving {
            this.ConvoyDeleteMarker();
            return;
        }
        let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_convoyMarkerID) as ScriptedPuppet;
        if !IsDefined(npc) {
            return;
        }
        if this.m_convoyMarkerHiddenAt <= 0.0 || now - this.m_convoyMarkerHiddenAt >= 5.0 {
            let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
            if IsDefined(player) && IsDefined(npc.GetAttitudeAgent()) && IsDefined(player.GetAttitudeAgent()) {
                npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Neutral);
            }
            let puppet: ref<NPCPuppet> = npc as NPCPuppet;
            if IsDefined(puppet) {
                puppet.DisableCollision();
            }
            GRHideEntityParts(npc, true);
            let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(this.GetGameInstance());
            let right: ref<ItemObject> = ts.GetItemInSlot(npc, t"AttachmentSlots.WeaponRight");
            if IsDefined(right) {
                GRHideEntityParts(right, false);
            }
            let left: ref<ItemObject> = ts.GetItemInSlot(npc, t"AttachmentSlots.WeaponLeft");
            if IsDefined(left) {
                GRHideEntityParts(left, false);
            }
            this.m_convoyMarkerHiddenAt = now;
        }
        if Vector4.Distance2D(npc.GetWorldPosition(), this.m_convoyMarkerPos) > 1.5 {
            GameInstance.GetTeleportationFacility(this.GetGameInstance()).Teleport(npc, this.m_convoyMarkerPos, Quaternion.ToEulerAngles(npc.GetWorldOrientation()));
        }
    }

    private func ConvoyDeleteMarker() {
        if EntityID.IsDefined(this.m_convoyMarkerID) {
            GameInstance.GetDynamicEntitySystem().DeleteEntity(this.m_convoyMarkerID);
            let none: EntityID;
            this.m_convoyMarkerID = none;
        }
    }

    // The car this one follows: the nearest earlier car of the same side still driving in (state 3, not arrived); for
    // the front chaser, the last gang car still driving in. -1 = this is the lead gang car (or everyone ahead stopped).
    // 2026-12-15 13:22 test (RedFalcon: "they came from all different directions" / "chain"): the front chaser, chasing
    // the marker on its own, also turned off the route ~115 m out and its follower went with it; only the lead gang car
    // reliably takes the gang's road, so the whole convoy now chains behind it.
    // 2026-12-15 (RedFalcon: "a chaser follows a chasee each?" / "yes"): with 2 cars a side, pairs instead of one long
    // chain. Gang cars as before (the lead chases the marker, the next follows it). Chaser n chases gang car n's driver
    // (wrapping if fewer gang cars), only that one; never a car of its own side (same-side chasing
    // rear-ended or crawled behind, 15:43). Same pairing as ConvoyHunt at the end.
    private func ConvoyLeader(car: Int32) -> Int32 {
        if this.m_convoyCarSide[car] == 0 {
            let k: Int32 = car - 1;
            while k >= 0 {
                if this.m_convoyCarSide[k] == 0 && this.ConvoyStillDriving(k) {
                    return k;
                }
                k -= 1;
            }
            return -1;
        }
        let gangCars: array<Int32>;
        let chaserIdx: Int32 = 0;
        let g: Int32 = 0;
        while g < ArraySize(this.m_convoyCars) {
            if this.m_convoyCarSide[g] == 0 {
                ArrayPush(gangCars, g);
            } else if g < car {
                chaserIdx += 1;
            }
            g += 1;
        }
        // 16:56 test: chaser 3's own gang car arrived, it switched to gang car 2, which was BEHIND it, and U-turned (nose
        // 173 deg off the marker, rescued). Own gang car only; once that one stops, the marker / the 50 m hunt.
        let n: Int32 = ArraySize(gangCars);
        if n > 0 {
            let gc: Int32 = gangCars[chaserIdx % n];
            if this.ConvoyStillDriving(gc) {
                return gc;
            }
            // 2026-12-15 Barghest hunts 21:48 / 21:56 (a roundabout; RedFalcon: "yes, do the 50m follow"): when the gang
            // car arrived first, chasers 114-130 m back got a fresh route to the marker and turned round (22:00, with the
            // chasers already inside 50 m, was clean). A gang car that has arrived (within 50 m of the marker, driver
            // still in) stays this chaser's leader until the chaser itself is within 50 m: it keeps chasing that driver,
            // a person standing still like the marker, along the road the gang took.
            let me: ref<VehicleObject> = this.ConvoyCar(car);
            let gv: ref<VehicleObject> = this.ConvoyCar(gc);
            if IsDefined(me) && IsDefined(gv) && EntityID.IsDefined(this.m_convoyMarkerID) && this.m_convoyCarState[gc] == 3
                && Vector4.Distance2D(gv.GetWorldPosition(), this.m_convoyMarkerPos) <= 50.0
                && Vector4.Distance2D(me.GetWorldPosition(), this.m_convoyMarkerPos) > 50.0
                && IsDefined(VehicleComponent.GetDriverMounted(this.GetGameInstance(), gv.GetEntityID())) {
                return gc;
            }
        }
        return -1;
    }

    // A convoy car that has stopped for good (arrived or unloaded) within 30 m ahead of this one, or -1.
    private func ConvoyBlockedBy(car: Int32, vpos: Vector4, vehicle: ref<VehicleObject>) -> Int32 {
        let fwd: Vector4 = vehicle.GetWorldForward();
        fwd.Z = 0.0;
        fwd = Vector4.Normalize(fwd);
        let k: Int32 = 0;
        while k < ArraySize(this.m_convoyCars) {
            // 15:17 test: also a car merely standing 1 s+ (the queue waited 10 s for the front car to count as arrived).
            let standing: Bool = this.m_convoyCarState[k] == 3 && this.m_convoyCarStill[k] > 0.0 && this.Now() - this.m_convoyCarStill[k] >= 1.0;
            if k != car && (this.m_convoyCarState[k] == 4 || StrLen(this.m_convoyCarWaitWhy[k]) > 0 || standing) {
                let kv: ref<VehicleObject> = this.ConvoyCar(k);
                if IsDefined(kv) {
                    let to: Vector4 = kv.GetWorldPosition() - vpos;
                    to.Z = 0.0;
                    let d: Float = Vector4.Length(to);
                    if d < 30.0 && Vector4.Dot(Vector4.Normalize(to), fwd) > 0.5 {
                        return k;
                    }
                }
            }
            k += 1;
        }
        return -1;
    }

    // 2026-12-15 (RedFalcon: "it may be that the car it was following stopped, so it stopped chasing it and everyone
    // behind it stopped too"): 15:06, gang car 3 stopped 41 m out, car 4 stopped behind it, then chasers 5-8. A car
    // standing 1.5 s+ is no longer anyone's leader; the one behind takes the next moving car (or the marker).
    private func ConvoyStillDriving(k: Int32) -> Bool {
        if this.m_convoyCarStill[k] > 0.0 && this.Now() - this.m_convoyCarStill[k] >= 1.5 && this.Now() - this.m_convoyCarTime[k] > 4.0 {
            return false;
        }
        return this.m_convoyCarState[k] == 3 && StrLen(this.m_convoyCarWaitWhy[k]) == 0 && IsDefined(this.ConvoyCar(k));
    }

    // 2026-12-15 13:06 / 13:09 tests (RedFalcon: "that one was wonky"): cars further back in a column, all chasing the
    // marker, turned sideways 20-30 m after setting off (stall probe: nothing ahead, calm driver, off the lane, nose
    // 83-148 deg off the marker), as if the driving AI picked another route (a U-turn or side street) from back there.
    // The front car of each column chases the marker as before; the others follow the car ahead, 8-15 m back, and switch
    // to the marker within 50 m of it or once that car stops. Follow order as Night City Allies uses it.
    private func ConvoyDriveOrder(car: Int32, vehicle: ref<VehicleObject>, player: ref<PlayerPuppet>) {
        let leader: Int32 = this.ConvoyLeader(car);
        let toMarker: Float = Vector4.Distance2D(vehicle.GetWorldPosition(), this.m_convoyMarkerPos);
        let ahead: ref<VehicleObject> = leader >= 0 ? this.ConvoyCar(leader) : null;
        if IsDefined(ahead) && EntityID.IsDefined(this.m_convoyMarkerID) && toMarker > 50.0 && !this.m_convoyCarChainOff[car] {
            // 2026-12-15 (RedFalcon: "i had a follower in the road and i think the cars stopped for her" / "when they were
            // all heading to the single point they had no issues taking us out"): AIVehicleFollowCommand brakes for
            // people in the road (all three chasers stopped at 13:53:10 with nothing solid ahead); the chase order doesn't.
            // Same chain, chase order on the car ahead. Behind a car of the other side (front chaser -> last gang car) keep
            // 20-30 m so they don't ram it.
            // 2026-12-15 tests 14:09 / 14:36 / 14:48 (RedFalcon: "the chasing cars just kind of stopped" / "no stopping
            // and going again will look wrong"): the chase order on a CAR matches its speed, so any slowdown grew down
            // the chain until the back cars sat at 0 m/s. A refreshed drive-to-point order was tried next (14:54).
            let crossSide: Bool = this.m_convoyCarSide[leader] != this.m_convoyCarSide[car];
            // 14:54 test (RedFalcon: "they came from all different directions, and some got stuck pathfinding"): the
            // drive-to-point order picks its own route on every refresh (gang car 2 ended up 174 deg off the marker, five
            // stuck rescues). Back to the follow order, the clean 13:36 / 13:38 runs; a car it leaves standing 2 s (a person
            // in the road) switches to the marker chase below.
            // 2026-12-15 (RedFalcon: "let's just do that quick and see from the start"): trial, the chain on the ramming
            // chase order (ConvoyChase) instead of the follow order. Follow-order block: backups/Spawner.reds.2026-12-15_ramchain.
            // 2026-12-15 (RedFalcon: "car chases happen all the time in game, so i feel like we're missing something"):
            // the vanilla in-car chase (InVehicleCombatDecorator) targets the PERSON (its combat target, even riding in a
            // car), 3-10 m. Every chase we aimed at a person (the marker) drove; every one aimed at a car stalled. So the
            // chain chases the driver of the car ahead (the car itself only if it has no driver).
            let aheadDriver: ref<GameObject> = VehicleComponent.GetDriverMounted(this.GetGameInstance(), ahead.GetEntityID());
            let chaseTarget: ref<GameObject> = IsDefined(aheadDriver) ? aheadDriver : ahead;
            this.m_convoyCarLeadNow[car] = leader;
            // 15:17 test (RedFalcon: "once the last chased car moved, the other piled through"): the front chaser held
            // its 20-30 m gap behind a stopped gang car and the column sat behind it. Vanilla's own gap, 3-10 m, with
            // ramming: a stopped car gets rammed instead of waited for.
            // 15:43 test (RedFalcon: "one car showed up"): chaser 3 chasing chaser 2's driver at 3-10 m with ramming
            // rear-ended it 145 m out; both stuck off the lane, car 2's crew fought in the car and bailed 104 m from V.
            // Same side: 8-15 m, no ramming. Ramming only at the other side (front chaser -> last gang car).
            if crossSide {
                this.ConvoyChase(vehicle, chaseTarget, 3.0, 10.0);
            } else {
                this.ConvoyChaseCalm(vehicle, chaseTarget, 8.0, 15.0);
            }
            this.m_convoyCarChainAt[car] = this.Now();
            this.m_convoyCarFollowMode[car] = true;
            return;
        }
        this.m_convoyCarFollowMode[car] = false;
        // Chaos at the end: gang cars other than the lead fan out to their own spots around the marker. 2026-12-15
        // (RedFalcon: "let's have both sides fan out"): the chasers too, within 50 m of the marker, to spots short of it on
        // their approach side (the charge queued them behind each other); the charge stays as the fallback with no spot.
        if this.m_convoyCarDetour[car] > 0.0 && !this.m_convoyCarRam[car] {
            this.ConvoyDetourDrive(car, vehicle);
            return;
        }
        if this.m_convoyCarRam[car] && this.ConvoyRam(vehicle) {
            return;
        }
        // 2026-12-15 test 15:24 (RedFalcon: "dang it still froze up for a sec"): chasers sent by drive-to-point to their
        // spots 21-23 m past the marker sat at 0 m/s with nothing ahead (and again on the detour, same order) until the
        // 8 s stuck rule. Chasers now hunt a gang crew member instead, as the vanilla in-car chase does (person target,
        // 3-10 m, ramming), spread over the gang cars in turn.
        if EntityID.IsDefined(this.m_convoyMarkerID) && this.m_convoyCarSide[car] == 1 && toMarker <= 50.0 && this.ConvoyHunt(car, vehicle) {
            return;
        }
        let fanSide: Bool = this.m_convoyCarSide[car] == 0;
        if EntityID.IsDefined(this.m_convoyMarkerID) && fanSide && this.ConvoyFanSpot(car, vehicle) {
            if this.m_convoyCarSide[car] == 1 {
                // Same flag as the charge: get out once stopped, or within 10 m of an unloaded gang car.
                this.m_convoyCarBarrel[car] = true;
            }
            let drive: ref<AIVehicleDriveToPointAutonomousCommand> = new AIVehicleDriveToPointAutonomousCommand();
            drive.targetPosition = Vector4.Vector4To3(this.m_convoyCarFanSpot[car]);
            drive.minimumDistanceToTarget = 3.0;
            drive.maxSpeed = 18.0;
            // RedFalcon 2026-12-15: "slightly faster lower speed would be good" (was 4).
            drive.minSpeed = 7.0;
            drive.clearTrafficOnPath = true;
            drive.driveDownTheRoadIndefinitely = false;
            drive.needDriver = true;
            let devt: ref<AICommandEvent> = new AICommandEvent();
            devt.command = drive;
            vehicle.QueueEvent(devt);
            return;
        }
        // 14:48 test: a chaser leaving the chain 60-90 m out charged from there; the charge is for the last 50 m.
        if EntityID.IsDefined(this.m_convoyMarkerID) && this.m_convoyCarSide[car] == 1 && toMarker <= 50.0 {
            let target: ref<VehicleObject>;
            let best: Float = 120.0;
            let g: Int32 = 0;
            while g < ArraySize(this.m_convoyCars) {
                if this.m_convoyCarSide[g] == 0 {
                    let gv: ref<VehicleObject> = this.ConvoyCar(g);
                    if IsDefined(gv) && Vector4.Distance2D(gv.GetWorldPosition(), vehicle.GetWorldPosition()) < best {
                        best = Vector4.Distance2D(gv.GetWorldPosition(), vehicle.GetWorldPosition());
                        target = gv;
                    }
                }
                g += 1;
            }
            if IsDefined(target) {
                if !this.m_convoyCarBarrel[car] {
                    GRDebugLog(this.GetGameInstance(), "Convoy: auto " + IntToString(car + 1) + " embiste hacia la banda (auto de la banda a " + IntToString(Cast<Int32>(best)) + " m)", "Spawner");
                }
                this.m_convoyCarBarrel[car] = true;
                // 2026-12-15 test 14:36: a chase order on a parked gang car stopped 40 m short of it (as the chain did
                // behind a slow car). The marker sits among the gang cars and its chase never stalled.
                let bm: ref<GameObject> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_convoyMarkerID) as GameObject;
                if IsDefined(bm) {
                    this.ConvoyChase(vehicle, bm, 0.0, 4.0);
                    return;
                }
            }
        }
        if this.m_convoyCarSide[car] == 0 {
            let marker: ref<GameObject> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_convoyMarkerID) as GameObject;
            if IsDefined(marker) {
                this.ConvoyChase(vehicle, marker, 4.0, 10.0);
            } else {
                this.SendApproachCommand(vehicle, player);
            }
        } else {
            this.ConvoyPursue(car, vehicle, player);
        }
    }

    // A gang car's own stop spot: 10-18 m from the marker at its own angle off the approach (+-70, +-140, +-35 deg by
    // fan index), on ground within 4 m of the marker's height. The lead gang car (fan index 0) keeps the marker.
    // Chasers get spots too: 18-26 m out on their approach side (+-150, +-120, +-170, +-100 deg off the approach).
    private func ConvoyFanSpot(car: Int32, vehicle: ref<VehicleObject>) -> Bool {
        if !Vector4.IsZero(this.m_convoyCarFanSpot[car]) {
            return true;
        }
        let side: Int32 = this.m_convoyCarSide[car];
        let idx: Int32 = 0;
        let g: Int32 = 0;
        while g < car {
            if this.m_convoyCarSide[g] == side {
                idx += 1;
            }
            g += 1;
        }
        if side == 0 && idx == 0 {
            return false;
        }
        if side == 1 {
            idx += 1;
        }
        let approach: Vector4 = this.m_convoyMarkerPos - vehicle.GetWorldPosition();
        approach.Z = 0.0;
        approach = Vector4.Normalize(approach);
        // Chasers: behind the marker as seen from their approach (180 = straight back the way they came), 18-26 m out.
        let angles: array<Float> = side == 0 ? [70.0, -70.0, 140.0, -140.0, 35.0, -35.0, 105.0, -105.0]
            : [150.0, -150.0, 120.0, -120.0, 170.0, -170.0, 100.0, -100.0];
        let rMin: Float = side == 0 ? 10.0 : 18.0;
        let rMax: Float = side == 0 ? 18.0 : 26.0;
        let tries: Int32 = 0;
        while tries < ArraySize(angles) {
            let a: Float = angles[(idx - 1 + tries) % ArraySize(angles)];
            let off: Vector4 = Vector4.RotateAxis(approach, new Vector4(0.0, 0.0, 1.0, 0.0), Deg2Rad(a)) * RandRangeF(rMin, rMax);
            let spot: Vector4 = this.m_convoyMarkerPos + off;
            let gz: Float;
            // 15:17 test: with the marker straight down the road, a chaser spot (150 deg, 25 m) landed on V; the front
            // chaser stopped beside V and the rest queued behind it. Keep spots 15 m+ from V.
            let vp: ref<PlayerPuppet> = GameInstance.GetPlayerSystem(this.GetGameInstance()).GetLocalPlayerMainGameObject() as PlayerPuppet;
            let farFromV: Bool = !IsDefined(vp) || Vector4.Distance2D(spot, vp.GetWorldPosition()) >= 15.0;
            if farFromV && this.GroundNear(spot, this.m_convoyMarkerPos.Z, 4.0, gz) && !this.ConvoyTooClose(spot, this.m_convoyCarFanSpot) {
                spot.Z = gz;
                this.m_convoyCarFanSpot[car] = spot;
                GRDebugLog(this.GetGameInstance(), "Convoy: auto " + IntToString(car + 1) + " se abre a su sitio (" + IntToString(Cast<Int32>(a)) + " grados, "
                    + IntToString(Cast<Int32>(Vector4.Distance2D(spot, this.m_convoyMarkerPos))) + " m del marcador)", "Spawner");
                return true;
            }
            tries += 1;
        }
        GRDebugLog(this.GetGameInstance(), "Convoy: auto " + IntToString(car + 1) + " sin sitio para abrirse, va al marcador", "Spawner");
        return false;
    }

    // 2026-12-15 (RedFalcon: "if a car is upside down with passengers they cant get out. at that point we'd want to
    // teleport them out right next to the car"): everyone of ours still mounted in `vehicle` is force-unmounted and put on
    // the navmesh beside it. Returns how many.
    private func FlipRescue(vehicle: ref<VehicleObject>, fightersOnly: Bool) -> Int32 {
        let gi: GameInstance = this.GetGameInstance();
        let mf: ref<IMountingFacility> = GameInstance.GetMountingFacility(gi);
        let carPos: Vector4 = vehicle.GetWorldPosition();
        let moved: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[i]) as ScriptedPuppet;
            if IsDefined(npc) && !(fightersOnly && (GRDetection.IsNeutralized(npc) || GRDetection.Runs(gi, this.m_entityIDs[i]))) {
                let info: MountingInfo = mf.GetMountingInfoSingleWithObjects(npc);
                if Equals(info.parentId, vehicle.GetEntityID()) {
                    let instant: ref<AIEvent> = new AIEvent();
                    instant.name = n"InstantUnmount";
                    npc.QueueEvent(instant);
                    let req: ref<UnmountingRequest> = new UnmountingRequest();
                    req.lowLevelMountingInfo = info;
                    mf.Unmount(req);
                    let spot: Vector4 = this.EscortSpot(new Vector4(carPos.X, carPos.Y, carPos.Z + 1.0, 1.0), moved);
                    GameInstance.GetTeleportationFacility(gi).Teleport(npc, spot, Quaternion.ToEulerAngles(npc.GetWorldOrientation()));
                    moved += 1;
                    if fightersOnly {
                        GRDebugLog(gi, "Redada: sacado del auto parado: " + TDBID.ToStringDEBUG(npc.GetRecordID()) + "#" + EntityID.ToDebugString(this.m_entityIDs[i]), "Spawner");
                    }
                }
            }
            i += 1;
        }
        return moved;
    }

    // Upside down or on its side (up vector under ~70 deg from vertical).
    private func CarIsFlipped(vehicle: ref<VehicleObject>) -> Bool {
        return vehicle.IsFlippedOver() || Vector4.Dot(vehicle.GetWorldUp(), new Vector4(0.0, 0.0, 1.0, 0.0)) < 0.35;
    }

    // Detour round a jam: drive-to-point plans its own route (the reason it wandered as a chain order), here on purpose,
    // to the car's own stop spot (the marker for the lead gang car).
    private func ConvoyDetourDrive(car: Int32, vehicle: ref<VehicleObject>) {
        if this.m_convoyCarSide[car] == 1 && this.ConvoyHunt(car, vehicle) {
            return;
        }
        let goal: Vector4 = this.m_convoyMarkerPos;
        if this.ConvoyFanSpot(car, vehicle) {
            goal = this.m_convoyCarFanSpot[car];
        }
        let drive: ref<AIVehicleDriveToPointAutonomousCommand> = new AIVehicleDriveToPointAutonomousCommand();
        drive.targetPosition = Vector4.Vector4To3(goal);
        drive.minimumDistanceToTarget = 3.0;
        drive.maxSpeed = 18.0;
        drive.minSpeed = 7.0;
        drive.clearTrafficOnPath = true;
        drive.driveDownTheRoadIndefinitely = false;
        drive.needDriver = true;
        let evt: ref<AICommandEvent> = new AICommandEvent();
        evt.command = drive;
        vehicle.QueueEvent(evt);
    }

    // A chaser hunts one gang crew member: chaser n takes gang car n (in turn), its driver or any living rider of it, and
    // keeps that person (on foot too, once out). Falls back to any living gang rider. Chase 3-10 m with ramming.
    private func ConvoyHunt(car: Int32, vehicle: ref<VehicleObject>) -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        let prey: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_convoyCarPrey[car]) as ScriptedPuppet;
        if !IsDefined(prey) || prey.IsDead() || ScriptedPuppet.IsDefeated(prey) {
            prey = null;
            let gangCars: array<Int32>;
            let chaserIdx: Int32 = 0;
            let g: Int32 = 0;
            while g < ArraySize(this.m_convoyCars) {
                if this.m_convoyCarSide[g] == 0 {
                    ArrayPush(gangCars, g);
                } else if g < car {
                    chaserIdx += 1;
                }
                g += 1;
            }
            let n: Int32 = ArraySize(gangCars);
            let t: Int32 = 0;
            while t < n && !IsDefined(prey) {
                let gc: Int32 = gangCars[(chaserIdx + t) % n];
                let gv: ref<VehicleObject> = this.ConvoyCar(gc);
                if IsDefined(gv) {
                    prey = VehicleComponent.GetDriverMounted(gi, gv.GetEntityID()) as ScriptedPuppet;
                }
                let r: Int32 = 0;
                while r < ArraySize(this.m_convoyRiderIDs) && (!IsDefined(prey) || prey.IsDead()) {
                    if this.m_convoyRiderCar[r] == gc {
                        prey = GameInstance.FindEntityByID(gi, this.m_convoyRiderIDs[r]) as ScriptedPuppet;
                    }
                    r += 1;
                }
                if IsDefined(prey) && (prey.IsDead() || ScriptedPuppet.IsDefeated(prey)) {
                    prey = null;
                }
                t += 1;
            }
            if !IsDefined(prey) {
                return false;
            }
            this.m_convoyCarPrey[car] = prey.GetEntityID();
            GRDebugLog(gi, "Convoy: auto " + IntToString(car + 1) + " caza a un miembro de la banda (a "
                + IntToString(Cast<Int32>(Vector4.Distance2D(prey.GetWorldPosition(), vehicle.GetWorldPosition()))) + " m)", "Spawner");
        }
        this.m_convoyCarBarrel[car] = true;
        // 2026-12-15 (RedFalcon: "what if we make it so that if its within 5m of its target they can get out" / "let's
        // try"): 0-4 m instead of vanilla's 3-10 m, so it actually closes within 5 m (usually into the prey's car).
        this.m_convoyCarAim[car] = prey.GetEntityID();
        this.ConvoyChase(vehicle, prey, 0.0, 4.0);
        return true;
    }

    // Ram the stopped convoy car `jam` ahead: chase its driver, or a living rider of it within 15 m of it, at 0-2 m with
    // ramming. False if there's nobody to aim at.
    private func ConvoyRamAhead(car: Int32, vehicle: ref<VehicleObject>, jam: Int32) -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        let jv: ref<VehicleObject> = this.ConvoyCar(jam);
        if !IsDefined(jv) {
            return false;
        }
        let target: ref<ScriptedPuppet> = VehicleComponent.GetDriverMounted(gi, jv.GetEntityID()) as ScriptedPuppet;
        let r: Int32 = 0;
        while r < ArraySize(this.m_convoyRiderIDs) && (!IsDefined(target) || target.IsDead()) {
            if this.m_convoyRiderCar[r] == jam {
                let p: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_convoyRiderIDs[r]) as ScriptedPuppet;
                if IsDefined(p) && !p.IsDead() && Vector4.Distance2D(p.GetWorldPosition(), jv.GetWorldPosition()) < 15.0 {
                    target = p;
                }
            }
            r += 1;
        }
        if !IsDefined(target) || target.IsDead() {
            return false;
        }
        this.m_convoyCarRamAhead[car] = this.Now();
        this.m_convoyCarAim[car] = target.GetEntityID();
        this.m_convoyCarStill[car] = 0.0;
        this.ConvoyChase(vehicle, target, 0.0, 2.0);
        GRDebugLog(gi, "Convoy: auto " + IntToString(car + 1) + " embiste al auto " + IntToString(jam + 1) + " parado delante", "Spawner");
        return true;
    }

    // Marker chase with the vanilla ramming and boosted driving on: shoves through whatever is in the way.
    private func ConvoyRam(vehicle: ref<VehicleObject>) -> Bool {
        let marker: ref<GameObject> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_convoyMarkerID) as GameObject;
        if !IsDefined(marker) {
            return false;
        }
        let chase: ref<AIVehicleChaseCommand> = new AIVehicleChaseCommand();
        chase.target = marker;
        chase.distanceMin = 0.0;
        chase.distanceMax = 4.0;
        chase.forcedStartSpeed = 10.0;
        chase.ignoreChaseVehiclesLimit = true;
        chase.aggressiveRamming = true;
        chase.boostDrivingStats = true;
        let evt: ref<AICommandEvent> = new AICommandEvent();
        evt.command = chase;
        vehicle.QueueEvent(evt);
        return true;
    }

    // Chase without ramming or boosted driving (same-side chain links).
    private func ConvoyChaseCalm(vehicle: ref<VehicleObject>, target: ref<GameObject>, minD: Float, maxD: Float) {
        let chase: ref<AIVehicleChaseCommand> = new AIVehicleChaseCommand();
        chase.target = target;
        chase.distanceMin = minD;
        chase.distanceMax = maxD;
        chase.forcedStartSpeed = 10.0;
        chase.ignoreChaseVehiclesLimit = true;
        let evt: ref<AICommandEvent> = new AICommandEvent();
        evt.command = chase;
        vehicle.QueueEvent(evt);
    }

    private func ConvoyChase(vehicle: ref<VehicleObject>, target: ref<GameObject>, minD: Float, maxD: Float) {
        let chase: ref<AIVehicleChaseCommand> = new AIVehicleChaseCommand();
        chase.target = target;
        chase.distanceMin = minD;
        chase.distanceMax = maxD;
        chase.forcedStartSpeed = 10.0;
        chase.ignoreChaseVehiclesLimit = true;
        // 2026-12-15 (RedFalcon: "with the current design we could try aggressive ramming from the start to see how it
        // looks"): every convoy chase order (lead gang car, cars off the chain, charge) rams and drives boosted.
        chase.aggressiveRamming = true;
        chase.boostDrivingStats = true;
        let evt: ref<AICommandEvent> = new AICommandEvent();
        evt.command = chase;
        vehicle.QueueEvent(evt);
    }

    private func ConvoyCar(car: Int32) -> ref<VehicleObject> {
        return GameInstance.FindEntityByID(this.GetGameInstance(), this.m_convoyCars[car]) as VehicleObject;
    }

    private func ConvoyMountData(rider: Int32, instant: Bool) -> ref<MountEventData> {
        let data: ref<MountEventData> = new MountEventData();
        data.slotName = this.m_convoyRiderSeat[rider];
        data.mountParentEntityId = this.m_convoyCars[this.m_convoyRiderCar[rider]];
        data.isInstant = instant;
        data.ignoreHLS = true;
        return data;
    }

    // Militech SUVs pursue the lead gang car still driving (else V).
    private func ConvoyPursue(car: Int32, vehicle: ref<VehicleObject>, player: ref<PlayerPuppet>) {
        // 2026-12-15 raid #525 x2 (RedFalcon: "i'm standing in the same spot everytime since it reliably fails"): under the
        // follow order below both SUVs sat at 0 m/s from spawn (or crept the wrong way and stopped), like #519, while the
        // gang cars from the same spot, chasing the standing marker, always arrive. The old reason to drop the marker
        // chase for Militech (veering in #503/#508/#513) turned out to be the police reaction preset on the GR trooper
        // copies, since replaced by plain troopers. So Militech chases the marker again, stopping 15-25 m short.
        let marker: ref<GameObject> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_convoyMarkerID) as GameObject;
        if IsDefined(marker) {
            this.ConvoyChase(vehicle, marker, 15.0, 25.0);
            return;
        }
        let target: ref<GameObject> = player;
        // 2026-12-14 (raid #385): following the FIRST gang car failed when that car got stuck 90 m out; the SUVs drove
        // off to 423 m. Now the gang car closest to the drop-off (re-picked on every resend).
        let goal: Vector4 = EntityID.IsDefined(this.m_convoyMarkerID) ? this.m_convoyMarkerPos : player.GetWorldPosition();
        let best: Float = 99999.0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_convoyCars) {
            if this.m_convoyCarSide[i] == 0 && this.m_convoyCarState[i] >= 2 {
                let gangCar: ref<VehicleObject> = this.ConvoyCar(i);
                if IsDefined(gangCar) {
                    let d: Float = Vector4.Distance2D(gangCar.GetWorldPosition(), goal);
                    if d < best {
                        best = d;
                        target = gangCar;
                    }
                }
            }
            i += 1;
        }
        // 2026-12-14 (raids #513, #508, #503): a chase on the gang car or on the marker sent the SUV looping away
        // (up to 432 m out). Now the follow order Night City Allies uses to keep cars behind V: tail the gang car
        // 12-20 m back and stop when it stops (useTraffic must be false or the car never moves, per NCA).
        let follow: ref<AIVehicleFollowCommand> = new AIVehicleFollowCommand();
        follow.target = target;
        follow.distanceMin = 12.0;
        follow.distanceMax = 20.0;
        follow.stopWhenTargetReached = false;
        follow.useTraffic = false;
        follow.needDriver = true;
        // Gangs of Night City's chases (vehicle_follow_entity) and NCLives' bike follow both set useKinematic.
        follow.useKinematic = true;
        let evt: ref<AICommandEvent> = new AICommandEvent();
        evt.command = follow;
        vehicle.QueueEvent(evt);
    }

    // Everyone in car `car` gets out (or, if `mounted` is false, never got in), turns on raid hostility, and the car's
    // on-foot extras spawn beside it.
    private func ConvoyUnload(car: Int32, player: ref<PlayerPuppet>, mounted: Bool, why: String) {
        let gi: GameInstance = this.GetGameInstance();
        let vehicle: ref<VehicleObject> = this.ConvoyCar(car);
        let carPos: Vector4 = IsDefined(vehicle) ? vehicle.GetWorldPosition() : this.m_convoyCarLastPos[car];
        let r: Int32 = 0;
        while r < ArraySize(this.m_convoyRiderIDs) {
            if this.m_convoyRiderCar[r] == car && !this.m_convoyRiderOut[r] {
                this.m_convoyRiderOut[r] = true;
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_convoyRiderIDs[r]) as ScriptedPuppet;
                if IsDefined(npc) {
                    if mounted {
                        let unmount: ref<AIUnmountCommand> = new AIUnmountCommand();
                        unmount.mountData = this.ConvoyMountData(r, false);
                        npc.GetAIControllerComponent().SendCommand(unmount);
                    }
                    let index: Int32 = this.IndexOf(this.m_convoyRiderIDs[r]);
                    if index >= 0 {
                        if this.m_convoyUnloadQuiet {
                            ArrayPush(this.m_convoyRunners, r);
                            ArrayPush(this.m_convoyRunSent, false);
                        } else {
                            this.SetRaidHostility(index, npc);
                        }
                        this.m_spawnPositions[index] = npc.GetWorldPosition();
                        this.LogRaidStats(index, npc, player);
                    }
                }
            }
            r += 1;
        }
        let side: Int32 = this.m_convoyCarSide[car];
        let orientation: Quaternion = IsDefined(vehicle) ? vehicle.GetWorldOrientation() : Quaternion.BuildFromDirectionVector(new Vector4(0.0, 1.0, 0.0, 0.0));
        // Extras get out on the far side of the car from V.
        let away: Vector4 = carPos - player.GetWorldPosition();
        away.Z = 0.0;
        let behindCar: Vector4 = carPos + Vector4.Normalize(away) * 3.0;
        let saved: Int32 = this.m_spawnSide;
        this.m_spawnSide = side;
        let footSpawned: Int32 = 0;
        let f: Int32 = 0;
        while f < ArraySize(this.m_convoyFootRecords) {
            if this.m_convoyFootCar[f] == car {
                this.SpawnAt(0, this.m_convoyFootRecords[f], "", this.EscortSpot(behindCar, footSpawned), orientation, "", "");
                ArrayErase(this.m_convoyFootRecords, f);
                ArrayErase(this.m_convoyFootCar, f);
                footSpawned += 1;
            } else {
                f += 1;
            }
        }
        this.m_spawnSide = saved;
        this.m_convoyCarState[car] = 4;
        this.m_convoyCarTime[car] = this.Now();
        GRDebugLog(gi, "Convoy: " + (side == 0 ? "banda" : this.m_convoyForce) + " auto " + IntToString(car + 1) + " se bajan (" + why
            + (IsDefined(vehicle) ? ", a " + IntToString(Cast<Int32>(Vector4.Distance2D(carPos, player.GetWorldPosition()))) + " m de V" : "")
            + (footSpawned > 0 ? ", +" + IntToString(footSpawned) + " a pie" : "") + ")", "Spawner");
    }

    // 2026-12-14 (RedFalcon: "they seem to only focus on V"): right after a group gets out, every NPC already on the
    // ground gets the nearest enemy of the other side as a threat, so the gang's first target is Militech, not V
    // (same move as ProvokeRaid, but also for NPCs already in combat).
    private func ConvoyPointAtEnemies() {
        let gi: GameInstance = this.GetGameInstance();
        let pointed: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[i]) as ScriptedPuppet;
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && !this.ConvoyHoldsHostility(this.m_entityIDs[i]) {
                let nearest: ref<ScriptedPuppet>;
                let best: Float = 9999.0;
                let j: Int32 = 0;
                while j < ArraySize(this.m_entityIDs) {
                    if this.m_sides[j] != this.m_sides[i] && !this.ConvoyHoldsHostility(this.m_entityIDs[j]) {
                        let enemy: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[j]) as ScriptedPuppet;
                        if IsDefined(enemy) && !GRDetection.IsNeutralized(enemy) {
                            let d: Float = Vector4.Distance(npc.GetWorldPosition(), enemy.GetWorldPosition());
                            if d < best {
                                best = d;
                                nearest = enemy;
                            }
                        }
                    }
                    j += 1;
                }
                if IsDefined(nearest) {
                    TargetTrackingExtension.InjectThreat(npc, nearest);
                    StimBroadcasterComponent.SendStimDirectly(nearest, gamedataStimType.CombatHit, npc);
                    pointed += 1;
                }
            }
            i += 1;
        }
        GRDebugLog(gi, "Convoy: " + IntToString(pointed) + " NPC apuntados al enemigo mas cercano", "Spawner");
    }

    // 2026-12-14 (RedFalcon: "i think its worth trying the hostile chase"): while driving in, every rider is hostile to
    // every rider of the other side (V stays out of it until they get out, see ConvoyUnload -> SetRaidHostility), so
    // the two sides can shoot from the windows on the way in. Experiment: if crews just bail out, the
    // "se bajaron solos" log line shows it.
    private func ConvoyDriveHostility() {
        let gi: GameInstance = this.GetGameInstance();
        let pairs: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_convoyRiderIDs) {
            let a: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_convoyRiderIDs[i]) as ScriptedPuppet;
            let ai: Int32 = this.IndexOf(this.m_convoyRiderIDs[i]);
            if IsDefined(a) && IsDefined(a.GetAttitudeAgent()) && ai >= 0 {
                let j: Int32 = 0;
                while j < ArraySize(this.m_convoyRiderIDs) {
                    let bj: Int32 = this.IndexOf(this.m_convoyRiderIDs[j]);
                    if bj >= 0 && this.m_sides[bj] != this.m_sides[ai] {
                        let b: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_convoyRiderIDs[j]) as ScriptedPuppet;
                        if IsDefined(b) && IsDefined(b.GetAttitudeAgent()) {
                            a.GetAttitudeAgent().SetAttitudeTowards(b.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                            pairs += 1;
                        }
                    }
                    j += 1;
                }
            }
            i += 1;
        }
        GRDebugLog(gi, "Convoy: hostilidad entre bandos en marcha (" + IntToString(pairs) + " pares)", "Spawner");
    }

    // Teleports a Militech SUV that is driving away to a free spot 35-55 m behind the gang car closest to the drop-off
    // (on the far side from the drop-off, and 60+ m from V), facing the drop-off, then gives it the follow order again.
    // 2026-12-15 (gang convoy test 11:33, #352 Sixth Street vs Tyger Claws; RedFalcon: "they just got out. there was no
    // traffic" / "they were already aggressive to each other"): two gangs are hostile to each other by default, so both
    // crews went into combat the moment they sat down; a driver in combat drops our drive order to chase its enemy
    // (vanilla InVehicleCombatDecorator) and passengers bail. While a car is still on its way in, its riders are made
    // Neutral toward the riders of the other side's cars that are also still on the way, and anyone already in combat
    // is calmed. Hostility starts at the unload (SetRaidHostility). Once a second.
    private func ConvoyDriveCalm(now: Float) {
        if now - this.m_convoyCalmAt < 1.0 {
            return;
        }
        this.m_convoyCalmAt = now;
        let gi: GameInstance = this.GetGameInstance();
        let calmed: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_convoyRiderIDs) {
            let ci: Int32 = this.m_convoyRiderCar[i];
            if ci >= 0 && ci < ArraySize(this.m_convoyCarState) && this.m_convoyCarState[ci] < 4 && !this.m_convoyRiderOut[i] {
                let a: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_convoyRiderIDs[i]) as ScriptedPuppet;
                if IsDefined(a) && IsDefined(a.GetAttitudeAgent()) && !GRDetection.IsNeutralized(a) {
                    let j: Int32 = 0;
                    while j < ArraySize(this.m_convoyRiderIDs) {
                        let cj: Int32 = this.m_convoyRiderCar[j];
                        // Every other-side rider, in a car or already out, both ways (12:55 test: crews already out were left
                        // hostile to the cars still driving in).
                        if cj >= 0 && cj < ArraySize(this.m_convoyCarState) && this.m_convoyCarSide[cj] != this.m_convoyCarSide[ci] {
                            let b: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_convoyRiderIDs[j]) as ScriptedPuppet;
                            if IsDefined(b) && IsDefined(b.GetAttitudeAgent()) {
                                a.GetAttitudeAgent().SetAttitudeTowards(b.GetAttitudeAgent(), EAIAttitude.AIA_Neutral);
                                b.GetAttitudeAgent().SetAttitudeTowards(a.GetAttitudeAgent(), EAIAttitude.AIA_Neutral);
                            }
                        }
                        j += 1;
                    }
                    if NPCPuppet.IsInCombat(a) {
                        this.RetreatCalm(a);
                        calmed += 1;
                    }
                }
            }
            i += 1;
        }
        // The chased gang running from the chasers' car: kept calm toward the other side, sprint order once out of the car.
        let from: ref<GameObject> = GameInstance.FindEntityByID(gi, this.m_convoyRunFrom) as GameObject;
        let k: Int32 = 0;
        while k < ArraySize(this.m_convoyRunners) {
            let r: Int32 = this.m_convoyRunners[k];
            let runner: ref<NPCPuppet> = GameInstance.FindEntityByID(gi, this.m_convoyRiderIDs[r]) as NPCPuppet;
            if IsDefined(runner) && IsDefined(runner.GetAttitudeAgent()) && !GRDetection.IsNeutralized(runner) {
                let j: Int32 = 0;
                while j < ArraySize(this.m_convoyRiderIDs) {
                    let cj: Int32 = this.m_convoyRiderCar[j];
                    if cj >= 0 && cj < ArraySize(this.m_convoyCarSide) && this.m_convoyCarSide[cj] == 1 {
                        let b: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_convoyRiderIDs[j]) as ScriptedPuppet;
                        if IsDefined(b) && IsDefined(b.GetAttitudeAgent()) {
                            runner.GetAttitudeAgent().SetAttitudeTowards(b.GetAttitudeAgent(), EAIAttitude.AIA_Neutral);
                            b.GetAttitudeAgent().SetAttitudeTowards(runner.GetAttitudeAgent(), EAIAttitude.AIA_Neutral);
                        }
                    }
                    j += 1;
                }
                if NPCPuppet.IsInCombat(runner) {
                    this.RetreatCalm(runner);
                }
                if !this.m_convoyRunSent[k] && !VehicleComponent.IsMountedToVehicle(gi, runner) && IsDefined(from) {
                    GRMoveTo(runner, GRAwayFrom(runner, from, 25.0), moveMovementType.Sprint, 2.0);
                    this.m_convoyRunSent[k] = true;
                }
            }
            k += 1;
        }
        if calmed > 0 {
            GRDebugLog(gi, "Convoy: " + IntToString(calmed) + " en combate dentro de un auto en camino, calmados", "Spawner");
        }
    }

    // The chasers are out: the chased gang turns and fights (the hostility their unload skipped).
    private func ConvoyRunnersTurn() {
        let gi: GameInstance = this.GetGameInstance();
        let turned: Int32 = 0;
        for r in this.m_convoyRunners {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_convoyRiderIDs[r]) as ScriptedPuppet;
            let index: Int32 = this.IndexOf(this.m_convoyRiderIDs[r]);
            if IsDefined(npc) && index >= 0 {
                // The run order ends here, so it can't pull them away once they fight.
                let puppet: ref<NPCPuppet> = npc as NPCPuppet;
                if IsDefined(puppet) && IsDefined(puppet.GetAIControllerComponent()) {
                    puppet.GetAIControllerComponent().CancelOrInterruptCommand(n"AIMoveToCommand", true, false);
                }
                this.SetRaidHostility(index, npc);
                turned += 1;
            }
        }
        ArrayClear(this.m_convoyRunners);
        ArrayClear(this.m_convoyRunSent);
        if turned > 0 {
            GRDebugLog(gi, "Convoy: " + IntToString(turned) + " de la banda dejan de huir y pelean", "Spawner");
        }
    }

    private func ConvoyRescueForward(car: Int32, vehicle: ref<VehicleObject>, player: ref<PlayerPuppet>) -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        let vPos: Vector4 = player.GetWorldPosition();
        let goal: Vector4 = this.m_convoyMarkerPos;
        let here: Vector4 = vehicle.GetWorldPosition();
        let now: Float = Vector4.Distance2D(here, goal);
        let roads: array<Vector4>;
        this.RoadPointsNear(here, 10.0, 50.0, roads);
        let bands: array<Float> = [25.0, 40.0, 50.0];
        let tries: Int32 = 0;
        for band in bands {
            for p in roads {
                let dh: Float = Vector4.Distance2D(p, here);
                if tries < 40 && dh <= band && dh > band - 15.0 && Vector4.Distance2D(p, goal) <= now - 10.0
                    && Vector4.Distance2D(p, vPos) > 50.0 && !this.ConvoyRescueSpotTaken(car, p) {
                    tries += 1;
                    let toGoal: Vector4 = goal - p;
                    toGoal.Z = 0.0;
                    toGoal.W = 0.0;
                    // 17:28 test: rescued facing straight at the marker (75 deg across the road), off the lane, it wedged again.
                    // Only lanes running within 45 deg of the marker's direction, and the car faces along the lane.
                    let lp0: Int32;
                    let lcount: Int32;
                    let lseg: Int32;
                    if Vector4.Length2D(toGoal) > 1.0 && this.LaneFind(p, Vector4.Normalize(toGoal), lp0, lcount, lseg) {
                        let laneDir: Vector4 = this.LaneVertex(lp0, lseg + 1) - this.LaneVertex(lp0, lseg);
                        laneDir.Z = 0.0;
                        laneDir.W = 0.0;
                        let face: Vector4 = Vector4.Normalize(laneDir);
                        let spot: Vector4;
                        if this.ConvoyCarSpot(p, p.Z, face, true, spot) {
                            ArrayPush(this.m_convoyRescueSpots, spot);
                            ArrayPush(this.m_convoyRescueSpotCar, car);
                            GameInstance.GetTeleportationFacility(gi).Teleport(vehicle, spot, Quaternion.ToEulerAngles(Quaternion.BuildFromDirectionVector(face)));
                            this.m_convoyCarRescues[car] += 1;
                            this.m_convoyCarLastPos[car] = spot;
                            this.m_convoyCarStill[car] = 0.0;
                            this.m_convoyCarBestTo[car] = 99999.0;
                            this.m_convoyCarBestAt[car] = this.Now();
                            this.ConvoyRescueDrive(car, vehicle, player);
                            GRDebugLog(gi, "Convoy: banda auto " + IntToString(car + 1) + " atascado, adelantado por la carretera hacia el marcador (a "
                                + IntToString(Cast<Int32>(Vector4.Distance2D(spot, goal))) + " m del marcador, " + IntToString(Cast<Int32>(Vector4.Distance2D(spot, vPos)))
                                + " m de V, rescate " + IntToString(this.m_convoyCarRescues[car]) + "/3)", "Spawner");
                            return true;
                        }
                    }
                }
            }
        }
        return false;
    }

    private func ConvoyRescueSuv(car: Int32, vehicle: ref<VehicleObject>, player: ref<PlayerPuppet>) -> Bool {
        // 2026-12-15 test 11:33: a rescued car with nobody at the wheel just sits there again; let the crew walk in.
        if !IsDefined(vehicle) || !VehicleComponent.HasActiveDriverMounted(this.GetGameInstance(), vehicle.GetEntityID()) {
            GRDebugLog(this.GetGameInstance(), "Convoy: auto " + IntToString(car + 1) + " sin conductor, no se rescata", "Spawner");
            return false;
        }
        let gi: GameInstance = this.GetGameInstance();
        let vPos: Vector4 = player.GetWorldPosition();
        let goal: Vector4 = this.m_convoyMarkerPos;
        // 2026-12-15 17:18 test: the stuck lead gang car was "returned behind the gang", i.e. behind itself, 125 m from V,
        // and its crew bailed there. A gang car goes forward: a road point 10+ m nearer the marker, 50+ m from V.
        if this.m_convoyCarSide[car] == 0 && this.ConvoyRescueForward(car, vehicle, player) {
            return true;
        }
        let lead: Vector4;
        let found: Bool = false;
        let best: Float = 99999.0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_convoyCars) {
            if this.m_convoyCarSide[i] == 0 {
                let gangCar: ref<VehicleObject> = this.ConvoyCar(i);
                if IsDefined(gangCar) {
                    let d: Float = Vector4.Distance2D(gangCar.GetWorldPosition(), goal);
                    if d < best {
                        best = d;
                        lead = gangCar.GetWorldPosition();
                        found = true;
                    }
                }
            }
            i += 1;
        }
        if !found {
            return false;
        }
        let back: Vector4 = lead - goal;
        back.Z = 0.0;
        back.W = 0.0;
        if Vector4.Length2D(back) < 5.0 {
            back = lead - vPos;
            back.Z = 0.0;
            back.W = 0.0;
        }
        if Vector4.Length2D(back) < 1.0 {
            return false;
        }
        back = Vector4.Normalize(back);
        let face: Vector4 = back * -1.0;
        // 2026-12-14 test 22:04 (raid #519, RedFalcon: "a militech suv ended up upside down"): both SUVs were rescued
        // in the same tick onto the same spot (every rescue so far logged the same distance for both: 67/67, 65/65,
        // 117/117...). ConvoyCarSpot can't see the first one yet (the teleport lands next frame), so the second landed
        // on it and flipped. Now a spot is skipped if within 9 m of another convoy car or of another SUV's rescue spot,
        // and each distance also tries 8 m to either side.
        let side: Vector4 = new Vector4(-back.Y, back.X, 0.0, 0.0);
        let dists: array<Float> = [35.0, 45.0, 55.0, 70.0];
        let sides: array<Float> = [0.0, 8.0, -8.0];
        for at in dists {
          for off in sides {
            let candidate: Vector4 = lead + back * at + side * off;
            if Vector4.Distance2D(candidate, vPos) > 60.0 && !this.ConvoyRescueSpotTaken(car, candidate) {
                let spot: Vector4;
                let ok: Bool = this.ConvoyCarSpot(candidate, lead.Z, face, true, spot);
                if ok {
                    ArrayPush(this.m_convoyRescueSpots, spot);
                    ArrayPush(this.m_convoyRescueSpotCar, car);
                    GameInstance.GetTeleportationFacility(gi).Teleport(vehicle, spot, Quaternion.ToEulerAngles(Quaternion.BuildFromDirectionVector(face)));
                    this.m_convoyCarRescues[car] += 1;
                    this.m_convoyCarLastPos[car] = spot;
                    this.m_convoyCarStill[car] = 0.0;
                    this.m_convoyCarBestTo[car] = 99999.0;
                    this.m_convoyCarBestAt[car] = this.Now();
                    this.ConvoyRescueDrive(car, vehicle, player);
                    GRDebugLog(gi, "Convoy: " + (this.m_convoyCarSide[car] == 0 ? "banda" : this.m_convoyForce) + " auto " + IntToString(car + 1) + " se alejaba, devuelto detras de la banda (a "
                        + IntToString(Cast<Int32>(Vector4.Distance2D(spot, vPos))) + " m de V, rescate " + IntToString(this.m_convoyCarRescues[car]) + "/3)", "Spawner");
                    return true;
                }
            }
          }
        }
        // 2026-12-15 raid #525 (RedFalcon: "just started a raid and no militech showed up"): both SUVs froze at spawn,
        // every one of the 12 straight-line spots behind the gang failed (curving road / ground checks), and they
        // unloaded 141-153 m from V. Fallback: sweep every real road point 30-75 m from the lead gang car (and over
        // 60 m from V), nearest first by band, facing the gang.
        let roads: array<Vector4>;
        this.RoadPointsNear(lead, 30.0, 75.0, roads);
        let tries: Int32 = 0;
        let bands: array<Float> = [45.0, 60.0, 75.0];
        for band in bands {
            for p in roads {
                let dl: Float = Vector4.Distance2D(p, lead);
                if tries < 60 && dl <= band && dl > band - 15.0 && Vector4.Distance2D(p, vPos) > 60.0
                    && !this.ConvoyRescueSpotTaken(car, p) {
                    tries += 1;
                    let toLead: Vector4 = lead - p;
                    toLead.Z = 0.0;
                    toLead.W = 0.0;
                    let face2: Vector4 = Vector4.Normalize(toLead);
                    // Along the lane when one runs within 45 deg of the way to the gang (as the forward rescue).
                    let rp0: Int32;
                    let rcount: Int32;
                    let rseg: Int32;
                    if this.LaneFind(p, face2, rp0, rcount, rseg) {
                        let rdir: Vector4 = this.LaneVertex(rp0, rseg + 1) - this.LaneVertex(rp0, rseg);
                        rdir.Z = 0.0;
                        rdir.W = 0.0;
                        face2 = Vector4.Normalize(rdir);
                    }
                    let spot2: Vector4;
                    if this.ConvoyCarSpot(p, p.Z, face2, true, spot2) {
                        ArrayPush(this.m_convoyRescueSpots, spot2);
                        ArrayPush(this.m_convoyRescueSpotCar, car);
                        GameInstance.GetTeleportationFacility(gi).Teleport(vehicle, spot2, Quaternion.ToEulerAngles(Quaternion.BuildFromDirectionVector(face2)));
                        this.m_convoyCarRescues[car] += 1;
                        this.m_convoyCarLastPos[car] = spot2;
                        this.m_convoyCarStill[car] = 0.0;
                        this.m_convoyCarBestTo[car] = 99999.0;
                        this.m_convoyCarBestAt[car] = this.Now();
                        this.ConvoyRescueDrive(car, vehicle, player);
                        GRDebugLog(gi, "Convoy: " + (this.m_convoyCarSide[car] == 0 ? "banda" : this.m_convoyForce) + " auto " + IntToString(car + 1) + " devuelto a la carretera detras de la banda (a "
                            + IntToString(Cast<Int32>(Vector4.Distance2D(spot2, vPos))) + " m de V, " + IntToString(tries) + " puntos probados, rescate "
                            + IntToString(this.m_convoyCarRescues[car]) + "/3)", "Spawner");
                        return true;
                    }
                }
            }
        }
        GRDebugLog(gi, "Convoy: " + (this.m_convoyCarSide[car] == 0 ? "banda" : this.m_convoyForce) + " auto " + IntToString(car + 1) + " se alejaba, sin sitio para devolverlo ("
            + IntToString(ArraySize(roads)) + " puntos de carretera, " + IntToString(tries) + " probados)", "Spawner");
        return false;
    }

    // After a rescue teleport: gang cars chase the marker again, Militech re-pursues.
    private func ConvoyRescueDrive(car: Int32, vehicle: ref<VehicleObject>, player: ref<PlayerPuppet>) {
        if this.m_convoyCarSide[car] == 0 {
            let marker: ref<GameObject> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_convoyMarkerID) as GameObject;
            if IsDefined(marker) {
                this.ConvoyChase(vehicle, marker, 4.0, 10.0);
                return;
            }
        }
        this.ConvoyPursue(car, vehicle, player);
    }

    // True if `pos` is within 9 m of another convoy car or of a rescue spot already given to another SUV.
    private func ConvoyRescueSpotTaken(car: Int32, pos: Vector4) -> Bool {
        let i: Int32 = 0;
        while i < ArraySize(this.m_convoyCars) {
            if i != car {
                let other: ref<VehicleObject> = this.ConvoyCar(i);
                if IsDefined(other) && Vector4.Distance2D(other.GetWorldPosition(), pos) < 9.0 {
                    return true;
                }
            }
            i += 1;
        }
        i = 0;
        while i < ArraySize(this.m_convoyRescueSpots) {
            if this.m_convoyRescueSpotCar[i] != car && Vector4.Distance2D(this.m_convoyRescueSpots[i], pos) < 9.0 {
                return true;
            }
            i += 1;
        }
        return false;
    }

    // 2026-12-14 (RedFalcon: "perhaps if the gang car its following gets too far away they lose track"): distance from
    // a Militech SUV to the nearest gang car, for the 5 s progress log.
    private func ConvoyNearestGangCar(pos: Vector4) -> Float {
        let best: Float = -1.0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_convoyCars) {
            if this.m_convoyCarSide[i] == 0 {
                let gangCar: ref<VehicleObject> = this.ConvoyCar(i);
                if IsDefined(gangCar) {
                    let d: Float = Vector4.Distance2D(gangCar.GetWorldPosition(), pos);
                    if best < 0.0 || d < best {
                        best = d;
                    }
                }
            }
            i += 1;
        }
        return best;
    }

    // True when every living rider of `car` still marked as riding is no longer mounted (got out on their own).
    private func ConvoyCrewLeft(car: Int32) -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        let alive: Int32 = 0;
        let r: Int32 = 0;
        while r < ArraySize(this.m_convoyRiderIDs) {
            if this.m_convoyRiderCar[r] == car && !this.m_convoyRiderOut[r] {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_convoyRiderIDs[r]) as ScriptedPuppet;
                if IsDefined(npc) && !GRDetection.IsNeutralized(npc) {
                    if VehicleComponent.IsMountedToVehicle(gi, npc) {
                        return false;
                    }
                    alive += 1;
                }
            }
            r += 1;
        }
        return alive > 0;
    }

    // Runs instead of TickRaid while the cars drive in. Per car: 1 waiting to load -> 2 seated -> 3 driving -> 4 out.
    private func TickConvoy(player: ref<PlayerPuppet>, now: Float) {
        let gi: GameInstance = this.GetGameInstance();
        this.TickConvoyMarker(now);
        this.ConvoyDriveCalm(now);
        let allOut: Bool = true;
        let forceGroup: Bool = false;
        let car: Int32 = 0;
        while car < ArraySize(this.m_convoyCars) {
            let state: Int32 = this.m_convoyCarState[car];
            let elapsed: Float = now - this.m_convoyCarTime[car];
            let vehicle: ref<VehicleObject> = this.ConvoyCar(car);
            if IsDefined(vehicle) && state >= 2 && this.CarIsFlipped(vehicle) {
                if this.m_convoyCarFlipAt[car] <= 0.0 {
                    this.m_convoyCarFlipAt[car] = now;
                } else if now - this.m_convoyCarFlipAt[car] >= 2.0 {
                    if state < 4 {
                        this.ConvoyUnload(car, player, true, "volcado");
                    }
                    let out: Int32 = this.FlipRescue(vehicle, false);
                    if out > 0 {
                        GRDebugLog(gi, "Convoy: auto " + IntToString(car + 1) + " volcado, " + IntToString(out) + " sacados junto al auto", "Spawner");
                    }
                    this.m_convoyCarFlipAt[car] = now;
                    state = this.m_convoyCarState[car];
                }
            } else if this.m_convoyCarFlipAt[car] > 0.0 {
                this.m_convoyCarFlipAt[car] = 0.0;
            }
            if state == 1 {
                let ready: Bool = IsDefined(vehicle);
                let missing: Int32 = 0;
                let riders: Int32 = 0;
                let r: Int32 = 0;
                while r < ArraySize(this.m_convoyRiderIDs) {
                    if this.m_convoyRiderCar[r] == car {
                        riders += 1;
                        if !IsDefined(GameInstance.FindEntityByID(gi, this.m_convoyRiderIDs[r]) as ScriptedPuppet) {
                            ready = false;
                            missing += 1;
                        }
                    }
                    r += 1;
                }
                if ready {
                    r = 0;
                    while r < ArraySize(this.m_convoyRiderIDs) {
                        if this.m_convoyRiderCar[r] == car {
                            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_convoyRiderIDs[r]) as ScriptedPuppet;
                            let mount: ref<AIMountCommand> = new AIMountCommand();
                            mount.mountData = this.ConvoyMountData(r, true);
                            npc.GetAIControllerComponent().SendCommand(mount);
                        }
                        r += 1;
                    }
                    this.m_convoyCarState[car] = 2;
                    this.m_convoyCarTime[car] = now;
                } else if elapsed > 15.0 {
                    this.ConvoyUnload(car, player, false, "no cargo en 15 s (auto " + (IsDefined(vehicle) ? "si" : "no") + ", faltan "
                        + IntToString(missing) + " de " + IntToString(riders) + "), a pie");
                }
            } else if state == 2 {
                if elapsed > 2.0 && !this.ConvoySideRoadHold(car, now) {
                    if IsDefined(vehicle) {
                        // 2026-12-14 (raid #513): chasing the moving gang car sent the SUV the wrong way; the front car
                        // of each column chases the standing marker. The others follow their own column's car ahead.
                        this.ConvoyDriveOrder(car, vehicle, player);
                        this.m_convoyCarLastPos[car] = vehicle.GetWorldPosition();
                        // 2026-12-15 (RedFalcon: "is it possible to use sirens?" / "2 is fine, as they can turn them off
                        // when they leave"): NCPD cars set off with lights and siren on. They stay on when the cops get out
                        // (vanilla's switch-off on exit is for V only); RetreatDrive turns them off when the car leaves.
                        // Vanilla also switches them off on death and when V's wanted level drops to 0.
                        if this.m_convoyCarSide[car] == 1 && Equals(this.m_convoyForce, "NCPD") && IsDefined(vehicle.GetVehicleComponent()) {
                            vehicle.GetVehicleComponent().ToggleLightsAndSirens(true, true);
                        }
                    }
                    this.m_convoyCarState[car] = 3;
                    this.m_convoyCarTime[car] = now;
                    GRDebugLog(gi, "Convoy: " + (this.m_convoyCarSide[car] == 0 ? "banda" : this.m_convoyForce) + " auto " + IntToString(car + 1) + " en marcha"
                        + (this.m_convoyCarFollowMode[car] ? " (sigue al auto " + IntToString(this.ConvoyLeader(car) + 1) + ")" : " (al marcador)"), "Spawner");
                    // 2026-12-14 test 19:19: the hostile drive-in (ConvoyDriveHostility) made gang crews bail out early
                    // (one 196 m from V) and nobody shot from the cars, so it's off.
                }
            } else if state == 3 && StrLen(this.m_convoyCarWaitWhy[car]) > 0 {
                // Arrived, waiting for the rest with the crew still inside.
                if elapsed > 3.0 && this.ConvoyCrewLeft(car) {
                    this.ConvoyUnload(car, player, false, "se bajaron solos mientras esperaban");
                }
            } else if state == 3 && elapsed > 3.0 && this.ConvoyCrewLeft(car) {
                this.ConvoyUnload(car, player, false, "se bajaron solos (combate en marcha)");
            } else if state == 3 {
                let why: String = "";
                let finalRescue: Bool = false;
                let closeToGang: Bool = false;
                if !IsDefined(vehicle) {
                    why = "auto perdido";
                } else {
                    let vpos: Vector4 = vehicle.GetWorldPosition();
                    let vdist: Float = Vector4.Distance2D(vpos, player.GetWorldPosition());
                    let stopAt: Float = MinF(35.0, 20.0 + 1.5 * AbsF(vehicle.GetCurrentSpeed()));
                    if vdist < this.m_convoyCarNearest[car] {
                        this.m_convoyCarNearest[car] = vdist;
                    }
                    if Vector4.Distance2D(vpos, this.m_convoyCarLastPos[car]) < 0.5 {
                        if this.m_convoyCarStill[car] <= 0.0 {
                            this.m_convoyCarStill[car] = now;
                        }
                    } else {
                        this.m_convoyCarStill[car] = 0.0;
                    }
                    this.m_convoyCarLastPos[car] = vpos;
                    let still: Float = this.m_convoyCarStill[car] > 0.0 ? now - this.m_convoyCarStill[car] : 0.0;
                    // Militech also stops next to a gang car whose crew is already out.
                    let nearGangOut: Bool = false;
                    if this.m_convoyCarSide[car] == 1 {
                        let g: Int32 = 0;
                        while g < ArraySize(this.m_convoyCars) {
                            if this.m_convoyCarSide[g] == 0 && (this.m_convoyCarState[g] == 4 || StrLen(this.m_convoyCarWaitWhy[g]) > 0)
                                && Vector4.Distance2D(vpos, this.m_convoyCarLastPos[g]) < (this.m_convoyCarBarrel[car] ? 10.0 : 25.0) {
                                nearGangOut = true;
                            }
                            g += 1;
                        }
                    }
                    // 2026-12-14 (RedFalcon: "drive past V (not directly at) and stop in front"): a gang car chasing the
                    // marker gets out next to it (the chase stops ~5 m short), not when it passes close to V.
                    let toMarker: Float = -1.0;
                    if EntityID.IsDefined(this.m_convoyMarkerID) {
                        toMarker = Vector4.Distance2D(vpos, this.m_convoyMarkerPos);
                    }
                    if toMarker >= 0.0 && toMarker < this.m_convoyCarBestTo[car] - 5.0 {
                        this.m_convoyCarBestTo[car] = toMarker;
                        this.m_convoyCarBestAt[car] = now;
                    }
                    let noProgress: Float = now - this.m_convoyCarBestAt[car];
                    // 2026-12-15 tests 14:09 / 14:36 (RedFalcon: "the chasing cars just kind of stopped"): a chase order on
                    // the car ahead stalls whenever that car slows (probe: nothing ahead, calm driver, 0 m/s); the marker
                    // chase never did. Chain back on the follow order: leave it for good once this car has stood still 2 s
                    // (from 4 s after setting off), e.g. braking for a person in the road.
                    if this.m_convoyCarFollowMode[car] {
                        let lead: Int32 = this.ConvoyLeader(car);
                        let leadCar: ref<VehicleObject> = lead >= 0 ? this.ConvoyCar(lead) : null;
                        let offWhy: String = "";
                        if toMarker <= 50.0 {
                            offWhy = "a 50 m del marcador";
                        } else if !IsDefined(leadCar) {
                            offWhy = "el de delante paro o llego";
                        } else if lead != this.m_convoyCarLeadNow[car] {
                            // The car it chased stopped (or moves again): chase the nearest moving one ahead.
                            GRDebugLog(gi, "Convoy: auto " + IntToString(car + 1) + " cambia de guia: del auto " + IntToString(this.m_convoyCarLeadNow[car] + 1)
                                + " al auto " + IntToString(lead + 1), "Spawner");
                            this.ConvoyDriveOrder(car, vehicle, player);
                        } else if still >= 2.0 && now - this.m_convoyCarTime[car] > 4.0 {
                            offWhy = "parado " + IntToString(Cast<Int32>(still)) + " s detras del auto " + IntToString(lead + 1);
                        }
                        if StrLen(offWhy) > 0 {
                            this.m_convoyCarChainOff[car] = true;
                            this.ConvoyDriveOrder(car, vehicle, player);
                            GRDebugLog(gi, "Convoy: auto " + IntToString(car + 1) + " deja de seguir y "
                                + (EntityID.IsDefined(this.m_convoyCarPrey[car]) ? "caza" : (this.m_convoyCarSide[car] == 0 && !Vector4.IsZero(this.m_convoyCarFanSpot[car]) ? "va a su sitio" : "va al marcador"))
                                + " (" + offWhy + ")", "Spawner");
                        }
                    }
                    // 2026-12-15 test 15:14 (RedFalcon: "it certainly almost took me and my follower out"): chasers 3 and 4 left
                    // the chain 54+ m out (gang cars ahead arrived), so they never got a fan spot (only handed out by the
                    // order sent at <= 50 m), parked 8-9 m from V and chaser 5 stopped behind them. Off the chain, a chaser
                    // crossing 50 m gets its spot now (at most every 5 s while it has none).
                    if !this.m_convoyCarFollowMode[car] && this.m_convoyCarSide[car] == 1 && toMarker >= 0.0 && toMarker <= 50.0
                        && !this.m_convoyCarBarrel[car] && !this.m_convoyCarRam[car] && now - this.m_convoyCarChainAt[car] >= 5.0 {
                        this.m_convoyCarChainAt[car] = now;
                        this.ConvoyDriveOrder(car, vehicle, player);
                    }
                    let markerNear: Float = this.m_convoyCarSide[car] == 0 ? 10.0 : 25.0;
                    // 2026-12-14 (raids #513, #508): the Militech SUV drove away from the marker (280 / 432 m out) while
                    // the gang car reached it. Every 5 s: log progress, and resend the chase if the car didn't get closer
                    // (in case the trooper driver's own AI replaced our order).
                    if toMarker >= 0.0 && now - this.m_convoyCarCheckAt[car] >= 5.0 {
                        let gained: Float = this.m_convoyCarCheckDist[car] - toMarker;
                        let resend: Bool = this.m_convoyCarCheckAt[car] > 0.0 && gained < 5.0 && (this.m_convoyCarSide[car] == 0 || toMarker > 40.0);
                        let driver: Bool = IsDefined(VehicleComponent.GetDriverMounted(gi, vehicle.GetEntityID()));
                        GRDebugLog(gi, "Convoy: " + (this.m_convoyCarSide[car] == 0 ? "banda" : this.m_convoyForce) + " auto " + IntToString(car + 1) + " a "
                            + IntToString(Cast<Int32>(toMarker)) + " m del marcador (" + IntToString(Cast<Int32>(gained)) + " m ganados), "
                            + IntToString(Cast<Int32>(AbsF(vehicle.GetCurrentSpeed()))) + " m/s, conductor=" + ToString(driver)
                            + (this.m_convoyCarSide[car] == 1 ? ", auto de la banda mas cercano a " + IntToString(Cast<Int32>(this.ConvoyNearestGangCar(vpos))) + " m" : "")
                            + (resend ? ", orden reenviada" : ""), "Spawner");
                        if AbsF(vehicle.GetCurrentSpeed()) < 2.0 && toMarker > 40.0 && now - this.m_convoyCarTime[car] > 4.0 {
                            GRDebugLog(gi, "Convoy: auto " + IntToString(car + 1) + " parado lejos, " + this.ConvoyStallProbe(car, vehicle), "Spawner");
                        }
                        // 2026-12-14 (raids #385 and 19:19, RedFalcon: "militech left down the road", "they moved the opposite
                        // direction"): the follow order works most times, but twice both SUVs turned round ~15 s in and
                        // drove off along the road. An SUV losing 15+ m in 5 s while 80+ m from the drop-off is put back
                        // behind the gang (out of V's sight range), at most twice.
                        if resend && this.m_convoyCarSide[car] == 1 && gained < -15.0 && toMarker > 80.0 && this.m_convoyCarRescues[car] < 2 {
                            if this.ConvoyRescueSuv(car, vehicle, player) {
                                resend = false;
                                toMarker = Vector4.Distance2D(vehicle.GetWorldPosition(), this.m_convoyMarkerPos);
                            }
                        } else if resend && this.m_convoyCarSide[car] == 1 && gained < -15.0 && toMarker > 60.0 && this.m_convoyCarRescues[car] >= 2 {
                            // 2026-12-14 test 20:55 (raid #516, RedFalcon: "militech left again, even after teleport"):
                            // both SUVs turned away again after their second rescue. Third and last: put it back behind the
                            // gang and the troopers get out there and walk in (forces the group unload below).
                            if this.ConvoyRescueSuv(car, vehicle, player) {
                                resend = false;
                                finalRescue = true;
                                this.m_convoyCarWaitWhy[car] = "rescate final";
                                if this.m_convoyFirstArrival <= 0.0 {
                                    this.m_convoyFirstArrival = now;
                                }
                            }
                        }
                        if resend && EntityID.IsDefined(this.m_convoyMarkerID) {
                            this.ConvoyDriveOrder(car, vehicle, player);
                        }
                        this.m_convoyCarCheckAt[car] = now;
                        this.m_convoyCarCheckDist[car] = toMarker;
                    }
                    // 2026-12-14 test 20:55 (raid #516): after their second rescue the SUVs got to 36 m of the marker,
                    // 30-37 m from the waiting gang cars, then drove off again (the follow order lets go once the gang
                    // car stops). Close enough for Militech: within 50 m of the marker and 45 m of a gang car that has
                    // arrived; everyone then gets out at once instead of the SUV idling under the follow order.
                    // 2026-12-15 test 15:01 (RedFalcon: "at some point the back cars stopped moving"): chasers 5 and 6 counted
                    // as arrived 35 m from the marker on a 1 s pause, short of their fan spots, and 7 and 8 queued behind
                    // them. A chaser with a fan spot is there within 6 m of it, or after standing 2.5 s.
                    // Stopped 1 s behind a stopped convoy car: drive round the jam to its own spot (crew gets out only if
                    // still stuck 8 s into the detour, below).
                    // 2026-12-15 test 15:34 (RedFalcon: "when theres a lot of cars it really slows down" / "they dont drive
                    // into the others near the back" / "i dont want everyone running"): near the end the detour crawled
                    // round the stopped car (~1 m/s, 9 s). Within 55 m a queued car rams the stopped car ahead instead
                    // (chases a person in or by it, 0-2 m, ramming), once per car; nobody gets out early.
                    if this.m_convoyCarRamAhead[car] <= 0.0 && elapsed > 4.0 && still >= 1.0 && toMarker >= 0.0 && toMarker <= 55.0 {
                        let jamNear: Int32 = this.ConvoyBlockedBy(car, vpos, vehicle);
                        if jamNear >= 0 && this.ConvoyRamAhead(car, vehicle, jamNear) {
                            still = 0.0;
                        }
                    }
                    if this.m_convoyCarDetour[car] <= 0.0 && this.m_convoyCarRamAhead[car] <= 0.0 && elapsed > 4.0 && still >= 1.0 && toMarker > 15.0 && EntityID.IsDefined(this.m_convoyMarkerID) {
                        let jam: Int32 = this.ConvoyBlockedBy(car, vpos, vehicle);
                        if jam >= 0 {
                            this.m_convoyCarDetour[car] = now;
                            this.m_convoyCarFollowMode[car] = false;
                            this.m_convoyCarChainOff[car] = true;
                            this.m_convoyCarRam[car] = false;
                            this.m_convoyCarStill[car] = 0.0;
                            still = 0.0;
                            this.ConvoyDetourDrive(car, vehicle);
                            GRDebugLog(gi, "Convoy: auto " + IntToString(car + 1) + " rodea el atasco (auto " + IntToString(jam + 1) + " parado delante, a "
                                + IntToString(Cast<Int32>(toMarker)) + " m del marcador)", "Spawner");
                        }
                    }
                    // 2026-12-15 16:53 / 16:56 tests (packed streets): the lead gang car stood 13 s on its lane ~130 m out
                    // with nothing of ours ahead (traffic), and its pair-mate and both chasers stood behind it. The jam
                    // rule above only sees convoy cars. Standing 3 s, over 50 m out, no convoy car in the way: same
                    // detour (drive-to-point, clearTrafficOnPath; a chaser hunts its gang car's crew instead).
                    // 17:14 / 17:18 tests: wedged cars inched and turned (nose up to 176 deg off), which reset `still` every
                    // tick; also when it hasn't gained 5 m on the marker in 5 s (from 8 s after setting off).
                    // 17:46 test (RedFalcon: "i didnt see these guys drive past me"): cars doing 8-21 m/s round a block (the
                    // road bent away from the marker) counted as no progress and all four took detours off their route.
                    // No-progress only counts when the car is also slow (< 4 m/s): wedged cars inch, lost-on-route ones don't.
                    if this.m_convoyCarDetour[car] <= 0.0 && this.m_convoyCarRamAhead[car] <= 0.0 && elapsed > 4.0
                        && (still >= 3.0 || (noProgress >= 5.0 && now - this.m_convoyCarTime[car] > 8.0 && AbsF(vehicle.GetCurrentSpeed()) < 4.0)) && toMarker > 50.0
                        && EntityID.IsDefined(this.m_convoyMarkerID) && this.ConvoyBlockedBy(car, vpos, vehicle) < 0 {
                        let probe: String = this.ConvoyStallProbe(car, vehicle);
                        let stallWhy: String = still >= 3.0 ? "parado 3 s" : "sin avanzar 5 s";
                        this.m_convoyCarDetour[car] = now;
                        this.m_convoyCarFollowMode[car] = false;
                        this.m_convoyCarChainOff[car] = true;
                        this.m_convoyCarRam[car] = false;
                        this.m_convoyCarStill[car] = 0.0;
                        still = 0.0;
                        this.ConvoyDetourDrive(car, vehicle);
                        GRDebugLog(gi, "Convoy: auto " + IntToString(car + 1) + " rodea el trafico (" + stallWhy + " a " + IntToString(Cast<Int32>(toMarker))
                            + " m del marcador, ningun auto del convoy delante) | " + probe, "Spawner");
                    }
                    let detouring: Bool = this.m_convoyCarDetour[car] > 0.0 && now - this.m_convoyCarDetour[car] < 8.0;
                    let fanSet: Bool = this.m_convoyCarSide[car] == 1 && !Vector4.IsZero(this.m_convoyCarFanSpot[car]);
                    let atFan: Bool = fanSet && Vector4.Distance2D(vpos, this.m_convoyCarFanSpot[car]) < 6.0;
                    // Stalled 2 s short of the spot: ram through to the marker; a stall after that counts as arrived.
                    if fanSet && !atFan && !detouring && !this.m_convoyCarRam[car] && still >= 2.0 {
                        if this.ConvoyRam(vehicle) {
                            this.m_convoyCarRam[car] = true;
                            this.m_convoyCarStill[car] = 0.0;
                            still = 0.0;
                            GRDebugLog(gi, "Convoy: auto " + IntToString(car + 1) + " atascado a " + IntToString(Cast<Int32>(Vector4.Distance2D(vpos, this.m_convoyCarFanSpot[car])))
                                + " m de su sitio, embiste hasta el marcador", "Spawner");
                        }
                    }
                    let fanDone: Bool = !fanSet || atFan || (this.m_convoyCarRam[car] && still >= 2.5);
                    if this.m_convoyCarSide[car] == 1 && toMarker >= 0.0 && toMarker < 50.0 && fanDone && (!this.m_convoyCarBarrel[car] || still >= 1.0 || atFan) {
                        let h: Int32 = 0;
                        while h < ArraySize(this.m_convoyCars) {
                            if this.m_convoyCarSide[h] == 0 && (this.m_convoyCarState[h] == 4 || StrLen(this.m_convoyCarWaitWhy[h]) > 0) && Vector4.Distance2D(vpos, this.m_convoyCarLastPos[h]) < 45.0 {
                                closeToGang = true;
                            }
                            h += 1;
                        }
                    }
                    if nearGangOut {
                        closeToGang = true;
                    }
                    if finalRescue {
                        why = "";
                    } else if toMarker >= 0.0 {
                        let aim: ref<GameObject> = this.m_convoyCarSide[car] == 1 ? GameInstance.FindEntityByID(gi, this.m_convoyCarAim[car]) as GameObject : null;
                        if IsDefined(aim) && Vector4.Distance2D(vpos, aim.GetWorldPosition()) < 5.0 {
                            // Within 5 m of the person it drives at: basically there.
                            why = "a " + IntToString(Cast<Int32>(Vector4.Distance2D(vpos, aim.GetWorldPosition()))) + " m de su objetivo";
                        } else if atFan {
                            why = "en su sitio";
                        } else if nearGangOut {
                            why = "junto a la banda";
                        } else if toMarker < markerNear {
                            why = "junto al marcador";
                        } else if closeToGang {
                            why = "cerca de la banda";
                        } else if fanDone && elapsed > 4.0 && still >= 2.0 && toMarker < 40.0 {
                            why = "parado cerca del marcador";
                        } else if vdist < 6.0 && still >= 1.0 {
                            // Only once stopped: the marker sits 8 m off the car's line, so it passes right by V.
                            why = "encima de V";
                        } else if fanDone && still >= 1.5 && vdist < 25.0 {
                            // 2026-12-15 (RedFalcon: "if all the car stop approx 20m from V, they can just get out there and go
                            // hostile instead of walking the rest of the way"): stopped short of V on the near side, the
                            // marker 25 m past V is still 40+ m off, so this counted as nothing until "atascado 8 s".
                            why = "parado cerca de V";
                        } else if fanDone && elapsed > 4.0 && still >= 1.0 && this.m_convoyCarDetour[car] > 0.0 && !detouring && this.ConvoyBlockedBy(car, vpos, vehicle) >= 0 {
                            // 2026-12-15 test 14:48 (RedFalcon: "the chasers kinda just stopped again"): the front chaser
                            // parked in the road near V and the three behind queued 20 m apart (nothing ahead in 10 m,
                            // nose on the marker); a chase order doesn't drive round a parked car. Get out and go in on foot.
                            why = "bloqueado detras del auto " + IntToString(this.ConvoyBlockedBy(car, vpos, vehicle) + 1);
                        } else if elapsed > 4.0 && (still >= 8.0 || noProgress >= 12.0) {
                            why = still >= 8.0 ? "atascado 8 s" : "sin avanzar 12 s";
                            // 2026-12-14 test 21:26 (raid #500; RedFalcon: "should we teleport those as well?" / "yes"): an
                            // SUV stuck where it spawned, 201 m out, unloaded its troopers 214 m from V. Stuck 80+ m from
                            // the marker: same rescue as a drive-away (shared 3-rescue cap; the third unloads behind the gang).
                            // 2026-12-15 raid #519 (RedFalcon: "i dont see the second suv this time"): gang car 3 froze where it
                            // spawned (164 m out), its crew bailed 132 m from V, and SUV 4, stuck beside it, unloaded there
                            // too. Gang cars now get the same stuck rescue.
                            if toMarker > 80.0 && this.m_convoyCarRescues[car] < 3 {
                                let lastRescue: Bool = this.m_convoyCarRescues[car] >= 2;
                                if this.ConvoyRescueSuv(car, vehicle, player) {
                                    GRDebugLog(gi, "Convoy: " + (this.m_convoyCarSide[car] == 0 ? "banda" : this.m_convoyForce) + " auto " + IntToString(car + 1) + " estaba atascado a "
                                        + IntToString(Cast<Int32>(toMarker)) + " m del marcador (rescate por atasco)", "Spawner");
                                    why = "";
                                    if lastRescue {
                                        finalRescue = true;
                                        this.m_convoyCarWaitWhy[car] = "rescate final";
                                        if this.m_convoyFirstArrival <= 0.0 {
                                            this.m_convoyFirstArrival = now;
                                        }
                                    }
                                }
                            }
                        } else if elapsed > 50.0 {
                            why = "50 s";
                        }
                    } else if vdist < stopAt {
                        why = "cerca de V";
                    } else if nearGangOut {
                        why = "junto a la banda";
                    } else if this.m_convoyCarNearest[car] < 35.0 && vdist > this.m_convoyCarNearest[car] + 8.0 {
                        why = "paso de largo";
                    } else if elapsed > 4.0 && still >= 2.0 && vdist < 120.0 {
                        why = "parado cerca";
                    } else if elapsed > 4.0 && still >= 8.0 {
                        why = "atascado 8 s";
                    } else if elapsed > 50.0 {
                        why = "50 s";
                    }
                }
                if finalRescue {
                    forceGroup = true;
                }
                if StrLen(why) > 0 {
                    if !IsDefined(vehicle) || Equals(why, "50 s") {
                        this.ConvoyUnload(car, player, IsDefined(vehicle), why);
                    } else {
                        this.m_convoyCarWaitWhy[car] = why;
                        // A Militech SUV that reaches a gang car already there doesn't idle (the follow order drifts).
                        if this.m_convoyCarSide[car] == 1 && closeToGang {
                            forceGroup = true;
                        }
                        if this.m_convoyFirstArrival <= 0.0 {
                            this.m_convoyFirstArrival = now;
                        }
                        GRDebugLog(gi, "Convoy: " + (this.m_convoyCarSide[car] == 0 ? "banda" : this.m_convoyForce) + " auto " + IntToString(car + 1)
                            + " llego (" + why + "), espera al resto", "Spawner");
                    }
                }
            }
            if this.m_convoyCarState[car] != 4 {
                allOut = false;
            }
            car += 1;
        }
        // Everyone gets out together once every car has arrived (or loaded on foot), or 20 s after the first one did.
        let waiting: Int32 = 0;
        let driving: Int32 = 0;
        let gangWaiting: Int32 = 0;
        car = 0;
        while car < ArraySize(this.m_convoyCars) {
            if this.m_convoyCarState[car] != 4 {
                if StrLen(this.m_convoyCarWaitWhy[car]) > 0 {
                    waiting += 1;
                    if this.m_convoyCarSide[car] == 0 {
                        gangWaiting += 1;
                    } else if this.m_convoyChaserArrival <= 0.0 {
                        this.m_convoyChaserArrival = now;
                    }
                } else {
                    driving += 1;
                }
            }
            car += 1;
        }
        // 2026-12-16 (same run): the gang sat at the marker 16 s waiting for a stuck chaser while the other chaser was
        // already beside them. Once one chaser has arrived and a gang car is waiting, 3 s later they go.
        let chaserCaughtUp: Bool = gangWaiting > 0 && this.m_convoyChaserArrival > 0.0 && now - this.m_convoyChaserArrival >= 3.0;
        if waiting > 0 && (driving == 0 || forceGroup || chaserCaughtUp || now - this.m_convoyFirstArrival > 20.0) {
            let unloaded: Int32 = 0;
            let chaserWaits: Bool = false;
            car = 0;
            while car < ArraySize(this.m_convoyCars) {
                if this.IsConvoyRivalMode() && this.m_convoyChaseAt >= 0.0 && this.m_convoyCarState[car] != 4 && this.m_convoyCarSide[car] == 1
                    && StrLen(this.m_convoyCarWaitWhy[car]) > 0 {
                    chaserWaits = true;
                    this.m_convoyRunFrom = this.m_convoyCars[car];
                }
                car += 1;
            }
            car = 0;
            while car < ArraySize(this.m_convoyCars) {
                if this.m_convoyCarState[car] != 4 && StrLen(this.m_convoyCarWaitWhy[car]) > 0 {
                    if this.IsConvoyRivalMode() && this.m_convoyCarSide[car] == 1 && this.m_convoyChaseAt >= 0.0 {
                        // The chasers stay seated a moment after the chased gang gets out (unloaded below).
                        if this.m_convoyChaseAt == 0.0 {
                            this.m_convoyChaseAt = now + 4.0;
                        }
                    } else {
                        this.m_convoyUnloadQuiet = chaserWaits && this.m_convoyCarSide[car] == 0;
                        this.ConvoyUnload(car, player, true, this.m_convoyCarWaitWhy[car] + (driving == 0 ? ", todos llegaron" : (forceGroup ? ", llego " + this.m_convoyForce : (chaserCaughtUp ? ", un perseguidor llego hace 3 s" : ", 20 s esperando")))
                            + (this.m_convoyUnloadQuiet ? ", huyen a la carrera" : ""));
                        this.m_convoyUnloadQuiet = false;
                        unloaded += 1;
                    }
                }
                car += 1;
            }
            if unloaded > 0 {
                this.ConvoyPointAtEnemies();
            }
        }
        if this.m_convoyChaseAt > 0.0 && now >= this.m_convoyChaseAt {
            this.m_convoyChaseAt = -1.0;
            car = 0;
            while car < ArraySize(this.m_convoyCars) {
                if this.m_convoyCarState[car] != 4 && this.m_convoyCarSide[car] == 1 && StrLen(this.m_convoyCarWaitWhy[car]) > 0 {
                    this.ConvoyUnload(car, player, true, this.m_convoyCarWaitWhy[car] + ", perseguidores 4 s despues");
                }
                car += 1;
            }
            this.ConvoyRunnersTurn();
            this.ConvoyPointAtEnemies();
        }
        // Safety cap: 75 s after the start everyone still riding gets out.
        if !allOut && now - this.m_convoyStart > 75.0 {
            car = 0;
            while car < ArraySize(this.m_convoyCars) {
                if this.m_convoyCarState[car] != 4 {
                    this.ConvoyUnload(car, player, this.m_convoyCarState[car] >= 2, "limite de 75 s");
                }
                car += 1;
            }
            allOut = true;
        }
        if allOut {
            this.ConvoyDeleteMarker();
            this.m_convoyActive = false;
            // The raid's own clock (TickRaid's 180 s cap and 20 s calm) starts now that everyone is on the ground.
            this.m_ambushStart = now;
            this.m_ambushCalmSince = 0.0;
            GRDebugLog(gi, "Convoy: todos fuera, empieza la redada", "Spawner");
            this.m_convoyOutAt = now;
            this.m_convoyWakeStep = 0;
        }
    }
}

// One pose anchor being created (GRSpawner.m_poseJob). pose and at never change once it's set.
public class GRPoseJob {
    public let pose: ResRef;
    public let id: EntityID;
    public let at: Float;
}

public class GRGuardWatch {
    public let id: EntityID;
    public let blindTicks: Int32;
    public let scriptSights: Int32;
    public let nearLogged: Bool;
    public let nearTicks: Int32;
    public let rechecked: Bool;
    public let moved: Bool;
    public let squadAlerted: Bool;
    // 2026-11-29 (user: "V should be able to hide and drop the alertness down on the enemies until they
    // return back to their original spots") - this.Now() the last tick this guard was actually in combat
    // or visually aware of V (GRDetection.IsAwareOfPlayer); 0.0 means "never tracked yet". Used by
    // TickGuards' de-escalation check below, separate from squadAlerted (which only guards against
    // re-logging/re-injecting the SAME alert, not when to calm back down).
    public let lastAwareAt: Float;
    // 2026-12-01 (user's call: "put a short delay on the team alert, this will give V time to defuse an
    // alert before it spreads") - this.Now() this guard's OWN awareness (inCombat or IsAwareOfPlayer) most
    // recently began a fresh unbroken streak; 0.0 while not currently aware. A guard only counts as an
    // "alert source" for TickGuards' squad cascade once this streak has lasted ALERT_DELAY seconds - killing
    // the spotter or breaking line of sight before then means no one else ever hears about it.
    public let awareStart: Float;
    // 2026-12-01 (revised twice from the first "distance band" attempt, per the user's own scenario
    // walkthroughs and corrections): true from the moment this guard is calmed back to Neutral by the
    // 50m/timeout de-escalation until it's genuinely re-engaged. While true, TickGuards takes no repeated
    // action on it (no forced re-neutralizing every tick, which was the original flutter bug all over
    // again) - it only reacts once, at the moment holdingNeutral is first set or cleared.
    // 2026-12-05: now means "calming down" - the guard stays Hostile (memory wipe, see WipeGuardCombat), the name is
    // historical. Cleared when it re-engages or when the 10 s search ends and it heads home as a fresh guard.
    public let holdingNeutral: Bool;
    public let lastWipeAt: Float;
    // "ve a V fuera de la linea de defensa" logged once until the guard engages or is back at his post.
    public let farSightLogged: Bool;
    // 2026-12-05 (RedFalcon: "it keeps flickering in and out of combat when they are calming"): senses switched off on
    // purpose while V is outside this guard's zone (see UpdateGuardSenses); KeepSensesAwake leaves him alone meanwhile.
    public let sensesOff: Bool;
    // 2026-12-05 (RedFalcon): when this guard's vendetta hunt started (0 = none). See TickGuards' engaged branch.
    public let vendettaAt: Float;
    // 2026-12-05 (RedFalcon): boss / lieutenant line - whether the crossing was logged; 2026-12-06: when V last stopped
    // seeing him past his line (0 = seen or inside), he is sent back after 2 s of that.
    public let lineUnseenAt: Float;
    // 2026-12-06 (RedFalcon): engaged through the squad alert and hasn't seen / been hit by V himself since; he searches
    // 30 s instead of 10 s before calming down.
    public let cascadeJoin: Bool;
    public let gameCombatLogged: Bool;
    // 2026-12-06: when he was last sent back inside (0 = not pending) and how far out he was, for a check log 1 s later.
    public let lineSnapAt: Float;
    public let lineSnapFrom: Float;
    // 2026-12-06: boss / lieutenant footing check - since when he has had no ground under him (0 = on the ground) and the
    // last rescue teleport. See CheckLeaderFooting.
    public let offGroundSince: Float;
    public let rescueAt: Float;
    // 2026-12-21: wall-reach check (CheckGuardReach) - last check time/position, since when cut off behind a wall (0 = not)
    // and the last rescue.
    public let reachCheckAt: Float;
    public let reachCheckPos: Vector4;
    public let cutOffSince: Float;
    public let reachRescueAt: Float;
    public let lineLogged: Bool;
    // 2026-12-01 (user: "A notified guard should also fight, but only the direct attacked enemy should
    // lose its deescalate") - true while this guard's current Hostile attitude (if any) traces back to
    // being pulled in by the squad cascade rather than its own direct detection/hit. Lets it actually
    // fight (attitude already set Hostile by the cascade) without that alone costing it its deescalate
    // status - only a direct hit or this guard's own ScriptSight clears holdingNeutral outright. Cleared
    // once the guard stops being hostile (the cascade-driven episode ended without ever becoming direct).
    public let cascadeNotified: Bool;
    // 2026-12-01 (user: "direct hit removes the center limit and returns to the 50m from V rule instead.
    // Look at it as if it's a personal slight and they wont have that") - true once this specific guard was
    // genuinely, directly hit (not ScriptSight, not the squad cascade) while held. Switches its own calm-
    // down check from "50m from the stronghold's center" to "50m from V" - it chases on personal terms
    // until V is actually far from IT, not just far from the site. Cleared once it calms down again.
    public let personalPursuit: Bool;
    // 2026-11-30 (bug caught by the user, twice: first a held guard's native AI re-asserting Hostile via
    // lingering perception/pursuit with no actual attack misread as a direct hit via a health-percent-drop
    // poll; then melee guards reading "golpe directo, personal" from incidental damage - friendly-fire
    // stray swings in a scrum, or the user's own car running someone over - neither a deliberate weapon
    // attack. "some got hit by a car... but that is a consideration we need to make, i know the game can
    // differentiate that" - replaced the health-poll with a real event signal: GRTraits's existing
    // CalculateSourceModifiers hook (Traits.reds) already fires per hit with the instigator and the exact
    // event type; RecordDirectHit (below) is called from there only for a genuine player-wielded-weapon
    // hit (instigator.IsPlayer(), NOT a gameVehicleHitEvent, nonzero damage actually dealt) on one of this
    // mod's own spawns. Set the instant such a hit lands; consumed (and reset to false) by TickGuards the
    // next time it runs, so it reflects "a real hit happened since I last checked," not a snapshot.
    public let directHitPending: Bool;
    // 2026-12-01 (diagnostics for "200m away and being chased") - this.Now() this guard's last diagnostic
    // log line, throttling the periodic TickGuards diagnostic to once every 5s per guard.
    public let lastDiagAt: Float;
    // 2026-11-30 (user: "let's add it on a 10s timer to make hiding feel more important. So begin
    // calmdown with 10s timer to allow them to look around a little bit, and then head back after that")
    // - this.Now() the moment this guard's attitude was last forced to Neutral (any of TickGuards' three
    // calm-down sites); 0.0 means no calm-down pending. The actual walk-home/relaxed-state transition is
    // delayed until this.Now() - calmAt >= 10.0, so the guard visibly looks around first instead of
    // snapping straight back to patrol.
    public let calmAt: Float;
    // True once the delayed walk-home/relaxed-state transition above has actually fired for the CURRENT
    // calm-down episode (reset to false every time calmAt is freshly set) - stops it firing every tick
    // once it's already issued the move/state-change once.
    public let returnedHome: Bool;
    // 2026-11-30 (user: "does the walk back to spot need to be reinforced?" - "right, as long as they
    // arent hostile as then they would be in combat") - the one-shot GRMoveTo issued when returnedHome
    // first becomes true can get silently cancelled: TickWorkspotLoop's pose-release branch calls
    // ai.CancelOrInterruptCommand(n"AIMoveToCommand", ...) on ANY guard whose pose breaks, including via
    // NearbyGuardIsAware's 25m awareness chain - a guard three teammates removed from the actual spotter
    // can have its walk-home order cancelled with nothing to ever reissue it. this.Now() of the last time
    // a walk-home order was (re)issued for the CURRENT episode - gates a periodic re-check (every 5s,
    // only while still holdingNeutral and not hostile - a hostile guard is fighting, not walking home, and
    // shouldn't have its combat movement overridden) that reissues GRMoveTo if the guard still isn't near
    // its spawn position.
    public let lastHomeMoveAt: Float;
    // False until this guard has genuinely engaged for the first time (own detection, ScriptSight, a real hit, or the
    // squad cascade). While false the guard is hostile-but-unaware (see KeepSensesAwake): no calm-down, no
    // look-around, no walk-home order.
    public let engaged: Bool;
}

// 2026-11-30 (Distract Enemies) - per-guard state for one native device investigation. See
// GRSpawner.OnGuardDeviceInvestigate / TickDeviceInvestigation.
public class GRDeviceInvestigation {
    public let until: Float;          // reinforcement window end (this.Now()); 0 = no investigation
    public let point: Vector4;        // vanilla's own distrationPoint (CustomWorldPosition)
    public let deviceName: String;
    public let native: Bool;          // between the vanilla task's Activate and Deactivate
    public let startedAt: Float;
    public let startDist: Float;
    public let nextMove: Float;
    public let tookOver: Bool;        // we're issuing the walk ourselves
    public let arrived: Bool;
    public let endLogged: Bool;
    public let nativeSeen: Bool;      // the vanilla investigate task has started at least once for this one
}

@addMethod(VehicleObject)
public func GRHitByPlayer() -> Bool {
    return this.m_hitByPlayer;
}

@wrapMethod(NPCPuppet)
protected func CompileScannerChunks() -> Bool {
    let result: Bool = wrappedMethod();
    let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGame());
    if IsDefined(spawner) {
        let name: String = spawner.GetNemesisName(this.GetEntityID());
        if StrLen(name) > 0 {
            let nameChunk: ref<ScannerName> = new ScannerName();
            nameChunk.Set(name);
            let scanner: ref<IBlackboard> = GameInstance.GetBlackboardSystem(this.GetGame()).Get(GetAllBlackboardDefs().UI_ScannerModules);
            scanner.SetVariant(GetAllBlackboardDefs().UI_ScannerModules.ScannerName, ToVariant(nameChunk), true);
        }
    }
    return result;
}

// 2026-11-30 (Distract Enemies) - vanilla's SetDeviceInvestigationData AI task (cyberpunk/ai/Tasks/
// aiStimReactionTask.swift) is what commits an NPC to investigating a distracted device: it sets the
// TargetDevice / CustomWorldPosition behavior arguments and applies the DISTRACTION outline the player sees
// on the chosen NPC; its Deactivate removes that outline when the investigation ends. Hooking both ends
// means the guard GRSpawner reinforces is exactly the one the game picked and highlighted.
@wrapMethod(SetDeviceInvestigationData)
protected func Activate(context: ScriptExecutionContext) {
    wrappedMethod(context);
    let owner: ref<GameObject> = ScriptExecutionContext.GetOwner(context);
    if IsDefined(owner) {
        let spawner: ref<GRSpawner> = GRSpawner.Get(owner.GetGame());
        if IsDefined(spawner) {
            spawner.OnGuardDeviceInvestigate(owner.GetEntityID(),
                ScriptExecutionContext.GetArgumentVector(context, n"CustomWorldPosition"),
                ScriptExecutionContext.GetArgumentObject(context, n"TargetDevice"), true);
        }
    }
}

@wrapMethod(SetDeviceInvestigationData)
protected func Deactivate(context: ScriptExecutionContext) {
    let owner: ref<GameObject> = ScriptExecutionContext.GetOwner(context);
    let device: wref<GameObject> = ScriptExecutionContext.GetArgumentObject(context, n"TargetDevice");
    wrappedMethod(context);
    if IsDefined(owner) {
        let spawner: ref<GRSpawner> = GRSpawner.Get(owner.GetGame());
        if IsDefined(spawner) {
            let noPoint: Vector4;
            spawner.OnGuardDeviceInvestigate(owner.GetEntityID(), noPoint, device, false);
        }
    }
}

// 2026-11-30 (Distract Enemies, preview half) - the outline the player sees while AIMING the hack arrives on
// the NPC as a ForceVisionApperanceEvent with outline DISTRACTION and sourceID = the device (vanilla
// effectors.swift SendForceVisionApperaceEvent, owner = NPC, source = device). The investigate task's own
// outline uses sourceID = the NPC itself, so "source is not me" isolates the preview.
@wrapMethod(VisionModeComponent)
protected final cb func OnForceVisionApperance(evt: ref<ForceVisionApperanceEvent>) -> Bool {
    // 2026-12-08 hotfix: call it as a plain statement. Some setups (another mod's wrapper, or a different game
    // build) make this callback return Void, and "let result: Bool = wrappedMethod(evt)" then fails the whole
    // script compile (Nexus report: "can't coerce 'Void' into 'Bool'"). Vanilla only ever does a bare
    // "return;" here, so returning false matches what it gave back anyway.
    wrappedMethod(evt);
    if IsDefined(evt) && evt.apply && IsDefined(evt.forcedHighlight)
        && Equals(evt.forcedHighlight.outlineType, EFocusOutlineType.DISTRACTION) {
        let owner: ref<GameObject> = this.GetOwner();
        if IsDefined(owner) && owner.IsNPC() && evt.forcedHighlight.sourceID != owner.GetEntityID() {
            let spawner: ref<GRSpawner> = GRSpawner.Get(owner.GetGame());
            if IsDefined(spawner) {
                spawner.OnDistractPreview(owner.GetEntityID(), evt.forcedHighlight.sourceID);
            }
        }
    }
    return false;
}

// Hack half - Device's own Distract handler (vanilla deviceBase.swift); start = not completed. Subclass
// overrides (basic distraction devices, pachinko) call super; vending machines/radios/etc. only override on
// the PS side, which notifies this same entity handler.
@wrapMethod(Device)
protected cb func OnQuickHackDistraction(evt: ref<QuickHackDistraction>) -> Bool {
    let result: Bool = wrappedMethod(evt);
    if IsDefined(evt) && !evt.IsCompleted() {
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGame());
        if IsDefined(spawner) {
            spawner.OnDeviceDistractStarted(this);
        }
    }
    return result;
}

// 2026-12-11 (RedFalcon, trunk arrests): vanilla closes the trunk ~2 s after V dumps a body in it; by then the body is
// mounted in the car's trunk_body slot. GRSpawner.OnBodyTrunked records it (arrest / dead for good / ordinary member
// dead); our own spawns are then taken out of the trunk (vanilla's InstantUnmount + an unmount request, as
// UnmountTrunkBody does) and deleted a moment later (GRSpawner.TickTrunkDeletes), which frees the trunk again.
@wrapMethod(VehicleComponent)
protected cb func OnVehicleDumpBodyCloseTrunkEvent(evt: ref<VehicleDumpBodyCloseTrunkEvent>) -> Bool {
    let result: Bool = wrappedMethod(evt);
    let vehicle: ref<VehicleObject> = this.GetVehicle();
    if !IsDefined(vehicle) {
        return result;
    }
    let gi: GameInstance = vehicle.GetGame();
    let settings: ref<GRSettings> = GRSettings.Get(gi);
    let spawner: ref<GRSpawner> = GRSpawner.Get(gi);
    if !IsDefined(spawner) || (IsDefined(settings) && !settings.enabled) {
        return result;
    }
    // Vanilla keeps the dumped body in m_trunkNpcBody (OnVehicleDumpBody); check it really sits in this car's trunk slot.
    let trunkBody: wref<GameObject> = this.m_trunkNpcBody;
    if !IsDefined(trunkBody) {
        return result;
    }
    let slotID: MountingSlotId;
    slotID.id = n"trunk_body";
    let facility: ref<IMountingFacility> = GameInstance.GetMountingFacility(gi);
    let info: MountingInfo = facility.GetMountingInfoSingleWithIds(trunkBody.GetEntityID(), vehicle.GetEntityID(), slotID);
    if !EntityID.IsDefined(info.childId) || !Equals(info.parentId, vehicle.GetEntityID()) {
        GRDebugLog(gi, "Maletero: cuerpo " + EntityID.ToDebugString(trunkBody.GetEntityID()) + " no aparece montado en el maletero, se ignora", "Spawner");
        return result;
    }
    if spawner.OnBodyTrunked(info.childId) {
        let body: ref<GameObject> = GameInstance.FindEntityByID(gi, info.childId) as GameObject;
        if IsDefined(body) {
            let instantUnmount: ref<AIEvent> = new AIEvent();
            instantUnmount.name = n"InstantUnmount";
            body.QueueEvent(instantUnmount);
        }
        let request: ref<UnmountingRequest> = new UnmountingRequest();
        request.lowLevelMountingInfo = info;
        facility.Unmount(request);
        spawner.ScheduleTrunkDelete(info.childId);
    }
    return result;
}
