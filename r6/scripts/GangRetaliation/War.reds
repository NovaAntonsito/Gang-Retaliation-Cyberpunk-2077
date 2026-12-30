
module GangRetaliation

public class GRWar extends ScriptableSystem {
    private let m_entityIDs: array<EntityID>;
    // 2026-12-01: spots used by this skirmish's members (both sides), for the 1 m spacing in SpawnSide.
    private let m_placed: array<Vector4>;
    private let m_sides: array<Int32>;
    private let m_active: Bool;
    private let m_start: Float;
    private let m_fightSeen: Bool;
    private let m_wakeStep: Int32;
    private let m_lastError: String;

    public func GRProfState() -> String {
        return "war=" + IntToString(ArraySize(this.m_entityIDs));
    }

    public static func Get(gi: GameInstance) -> ref<GRWar> {
        return GameInstance.GetScriptableSystemsContainer(gi).Get(n"GangRetaliation.GRWar") as GRWar;
    }

    private func OnAttach() {
        GameInstance.GetDynamicEntitySystem().RegisterListener(n"GangRetaliationWar", this, n"OnEntityEvent");
    }

    private func OnDetach() {
        GameInstance.GetDynamicEntitySystem().UnregisterListener(n"GangRetaliationWar", this, n"OnEntityEvent");
    }

