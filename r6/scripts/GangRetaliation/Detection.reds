module GangRetaliation

public class GRCandidate {
    public let entityID: EntityID;

    public let nemesisId: Int32;
    public let gang: String;
    public let recordID: TweakDBID;
    public let appearance: CName;
    public let gender: CName;
    public let health: Float;
    public let position: Vector4;
    public let fleeing: Bool;
    public let fled: Bool;
    public let ddSpawn: Bool;
    public let fleeOrigin: Vector4;
    public let unseen: Float;
    // Where Combat Evolved scared him (NoteScared); how far he has run counts from here.
    public let scaredFrom: Vector4;
    public let discovered: Bool;
    // 2026-12-24 (RedFalcon: Chop II #597 recognised V while walking off and despawned at once): walkedOff = he was
    // sent off neutral at least once, so hostile again means he turned on V. reengaged = left to fight, see UpdateHiding.
    public let walkedOff: Bool;
    public let reengaged: Bool;
    // Survivor of an ambush V slipped out of: walks off hostile to V, fights if he notices V (GRSpawner.StartAmbushGrudge).
    public let grudge: Bool;
    public let grudgeUnseen: Float;
    public let lostTime: Float;
    public let nativeFlee: Bool;
    public let nativeFleePulse: Float;
    // 2026-12-04 stalled-flee check (RedFalcon: a one-armed fleer stopped dead in the middle of the street): best
    // distance run so far, seconds without beating it by 1 m, and how many nudges were sent.
    public let stallRun: Float;
    public let stallTime: Float;
    public let stallKicks: Int32;
    // 2026-12-05: nudges in a row with no progress (reset when the NPC gains 1 m). See UpdateFleeing.
    public let stallStreak: Int32;
    // 2026-12-05 (RedFalcon): best distance from V so far; gaining 1 m on it also counts as progress (V walking away
    // from a fleer that stopped isn't him being stuck).
    public let stallDist: Float;
    // 2026-12-05: a disarmed fleer missing a limb that stayed stuck; no more nudges until it moves again.
    public let cowering: Bool;
    // 2026-12-05: set once when a game spawn that got away can't be removed yet (scene or story quest nearby).
    public let removeBlockedLogged: Bool;
    // 2026-12-05 (RedFalcon: two cowering Animals kept V in combat; two CET memory wipes ended it): last time a
    // cowering fleer was memory-wiped.
    public let cowerWipeAt: Float;
    // 2026-12-11 directed flee: after the panic seconds, a scripted sprint home (or to a stronghold escape point).
    public let directed: Bool;
    public let directedAt: Float;
    public let fleeAtStronghold: Bool;
    public let fleeTarget: Vector4;
    public let fleeHow: String;
    // 2026-12-14 (RedFalcon: raid survivors on foot "run, and treat it similar to a flee without fear"): a calm
    // retreat uses the directed run (sidewalk sprint + re-calm + removal rules) but no panic, no voice line, no
    // promotion when it's removed, and keeps a preset target.
    public let calmRetreat: Bool;
    // When this crew member calmed down and started leaving (0 = fleeing, no grace). See InGrace.
    public let graceAt: Float;
    // 2026-12-29: knocked out or down when last seen (TrackDowned), so an unloaded body isn't taken for an escape.
    public let downed: Bool;
    public let routeCombatSince: Float;
    public let routeWiped: Bool;
    public let routeCombatLogs: Int32;
    public let routeAlertLogs: Int32;
    // Set once the first time a fleer's attitude is found flipped back to Hostile (log once).
    public let hostileFlipLogged: Bool;
    public let limbsMissing: Bool;
    public let wasAware: Bool;
    // Place in GRActivityData, -1 = not a minor activity's enemy (GRDetection.ActivityOf).
    public let activity: Int32;
    // 2026-11-30 (user's call: "let's change the wording of it for a stronghold though, as its not an
    // actual escape") - set once, at the moment OnPlayerCombatEnded() first queues this survivor into
    // m_hiding (the only path that leads to a "escaped"/"escapeddismembered" promotion), so the wording
    // choice downstream in Lua reflects what was actually true when the fight ended, not whatever the
    // stronghold's state happens to be by the time the deferred promotion finally fires.
    public let atStronghold: Bool;
    // 2026-12-01: set by QueueChasedOff (V hid out of an ambush/chase) - Lua uses "chased you off" wording for
    // both an existing and a brand-new Nemesis (RedFalcon: "scared you off should apply to both").
    public let chasedOff: Bool;
    // 2026-12-25 (see NoteScared): seconds in combat without running from V, or neither afraid nor in combat.
    public let scaredCombat: Float;
    public let scaredIdle: Float;
    // Seconds until the next "walk away" order for a survivor limping off (UpdateHiding).
    public let walkPulse: Float;
}

// An enemy Combat Evolved left without ammo (GRDetection.CheckOutOfAmmo).
public class GRDryFighter {
    public let entityID: EntityID;
    public let knowsV: Bool;
    public let idle: Float;
    public let still: Float;
    public let position: Vector4;
    public let lastState: String;
}

public class GRNemesisEvent {
    public let origin: String;
    public let nemesisId: Int32;
    public let gang: String;
    public let recordID: String;
    public let appearance: String;
    public let gender: String;
    public let health: Float;
    public let posX: Float;
    public let posY: Float;
    public let posZ: Float;
    public let limbsMissing: Bool;
    // Only meaningful for origin == "knockedout": true when this candidate is also a GRSpawner own-spawn
    // (ambush/raid/reinforcement). Own-spawns are independently tracked by GRSpawner.CheckNeutralized(),
    // which already records this same knockout as a death (kind="knockout") and lets Lua's processDeaths()
    // announce it ("is dead... for now" / "is dead. For good this time" if beheaded first) with the
    // canonical return-day logic - so Lua skips the knockout toast whenever this is true, to avoid a
    // redundant, contradictory second message for the same event. A wild (non-own-spawn) candidate has no
    // such pipeline watching it, so Lua instead records it immediately but holds the actual announcement
    // (and keeps it off the roster) for a real-time delay - see deferOrAnnounceKnockout in init.lua.
    public let ownSpawn: Bool;
    // 2026-11-30: mirrors GRCandidate.atStronghold - lets Lua pick stronghold-specific wording for an
    // "escaped"/"escapeddismembered" origin ("held you off", not a real escape) instead of the generic
    // ambush/raid phrasing.
    public let atStronghold: Bool;
    // Mirrors GRCandidate.chasedOff.
    public let chasedOff: Bool;
    // Only for origin == "killedv": tells this person apart from everyone else across reloads. The game's ids survive a
    // reload but can belong to someone else much later, so the record and look are part of it.
    public let entityKey: String;
    // 2026-12-11: the promoted body, so a knockout promotion can be undone if V puts that body in a trunk
    // (Lua calls GRDetection.LinkPromotion with the new Nemesis id; see OnBodyTrunked).
    public let entityID: EntityID;
}

public class GRDetection extends ScriptableSystem {
    private let m_candidates: array<ref<GRCandidate>>;
    private let m_pending: array<ref<GRNemesisEvent>>;

    private let m_promoted: array<EntityID>;
    // 2026-12-11 (RedFalcon: "ordinary gang members: treat them as dead. no promotions no jail"): bodies V put in a
    // trunk are never promoted; a knockout promotion already made from one is queued in m_trunkedNemesisIds for Lua
    // to take back off the roster. m_linkBodies/m_linkIds pair a knockout promotion's body with the Nemesis Lua made.
    private let m_trunkedIds: array<EntityID>;
    private let m_linkBodies: array<EntityID>;
    private let m_linkIds: array<Int32>;
    private let m_trunkedNemesisIds: array<Int32>;

    private let m_combatants: array<EntityID>;
    // 2026-12-29 (Semyon Orlov #653): knocked out, his 40% roll failed, then the rest of the same burst hit the body and
    // put him back on the list for the NEXT fight: he counted as a combatant there (Helga Horvat #654 fled as "last one
    // standing" with her Nemesis still up) and was promoted as escaped once unloaded. Bodies already judged stay out.
    private let m_judgedDown: array<EntityID>;

    // 2026-12-25 (RedFalcon: "Either way we'd want to capture the fleer for nemesis creation"): fighters Combat Evolved
    // panicked (running or hands up). It moves and removes them; we only watch, and one who gets away counts as fled.
    private let m_scared: array<ref<GRCandidate>>;

    private let m_dry: array<ref<GRDryFighter>>;
    // One-armed enemies in the fight with nothing they can use (CheckMaimedIdle).
    private let m_maimedIdle: array<ref<GRDryFighter>>;
    // Ran because they were out of ammo: never promoted for getting away (RedFalcon, 2026-12-29).
    private let m_dryFledIds: array<EntityID>;
    // Out-of-ammo runners whose run is on hold while Combat Evolved sends them to a gun (UpdateGunRuns).
    private let m_gunRuns: array<ref<GRCandidate>>;

    private let m_someoneFled: Bool;

    // Which unfinished-activity group each enemy belongs to (see ActivityOf); -1 = none.
    private let m_activityGroups: array<Uint64>;
    private let m_activityFacts: array<CName>;
    private let m_activityIds: array<EntityID>;
    private let m_activityIndex: array<Int32>;

    private let m_fleeing: array<ref<GRCandidate>>;
    // 2026-12-05: game spawns to remove with Entity.Dispose(), done by Lua right after UpdateFleeing (see RemoveEscaped).
    private let m_disposeQueue: array<EntityID>;
    // 2026-12-05 (RedFalcon: a disposed hurt survivor was back on the same spot with the same 15% health after V left
    // the area and came back; a console Dispose + the same trip brought him back again): Dispose() only lasts until
    // the game streams the area back in. Every game spawn we disposed is remembered here and disposed again whenever it
    // shows up (CheckDisposedReturn).
    // 2026-12-29 (RedFalcon: "after loading back in 6th street gang members are back" / "one is still slightly injured"):
    // saved with the game, since a load brings a runner back alive with the same EntityID and health. Kept for one
    // in-game day only: the game reuses the ids when it refills a street group. The record guards against a reused id.
    private persistent let m_disposedIds: array<EntityID>;
    private persistent let m_disposedRecords: array<TweakDBID>;
    private persistent let m_disposedDays: array<Float>;
    private let m_redisposeLogged: array<EntityID>;
    private let m_fleeStart: array<Float>;
    private let m_lastFleeTickAt: Float;
    // 2026-12-05 (RedFalcon: a one-armed Sixth Street grunt "was punching me with the other instead of fleeing"):
    // NPCs missing a limb but still armed. The weapon check only ran on a hit, so one that dropped its club while
    // V fought someone else punched for 30 s unnoticed. UpdateFleeing re-checks these once a second.
    private let m_maimedArmed: array<EntityID>;
    private let m_quietWeaponCheck: Bool;

    private let m_fleeMode: Int32;

    private let m_pendingFlee: EntityID;
    private let m_hasPendingFlee: Bool;
    // Mode/reason for the delayed flee (a passenger first gets out of the car, see MakeFleeMode).
    private let m_pendingFleeMode: Int32;
    private let m_pendingFleeReason: String;
    private let m_fleeUnmountID: EntityID;

    private let m_hiding: array<ref<GRCandidate>>;
    // 2026-12-01 (RedFalcon: "that should be pushed to when the encounter ends"): hurt/fled survivors of a running
    // ambush or chase aren't tracked for promotion when V's combat ends - they wait here until the encounter ends
    // (ReleaseDeferred), so a hide ending can give them "ran you out of town" / "chased you off".
    private let m_deferred: array<ref<GRCandidate>>;
    // Parallel to m_deferred: true = gang war (skirmish) crew, released by GRWar; false = GRSpawner encounter crew
    // (ambush, chase, raid). The two can run at the same time.
    private let m_deferredWar: array<Bool>;
    private let m_fledIds: array<EntityID>;
    // Candidates mid-way through VanishHiding()'s 3 s deferred despawn - held here so the "fled"/"escaped"
    // promotion can wait for DespawnVanished() to actually delete them, instead of firing early (see
    // PromoteGone()).
    private let m_vanishing: array<ref<GRCandidate>>;

    // 2027-01-01 (RedFalcon): whoever kills V is recruited, or gains renown if already a Nemesis. Waits here for Lua,
    // which writes it to the data file before V reloads.
    private let m_killedV: ref<GRNemesisEvent>;
    private let m_lastHitOnV: EntityID;
    private let m_lastHitOnVTime: Float;
    private let m_carDriver: EntityID; // who was driving the car that last ran V over
    private let m_carHitTime: Float;
    private let m_fallHurtTime: Float; // last time a landing hurt V

    public func GRProfState() -> String {
        return "candidates=" + IntToString(ArraySize(this.m_candidates)) + " combatants=" + IntToString(ArraySize(this.m_combatants))
            + " fleeing=" + IntToString(ArraySize(this.m_fleeing)) + " hiding=" + IntToString(ArraySize(this.m_hiding));
    }

    public static func Get(gi: GameInstance) -> ref<GRDetection> {
        return GameInstance.GetScriptableSystemsContainer(gi).Get(n"GangRetaliation.GRDetection") as GRDetection;
    }

    // 2026-12-11 (RedFalcon: "i'd like it to be accurate"): vanilla OnPotentialDeath gives a non-lethal hit the Defeated
    // state instead of Unconscious when the NPC has UnconsciousImmunity (and fist fights give DefeatedWithRecover). Those
    // are knockouts too, so the NPCPuppet.OnPotentialDeath wrap below records them here, using the game's own
    // non-lethal check (SearchForNonlethalFlag). Last 64 kept.
    private let m_nonLethalDefeatIds: array<EntityID>;

    public func RecordNonLethalDefeat(id: EntityID) {
        if ArrayContains(this.m_nonLethalDefeatIds, id) {
            return;
        }
        ArrayPush(this.m_nonLethalDefeatIds, id);
        if ArraySize(this.m_nonLethalDefeatIds) > 64 {
            ArrayErase(this.m_nonLethalDefeatIds, 0);
        }
    }

    public func IsNonLethalDefeat(id: EntityID) -> Bool {
        return ArrayContains(this.m_nonLethalDefeatIds, id);
    }

    // A real knockout: the Unconscious effect, or Defeated from a non-lethal hit. Defeated from lethal damage is a kill.
    // Crippled by Combat Evolved with health left is a knockout too (lethal damage leaves 0.1%).
    public static func IsKnockedOut(npc: ref<ScriptedPuppet>) -> Bool {
        if !IsDefined(npc) || npc.IsDead() {
            return false;
        }
        if ScriptedPuppet.IsUnconscious(npc) {
            return true;
        }
        if !ScriptedPuppet.IsDefeated(npc) {
            return false;
        }
        let det: ref<GRDetection> = GRDetection.Get(npc.GetGame());
        if !IsDefined(det) {
            return false;
        }
        return det.IsNonLethalDefeat(npc.GetEntityID()) || (GRCompat.IsCrippledDown(npc) && det.GetHealthPercent(npc) > 1.0);
    }

    private func OnAttach() {
        this.m_fleeMode = 7;
    }

    public static func GetGang(npc: ref<ScriptedPuppet>) -> String {
        let record: wref<Character_Record> = npc.GetRecord();
        if !IsDefined(record) || !IsDefined(record.Affiliation()) {
            return "";
        }
        switch record.Affiliation().Type() {
            case gamedataAffiliation.Maelstrom: return "Maelstrom";
            case gamedataAffiliation.TygerClaws: return "TygerClaws";
            case gamedataAffiliation.Valentinos: return "Valentinos";
            case gamedataAffiliation.SixthStreet: return "SixthStreet";
            case gamedataAffiliation.Animals: return "Animals";
            case gamedataAffiliation.VoodooBoys: return "VoodooBoys";
            case gamedataAffiliation.Wraiths: return "Wraiths";
            case gamedataAffiliation.Scavengers: return "Scavengers";
            case gamedataAffiliation.Barghest: return "Barghest";
            default: return "";
        }
    }

    public static func IsEligible(npc: ref<ScriptedPuppet>) -> Bool {
        if !IsDefined(npc) || npc.IsPlayer() || npc.IsCrowd() || npc.IsCharacterCivilian() {
            return false;
        }

        let record: wref<Character_Record> = npc.GetRecord();
        if GRDetection.IsMachineRecord(record) {
            return false;
        }
        if IsDefined(record) && IsDefined(record.Rarity()) {
            let rarity: gamedataNPCRarity = record.Rarity().Type();
            if Equals(rarity, gamedataNPCRarity.Boss) || Equals(rarity, gamedataNPCRarity.MaxTac) {
                return false;
            }
        }
        return NotEquals(GRDetection.GetGang(npc), "");
    }

    public static func IsMachineRecord(record: wref<Character_Record>) -> Bool {
        if !IsDefined(record) || !IsDefined(record.CharacterType()) {
            return false;
        }
        let kind: gamedataNPCType = record.CharacterType().Type();
        return Equals(kind, gamedataNPCType.Drone) || Equals(kind, gamedataNPCType.Mech)
            || Equals(kind, gamedataNPCType.Spiderbot) || Equals(kind, gamedataNPCType.Android)
            || Equals(kind, gamedataNPCType.Cerberus) || Equals(kind, gamedataNPCType.Chimera)
            || Equals(kind, gamedataNPCType.Device);
    }

    public static func IsMachine(npc: ref<ScriptedPuppet>) -> Bool {
        return IsDefined(npc) && GRDetection.IsMachineRecord(npc.GetRecord());
    }

    public static func IsMachineRecordID(recordID: String) -> Bool {
        return GRDetection.IsMachineRecord(TweakDBInterface.GetCharacterRecord(TDBID.Create(recordID)));
    }

    public static func IsPlayerAlly(npc: ref<ScriptedPuppet>) -> Bool {
        if !IsDefined(npc) {
            return false;
        }
        if npc.IsPlayerCompanion() {
            return true;
        }
        let player: ref<PlayerPuppet> = GetPlayer(npc.GetGame());
        return IsDefined(player) && Equals(GameObject.GetAttitudeBetween(npc, player), EAIAttitude.AIA_Friendly);
    }

    public static func IsNeutralized(npc: ref<ScriptedPuppet>) -> Bool {
        return !IsDefined(npc) || npc.IsDead() || ScriptedPuppet.IsDefeated(npc) || ScriptedPuppet.IsUnconscious(npc);
    }

    public static func IsAwareOfPlayer(npc: ref<ScriptedPuppet>, player: ref<PlayerPuppet>) -> Bool {
        if !IsDefined(npc) || !IsDefined(player) {
            return false;
        }
        let tracked: TrackedLocation;
        return TargetTrackingExtension.GetTrackedLocation(npc, player, tracked) && tracked.visible;
    }

    public static func HasMissingLimb(npc: ref<ScriptedPuppet>) -> Bool {
        // 2026-12-29: the arm's status effect survives a load (checked in game); the component's count may not.
        if GRDetection.HasMissingArm(npc) {
            return true;
        }
        if !IsDefined(npc) || !IsDefined(npc.GetDismembermentComponent()) {
            return false;
        }
        let limbs = npc.GetDismembermentComponent().GetDismemberedLimbCount();
        return limbs.fleshDismemberments + limbs.cyberDismemberments > 0u;
    }

    // Relentless Live Dismemberment (the user's dismemberment mod) tracks a downed leg via these two
    // status effects rather than the native per-component limb count, and has its own grounded/crawl/
    // seated handling - including its own timeout that eventually force-kills the NPC if left alone.
    public static func HasDismemberedLeg(npc: ref<ScriptedPuppet>) -> Bool {
        if !IsDefined(npc) {
            return false;
        }
        return StatusEffectSystem.ObjectHasStatusEffect(npc, t"BaseStatusEffect.DismemberedLegLeft")
            || StatusEffectSystem.ObjectHasStatusEffect(npc, t"BaseStatusEffect.DismemberedLegRight");
    }

    private func GetHealthPercent(npc: ref<ScriptedPuppet>) -> Float {
        return GameInstance.GetStatPoolsSystem(this.GetGameInstance()).GetStatPoolValue(Cast<StatsObjectID>(npc.GetEntityID()), gamedataStatPoolType.Health, true);
    }

    private func IsEnabled() -> Bool {
        let settings: ref<GRSettings> = GRSettings.Get(this.GetGameInstance());
        return !IsDefined(settings) || settings.enabled;
    }

    private func Debug(msg: String) {
        GRDebugLog(this.GetGameInstance(), msg, "Detection");
    }

    private func GetSpawnedNemesisId(id: EntityID) -> Int32 {
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        return IsDefined(spawner) ? spawner.GetNemesisId(id) : 0;
    }

    private func FindCandidate(id: EntityID) -> Int32 {
        let i: Int32 = 0;
        while i < ArraySize(this.m_candidates) {
            if this.m_candidates[i].entityID == id {
                return i;
            }
            i += 1;
        }
        return -1;
    }

    private func WasPromoted(id: EntityID) -> Bool {
        for promoted in this.m_promoted {
            if promoted == id {
                return true;
            }
        }
        return false;
    }

