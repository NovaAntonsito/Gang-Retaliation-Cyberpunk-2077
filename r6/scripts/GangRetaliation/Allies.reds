module GangRetaliation

// 2026-12-15 (RedFalcon: "build it to match the specific cop. so a ncpd raid would only trigger other ncpd even if
// militech is there. its how corps work. can we extend that to gangs too. so if ncpd or tyger claws are chasing 6th
// street and there are other 6th street, or other tyger claws, they all get pulled into the action?"):
// while a two-sided GR fight runs (raid / car hunt / convoy war from GRSpawner.TickRaid, on-foot skirmish from
// GRWar.Tick), game-spawned NPCs within 50 m of the fight whose affiliation matches one side's faction join that side:
// hostile both ways to every NPC of the other side (GR's own and other recruits), plus a threat + combat stim if idle.
// A side's faction = the affiliation of its first alive NPC (gang roster copies carry their gang, gr_ncpd_hunt_* NCPD,
// Militech / kurtz_* records Militech / Barghest). Only an exact match joins: an NCPD hunt pulls in NCPD, not Militech.
// Skipped: quest NPCs, crowd / civilians, the downed, and GR's own roster spawns elsewhere (".gr_" and
// spawned by us; a street group handed to another gang wears a ".gr_" record too, but belongs to the game).
// Per-NPC attitudes only: no attitude-group change, nothing saved.
public class GRAllies extends ScriptableSystem {
    private let m_key: EntityID;
    private let m_recruits: array<EntityID>;
    private let m_recruitSides: array<Int32>;
    private let m_last: Float;

    public static func Get(gi: GameInstance) -> ref<GRAllies> {
        return GameInstance.GetScriptableSystemsContainer(gi).Get(n"GangRetaliation.GRAllies") as GRAllies;
    }

    public static func Faction(npc: ref<ScriptedPuppet>) -> String {
        let gang: String = GRDetection.GetGang(npc);
        if StrLen(gang) > 0 {
            return gang;
        }
        let record: wref<Character_Record> = npc.GetRecord();
        if !IsDefined(record) || !IsDefined(record.Affiliation()) {
            return "";
        }
        switch record.Affiliation().Type() {
            case gamedataAffiliation.NCPD: return "NCPD";
            case gamedataAffiliation.Militech: return "Militech";
            case gamedataAffiliation.Aldecaldos: return "Aldecaldos";
            default: return "";
        }
    }

    private static func InReach(pos: Vector4, centre: Vector4, radius: Float, involved: array<Vector4>, near: Float) -> Bool {
        if Vector4.Distance2D(pos, centre) <= radius {
            return true;
        }
        for other in involved {
            if Vector4.Distance2D(pos, other) <= near {
                return true;
            }
        }
        return false;
    }

    // ids / sides: the fight's own spawns (side 0 / 1). Runs at most every 3 s.
    // 2026-12-16: the dev panel's Despawn all forgets the current fight's recruits.
    public func Reset() {
        this.m_key = new EntityID();
        ArrayClear(this.m_recruits);
        ArrayClear(this.m_recruitSides);
        this.m_last = 0.0;
    }

    public func Pull(ids: array<EntityID>, sides: array<Int32>, label: String) {
        this.Run(ids, sides, label, "", "", false);
    }

    // 2026-12-15 (RedFalcon: "after the quest Riders on the Storm is completed, i think any nearby aldecados should
    // help too, as at that point V is a friend of them" / "sq004_riders_on_the_storm"): journal path confirmed in
    // cooked_journal.journal (gameJournalQuest). Fails closed if it can't be resolved.
    private func AldecaldosAreFriends() -> Bool {
        let journal: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
        if !IsDefined(journal) {
            return false;
        }
        let entry: wref<JournalEntry> = journal.GetEntryByString("quests/side_quest/sq004_riders_on_the_storm", "gameJournalQuest");
        return IsDefined(entry) && Equals(journal.GetEntryState(entry), gameJournalEntryState.Succeeded);
    }

    // 2026-12-15 (RedFalcon: "and yes, ncpd joining in on ambushes, strongholds and bounties, once engaged, would be
    // good too"): one-sided fights against V (ambush, chase, reinforcement, stronghold, bounty hunt), called by
    // GRSpawner.Tick only once one of its NPCs is in combat. Side 0 = GR's spawns: locals of their gang join them and
    // turn on V. Side 1 = the local authority (GetRaidForce: NCPD / Barghest in Dogtown / Militech in the Badlands):
    // its locals join against the gang (not against V).
    public func PullOnV(ids: array<EntityID>, label: String, authority: String) {
        let sides: array<Int32>;
        let i: Int32 = 0;
        while i < ArraySize(ids) {
            ArrayPush(sides, 0);
            i += 1;
        }
        // After Riders on the Storm, nearby Aldecaldos also join against the gang (V's side).
        this.Run(ids, sides, label, authority, this.AldecaldosAreFriends() ? "Aldecaldos" : "", true);
    }