    private func Now() -> Float {
        return EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance()));
    }

    private func DistrictLabel(district: wref<District_Record>) -> String {
        let name: String = GetLocalizedText(district.LocalizedName());
        return StrLen(name) > 0 ? name : district.EnumName();
    }

    // The vanilla game never tags any Badlands district with a gang affiliation the way it does the city
    // gangs - Wraiths territory isn't modeled through District.Gangs() at all, so the normal walk in
    // GetAllDistricts()/GRSpawner.GetDistrictGangs() always comes up empty there. Rather than a blanket
    // "anything named Badlands" match, this is curated to an exact, user-approved list of real
    // neighborhoods the player confirmed in-game (district key -> game LocKey -> English name -> region -> gang) -
    // deliberately leaves out plain Badlands/NorthBadlands/SouthBadlands themselves and any unlisted
    // sub-area (e.g. Yucca, Dry Creek, Spaceport). The "Eastern/Southern Badlands" region labels are this
    // mod's own grouping for display purposes only - they don't correspond to any real TweakDB district;
    // the real parent of Poppy Farm, for instance, is SouthBadlands, not Badlands.
    private static func CuratedBadlandsDistricts() -> array<String> {
        return [
            "Badlands_RedPeaks|51260|Red Peaks|Eastern Badlands|Wraiths",
            "Badlands_RockyRidge|10974|Rocky Ridge|Eastern Badlands|Wraiths",
            "Badlands_SierraSonora|10975|Sierra Sonora|Eastern Badlands|Wraiths",
            "Badlands_VasquezPass|10976|Vasquez Pass|Eastern Badlands|Wraiths",
            "Badlands_BiotechnicaFlats|10969|Biotechnica Flats|Southern Badlands|Wraiths",
            "Badlands_JacksonPlains|10971|Jackson Plains|Southern Badlands|Wraiths",
            "Badlands_LagunaBend|10972|Laguna Bend|Southern Badlands|Wraiths",
            "Badlands_LasPalapas|44344|Las Palapas Motel|Southern Badlands|Wraiths",
            "SouthBadlands_PoppyFarm|44340|Poppy Farm|Southern Badlands|Wraiths"
        ];
    }

    // The region part of GetAllDistricts() is a fixed key, the same in every language (the Territory screen lays out
    // its columns by it); this is the name to show for it.
    public static func RegionLabel(region: String) -> String {
        if Equals(region, "Eastern Badlands") {
            return GRText("GR-Region-EasternBadlands", region);
        }
        if Equals(region, "Southern Badlands") {
            return GRText("GR-Region-SouthernBadlands", region);
        }
        let record: ref<District_Record> = TweakDBInterface.GetDistrictRecord(TDBID.Create("Districts." + region));
        let name: String = IsDefined(record) ? GetLocalizedText(record.LocalizedName()) : "";
        return StrLen(name) > 0 ? name : region;
    }

    public static func IsCuratedWraithsDistrict(name: String) -> Bool {
        for row in GRWar.CuratedBadlandsDistricts() {
            let parts: array<String> = StrSplit(row, "|");
            if ArraySize(parts) > 0 && Equals(parts[0], name) {
                return true;
            }
        }
        return false;
    }

    // Lua-facing: Night City Remembers' headcount (GRIntegrations.NCRPercent / NCRAdjust).
    public func PopulationPercent(gang: String) -> Float {
        return GRIntegrations.NCRPercent(this.GetGameInstance(), gang);
    }

    public func AdjustPopulation(gang: String, share: Float) {
        GRIntegrations.NCRAdjust(this.GetGameInstance(), gang, share);
    }

    public func GetAllDistricts() -> String {
        let records: array<ref<TweakDBRecord>> = TweakDBInterface.GetRecords(n"District");
        let parents: array<TweakDBID>;
        for record in records {
            let district: ref<District_Record> = record as District_Record;
            if IsDefined(district) && IsDefined(district.ParentDistrict()) {
                ArrayPush(parents, district.ParentDistrict().GetID());
            }
        }
        let rows: array<String>;
        let sortKeys: array<String>;
        for record in records {
            let district: ref<District_Record> = record as District_Record;
            if IsDefined(district) {
                let top: wref<District_Record> = district;
                let depth: Int32 = 0;
                while IsDefined(top.ParentDistrict()) {
                    top = top.ParentDistrict();
                    depth += 1;
                }
                let isNeighborhood: Bool = depth == 1 || (depth == 0 && !ArrayContains(parents, district.GetID()));
                let source: wref<District_Record> = district;
                while IsDefined(source) && source.GetGangsCount() == 0 {
                    source = source.ParentDistrict();
                }
                let list: String = "";
                if IsDefined(source) {
                    let gangs: array<wref<Affiliation_Record>>;
                    source.Gangs(gangs);
                    for gang in gangs {
                        list += (StrLen(list) > 0 ? "," : "") + NameToString(gang.EnumName());
                    }
                }
                // other mods can give the Badlands areas gangs of their own; those rows come from our list below
                if isNeighborhood && StrLen(list) > 0 && !GRWar.IsCuratedWraithsDistrict(district.EnumName()) {
                    ArrayPush(rows, district.EnumName() + "|" + this.DistrictLabel(district) + "|" + top.EnumName() + "|" + list);
                    ArrayPush(sortKeys, top.EnumName());
                }
            }
        }
        for row in GRWar.CuratedBadlandsDistricts() {
            let parts: array<String> = StrSplit(row, "|");
            if ArraySize(parts) == 5 {
                ArrayPush(rows, parts[0] + "|" + GRGameText(parts[1], parts[2]) + "|" + parts[3] + "|" + parts[4]);
                ArrayPush(sortKeys, parts[3]);
            }
        }
        // Region/column order on the Territory screen (Menu.reds) follows first-appearance order in this
        // string, not TweakDB's native GetRecords() enumeration (which doesn't match any sensible map
        // layout) - reorder explicitly to the user's chosen left-to-right sequence instead. Anything not
        // in this list (a district this mod doesn't otherwise expect) still gets appended at the end
        // rather than silently dropped.
        let priority: array<String> = ["Watson", "Westbrook", "Heywood", "SantoDomingo", "Pacifica", "Dogtown",
            "Eastern Badlands", "Southern Badlands"];
        let result: String = "";
        for region in priority {
            let i: Int32 = 0;
            while i < ArraySize(rows) {
                if Equals(sortKeys[i], region) {
                    result += (StrLen(result) > 0 ? ";" : "") + rows[i];
                }
                i += 1;
            }
        }
        let i: Int32 = 0;
        while i < ArraySize(rows) {
            if !ArrayContains(priority, sortKeys[i]) {
                result += (StrLen(result) > 0 ? ";" : "") + rows[i];
            }
            i += 1;
        }
        return result;
    }

    // Dev/debug tool: every District_Record in the game, one CSV row each, root ancestor in column 1 down
    // to that district itself in the last column (e.g. "Watson,ArasakaWaterfront,KonpekiPlaza"). Meant to
    // be exported to a file from the CET side and opened in Excel/Sheets, to manually review which named
    // interiors/sub-areas exist and decide on an ambush/raid exclusion list (see NOTES.md open item on
    // named-interior exclusion) - not used by any gameplay logic itself.
    public func ExportAllDistrictChains() -> String {
        let records: array<ref<TweakDBRecord>> = TweakDBInterface.GetRecords(n"District");
        let result: String = "";
        for record in records {
            let district: ref<District_Record> = record as District_Record;
            if IsDefined(district) {
                let names: array<String>;
                let depth: Int32 = 0;
                let cur: wref<District_Record> = district;
                while IsDefined(cur) && depth < 8 {
                    ArrayPush(names, cur.EnumName());
                    cur = cur.ParentDistrict();
                    depth += 1;
                }
                let row: String = "";
                let i: Int32 = ArraySize(names) - 1;
                while i >= 0 {
                    row += (StrLen(row) > 0 ? "," : "") + names[i];
                    i -= 1;
                }
                result += row + "\n";
            }
        }
        return result;
    }

    public func GetCurrentDistrict() -> String {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) {
            return "";
        }
        let district: wref<District_Record> = player.GetPreventionSystem().GetCurrentDistrict().GetDistrictRecord();
        if !IsDefined(district) {
            return "";
        }
        while IsDefined(district.ParentDistrict()) && IsDefined(district.ParentDistrict().ParentDistrict()) {
            district = district.ParentDistrict();
        }
        return district.EnumName();
    }

    public func IsActive() -> Bool {
        return this.m_active;
    }

    // 2026-12-01 (RedFalcon: "should also be true for raids and gang wars"): hurt skirmish survivors are judged when
    // the skirmish ends (GRDetection.ReleaseDeferred from Release/Despawn), not when V's combat ends.
    public func IsWarCrew(id: EntityID) -> Bool {
        if !this.m_active {
            return false;
        }
        for warID in this.m_entityIDs {
            if warID == id {
                return true;
            }
        }
        return false;
    }

    // 2026-12-11: an escaped (removed) skirmish fleer leaves the list, so Alive() stops counting them and a side made only
    // of dead, knocked-out and escaped fighters is "down" (the 30 s end starts). Last one gone -> skirmish over.
    public func ForgetEscaped(id: EntityID) -> Bool {
        if !this.m_active {
            return false;
        }
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            if this.m_entityIDs[i] == id {
                ArrayErase(this.m_entityIDs, i);
                ArrayErase(this.m_sides, i);
                if ArraySize(this.m_entityIDs) == 0 {
                    this.m_active = false;
                }
                return true;
            }
            i += 1;
        }
        return false;
    }

    public func GetBlocker() -> String {
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        if !IsDefined(player) || player.IsDead() {
            return "no player";
        }
        if this.m_active {
            return "skirmish active";
        }
        let spawner: ref<GRSpawner> = GRSpawner.Get(gi);
        if IsDefined(spawner) && spawner.IsAmbushActive() {
            return spawner.IsStrongholdActive() ? "stronghold active" : "ambush active";
        }
        if !GameInstance.GetDynamicEntitySystem().IsReady() {
            return "entity system not ready";
        }
        if VehicleComponent.IsMountedToVehicle(gi, player) {
            return "in vehicle";
        }
        if player.IsInCombat() {
            return "in combat";
        }
        if StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"NoCombat") {
            return "no-combat zone";
        }
        if GRSpawner.IsInSafeZone(player) {
            return "safe zone";
        }
        if IsDefined(spawner) && spawner.IsInScene() {
            return "scene (no weapons)";
        }
        if IsDefined(spawner) && spawner.IsPlayerSwimming() {
            return "underwater";
        }
        if IsDefined(spawner) && spawner.IsQuestObjectiveNearby() {
            return "quest objective nearby";
        }
        let huntZone: String = GRBounties.HuntZoneBlocker(gi);
        if StrLen(huntZone) > 0 {
            return huntZone;
        }
        if GRSpawner.IsTWRSquadActive() {
            return "They Will Remember squad";
        }
        return "";
    }

    private func GroundNear(player: ref<PlayerPuppet>, raw: Vector4) -> Vector4 {
        let pos: Vector4 = GameInstance.GetNavigationSystem(this.GetGameInstance()).GetNearestNavmeshPointBelowOnlyHumanNavmesh(raw + new Vector4(0.0, 0.0, 2.0, 0.0), 2.0, 6);
        let playerPos: Vector4 = player.GetWorldPosition();
        if Vector4.IsZero(pos) || AbsF(pos.Z - playerPos.Z) > 6.0 {
            return Vector4.EmptyVector();
        }
        return pos;
    }

    public func GetLastError() -> String {
        return this.m_lastError;
    }

    public func Start(recordsA: String, recordsB: String) -> Bool {
        ArrayClear(this.m_placed);
        this.m_lastError = this.GetBlocker();
        if StrLen(this.m_lastError) > 0 {
            return false;
        }
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        if !IsDefined(spawner) {
            this.m_lastError = "no spawner";
            return false;
        }
        let angles: array<Float> = [0.0, 60.0, -60.0, 120.0, -120.0, 180.0];
        for angle in angles {
            let posA: Vector4 = spawner.FindWarSpot(angle - 13.0, 30.0);
            let posB: Vector4 = spawner.FindWarSpot(angle + 13.0, 30.0);
            if !Vector4.IsZero(posA) && !Vector4.IsZero(posB) && Vector4.Distance(posA, posB) > 6.0 {
                this.SpawnSide(spawner, recordsA, posA, posB, 0);
                this.SpawnSide(spawner, recordsB, posB, posA, 1);
                this.m_active = ArraySize(this.m_entityIDs) > 0;
                this.m_start = this.Now();
                this.m_fightSeen = false;
                this.m_wakeStep = 0;
                GRLog("Escaramuza: " + IntToString(ArraySize(this.m_entityIDs)) + " pandilleros");
                if !this.m_active {
                    this.m_lastError = "no entities created";
                }
                return this.m_active;
            }
        }
        this.m_lastError = "no reachable ground near V";
        GRLog("Escaramuza: sin sitio cerca de V");
        return false;
    }

    // 2026-11-30: unlike SpawnRaidSide/EscortSpot (Spawner.reds), this used to scatter each member with a
    // raw random offset and never re-check it for clearance - the single anchor point `at` passed
    // IsClearSpot(), but a member jittered ~2.5m away from it could still land inside unchecked static
    // geometry (user confirmed: spawned inside a vending machine). Now snaps each member's jittered point
    // onto the navmesh and re-validates it the same way raids/escorts already do, falling back to the
    // already-validated anchor if that spot is blocked.
    private func SpawnSide(spawner: ref<GRSpawner>, records: String, at: Vector4, facing: Vector4, side: Int32) {
        let list: array<String> = StrSplit(records, ",");
        let i: Int32 = 0;
        while i < ArraySize(list) {
            // 2026-12-01 (RedFalcon: stagger spawns 1 m apart, else any available spot): see GRSpawner.GroupSpot.
            let pos: Vector4 = spawner.GroupSpot(at, 2.5, 1.5, this.m_placed, null);
            ArrayPush(this.m_placed, pos);
            let spec: ref<DynamicEntitySpec> = new DynamicEntitySpec();
            let look: String = GRLookOf(list[i]);
            spec.recordID = TDBID.Create(GRRecordOf(list[i]));
            spec.appearanceName = StrLen(look) > 0 ? StringToName(look) : n"random";
            spec.position = pos;
            spec.orientation = EulerAngles.ToQuat(Vector4.ToRotation(facing - at));
            spec.persistState = false;
            spec.persistSpawn = false;
            spec.alwaysSpawned = false;
            spec.spawnInView = true;
            spec.active = true;
            ArrayPush(spec.tags, n"GangRetaliationWar");
            ArrayPush(this.m_entityIDs, GameInstance.GetDynamicEntitySystem().CreateEntity(spec));
            ArrayPush(this.m_sides, side);
            i += 1;
        }
    }

    private cb func OnEntityEvent(event: ref<DynamicEntityEvent>) {
        let index: Int32 = -1;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) && index < 0 {
            if this.m_entityIDs[i] == event.GetEntityID() {
                index = i;
            }
            i += 1;
        }
        if index < 0 {
            return;
        }
        let eventType: DynamicEntityEventType = event.GetEventType();
        if Equals(eventType, DynamicEntityEventType.Spawned) {
            let npc: ref<ScriptedPuppet> = GameInstance.GetDynamicEntitySystem().GetEntity(event.GetEntityID()) as ScriptedPuppet;
            if !IsDefined(npc) {
                return;
            }
            i = 0;
            while i < ArraySize(this.m_entityIDs) {
                if this.m_sides[i] != this.m_sides[index] {
                    let enemy: ref<ScriptedPuppet> = GameInstance.GetDynamicEntitySystem().GetEntity(this.m_entityIDs[i]) as ScriptedPuppet;
                    if IsDefined(enemy) {
                        npc.GetAttitudeAgent().SetAttitudeTowards(enemy.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                        enemy.GetAttitudeAgent().SetAttitudeTowards(npc.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                        StimBroadcasterComponent.SendStimDirectly(enemy, gamedataStimType.CombatHit, npc);
                        StimBroadcasterComponent.SendStimDirectly(npc, gamedataStimType.CombatHit, enemy);
                    }
                }
                i += 1;
            }
        }
        if Equals(eventType, DynamicEntityEventType.Deleted) {
            ArrayErase(this.m_entityIDs, index);
            ArrayErase(this.m_sides, index);
            if ArraySize(this.m_entityIDs) == 0 {
                this.m_active = false;
            }
        }
    }

    // Fighters of his own gang still up, besides him (GRDetection's last-one-standing check). Empty if he isn't in the skirmish.
    public func GetStandingAllies(id: EntityID) -> array<EntityID> {
        let up: array<EntityID>;
        let side: Int32 = -1;
        let i: Int32 = 0;
        while this.m_active && i < ArraySize(this.m_entityIDs) {
            if this.m_entityIDs[i] == id {
                side = this.m_sides[i];
            }
            i += 1;
        }
        if side < 0 {
            return up;
        }
        i = 0;
        while i < ArraySize(this.m_entityIDs) {
            if this.m_sides[i] == side && this.m_entityIDs[i] != id {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
                if !GRDetection.IsNeutralized(npc) {
                    ArrayPush(up, this.m_entityIDs[i]);
                }
            }
            i += 1;
        }
        return up;
    }

    private func Alive(side: Int32) -> Int32 {
        let count: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            if this.m_sides[i] == side {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_entityIDs[i]) as ScriptedPuppet;
                if !IsDefined(npc) || !(npc.IsDead() || ScriptedPuppet.IsDefeated(npc) || ScriptedPuppet.IsUnconscious(npc)) {
                    count += 1;
                }
            }
            i += 1;
        }
        return count;
    }

    public func Tick() {
        if !this.m_active {
            return;
        }
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        let elapsed: Float = this.Now() - this.m_start;
        let oneSideDown: Bool = this.Alive(0) == 0 || this.Alive(1) == 0;
        // 2026-12-15: nearby game NPCs of either gang join their side (Allies.reds).
        if !oneSideDown {
            let allies: ref<GRAllies> = GRAllies.Get(this.GetGameInstance());
            if IsDefined(allies) {
                allies.Pull(this.m_entityIDs, this.m_sides, "Escaramuza");
            }
        }
        // 2026-12-16 (RedFalcon: Animals spawned behind dumpsters and didn't see the Valentinos): the spawn-time
        // hostility is one shot. Like the raids' despertar, at 1 s, 4 s and 8 s anyone not yet in combat gets the
        // nearest enemy as a threat, so they go after it instead of waiting to spot it.
        if !oneSideDown && this.m_wakeStep < 3 {
            let marks: array<Float> = [1.0, 4.0, 8.0];
            if elapsed >= marks[this.m_wakeStep] {
                this.m_wakeStep += 1;
                this.Wake(this.m_wakeStep);
            }
        }
        if oneSideDown && !this.m_fightSeen {
            this.m_fightSeen = true;
            this.m_start = this.Now() - 150.0;
        }
        if elapsed > 180.0 || !IsDefined(player) {
            this.Release();
        }
    }

    private func Wake(step: Int32) {
        let gi: GameInstance = this.GetGameInstance();
        let alive: Int32 = 0;
        let fighting: Int32 = 0;
        let woken: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_entityIDs) {
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[i]) as ScriptedPuppet;
            if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && !GRDetection.Runs(gi, this.m_entityIDs[i]) {
                alive += 1;
                if NPCPuppet.IsInCombat(npc) {
                    fighting += 1;
                } else {
                    let nearest: ref<ScriptedPuppet>;
                    let best: Float = 9999.0;
                    let j: Int32 = 0;
                    while j < ArraySize(this.m_entityIDs) {
                        if this.m_sides[j] != this.m_sides[i] {
                            let enemy: ref<ScriptedPuppet> = GameInstance.FindEntityByID(gi, this.m_entityIDs[j]) as ScriptedPuppet;
                            if IsDefined(enemy) && !GRDetection.IsNeutralized(enemy) && !GRDetection.RunsForGood(gi, this.m_entityIDs[j]) {
                                if IsDefined(npc.GetAttitudeAgent()) && IsDefined(enemy.GetAttitudeAgent()) {
                                    npc.GetAttitudeAgent().SetAttitudeTowards(enemy.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                                    enemy.GetAttitudeAgent().SetAttitudeTowards(npc.GetAttitudeAgent(), EAIAttitude.AIA_Hostile);
                                }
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
                        let tracker: ref<TargetTrackerComponent> = npc.GetTargetTrackerComponent();
                        if IsDefined(tracker) {
                            tracker.AddThreat(nearest, true, nearest.GetWorldPosition(), 1.0, -1.0, false);
                        }
                        StimBroadcasterComponent.SendStimDirectly(nearest, gamedataStimType.CombatHit, npc);
                        StimBroadcasterComponent.SendStimDirectly(npc, gamedataStimType.CombatHit, nearest);
                        woken += 1;
                    }
                }
            }
            i += 1;
        }
        GRDebugLog(gi, "Escaramuza: despertar " + IntToString(step) + "/3 | vivos " + IntToString(alive) + ", ya en combate "
            + IntToString(fighting) + ", empujados " + IntToString(woken), "Spawner");
    }

    private func Release() {
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        if !IsDefined(spawner) {
            this.Despawn();
            return;
        }
        for id in this.m_entityIDs {
            spawner.AddLeftover(id, 0, "");
        }
        GRLog("Fin de escaramuza: " + IntToString(ArraySize(this.m_entityIDs)) + " se borran cuando V no los vea");
        ArrayClear(this.m_entityIDs);
        ArrayClear(this.m_sides);
        this.m_active = false;
        // Now leftovers (own spawns), so the normal track-until-unseen promotion can vanish them.
        let det: ref<GRDetection> = GRDetection.Get(this.GetGameInstance());
        if IsDefined(det) {
            det.ReleaseDeferred(false, true);
        }
    }

    public func Despawn() {
        GameInstance.GetDynamicEntitySystem().DeleteTagged(n"GangRetaliationWar");
        ArrayClear(this.m_entityIDs);
        ArrayClear(this.m_sides);
        this.m_active = false;
        let det: ref<GRDetection> = GRDetection.Get(this.GetGameInstance());
        if IsDefined(det) {
            det.ReleaseDeferred(false, true);
        }
    }
}