    private func IsPlayerDead() -> Bool {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) || player.IsDead() {
            return true;
        }
        let health: Float = GameInstance.GetStatPoolsSystem(this.GetGameInstance()).GetStatPoolValue(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatPoolType.Health, true);
        return health <= 0.0;
    }

    private func MakeCandidate(npc: ref<ScriptedPuppet>) -> ref<GRCandidate> {
        let candidate: ref<GRCandidate> = new GRCandidate();
        candidate.entityID = npc.GetEntityID();
        candidate.gang = GRDetection.GetGang(npc);
        candidate.ddSpawn = GRIntegrations.IsDDSpawn(npc.GetEntityID());
        candidate.nemesisId = this.GetSpawnedNemesisId(npc.GetEntityID());
        candidate.recordID = npc.GetRecord().GetID();
        candidate.appearance = npc.GetCurrentAppearanceName();
        candidate.gender = npc.GetResolvedGenderName();
        candidate.health = this.GetHealthPercent(npc);
        candidate.position = npc.GetWorldPosition();
        candidate.limbsMissing = GRDetection.HasMissingLimb(npc);
        candidate.wasAware = GRDetection.IsAwareOfPlayer(npc, GetPlayer(this.GetGameInstance()));
        candidate.activity = this.ActivityOf(npc);
        if this.IsActivityOpen(candidate.activity) {
            GRCompat.NeverPanic(npc);
        }
        return candidate;
    }

    // 2026-12-30 (RedFalcon: "one person ran away and now i cant complete the activity"): a minor activity counts its own
    // spawn group as killed, defeated or unconscious, so one who gets away can leave it unfinishable. The game remembers
    // which group an NPC came from.
    private func ActivityOf(npc: ref<ScriptedPuppet>) -> Int32 {
        let id: EntityID = npc.GetEntityID();
        let i: Int32 = 0;
        while i < ArraySize(this.m_activityIds) {
            if this.m_activityIds[i] == id {
                return this.m_activityIndex[i];
            }
            i += 1;
        }
        if ArraySize(this.m_activityGroups) == 0 {
            this.m_activityGroups = GRActivityData.Groups();
            this.m_activityFacts = GRActivityData.Facts();
        }
        let found: Int32 = -1;
        let group: Uint64 = 0ul;
        let how: String = "grupo";
        let psID: PersistentID = CreatePersistentID(id, gameEntityStubComponentPS.GetPSComponentName());
        let stub: ref<gameEntityStubComponentPS> = GameInstance.GetPersistencySystem(this.GetGameInstance())
            .GetConstAccessToPSObject(psID, n"gameEntityStubComponentPS") as gameEntityStubComponentPS;
        if IsDefined(stub) {
            // 2026-12-30 (ma_std_rcr_14, two one-armed enemies ran): ToHash straight on the call result never matched. It takes a
            // reference, and redscript hands those garbage for a call result (as with ArraySize), so a local first.
            let spawnerID: EntityID = stub.GetSpawnerID();
            group = EntityID.ToHash(spawnerID);
            i = 0;
            while i < ArraySize(this.m_activityGroups) && found < 0 {
                if this.m_activityGroups[i] == group {
                    found = i;
                }
                i += 1;
            }
        }
        // Second way: ask each activity's group for its people.
        if found < 0 && NotEquals(GRDetection.GetGang(npc), "") && !GRDetection.IsOwnSpawnID(this.GetGameInstance(), id) {
            let world: ref<WorldStateSystem> = GameInstance.GetWorldStateSystem();
            i = 0;
            while IsDefined(world) && i < ArraySize(this.m_activityGroups) && found < 0 {
                let community: ref<CommunityWrapper> = world.GetCommunity(HashToNodeRef(this.m_activityGroups[i]));
                if IsDefined(community) {
                    let people: array<EntityID> = community.GetActiveEntityIDs();
                    if ArrayContains(people, id) {
                        found = i;
                        how = "lista";
                    }
                }
                i += 1;
            }
            if found < 0 {
                this.Debug("Actividad: " + this.Tag(id, npc.GetRecordID()) + " no es de ninguna (grupo " + ToString(group) + ", dato=" + ToString(IsDefined(stub)) + ")");
            }
        }
        if ArraySize(this.m_activityIds) >= 64 {
            ArrayErase(this.m_activityIds, 0);
            ArrayErase(this.m_activityIndex, 0);
        }
        ArrayPush(this.m_activityIds, id);
        ArrayPush(this.m_activityIndex, found);
        if found >= 0 {
            this.Debug("Actividad: " + this.Tag(id, npc.GetRecordID()) + " es de " + this.ActivityName(found) + " (por " + how + ")"
                + (this.IsActivityOpen(found) ? " (sin terminar): no huye ni se retira" : " (terminada)"));
        }
        return found;
    }

    private static func IsOwnSpawnID(gi: GameInstance, id: EntityID) -> Bool {
        let spawner: ref<GRSpawner> = GRSpawner.Get(gi);
        return IsDefined(spawner) && spawner.IsOwnSpawn(id);
    }

    private func ActivityName(index: Int32) -> String {
        let names: array<String> = GRActivityData.Names();
        return index >= 0 && index < ArraySize(names) ? names[index] : "?";
    }

    private func IsActivityOpen(index: Int32) -> Bool {
        if index < 0 || index >= ArraySize(this.m_activityFacts) {
            return false;
        }
        let fact: CName = this.m_activityFacts[index];
        return !IsNameValid(fact) || GameInstance.GetQuestsSystem(this.GetGameInstance()).GetFact(fact) <= 0;
    }

    private func IsNeededForActivity(npc: ref<ScriptedPuppet>) -> Bool {
        return this.IsActivityOpen(this.ActivityOf(npc));
    }

    // 2026-12-01 (RedFalcon: "hiding should end with the same messages as running from a stronghold" / "chase you off is
    // what we are looking for"). Called by GRSpawner when an ambush or vehicle chase ends because V hid: the survivor is
    // tracked until truly out of V's sight (UpdateHiding -> VanishHiding -> PromoteGone), with the stronghold flag so Lua
    // uses the stronghold wording - an existing Nemesis gets "...chased you off like the scared mouse that you are".
    public func QueueChasedOff(npc: ref<ScriptedPuppet>) {
        if !IsDefined(npc) || GRDetection.IsNeutralized(npc) {
            return;
        }
        let existing: ref<GRCandidate> = this.FindHiding(npc.GetEntityID());
        if IsDefined(existing) {
            existing.atStronghold = true;
            existing.chasedOff = true;
            existing.graceAt = existing.nativeFlee ? 0.0 : this.Now();
            return;
        }
        let candidate: ref<GRCandidate> = this.UpsertCandidate(npc);
        candidate.atStronghold = true;
        candidate.chasedOff = true;
        candidate.unseen = 0.0;
        candidate.graceAt = this.Now();
        ArrayPush(this.m_hiding, candidate);
        this.Debug("V se escondio: " + this.TagCandidate(candidate) + " queda en seguimiento hasta perderse de vista (te hizo huir)");
    }

    // 2026-12-07: sticky wasAware of a tracked candidate (hiding, deferred or combat candidate).
    public func WasAwareOfV(id: EntityID) -> Bool {
        let c: ref<GRCandidate> = this.FindHiding(id);
        if IsDefined(c) && c.wasAware {
            return true;
        }
        c = this.FindDeferred(id);
        if IsDefined(c) && c.wasAware {
            return true;
        }
        let index: Int32 = this.FindCandidate(id);
        return index >= 0 && this.m_candidates[index].wasAware;
    }

    // 2026-12-07: drops a survivor from hiding tracking (a Nemesis that called off the ambush gets no escape promotion).
    public func CancelHiding(id: EntityID) {
        let keep: array<ref<GRCandidate>>;
        for c in this.m_hiding {
            if c.entityID != id {
                ArrayPush(keep, c);
            }
        }
        this.m_hiding = keep;
    }

    // 2026-12-07 (RedFalcon: Omar #406 / Lorna #444 got no ending): a hide ending after V drove off finds the Nemesis
    // already unloaded, and QueueChasedOff needs the puppet. Queue the last known candidate (or a bare one) into
    // m_hiding instead - UpdateHiding promotes an unloaded entry at once (PromoteGone) with the "chased you off" flags.
    public func QueueChasedOffUnloaded(id: EntityID, nemesisId: Int32, pos: Vector4) {
        if this.WasPromoted(id) {
            return;
        }
        let existing: ref<GRCandidate> = this.FindHiding(id);
        if IsDefined(existing) {
            existing.atStronghold = true;
            existing.chasedOff = true;
            return;
        }
        let candidate: ref<GRCandidate>;
        let index: Int32 = this.FindCandidate(id);
        if index >= 0 {
            candidate = this.m_candidates[index];
        } else {
            candidate = this.FindDeferred(id);
        }
        if !IsDefined(candidate) {
            candidate = new GRCandidate();
            candidate.entityID = id;
            candidate.activity = -1;
            candidate.health = 100.0;
            candidate.position = pos;
            candidate.wasAware = true;
        }
        candidate.nemesisId = nemesisId;
        this.QueueChasedOffCandidate(candidate);
    }

    private func QueueChasedOffCandidate(candidate: ref<GRCandidate>) {
        if IsDefined(this.FindHiding(candidate.entityID)) {
            return;
        }
        candidate.atStronghold = true;
        candidate.chasedOff = true;
        candidate.unseen = 0.0;
        ArrayPush(this.m_hiding, candidate);
        this.Debug("V se escondio: " + this.TagCandidate(candidate) + " (Nemesis #" + IntToString(candidate.nemesisId) + ") ya descargado por el juego, te hizo huir");
    }

    private func FindDeferred(id: EntityID) -> ref<GRCandidate> {
        for candidate in this.m_deferred {
            if candidate.entityID == id {
                return candidate;
            }
        }
        return null;
    }

    // Called by GRSpawner when an ambush/chase ends. chasedOff (V hid): each deferred survivor still standing gets the
    // "chased you off" treatment (QueueChasedOff). Otherwise they go to the normal track-until-unseen promotion.
    public func ReleaseDeferred(chasedOff: Bool, war: Bool) {
        let keep: array<ref<GRCandidate>>;
        let keepWar: array<Bool>;
        let k: Int32 = 0;
        while k < ArraySize(this.m_deferred) {
            let candidate: ref<GRCandidate> = this.m_deferred[k];
            let isWar: Bool = k < ArraySize(this.m_deferredWar) && this.m_deferredWar[k];
            k += 1;
            if NotEquals(isWar, war) {
                ArrayPush(keep, candidate);
                ArrayPush(keepWar, isWar);
            } else {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), candidate.entityID) as ScriptedPuppet;
                let spawnerRef: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
                let sawV: Bool = candidate.wasAware || (IsDefined(spawnerRef) && spawnerRef.SawVThisEncounter(candidate.entityID));
                if !war && !sawV {
                    // 2026-12-07 (RedFalcon: "apply it to all endings where they never see V"): no promotion.
                    this.Debug("Fin de encuentro: " + this.TagCandidate(candidate) + " nunca vio a V, sin promocion");
                } else if chasedOff && !IsDefined(npc) && !this.WasPromoted(candidate.entityID) {
                    // 2026-12-07: already unloaded (V drove off) - still gets the "chased you off" ending.
                    this.QueueChasedOffCandidate(candidate);
                } else if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && !this.WasPromoted(candidate.entityID) {
                    if chasedOff {
                        this.QueueChasedOff(npc);
                    } else if !IsDefined(this.FindHiding(candidate.entityID)) {
                        candidate.unseen = 0.0;
                        candidate.atStronghold = false;
                        candidate.graceAt = candidate.nativeFlee ? 0.0 : this.Now();
                        ArrayPush(this.m_hiding, candidate);
                        this.Debug("Fin de encuentro: " + this.TagCandidate(candidate) + " queda en seguimiento hasta perderse de vista de verdad");
                    }
                }
            }
        }
        this.m_deferred = keep;
        this.m_deferredWar = keepWar;
    }

    private func UpsertCandidate(npc: ref<ScriptedPuppet>) -> ref<GRCandidate> {
        let index: Int32 = this.FindCandidate(npc.GetEntityID());
        if index >= 0 {
            let candidate: ref<GRCandidate> = this.m_candidates[index];
            candidate.health = this.GetHealthPercent(npc);
            candidate.position = npc.GetWorldPosition();
            candidate.limbsMissing = GRDetection.HasMissingLimb(npc);
            candidate.wasAware = candidate.wasAware || GRDetection.IsAwareOfPlayer(npc, GetPlayer(this.GetGameInstance()));
            return candidate;
        }
        let created: ref<GRCandidate> = this.MakeCandidate(npc);
        created.fled = this.HasFled(created.entityID);
        ArrayPush(this.m_candidates, created);
        this.Debug("Candidato: " + created.gang + " " + TDBID.ToStringDEBUG(created.recordID));
        return created;
    }

    private func AddCombatant(id: EntityID) {
        for combatant in this.m_combatants {
            if combatant == id {
                return;
            }
        }
        ArrayPush(this.m_combatants, id);
    }

    private func FindPuppet(id: EntityID) -> ref<ScriptedPuppet> {
        return GameInstance.FindEntityByID(this.GetGameInstance(), id) as ScriptedPuppet;
    }

    private func ResetFight() {
        ArrayClear(this.m_candidates);
        ArrayClear(this.m_combatants);
        this.m_someoneFled = false;
        this.m_hasPendingFlee = false;
        let intel: ref<GRIntelSystem> = GRIntelSystem.Get(this.GetGameInstance());
        if IsDefined(intel) {
            intel.OnFightReset();
        }
    }

    private func CheckLastStanding() {
        let settings: ref<GRSettings> = GRSettings.Get(this.GetGameInstance());
        // m_hasPendingFlee: a limb-loss passenger still getting out of his car owns the one pending slot.
        if this.m_someoneFled || this.m_hasPendingFlee || !IsDefined(settings) || !settings.lastManFlees {
            return;
        }
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        if IsDefined(spawner) && spawner.IsRaidActive() {
            return;
        }

        if ArraySize(this.m_combatants) < 2 {
            return;
        }
        let last: ref<ScriptedPuppet>;
        let alive: Int32 = 0;
        for combatant in this.m_combatants {
            let npc: ref<ScriptedPuppet> = this.FindPuppet(combatant);
            // 2026-12-28: someone already running (limb loss) is not standing any more. One scared by Combat Evolved still
            // counts, as before.
            if !GRDetection.IsNeutralized(npc) && (!this.IsRunningAway(combatant) || this.IsScared(combatant)) {
                alive += 1;
                last = npc;
            }
        }
        if alive != 1 || this.HasFled(last.GetEntityID()) {
            return;
        }
        if this.IsScared(last.GetEntityID()) {
            return; // Combat Evolved is already moving him
        }
        // 2026-12-29: a crew member V hasn't fought yet isn't a combatant or a threat, but he is still standing.
        // Same in a street skirmish, for his own gang (Riku Miura #659 ran while a Tyger Claws ally was up at full health).
        let skirmish: ref<GRWar> = GRWar.Get(this.GetGameInstance());
        let crewFight: Bool = IsDefined(spawner) && spawner.IsRunningEncounterCrew(last.GetEntityID());
        if crewFight || (IsDefined(skirmish) && skirmish.IsWarCrew(last.GetEntityID())) {
            let crew: array<EntityID>;
            if crewFight {
                crew = spawner.GetStandingCrew();
            } else {
                crew = skirmish.GetStandingAllies(last.GetEntityID());
            }
            for member in crew {
                if member != last.GetEntityID() && (!this.IsRunningAway(member) || this.IsScared(member)) {
                    this.Debug("Huida esperada: queda en pie otro del grupo (" + EntityID.ToDebugString(member) + ")");
                    return;
                }
            }
        }
        let others: Int32 = this.CountOtherThreats(last);
        if others > 0 {
            this.Debug("Huida esperada: quedan " + IntToString(others) + " amenazas mas");
            return;
        }

        let blocker: String = this.GetFleeBlocker(last);
        if Equals(blocker, "vehicle") {
            this.Debug("Huida cancelada: hay un vehiculo de por medio");
            return;
        }
        if StrLen(blocker) > 0 {
            this.m_someoneFled = true;
            if IsDefined(spawner) {
                this.Debug("Huida cancelada: " + blocker + " (" + spawner.GetTrackedObjectiveInfo() + ")");
            } else {
                this.Debug("Huida cancelada: " + blocker);
            }
            return;
        }
        // A leg-dismembered NPC (Relentless Live Dismemberment's own grounded/crawl/seated state) is
        // still alive, but forcing them to stand and sprint away interrupts that mod's own handling -
        // it already has a timeout that resolves them (force-kills them) on its own if left alone, so
        // leave them to it instead of yanking them into our flee logic.
        if GRDetection.HasDismemberedLeg(last) {
            this.Debug("Huida cancelada: sin piernas, se deja en manos del mod de desmembramiento");
            return;
        }
        let health: Float = this.GetHealthPercent(last);
        if health > 0.0 && health <= GRIntegrations.GetFleePercent(settings.fleeHealthPercent) {
            this.m_someoneFled = true;
            this.m_pendingFlee = last.GetEntityID();
            this.m_pendingFleeMode = -1;
            this.m_pendingFleeReason = "ultimo en pie";
            this.m_hasPendingFlee = true;
            GRDetectionCall.SendDelayed(this.GetGameInstance(), GRDetectionCall.RunFlee(), last.GetEntityID(), 0.1);
        }
    }

    // "Equipped" here means a real drawn weapon - bare fists (and innate melee cyberware like Mantis
    // Blades/Strong Arms/Nanowires) also occupy the weapon slot, so brawler-type NPCs would otherwise
    // never count as disarmed even after losing a limb (see RPGManager.DropItemFromSlot's own exclusion
    // list for the same reason, in scriptedPuppet).
    private func HasWeaponEquipped(npc: ref<ScriptedPuppet>) -> Bool {
        // Boxer/brawler-type NPCs can carry their weapon (or remaining fist) in either hand, so both
        // slots need checking - a southpaw missing her right arm would otherwise read as disarmed
        // while still swinging a weapon equipped in her left hand.
        return this.HasWeaponInSlot(npc, t"AttachmentSlots.WeaponRight") || this.HasWeaponInSlot(npc, t"AttachmentSlots.WeaponLeft");
    }

    // "Equipped" here means a real drawn weapon - bare fists (and innate melee cyberware like Mantis
    // Blades/Strong Arms/Nanowires) also occupy the weapon slot, so brawler-type NPCs would otherwise
    // never count as disarmed even after losing a limb (see RPGManager.DropItemFromSlot's own exclusion
    // list for the same reason, in scriptedPuppet).
    private func HasWeaponInSlot(npc: ref<ScriptedPuppet>, slot: TweakDBID) -> Bool {
        let item: wref<ItemObject> = GameInstance.GetTransactionSystem(this.GetGameInstance()).GetItemInSlot(npc, slot);
        if !IsDefined(item) {
            if !this.m_quietWeaponCheck {
                this.Debug("Chequeo de arma (" + TDBID.ToStringDEBUG(slot) + "): nada en esa mano");
            }
            return false;
        }
        let itemType: gamedataItemType = RPGManager.GetItemType(item.GetItemData().GetID());
        let isFistsLike: Bool = GRDetection.IsNotARealWeapon(itemType);
        // 2026-12-05 (RedFalcon): with an arm (or hand) gone, a two-handed weapon (shotgun, rifle, SMG, katana...)
        // can't really be used, so it doesn't count as armed - a one-armed shotgunner flees like a disarmed one.
        // Matches Cazanu Limb Survival, which only lets a one-armed NPC shoot handguns / revolvers.
        let uselessOneArm: Bool = !isFistsLike && GRDetection.HasMissingArm(npc) && !GRDetection.WorksWithOneArm(itemType);
        if !this.m_quietWeaponCheck {
        this.Debug("Chequeo de arma (" + TDBID.ToStringDEBUG(slot) + "): " + EnumValueToString("gamedataItemType", Cast<Int64>(EnumInt(itemType)))
            + (isFistsLike ? " (punos/cyberware, no cuenta como arma)" : uselessOneArm ? " (no le sirve con un brazo menos, no cuenta)" : " (arma real)"));
        }
        return !isFistsLike && !uselessOneArm;
    }

    public static func HasMissingArm(npc: ref<ScriptedPuppet>) -> Bool {
        if !IsDefined(npc) {
            return false;
        }
        return StatusEffectSystem.ObjectHasStatusEffect(npc, t"BaseStatusEffect.DismemberedArmLeft")
            || StatusEffectSystem.ObjectHasStatusEffect(npc, t"BaseStatusEffect.DismemberedArmRight")
            || StatusEffectSystem.ObjectHasStatusEffect(npc, t"BaseStatusEffect.DismemberedHandLeft")
            || StatusEffectSystem.ObjectHasStatusEffect(npc, t"BaseStatusEffect.DismemberedHandRight");
    }

    // 2026-12-29 (RedFalcon: a one-armed Sixth Street fighter "never swings the crowbar when aggressive"): the game's melee
    // attacks, blocks and parries all need both hands (Condition.MeleeAttackCondition: AbilityCanUseRightHand AND
    // AbilityCanUseLeftHand), so knives, clubs, machetes and axes no longer count here either. Only pistols are left.
    public static func WorksWithOneArm(itemType: gamedataItemType) -> Bool {
        return Equals(itemType, gamedataItemType.Wea_Handgun) || Equals(itemType, gamedataItemType.Wea_Revolver);
    }

    // "Real weapon" means more than just occupying the weapon slot - bare fists, innate melee cyberware
    // (Mantis Blades/Strong Arms/Nanowires - see RPGManager.DropItemFromSlot's own exclusion list for the
    // same reason, in scriptedPuppet), and a self-heal stim/injector (Con_Inhaler/Con_Injector, confirmed
    // via the vanilla script dump; 2026-11-22: a gang NPC caught mid-heal with one equipped here otherwise
    // read as "still armed" and never triggered disarmed-flee) all occupy this slot too but aren't weapons.
    public static func IsNotARealWeapon(itemType: gamedataItemType) -> Bool {
        return Equals(itemType, gamedataItemType.Wea_Fists) || Equals(itemType, gamedataItemType.Cyb_StrongArms)
            || Equals(itemType, gamedataItemType.Cyb_MantisBlades) || Equals(itemType, gamedataItemType.Cyb_NanoWires)
            || Equals(itemType, gamedataItemType.Con_Inhaler) || Equals(itemType, gamedataItemType.Con_Injector);
    }

    // recordID is an archetype/template path, not a per-NPC identity - two different individuals sharing
    // the same character base (e.g. two "rare" variants of the same model) print identically and are
    // impossible to tell apart in the debug log. Tagging with EntityID.ToDebugString gives each a short,
    // stable per-instance suffix so they read as distinct even when the recordID is the same.
    private func Tag(id: EntityID, recordID: TweakDBID) -> String {
        return TDBID.ToStringDEBUG(recordID) + "#" + EntityID.ToDebugString(id);
    }

    // 2026-11-22: most of the hiding/fleeing log lines below only ever printed candidate.gang (e.g.
    // "Animals") - fine for one NPC at a time, but indistinguishable when several members of the same
    // gang are mid-fight at once (confirmed ambiguous in a real log: 5 identical "Fin de combate: Animals
    // ..." lines in the same second, impossible to tell apart as one NPC or five). Use this wherever a
    // log line identifies a candidate, so every line carries the same per-instance tag CheckDisarmedFlee
    // already used.
    private func TagCandidate(candidate: ref<GRCandidate>) -> String {
        return candidate.gang + " " + this.Tag(candidate.entityID, candidate.recordID);
    }

    // With a dismemberment mod installed, a hit can leave an NPC missing a limb; if they're also
    // unarmed (weapon shot/knocked out of hand), they should try to flee on their own regardless of
    // how many other combatants are still up - independent of the last-man-standing check above.
    private func CheckDisarmedFlee(npc: ref<ScriptedPuppet>) {
        let id: EntityID = npc.GetEntityID();
        if this.HasFled(id) || this.IsRunningAway(id) {
            this.Debug("Huida por desarme: omitida, ya huyo o esta huyendo (" + this.Tag(id, npc.GetRecordID()) + ")");
            return;
        }
        let health: Float = this.GetHealthPercent(npc);
        let missingLimb: Bool = GRDetection.HasMissingLimb(npc);
        let hasWeapon: Bool = this.HasWeaponEquipped(npc);
        this.Debug("Huida por desarme: " + this.Tag(id, npc.GetRecordID()) + " vida=" + FloatToString(health)
            + "% miembro perdido=" + (missingLimb ? "si" : "no") + " con arma=" + (hasWeapon ? "si" : "no"));
        if health <= 0.0 {
            return;
        }
        if missingLimb && hasWeapon {
            let listed: Bool = false;
            for watched in this.m_maimedArmed {
                if watched == id {
                    listed = true;
                }
            }
            if !listed {
                ArrayPush(this.m_maimedArmed, id);
            }
        }
        if !missingLimb || hasWeapon {
            // Dismemberment is asynchronous - DismembermentComponent.RequestDismemberment() only queues
            // a DismembermentEvent, processed by the component itself on a later tick, while this check
            // runs synchronously inside the same hit that caused it. A hit landed the same instant as the
            // one that severs a limb can easily be checked before the component has registered it, and
            // since this only runs again on the *next* hit, an NPC who never gets hit again afterward
            // (confirmed via gamelog trace: two separate NPCs lost a limb on what should have been the
            // disarming blow, and neither registered it even several seconds later) would otherwise never
            // get a second chance. Re-check once more shortly after, independent of what this pass saw.
            GRDetectionCall.SendDelayed(this.GetGameInstance(), GRDetectionCall.RunDisarmedFlee(), id, 0.3);
            return;
        }
        let blocker: String = this.GetFleeBlocker(npc, true);
        if StrLen(blocker) > 0 {
            this.Debug("Huida por desarme cancelada: " + blocker);
            return;
        }
        this.Debug("Huida por desarme: disparando huida retrasada (" + this.Tag(id, npc.GetRecordID()) + ")");
        GRDetectionCall.SendDelayed(this.GetGameInstance(), GRDetectionCall.RunDisarmedFlee(), id, 0.1);
    }

    private func RunDisarmedFlee(id: EntityID) {
        // Same noise concern as above: now scheduled from every qualifying-or-not hit, so these two
        // early-outs (npc already dead/invalid, or already fleeing by some other trigger) are also now
        // common, uninteresting outcomes most of the time - kept silent for the same reason.
        let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as ScriptedPuppet;
        if !IsDefined(npc) || GRDetection.IsNeutralized(npc) || this.GetHealthPercent(npc) <= 0.0 {
            return;
        }
        if this.HasFled(id) || this.IsRunningAway(id) {
            return;
        }
        if !GRDetection.HasMissingLimb(npc) || this.HasWeaponEquipped(npc) {
            // No longer logged: since every hit that doesn't immediately qualify now schedules this same
            // recheck (see CheckDisarmedFlee's comment above), this branch is the overwhelmingly common,
            // uninteresting outcome - logging it here would flood the log/on-screen panel on every ordinary
            // hit instead of just the rare, meaningful cases.
            return;
        }
        let blocker: String = this.GetFleeBlocker(npc, true);
        if StrLen(blocker) > 0 {
            this.Debug("Huida por desarme (retrasada) cancelada: " + blocker);
            return;
        }
        // A missing leg also counts toward HasMissingLimb()'s generic flesh/cyber total, so a
        // leg-dismembered NPC who's also unarmed would otherwise qualify here too - same reasoning as
        // CheckLastStanding above, leave them to Relentless Live Dismemberment's own handling instead.
        if GRDetection.HasDismemberedLeg(npc) {
            this.Debug("Huida por desarme (retrasada) cancelada: sin piernas, se deja en manos del mod de desmembramiento");
            return;
        }
        this.Debug("Huida por desarme (retrasada): confirmada, huyendo (" + this.Tag(id, npc.GetRecordID()) + ")");
        this.MakeFlee(npc, "desarmado y mutilado");
    }

    private func CountOtherThreats(last: ref<ScriptedPuppet>, opt quiet: Bool) -> Int32 {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) || !IsDefined(player.GetTargetTrackerComponent()) {
            return 0;
        }
        let tracked: array<TrackedLocation> = player.GetTargetTrackerComponent().GetHostileThreats(true);
        // 2026-12-29 (Sixth Street, 10:52:57: ran as last one standing with two of his gang still up, out of V's sight, once
        // the skirmish itself was over): his own gang counts seen or not, rivals only when V can see them.
        let gang: String = GRDetection.GetGang(last);
        let all: array<TrackedLocation> = player.GetTargetTrackerComponent().GetHostileThreats(false);
        for hidden in all {
            let mate: ref<ScriptedPuppet> = hidden.entity as ScriptedPuppet;
            if IsDefined(mate) && Equals(GRDetection.GetGang(mate), gang) && !this.IsRunningAway(mate.GetEntityID()) {
                let seen: Bool = false;
                for location in tracked {
                    if IsDefined(location.entity) && location.entity.GetEntityID() == mate.GetEntityID() {
                        seen = true;
                    }
                }
                if !seen {
                    ArrayPush(tracked, hidden);
                }
            }
        }
        let count: Int32 = 0;
        let names: String = "";
        let counted: array<EntityID>;
        for location in tracked {
            let npc: ref<ScriptedPuppet> = location.entity as ScriptedPuppet;
            if IsDefined(npc) && npc.GetEntityID() != last.GetEntityID() && !GRDetection.IsNeutralized(npc)
                && NPCPuppet.IsInCombat(npc)
                && Vector4.Distance(npc.GetWorldPosition(), player.GetWorldPosition()) < 40.0 {
                count += 1;
                ArrayPush(counted, npc.GetEntityID());
                names += " " + TDBID.ToStringDEBUG(npc.GetRecordID());
            }
        }
        // 2026-12-29 (Sixth Street, 12:54:32: ran as last one standing with #9008882 in combat about 14 m from V): V's
        // tracker doesn't know a mate V hasn't noticed yet, so look for them in the world (same query as CountPoliceNear).
        let query: TargetSearchQuery;
        query.testedSet = TargetingSet.Complete;
        query.searchFilter = TSF_NPC();
        query.maxDistance = 40.0;
        query.filterObjectByDistance = true;
        query.includeSecondaryTargets = false;
        query.ignoreInstigator = true;
        let parts: array<TS_TargetPartInfo>;
        GameInstance.GetTargetingSystem(this.GetGameInstance()).GetTargetParts(player, query, parts);
        for part in parts {
            let component: wref<TargetingComponent> = TS_TargetPartInfo.GetComponent(part);
            if IsDefined(component) {
                let near: ref<ScriptedPuppet> = component.GetEntity() as ScriptedPuppet;
                if IsDefined(near) && near.GetEntityID() != last.GetEntityID() && !GRDetection.HasId(counted, near.GetEntityID())
                    && !GRDetection.IsNeutralized(near) && Equals(GRDetection.GetGang(near), gang) && NPCPuppet.IsInCombat(near)
                    && Equals(GameObject.GetAttitudeTowards(near, player), EAIAttitude.AIA_Hostile)
                    && !this.IsRunningAway(near.GetEntityID()) {
                    count += 1;
                    ArrayPush(counted, near.GetEntityID());
                    names += " " + this.Tag(near.GetEntityID(), near.GetRecordID()) + " (V aun no lo ha visto)";
                }
            }
        }
        if count > 0 && !quiet {
            this.Debug("Amenazas que frenan la huida:" + names);
        }
        return count;
    }

    private func HasFled(id: EntityID) -> Bool {
        for fled in this.m_fledIds {
            if fled == id {
                return true;
            }
        }
        return false;
    }

    private func MarkFled(id: EntityID) {
        if this.HasFled(id) {
            return;
        }
        if ArraySize(this.m_fledIds) >= 64 {
            ArrayErase(this.m_fledIds, 0);
        }
        ArrayPush(this.m_fledIds, id);
    }

    // 2026-12-29 (RedFalcon: "can we also set the despawn timer to start after the calming"): crew leaving after an event
    // stays at least GRSpawner.GraceSeconds from when it calmed down, seen or not.
    private func InGrace(candidate: ref<GRCandidate>) -> Bool {
        return candidate.graceAt > 0.0 && this.Now() - candidate.graceAt < GRSpawner.GraceSeconds();
    }

    private func UnseenNeed(npc: ref<ScriptedPuppet>) -> Float {
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        return IsDefined(spawner) ? spawner.UnseenNeed(GetPlayer(this.GetGameInstance()), npc.GetWorldPosition()) : 5.0;
    }

    private func PlayerSees(npc: ref<ScriptedPuppet>) -> Bool {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        if !IsDefined(player) || !IsDefined(spawner) {
            return false;
        }
        // 2026-12-05 (RedFalcon: "is there no way to make 'seen' only be V's line of sight? We could potentially use a
        // similar function as car placement"): an open line alone counted a fleer behind V's back as seen, so in the
        // open he was never "out of sight". Now he must also be within 60 deg of where V faces (IsPostSeen, the
        // stronghold post check: same cone + static raycast).
        // 2026-12-06: camera direction + head/chest/knees (GRSpawner.IsBodySeen), see there.
        return spawner.IsBodySeen(player, npc.GetWorldPosition());
    }

    // limbLoss (was ignoreRaid): 2026-11-22, user's call - a disarmed/dismembered NPC should still try to flee even
    // during a raid (the alternative was cowering uselessly in place, which looked broken even though the
    // raid-wide no-flee rule is intentional for the ordinary last-man-standing case). Only the two
    // disarmed-flee call sites below pass true; CheckLastStanding and the HUD's cosmetic "can flee"
    // indicator keep the raid block as-is.
    // 2026-12-28 (RedFalcon: "separate the dismember flee from last one standing"): limbLoss also picks the setting, so
    // each kind of run has its own switch.
    public func GetFleeBlocker(npc: ref<ScriptedPuppet>, opt limbLoss: Bool) -> String {
        let gi: GameInstance = this.GetGameInstance();
        let settings: ref<GRSettings> = GRSettings.Get(gi);
        if !IsDefined(settings) || !settings.enabled || !(limbLoss ? settings.limbLossFlees : settings.lastManFlees) {
            return "disabled";
        }
        if !GRDetection.IsEligible(npc) || GRDetection.IsNeutralized(npc) {
            return "not eligible";
        }
        if this.IsNeededForActivity(npc) {
            return "unfinished activity";
        }
        let spawner: ref<GRSpawner> = GRSpawner.Get(gi);
        if !limbLoss && IsDefined(spawner) && spawner.IsRaidActive() {
            return "raid";
        }
        // 2026-12-01 (RedFalcon: "if i'm in my car and they arent in one, it should still count. Also if they are the
        // passenger in a car"): only an NPC at the wheel is blocked now. V's own car no longer matters, and a passenger
        // gets out first (MakeFleeMode). Still returns "vehicle" so CheckLastStanding re-checks on the next hit.
        if GRDetection.IsDrivingVehicle(gi, npc) {
            return "vehicle";
        }
        let ownSpawn: Bool = IsDefined(spawner) && spawner.IsOwnSpawn(npc.GetEntityID());
        if IsDefined(spawner) && (spawner.IsInScene() || (!ownSpawn && spawner.IsStoryQuestNearby())) {
            return "scene or story quest nearby";
        }
        return "";
    }

    private func RunPendingFlee() {
        if !this.m_hasPendingFlee {
            return;
        }
        this.m_hasPendingFlee = false;
        let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_pendingFlee) as ScriptedPuppet;
        if !IsDefined(npc) || GRDetection.IsNeutralized(npc) || this.GetHealthPercent(npc) <= 0.0 {
            return;
        }
        // 2026-12-05 (RedFalcon): CheckLastStanding checks legs during the hit, but a leg cut off by that same hit
        // only registers a moment later (a legless Sixth Street grunt got "ultimo en pie" and stuck nudges at 0 m).
        // Check again here, right before the flee starts.
        if GRDetection.HasDismemberedLeg(npc) {
            this.Debug("Huida cancelada: sin piernas, se deja en manos del mod de desmembramiento (" + this.Tag(npc.GetEntityID(), npc.GetRecordID()) + ")");
            return;
        }
        this.MakeFleeMode(npc, this.m_pendingFleeMode, StrLen(this.m_pendingFleeReason) > 0 ? this.m_pendingFleeReason : "ultimo en pie");
    }

    // Once a second: a maimed NPC that is no longer holding a real weapon gets the disarm flee check without
    // waiting for V's next hit. Dead, gone, or already fled/fleeing NPCs leave the list.
    private func CheckMaimedArmed() {
        let i: Int32 = ArraySize(this.m_maimedArmed) - 1;
        while i >= 0 {
            let id: EntityID = this.m_maimedArmed[i];
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as ScriptedPuppet;
            if !IsDefined(npc) || GRDetection.IsNeutralized(npc) || this.GetHealthPercent(npc) <= 0.0 || this.HasFled(id) || this.IsRunningAway(id) {
                ArrayErase(this.m_maimedArmed, i);
            } else {
                this.m_quietWeaponCheck = true;
                let armed: Bool = this.HasWeaponEquipped(npc);
                this.m_quietWeaponCheck = false;
                if !armed {
                    ArrayErase(this.m_maimedArmed, i);
                    this.Debug("Huida por desarme: solto el arma sin recibir golpe, se revisa la huida (" + this.Tag(id, npc.GetRecordID()) + ")");
                    this.RunDisarmedFlee(id);
                }
            }
            i -= 1;
        }
    }

    // 2026-12-29 (RedFalcon: "the one already injured isnt fighting"): Sixth Street nova woman #9008915 lost an arm and her
    // gun, was loaded back in with a save and stood in the fight unarmed. The checks above only start with a hit from V.
    // Once a second: a one-armed enemy fighting V with nothing usable in hand for 3 s runs like any other (the wait
    // leaves time to draw a pistol).
    private func CheckMaimedIdle() {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !this.IsEnabled() || !IsDefined(player) || !IsDefined(player.GetTargetTrackerComponent()) {
            return;
        }
        let threats: array<TrackedLocation> = player.GetTargetTrackerComponent().GetHostileThreats(false);
        for threat in threats {
            let npc: ref<ScriptedPuppet> = threat.entity as ScriptedPuppet;
            if this.IsMaimedAndIdle(npc, player) {
                let known: Bool = false;
                for listed in this.m_maimedIdle {
                    if listed.entityID == npc.GetEntityID() {
                        known = true;
                    }
                }
                if !known {
                    let entry: ref<GRDryFighter> = new GRDryFighter();
                    entry.entityID = npc.GetEntityID();
                    ArrayPush(this.m_maimedIdle, entry);
                }
            }
        }
        let i: Int32 = ArraySize(this.m_maimedIdle) - 1;
        while i >= 0 {
            let idle: ref<GRDryFighter> = this.m_maimedIdle[i];
            let fighter: ref<ScriptedPuppet> = this.FindPuppet(idle.entityID);
            if !this.IsMaimedAndIdle(fighter, player) {
                ArrayErase(this.m_maimedIdle, i);
            } else {
                idle.idle += 1.0;
                if idle.idle >= 3.0 {
                    // Tried again in 10 s if something blocks the run (story quest nearby, at the wheel...).
                    idle.idle = -7.0;
                    this.Debug("Huida por desarme: sin un brazo y sin arma en la pelea, se revisa la huida (" + this.Tag(idle.entityID, fighter.GetRecordID()) + ")");
                    this.RunDisarmedFlee(idle.entityID);
                }
            }
            i -= 1;
        }
    }

    private func IsMaimedAndIdle(npc: ref<ScriptedPuppet>, player: ref<PlayerPuppet>) -> Bool {
        if !IsDefined(npc) || !GRDetection.HasMissingArm(npc) || !GRDetection.IsEligible(npc) || GRDetection.IsNeutralized(npc)
            || GRDetection.HasDismemberedLeg(npc) || !NPCPuppet.IsInCombat(npc)
            || NotEquals(GameObject.GetAttitudeTowards(npc, player), EAIAttitude.AIA_Hostile) {
            return false;
        }
        let id: EntityID = npc.GetEntityID();
        if GRDetection.IsPlayerAlly(npc) || GRIntegrations.IsDDAlly(id) || this.HasFled(id) || this.IsRunningAway(id)
            || this.IsScared(id) || IsDefined(this.FindHiding(id)) {
            return false;
        }
        this.m_quietWeaponCheck = true;
        let armed: Bool = this.HasWeaponEquipped(npc);
        this.m_quietWeaponCheck = false;
        return !armed;
    }

    // 2026-12-29 (Sixth Street genericmelee_004: knocked out at 10:15:13, unloaded before combat ended, judged on his last
    // hit's 14.5% health and counted as escaped). Once a second, while he can still be checked.
    private func TrackDowned() {
        for candidate in this.m_candidates {
            this.NoteDowned(candidate);
        }
        for waiting in this.m_deferred {
            this.NoteDowned(waiting);
        }
    }

    private func NoteDowned(candidate: ref<GRCandidate>) {
        if !IsDefined(candidate) {
            return;
        }
        let npc: ref<ScriptedPuppet> = this.FindPuppet(candidate.entityID);
        if IsDefined(npc) {
            candidate.downed = GRDetection.IsNeutralized(npc);
        }
    }

    // 2026-12-29 (RedFalcon: "can we make it if they drop out of the fight like that, they flee as well?" / "the flee
    // shouldnt end in nemesis creation or promotion"): Combat Evolved's limited ammo leaves an enemy with empty hands, and
    // one who then drops out of the fight just stands there, hostile, until V attacks him. After 5 s of that he runs. One
    // still fighting (holding in cover, looking for a gun) is left to Combat Evolved. Same switch as the limb-loss run.
    private func CheckOutOfAmmo() {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !GRHasCombatEvolved() || !this.IsEnabled() || !IsDefined(player) {
            return;
        }
        for combatant in this.m_combatants {
            this.NoteOutOfAmmo(this.FindPuppet(combatant));
        }
        if IsDefined(player.GetTargetTrackerComponent()) {
            let threats: array<TrackedLocation> = player.GetTargetTrackerComponent().GetHostileThreats(false);
            for threat in threats {
                this.NoteOutOfAmmo(threat.entity as ScriptedPuppet);
            }
        }
        let i: Int32 = ArraySize(this.m_dry) - 1;
        while i >= 0 {
            if this.UpdateOutOfAmmo(this.m_dry[i], player) {
                ArrayErase(this.m_dry, i);
            }
            i -= 1;
        }
    }

    private func NoteOutOfAmmo(npc: ref<ScriptedPuppet>) {
        if !IsDefined(npc) || !GRCompat.IsOutOfAmmo(npc) || !GRDetection.IsEligible(npc) || GRDetection.IsNeutralized(npc)
            || GRDetection.IsPlayerAlly(npc) || GRIntegrations.IsDDAlly(npc.GetEntityID()) || this.HasFled(npc.GetEntityID()) {
            return;
        }
        for known in this.m_dry {
            if known.entityID == npc.GetEntityID() {
                return;
            }
        }
        let dry: ref<GRDryFighter> = new GRDryFighter();
        dry.entityID = npc.GetEntityID();
        ArrayPush(this.m_dry, dry);
    }

    // 2026-12-29 (RedFalcon: "if he saw a gun we should allow it unless the last man standing or lost limb rule applies").
    private func MayGoForGun(npc: ref<ScriptedPuppet>) -> Bool {
        return !GRDetection.HasMissingLimb(npc) && !this.LastStandingApplies(npc);
    }

    // The last-one-standing rule fits him right now: switched on, hurt enough, not in a raid, nobody else up.
    private func LastStandingApplies(npc: ref<ScriptedPuppet>) -> Bool {
        let settings: ref<GRSettings> = GRSettings.Get(this.GetGameInstance());
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        let id: EntityID = npc.GetEntityID();
        if !IsDefined(settings) || !settings.lastManFlees || (IsDefined(spawner) && spawner.IsRaidActive())
            || this.GetHealthPercent(npc) > GRIntegrations.GetFleePercent(settings.fleeHealthPercent) {
            return false;
        }
        for combatant in this.m_combatants {
            if combatant != id && !GRDetection.IsNeutralized(this.FindPuppet(combatant)) && !this.IsRunningAway(combatant) {
                return false;
            }
        }
        let crew: array<EntityID>;
        let skirmish: ref<GRWar> = GRWar.Get(this.GetGameInstance());
        if IsDefined(spawner) && spawner.IsRunningEncounterCrew(id) {
            crew = spawner.GetStandingCrew();
        } else if IsDefined(skirmish) && skirmish.IsWarCrew(id) {
            crew = skirmish.GetStandingAllies(id);
        }
        for member in crew {
            if member != id && !this.IsRunningAway(member) {
                return false;
            }
        }
        return this.CountOtherThreats(npc, true) == 0;
    }

    // Someone already running because he was out of ammo, whom Combat Evolved then sends to a gun: his run waits. Gun in
    // hand = back to the fight, as if he had never run; no gun, an arm lost or last one standing = he runs on.
    private func UpdateGunRuns() {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) {
            return;
        }
        let routes: ref<GRWalkRoutes> = GRWalkRoutes.Get(this.GetGameInstance());
        let i: Int32 = ArraySize(this.m_fleeing) - 1;
        while i >= 0 {
            let runner: ref<GRCandidate> = this.m_fleeing[i];
            let npc: ref<ScriptedPuppet> = this.FindPuppet(runner.entityID);
            if IsDefined(npc) && GRDetection.HasId(this.m_dryFledIds, runner.entityID) && !GRDetection.IsNeutralized(npc)
                && GRCompat.IsGoingForGun(npc) && this.MayGoForGun(npc) {
                ArrayErase(this.m_fleeing, i);
                ArrayErase(this.m_fleeStart, i);
                ArrayPush(this.m_gunRuns, runner);
                if IsDefined(routes) {
                    routes.Stop(runner.entityID);
                }
                if !runner.directed {
                    // Still in the panic, which ignores move orders.
                    let reactions: ref<ReactionManagerComponent> = npc.GetStimReactionComponent();
                    if IsDefined(reactions) {
                        reactions.GRStopFlee();
                    }
                    NPCPuppet.ChangeHighLevelState(npc, gamedataNPCHighLevelState.Relaxed);
                }
                this.Debug("Huida en pausa: va a por un arma (" + this.TagCandidate(runner) + ")");
            }
            i -= 1;
        }
        i = ArraySize(this.m_gunRuns) - 1;
        while i >= 0 {
            if this.UpdateGunRun(this.m_gunRuns[i], player) {
                ArrayErase(this.m_gunRuns, i);
            }
            i -= 1;
        }
    }

    // True = no longer on his way to a gun.
    private func UpdateGunRun(runner: ref<GRCandidate>, player: ref<PlayerPuppet>) -> Bool {
        let id: EntityID = runner.entityID;
        let npc: ref<ScriptedPuppet> = this.FindPuppet(id);
        if !IsDefined(npc) {
            runner.fleeing = false;
            if !runner.ddSpawn {
                this.ForgetUnloaded(runner);
                this.PromoteGone(runner);
            }
            return true;
        }
        if GRDetection.IsNeutralized(npc) {
            runner.fleeing = false;
            return true;
        }
        if !GRCompat.IsOutOfAmmo(npc) {
            ArrayRemove(this.m_dryFledIds, id);
            ArrayRemove(this.m_fledIds, id);
            runner.fled = false;
            let index: Int32 = this.FindCandidate(id);
            if index >= 0 {
                this.m_candidates[index].fled = false;
                this.m_candidates[index].fleeing = false;
            }
            let senses: ref<SenseComponent> = npc.GetSensesComponent();
            if IsDefined(senses) {
                senses.Toggle(true);
                senses.SetDetectionMultiplier(player.GetEntityID(), 1.0);
            }
            this.StopFlee(npc, runner, "cogio un arma, vuelve a pelear");
            return true;
        }
        if GRCompat.IsGoingForGun(npc) && this.MayGoForGun(npc) {
            return false;
        }
        let puppet: ref<NPCPuppet> = npc as NPCPuppet;
        let ai: ref<AIHumanComponent> = IsDefined(puppet) ? puppet.GetAIControllerComponent() : null;
        if IsDefined(ai) {
            ai.CancelOrInterruptCommand(n"AIMoveToCommand", true, false);
        }
        runner.directed = false;
        runner.nativeFlee = true;
        runner.unseen = 0.0;
        ArrayPush(this.m_fleeing, runner);
        ArrayPush(this.m_fleeStart, this.Now());
        this.Debug("Huida: se queda sin arma, sigue huyendo (" + this.TagCandidate(runner) + ")");
        this.DirectFlee(npc, runner, player);
        return true;
    }

    // True = stop watching him.
    private func UpdateOutOfAmmo(dry: ref<GRDryFighter>, player: ref<PlayerPuppet>) -> Bool {
        let id: EntityID = dry.entityID;
        let npc: ref<ScriptedPuppet> = this.FindPuppet(id);
        if !IsDefined(npc) || GRDetection.IsNeutralized(npc) || !GRCompat.IsOutOfAmmo(npc) || this.HasFled(id)
            || this.IsRunningAway(id) || IsDefined(this.FindHiding(id)) {
            return true;
        }
        let tracked: TrackedLocation;
        dry.knowsV = dry.knowsV || TargetTrackingExtension.GetTrackedLocation(npc, player, tracked);
        this.m_quietWeaponCheck = true;
        let armed: Bool = this.HasWeaponEquipped(npc);
        this.m_quietWeaponCheck = false;
        let fighting: Bool = GRCompat.InItsFight(npc);
        let hostile: Bool = Equals(GameObject.GetAttitudeTowards(npc, player), EAIAttitude.AIA_Hostile);
        let state: String = "estado " + EnumValueToString("gamedataNPCHighLevelState", Cast<Int64>(EnumInt(npc.GetHighLevelStateFromBlackboard())))
            + ", con arma " + (armed ? "si" : "no") + ", en la pelea " + (fighting ? "si" : "no")
            + ", hostil " + (hostile ? "si" : "no") + ", sabe de V " + (dry.knowsV ? "si" : "no");
        if NotEquals(state, dry.lastState) {
            dry.lastState = state;
            this.Debug("Sin municion (Combat Evolved): " + this.Tag(id, npc.GetRecordID()) + " " + state);
        }
        let position: Vector4 = npc.GetWorldPosition();
        let moved: Float = Vector4.Distance(position, dry.position);
        dry.position = position;
        if armed || !hostile || !dry.knowsV || this.IsScared(id) || GRDetection.HasDismemberedLeg(npc) {
            dry.idle = 0.0;
            dry.still = 0.0;
            return false;
        }
        // 2026-12-29 (Sixth Street #12197390 stood unarmed for 40 s): Combat Evolved has him "hold in cover" while a mate still
        // fights, so he stays in Combat. 10 s without moving, and no gun he is being sent to = he runs too.
        if fighting {
            dry.idle = 0.0;
            dry.still = moved < 1.0 && GRCompat.WaitsUnarmed(npc) ? dry.still + 1.0 : 0.0;
            if dry.still < 10.0 || GRCompat.IsGoingForGun(npc) {
                return false;
            }
        } else {
            dry.still = 0.0;
        }
        if !fighting && this.MayGoForGun(npc) {
            if GRCompat.IsGoingForGun(npc) {
                dry.idle = 0.0;
                return false;
            }
            if GRCompat.SendForGun(npc) {
                dry.idle = 0.0;
                this.Debug("Sin municion: hay un arma a su alcance, va a por ella (" + this.Tag(id, npc.GetRecordID()) + ")");
                return false;
            }
        }
        if !fighting {
            dry.idle += 1.0;
            if dry.idle < 5.0 {
                return false;
            }
        }
        let blocker: String = this.GetFleeBlocker(npc, true);
        if StrLen(blocker) > 0 {
            if dry.idle < 6.0 && dry.still < 11.0 {
                this.Debug("Huida sin municion cancelada: " + blocker + " (" + this.Tag(id, npc.GetRecordID()) + ")");
            }
            return false;
        }
        if fighting {
            this.Debug("Sin municion: 10 s parado y sin arma en plena pelea, huye (" + this.Tag(id, npc.GetRecordID()) + ")");
        }
        this.MakeFlee(npc, "sin municion");
        return true;
    }

    public static func IsDrivingVehicle(gi: GameInstance, npc: ref<GameObject>) -> Bool {
        let car: ref<VehicleObject> = GetMountedVehicle(npc);
        if !IsDefined(car) {
            return false;
        }
        let driver: ref<GameObject> = VehicleComponent.GetDriverMounted(gi, car.GetEntityID());
        return IsDefined(driver) && driver.GetEntityID() == npc.GetEntityID();
    }

    private func Now() -> Float {
        return EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance()));
    }

    // Raid survivors with no car: sprint off along the sidewalks like a directed fleer, without the panic. `target` zero
    // = the usual flee target (own stronghold unless past V, else the nearest one, else away from V).
    public func StartCalmRetreat(npc: ref<ScriptedPuppet>, target: Vector4, how: String) {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(npc) || !IsDefined(player) || this.IsRunningAway(npc.GetEntityID()) {
            return;
        }
        let candidate: ref<GRCandidate> = this.UpsertCandidate(npc);
        candidate.fleeing = true;
        candidate.calmRetreat = true;
        candidate.graceAt = this.Now();
        candidate.fleeOrigin = npc.GetWorldPosition();
        candidate.unseen = 0.0;
        candidate.discovered = false;
        candidate.nativeFlee = true;
        candidate.fleeTarget = target;
        candidate.fleeHow = how;
        ArrayPush(this.m_fleeing, candidate);
        ArrayPush(this.m_fleeStart, this.Now());
        this.DirectFlee(npc, candidate, player);
    }

    // V hit his side on the way home (GRSpawner.TurnLeavers). True = he was on a calm retreat, now over.
    public func EndCalmRetreat(id: EntityID) -> Bool {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        let npc: ref<ScriptedPuppet> = this.FindPuppet(id);
        let i: Int32 = 0;
        while i < ArraySize(this.m_fleeing) {
            let runner: ref<GRCandidate> = this.m_fleeing[i];
            if runner.entityID == id && runner.calmRetreat {
                if !IsDefined(npc) || !IsDefined(player) {
                    return false;
                }
                ArrayErase(this.m_fleeing, i);
                ArrayErase(this.m_fleeStart, i);
                let index: Int32 = this.FindCandidate(id);
                if index >= 0 {
                    this.m_candidates[index].calmRetreat = false;
                    this.m_candidates[index].fleeing = false;
                }
                runner.calmRetreat = false;
                runner.directed = false;
                let routes: ref<GRWalkRoutes> = GRWalkRoutes.Get(this.GetGameInstance());
                if IsDefined(routes) {
                    routes.Stop(id);
                }
                let puppet: ref<NPCPuppet> = npc as NPCPuppet;
                if IsDefined(puppet) && IsDefined(puppet.GetAIControllerComponent()) {
                    puppet.GetAIControllerComponent().CancelOrInterruptCommand(n"AIMoveToCommand", true, false);
                }
                let senses: ref<SenseComponent> = npc.GetSensesComponent();
                if IsDefined(senses) {
                    senses.Toggle(true);
                    senses.SetDetectionMultiplier(player.GetEntityID(), 1.0);
                }
                this.StopFlee(npc, runner, "V ataco a su bando de vuelta a casa");
                return true;
            }
            i += 1;
        }
        return false;
    }

    private func MakeFlee(npc: ref<ScriptedPuppet>, reason: String) {
        this.MakeFleeMode(npc, -1, reason);
    }

    private func MakeFleeMode(npc: ref<ScriptedPuppet>, forcedMode: Int32, reason: String) {
        if !IsDefined(npc) || !npc.IsAttached() {
            return;
        }
        GRCompat.LeaveAlone(npc, this.Now());
        let gi: GameInstance = this.GetGameInstance();
        // 2026-12-28: a limb-loss run doesn't use up the fight's one last-standing run.
        // Nor does one who is out of ammo (2026-12-29).
        let outOfAmmo: Bool = Equals(reason, "sin municion");
        let limbLoss: Bool = outOfAmmo || Equals(reason, "desarmado y mutilado");
        if VehicleComponent.IsMountedToVehicle(gi, npc) {
            // A passenger gets out first, then flees 2.5 s later (one try - if still seated then, give up). A driver never
            // gets here (GetFleeBlocker).
            if GRDetection.IsDrivingVehicle(gi, npc) || this.m_fleeUnmountID == npc.GetEntityID() {
                this.Debug("Huida cancelada: sigue en el vehiculo (" + reason + ")");
                return;
            }
            let mf: ref<IMountingFacility> = GameInstance.GetMountingFacility(gi);
            let info: MountingInfo = mf.GetMountingInfoSingleWithObjects(npc);
            let data: ref<MountEventData> = new MountEventData();
            data.slotName = info.slotId.id;
            data.mountParentEntityId = info.parentId;
            data.isInstant = false;
            data.ignoreHLS = true;
            let unmount: ref<AIUnmountCommand> = new AIUnmountCommand();
            unmount.mountData = data;
            npc.GetAIControllerComponent().SendCommand(unmount);
            this.m_fleeUnmountID = npc.GetEntityID();
            this.m_someoneFled = this.m_someoneFled || !limbLoss;
            this.m_pendingFlee = npc.GetEntityID();
            this.m_pendingFleeMode = forcedMode;
            this.m_pendingFleeReason = reason;
            this.m_hasPendingFlee = true;
            GRDetectionCall.SendDelayed(gi, GRDetectionCall.RunFlee(), npc.GetEntityID(), 2.5);
            this.Debug("Huida: pasajero se baja del vehiculo primero (" + reason + ")");
            return;
        }
        this.m_someoneFled = this.m_someoneFled || !limbLoss;
        if outOfAmmo {
            this.MarkDryFled(npc.GetEntityID());
        }
        let candidate: ref<GRCandidate> = this.UpsertCandidate(npc);
        candidate.fleeing = true;
        candidate.fled = true;
        candidate.fleeOrigin = npc.GetWorldPosition();
        candidate.unseen = 0.0;
        candidate.discovered = false;
        candidate.nativeFlee = false;
        this.MarkFled(candidate.entityID);
        ArrayPush(this.m_fleeing, candidate);
        ArrayPush(this.m_fleeStart, this.Now());

        let puppet: ref<NPCPuppet> = npc as NPCPuppet;
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        let ownSpawn: Bool = this.IsOwnSpawn(npc.GetEntityID());
        let mode: Int32 = forcedMode >= 0 ? forcedMode : this.m_fleeMode;
        if forcedMode < 0 && !ownSpawn && (mode == 1 || mode == 2 || mode == 4) {
            mode = 6;
        }
        if IsDefined(puppet) && IsDefined(player) && IsDefined(puppet.GetAttitudeAgent()) && IsDefined(puppet.GetAIControllerComponent()) {
            this.ApplyFleeMode(puppet, player, mode);
            if mode == 7 {
                let reactions: ref<ReactionManagerComponent> = puppet.GetStimReactionComponent();
                candidate.nativeFlee = IsDefined(reactions) && reactions.GRForceFlee(player);
                candidate.nativeFleePulse = 0.0;
                this.Debug("Huida nativa (modo H): " + (candidate.nativeFlee ? "reaccion Flee pedida" : "sin componente de reacciones, se usa el flash"));
            }
        }
        // 2026-12-01 (RedFalcon: "Keep the boss health bar"): a fleeing Nemesis keeps the boss bar now that they run
        // for a while instead of vanishing; Vanish() still clears it when they're actually gone. (No map markers exist
        // any more - HideMarkers used to remove those too.)
        if !candidate.nativeFlee {
            if IsDefined(player) {
                let blind: TweakDBID = GRBlindEffect();
                StatusEffectHelper.ApplyStatusEffect(player, blind);
                GRDetectionCall.SendDelayed(this.GetGameInstance(), GRDetectionCall.Unblind(), player.GetEntityID(), 2.0);
                this.Debug("Flash: " + TDBID.ToStringDEBUG(blind));
            }
            GRDetectionCall.SendDelayed(this.GetGameInstance(), GRDetectionCall.Vanish(), npc.GetEntityID(), 0.6);
        }

        GameObject.PlayVoiceOver(npc, n"fear_run", n"Scripts:GangRetaliation");
        this.SayFleeLine(npc, candidate.gang);
        this.Debug("Huye (" + reason + ", modo " + IntToString(mode) + "): " + this.TagCandidate(candidate) + " vida " + FloatToString(candidate.health) + "%");
    }

    private func ApplyFleeMode(puppet: ref<NPCPuppet>, player: ref<PlayerPuppet>, mode: Int32) {
        if mode == 7 {
            puppet.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Neutral);
            // Confirmed in game 2026-11-26: Neutral attitude + requesting the native Flee reaction isn't
            // enough on its own - the NPC can still be flagged IsInCombat() underneath (separate from both
            // attitude and the Fear high-level state below), and a still-combat-engaged NPC's behavior tree
            // can keep tactically repositioning/closing distance instead of actually retreating, which looks
            // exactly like "following" rather than fleeing. MemoryWipeExitCombat is CDPR's own native way to
            // force a clean combat disengage (same effect the game applies for V's Optical Camo exit-combat,
            // see player.swift - its tag handling in NPCPuppet.swift also clears the target tracker's threat
            // list), so apply it here before requesting the Flee reaction rather than leaving combat
            // engagement to resolve on its own.
            StatusEffectHelper.ApplyStatusEffect(puppet, t"BaseStatusEffect.MemoryWipeExitCombat");
            // Native flee only triggers a one-shot stim reaction - explicitly asserting Fear here too
            // (reinforced every tick in UpdateFleeing) keeps the NPC flagged as fleeing instead of
            // falling back to ambient wander behavior once the reaction runs its course.
            NPCPuppet.ChangeHighLevelState(puppet, gamedataNPCHighLevelState.Fear);
            return;
        }
        if mode == 3 || mode == 4 {
            let tracker: ref<TargetTrackerComponent> = puppet.GetTargetTrackerComponent();
            if IsDefined(tracker) {
                tracker.ClearThreats();
            }
            if mode == 3 {
                NPCPuppet.ChangeHighLevelState(puppet, gamedataNPCHighLevelState.Alerted);
            }
        }
        if mode == 5 {
            GameInstance.GetStatsSystem(this.GetGameInstance()).AddModifier(Cast<StatsObjectID>(puppet.GetEntityID()),
                RPGManager.CreateStatModifier(gamedataStatType.CanRetreat, gameStatModifierType.Additive, 1.0));
            return;
        }
        if mode == 6 {
            StimBroadcasterComponent.SendStimDirectly(player, gamedataStimType.Terror, puppet);
        }
        if mode != 1 {
            puppet.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Neutral);
            GRMoveTo(puppet, GRAwayFrom(puppet, player, 60.0), moveMovementType.Sprint, 2.0);
        }
        if mode == 1 || mode == 2 || mode == 4 {
            NPCPuppet.ChangeHighLevelState(puppet, gamedataNPCHighLevelState.Fear);
        }
    }

    private func IsOwnSpawn(id: EntityID) -> Bool {
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        return IsDefined(spawner) && spawner.IsOwnSpawn(id);
    }

    private func StopFlee(npc: ref<ScriptedPuppet>, candidate: ref<GRCandidate>, reason: String) {
        candidate.fleeing = false;
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) || !IsDefined(npc.GetAttitudeAgent()) || !IsDefined(player.GetAttitudeAgent()) {
            return;
        }
        if candidate.nativeFlee {
            candidate.nativeFlee = false;
            let reactions: ref<ReactionManagerComponent> = npc.GetStimReactionComponent();
            if IsDefined(reactions) {
                reactions.GRStopFlee();
            }
        }
        npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
        StimBroadcasterComponent.SendStimDirectly(player, gamedataStimType.CombatHit, npc);
        this.Debug("Huida cortada: " + reason + " (" + this.TagCandidate(candidate) + ")");
    }

    private func Hide(npc: ref<ScriptedPuppet>, candidate: ref<GRCandidate>) {
        candidate.graceAt = 0.0;
        candidate.fleeing = false;
        candidate.unseen = 0.0;
        let puppet: ref<NPCPuppet> = npc as NPCPuppet;
        if IsDefined(puppet) && !candidate.nativeFlee {
            GRMoveTo(puppet, npc.GetWorldPosition(), moveMovementType.Walk, 1.0);
        }
        ArrayPush(this.m_hiding, candidate);
        // 2026-11-24: used to promote immediately right here whenever combat had already ended by this
        // point - but that could fire "fled" while V was still looking straight at them. Let the normal
        // unseen-time tracking in UpdateHiding()/VanishHiding() decide when they're actually gone,
        // combat active or not.
        this.UpsertCandidate(npc);
        this.Debug("Se esconde: " + this.TagCandidate(candidate) + " a " + FloatToString(this.DistanceToPlayer(npc)) + " m de V");
    }

    private func DistanceToPlayer(npc: ref<ScriptedPuppet>) -> Float {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        return IsDefined(player) ? Vector4.Distance(npc.GetWorldPosition(), player.GetWorldPosition()) : 0.0;
    }

    private func UpdateHiding() {
        let i: Int32 = ArraySize(this.m_hiding) - 1;
        while i >= 0 {
            let candidate: ref<GRCandidate> = this.m_hiding[i];
            let npc: ref<ScriptedPuppet> = this.FindPuppet(candidate.entityID);
            let done: Bool = false;
            if !IsDefined(npc) {
                if !candidate.ddSpawn {
                    this.ForgetUnloaded(candidate);
                    this.PromoteGone(candidate);
                }
                done = true;
            } else {
                if GRDetection.IsNeutralized(npc) {
                    this.Debug("Escondido abandonado: neutralizado por otra via (" + this.TagCandidate(candidate) + ")");
                    done = true;
                } else {
                    if candidate.discovered {
                        // 2026-11-22: StopFlee() unconditionally turns the NPC hostile again regardless of
                        // whether they can actually fight - reported in game as a disarmed, limb-missing
                        // NPC getting spotted while hiding, walking back into combat, and "couldn't do
                        // anything." If they're still disarmed and missing a limb, let them keep trying to
                        // hide/flee instead of forcing a pointless re-engagement.
                        if GRDetection.HasMissingLimb(npc) && !this.HasWeaponEquipped(npc) {
                            candidate.discovered = false;
                            this.Debug("Escondido encontrado pero desarmado y mutilado: sigue escondiendose en vez de volver al combate (" + this.TagCandidate(candidate) + ")");
                        } else {
                            this.StopFlee(npc, candidate, "V encontro al escondido");
                            done = true;
                        }
                    } else {
                        if this.WasPromoted(candidate.entityID) && this.DistanceToPlayer(npc) > 100.0 {
                            done = true;
                        } else if this.RidesOff(npc) {
                            candidate.unseen = 0.0;
                        } else if !this.UpdateReengaged(npc, candidate) && !this.IsBoardingCar(npc) {
                            // 2026-12-01 (RedFalcon: "As long as they have both legs we could have them limp away"): an
                            // own-spawn survivor with both legs walks away from V (re-ordered every 8 s) and goes by the
                            // flee rules - gone once unseen 5 s past 40 m, or past 200 m. A leg-dismembered one stays put
                            // (Relentless Live Dismemberment handles them) and keeps the old 3 s unseen vanish.
                            // 2026-12-05 (RedFalcon): game spawns too, now that Dispose() can remove them (RemoveEscaped).
                            let walker: Bool = !GRDetection.HasDismemberedLeg(npc);
                            let distance: Float = this.DistanceToPlayer(npc);
                            if walker && !VehicleComponent.IsMountedToVehicle(this.GetGameInstance(), npc) {
                                candidate.walkPulse -= 1.0;
                                if candidate.walkPulse <= 0.0 {
                                    candidate.walkPulse = 8.0;
                                    candidate.walkedOff = true;
                                    this.WalkAway(npc, candidate.grudge);
                                }
                            }
                            if this.PlayerSees(npc) {
                                candidate.unseen = 0.0;
                            } else {
                                candidate.unseen += 1.0;
                            }
                            // 2026-12-05 (RedFalcon: "let's use the same 40m distance"): a non-walker also needs 40 m+, now that
                            // "unseen" includes V just turning away (PlayerSees view cone).
                            let gone: Bool = walker
                                ? ((candidate.unseen >= this.UnseenNeed(npc) && distance > 40.0 && !this.InGrace(candidate)) || distance > 200.0)
                                : (candidate.unseen >= this.UnseenNeed(npc) && distance > 40.0 && (distance > 200.0 || !this.InGrace(candidate)));
                            if gone {
                                if this.VanishHiding(npc, candidate) {
                                    done = true;
                                } else {
                                    candidate.unseen = 0.0;
                                }
                            }
                        }
                    }
                }
            }
            if done {
                ArrayErase(this.m_hiding, i);
            }
            i -= 1;
        }
    }

    // 2026-12-24 (RedFalcon): a survivor walking off who turns hostile again (Street Sense: he works out who V is) fights:
    // no more calming, no removal. Only being aware of V doesn't count, or V could never slip away. Once he has been out of
    // combat without seeing V for 10 s he walks off again, still tracked, so the usual ending comes then. True while fighting.
    private func IsBoardingCar(npc: ref<ScriptedPuppet>) -> Bool {
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        return IsDefined(spawner) && spawner.IsBoarding(npc.GetEntityID());
    }

    // Sitting in the crew's car: neutral so the car leaves, and nothing else to do until V loses sight of him.
    private func RidesOff(npc: ref<ScriptedPuppet>) -> Bool {
        if !VehicleComponent.IsMountedToVehicle(this.GetGameInstance(), npc) {
            return false;
        }
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if IsDefined(player) && IsDefined(npc.GetAttitudeAgent()) && IsDefined(player.GetAttitudeAgent())
            && Equals(GameObject.GetAttitudeBetween(npc, player), EAIAttitude.AIA_Hostile) {
            npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Neutral);
        }
        return this.IsBoardingCar(npc) || this.PlayerSees(npc) || this.DistanceToPlayer(npc) <= 40.0;
    }

    private func UpdateReengaged(npc: ref<ScriptedPuppet>, candidate: ref<GRCandidate>) -> Bool {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !candidate.walkedOff || !IsDefined(player) {
            return false;
        }
        let aware: Bool = GRDetection.IsAwareOfPlayer(npc, player);
        if !candidate.reengaged {
            let hostile: Bool = IsDefined(npc.GetAttitudeAgent()) && IsDefined(player.GetAttitudeAgent())
                && Equals(GameObject.GetAttitudeBetween(npc, player), EAIAttitude.AIA_Hostile);
            // One who walks off hostile is hostile anyway: only the game's own detection (combat) counts.
            if !hostile || !((aware && !candidate.grudge) || NPCPuppet.IsInCombat(npc))
                || (GRDetection.HasMissingLimb(npc) && !this.HasWeaponEquipped(npc)) {
                return false;
            }
            // 2026-12-29: combat alone isn't enough, it can be someone else's fight. He must see V or have been hit by V.
            let gs: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
            if candidate.grudge && IsDefined(gs) && !(aware && gs.HasLineOfSight(player, npc.GetWorldPosition())) && !gs.HitByVLately(candidate.entityID) {
                return false;
            }
            candidate.reengaged = true;
            candidate.grudgeUnseen = 0.0;
            candidate.lostTime = 0.0;
            candidate.unseen = 0.0;
            if IsDefined(gs) {
                gs.RestartLeftClock(candidate.entityID);
                gs.StopRunHome(candidate.entityID);
            }
            // Cancels the walk-away order, or he would keep walking.
            let puppet: ref<NPCPuppet> = npc as NPCPuppet;
            if IsDefined(gs) && gs.IsBoarding(candidate.entityID) {
                gs.StopBoarding(npc);
            }
            if IsDefined(puppet) {
                GRMoveTo(puppet, npc.GetWorldPosition(), moveMovementType.Walk, 1.0);
            }
            this.Debug("Superviviente reconoce a V y vuelve a pelear: " + this.TagCandidate(candidate) + " a "
                + FloatToStringPrec(this.DistanceToPlayer(npc), 0) + " m de V");
            return true;
        }
        // The game can keep him in combat with V long gone: 60 s without seeing V calms him, as in GRSpawner.TickGrudge.
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        candidate.grudgeUnseen = aware && IsDefined(spawner) && spawner.HasLineOfSight(player, npc.GetWorldPosition()) ? 0.0 : candidate.grudgeUnseen + 1.0;
        if candidate.grudge && candidate.grudgeUnseen >= GRSpawner.HideSeconds() {
            if NPCPuppet.IsInCombat(npc) {
                StatusEffectHelper.ApplyStatusEffect(npc, t"BaseStatusEffect.MemoryWipeExitCombat");
            }
            if IsDefined(npc.GetTargetTrackerComponent()) {
                npc.GetTargetTrackerComponent().ClearThreats();
            }
            NPCPuppet.ChangeHighLevelState(npc, gamedataNPCHighLevelState.Relaxed);
            candidate.lostTime = 10.0;
        } else if aware || NPCPuppet.IsInCombat(npc) {
            candidate.lostTime = 0.0;
            return true;
        }
        candidate.lostTime += 1.0;
        if candidate.lostTime < 10.0 {
            return true;
        }
        candidate.reengaged = false;
        candidate.unseen = 0.0;
        candidate.graceAt = this.Now();
        candidate.walkPulse = 0.0;
        let toCar: Bool = IsDefined(spawner) && this.MayBoard(candidate.entityID) && spawner.BoardOwnCar(npc);
        this.Debug("Superviviente pierde a V y se retira otra vez" + (toCar ? " (a su auto): " : ": ") + this.TagCandidate(candidate));
        return false;
    }

    // True = he is one of the survivors walking off (m_hiding), from now on hostile to V.
    // Only walking off after an ambush, not fleeing: he may go back to the crew's car (GRSpawner.BoardAmbushCar).
    public func MayBoard(id: EntityID) -> Bool {
        let c: ref<GRCandidate> = this.FindHiding(id);
        return IsDefined(c) && !c.nativeFlee && !c.fleeing && !this.IsScared(id) && !GRDetection.HasMissingLimb(this.FindPuppet(id));
    }

    // Counts as walked off, so noticing V on the way to the car starts the fight again (UpdateReengaged).
    public func NoteBoarding(id: EntityID) {
        let c: ref<GRCandidate> = this.FindHiding(id);
        if IsDefined(c) {
            c.walkedOff = true;
            c.walkPulse = 0.0;
            c.unseen = 0.0;
        }
    }

    public func KeepGrudge(id: EntityID) -> Bool {
        let candidate: ref<GRCandidate> = this.FindHiding(id);
        if !IsDefined(candidate) {
            return false;
        }
        candidate.grudge = true;
        return true;
    }

    private func WalkAway(npc: ref<ScriptedPuppet>, grudge: Bool) {
        let puppet: ref<NPCPuppet> = npc as NPCPuppet;
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(puppet) || !IsDefined(player) {
            return;
        }
        // Crew that came by car and has to leave on foot runs home. 2026-12-29 (Irina Kiselyov #685, RedFalcon: "irina didnt run
        // at all"): the plain run order below doesn't calm him first and nothing checks that he moves.
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        let runsHome: Bool = IsDefined(spawner) && spawner.RunsOffOnFoot(npc.GetEntityID());
        if runsHome {
            spawner.KeepRunningHome(npc);
        }
        if IsDefined(npc.GetAttitudeAgent()) && IsDefined(player.GetAttitudeAgent())
            && NotEquals(GameObject.GetAttitudeBetween(npc, player), EAIAttitude.AIA_Friendly) {
            // Unarmed with an arm gone he can't fight: neutral.
            let hostile: Bool = grudge && !(GRDetection.HasMissingLimb(npc) && !this.HasWeaponEquipped(npc));
            npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), hostile ? EAIAttitude.AIA_Hostile : EAIAttitude.AIA_Neutral);
        }
        if !runsHome {
            GRMoveTo(puppet, GRAwayFrom(npc, player, 60.0), moveMovementType.Walk, 2.0);
        }
    }

    private func VanishHiding(npc: ref<ScriptedPuppet>, candidate: ref<GRCandidate>) -> Bool {
        let ownSpawn: Bool = this.IsOwnSpawn(candidate.entityID);
        if !this.RemoveEscaped(npc, candidate) {
            return false;
        }
        this.PromoteGone(candidate);
        this.Debug("Superviviente se retira (fuera de vista o lejos, " + (ownSpawn ? "spawn propio" : "NPC del juego, Dispose") + "): " + this.TagCandidate(candidate));
        return true;
    }

    public func IsFleeing(id: EntityID) -> Bool {
        for candidate in this.m_fleeing {
            if candidate.entityID == id {
                return true;
            }
        }
        return false;
    }

    public func IsRunningAway(id: EntityID) -> Bool {
        if IsDefined(this.FindHiding(id)) {
            return true;
        }
        for candidate in this.m_fleeing {
            if candidate.entityID == id {
                return true;
            }
        }
        return this.IsScared(id);
    }

    // 2026-12-29 (convoy war #653 vs #672: a one-armed Scavenger who ran was sent back at V for 50 s): the passes that keep a
    // fight going must leave these alone. Runs = anyone running, GR's or Combat Evolved's; RunsForGood = GR's only.
    public static func Runs(gi: GameInstance, id: EntityID) -> Bool {
        let det: ref<GRDetection> = GRDetection.Get(gi);
        return IsDefined(det) && det.IsRunningAway(id);
    }

    public static func RunsForGood(gi: GameInstance, id: EntityID) -> Bool {
        let det: ref<GRDetection> = GRDetection.Get(gi);
        return IsDefined(det) && det.IsRunningAway(id) && !det.IsScared(id);
    }

    public func IsScared(id: EntityID) -> Bool {
        for candidate in this.m_scared {
            if candidate.entityID == id {
                return true;
            }
        }
        return false;
    }

    // Ran because he was out of ammo: getting away makes no Nemesis (PromoteGone).
    private func MarkDryFled(id: EntityID) {
        ArrayRemove(this.m_dryFledIds, id);
        if ArraySize(this.m_dryFledIds) >= 64 {
            ArrayErase(this.m_dryFledIds, 0);
        }
        ArrayPush(this.m_dryFledIds, id);
    }

    // Combat Evolved put this fighter in Fear (Compat.reds). One of our own fleers is already tracked.
    private func NoteScared(id: EntityID) {
        let npc: ref<ScriptedPuppet> = this.FindPuppet(id);
        // Combat Evolved deletes its runners itself (60 m, off screen), so an activity's enemy has to stop running.
        if this.IsEnabled() && GRDetection.IsEligible(npc) && !GRDetection.IsNeutralized(npc) && !GRDetection.IsPlayerAlly(npc)
            && this.IsNeededForActivity(npc) {
            this.Debug("Actividad: Combat Evolved asusta a " + this.Tag(id, npc.GetRecordID()) + ", vuelve a pelear");
            GRCompat.NeverPanic(npc);
            return;
        }
        if !this.IsEnabled() || !GRDetection.IsEligible(npc) || GRDetection.IsNeutralized(npc) || GRDetection.IsPlayerAlly(npc)
            || this.IsRunningAway(id) || this.WasPromoted(id)
            || !Equals(npc.GetHighLevelStateFromBlackboard(), gamedataNPCHighLevelState.Fear) {
            return;
        }
        let candidate: ref<GRCandidate> = this.UpsertCandidate(npc);
        candidate.scaredCombat = 0.0;
        candidate.scaredIdle = 0.0;
        candidate.unseen = 0.0;
        candidate.scaredFrom = npc.GetWorldPosition();
        ArrayPush(this.m_scared, candidate);
        // 2026-12-29 (Darla Abbott #688 and Troy Pruitt #689 ran because they were alone and out of ammo; RedFalcon: "the flee
        // shouldnt end in nemesis creation or promotion").
        let outOfAmmo: Bool = GRCompat.PanicsOutOfAmmo(npc);
        if outOfAmmo {
            this.MarkDryFled(id);
        } else {
            ArrayRemove(this.m_dryFledIds, id);
        }
        this.Debug("Combat Evolved asusta a " + this.TagCandidate(candidate) + " (vida " + FloatToStringPrec(candidate.health, 0) + "%, a "
            + FloatToStringPrec(this.DistanceToPlayer(npc), 0) + " m de V): se vigila por si escapa" + (outOfAmmo ? " (sin municion: no sera Nemesis)" : ""));
    }

    private func UpdateScared() {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) {
            return;
        }
        let i: Int32 = ArraySize(this.m_scared) - 1;
        while i >= 0 {
            let candidate: ref<GRCandidate> = this.m_scared[i];
            let npc: ref<ScriptedPuppet> = this.FindPuppet(candidate.entityID);
            let distance: Float = Vector4.Distance(IsDefined(npc) ? npc.GetWorldPosition() : candidate.position, player.GetWorldPosition());
            let done: Bool = false;
            if !IsDefined(npc) {
                // Removed by Combat Evolved (60 m, off screen) or unloaded by the game.
                if distance >= 40.0 {
                    this.ScaredGone(null, candidate, "ya no esta en el mundo", distance);
                } else {
                    this.Debug("Asustado desaparece a " + FloatToStringPrec(distance, 0) + " m de V, no cuenta como huida: " + this.TagCandidate(candidate));
                }
                done = true;
            } else if GRDetection.IsNeutralized(npc) {
                this.Debug("Asustado neutralizado: " + this.TagCandidate(candidate));
                done = true;
            } else {
                // Combat Evolved's runners sprint in the Combat state (seen in its log), so the state alone can't tell a run from
                // a return to the fight: moving away from V since the last tick is still running.
                let step: Vector4 = npc.GetWorldPosition() - candidate.position;
                let away: Vector4 = npc.GetWorldPosition() - player.GetWorldPosition();
                step.Z = 0.0;
                away.Z = 0.0;
                let running: Bool = Vector4.Length2D(step) >= 1.5 && Vector4.Dot2D(step, away) > 0.0;
                candidate.health = this.GetHealthPercent(npc);
                candidate.position = npc.GetWorldPosition();
                candidate.limbsMissing = GRDetection.HasMissingLimb(npc);
                let state: gamedataNPCHighLevelState = npc.GetHighLevelStateFromBlackboard();
                candidate.scaredCombat = Equals(state, gamedataNPCHighLevelState.Combat) && !running && distance < 60.0
                    ? candidate.scaredCombat + 1.0 : 0.0;
                candidate.scaredIdle = Equals(state, gamedataNPCHighLevelState.Fear) || Equals(state, gamedataNPCHighLevelState.Combat)
                    ? 0.0 : candidate.scaredIdle + 1.0;
                // 2026-12-29 (Tyger Claws woman #12191582: ran to 109 m, came back 19 s later and threw a grenade): the same
                // escape rule as our own runners. 15 m of running first, so one cowering out of sight doesn't count.
                candidate.unseen = this.PlayerSees(npc) ? 0.0 : candidate.unseen + 1.0;
                if candidate.unseen >= this.UnseenNeed(npc) && distance > 40.0 && Vector4.Distance2D(candidate.position, candidate.scaredFrom) >= 15.0 {
                    done = this.ScaredGone(npc, candidate, "5 s sin ser visto a mas de 40 m", distance);
                } else if distance > 200.0 {
                    done = this.ScaredGone(npc, candidate, "a mas de 200 m de V", distance);
                } else if candidate.scaredCombat >= 8.0 {
                    this.Debug("Asustado vuelve a pelear: " + this.TagCandidate(candidate));
                    ArrayRemove(this.m_dryFledIds, candidate.entityID);
                    done = true;
                } else if candidate.scaredIdle >= 30.0 {
                    // Calmed down without fighting. After the fight he gets the usual wounded-survivor ending.
                    this.Debug("Asustado se calma: " + this.TagCandidate(candidate));
                    let settings: ref<GRSettings> = GRSettings.Get(this.GetGameInstance());
                    if !player.IsInCombat() && IsDefined(settings) && candidate.health <= Cast<Float>(settings.escapeHealthPercent) {
                        candidate.unseen = 0.0;
                        candidate.graceAt = 0.0;
                        ArrayPush(this.m_hiding, candidate);
                    }
                    done = true;
                }
            }
            if done {
                ArrayErase(this.m_scared, i);
            }
            i -= 1;
        }
    }

    private func ScaredGone(npc: ref<ScriptedPuppet>, candidate: ref<GRCandidate>, how: String, distance: Float) -> Bool {
        if candidate.ddSpawn {
            return true;
        }
        if !this.RemoveEscaped(npc, candidate) {
            return false;
        }
        candidate.fled = true;
        this.MarkFled(candidate.entityID);
        this.Debug("Asustado por Combat Evolved escapa (" + how + ", " + FloatToStringPrec(distance, 0) + " m): " + this.TagCandidate(candidate));
        this.PromoteGone(candidate);
        let war: ref<GRWar> = GRWar.Get(this.GetGameInstance());
        if IsDefined(war) {
            war.ForgetEscaped(candidate.entityID);
        }
        return true;
    }

    private func FindHiding(id: EntityID) -> ref<GRCandidate> {
        for candidate in this.m_hiding {
            if candidate.entityID == id {
                return candidate;
            }
        }
        return null;
    }

    private func SayFleeLine(npc: ref<ScriptedPuppet>, gang: String) {
        let loc: ref<GRSystem> = GRSystem.Get(this.GetGameInstance());
        if !IsDefined(loc) {
            return;
        }
        let line: String = loc.GetText("GR-Flee-" + IntToString(RandRange(1, 9)));
        GRSpeech.Say(npc, loc.GetText("GR-Gang-" + gang), line, 5.0);
    }

    private func DirectFlee(npc: ref<ScriptedPuppet>, candidate: ref<GRCandidate>, player: ref<PlayerPuppet>) {
        let puppet: ref<NPCPuppet> = npc as NPCPuppet;
        if !IsDefined(puppet) {
            return;
        }
        let gi: GameInstance = this.GetGameInstance();
        let first: Bool = !candidate.directed;
        candidate.directed = true;
        candidate.directedAt = this.Now();
        // 2026-12-11 (RedFalcon: "can we just target the next stronghold not causing a cross by V?" / "any spot should
        // count"): the target is picked once (the route is built once). Own stronghold if it isn't past V (never at a
        // stronghold fight); else the nearest active stronghold of any gang that isn't past V (at a stronghold fight: at
        // least 200 m off, so not the one being fought at); last resort a spot ~150 m away from V. The bare 150 m spot
        // was the only target seen to make fleers jump there off-screen (twice, 22:50/22:57); home runs never did.
        if (first && !(candidate.calmRetreat && !Vector4.IsZero(candidate.fleeTarget))) || Vector4.IsZero(candidate.fleeTarget) {
            let spawner: ref<GRSpawner> = GRSpawner.Get(gi);
            candidate.fleeAtStronghold = IsDefined(spawner) && spawner.IsStrongholdActive();
            let sh: ref<GRStronghold> = GRStronghold.Get(gi);
            let pos: Vector4 = npc.GetWorldPosition();
            let away: Vector4 = pos - player.GetWorldPosition();
            away.Z = 0.0;
            let home: Vector4 = IsDefined(sh) ? sh.GetGangSitePosition(candidate.gang) : Vector4.EmptyVector();
            let toHome: Vector4 = home - pos;
            toHome.Z = 0.0;
            candidate.fleeTarget = Vector4.EmptyVector();
            // Same rule as the ambush walk-off (GRSpawner.SendHome): never run back past V to get home.
            if !candidate.fleeAtStronghold && !Vector4.IsZero(home) && Vector4.Length(toHome) >= 5.0
                && !(Vector4.Length(away) > 0.5 && Vector4.GetAngleBetween(toHome, away) > 90.0) {
                candidate.fleeTarget = home;
                candidate.fleeHow = "hacia su guarida";
            } else {
                let site: Int32 = IsDefined(sh) ? sh.NearestSiteNotPastV(pos, away, candidate.fleeAtStronghold ? 200.0 : 5.0) : -1;
                if site >= 0 {
                    candidate.fleeTarget = sh.GetSitePosAt(site);
                    candidate.fleeHow = "hacia la guarida de " + sh.GetSiteGangAt(site) + " (la mas cercana sin pasar por V"
                        + (candidate.fleeAtStronghold ? ", pelea en guarida" : Vector4.IsZero(home) ? ", sin guarida propia" : ", la suya detras de V") + ")";
                } else {
                    candidate.fleeTarget = GRAwayFrom(npc, player, 150.0);
                    candidate.fleeHow = "lejos de V (ninguna guarida sin pasar por V)";
                }
            }
        }
        let target: Vector4 = candidate.fleeTarget;
        let how: String = candidate.fleeHow + " a " + IntToString(Cast<Int32>(Vector4.Distance2D(npc.GetWorldPosition(), target))) + " m";
        // 2026-12-11 (scared-run dev test, RedFalcon: "after the initial flee, he starts walking with his shoulders hunched,
        // so i think fear is still assigned"): while the game's flee reaction runs it ignores move orders. So after the
        // panic the reaction is ended once, and the run goes along the sidewalks (GRWalkRoutes, Sidewalks.reds), which
        // re-sends and handles stalls itself. Without a route system, the old straight sprint order.
        let routes: ref<GRWalkRoutes> = GRWalkRoutes.Get(gi);
        if first {
            let reactions: ref<ReactionManagerComponent> = puppet.GetStimReactionComponent();
            if IsDefined(reactions) {
                reactions.GRStopFlee();
            }
            NPCPuppet.ChangeHighLevelState(puppet, gamedataNPCHighLevelState.Relaxed);
            // 2026-12-11 (RedFalcon: "can you make them not see or sense V?" / "then the trigger shouldnt happen"): a
            // fleer following him back into combat came from him seeing / hearing V. Senses off for the run (same
            // Toggle(false) the stronghold guards use outside their line) and no detection of V.
            let senses: ref<SenseComponent> = puppet.GetSensesComponent();
            if IsDefined(senses) {
                senses.IgnoreLODChange(true);
                senses.Toggle(false);
                senses.SetDetectionMultiplier(player.GetEntityID(), 0.0);
                senses.ResetDetection(player.GetEntityID());
            }
            if IsDefined(routes) {
                routes.StartRoute(npc.GetEntityID(), target, moveMovementType.Sprint, false, 0.0, "Huida " + this.TagCandidate(candidate));
            }
            this.Debug("Huida dirigida: tras el panico corre " + how + (IsDefined(routes) ? " por la acera" : "") + " (" + this.TagCandidate(candidate) + ")");
        }
        if !IsDefined(routes) || !routes.IsWalking(npc.GetEntityID()) {
            GRMoveTo(puppet, target, moveMovementType.Sprint, 2.0);
        }
    }

    // 2026-12-11 (RedFalcon, skirmish Voodoo vs Animals: a Voodoo fleer at 3% stood frozen "saying shed get me" for 80+ s,
    // ignoring every run order; the Animals fleer next to her only got going once apart): a stuck fleer is calmed down
    // again - flee reaction ended, Relaxed, neutral both ways to V and to everything in her threat list (the other gang
    // in a skirmish too), threats cleared. Returns her state before that, for the stall log: high-level state, combat,
    // workspot, threat count, status effects.
    public func ReCalmFleer(npc: ref<NPCPuppet>, player: ref<PlayerPuppet>) -> String {
        if !IsDefined(npc) {
            return "";
        }
        // Never "calm" (Relaxed) someone lying knocked out.
        if GRDetection.IsNeutralized(npc) || StatusEffectSystem.ObjectHasStatusEffect(npc, t"BaseStatusEffect.Unconscious") {
            return "fuera de combate, no se toca";
        }
        let gi: GameInstance = this.GetGameInstance();
        let diag: String = "estado " + EnumValueToString("gamedataNPCHighLevelState", Cast<Int64>(EnumInt(npc.GetHighLevelStateFromBlackboard())))
            + ", combate " + (NPCPuppet.IsInCombat(npc) ? "si" : "no")
            + ", workspot " + (GameInstance.GetWorkspotSystem(gi).IsActorInWorkspot(npc) ? "si" : "no");
        let agent: ref<AttitudeAgent> = npc.GetAttitudeAgent();
        let tracker: ref<TargetTrackerComponent> = npc.GetTargetTrackerComponent();
        let threatCount: Int32 = 0;
        if IsDefined(tracker) {
            let threats: array<TrackedLocation> = tracker.GetThreats(false);
            threatCount = ArraySize(threats);
            for t in threats {
                let other: ref<GameObject> = t.entity as GameObject;
                if IsDefined(other) && IsDefined(agent) && IsDefined(other.GetAttitudeAgent()) {
                    agent.SetAttitudeTowards(other.GetAttitudeAgent(), EAIAttitude.AIA_Neutral);
                    other.GetAttitudeAgent().SetAttitudeTowards(agent, EAIAttitude.AIA_Neutral);
                }
            }
            tracker.ClearThreats();
        }
        diag += ", amenazas " + IntToString(threatCount);
        let effects: array<ref<StatusEffect>> = StatusEffectHelper.GetAppliedEffects(npc);
        let names: String = "";
        let shown: Int32 = 0;
        for e in effects {
            if shown < 6 && IsDefined(e) && IsDefined(e.GetRecord()) {
                names += (shown > 0 ? " " : "") + TDBID.ToStringDEBUG(e.GetRecord().GetID());
                shown += 1;
            }
        }
        diag += ", efectos " + IntToString(ArraySize(effects)) + (shown > 0 ? " (" + names + ")" : "");
        if IsDefined(agent) && IsDefined(player) && IsDefined(player.GetAttitudeAgent()) {
            agent.SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Neutral);
        }
        let reactions: ref<ReactionManagerComponent> = npc.GetStimReactionComponent();
        if IsDefined(reactions) {
            reactions.GRStopFlee();
        }
        NPCPuppet.ChangeHighLevelState(npc, gamedataNPCHighLevelState.Relaxed);
        return diag;
    }

    public func UpdateFleeing() {
        // 2026-12-05 (RedFalcon, Maelstrom fleer 16:55): this runs from CET's real-time loop, which keeps going while
        // the game is paused. Paused, the fleer and V don't move, so every tick counted as "no progress" and 3 nudges
        // later a healthy flee was cut ("Huida cortada ... vuelve a pelear"). Skip the tick when game time hasn't moved.
        let tickAt: Float = this.Now();
        if tickAt == this.m_lastFleeTickAt { // equal, not <=, so a load with an earlier clock can't block it
            return;
        }
        this.m_lastFleeTickAt = tickAt;
        this.CheckDisposedReturn();
        for runner in this.m_fleeing {
            let running: ref<ScriptedPuppet> = this.FindPuppet(runner.entityID);
            if IsDefined(running) {
                GRCompat.LeaveAlone(running, tickAt);
            }
        }
        this.RunPendingFlee();
        this.CheckMaimedArmed();
        this.CheckMaimedIdle();
        this.TrackDowned();
        this.UpdateScared();
        this.CheckOutOfAmmo();
        this.UpdateGunRuns();
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        let i: Int32 = ArraySize(this.m_fleeing) - 1;
        while i >= 0 {
            let candidate: ref<GRCandidate> = this.m_fleeing[i];
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), candidate.entityID) as ScriptedPuppet;
            let done: Bool = false;
            if !IsDefined(npc) {
                if candidate.ddSpawn {
                    this.Debug("Huida descartada: Drug Dealer borro a su NPC (" + this.TagCandidate(candidate) + ")");
                } else {
                    this.ForgetUnloaded(candidate);
                    this.PromoteGone(candidate);
                }
                done = true;
            } else {
                if GRDetection.IsNeutralized(npc) {
                    this.Debug("Huida abandonada: neutralizado por otra via (" + this.TagCandidate(candidate) + ")");
                    done = true;
                } else {
                    candidate.health = this.GetHealthPercent(npc);
                    candidate.position = npc.GetWorldPosition();
                    candidate.limbsMissing = GRDetection.HasMissingLimb(npc);
                    let distance: Float = IsDefined(player) ? Vector4.Distance(npc.GetWorldPosition(), player.GetWorldPosition()) : 0.0;
                    let elapsed: Float = this.Now() - this.m_fleeStart[i];
                    let run: Float = Vector4.Distance(npc.GetWorldPosition(), candidate.fleeOrigin);
                    let ownSpawn: Bool = this.IsOwnSpawn(candidate.entityID);
                    let sees: Bool = this.PlayerSees(npc);
                    if sees {
                        candidate.unseen = 0.0;
                    } else {
                        candidate.unseen += 1.0;
                    }
                    this.Debug("Huida en curso: " + this.TagCandidate(candidate) + " (spawn propio=" + (ownSpawn ? "si" : "no") + ") visto=" + (sees ? "si" : "no")
                        + " sin ver=" + FloatToString(candidate.unseen) + "s distancia a V=" + FloatToString(distance)
                        + "m recorrido=" + FloatToString(run) + "m transcurrido=" + FloatToString(elapsed) + "s");
                    // 2026-11-22: the native Flee reaction (mode 7) is a one-shot stim reaction, not a
                    // standing order - the vanilla behavior tree can run it to completion (e.g. after
                    // reaching what it considers a safe distance) and just leave the NPC idling in place,
                    // still Neutral, with nobody left to tell them to keep moving. Re-affirming the same
                    // reaction every few seconds for as long as this candidate is still tracked as fleeing
                    // keeps them actually running instead of freezing mid-flee. Applies to every fleeing
                    // candidate (own-spawn Nemesis or wild gang NPC alike), not just Nemeses.
                    // 2026-12-04 (RedFalcon: one-armed Sixth Street fleer ran 7 m then stood still in the middle of the
                    // street for over a minute, log 23:00:28): the periodic refresh below only fires when the NPC
                    // drops out of Fear, but we reassert Fear every tick, so a stalled native flee never got a refresh.
                    // Progress check instead: no new 1 m of distance in 4 s -> nudge. Odd nudges restart the native
                    // Flee reaction; even ones send a scripted sprint to a navmesh point 40 m away from V.
                    // 2026-12-11 (RedFalcon: "make them run in the direction of the stronghold instead of relying on built in
                    // flee" / "except at stronghold, i guess we would pick a different spot" / "fear may still provide the
                    // panic sounds"): the native flee only covers the first 4 s (panic: fear voice, Fear state kept below);
                    // then a scripted sprint toward the gang's stronghold, renewed every 4 s (a far order stops after
                    // ~150 m, dev walk test). At a stronghold fight: one escape point ~150 m away from V instead.
                    if candidate.nativeFlee && IsDefined(player) && !candidate.cowering && elapsed >= 4.0 && this.Now() - candidate.directedAt >= 4.0 {
                        this.DirectFlee(npc, candidate, player);
                    }
                    // 2026-12-11: a sidewalk run handles its own stalls (re-send, skip a leg, give up), so no nudges meanwhile.
                    let fleeRoutes: ref<GRWalkRoutes> = GRWalkRoutes.Get(this.GetGameInstance());
                    let onRoute: Bool = candidate.directed && IsDefined(fleeRoutes) && fleeRoutes.IsWalking(candidate.entityID);
                    // 2026-12-11 (RedFalcon: "if i follow a fleer he keeps getting hostile for a bit before running again"):
                    // the run home drops Fear (it blocks our move orders), and Fear was what kept him out of combat, so
                    // with V close the game pulled him back into the fight. On a route: in combat -> clear his threats +
                    // Relaxed every tick; still in combat after 3 s -> one memory wipe (as for cowering fleers; it plays
                    // a sound, so it's the backup).
                    if onRoute {
                        let routePuppet: ref<NPCPuppet> = npc as NPCPuppet;
                        if IsDefined(routePuppet) && NPCPuppet.IsInCombat(routePuppet) {
                            if candidate.routeCombatSince <= 0.0 {
                                candidate.routeCombatSince = this.Now();
                            }
                            // 2026-12-11 (RedFalcon: "there was still a delay", skirmish 23:10: two Animals and a Voodoo
                            // fleer stood ~12 s flipping combat <-> Alerted every second until the fight around them
                            // ended): clearing threats alone let rival-gang fleers re-acquire each other at once. Now the
                            // full re-calm: neutral both ways with everyone in the threat list, and to V.
                            this.ReCalmFleer(routePuppet, player);
                            if !candidate.routeWiped && this.Now() - candidate.routeCombatSince >= 3.0 {
                                candidate.routeWiped = true;
                                StatusEffectHelper.ApplyStatusEffect(routePuppet, t"BaseStatusEffect.MemoryWipeExitCombat");
                                this.Debug("Huida por acera: sigue en combate 3 s, se le borra la memoria (" + this.TagCandidate(candidate) + ")");
                            } else if candidate.routeCombatLogs < 5 {
                                candidate.routeCombatLogs += 1;
                                this.Debug("Huida por acera: volvio a combate, se le limpian las amenazas (" + this.TagCandidate(candidate) + ")");
                            }
                        } else {
                            // Alerted doesn't reset the 3 s combat clock: the flip combat <-> Alerted every tick kept
                            // resetting it, so the memory-wipe backup never fired (2026-12-11 skirmish).
                            if IsDefined(routePuppet) && !Equals(routePuppet.GetHighLevelStateFromBlackboard(), gamedataNPCHighLevelState.Alerted) {
                                candidate.routeCombatSince = 0.0;
                            }
                            // 2026-12-11 (RedFalcon: "got a voodoo who started to flee and came back"): out of combat she
                            // sat in Alerted, and the search walked her back to where she last saw V (13 m -> 0.6 m, 40 s,
                            // route never advanced); our move order every 3 s lost to it. Alerted on a route -> calm again.
                            if IsDefined(routePuppet) && Equals(routePuppet.GetHighLevelStateFromBlackboard(), gamedataNPCHighLevelState.Alerted) {
                                let alertDiag: String = this.ReCalmFleer(routePuppet, player);
                                fleeRoutes.Resend(candidate.entityID); // or the search walks on until the next 3 s order
                                if candidate.routeAlertLogs < 5 {
                                    candidate.routeAlertLogs += 1;
                                    this.Debug("Huida por acera: en alerta (buscando a V), se calma de nuevo (" + this.TagCandidate(candidate) + ") | antes: " + alertDiag);
                                }
                            }
                        }
                    }
                    if candidate.nativeFlee && IsDefined(player) && !onRoute {
                        if run > candidate.stallRun + 1.0 || distance > candidate.stallDist + 1.0 {
                            candidate.stallRun = run;
                            candidate.stallDist = distance;
                            candidate.stallTime = 0.0;
                            candidate.stallStreak = 0;
                            candidate.cowering = false;
                        } else {
                            candidate.stallTime += 1.0;
                        }
                        // 2026-12-05 (RedFalcon: a game-spawned Barghest on a walkway "keeps crouching instead of
                        // running", clear exit in view; still frozen with V 25 m away, holstered, not looking - 66
                        // nudges, none moved it): game NPCs can be held in place by the game (likely a post's
                        // movement area), so the flee only makes them cower. After 3 nudges in a row (~12 s) with
                        // no progress, a game spawn stops fleeing and goes back to normal combat via StopFlee
                        // (hostile + combat stim). Our own spawns keep the nudges (they vanish out of sight).
                        // A disarmed NPC missing a limb keeps fleeing, as in UpdateHiding (fighting back is pointless).
                        // 2026-12-05 (RedFalcon: an Animals fleer stopped at 20 m, gave up, came back to fight and dropped
                        // out of tracking; "yes"): now that game spawns can be removed (RemoveEscaped), a stuck one cowers
                        // instead (no more nudges, still tracked) and is removed once out of V's sight past 40 m or at 200 m.
                        let maimed: Bool = GRDetection.HasMissingLimb(npc) && !this.HasWeaponEquipped(npc);
                        if !candidate.cowering && !ownSpawn && !maimed && candidate.stallTime >= 4.0 && candidate.stallStreak >= 3 {
                            candidate.cowering = true;
                            this.Debug("Huida atascada: NPC del juego, " + IntToString(candidate.stallStreak)
                                + " empujones seguidos sin avanzar: se deja acobardado hasta perderlo de vista (" + this.TagCandidate(candidate) + ")");
                        }
                        if candidate.cowering {
                            // 2026-12-05 (RedFalcon: a disarmed, one-limbed Scavenger with nowhere to go cowered through 26+
                            // nudges - "that makes sense. We should have a stop for that too"): left cowering, no more
                            // nudges; still tracked, so it can still escape if it starts moving (progress clears this).
                            // 2026-12-05 (RedFalcon: two cowering Animals held V in combat until wiped in the console): a
                            // cowering fleer still in combat is memory-wiped (at most every 3 s), so V can leave combat.
                            // He stays tracked and scared, and vanishes once V is out of sight past 40 m.
                            // The wipe plays a sound: only the first one is a real wipe, repeats just clear the threat list.
                            if NPCPuppet.IsInCombat(npc) && this.Now() - candidate.cowerWipeAt >= 3.0 {
                                let firstWipe: Bool = candidate.cowerWipeAt <= 0.0;
                                candidate.cowerWipeAt = this.Now();
                                if firstWipe {
                                    StatusEffectHelper.ApplyStatusEffect(npc, t"BaseStatusEffect.MemoryWipeExitCombat");
                                    this.Debug("Huida: el acobardado sigue en combate, se le borra la memoria para que V pueda salir de combate (" + this.TagCandidate(candidate) + ")");
                                } else {
                                    let cowerTracker: ref<TargetTrackerComponent> = npc.GetTargetTrackerComponent();
                                    if IsDefined(cowerTracker) {
                                        cowerTracker.ClearThreats();
                                    }
                                }
                            }
                        } else if maimed && candidate.stallTime >= 4.0 && candidate.stallStreak >= 7 {
                            candidate.cowering = true;
                            this.Debug("Huida atascada: desarmado y mutilado, " + IntToString(candidate.stallStreak)
                                + " empujones seguidos sin avanzar (~30 s): se deja acobardado, sin mas empujones (" + this.TagCandidate(candidate) + ")");
                        } else if candidate.stallTime >= 4.0 {
                            candidate.stallTime = 0.0;
                            candidate.stallRun = run;
                            candidate.stallDist = distance;
                            candidate.stallKicks += 1;
                            candidate.stallStreak += 1;
                            let stalled: ref<NPCPuppet> = npc as NPCPuppet;
                            if IsDefined(stalled) {
                                if candidate.stallKicks % 2 == 1 && candidate.directed {
                                    let stallDiag: String = this.ReCalmFleer(stalled, player);
                                    this.DirectFlee(npc, candidate, player);
                                    this.Debug("Huida atascada: 4 s sin avanzar, se calma de nuevo y se reenvia la carrera dirigida (empujon "
                                        + IntToString(candidate.stallKicks) + ", " + this.TagCandidate(candidate) + ") | antes: " + stallDiag);
                                } else if candidate.stallKicks % 2 == 1 {
                                    let stallReactions: ref<ReactionManagerComponent> = stalled.GetStimReactionComponent();
                                    if IsDefined(stallReactions) {
                                        stallReactions.GRForceFlee(player);
                                    }
                                    this.Debug("Huida atascada: 4 s sin avanzar, se reinicia la huida nativa (empujon "
                                        + IntToString(candidate.stallKicks) + ", " + this.TagCandidate(candidate) + ")");
                                } else {
                                    GRMoveTo(stalled, GRAwayFrom(npc, player, 40.0), moveMovementType.Sprint, 2.0);
                                    this.Debug("Huida atascada: 4 s sin avanzar, se le manda correr 40 m lejos de V (empujon "
                                        + IntToString(candidate.stallKicks) + ", " + this.TagCandidate(candidate) + ")");
                                }
                            }
                        }
                    }
                    if candidate.nativeFlee {
                        // Reassert Fear every tick regardless of the reaction-restart cooldown below -
                        // this is just a state flag (no fresh AIReactionData, no risk of the bounce-back
                        // behavior the pulse-gated reaction restart was guarding against), so it's safe
                        // to call constantly and is what actually prevents the ambient-wander fallback.
                        // 2026-12-11: not once the directed run started - Fear keeps the game's flee in charge, which ignores
                        // our run orders (scared-run dev test: hunched fear walk, never left leg 2).
                        let fleeingPuppet: ref<NPCPuppet> = npc as NPCPuppet;
                        if IsDefined(fleeingPuppet) && !candidate.directed {
                            NPCPuppet.ChangeHighLevelState(fleeingPuppet, gamedataNPCHighLevelState.Fear);
                        }
                        // 2026-12-05 (RedFalcon: cowering Animals "never changed hostility" and V re-entered combat after
                        // a wipe): Neutral is only set when the flee starts, and the game can flip it back (squad-wide
                        // hostility). Reassert it every tick, like Fear.
                        // Set unconditionally: the attitude read can say Neutral while the squad group is hostile.
                        if IsDefined(player) && IsDefined(npc.GetAttitudeAgent()) && IsDefined(player.GetAttitudeAgent()) {
                            let wasNeutral: Bool = Equals(GameObject.GetAttitudeBetween(npc, player), EAIAttitude.AIA_Neutral);
                            npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Neutral);
                            if !wasNeutral && !candidate.hostileFlipLogged {
                                candidate.hostileFlipLogged = true;
                                this.Debug("Huida: su actitud volvio a no neutral, se le vuelve a poner neutral (" + this.TagCandidate(candidate) + ")");
                            }
                        }
                        candidate.nativeFleePulse += 1.0;
                        if candidate.nativeFleePulse >= 6.0 {
                            candidate.nativeFleePulse = 0.0;
                            // 2026-11-23: re-triggering GRForceFlee unconditionally every pulse restarts the
                            // Flee reaction from scratch (fresh AIReactionData, re-queued stim event) even
                            // while the NPC is still mid-flee and doing fine on its own - that repeated
                            // restart is what was making them visibly bounce to a new far point and double
                            // back toward the player every few seconds. Only resume them if the high-level
                            // state has actually dropped out of Fear (i.e. the one-shot reaction already
                            // ran out and they are idling, the original freeze-mid-flee bug this is for).
                            if !candidate.directed && !Equals(npc.GetHighLevelStateFromBlackboard(), gamedataNPCHighLevelState.Fear) {
                                let puppet: ref<NPCPuppet> = npc as NPCPuppet;
                                if IsDefined(puppet) && IsDefined(player) {
                                    let reactions: ref<ReactionManagerComponent> = puppet.GetStimReactionComponent();
                                    if IsDefined(reactions) {
                                        reactions.GRForceFlee(player);
                                        this.Debug("Huida nativa: refuerzo periodico para seguir huyendo (" + this.TagCandidate(candidate) + ")");
                                    }
                                }
                            }
                        }
                    }
                    // 2026-12-01 (RedFalcon: "I honestly dont like them hiding and vanishing. I'd like them to do the
                    // same run away the grunts do, only with a distance limit of like 200m"): they keep running like a
                    // wild grunt and are removed + promoted at 200 m from V, or (RedFalcon: "we can also keep an out of
                    // site rule, so if they run around a corner they can 'disappear'") once unseen 5 s at 40 m+.
                    // 2026-12-05 (RedFalcon: "yup sounds good"): game spawns now go by the same rule. They used to hide
                    // and turn invisible in place (we couldn't delete them; the dismemberment stump stayed visible
                    // through every hide); Entity.Dispose() removes them, tested in CET on living NPCs and corpses.
                    let outOfSight: Bool = candidate.unseen >= this.UnseenNeed(npc) && distance > 40.0 && !(candidate.calmRetreat && this.InGrace(candidate));
                    if distance > 200.0 || outOfSight {
                        if this.RemoveEscaped(npc, candidate) {
                            this.Debug("Huida completa: " + (outOfSight ? "5 s sin ser visto a mas de 40 m" : "a mas de 200 m de V") + ", se retira ("
                                + (ownSpawn ? "spawn propio" : "NPC del juego, Dispose") + ", " + this.TagCandidate(candidate) + ")");
                            this.PromoteGone(candidate);
                            // 2026-12-11 (RedFalcon: "trying to start another skirmish and it wont let me" / "just the
                            // escaped fleers part"): a removed skirmish fleer counted as alive (entity not found), so
                            // neither side was ever "down" and the skirmish waited out its 3 minutes.
                            let fleeWar: ref<GRWar> = GRWar.Get(this.GetGameInstance());
                            if IsDefined(fleeWar) && fleeWar.ForgetEscaped(candidate.entityID) {
                                this.Debug("Escaramuza: el fugitivo deja de contar como vivo (" + this.TagCandidate(candidate) + ")");
                            }
                            done = true;
                        }
                    }
                }
            }
            if done {
                ArrayErase(this.m_fleeing, i);
                ArrayErase(this.m_fleeStart, i);
            }
            i -= 1;
        }
        this.UpdateHiding();
    }

    // 2026-12-05 (RedFalcon): removes an NPC that got away. Own spawns: GRSpawner.Vanish (DeleteEntity + markers +
    // stronghold bookkeeping). Game spawns: Entity.Dispose(), which (unlike DeleteEntity/Teleport) works on an NPC
    // we didn't spawn - found via AMM's Despawn Target, tested in CET on living NPCs and corpses (the dismemberment
    // stump goes too). The game may respawn it later on an area change or reload, as a normal NPC. Not near a scene
    // or story quest, and never a quest-flagged NPC (anygoodname: some hostiles are key quest objects); then it
    // returns false and the caller keeps tracking (the game streaming it out still promotes it).
    private func RemoveEscaped(npc: ref<ScriptedPuppet>, candidate: ref<GRCandidate>) -> Bool {
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        if IsDefined(spawner) && spawner.IsOwnSpawn(candidate.entityID) {
            spawner.Vanish(candidate.entityID);
            return true;
        }
        if !IsDefined(npc) {
            this.RememberGone(candidate);
            return true;
        }
        if npc.IsQuest() || (IsDefined(spawner) && (spawner.IsInScene() || spawner.IsStoryQuestNearby())) {
            if !candidate.removeBlockedLogged {
                candidate.removeBlockedLogged = true;
                this.Debug("Se escapo pero no se elimina: NPC de mision o escena/mision cerca, se sigue hasta que el juego lo descargue (" + this.TagCandidate(candidate) + ")");
            }
            return false;
        }
        // 2026-12-05 (RedFalcon: Animals #9011032 was logged "Dispose" but was still standing there, hostile and
        // unarmed; CET's Dispose() on him removed him for good): the redscript-declared native compiled and loaded
        // without errors but did nothing, so the call is made from Lua (init.lua, right after UpdateFleeing).
        ArrayPush(this.m_disposeQueue, candidate.entityID);
        this.KeepAway(candidate);
        return true;
    }

    // 2026-12-25 (Felipe Figueroa #620): the game unloaded our runner 159 m off, he counted as escaped, and 14 s later he
    // was loaded back in and stood around until the ambush closed. One of ours is deleted for good instead.
    private func ForgetUnloaded(candidate: ref<GRCandidate>) {
        if this.IsOwnSpawn(candidate.entityID) {
            this.RemoveEscaped(null, candidate);
            this.Debug("Huida: el juego lo descargo, se borra para que no reaparezca (" + this.TagCandidate(candidate) + ")");
        } else {
            this.RememberGone(candidate);
        }
    }

    // 2026-12-28 (RedFalcon: Scavenger who became Igor Ilyin #635 had already left the world, so nothing kept him from being
    // loaded back in): a game spawn that got away while unloaded goes on the same list as the ones we removed ourselves.
    private func RememberGone(candidate: ref<GRCandidate>) {
        if candidate.ddSpawn || this.IsActivityOpen(candidate.activity) || GRDetection.HasId(this.m_disposedIds, candidate.entityID) {
            return;
        }
        this.KeepAway(candidate);
        this.Debug("Escapo ya descargado: si el juego lo vuelve a cargar, se elimina (" + this.TagCandidate(candidate) + ")");
    }

    // Manual loop: ArrayContains is unreliable for some types in redscript (silently never matches String).
    private static func HasId(ids: array<EntityID>, id: EntityID) -> Bool {
        for x in ids {
            if x == id {
                return true;
            }
        }
        return false;
    }

    // Adds an escaped game spawn to the saved list, or refreshes his entry if he was already on it.
    private func KeepAway(candidate: ref<GRCandidate>) {
        let i: Int32 = ArraySize(this.m_disposedIds) - 1;
        while i >= 0 {
            if this.m_disposedIds[i] == candidate.entityID {
                this.ForgetDisposed(i);
            }
            i -= 1;
        }
        ArrayPush(this.m_disposedIds, candidate.entityID);
        ArrayPush(this.m_disposedRecords, candidate.recordID);
        ArrayPush(this.m_disposedDays, this.GameDay());
    }

    private func ForgetDisposed(index: Int32) {
        ArrayRemove(this.m_redisposeLogged, this.m_disposedIds[index]);
        ArrayErase(this.m_disposedIds, index);
        ArrayErase(this.m_disposedRecords, index);
        ArrayErase(this.m_disposedDays, index);
    }

    private func GameDay() -> Float {
        return GameInstance.GetTimeSystem(this.GetGameInstance()).GetGameTimeStamp() / 86400.0;
    }

    // Re-queues any game spawn we already disposed that the game has loaded back in (see m_disposedIds). Runs once per
    // flee tick; re-streams happen far from V, so he's never seen. Also covers a Dispose that didn't take.
    private func CheckDisposedReturn() {
        let count: Int32 = ArraySize(this.m_disposedIds);
        if count == 0 {
            return;
        }
        if ArraySize(this.m_disposedRecords) != count || ArraySize(this.m_disposedDays) != count {
            ArrayClear(this.m_disposedIds);
            ArrayClear(this.m_disposedRecords);
            ArrayClear(this.m_disposedDays);
            return;
        }
        let today: Float = this.GameDay();
        let i: Int32 = count - 1;
        while i >= 0 {
            let id: EntityID = this.m_disposedIds[i];
            // Never a quest NPC: one that was already unloaded when he got away couldn't be checked then (RememberGone).
            let npc: ref<ScriptedPuppet> = this.FindPuppet(id);
            if today - this.m_disposedDays[i] >= 1.0 {
                this.ForgetDisposed(i);
            } else if IsDefined(npc) && npc.GetRecord().GetID() == this.m_disposedRecords[i] && this.IsNeededForActivity(npc) {
                // Got away before 2026-12-30: his activity can't be finished without him.
                this.Debug("Actividad: vuelve uno que habia escapado, se queda (" + this.Tag(id, npc.GetRecordID()) + ")");
                this.ForgetDisposed(i);
            } else if IsDefined(npc) && !npc.IsQuest() && npc.GetRecord().GetID() == this.m_disposedRecords[i]
                && !GRDetection.HasId(this.m_disposeQueue, id) {
                ArrayPush(this.m_disposeQueue, id);
                if !GRDetection.HasId(this.m_redisposeLogged, id) {
                    ArrayPush(this.m_redisposeLogged, id);
                    this.Debug("Reaparece un NPC ya eliminado (el juego lo volvio a cargar), se vuelve a eliminar (" + this.Tag(id, npc.GetRecordID()) + ")");
                }
            }
            i -= 1;
        }
    }

    private func VanishFleeing(id: EntityID) {
        let index: Int32 = -1;
        let i: Int32 = 0;
        while i < ArraySize(this.m_fleeing) && index < 0 {
            if this.m_fleeing[i].entityID == id {
                index = i;
            }
            i += 1;
        }
        if index < 0 {
            return;
        }
        let candidate: ref<GRCandidate> = this.m_fleeing[index];
        let npc: ref<ScriptedPuppet> = this.FindPuppet(id);
        if !IsDefined(npc) {
            ArrayErase(this.m_fleeing, index);
            ArrayErase(this.m_fleeStart, index);
            candidate.fleeing = false;
            if !candidate.ddSpawn {
                this.ForgetUnloaded(candidate);
                this.PromoteGone(candidate);
            }
            return;
        }
        if GRDetection.IsNeutralized(npc) {
            ArrayErase(this.m_fleeing, index);
            ArrayErase(this.m_fleeStart, index);
            candidate.fleeing = false;
            return;
        }
        candidate.health = this.GetHealthPercent(npc);
        candidate.position = npc.GetWorldPosition();
        candidate.limbsMissing = GRDetection.HasMissingLimb(npc);
        let ownSpawn: Bool = this.IsOwnSpawn(id);
        if this.RemoveEscaped(npc, candidate) {
            ArrayErase(this.m_fleeing, index);
            ArrayErase(this.m_fleeStart, index);
            candidate.fleeing = false;
            this.PromoteGone(candidate);
            this.Debug("Desaparece con flash (" + (ownSpawn ? "spawn propio" : "NPC del juego, Dispose") + "): " + this.TagCandidate(candidate));
            return;
        }
        // Blocked (quest NPC, scene or story quest nearby): keeps fleeing; UpdateFleeing promotes him once the game
        // streams him out, or stops tracking him if he's caught.
        this.Debug("Desaparece con flash: no se puede eliminar aqui, sigue huyendo (" + this.TagCandidate(candidate) + ")");
    }

    public func GetFleeMode() -> Int32 {
        return this.m_fleeMode;
    }

    public func SetFleeMode(mode: Int32) {
        this.m_fleeMode = mode;
    }

    public func HandleCall(kind: Int32, id: EntityID) {
        if kind == GRDetectionCall.CombatEnded() {
            this.OnPlayerCombatEnded();
            return;
        }
        if kind == GRDetectionCall.NPCDeath() || kind == GRDetectionCall.NPCDeathByV() {
            this.OnNPCDeath(id, kind == GRDetectionCall.NPCDeathByV());
            return;
        }
        if kind == GRDetectionCall.RunFlee() {
            this.RunPendingFlee();
            return;
        }
        if kind == GRDetectionCall.Scared() {
            this.NoteScared(id);
            return;
        }
        if kind == GRDetectionCall.RunDisarmedFlee() {
            this.RunDisarmedFlee(id);
            return;
        }
        if kind == GRDetectionCall.Vanish() {
            this.VanishFleeing(id);
            return;
        }
        if kind == GRDetectionCall.Unblind() {
            let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
            if IsDefined(player) {
                StatusEffectHelper.RemoveStatusEffect(player, GRBlindEffect());
            }
            return;
        }
        if kind == GRDetectionCall.DespawnVanished() {
            // Guard against a stale/already-gone id (e.g. the entity unloaded on its own in the meantime)
            // the same way GRSafeTeleportSpot's own callers already do elsewhere - DeleteEntity on a bad id
            // is untested territory, so don't hand it one if we can avoid it.
            let vanished: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as ScriptedPuppet;
            if IsDefined(vanished) {
                // 2026-11-29: log where she actually is right before deletion - if this isn't near
                // GRHidingDespawnSpot() anymore, the 3 s wait gave her AI/community goal time to walk her
                // straight back (the 0.5 s GRMoveTo pin in VanishHiding() is far shorter than this 3 s delay).
                this.Debug("Escondido (fuera del mundo) finalmente eliminado (" + this.Tag(id, vanished.GetRecordID())
                    + ") posicion=" + GRVecStr(vanished.GetWorldPosition()));
                GameInstance.GetDynamicEntitySystem().DeleteEntity(id);
                // DeleteEntity() has no confirmed-working precedent on a non-own-spawn (wild/community) NPC -
                // it's only ever been verified against our own dynamically-spawned entities elsewhere. Verify
                // it actually took: if she's still findable a moment later, DeleteEntity silently no-op'd.
                GRDetectionCall.SendDelayed(this.GetGameInstance(), GRDetectionCall.VerifyVanished(), id, 1.0);
            } else {
                this.Debug("Escondido (fuera del mundo): ya no existia al llegar la eliminacion diferida, nada que borrar (" + EntityID.ToDebugString(id) + ")");
            }
            // Only now, with the entity actually gone one way or the other, fire the deferred promotion
            // this candidate was stashed in m_vanishing for (see VanishHiding()).
            let vi: Int32 = 0;
            while vi < ArraySize(this.m_vanishing) {
                if this.m_vanishing[vi].entityID == id {
                    let candidate: ref<GRCandidate> = this.m_vanishing[vi];
                    ArrayErase(this.m_vanishing, vi);
                    this.PromoteGone(candidate);
                    break;
                }
                vi += 1;
            }
            return;
        }
        if kind == GRDetectionCall.VerifyVanished() {
            let stillThere: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as ScriptedPuppet;
            if IsDefined(stillThere) {
                this.Debug("Escondido: ERROR, DeleteEntity no la elimino - sigue ahi 1 s despues (" + this.Tag(id, stillThere.GetRecordID())
                    + ") posicion=" + GRVecStr(stillThere.GetWorldPosition()));
            } else {
                this.Debug("Escondido: confirmado eliminado (ya no existe 1 s despues de DeleteEntity) (" + EntityID.ToDebugString(id) + ")");
            }
            return;
        }
        let npc: ref<ScriptedPuppet> = this.FindPuppet(id);
        if !IsDefined(npc) {
            return;
        }
        if kind == GRDetectionCall.PlayerHitNPC() {
            this.OnPlayerHitNPC(npc, false);
        } else {
            if kind == GRDetectionCall.PlayerTakedownNPC() {
                this.OnPlayerHitNPC(npc, true);
            }
        }
    }

    private func OnPlayerHitNPC(npc: ref<ScriptedPuppet>, forceKnockout: Bool) {
        let hiding: ref<GRCandidate> = this.FindHiding(npc.GetEntityID());
        if IsDefined(hiding) {
            hiding.discovered = true;
        }
        if !this.IsEnabled() || !GRDetection.IsEligible(npc) || GRDetection.IsPlayerAlly(npc) || this.WasPromoted(npc.GetEntityID())
            || GRIntegrations.IsDDAlly(npc.GetEntityID()) {
            return;
        }
        if ArrayContains(this.m_judgedDown, npc.GetEntityID()) {
            if GRDetection.IsNeutralized(npc) {
                return;
            }
            ArrayRemove(this.m_judgedDown, npc.GetEntityID()); // back on his feet
        }
        this.AddCombatant(npc.GetEntityID());
        let intel: ref<GRIntelSystem> = GRIntelSystem.Get(this.GetGameInstance());
        if IsDefined(intel) {
            intel.NoteCombatant(npc);
            let settings: ref<GRSettings> = GRSettings.Get(this.GetGameInstance());
            let fleeBase: Int32 = IsDefined(settings) ? settings.fleeHealthPercent : 35;
            let threshold: Float = GRIntegrations.GetFleePercent(fleeBase);
            let health: Float = forceKnockout ? threshold : this.GetHealthPercent(npc);
            intel.TryKnockOut(npc, health, threshold);
        }
        this.UpsertCandidate(npc);
        this.CheckLastStanding();
        this.CheckDisarmedFlee(npc);
    }

    // 2027-01-02: from V's own damage event. HitReactionComponent.EvaluateHit, used before, only runs for NPCs, so hits on V
    // were never seen. Whoever hurts V counts as part of the fight if hostile (not a neutral side's stray bullet).
    public func NoteHurtPlayer(npc: ref<ScriptedPuppet>, player: ref<GameObject>) {
        if !GRDetection.IsEligible(npc) {
            return;
        }
        let id: EntityID = npc.GetEntityID();
        this.m_lastHitOnV = id;
        this.m_lastHitOnVTime = EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance()));
        if !this.IsEnabled() || this.WasPromoted(id) || GRIntegrations.IsDDAlly(id) || GRDetection.IsNeutralized(npc)
            || NotEquals(GameObject.GetAttitudeBetween(npc, player), EAIAttitude.AIA_Hostile) {
            return;
        }
        let before: Int32 = ArraySize(this.m_combatants);
        this.AddCombatant(id);
        if ArraySize(this.m_combatants) > before {
            this.Debug("En la pelea por herir a V (" + this.Tag(id, npc.GetRecordID()) + "), combatientes=" + IntToString(ArraySize(this.m_combatants)));
        }
    }

    // A car ran V over. 2027-01-01, seen in game: vanilla names V as the attacker of their own run-over, so the driver is
    // kept here for OnPlayerKilled.
    public func NoteCarHitPlayer(carId: EntityID) {
        let gi: GameInstance = this.GetGameInstance();
        let nobody: EntityID;
        this.m_carDriver = nobody;
        let car: ref<VehicleObject> = GameInstance.FindEntityByID(gi, carId) as VehicleObject;
        if !IsDefined(car) {
            return;
        }
        let driver: ref<GameObject> = VehicleComponent.GetDriver(gi, car, carId);
        if IsDefined(driver) && !driver.IsPlayer() {
            this.m_carDriver = driver.GetEntityID();
            this.m_carHitTime = EngineTime.ToFloat(GameInstance.GetSimTime(gi));
        }
    }

    public func NoteFallHurtPlayer() {
        this.m_fallHurtTime = EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance()));
    }

    // V went down (PlayerPuppet.OnDeath). The game names the killer; a death without one (a fall, maybe bleeding) goes to
    // whoever hit V in the last 5 s.
    public func OnPlayerKilled(player: ref<PlayerPuppet>, instigator: ref<GameObject>) {
        let gi: GameInstance = this.GetGameInstance();
        let settings: ref<GRSettings> = GRSettings.Get(gi);
        if !this.IsEnabled() || !IsDefined(settings) || !settings.killersRemembered || player.IsReplacer() {
            return;
        }
        let how: String = "directo";
        let source: ref<GameObject> = instigator;
        let car: ref<VehicleObject> = source as VehicleObject;
        if IsDefined(car) {
            source = VehicleComponent.GetDriver(gi, car, car.GetEntityID());
            how = "conductor";
        }
        // V named as their own killer right after a car hit them: that was the run-over (see NoteCarHitPlayer).
        if IsDefined(source) && source.IsPlayer() && EntityID.IsDefined(this.m_carDriver)
            && EngineTime.ToFloat(GameInstance.GetSimTime(gi)) - this.m_carHitTime <= 1.0 {
            source = this.FindPuppet(this.m_carDriver);
            how = "atropello";
        }
        // 2027-01-02, seen in game: V is also named as the killer of their own fall. Treated as nobody, so it goes to whoever
        // hit V just before. V's own grenade still counts for nobody.
        let fell: Bool = IsDefined(source) && source.IsPlayer() && this.m_fallHurtTime > 0.0
            && EngineTime.ToFloat(GameInstance.GetSimTime(gi)) - this.m_fallHurtTime <= 1.0;
        if fell {
            source = null;
        }
        if !IsDefined(source) {
            let ago: Float = EngineTime.ToFloat(GameInstance.GetSimTime(gi)) - this.m_lastHitOnVTime;
            if EntityID.IsDefined(this.m_lastHitOnV) && ago <= 5.0 {
                source = this.FindPuppet(this.m_lastHitOnV);
                how = fell ? "caida, ultimo golpe" : "ultimo golpe";
            }
        }
        let npc: ref<ScriptedPuppet> = source as ScriptedPuppet;
        if !IsDefined(npc) || !GRDetection.IsEligible(npc) {
            this.Debug("V ha muerto: sin asesino que cuente ("
                + (IsDefined(npc) ? TDBID.ToStringDEBUG(npc.GetRecordID()) : (IsDefined(source) ? NameToString(source.GetClassName()) : "nadie")) + ")");
            return;
        }
        let id: EntityID = npc.GetEntityID();
        let nemesisId: Int32 = this.GetSpawnedNemesisId(id);
        if GRIntegrations.IsDDAlly(id) || GRDetection.IsPlayerAlly(npc) || (nemesisId <= 0 && this.WasPromoted(id)) {
            this.Debug("V ha muerto: no cuenta, aliado o ya ascendido (" + this.Tag(id, npc.GetRecordID()) + ")");
            return;
        }
        let pos: Vector4 = npc.GetWorldPosition();
        let evt: ref<GRNemesisEvent> = new GRNemesisEvent();
        evt.origin = "killedv";
        evt.nemesisId = nemesisId;
        evt.gang = GRDetection.GetGang(npc);
        evt.recordID = TDBID.ToStringDEBUG(npc.GetRecordID());
        evt.appearance = NameToString(npc.GetCurrentAppearanceName());
        evt.gender = NameToString(npc.GetResolvedGenderName());
        evt.health = this.GetHealthPercent(npc);
        evt.posX = pos.X;
        evt.posY = pos.Y;
        evt.posZ = pos.Z;
        evt.entityID = id;
        evt.entityKey = EntityID.ToDebugString(id) + "|" + evt.recordID + "|" + evt.appearance;
        this.Debug("V ha muerto a manos de " + evt.gang + " " + this.Tag(id, npc.GetRecordID()) + " (Nemesis #" + IntToString(nemesisId) + ", " + how + ")");
        if GameInstance.GetStatsSystem(gi).GetStatValue(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatType.HasSecondHeart) > 0.0 {
            // Second Heart may bring V back: only counts if the death menu is on its way a second later.
            let check: ref<GRKilledVCheck> = new GRKilledVCheck();
            check.gi = gi;
            check.evt = evt;
            GameInstance.GetDelaySystem(gi).DelayCallback(check, 1.0, false);
            return;
        }
        this.m_killedV = evt;
    }

    public func ConfirmKilledV(evt: ref<GRNemesisEvent>) {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        let board: ref<IBlackboard>;
        if IsDefined(player) {
            board = player.GetPlayerStateMachineBlackboard();
        }
        if IsDefined(board) && board.GetBool(GetAllBlackboardDefs().PlayerStateMachine.DisplayDeathMenu) {
            this.m_killedV = evt;
        } else {
            this.Debug("V ha vuelto (Second Heart): la muerte no cuenta");
        }
    }

    // Lua takes it once.
    public func TakeKilledV() -> ref<GRNemesisEvent> {
        let evt: ref<GRNemesisEvent> = this.m_killedV;
        this.m_killedV = null;
        return evt;
    }

    private func OnNPCDeath(id: EntityID, byPlayer: Bool) {
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        if IsDefined(spawner) {
            let nemesisId: Int32 = spawner.GetNemesisId(id);
            if byPlayer && nemesisId > 0 {
                spawner.RecordHitBy(nemesisId, "v");
            }
            spawner.MarkFinishedOff(id);
            spawner.MarkDead(id);
        }
        let intel: ref<GRIntelSystem> = GRIntelSystem.Get(this.GetGameInstance());
        if IsDefined(intel) {
            intel.OnNPCDeath(id);
        }
        // 2026-11-19, user's call: a kill now has the same shot at the intel shard a knockout does, with
        // the same broad eligibility OnPlayerHitNPC uses for knockouts (any eligible gang NPC, not just an
        // already-promoted Nemesis) - `byPlayer` alone is only a direct-instigator check (see its wrap
        // above, OnDeath), the same narrow gap already documented for indirect knockouts, so it's OR'd
        // with GRSpawner's broader KilledByPlayer (vehicle rams, ForceKill, grapple) via WasKilledByPlayer.
        let deadNpc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as ScriptedPuppet;
        if IsDefined(deadNpc) && IsDefined(intel) && this.IsEnabled() && GRDetection.IsEligible(deadNpc)
            && !GRDetection.IsPlayerAlly(deadNpc) && !GRIntegrations.IsDDAlly(id) {
            let killedByV: Bool = byPlayer || (IsDefined(spawner) && spawner.WasKilledByPlayer(deadNpc));
            if killedByV {
                intel.TryIntelOnDeath(deadNpc);
            }
        }
        let index: Int32 = this.FindCandidate(id);
        if index >= 0 {
            // 2026-12-05: logged, so a candidate dropped by a death event shows up (a survivor went missing with no line).
            this.Debug("Muerte: " + this.TagCandidate(this.m_candidates[index]) + " deja de seguirse (IsDead="
                + (IsDefined(deadNpc) ? (deadNpc.IsDead() ? "si" : "no") + ", vida " + FloatToStringPrec(this.GetHealthPercent(deadNpc), 1) + "%" : "no encontrado") + ")");
            ArrayErase(this.m_candidates, index);
        }
        let f: Int32 = 0;
        while f < ArraySize(this.m_fleeing) {
            if this.m_fleeing[f].entityID == id {
                ArrayErase(this.m_fleeing, f);
                ArrayErase(this.m_fleeStart, f);
                f = ArraySize(this.m_fleeing);
            }
            f += 1;
        }
        let h: Int32 = ArraySize(this.m_hiding) - 1;
        while h >= 0 {
            if this.m_hiding[h].entityID == id {
                ArrayErase(this.m_hiding, h);
            }
            h -= 1;
        }
        if this.IsEnabled() {
            this.CheckLastStanding();
        }
    }

    private func OnPlayerCombatEnded() {
        if !this.IsEnabled() {
            this.ResetFight();
            return;
        }

        if this.IsPlayerDead() {
            this.Debug("Fin de combate por muerte de V: sin huidas");
            return;
        }
        let settings: ref<GRSettings> = GRSettings.Get(this.GetGameInstance());
        let threshold: Float = Cast<Float>(settings.escapeHealthPercent);
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());

        // 2026-12-01 (RedFalcon: "ones switched to chasers should not be promoted until that is completed") - during the
        // stronghold's 100 m reset, guards about to become chasers are skipped here and kept on the fight list, so they
        // get this evaluation only when their own chase really ends (Detection's pacified rule already exempts chasers).
        let keptChasers: array<ref<GRCandidate>>;
        let i: Int32 = 0;
        while i < ArraySize(this.m_candidates) {
            let candidate: ref<GRCandidate> = this.m_candidates[i];
            let npc: ref<ScriptedPuppet>;
            if IsDefined(candidate) {
                npc = GameInstance.FindEntityByID(this.GetGameInstance(), candidate.entityID) as ScriptedPuppet;
            }
            if IsDefined(candidate) && IsDefined(spawner) && spawner.WillBecomeChaser(candidate.entityID) {
                ArrayPush(keptChasers, candidate);
                this.Debug("Fin de combate: " + this.TagCandidate(candidate) + " pasa a perseguidor, se evalua cuando termine su persecucion");
            } else if IsDefined(candidate) && this.IsScared(candidate.entityID) && !GRDetection.IsNeutralized(npc) {
                this.Debug("Fin de combate: " + this.TagCandidate(candidate) + " sigue asustado (Combat Evolved), se evalua cuando escape o se calme");
            } else if IsDefined(npc) && !npc.IsDead() && !GRDetection.IsPlayerAlly(npc) {
                candidate.health = this.GetHealthPercent(npc);
                candidate.position = npc.GetWorldPosition();
                candidate.limbsMissing = GRDetection.HasMissingLimb(npc);
                candidate.wasAware = candidate.wasAware || GRDetection.IsAwareOfPlayer(npc, GetPlayer(this.GetGameInstance()));
                // 2026-12-11 (RedFalcon: "real knockout should only count"): only a real knockout (Unconscious effect, or
                // Defeated from a non-lethal hit - see IsKnockedOut) counts. The game's "defeated" state (lethal damage
                // leaving the NPC downed at 0.1%) counts as dead: no knockout promotion and no survivor promotion.
                let unconscious: Bool = GRDetection.IsKnockedOut(npc);
                let defeated: Bool = !unconscious && ScriptedPuppet.IsDefeated(npc);
                if (unconscious || defeated) && !ArrayContains(this.m_judgedDown, candidate.entityID) {
                    if ArraySize(this.m_judgedDown) >= 64 {
                        ArrayErase(this.m_judgedDown, 0);
                    }
                    ArrayPush(this.m_judgedDown, candidate.entityID);
                }

                let msg: String = "Fin de combate: ";
                msg += this.TagCandidate(candidate);
                msg += " vida ";
                msg += FloatToString(candidate.health);
                msg += "%";
                if candidate.fleeing {
                    msg += " (huyendo)";
                }
                if defeated {
                    msg += " (derribado con arma letal: cuenta como muerto)";
                }
                if unconscious {
                    if ScriptedPuppet.IsUnconscious(npc) {
                        msg += " (inconsciente: efecto Unconscious)";
                    } else {
                        msg += this.IsNonLethalDefeat(candidate.entityID) ? " (inconsciente: derribado por golpe no letal)" : " (inconsciente: extremidades inutilizadas, Combat Evolved)";
                    }
                    if !candidate.wasAware {
                        msg += " (sigiloso, no vio a V)";
                    }
                }
                this.Debug(msg);

                // 2026-11-30 stronghold overhaul (user: "fleeing still counts for promotion" - only a
                // pure escape, V just walking away from a mook never made to flee, should stop counting
                // once that site's actual Nemeses are already all dead; a precision strike can deliberately
                // leave many mooks standing). candidate.fled already distinguishes "actively fled" (still
                // promotable) from a plain survivor, so no new state is needed to tell the two apart.
                let strongholdSys: ref<GRStronghold> = GRStronghold.Get(this.GetGameInstance());
                let clearedSiteMook: Bool = candidate.nemesisId == 0 && !candidate.fled
                    && IsDefined(spawner) && spawner.IsOwnSpawn(candidate.entityID)
                    && IsDefined(strongholdSys) && strongholdSys.IsActiveSiteCleared();
                // 2026-12-01: a stronghold "chaser" (still fighting V when the stronghold reset) is a leftover but was
                // never pacified - it gets the normal end-of-fight evaluation once the fight really ends.
                let pacified: Bool = (IsDefined(spawner) && spawner.IsLeftover(candidate.entityID) && !spawner.IsChaser(candidate.entityID) && !candidate.fled) || clearedSiteMook;
                if unconscious {
                    if !pacified && candidate.wasAware {
                        if RandRange(0, 100) < settings.knockoutChancePercent {
                            this.Promote(candidate, "knockedout");
                        } else {
                            this.Debug("Derribo: tirada fallida (" + IntToString(settings.knockoutChancePercent) + "%), no se registra: " + this.TagCandidate(candidate));
                        }
                    } else {
                        // 2026-12-05 (RedFalcon, "for easier reading"): only for ordinary NPCs. An existing Nemesis knocked
                        // out is recorded by the spawner's down record ("Nemesis #id muerto (knockout ...)") either way, so
                        // "not recorded" was false for him (Bolt #345, a minute after his knockout was recorded).
                        if !pacified && !candidate.wasAware && candidate.nemesisId == 0 {
                            this.Debug("Derribo sigiloso: no se registra (nunca vio a V, nemesisId=" + IntToString(candidate.nemesisId) + "): " + this.TagCandidate(candidate));
                        }
                    }
                } else if defeated {
                    // counted as dead (see above): nothing to promote
                } else if this.IsActivityOpen(candidate.activity) {
                    this.Debug("Fin de combate: " + this.TagCandidate(candidate) + " se queda, su actividad no esta terminada ("
                        + this.ActivityName(candidate.activity) + ")");
                } else if !pacified && !candidate.fleeing && candidate.health > 0.0 && (candidate.health <= threshold || candidate.fled) {
                    // 2026-11-24: used to promote right here, regardless of whether V could still see
                    // them - "escaped"/"fled" has finality but the NPC (and their map marker) could be
                    // standing in plain sight. Route through the same hiding/vanish tracking an active
                    // flee uses instead, so the message only fires once they're actually, truly gone.
                    let war: ref<GRWar> = GRWar.Get(this.GetGameInstance());
                    let warCrew: Bool = IsDefined(war) && war.IsWarCrew(candidate.entityID);
                    if warCrew || (IsDefined(spawner) && spawner.IsRunningEncounterCrew(candidate.entityID)) {
                        if !IsDefined(this.FindDeferred(candidate.entityID)) {
                            ArrayPush(this.m_deferred, candidate);
                            ArrayPush(this.m_deferredWar, warCrew);
                            this.Debug("Fin de combate: " + this.TagCandidate(candidate) + " herido/huyo en un encuentro en curso, se evalua al terminar el encuentro");
                        }
                    } else {
                        // 2026-12-05: game spawns too (they used to be sent running, as we couldn't remove them).
                        if !IsDefined(this.FindHiding(candidate.entityID)) {
                            candidate.unseen = 0.0;
                            candidate.graceAt = 0.0;
                            candidate.atStronghold = IsDefined(spawner) && spawner.IsStrongholdActive();
                            ArrayPush(this.m_hiding, candidate);
                            this.Debug("Fin de combate: " + this.TagCandidate(candidate) + " queda en seguimiento hasta perderse de vista de verdad");
                        }
                    }
                }
            } else if IsDefined(candidate) && !IsDefined(npc) && !candidate.fleeing && !candidate.ddSpawn
                && !(IsDefined(spawner) && spawner.IsOwnSpawn(candidate.entityID)) {
                // 2026-12-05 (RedFalcon: "yes"): V ran off and combat only ended ~40 s later, after the game had unloaded
                // the hurt survivors (three Scavengers, "no se encuentra en el mundo"). Judge a game spawn on his last
                // known state (health is refreshed on every hit): hurt or fled -> he got away, promoted now (same as a
                // tracked survivor the game unloads). 0.2% or less (0.1% stored as a float) is most likely knocked out (non-lethal leaves 0.1%),
                // which can't be checked once he's unloaded, so he's skipped. Own spawns are left to GRSpawner.
                if candidate.health <= 0.2 {
                    this.Debug("Fin de combate: " + this.TagCandidate(candidate) + " ya descargado con vida " + FloatToStringPrec(candidate.health, 1)
                        + "% (probablemente derribado), se omite");
                } else if this.IsActivityOpen(candidate.activity) {
                    this.Debug("Fin de combate: " + this.TagCandidate(candidate) + " ya descargado, su actividad no esta terminada: no cuenta como huida");
                } else if candidate.health <= threshold || candidate.fled {
                    this.Debug("Fin de combate: " + this.TagCandidate(candidate) + " ya descargado por el juego con vida " + FloatToStringPrec(candidate.health, 1)
                        + "%: se escapo, se asciende");
                    this.PromoteGone(candidate);
                } else {
                    this.Debug("Fin de combate: " + this.TagCandidate(candidate) + " ya descargado con vida " + FloatToStringPrec(candidate.health, 1) + "%, no herido: se omite");
                }
            } else if IsDefined(candidate) {
                // 2026-12-05 (RedFalcon: a Scavenger left standing at 12% with a non-lethal gun was never evaluated):
                // say why a candidate is skipped here instead of dropping it silently.
                this.Debug("Fin de combate: " + this.TagCandidate(candidate) + " se omite ("
                    + (!IsDefined(npc) ? "no se encuentra en el mundo" : npc.IsDead() ? "muerto" : "aliado de V") + ")");
            }
            i += 1;
        }
        this.ResetFight();
        for kept in keptChasers {
            ArrayPush(this.m_candidates, kept);
        }
    }

    private func GetLookAtNPC() -> ref<ScriptedPuppet> {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        let target: ref<ScriptedPuppet> = GameInstance.GetTargetingSystem(this.GetGameInstance()).GetLookAtObject(player, false, false) as ScriptedPuppet;
        if !GRDetection.IsEligible(target) {
            GRLog("Debug: el objetivo no es un pandillero valido");
            return null;
        }
        return target;
    }

    public func DebugPromoteLookAt() -> Bool {
        let target: ref<ScriptedPuppet> = this.GetLookAtNPC();
        if !IsDefined(target) {
            return false;
        }
        this.Promote(this.MakeCandidate(target), "debug");
        return true;
    }

    public func DebugFleeLookAt() -> Bool {
        let target: ref<ScriptedPuppet> = this.GetLookAtNPC();
        if !IsDefined(target) {
            return false;
        }
        this.AddCombatant(target.GetEntityID());
        this.MakeFleeMode(target, this.m_fleeMode, "debug");
        return true;
    }

    // Returns a readable summary instead of just logging, so it's visible on the dev overlay
    // (GR.lastAction) without needing Debug Log/On-Screen Debug enabled first.
    public func DebugWeaponLookAt() -> String {
        let target: ref<ScriptedPuppet> = this.GetLookAtNPC();
        if !IsDefined(target) {
            return "sin objetivo valido";
        }
        return "Der: " + this.DescribeWeaponSlot(target, t"AttachmentSlots.WeaponRight")
            + " | Izq: " + this.DescribeWeaponSlot(target, t"AttachmentSlots.WeaponLeft")
            + " | miembro perdido=" + (GRDetection.HasMissingLimb(target) ? "si" : "no");
    }

    private func DescribeWeaponSlot(npc: ref<ScriptedPuppet>, slot: TweakDBID) -> String {
        let item: wref<ItemObject> = GameInstance.GetTransactionSystem(this.GetGameInstance()).GetItemInSlot(npc, slot);
        if !IsDefined(item) {
            return "vacio";
        }
        let itemType: gamedataItemType = RPGManager.GetItemType(item.GetItemData().GetID());
        let isFistsLike: Bool = GRDetection.IsNotARealWeapon(itemType);
        return EnumValueToString("gamedataItemType", Cast<Int64>(EnumInt(itemType))) + (isFistsLike ? " (no cuenta)" : " (arma real)");
    }

    private func PromoteFled(candidate: ref<GRCandidate>) {
        this.Promote(candidate, candidate.limbsMissing ? "fleddismembered" : "fled");
    }

    // Single "this candidate is truly gone now" promotion point - shared by every path that used to
    // promote as soon as a flee/escape started, before the NPC (and their map marker) had actually left
    // the world. Reported 2026-11-24: "fled"/"escaped" sounds final but the NPC could still be standing
    // right in front of V. candidate.fled tells apart an active flee (set the instant MakeFleeMode starts
    // one, regardless of own-spawn/native/flash) from a plain low-health survivor at combat end who was
    // never actually made to flee (the old "escaped" case).
    private func PromoteGone(candidate: ref<GRCandidate>) {
        if candidate.calmRetreat {
            this.Debug("Retirada completa, sin promocion: " + this.TagCandidate(candidate));
            return;
        }
        if GRDetection.HasId(this.m_dryFledIds, candidate.entityID) {
            this.Debug("Escapo sin municion, sin promocion: " + this.TagCandidate(candidate));
            return;
        }
        if candidate.downed {
            this.Debug("Sin promocion: estaba derribado cuando el juego lo descargo (" + this.TagCandidate(candidate) + ")");
            return;
        }
        if candidate.fled {
            this.PromoteFled(candidate);
        } else {
            this.Promote(candidate, candidate.limbsMissing ? "escapeddismembered" : "escaped");
        }
    }

    private func Promote(candidate: ref<GRCandidate>, origin: String) {
        if this.WasPromoted(candidate.entityID) {
            return;
        }
        if ArrayContains(this.m_trunkedIds, candidate.entityID) {
            this.Debug("Sin promocion: " + this.TagCandidate(candidate) + " esta en un maletero (cuenta como muerto)");
            return;
        }
        let calledOffSpawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        if IsDefined(calledOffSpawner) && calledOffSpawner.WasCalledOff(candidate.entityID) {
            this.Debug("Sin promocion: " + this.TagCandidate(candidate) + " cancelo la emboscada (nunca vio a V)");
            return;
        }
        ArrayPush(this.m_promoted, candidate.entityID);
        let crewSpawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        if IsDefined(crewSpawner) {
            crewSpawner.CrewLost(candidate.entityID, "nemesis");
        }

        let evt: ref<GRNemesisEvent> = new GRNemesisEvent();
        evt.origin = origin;
        evt.nemesisId = candidate.nemesisId;
        evt.gang = candidate.gang;
        evt.recordID = TDBID.ToStringDEBUG(candidate.recordID);
        evt.appearance = NameToString(candidate.appearance);
        evt.gender = NameToString(candidate.gender);
        evt.health = candidate.health;
        evt.posX = candidate.position.X;
        evt.posY = candidate.position.Y;
        evt.posZ = candidate.position.Z;
        evt.limbsMissing = candidate.limbsMissing;
        evt.atStronghold = candidate.atStronghold;
        evt.chasedOff = candidate.chasedOff;
        evt.entityID = candidate.entityID;
        if Equals(origin, "knockedout") {
            let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
            if IsDefined(spawner) {
                evt.ownSpawn = spawner.IsOwnSpawn(candidate.entityID);
            }
        }
        ArrayPush(this.m_pending, evt);
        GRLog("Nuevo Nemesis (" + origin + "): " + evt.gang + " " + evt.recordID);
    }

    public func GetPendingCount() -> Int32 {
        return ArraySize(this.m_pending);
    }

    public func GetPending(index: Int32) -> ref<GRNemesisEvent> {
        return this.m_pending[index];
    }

    public func ClearPending() {
        ArrayClear(this.m_pending);
    }

    // Lua (createNemesis): a knockout promotion made Nemesis `nemesisId` out of the body in `evt`.
    public func LinkPromotion(evt: ref<GRNemesisEvent>, nemesisId: Int32) {
        if !IsDefined(evt) || nemesisId <= 0 || !EntityID.IsDefined(evt.entityID) {
            return;
        }
        ArrayPush(this.m_linkBodies, evt.entityID);
        ArrayPush(this.m_linkIds, nemesisId);
        if ArraySize(this.m_linkBodies) > 32 {
            ArrayErase(this.m_linkBodies, 0);
            ArrayErase(this.m_linkIds, 0);
        }
    }

    // GRSpawner.OnBodyTrunked: V put this body in a trunk.
    public func OnBodyTrunked(id: EntityID) {
        if !ArrayContains(this.m_trunkedIds, id) {
            ArrayPush(this.m_trunkedIds, id);
            if ArraySize(this.m_trunkedIds) > 32 {
                ArrayErase(this.m_trunkedIds, 0);
            }
        }
        let i: Int32 = ArraySize(this.m_linkBodies) - 1;
        while i >= 0 {
            if Equals(this.m_linkBodies[i], id) {
                ArrayPush(this.m_trunkedNemesisIds, this.m_linkIds[i]);
                GRDebugLog(this.GetGameInstance(), "Maletero: el ascenso por derribo de " + EntityID.ToDebugString(id) + " (Nemesis #" + IntToString(this.m_linkIds[i]) + ") se anula: cuenta como muerto", "Detection");
                ArrayErase(this.m_linkBodies, i);
                ArrayErase(this.m_linkIds, i);
            }
            i -= 1;
        }
    }

    public func GetTrunkedNemesisCount() -> Int32 {
        return ArraySize(this.m_trunkedNemesisIds);
    }

    public func GetTrunkedNemesis(index: Int32) -> Int32 {
        return this.m_trunkedNemesisIds[index];
    }

    public func ClearTrunkedNemeses() {
        ArrayClear(this.m_trunkedNemesisIds);
    }

    public func GetDisposeCount() -> Int32 {
        return ArraySize(this.m_disposeQueue);
    }

    public func GetDispose(index: Int32) -> EntityID {
        return this.m_disposeQueue[index];
    }

    public func ClearDisposeQueue() {
        ArrayClear(this.m_disposeQueue);
    }

    public func GetFightGangs() -> String {
        let result: String = "";
        for combatant in this.m_combatants {
            let npc: ref<ScriptedPuppet> = this.FindPuppet(combatant);
            if IsDefined(npc) {
                let gang: String = GRDetection.GetGang(npc);
                if StrLen(gang) > 0 && !StrContains(result, gang) {
                    result += (StrLen(result) > 0 ? "," : "") + gang;
                }
            }
        }
        return result;
    }

    public func GetCandidateCount() -> Int32 {
        return ArraySize(this.m_candidates);
    }

    public func CanNotify() -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        if !IsDefined(player) {
            return false;
        }
        let tier: Int32 = player.GetPlayerStateMachineBlackboard().GetInt(GetAllBlackboardDefs().PlayerStateMachine.HighLevel);
        if tier >= 3 && tier <= 5 {
            return false;
        }
        if GameInstance.GetBlackboardSystem(gi).Get(GetAllBlackboardDefs().UI_System).GetBool(GetAllBlackboardDefs().UI_System.IsInMenu) {
            return false;
        }
        let bd: ref<BraindanceSystem> = GameInstance.GetScriptableSystemsContainer(gi).Get(n"BraindanceSystem") as BraindanceSystem;
        if IsDefined(bd) && bd.GetIsInBraindance() {
            return false;
        }
        return true;
    }

    public func Notify(text: String) {
        let settings: ref<GRSettings> = GRSettings.Get(this.GetGameInstance());
        if !IsDefined(settings) || !settings.notifyCenter {
            GameInstance.GetActivityLogSystem(this.GetGameInstance()).AddLog(text);
            return;
        }
        let msg: SimpleScreenMessage;
        msg.isShown = true;
        msg.duration = 6.0;
        msg.message = text;
        let defs = GetAllBlackboardDefs();
        GameInstance.GetBlackboardSystem(this.GetGameInstance()).Get(defs.UI_Notifications).SetVariant(defs.UI_Notifications.WarningMessage, ToVariant(msg), true);
    }
}