    private func Run(ids: array<EntityID>, sides: array<Int32>, label: String, forced1: String, extra1: String, againstV: Bool) {
        let gi: GameInstance = this.GetGameInstance();
        if ArraySize(ids) == 0 {
            return;
        }
        // A new fight (different first spawn) starts a fresh recruit list.
        if this.m_key != ids[0] {
            this.m_key = ids[0];
            ArrayClear(this.m_recruits);
            ArrayClear(this.m_recruitSides);
            this.m_last = 0.0;
        }
        let now: Float = EngineTime.ToFloat(GameInstance.GetSimTime(gi));
        if this.m_last > 0.0 && now - this.m_last < 3.0 {
            return;
        }
        this.m_last = now;
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        if !IsDefined(player) {
            return;
        }
        let fighters: array<ref<ScriptedPuppet>>;
        let fighterSides: array<Int32>;
        let faction: array<String> = ["", ""];
        let cx: Float = 0.0;
        let cy: Float = 0.0;
        let cz: Float = 0.0;
        let i: Int32 = 0;
        while i < ArraySize(ids) && i < ArraySize(sides) {
            let s: Int32 = sides[i];
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, ids[i]) as ScriptedPuppet;
            if (s == 0 || s == 1) && IsDefined(npc) && !GRDetection.IsNeutralized(npc) {
                ArrayPush(fighters, npc);
                ArrayPush(fighterSides, s);
                if StrLen(faction[s]) == 0 {
                    faction[s] = GRAllies.Faction(npc);
                }
                let p: Vector4 = npc.GetWorldPosition();
                cx += p.X;
                cy += p.Y;
                cz += p.Z;
            }
            i += 1;
        }
        let count: Int32 = ArraySize(fighters);
        if StrLen(forced1) > 0 {
            faction[1] = forced1;
        }
        if againstV && Equals(faction[0], faction[1]) {
            // A Barghest Nemesis in Dogtown: no authority side against its own.
            faction[1] = "";
        }
        if count == 0 || (StrLen(faction[0]) == 0 && StrLen(faction[1]) == 0 && StrLen(extra1) == 0) || Equals(faction[0], faction[1]) {
            return;
        }
        let centre: Vector4 = new Vector4(cx / Cast<Float>(count), cy / Cast<Float>(count), cz / Cast<Float>(count), 1.0);
        // 2026-12-15: 50 m, briefly 20 m (RedFalcon: "let's limit it to 20m", then "i changed my mind, set it back to 50m").
        let radius: Float = 50.0;
        // 2026-12-15 (RedFalcon: "ncpd started firing next to other ncpd, but were outside the 50m radius i think. Can
        // we add another check that if combat starts outside the radius it uses a 20m radius from any involved npcs?"):
        // also anyone within 20 m of any involved NPC (GR's fighters and the recruits so far), wherever the centre is.
        let near: Float = 20.0;
        let involved: array<Vector4>;
        let reach: Float = Vector4.Distance(player.GetWorldPosition(), centre) + radius;
        for fighter in fighters {
            ArrayPush(involved, fighter.GetWorldPosition());
        }
        for rid in this.m_recruits {
            let joined: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, rid) as ScriptedPuppet;
            if IsDefined(joined) && !GRDetection.IsNeutralized(joined) {
                ArrayPush(involved, joined.GetWorldPosition());
            }
        }
        for pos in involved {
            reach = MaxF(reach, Vector4.Distance(player.GetWorldPosition(), pos) + near);
        }

        // Find matching game NPCs near the fight (same targeting query as Stronghold.CountPoliceNear).
        let query: TargetSearchQuery;
        query.testedSet = TargetingSet.Complete;
        query.searchFilter = TSF_NPC();
        query.maxDistance = reach;
        query.filterObjectByDistance = true;
        query.includeSecondaryTargets = false;
        query.ignoreInstigator = true;
        let parts: array<TS_TargetPartInfo>;
        GameInstance.GetTargetingSystem(gi).GetTargetParts(player, query, parts);
        let added: array<Int32> = [0, 0];
        i = 0;
        while i < ArraySize(parts) && ArraySize(this.m_recruits) < 12 {
            let component: wref<TargetingComponent> = TS_TargetPartInfo.GetComponent(parts[i]);
            if IsDefined(component) {
                let npc: ref<ScriptedPuppet> = component.GetEntity() as ScriptedPuppet;
                if IsDefined(npc) && !npc.IsPlayer() && !ArrayContains(ids, npc.GetEntityID()) && !ArrayContains(this.m_recruits, npc.GetEntityID())
                    && !GRDetection.IsNeutralized(npc) && !npc.IsQuest() && !npc.IsCrowd() && !npc.IsCharacterCivilian()
                    && GRAllies.InReach(npc.GetWorldPosition(), centre, radius, involved, near)
                    && !(StrContains(TDBID.ToStringDEBUG(npc.GetRecordID()), ".gr_")
                        && GameInstance.GetDynamicEntitySystem().IsManaged(npc.GetEntityID())) {
                    let f: String = GRAllies.Faction(npc);
                    let s: Int32 = -1;
                    if StrLen(f) > 0 && Equals(f, faction[0]) {
                        s = 0;
                    } else if StrLen(f) > 0 && (Equals(f, faction[1]) || Equals(f, extra1)) {
                        s = 1;
                    }
                    if s >= 0 {
                        ArrayPush(this.m_recruits, npc.GetEntityID());
                        ArrayPush(this.m_recruitSides, s);
                        added[s] += 1;
                    }
                }
            }
            i += 1;
        }
        if added[0] > 0 || added[1] > 0 {
            GRDebugLog(gi, label + ": se suman del mundo " + IntToString(added[0]) + " " + faction[0] + " (bando 0) y "
                + IntToString(added[1]) + " " + faction[1] + (StrLen(extra1) > 0 ? "/" + extra1 : "") + " (bando 1)", "Spawner");
        }

        // Keep every recruit hostile to the other side (GR's spawns and the other side's recruits); nudge idle ones.
        let r: Int32 = 0;
        while r < ArraySize(this.m_recruits) {
            let recruit: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_recruits[r]) as ScriptedPuppet;
            if IsDefined(recruit) && !GRDetection.IsNeutralized(recruit) && IsDefined(recruit.GetAttitudeAgent())
                && !GRDetection.Runs(gi, this.m_recruits[r]) {
                let mySide: Int32 = this.m_recruitSides[r];
                let enemies: array<ref<ScriptedPuppet>>;
                let j: Int32 = 0;
                while j < ArraySize(fighters) {
                    if fighterSides[j] != mySide {
                        ArrayPush(enemies, fighters[j]);
                    }
                    j += 1;
                }
                j = 0;
                while j < ArraySize(this.m_recruits) {
                    if this.m_recruitSides[j] != mySide {
                        let other: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_recruits[j]) as ScriptedPuppet;
                        if IsDefined(other) && !GRDetection.IsNeutralized(other) {
                            ArrayPush(enemies, other);
                        }
                    }
                    j += 1;
                }
                let nearest: ref<ScriptedPuppet>;
                let best: Float = 9999.0;
                for enemy in enemies {
                    if IsDefined(enemy.GetAttitudeAgent()) && !GRDetection.RunsForGood(gi, enemy.GetEntityID()) {
                        recruit.GetAttitudeAgent().SetAttitudeTowards(enemy.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                        enemy.GetAttitudeAgent().SetAttitudeTowards(recruit.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                        let d: Float = Vector4.Distance(recruit.GetWorldPosition(), enemy.GetWorldPosition());
                        if d < best {
                            best = d;
                            nearest = enemy;
                        }
                    }
                }
                if againstV && mySide == 0 && IsDefined(player.GetAttitudeAgent()) {
                    recruit.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                    if !IsDefined(nearest) && !NPCPuppet.IsInCombat(recruit) {
                        let vTracker: ref<TargetTrackerComponent> = recruit.GetTargetTrackerComponent();
                        if IsDefined(vTracker) {
                            vTracker.AddThreat(player, true, player.GetWorldPosition(), 1.0, -1.0, false);
                        }
                        StimBroadcasterComponent.SendStimDirectly(player, gamedataStimType.CombatHit, recruit);
                    }
                }
                if IsDefined(nearest) && !NPCPuppet.IsInCombat(recruit) {
                    let tracker: ref<TargetTrackerComponent> = recruit.GetTargetTrackerComponent();
                    if IsDefined(tracker) {
                        tracker.AddThreat(nearest, true, nearest.GetWorldPosition(), 1.0, -1.0, false);
                    }
                    StimBroadcasterComponent.SendStimDirectly(nearest, gamedataStimType.CombatHit, recruit);
                    StimBroadcasterComponent.SendStimDirectly(recruit, gamedataStimType.CombatHit, nearest);
                }
            }
            r += 1;
        }
    }
}