// 2026-11-30: territory/influence data ported out of Lua's modules/war.lua into native persistence, per
// the user's request ("we do want to clean up Lua, so porting it now will solve two issues") - the
// stronghold overhaul's "does this gang have a foothold here" check needs this data natively, and Lua's
// own on-disk Store isn't save-scoped (it manually keys everything by campaignId to keep multiple
// playthroughs apart in one shared file) where a redscript `persistent` field already is, automatically,
// per real save. Owns only the influence NUMBER and read-side queries (Owner/DistrictGangs) - the
// roster-dependent day-tick simulation (Strength/RecentLosses need the Lua-only nemesis roster) stays in
// Lua for now, just reading/writing through this system's getters/setters instead of its own table.
public class GRTerritory extends ScriptableSystem {
    // String (and array<String>) can't be made persistent in redscript at all - confirmed by a real
    // compile error ("'array<String>' cannot be made persistent", 2026-11-30) - only CName/TweakDBID/
    // numeric types and arrays of those survive. Store district identity as CName, converting at the
    // String-typed public API boundary via StringToName/NameToString (same conversion already used
    // elsewhere in this codebase, e.g. NameToString(gang.EnumName()) above).
    private persistent let m_districtKeys: array<CName>;
    private persistent let m_districtLabels: array<CName>;
    private persistent let m_districtRegions: array<CName>;
    // Flat per-district-per-gang influence (0-100 each), indexed district*GangCount() + GangIndex(gang) -
    // avoids persisting array<array<Int32>>, which no other system in this codebase has ever relied on.
    private persistent let m_influence: array<Int32>;