public class GRDetectionCall extends DelayCallback {
    public let gi: GameInstance;
    public let kind: Int32;
    public let entityID: EntityID;

    public static func PlayerHitNPC() -> Int32 { return 0; }
    public static func NPCDeath() -> Int32 { return 2; }
    public static func CombatEnded() -> Int32 { return 3; }
    public static func RunFlee() -> Int32 { return 4; }
    public static func Vanish() -> Int32 { return 5; }
    public static func Unblind() -> Int32 { return 6; }
    public static func NPCDeathByV() -> Int32 { return 7; }
    public static func PlayerTakedownNPC() -> Int32 { return 8; }
    public static func RunDisarmedFlee() -> Int32 { return 9; }
    public static func DespawnVanished() -> Int32 { return 10; }
    public static func VerifyVanished() -> Int32 { return 11; }
    public static func Scared() -> Int32 { return 12; }

    public static func Send(gi: GameInstance, kind: Int32, id: EntityID) {
        GRDetectionCall.SendDelayed(gi, kind, id, 0.0);
    }

    public static func SendDelayed(gi: GameInstance, kind: Int32, id: EntityID, delay: Float) {
        let call: ref<GRDetectionCall> = new GRDetectionCall();
        call.gi = gi;
        call.kind = kind;
        call.entityID = id;
        GameInstance.GetDelaySystem(gi).DelayCallback(call, delay, false);
    }