    public static func Get(gi: GameInstance) -> ref<GRTerritory> {
        return GameInstance.GetScriptableSystemsContainer(gi).Get(n"GangRetaliation.GRTerritory") as GRTerritory;
    }

    private static func GangOrder() -> array<String> {
        return GRIntelSystem.Gangs();
    }

    private static func GangCount() -> Int32 {
        // 2026-11-29: ArraySize() called directly on a function-call expression (instead of a local
        // variable first) silently returned 0 here even though the same GangOrder() array correctly
        // enumerates all 9 gangs via `for gang in GRTerritory.GangOrder()` elsewhere - confirmed via
        // TerritorioDBG dump (gangCount=0/influenceSize=0 despite GangOrder() visibly iterating 9 names).
        // This was the only ArraySize(Class.Method()) call in the whole codebase; every other usage
        // already assigns to a local first. Root cause of every district defaulting to the first gang
        // (Maelstrom) as owner - GangCount()==0 meant EnsureDistrict's seeding loop ran zero iterations,
        // leaving m_influence permanently empty.
        let order: array<String> = GRTerritory.GangOrder();
        return ArraySize(order);
    }

    private static func GangIndex(gang: String) -> Int32 {
        let order: array<String> = GRTerritory.GangOrder();
        let i: Int32 = 0;
        while i < ArraySize(order) {
            if Equals(order[i], gang) {
                return i;
            }
            i += 1;
        }
        return -1;
    }

    public func FindDistrictIndex(key: String) -> Int32 {
        let keyName: CName = StringToName(key);
        let i: Int32 = 0;
        while i < ArraySize(this.m_districtKeys) {
            if Equals(this.m_districtKeys[i], keyName) {
                return i;
            }
            i += 1;
        }
        return -1;
    }

    public func DistrictCount() -> Int32 {
        return ArraySize(this.m_districtKeys);
    }

    public func DistrictKey(index: Int32) -> String {
        return (index >= 0 && index < ArraySize(this.m_districtKeys)) ? NameToString(this.m_districtKeys[index]) : "";
    }

    public func DistrictLabel(index: Int32) -> String {
        return (index >= 0 && index < ArraySize(this.m_districtLabels)) ? NameToString(this.m_districtLabels[index]) : "";
    }

    public func DistrictRegion(index: Int32) -> String {
        return (index >= 0 && index < ArraySize(this.m_districtRegions)) ? NameToString(this.m_districtRegions[index]) : "";
    }

    // Lazily registers a district the first time it's seen, seeding influence 100%/split among whichever
    // gangs are initially present - mirrors war.lua's War.init seeding exactly (100 if one gang, 60/rest
    // split among several). No-op if the district already exists (its influence may have shifted since
    // the campaign started, so never reseed over real progress).
    public func EnsureDistrict(key: String, label: String, region: String, initialGangsCsv: String) -> Int32 {
        let existing: Int32 = this.FindDistrictIndex(key);
        if existing >= 0 {
            return existing;
        }
        ArrayPush(this.m_districtKeys, StringToName(key));
        ArrayPush(this.m_districtLabels, StringToName(label));
        ArrayPush(this.m_districtRegions, StringToName(region));
        let index: Int32 = ArraySize(this.m_districtKeys) - 1;
        this.PadInfluenceSlots(index);
        this.SeedInfluence(index, initialGangsCsv);
        return index;
    }