    public func Call() -> Void {
        let det: ref<GRDetection> = GRDetection.Get(this.gi);
        if IsDefined(det) {
            det.HandleCall(this.kind, this.entityID);
        }
    }
}

public class GRKilledVCheck extends DelayCallback {
    public let gi: GameInstance;
    public let evt: ref<GRNemesisEvent>;

    public func Call() -> Void {
        let det: ref<GRDetection> = GRDetection.Get(this.gi);
        if IsDefined(det) {
            det.ConfirmKilledV(this.evt);
        }
    }
}

public func GRBlindEffect() -> TweakDBID {
    let glitch: TweakDBID = t"AIQuickHackStatusEffect.HackBlind";
    if IsDefined(TweakDBInterface.GetStatusEffectRecord(glitch)) {
        return glitch;
    }
    return t"BaseStatusEffect.Blind";
}

@addMethod(ReactionManagerComponent)
public func GRForceFlee(threat: ref<GameObject>) -> Bool {
    let owner: ref<GameObject> = this.GetOwner();
    if !IsDefined(owner) || !IsDefined(threat) {
        return false;
    }
    let game: GameInstance = owner.GetGame();
    this.DeactiveLookAt();
    GameInstance.GetDelaySystem(game).CancelDelay(this.m_resetReactionDataID);
    let reaction: ref<AIReactionData> = new AIReactionData();
    reaction.reactionBehaviorName = gamedataOutput.Flee;
    reaction.stimTarget = threat;
    reaction.stimSource = threat.GetWorldPosition();
    reaction.stimType = gamedataStimType.Terror;
    reaction.stimRecord = GameInstance.GetStimuliSystem(game).GetStimRecord(gamedataStimType.Terror);
    reaction.reactionPriority = 9;
    reaction.reactionBehaviorAIPriority = 7.0;
    reaction.skipInitialAnimation = true;
    if this.IsInPendingBehavior() {
        reaction.validTillTimeStamp = EngineTime.ToFloat(GameInstance.GetSimTime(game)) + 10.0;
        this.m_pendingReaction = reaction;
        this.m_desiredReaction = null;
        return true;
    }
    this.m_desiredReaction = reaction;
    let trigger: ref<StimuliEvent> = new StimuliEvent();
    trigger.SetStimType(gamedataStimType.Invalid);
    trigger.name = n"triggerReaction";
    owner.QueueEvent(trigger);
    NPCPuppet.ChangeHighLevelState(owner, gamedataNPCHighLevelState.Fear);
    AnimationControllerComponent.SetAnimWrapperWeightOnOwnerAndItems(owner, n"panic", 1.0);
    if !this.m_fearLocomotionWrapper {
        AnimationControllerComponent.SetAnimWrapperWeightOnOwnerAndItems(owner, this.GetRandomFearLocomotionAnimWrapper(3), 1.0);
        this.m_fearLocomotionWrapper = true;
    }
    return true;
}

// 2026-12-05: same as GRForceFlee but the game's "fear in place" behavior (crouch/cower where it stands) instead of
// running. Used for a game-spawned fleer that got away, so it stays out there instead of running back.
@addMethod(ReactionManagerComponent)
public func GRForceFearInPlace(threat: ref<GameObject>) -> Bool {
    let owner: ref<GameObject> = this.GetOwner();
    if !IsDefined(owner) || !IsDefined(threat) {
        return false;
    }
    let game: GameInstance = owner.GetGame();
    GameInstance.GetDelaySystem(game).CancelDelay(this.m_resetReactionDataID);
    let reaction: ref<AIReactionData> = new AIReactionData();
    reaction.reactionBehaviorName = gamedataOutput.FearInPlace;
    reaction.stimTarget = threat;
    reaction.stimSource = threat.GetWorldPosition();
    reaction.stimType = gamedataStimType.Terror;
    reaction.stimRecord = GameInstance.GetStimuliSystem(game).GetStimRecord(gamedataStimType.Terror);
    reaction.reactionPriority = 9;
    reaction.reactionBehaviorAIPriority = 7.0;
    reaction.skipInitialAnimation = false;
    if this.IsInPendingBehavior() {
        reaction.validTillTimeStamp = EngineTime.ToFloat(GameInstance.GetSimTime(game)) + 10.0;
        this.m_pendingReaction = reaction;
        this.m_desiredReaction = null;
        return true;
    }
    this.m_desiredReaction = reaction;
    let trigger: ref<StimuliEvent> = new StimuliEvent();
    trigger.SetStimType(gamedataStimType.Invalid);
    trigger.name = n"triggerReaction";
    owner.QueueEvent(trigger);
    NPCPuppet.ChangeHighLevelState(owner, gamedataNPCHighLevelState.Fear);
    return true;
}