    // Grows m_influence up to (index+1)*GangCount() slots - split out of EnsureDistrict so a district
    // that was registered while GangCount() was wrongly 0 (see 2026-11-29 GangCount fix) can still be
    // repaired later via RepairIfEmpty, not just at first-registration time.
    private func PadInfluenceSlots(index: Int32) {
        let needed: Int32 = (index + 1) * GRTerritory.GangCount();
        while ArraySize(this.m_influence) < needed {
            ArrayPush(this.m_influence, 0);
        }
    }

    // 100% to the sole gang present, or 60/rest-split among several - shared by EnsureDistrict (brand new
    // district) and RepairIfEmpty (an already-registered district whose influence never got seeded).
    private func SeedInfluence(index: Int32, initialGangsCsv: String) {
        if StrLen(initialGangsCsv) == 0 {
            return;
        }
        let present: array<String> = StrSplit(initialGangsCsv, ",");
        let valid: array<String>;
        for gang in present {
            if GRTerritory.GangIndex(gang) >= 0 {
                ArrayPush(valid, gang);
            }
        }
        if ArraySize(valid) == 1 {
            this.SetInfluence(index, valid[0], 100);
        } else {
            if ArraySize(valid) > 1 {
                this.SetInfluence(index, valid[0], 60);
                let rest: Int32 = 40 / (ArraySize(valid) - 1);
                let j: Int32 = 1;
                while j < ArraySize(valid) {
                    this.SetInfluence(index, valid[j], rest);
                    j += 1;
                }
            }
        }
        this.SeedScavengerFoothold(index);
    }

    // 2026-12-21 (RedFalcon, lore: Scavengers have no turf but gather in northern Pacifica and southern Wellsprings):
    // a new campaign starts them at 15% in Coastview and Wellsprings, taken proportionally from whoever is seeded
    // there (Coastview Voodoo Boys 60 / Animals 40 -> 51 / 34 / Scavengers 15; Wellsprings Valentinos 85 / 15).
    // Gives them incursions there and a base for border-limited power grabs. Only runs when a district is first
    // seeded, so existing saves are unchanged.
    private func SeedScavengerFoothold(index: Int32) {
        let key: String = this.DistrictKey(index);
        if !Equals(key, "Coastview") && !Equals(key, "Wellsprings") {
            return;
        }
        if this.GetInfluence(index, "Scavengers") > 0 {
            return;
        }
        for gang in GRTerritory.GangOrder() {
            let value: Int32 = this.GetInfluence(index, gang);
            if value > 0 {
                this.SetInfluence(index, gang, (value * 85 + 50) / 100);
            }
        }
        this.SetInfluence(index, "Scavengers", 15);
    }