@addMethod(ReactionManagerComponent)
public func GRStopFlee() -> Void {
    this.m_desiredReaction = null;
    this.m_pendingReaction = null;
    this.ResetAllFearAnimWrappers();
    let blackboard: ref<IBlackboard> = this.GetPuppetReactionBlackboard();
    if IsDefined(blackboard) {
        blackboard.SetBool(GetAllBlackboardDefs().PuppetReaction.exitReactionFlag, true);
    }
}

// True if the game's walking map has a path from `from` that ends by `to`.
public func GRCanWalk(gi: GameInstance, from: Vector4, to: Vector4) -> Bool {
    let nav: ref<NavigationSystem> = GameInstance.GetNavigationSystem(gi);
    if !IsDefined(nav) {
        return true;
    }
    let path: ref<NavigationPath> = nav.CalculatePathOnlyHumanNavmesh(from, to, NavGenAgentSize.Human, 1.0);
    if !IsDefined(path) || ArraySize(path.path) < 2 {
        return false;
    }
    let last: Vector4 = path.path[ArraySize(path.path) - 1];
    return Vector4.Distance(last, to) < 3.0;
}

// 2026-12-29 (convoy war #655, RedFalcon: "that did not go well"): a move order to a point the NPC can't walk to makes the
// game TELEPORT him there after a few seconds (runner sent 999 m "straight" stood exactly there 4 s later; crews sent 25 m
// away landed 25 m off behind walls; ~20 cases in the log since 2026-12-11). So an order of 10+ m only goes to a point he can
// reach: the target itself, else walkable ground up to 60 m off toward it, else no order (zero vector).
public func GRReachableToward(npc: ref<GameObject>, to: Vector4) -> Vector4 {
    let gi: GameInstance = npc.GetGame();
    let from: Vector4 = npc.GetWorldPosition();
    let total: Float = Vector4.Distance2D(from, to);
    if total < 10.0 {
        return to;
    }
    let nav: ref<NavigationSystem> = GameInstance.GetNavigationSystem(gi);
    if !IsDefined(nav) {
        return to;
    }
    let ground: Vector4 = nav.GetNearestNavmeshPointBelowOnlyHumanNavmesh(to + new Vector4(0.0, 0.0, 2.0, 0.0), 2.0, 6);
    if GRCanWalk(gi, from, Vector4.IsZero(ground) ? to : ground) {
        return to;
    }
    let ahead: Vector4 = to - from;
    ahead.Z = 0.0;
    ahead.W = 0.0;
    ahead = Vector4.Normalize(ahead);
    let steps: array<Float> = [60.0, 35.0, 18.0, 9.0];
    let angles: array<Float> = [0.0, 25.0, -25.0, 50.0, -50.0, 75.0, -75.0];
    for step in steps {
        if step < total {
            for angle in angles {
                let dir: Vector4 = Vector4.RotateAxis(ahead, new Vector4(0.0, 0.0, 1.0, 0.0), angle / 180.0 * Pi());
                let pos: Vector4 = nav.GetNearestNavmeshPointBelowOnlyHumanNavmesh(from + dir * step + new Vector4(0.0, 0.0, 2.0, 0.0), 2.0, 6);
                if !Vector4.IsZero(pos) && AbsF(pos.Z - from.Z) < 6.0 && Vector4.Distance2D(pos, from) > 5.0 && GRCanWalk(gi, from, pos) {
                    return pos;
                }
            }
        }
    }
    return Vector4.EmptyVector();
}