    // 2026-11-29: repairs a save corrupted by the GangCount()==0 bug (every district registered with
    // zero influence slots, so every Owner() fell back to the first gang in GangOrder()). Only acts on a
    // district whose influence is genuinely all-zero right now (never overwrites real progress) - pads
    // its slots up to the correct size first (in case it was registered while GangCount() was 0), then
    // reseeds from whatever gangs are currently present, same as a brand new district would be. Call for
    // every known district every load; it's a no-op once a district has any real influence.
    public func RepairIfEmpty(index: Int32, initialGangsCsv: String) {
        if index < 0 || index >= this.DistrictCount() {
            return;
        }
        this.PadInfluenceSlots(index);
        let total: Int32 = 0;
        for gang in GRTerritory.GangOrder() {
            total += this.GetInfluence(index, gang);
        }
        if total > 0 {
            return;
        }
        this.SeedInfluence(index, initialGangsCsv);
        GRLog("Territorio: reparado " + this.DistrictKey(index) + " (influencia estaba vacia)");
    }

    public func GetInfluence(index: Int32, gang: String) -> Int32 {
        let gangIdx: Int32 = GRTerritory.GangIndex(gang);
        if index < 0 || gangIdx < 0 {
            return 0;
        }
        let slot: Int32 = index * GRTerritory.GangCount() + gangIdx;
        return (slot >= 0 && slot < ArraySize(this.m_influence)) ? this.m_influence[slot] : 0;
    }

    public func SetInfluence(index: Int32, gang: String, value: Int32) {
        let gangIdx: Int32 = GRTerritory.GangIndex(gang);
        if index < 0 || gangIdx < 0 {
            return;
        }
        let slot: Int32 = index * GRTerritory.GangCount() + gangIdx;
        if slot >= 0 && slot < ArraySize(this.m_influence) {
            this.m_influence[slot] = Max(0, value);
        }
    }

    public func AdjustInfluence(index: Int32, gang: String, delta: Int32) {
        this.SetInfluence(index, gang, this.GetInfluence(index, gang) + delta);
    }

    // Renormalizes a district's influence back to summing 100 - call once after any Adjust pass.
    public func Normalize(index: Int32) {
        let order: array<String> = GRTerritory.GangOrder();
        let total: Int32 = 0;
        for gang in order {
            total += this.GetInfluence(index, gang);
        }
        if total <= 0 {
            return;
        }
        for gang in order {
            let value: Int32 = this.GetInfluence(index, gang);
            this.SetInfluence(index, gang, (value * 100 + total / 2) / total);
        }
    }

    public func Owner(index: Int32) -> String {
        let order: array<String> = GRTerritory.GangOrder();
        let best: String = "";
        let bestValue: Int32 = -1;
        for gang in order {
            let value: Int32 = this.GetInfluence(index, gang);
            if value > bestValue {
                best = gang;
                bestValue = value;
            }
        }
        return best;
    }

    // "Has a foothold" - every gang at >=25% influence, plus whoever's on top regardless of threshold
    // (mirrors war.lua's War.districtGangs exactly). Returns empty for an unknown/never-seeded district.
    public func DistrictGangs(key: String) -> array<String> {
        let result: array<String>;
        let index: Int32 = this.FindDistrictIndex(key);
        if index < 0 {
            return result;
        }
        let order: array<String> = GRTerritory.GangOrder();
        for gang in order {
            if this.GetInfluence(index, gang) >= 25 {
                ArrayPush(result, gang);
            }
        }
        let owner: String = this.Owner(index);
        if StrLen(owner) > 0 && !ArrayContains(result, owner) {
            ArrayPush(result, owner);
        }
        return result;
    }