public func GRMoveTo(puppet: ref<NPCPuppet>, goal: Vector4, type: moveMovementType, distance: Float) {
    if !IsDefined(puppet) || !IsDefined(puppet.GetAIControllerComponent()) || Vector4.IsZero(goal) {
        return;
    }
    let pos: Vector4 = GRReachableToward(puppet, goal);
    if Vector4.IsZero(pos) {
        GRLog("Orden de moverse sin destino alcanzable a pie, no se envia: " + TDBID.ToStringDEBUG(puppet.GetRecordID()) + " (destino a "
            + IntToString(Cast<Int32>(Vector4.Distance2D(puppet.GetWorldPosition(), goal))) + " m)");
        return;
    }
    let wp: WorldPosition;
    WorldPosition.SetVector4(wp, pos);
    let target: AIPositionSpec;
    AIPositionSpec.SetWorldPosition(target, wp);
    let move: ref<AIMoveToCommand> = new AIMoveToCommand();
    move.movementTarget = target;
    move.movementType = type;
    move.ignoreNavigation = false;
    move.finishWhenDestinationReached = true;
    move.desiredDistanceFromTarget = distance;
    puppet.GetAIControllerComponent().SendCommand(move);
}

public func GRAwayFrom(npc: ref<GameObject>, player: ref<GameObject>, distance: Float) -> Vector4 {
    let offset: Vector4 = npc.GetWorldPosition() - player.GetWorldPosition();
    offset.Z = 0.0;
    if Vector4.Length(offset) < 0.5 {
        offset = player.GetWorldForward();
    }
    let away: Vector4 = Vector4.Normalize(offset);
    let from: Vector4 = npc.GetWorldPosition();
    let nav: ref<NavigationSystem> = GameInstance.GetNavigationSystem(npc.GetGame());
    let scales: array<Float> = [1.0, 0.7, 0.45];
    let angles: array<Float> = [0.0, 30.0, -30.0, 60.0, -60.0];
    // On foot: the first point he can walk to; if none, the first one on the walking map (GRMoveTo then shortens it).
    let onFoot: Bool = IsDefined(npc as ScriptedPuppet);
    let unreached: Vector4 = Vector4.EmptyVector();
    if IsDefined(nav) {
        for scale in scales {
            for angle in angles {
                let dir: Vector4 = Vector4.RotateAxis(away, new Vector4(0.0, 0.0, 1.0, 0.0), angle / 180.0 * Pi());
                let raw: Vector4 = from + dir * (distance * scale);
                let pos: Vector4 = nav.GetNearestNavmeshPointBelowOnlyHumanNavmesh(raw + new Vector4(0.0, 0.0, 2.0, 0.0), 2.0, 6);
                if !Vector4.IsZero(pos) && AbsF(pos.Z - from.Z) < 6.0 {
                    if !onFoot || GRCanWalk(npc.GetGame(), from, pos) {
                        return pos;
                    }
                    if Vector4.IsZero(unreached) {
                        unreached = pos;
                    }
                }
            }
        }
    }
    if !Vector4.IsZero(unreached) {
        return unreached;
    }
    GRLog("Alejarse de V: sin destino valido en el navmesh, no se mueve (a " + FloatToString(Vector4.Distance(from, player.GetWorldPosition())) + " m de V)");
    return Vector4.EmptyVector();
}