    // 2026-12-21 (RedFalcon): which GR turfs border each other, for war.lua's power grabs (a gang can only grab a
    // district next to one it holds or has a foothold in). Built from Piggyback's district outlines plus RedFalcon's
    // own calls: City Center (Downtown + Corporate Plaza) is neutral, so every district around it borders every other;
    // Dogtown sub-areas, Vasquez Pass / Las Palapas / Poppy Farm placed by hand; Arroyo-Glen (bridge), Arroyo-Coastview
    // and Dogtown-Biotechnica Flats (leaky wall) kept on purpose. Source list: Other/piggyback_map/adjacency_draft.md.
    // Symmetric (checked when generated). A district missing here simply has no neighbors.
    private static func AdjacencyRows() -> array<String> {
        return [
            "ArasakaWaterfront|LittleChina,Northside",
            "Northside|ArasakaWaterfront,JapanTown,Kabuki,LittleChina,NorthOaks,Badlands_RockyRidge",
            "Kabuki|JapanTown,LittleChina,Northside",
            "LittleChina|ArasakaWaterfront,JapanTown,Kabuki,Northside,Glen,VistaDelRey,Wellsprings",
            "JapanTown|CharterHill,Kabuki,LittleChina,NorthOaks,Northside,VistaDelRey,Glen,Wellsprings",
            "NorthOaks|CharterHill,JapanTown,Northside,Badlands_RedPeaks,Badlands_RockyRidge",
            "CharterHill|Arroyo,JapanTown,NorthOaks,RanchoCoronado,Badlands_RedPeaks,VistaDelRey",
            "VistaDelRey|Arroyo,CharterHill,JapanTown,Glen,LittleChina,Wellsprings",
            "Glen|Arroyo,Coastview,VistaDelRey,Wellsprings,LittleChina,JapanTown",
            "Wellsprings|Coastview,Glen,WestWindEstate,LittleChina,JapanTown,VistaDelRey",
            "Arroyo|Badlands_BiotechnicaFlats,CharterHill,Coastview,Badlands_JacksonPlains,RanchoCoronado,Glen,VistaDelRey",
            "RanchoCoronado|Arroyo,Badlands_BiotechnicaFlats,CharterHill,Badlands_JacksonPlains,Badlands_RedPeaks",
            "Coastview|Arroyo,Dogtown_Worldmap_Sub,Dogtown_Expo,Glen,Wellsprings,WestWindEstate",
            "WestWindEstate|Badlands_BiotechnicaFlats,Coastview,Dogtown_Cynosure,Dogtown_Worldmap_Sub,Dogtown_Hideout,Wellsprings",
            "Dogtown_Worldmap_Sub|Dogtown_Akebono,Badlands_BiotechnicaFlats,Dogtown_CapitanCaliente,Coastview,Dogtown_Cynosure,Dogtown_Expo,Dogtown_Hideout,WestWindEstate",
            "Dogtown_Cynosure|Dogtown_Worldmap_Sub,Dogtown_Hideout,WestWindEstate",
            "Dogtown_CapitanCaliente|Dogtown_Worldmap_Sub",
            "Dogtown_Expo|Coastview,Dogtown_Worldmap_Sub",
            "Dogtown_Akebono|Dogtown_Worldmap_Sub",
            "Dogtown_Hideout|Dogtown_Cynosure,Dogtown_Worldmap_Sub,WestWindEstate",
            "Badlands_RedPeaks|CharterHill,Badlands_JacksonPlains,Badlands_LagunaBend,NorthOaks,RanchoCoronado,Badlands_RockyRidge",
            "Badlands_RockyRidge|Badlands_LagunaBend,NorthOaks,Northside,Badlands_RedPeaks,Badlands_SierraSonora,Badlands_VasquezPass",
            "Badlands_SierraSonora|Badlands_LagunaBend,Badlands_RockyRidge",
            "Badlands_VasquezPass|Badlands_RockyRidge",
            "Badlands_BiotechnicaFlats|Arroyo,Dogtown_Worldmap_Sub,Badlands_JacksonPlains,Badlands_LasPalapas,RanchoCoronado,WestWindEstate",
            "Badlands_JacksonPlains|Arroyo,Badlands_BiotechnicaFlats,Badlands_LagunaBend,Badlands_LasPalapas,RanchoCoronado,Badlands_RedPeaks",
            "Badlands_LagunaBend|Badlands_JacksonPlains,SouthBadlands_PoppyFarm,Badlands_RedPeaks,Badlands_RockyRidge,Badlands_SierraSonora",
            "Badlands_LasPalapas|Badlands_BiotechnicaFlats,Badlands_JacksonPlains",
            "SouthBadlands_PoppyFarm|Badlands_LagunaBend"
        ];
    }

    // Lua-facing: comma-separated neighbor keys of a district key, "" if none/unknown.
    public func NeighborsCsv(key: String) -> String {
        for row in GRTerritory.AdjacencyRows() {
            let parts: array<String> = StrSplit(row, "|");
            if ArraySize(parts) > 1 && Equals(parts[0], key) {
                return parts[1];
            }
        }
        return "";
    }

    // Lua-facing version of DistrictGangs - this codebase's established convention is to cross the
    // Lua/redscript boundary with delimited strings, not native arrays (see GetDistrictGangs(),
    // GetAllDistricts()), so war.lua calls this instead of the array-returning version above.
    public func DistrictGangsCsv(key: String) -> String {
        let gangs: array<String> = this.DistrictGangs(key);
        let result: String = "";
        for gang in gangs {
            result += (StrLen(result) > 0 ? "," : "") + gang;
        }
        return result;
    }

// One-time migration from Lua's pre-port Store - Lua calls this once per save with its own
    // campaign.war.districts data serialized as "key|label|region|gang:value,gang:value,...;key|...",
    // so a save's already-accumulated influence isn't reset to the seeded default when this first loads
    // under the new system. Only seeds districts that don't already exist here - never overwrites native
    // progress, so it's safe to call more than once (e.g. if Lua's own cleanup lags behind).
    public func MigrateFromLua(serialized: String) {
        let entries: array<String> = StrSplit(serialized, ";");
        for entry in entries {
            if StrLen(entry) > 0 {
                let parts: array<String> = StrSplit(entry, "|");
                if ArraySize(parts) >= 4 {
                    let key: String = parts[0];
                    if this.FindDistrictIndex(key) < 0 {
                        let index: Int32 = this.EnsureDistrict(key, parts[1], parts[2], "");
                        let pairs: array<String> = StrSplit(parts[3], ",");
                        for pair in pairs {
                            let kv: array<String> = StrSplit(pair, ":");
                            if ArraySize(kv) == 2 {
                                this.SetInfluence(index, kv[0], StringToInt(kv[1]));
                            }
                        }
                    }
                }
            }
        }
        GRLog("Territorio: migracion desde Lua, " + IntToString(ArraySize(this.m_districtKeys)) + " distritos en total");
    }
}