// Badlands plateau north of the Corpo Plaza border, well outside normal player reach (2D terrain/no real navmesh there).
// Fixed destination for disappearing a hiding, non-own-spawn NPC we can't safely delete outright - see NOTES.md.
public func GRHidingDespawnSpot() -> Vector4 {
    return new Vector4(4256.35, 1178.81, 146.85, 1.0);
}

public func GRVecStr(v: Vector4) -> String {
    return FloatToStringPrec(v.X, 1) + ", " + FloatToStringPrec(v.Y, 1) + ", " + FloatToStringPrec(v.Z, 1);
}

public func GRSafeTeleportSpot(npc: ref<GameObject>, player: ref<PlayerPuppet>, distance: Float, out spot: Vector4) -> Bool {
    let gi: GameInstance = npc.GetGame();
    let nav: ref<NavigationSystem> = GameInstance.GetNavigationSystem(gi);
    let spawner: ref<GRSpawner> = GRSpawner.Get(gi);
    if !IsDefined(nav) || !IsDefined(spawner) {
        GRLog("Huida con flash: sin sistema de navegacion, no se teletransporta");
        return false;
    }
    let offset: Vector4 = npc.GetWorldPosition() - player.GetWorldPosition();
    offset.Z = 0.0;
    if Vector4.Length(offset) < 0.5 {
        offset = player.GetWorldForward();
    }
    let away: Vector4 = Vector4.Normalize(offset);
    let from: Vector4 = npc.GetWorldPosition();
    let scales: array<Float> = [1.0, 0.7, 0.45];
    let angles: array<Float> = [0.0, 30.0, -30.0, 60.0, -60.0];
    let fails: array<Int32> = [0, 0, 0, 0, 0];
    for scale in scales {
        for angle in angles {
            let dir: Vector4 = Vector4.RotateAxis(away, new Vector4(0.0, 0.0, 1.0, 0.0), angle / 180.0 * Pi());
            let raw: Vector4 = from + dir * (distance * scale);
            let pos: Vector4 = nav.GetNearestNavmeshPointBelowOnlyHumanNavmesh(raw + new Vector4(0.0, 0.0, 2.0, 0.0), 2.0, 6);
            if Vector4.IsZero(pos) {
                fails[0] += 1;
            } else {
                if AbsF(pos.Z - from.Z) > 3.0 {
                    fails[1] += 1;
                } else {
                    if !spawner.IsClearSpot(pos) {
                        fails[2] += 1;
                    } else {
                        if spawner.HasLineOfSight(player, pos) {
                            fails[3] += 1;
                        } else {
                            let walkable: Bool = false;
                            let path: ref<NavigationPath> = nav.CalculatePathOnlyHumanNavmesh(from, pos, NavGenAgentSize.Human, 1.0);
                            if IsDefined(path) && ArraySize(path.path) >= 2 {
                                let last: Vector4 = path.path[ArraySize(path.path) - 1];
                                walkable = Vector4.Distance(last, pos) < 3.0 && path.CalculateLength() < Vector4.Distance(from, pos) * 2.0 + 10.0;
                            }
                            if !walkable {
                                fails[4] += 1;
                            } else {
                                spot = pos;
                                return true;
                            }
                        }
                    }
                }
            }
        }
    }
    GRLog("Huida con flash: puntos descartados, sin destino seguro; no se teletransporta (sin navmesh=" + IntToString(fails[0])
        + ", otro piso=" + IntToString(fails[1]) + ", pared=" + IntToString(fails[2]) + ", a la vista=" + IntToString(fails[3])
        + ", sin camino=" + IntToString(fails[4]) + ")");
    return false;
}


@wrapMethod(HitReactionComponent)
public func EvaluateHit(newHitEvent: ref<gameHitEvent>) -> Void {
    // 2026-12-23: out of the idle pose before the game picks the hit reaction (in a pose it only plays a twitch).
    let posedNpc: ref<NPCPuppet> = IsDefined(newHitEvent) ? newHitEvent.target as NPCPuppet : null;
    if IsDefined(posedNpc) {
        GRBreakPose(posedNpc, "golpe");
    }
    wrappedMethod(newHitEvent);
    if !IsDefined(newHitEvent) || !IsDefined(newHitEvent.attackData) {
        return;
    }

    if IsDefined(newHitEvent.attackData.GetInstigator() as PlayerPuppet) {
        let npc: ref<ScriptedPuppet> = newHitEvent.target as ScriptedPuppet;
        if IsDefined(npc) && GRDetection.IsEligible(npc) {
            GRDetectionCall.Send(npc.GetGame(), GRDetectionCall.PlayerHitNPC(), npc.GetEntityID());
        }
    }
}

@wrapMethod(LocomotionTakedownEvents)
private final func DefeatTarget(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>, activator: wref<GameObject>, target: wref<GameObject>, effectName: CName, effectTag: CName) -> Void {
    wrappedMethod(stateContext, scriptInterface, activator, target, effectName, effectTag);
    let npc: ref<ScriptedPuppet> = target as ScriptedPuppet;
    if IsDefined(npc) && IsDefined(activator as PlayerPuppet) && GRDetection.IsEligible(npc) {
        let nonLethal: Bool = StrContains(NameToString(effectTag), "Unconscious");
        GRDetectionCall.Send(npc.GetGame(), nonLethal ? GRDetectionCall.PlayerTakedownNPC() : GRDetectionCall.PlayerHitNPC(), npc.GetEntityID());
    }
}

@wrapMethod(NPCPuppet)
protected cb func OnDeath(evt: ref<gameDeathEvent>) -> Bool {
    // 2026-12-11: a Blackwall kill is permanent, like a decapitation (GRSpawner.MarkBlackwall). Checked before the
    // vanilla handler so the body still carries its effects.
    let blackwall: String = this.GRBlackwallMarker();
    if StrLen(blackwall) > 0 {
        let bwSpawner: ref<GRSpawner> = GRSpawner.Get(this.GetGame());
        if IsDefined(bwSpawner) {
            bwSpawner.MarkBlackwall(this.GetEntityID(), blackwall);
        }
    }
    let byPlayer: Bool = IsDefined(evt) && IsDefined(evt.instigator) && evt.instigator.IsPlayer();
    GRDetectionCall.Send(this.GetGame(), byPlayer ? GRDetectionCall.NPCDeathByV() : GRDetectionCall.NPCDeath(), this.GetEntityID());
    let result: Bool = wrappedMethod(evt);
    GRBreakPose(this, "muerte");
    return result;
}

// Stronghold guards only: GRSpawner ignores anyone who isn't in its pose loop.
public func GRBreakPose(npc: ref<NPCPuppet>, why: String) -> Void {
    let spawner: ref<GRSpawner> = GRSpawner.Get(npc.GetGame());
    if IsDefined(spawner) {
        spawner.BreakPoseNow(npc, why);
    }
}

// V hurt by their own landing (comes before OnDeath).
@wrapMethod(ScriptedPuppet)
protected cb func OnDamageReceived(evt: ref<gameDamageReceivedEvent>) -> Bool {
    if this.IsPlayer() && IsDefined(evt) && IsDefined(evt.hitEvent) && IsDefined(evt.hitEvent.attackData) {
        let det: ref<GRDetection> = GRDetection.Get(this.GetGame());
        let source: ref<GameObject> = evt.hitEvent.attackData.GetInstigator();
        let npc: ref<ScriptedPuppet> = source as ScriptedPuppet;
        if IsDefined(det) && IsDefined(npc) && !npc.IsPlayer() {
            det.NoteHurtPlayer(npc, this);
        }
        let attack: ref<IAttack> = evt.hitEvent.attackData.GetAttackDefinition();
        if IsDefined(det) && IsDefined(attack) && Equals(evt.hitEvent.attackData.GetAttackType(), gamedataAttackType.PressureWave) {
            let record: ref<Attack_Record> = attack.GetRecord();
            if IsDefined(record) {
                let id: TweakDBID = record.GetID();
                if id == t"Attacks.DeathLanding" || id == t"Attacks.VeryHardLanding" || id == t"Attacks.HardLanding" {
                    det.NoteFallHurtPlayer();
                }
            }
        }
    }
    return wrappedMethod(evt);
}

@wrapMethod(PlayerPuppet)
protected cb func OnCarHitPlayer(evt: ref<OnCarHitPlayer>) -> Bool {
    let det: ref<GRDetection> = GRDetection.Get(this.GetGame());
    if IsDefined(det) && IsDefined(evt) {
        det.NoteCarHitPlayer(evt.carId);
    }
    return wrappedMethod(evt);
}

@wrapMethod(PlayerPuppet)
protected cb func OnDeath(evt: ref<gameDeathEvent>) -> Bool {
    let det: ref<GRDetection> = GRDetection.Get(this.GetGame());
    if IsDefined(det) {
        let killer: ref<GameObject>;
        if IsDefined(evt) {
            killer = evt.instigator;
        }
        det.OnPlayerKilled(this, killer);
    }
    return wrappedMethod(evt);
}

@wrapMethod(PlayerPuppet)
protected cb func OnCombatStateChanged(newState: Int32) -> Bool {
    let wasInCombat: Bool = this.IsInCombat();
    let result: Bool = wrappedMethod(newState);
    if wasInCombat && newState != 1 {
        GRDetectionCall.Send(this.GetGame(), GRDetectionCall.CombatEnded(), this.GetEntityID());
    }
    return result;
}

// 2026-12-11: see GRDetection.RecordNonLethalDefeat. Runs after vanilla has applied Unconscious / Defeated.
@wrapMethod(NPCPuppet)
protected cb func OnPotentialDeath(evt: ref<gamePotentialDeathEvent>) -> Bool {
    let result: Bool = wrappedMethod(evt);
    if !this.IsDead() && !ScriptedPuppet.IsUnconscious(this) && ScriptedPuppet.IsDefeated(this) && this.SearchForNonlethalFlag() {
        let det: ref<GRDetection> = GRDetection.Get(this.GetGame());
        if IsDefined(det) {
            det.RecordNonLethalDefeat(this.GetEntityID());
        }
    }
    return result;
}

// 2026-12-11: which Blackwall marker (if any) is on this NPC. Vanilla picks the Blackwall brain-melt death animation from
// a status effect tagged BlackwallBrainMeltDeathAnimation (aiDeathReactionTask); the Blackwall remote takedown marks its
// target with BlackwallMark; Blackwall quickhacks are actions named "...BlackWall". The last two checks catch any applied
// effect or the last hit's attack whose record name contains "blackwall". Empty = none.
@addMethod(NPCPuppet)
public final func GRBlackwallMarker() -> String {
    if StatusEffectSystem.ObjectHasStatusEffectWithTag(this, n"BlackwallBrainMeltDeathAnimation") {
        return "efecto de muerte Blackwall";
    }
    if StatusEffectSystem.ObjectHasStatusEffectWithTag(this, n"BlackwallMark") {
        return "marca Blackwall";
    }
    for effect in StatusEffectHelper.GetAppliedEffects(this) {
        let record: wref<StatusEffect_Record> = IsDefined(effect) ? effect.GetRecord() : null;
        if IsDefined(record) {
            let name: String = TDBID.ToStringDEBUG(record.GetID());
            if StrContains(StrLower(name), "blackwall") {
                return "efecto " + name;
            }
        }
    }
    let attack: ref<Attack_GameEffect_Record> = this.GetLastHitAttackRecord();
    if IsDefined(attack) {
        let attackName: String = TDBID.ToStringDEBUG(attack.GetID());
        if StrContains(StrLower(attackName), "blackwall") {
            return "ataque " + attackName;
        }
    }
    return "";
}
