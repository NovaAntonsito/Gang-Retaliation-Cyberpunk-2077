module GangRetaliation

public class GRStronghold extends ScriptableSystem {
    private let m_siteGangs: array<String>;
    private let m_sitePos: array<Vector4>;
    private let m_siteFixed: array<Vector4>;
    private let m_siteChoiceLog: array<String>;

    private persistent let m_chosen: array<Int32>;
    private persistent let m_chosenX: array<Float>;
    private persistent let m_chosenY: array<Float>;
    private persistent let m_chosenZ: array<Float>;
    private let m_gangList: array<String>;

    private let m_candLoaded: Bool;
    private let m_candCount: Int32;
    private let m_candGangs: array<String>;
    private let m_candIds: array<String>;
    private let m_candNeighborhoods: array<String>;
    private let m_candTypes: array<String>;
    private let m_candFacts: array<String>;
    private let m_candPos: array<Vector4>;
    private let m_candNames: array<String>;
    private let m_candKnown: array<Bool>;
    private let m_candBad: array<Bool>;
    // Puntos de caza descartados por estar bajo tierra/cubiertos (solo esta sesion; se vuelven a descubrir con el rayo).
    private let m_coverPos: array<Vector4>;

    private let m_questPos: array<Vector4>;
    private let m_safePos: array<Vector4>;
    private let m_ticks: Int32;
    private let m_scanTick: Int32;
    private let m_scanDone: Bool;
    private let m_scanLogged: Bool;
    private let m_choiceWait: Int32;

    private let m_visitSite: Int32;
    private let m_visitPosts: Bool;
    private let m_visitNear: Bool;
    private let m_visitTries: Int32;
    private let m_siteMembers: array<Int32>;
    private let m_siteGuards: array<String>;
    // 2026-12-05 guard crew (RedFalcon): crew place of each m_siteGuards entry ("3,7,..."), from init.lua.
    private let m_siteCrew: array<String>;
    private let m_siteMappins: array<NewMappinID>;
    private let m_siteHasMappin: array<Bool>;
    private let m_siteMarks: array<ref<GRStrongholdMappinData>>;

    private let m_memberSites: array<Int32>;
    private let m_ids: array<Int32>;
    private let m_records: array<String>;
    private let m_appearances: array<String>;
    private let m_speakers: array<String>;
    private let m_ranks: array<Int32>;
    // 2026-12-04 (RedFalcon): every living Nemesis stays a member (bounty hunts look targets up here), but only the
    // ones init.lua picks for the site (max 5) stand at the stronghold; the rest are Unpost()ed.
    private let m_posted: array<Bool>;

    private let m_active: Bool;
    private let m_activeSite: Int32;
    private let m_activePos: Vector4;
    // 2026-12-01 (RedFalcon: "make the stronghold spawn in happen from further away when driving since vehicles are
    // faster"): reset distance for the active stronghold. 100 m normally; 180 m when it was spawned from a vehicle at
    // up to 150 m (otherwise the 100 m reset would remove it the instant it spawned). Drops back to 100 m as soon as
    // V has been within 100 m of it, so parking 120 m out and walking in doesn't reset it, and chasers still work.
    // 2026-12-05 (RedFalcon): with the 120 m spawn, 150 m normally (a 30 m buffer past the spawn line) and 200 m when
    // spawned from further out, dropping to 150 m once V has been within 120 m.
    private let m_resetDistance: Float;
    // true while the active stronghold was spawned with V in a vehicle (longer ground wait).
    private let m_drivingSpawn: Bool;
    private let m_cleared: Bool;

    private let m_pending: array<ref<GRPendingPost>>;
    private let m_populating: Bool;
    private let m_announced: Bool;
    private let m_fillTicks: Int32;
    private let m_placed: Int32;
    private let m_failed: Int32;
    private let m_fillStats: array<Int32>;
    // 2026-12-05 (RedFalcon): guards that spawned with no ground found under them, checked ~5 s later
    // (Tick runs about once a second) to see whether they kept their height or fell through.
    private let m_groundlessIDs: array<EntityID>;
    private let m_groundlessZ: array<Float>;
    private let m_groundlessTicks: array<Int32>;
    private let m_groundlessPosts: array<ref<GRPendingPost>>;
    // 2026-12-28 (RedFalcon: two Tyger Claws guards in the floor): guards moved down onto found ground (over 0.3 m), checked
    // until V is near in case that ground was only what had loaded so far. See CheckLowered.
    private let m_loweredIDs: array<EntityID>;
    private let m_loweredPos: array<Vector4>;
    private let m_loweredTicks: array<Int32>;
    private let m_loweredLifts: array<Int32>;

    private let m_events: array<String>;

    // Caza del Bounty Board: m_hunt = Nemesis del contrato cuando el grupo activo es una caza (0 = guarida).
    private let m_hunt: Int32;
    private let m_huntWait: Int32;
    private let m_huntLog: String;
    // Origen del spawn: Nemesis que aparecieron en su guarida en esta activacion (contratos de Jefe "en su guarida").
    private let m_origins: array<Int32>;

    private persistent let m_mapFilterSeeded: Bool;
    private let m_mapCustom: Bool;
    private let m_mapFilterOn: Bool;

    public static func Get(gi: GameInstance) -> ref<GRStronghold> {
        return GameInstance.GetScriptableSystemsContainer(gi).Get(n"GangRetaliation.GRStronghold") as GRStronghold;
    }

    // These "Guarida (...)"/"Guaridas auto: ..." messages always write to gamelog.log regardless of the
    // debugLog setting (they're placement/scanning records, not purely debug-gated chatter) - this adds
    // an independent, optional on-screen mirror (debugOnScreen + debugOnScreenStronghold) without
    // changing that unconditional file-write behavior.
    private func Log(msg: String) {
        GRLog(msg);
        GRPushDebugLine(this.GetGameInstance(), msg, "Stronghold");
    }

    public static func MapFilter() -> gamedataWorldMapFilter {
        return gamedataWorldMapFilter.RelicDeviceFilter;
    }

    public func IsMapFilterSeeded() -> Bool { return this.m_mapFilterSeeded; }
    public func IsMapCustom() -> Bool { return this.m_mapCustom; }
    public func IsMapFilterOn() -> Bool { return this.m_mapFilterOn; }

    public func MarkMapFilterSeeded() {
        this.m_mapFilterSeeded = true;
        this.Log("Mapa: filtro GUARIDAS prendido por primera vez en esta partida");
    }

    public func SetMapFilter(custom: Bool, on: Bool) {
        let changed: Bool = (custom && !this.m_mapCustom) || (!custom && this.m_mapCustom)
            || (on && !this.m_mapFilterOn) || (!on && this.m_mapFilterOn);
        this.m_mapCustom = custom;
        this.m_mapFilterOn = on;
        if changed {
            let customText: String = custom ? "si" : "no";
            let onText: String = on ? "marcada" : "sin marcar";
            this.Log("Mapa: filtro rapido PERSONALIZADA = " + customText + ", casilla GUARIDAS = " + onText);
        }
    }

    // 2026-12-05 (RedFalcon: "in more open areas they come out of nowhere"): 70 -> 120 m on foot; reset, far check
    // and driving check moved out with it (see m_resetDistance).
    public static func SpawnDistance() -> Float { return 120.0; }
    // 2026-12-01: while V is driving (see m_resetDistance).
    // 2026-12-05 (RedFalcon): 150 -> 120 m, same as on foot - at 136 m in a car 15 of 20 posts spawned without ground.
    public static func SpawnDistanceDriving() -> Float { return 120.0; }
    public static func CheckDistanceDriving() -> Float { return 250.0; }
    public static func ForcedDistance() -> Float { return 45.0; }
    public static func SightWait() -> Int32 { return 8; }
    public static func GroundWait() -> Int32 { return 10; }
    // 2026-12-05 (RedFalcon): a stronghold spawned while V drives waits twice as long for ground (V keeps closing in).
    public static func GroundWaitDriving() -> Int32 { return 20; }
    // Largest downward move onto found ground (m); more than this is treated as a possible lower floor.
    // 2026-12-22 (RedFalcon: boss #322 in the floor at ma_wat_nid_27): was 2.0; spawned from 119 m, the ray hit something
    // 1.73 m under a floor that most likely hadn't loaded.
    public static func MaxSnapDrop() -> Float { return 1.5; }
    // Raised 5 -> 20, 2026-11-27 (user: "a single enemy at a stronghold is silly") - confirmed in game via
    // gamelog.log: arriving at a Tyger Claws stronghold logged "posts 1/20 (navmesh loaded)" then "first
    // attempt, 1 appear, 19 still without a spot" - every post but the boss's own fixed center point gave
    // up permanently (FillPosts, post.waited >= SpotWait()) within 5 real seconds because the surrounding
    // area's navmesh genuinely hadn't finished streaming in yet (confirmed - PostSpot's own
    // GetNearestNavmeshPointBelowOnlyHumanNavmesh call returns a zero vector until that chunk loads). Once
    // a post's waited counter hits the limit it's gone for good for that visit (ArrayErase from m_pending,
    // this.m_failed += 1) - there's no second chance, so the timeout has to outlast realistic streaming
    // time, not just the "is this point fundamentally unreachable" case it was tuned for. Also used by
    // Revalidate()'s own separate retry budget (m_visitTries < SpotWait()) for the same reason - a slower
    // give-up there means more chances to find a well-navmeshed stronghold center before settling.
    public static func SpotWait() -> Int32 { return 20; }
    public static func WideRadius() -> Float { return 18.0; }
    public static func HuntWideRadius() -> Float { return 6.0; }
    public static func CheckDistance() -> Float { return 200.0; }
    public static func ResetDistance() -> Float { return 150.0; }
    public static func ResetDistanceFar() -> Float { return 200.0; }
    public static func MinPosts() -> Int32 { return 14; }

    private func OnDetach() {
        let i: Int32 = 0;
        while i < ArraySize(this.m_siteGangs) {
            this.RemoveSiteMappin(i);
            i += 1;
        }
    }

    // 2026-11-30: positions now come straight from the curated candidate pool instead of a separate
    // hardcoded constant per gang - every gang's own "Always <Gang>" rows guarantee at least one, except
    // Barghest's (all 3 are in Dogtown) which stay ineligible pre-EP1 by design, same as the old
    // `if IsEP1() { AddSite("Barghest", ...) }` special case this replaces. A gang only gets a site
    // registered once it actually has an eligible row - generalizes that same guard to any gang, not just
    // Barghest, so none of them ever end up anchored at an empty (0,0,0) fallback.
    private func EnsureSites() {
        if ArraySize(this.m_siteGangs) > 0 {
            return;
        }
        this.EnsureCandidates();
        let gangs: array<String> = GRIntelSystem.Gangs();
        for gang in gangs {
            if this.HasCandidates(gang) {
                let pos: Vector4 = this.FirstEligiblePosition(gang);
                this.AddSite(gang, pos.X, pos.Y, pos.Z);
            }
        }
        this.ApplyChoices();
    }

    private func FirstEligiblePosition(gang: String) -> Vector4 {
        let i: Int32 = 0;
        while i < this.m_candCount {
            if this.IsRowEligible(i, gang) {
                return this.m_candPos[i];
            }
            i += 1;
        }
        return Vector4.EmptyVector();
    }

    private func AddSite(gang: String, x: Float, y: Float, z: Float) {
        let none: NewMappinID;
        ArrayPush(this.m_siteGangs, gang);
        ArrayPush(this.m_sitePos, new Vector4(x, y, z, 1.0));
        ArrayPush(this.m_siteFixed, new Vector4(x, y, z, 1.0));
        ArrayPush(this.m_siteChoiceLog, "");
        ArrayPush(this.m_siteMembers, 0);
        ArrayPush(this.m_siteGuards, "");
        ArrayPush(this.m_siteCrew, "");
        ArrayPush(this.m_siteMappins, none);
        ArrayPush(this.m_siteHasMappin, false);
        ArrayPush(this.m_siteMarks, null);
    }

    private func FindSite(gang: String) -> Int32 {
        this.EnsureSites();
        let i: Int32 = 0;
        while i < ArraySize(this.m_siteGangs) {
            if Equals(this.m_siteGangs[i], gang) {
                return i;
            }
            i += 1;
        }
        return -1;
    }

    private func IsValidSite(site: Int32) -> Bool {
        this.EnsureSites();
        return site >= 0 && site < ArraySize(this.m_siteGangs);
    }

    private func RemoveSiteMappin(site: Int32) {
        if this.m_siteHasMappin[site] {
            GameInstance.GetMappinSystem(this.GetGameInstance()).UnregisterMappin(this.m_siteMappins[site]);
            this.m_siteHasMappin[site] = false;
            this.m_siteMarks[site] = null;
        }
    }

    private func RefreshMappins() {
        let intel: ref<GRIntelSystem> = GRIntelSystem.Get(this.GetGameInstance());
        let settings: ref<GRSettings> = GRSettings.Get(this.GetGameInstance());
        let debugAll: Bool = IsDefined(settings) && settings.revealHiddenSites;
        let i: Int32 = 0;
        while i < ArraySize(this.m_siteGangs) {
            let located: Bool = !IsDefined(intel) || intel.IsLocated(this.m_siteGangs[i]);
            let occupied: Bool = this.m_siteMembers[i] > 0 && (located || debugAll);
            if occupied && !this.m_siteHasMappin[i] {
                let data: MappinData;
                let mark: ref<GRStrongholdMappinData> = new GRStrongholdMappinData();
                mark.gang = this.m_siteGangs[i];
                this.m_siteMarks[i] = mark;
                data.mappinType = t"Mappins.GRStrongholdMappinDefinition";
                data.variant = gamedataMappinVariant.CPO_PingDoorVariant;
                data.active = true;
                data.scriptData = mark;
                this.m_siteMappins[i] = GameInstance.GetMappinSystem(this.GetGameInstance()).RegisterMappin(data, this.m_sitePos[i]);
                this.m_siteHasMappin[i] = true;
                if located {
                    this.Log("Guarida (" + this.m_siteGangs[i] + "): ocupada y localizada, en el mapa");
                } else {
                    this.Log("Guarida (" + this.m_siteGangs[i] + "): visible por debug (intel " + IntToString(intel.GetIntel(this.m_siteGangs[i])) + "%)");
                }
            } else if !occupied && this.m_siteHasMappin[i] {
                this.RemoveSiteMappin(i);
                this.Log("Guarida (" + this.m_siteGangs[i] + "): vacia o sin localizar, fuera del mapa");
            }
            i += 1;
        }
    }

    private func MarkLocated(gang: String, reason: String) {
        let intel: ref<GRIntelSystem> = GRIntelSystem.Get(this.GetGameInstance());
        if IsDefined(intel) {
            intel.MarkLocated(gang, reason);
        }
    }


    public func ClearMembers() {
        this.EnsureSites();
        ArrayClear(this.m_memberSites);
        ArrayClear(this.m_ids);
        ArrayClear(this.m_records);
        ArrayClear(this.m_appearances);
        ArrayClear(this.m_speakers);
        ArrayClear(this.m_ranks);
        ArrayClear(this.m_posted);
        let i: Int32 = 0;
        while i < ArraySize(this.m_siteGangs) {
            this.m_siteMembers[i] = 0;
            this.m_siteGuards[i] = "";
            this.m_siteCrew[i] = "";
            i += 1;
        }
    }

    public func AddMember(gang: String, nemesisId: Int32, recordID: String, appearance: String, speaker: String, rank: Int32) {
        let site: Int32 = this.FindSite(gang);
        if site < 0 || this.m_siteMembers[site] >= 20 {
            return;
        }
        ArrayPush(this.m_memberSites, site);
        ArrayPush(this.m_ids, nemesisId);
        ArrayPush(this.m_records, recordID);
        ArrayPush(this.m_appearances, appearance);
        ArrayPush(this.m_speakers, speaker);
        ArrayPush(this.m_ranks, rank);
        ArrayPush(this.m_posted, true);
        this.m_siteMembers[site] = this.m_siteMembers[site] + 1;
    }

    // A member who is not posted at the stronghold (still a member for bounty hunts).
    public func Unpost(nemesisId: Int32) {
        let i: Int32 = ArrayFindFirst(this.m_ids, nemesisId);
        if i >= 0 {
            this.m_posted[i] = false;
        }
    }

    public func SetGuards(gang: String, records: String) {
        let site: Int32 = this.FindSite(gang);
        if site >= 0 {
            this.m_siteGuards[site] = records;
        }
    }

    // 2026-12-05 guard crew: the crew place of each guard in SetGuards' list, same order.
    public func SetGuardCrew(gang: String, slots: String) {
        let site: Int32 = this.FindSite(gang);
        if site >= 0 {
            this.m_siteCrew[site] = slots;
        }
    }

    // GRSpawner reports a crew guard lost (dead or now a Nemesis): "crewlost:<gang>:<place>:<reason>" for init.lua.
    public func AddEvent(ev: String) {
        ArrayPush(this.m_events, ev);
    }

    private func CrewTag(site: Int32, crew: array<String>, i: Int32) -> String {
        if i < ArraySize(crew) && StrLen(crew[i]) > 0 {
            return this.m_siteGangs[site] + ":" + crew[i];
        }
        return "";
    }

    public func TakeEvent() -> String {
        if ArraySize(this.m_events) == 0 {
            return "";
        }
        let first: String = this.m_events[0];
        ArrayErase(this.m_events, 0);
        return first;
    }


    public func IsMember(nemesisId: Int32) -> Bool {
        return ArrayFindFirst(this.m_ids, nemesisId) >= 0;
    }

    // 2026-12-05 (RedFalcon: intel shards too common at a stronghold): true when pos is within radius of any site.
    public func IsNearAnySite(pos: Vector4, radius: Float) -> Bool {
        this.EnsureSites();
        let i: Int32 = 0;
        while i < ArraySize(this.m_sitePos) {
            if !Vector4.IsZero(this.m_sitePos[i]) && Vector4.Distance2D(pos, this.m_sitePos[i]) <= radius {
                return true;
            }
            i += 1;
        }
        return false;
    }

    // 2026-12-05 (RedFalcon: "they shouldnt drop shards near only their own stronghold"): same as
    // IsNearAnySite, but only this gang's site counts.
    public func IsNearGangSite(pos: Vector4, gang: String, radius: Float) -> Bool {
        this.EnsureSites();
        let i: Int32 = 0;
        while i < ArraySize(this.m_sitePos) {
            if Equals(this.m_siteGangs[i], gang) && !Vector4.IsZero(this.m_sitePos[i])
                && Vector4.Distance2D(pos, this.m_sitePos[i]) <= radius {
                return true;
            }
            i += 1;
        }
        return false;
    }

    // 2026-12-11 (RedFalcon, fleers that ran to a bare spot 150 m away sometimes jumped there off-screen: "can we just target
    // the next stronghold not causing a cross by V?" / "any spot should count ... active strongholds"): the nearest
    // stronghold of ANY gang whose direction from pos doesn't run back past V (angle to `away` <= 90 deg), at least
    // minDist away (skips the one being fought at). -1 = none.
    public func NearestSiteNotPastV(pos: Vector4, away: Vector4, minDist: Float) -> Int32 {
        this.EnsureSites();
        let best: Int32 = -1;
        let bestDist: Float = 0.0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_sitePos) {
            let site: Vector4 = this.m_sitePos[i];
            if !Vector4.IsZero(site) {
                let to: Vector4 = site - pos;
                to.Z = 0.0;
                let d: Float = Vector4.Length(to);
                if d >= minDist && (best < 0 || d < bestDist) && !(Vector4.Length(away) > 0.5 && Vector4.GetAngleBetween(to, away) > 90.0) {
                    best = i;
                    bestDist = d;
                }
            }
            i += 1;
        }
        return best;
    }

    public func GetSitePosAt(site: Int32) -> Vector4 {
        return this.IsValidSite(site) ? this.m_sitePos[site] : Vector4.EmptyVector();
    }

    public func GetSiteGangAt(site: Int32) -> String {
        return this.IsValidSite(site) ? this.m_siteGangs[site] : "";
    }

    public func HasSite(gang: String) -> Bool {
        return this.FindSite(gang) >= 0;
    }

    public func GetSiteCount() -> Int32 {
        this.EnsureSites();
        return ArraySize(this.m_siteGangs);
    }

    public func GetSiteGang(site: Int32) -> String {
        if !this.IsValidSite(site) {
            return "";
        }
        return this.m_siteGangs[site];
    }

    public func GetSiteMemberCount(site: Int32) -> Int32 {
        if !this.IsValidSite(site) {
            return 0;
        }
        return this.m_siteMembers[site];
    }

    public func GetSitePosition(site: Int32) -> Vector4 {
        if !this.IsValidSite(site) {
            return Vector4.EmptyVector();
        }
        return this.m_sitePos[site];
    }

    public func IsSiteOccupied(site: Int32) -> Bool {
        return this.GetSiteMemberCount(site) > 0;
    }

    public func GetGangSitePosition(gang: String) -> Vector4 {
        let site: Int32 = this.FindSite(gang);
        if site < 0 {
            return Vector4.EmptyVector();
        }
        return this.m_sitePos[site];
    }

    public func IsLairMember(nemesisId: Int32) -> Bool {
        return nemesisId > 0 && ArrayContains(this.m_ids, nemesisId);
    }

    public func SpawnedInLair(nemesisId: Int32) -> Bool {
        return nemesisId > 0 && ArrayContains(this.m_origins, nemesisId);
    }

    public func GetHuntId() -> Int32 {
        return this.m_active ? this.m_hunt : 0;
    }

    // Punto real para la zona de caza de un contrato: un POI de la banda (outpost/gangwatch) que no sea la guarida actual,
    // sin mision ni zona segura cerca. Si no hay, el sitio fijo de la banda si la guarida se mudo. Vacio = sin punto.
    // Cada candidato (y el sitio fijo) se valida contra la SUPERFICIE: si hay una superficie a mas de 6 m por encima del POI esta bajo tierra/cubierto y se descarta.
    // Sin datos de colision (POI lejano, sin streamear) NO se descarta; validated = true solo si el rayo dio datos con V a <= 150 m (si no, GRBounties lo revalida a < 200 m).
    // Devuelve la posicion del POI (Z original); surfaceZ = superficie mas alta medida (0 si no hay datos); useZ = Z a usar para pin y spawn (la del suelo si validated).
    public func HasHuntCandidates(gang: String) -> Bool {
        let site: Int32 = this.FindSite(gang);
        let lair: Vector4 = site >= 0 ? this.m_sitePos[site] : Vector4.EmptyVector();
        let i: Int32 = 0;
        while i < this.m_candCount {
            if this.IsRowEligible(i, gang) && !this.m_candBad[i] {
                if site < 0 || Vector4.Distance2D(this.m_candPos[i], lair) > 150.0 {
                    return true;
                }
            }
            i += 1;
        }
        return site >= 0 && Vector4.Distance2D(this.m_siteFixed[site], lair) > 150.0;
    }

    // 2026-11-30: no longer verifies the candidate against live surface/navmesh data before offering it
    // (SurfaceVerdict, removed) - positions are the user's curated NewCoords, trusted directly the same
    // way strongholds trust them now. validated/surfaceZ/useZ stay in the signature since RevalidateHunt
    // (Rewards.reds) still re-checks the actual chosen point's surface/reachability as V gets closer
    // (kept - see Stronghold overhaul notes, that recheck is about the random circle-offset spawn point,
    // not about verifying the anchor is real).
    public func PickHuntSpot(gang: String, nemesisId: Int32, out validated: Bool, out surfaceZ: Float, out useZ: Float) -> Vector4 {
        let site: Int32 = this.FindSite(gang);
        let lair: Vector4 = site >= 0 ? this.m_sitePos[site] : Vector4.EmptyVector();
        let good: array<Int32>;
        let loose: array<Int32>;
        let i: Int32 = 0;
        while i < this.m_candCount {
            if this.IsRowEligible(i, gang) && !this.m_candBad[i] && !this.IsCovered(this.m_candPos[i]) {
                let pos: Vector4 = this.m_candPos[i];
                if site < 0 || Vector4.Distance2D(pos, lair) > 150.0 {
                    if !this.IsNearOtherSite(-1, pos, 150.0) && !this.IsNearMappin(true, pos, 150.0) && !this.IsNearMappin(false, pos, 60.0) {
                        ArrayPush(good, i);
                    } else {
                        ArrayPush(loose, i);
                    }
                }
            }
            i += 1;
        }
        let label: String = "";
        let cand: Int32 = -1;
        if ArraySize(good) > 0 {
            cand = good[Min(RandRange(0, ArraySize(good)), ArraySize(good) - 1)];
        } else if ArraySize(loose) > 0 {
            cand = loose[Min(RandRange(0, ArraySize(loose)), ArraySize(loose) - 1)];
            label = " (cerca de una mision o zona segura: no habia otro)";
        }
        if cand >= 0 {
            validated = true;
            surfaceZ = this.m_candPos[cand].Z;
            useZ = this.m_candPos[cand].Z;
            GRLog("Caza #" + IntToString(nemesisId) + " (" + gang + "): punto en " + this.m_candIds[cand] + label + " | " + IntToString(ArraySize(good))
                + " validos, " + IntToString(ArraySize(loose)) + " de reserva");
            return this.m_candPos[cand];
        }
        if site >= 0 && Vector4.Distance2D(this.m_siteFixed[site], lair) > 150.0 && !this.IsCovered(this.m_siteFixed[site]) {
            validated = true;
            surfaceZ = this.m_siteFixed[site].Z;
            useZ = this.m_siteFixed[site].Z;
            GRLog("Caza #" + IntToString(nemesisId) + " (" + gang + "): sin POI de la banda con posicion, punto en su sitio fijo (la guarida se mudo)");
            return this.m_siteFixed[site];
        }
        validated = false;
        surfaceZ = 0.0;
        useZ = 0.0;
        return Vector4.EmptyVector();
    }

    private func IsCovered(pos: Vector4) -> Bool {
        for covered in this.m_coverPos {
            if Vector4.Distance2D(covered, pos) < 2.0 {
                return true;
            }
        }
        return false;
    }

    // Lo usa GRBounties al revalidar de cerca: anota el punto como cubierto para que PickHuntSpot no lo vuelva a elegir.
    public func MarkCovered(pos: Vector4) {
        if !this.IsCovered(pos) {
            ArrayPush(this.m_coverPos, pos);
        }
    }

    // Id del POI candidato en esa posicion (para los logs), o "sitio fijo".
    public func CandidateLabel(pos: Vector4) -> String {
        this.EnsureCandidates();
        let i: Int32 = 0;
        while i < this.m_candCount {
            if this.m_candKnown[i] && Vector4.Distance2D(this.m_candPos[i], pos) < 2.0 {
                return this.m_candIds[i];
            }
            i += 1;
        }
        return "(sitio fijo)";
    }

    public func IsActive() -> Bool {
        return this.m_active;
    }

    // 2026-11-30 (user's call: "make the 100m chase locked on the centerpoint... once V is more than 100m
    // from the center of the stronghold spawn, they begin deescalation") - GRSpawner.TickGuards needs the
    // site's own anchor, not each guard's current (possibly wandered-off) position, to decide that.
    public func GetActivePos() -> Vector4 {
        return this.m_activePos;
    }

    // Used by Detection.reds to exclude a leftover mook from "escaped" Nemesis promotion once this fight's
    // actual Nemeses are already all down - see AllNemesesNeutralized().
    public func IsActiveSiteCleared() -> Bool {
        return this.m_active && this.m_cleared;
    }

    public func GetActiveGang() -> String {
        if !this.m_active {
            return "";
        }
        return this.GetSiteGang(this.m_activeSite);
    }

    public func GetNearestSite() -> Int32 {
        return this.FindNearest(false);
    }

    public func GetNearestGang() -> String {
        return this.GetSiteGang(this.FindNearest(false));
    }

    public func GetNearestDistance() -> Float {
        return this.GetSiteDistance(this.FindNearest(false));
    }

    // Debug-only: the guard roster (no Nemeses) for whichever known site is nearest V right now, for the
    // guard-preview spawn tool (SpawnGuardPreview) - so standing at a stronghold's coordinates and pressing
    // the key just works, without needing a separate gang-selection step.
    public func GetNearestGuards() -> String {
        let site: Int32 = this.FindNearest(false);
        if !this.IsValidSite(site) {
            return "";
        }
        return this.m_siteGuards[site];
    }

    public func GetSiteDistance(site: Int32) -> Float {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !this.IsValidSite(site) || !IsDefined(player) {
            return -1.0;
        }
        let pos: Vector4 = player.GetWorldPosition();
        return Vector4.Distance2D(pos, this.m_sitePos[site]);
    }

    public func GetNearestInfo() -> String {
        let site: Int32 = this.FindNearest(false);
        if site < 0 {
            return "Stronghold: no sites";
        }
        let inside: Int32 = this.m_siteMembers[site];
        let info: String = "Nearest stronghold: " + this.m_siteGangs[site] + ", " + IntToString(Cast<Int32>(this.GetSiteDistance(site)))
            + " m, " + IntToString(inside) + " inside";
        if inside == 0 {
            info += " (nobody alive: off the map, won't spawn)";
        }
        if this.m_active {
            if this.m_activeSite == site {
                info += " (active)";
            } else {
                info += " | active: " + this.m_siteGangs[this.m_activeSite];
            }
        }
        return info;
    }

    private func FindNearest(occupiedOnly: Bool) -> Int32 {
        this.EnsureSites();
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) {
            return -1;
        }
        let pos: Vector4 = player.GetWorldPosition();
        let best: Int32 = -1;
        let bestDistance: Float = 0.0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_siteGangs) {
            if !occupiedOnly || this.m_siteMembers[i] > 0 {
                let distance: Float = Vector4.Distance2D(pos, this.m_sitePos[i]);
                if best < 0 || distance < bestDistance {
                    best = i;
                    bestDistance = distance;
                }
            }
            i += 1;
        }
        return best;
    }


    public func Respawn() {
        if this.m_active {
            GRSpawner.Get(this.GetGameInstance()).DespawnAll();
            this.m_active = false;
            this.StopPopulating();
        }
    }

    public func DevTeleport(gang: String) -> Bool {
        let site: Int32 = this.FindSite(gang);
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if site < 0 || !IsDefined(player) {
            return false;
        }
        let pos: Vector4 = this.m_sitePos[site];
        pos.Z += 0.5;
        // Solo con suelo comprobado en el destino (si la zona no esta cargada, V caeria bajo el mapa): si no hay, no se mueve a V.
        let groundZ: Float = 0.0;
        let here: Vector4 = player.GetWorldPosition();
        if !GRGroundBetween(this.GetGameInstance(), pos.X, pos.Y, pos.Z + 4.0, pos.Z - 40.0, groundZ) {
            GRLog("Guarida: DevTeleport a " + gang + " cancelado: sin suelo cargado en " + IntToString(Cast<Int32>(pos.X)) + "," + IntToString(Cast<Int32>(pos.Y)) + " (a "
                + IntToString(Cast<Int32>(Vector4.Distance2D(here, pos))) + " m de V), V no se movio");
            return false;
        }
        pos.Z = groundZ + 0.5;
        GameInstance.GetTeleportationFacility(this.GetGameInstance()).Teleport(player, pos, Vector4.ToRotation(player.GetWorldForward()));
        return true;
    }

    public func TestSite(x: Float, y: Float, z: Float) -> Int32 {
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        let center: Vector4 = new Vector4(x, y, z, 1.0);
        let ok: Int32 = 0;
        let i: Int32 = 0;
        while i < 20 {
            let radius: Float = 0.0;
            let angle: Float = 0.0;
            if i >= 1 && i < 5 {
                radius = 5.0;
                angle = Cast<Float>(i) * 2.1;
            } else if i >= 5 && i < 13 {
                radius = 10.0;
                angle = 2.0 * Pi() * Cast<Float>(i - 5) / 8.0;
            } else if i >= 13 {
                radius = 17.0;
                angle = 2.0 * Pi() * Cast<Float>(i - 13) / 7.0 + 0.4;
            }
            let none: array<Vector4>;
            if !Vector4.IsZero(this.FindPost(spawner, center, angle, radius, none)) {
                ok += 1;
            }
            i += 1;
        }
        return ok;
    }

    // Debug-only: same 20-point ring layout as TestSite(), but reports PostSpotReason() for every point
    // that failed instead of just a pass/fail count - added 2026-11-27 to root-cause a site stuck at 1/20
    // across many sessions/restarts despite the user confirming plenty of real physical room there (ruled
    // out navmesh-streaming lag, which SpotWait() already covers). Only checks the primary (scale 1.0)
    // candidate per point, not FindPost's own smaller fallback scales (0.7/0.4) - close enough to diagnose
    // the dominant failure reason without tripling the output.
    public func TestSiteVerbose(x: Float, y: Float, z: Float) -> String {
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        let center: Vector4 = new Vector4(x, y, z, 1.0);
        let detail: String = "";
        let ok: Int32 = 0;
        let i: Int32 = 0;
        while i < 20 {
            let radius: Float = 0.0;
            let angle: Float = 0.0;
            if i >= 1 && i < 5 {
                radius = 5.0;
                angle = Cast<Float>(i) * 2.1;
            } else if i >= 5 && i < 13 {
                radius = 10.0;
                angle = 2.0 * Pi() * Cast<Float>(i - 5) / 8.0;
            } else if i >= 13 {
                radius = 17.0;
                angle = 2.0 * Pi() * Cast<Float>(i - 13) / 7.0 + 0.4;
            }
            let reason: String = spawner.PostSpotReason(center, angle, radius);
            if Equals(reason, "ok") {
                ok += 1;
            } else {
                detail += "[" + IntToString(i) + "] r=" + FloatToStringPrec(radius, 1) + " a=" + FloatToStringPrec(angle, 2) + ": " + reason + " | ";
            }
            i += 1;
        }
        return IntToString(ok) + "/20 ok | " + detail;
    }

    // Debug-only (2026-12-21, RedFalcon: "would the spot i'm standing in be considered valid for spawning an enemy based on
    // the location of the closest stronghold" - to find out why guards sometimes appear inside walls/buildings): judges V's
    // spot as a guard post of the active stronghold (else the nearest site). See GRSpawner.DevCheckPost.
    public func DevCheckSpot(strict: Bool) -> String {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        if !IsDefined(player) || !IsDefined(spawner) {
            return "FAIL no player";
        }
        // 2026-12-21 (RedFalcon, screenshot: measured 552 m against the one current Maelstrom site): the closest of the
        // active stronghold, every gang's current site and every candidate row, so a spot can be checked wherever a
        // stronghold has been or could be.
        this.EnsureSites();
        this.EnsureCandidates();
        let at: Vector4 = player.GetWorldPosition();
        let center: Vector4;
        let label: String = "";
        let best: Float = -1.0;
        if this.m_active {
            center = this.m_activePos;
            label = this.ActiveLabel() + " (active)";
            best = Vector4.Distance2D(at, center);
        }
        let i: Int32 = 0;
        while i < ArraySize(this.m_sitePos) {
            let d: Float = Vector4.Distance2D(at, this.m_sitePos[i]);
            if best < 0.0 || d < best - 0.5 {
                best = d;
                center = this.m_sitePos[i];
                label = this.m_siteGangs[i] + " @ " + this.SiteLabel(i) + " (current site)";
            }
            i += 1;
        }
        i = 0;
        while i < this.m_candCount {
            let d: Float = Vector4.Distance2D(at, this.m_candPos[i]);
            if best < 0.0 || d < best - 0.5 {
                best = d;
                center = this.m_candPos[i];
                label = this.m_candGangs[i] + " @ " + this.m_candIds[i] + " (candidate, not in use)";
            }
            i += 1;
        }
        if best < 0.0 {
            return "FAIL no stronghold sites";
        }
        return spawner.DevCheckPost(center, at, label, strict);
    }

    private func GangSlot(gang: String) -> Int32 {
        if ArraySize(this.m_gangList) == 0 {
            let gangs: array<String> = GRIntelSystem.Gangs();
            this.m_gangList = gangs;
        }
        let i: Int32 = 0;
        while i < ArraySize(this.m_gangList) {
            if Equals(this.m_gangList[i], gang) {
                return i;
            }
            i += 1;
        }
        return -1;
    }

    private func EnsureChoices() {
        this.GangSlot("");
        let count: Int32 = ArraySize(this.m_gangList);
        while ArraySize(this.m_chosen) < count {
            ArrayPush(this.m_chosen, 0);
        }
        while ArraySize(this.m_chosenX) < count {
            ArrayPush(this.m_chosenX, 0.0);
        }
        while ArraySize(this.m_chosenY) < count {
            ArrayPush(this.m_chosenY, 0.0);
        }
        while ArraySize(this.m_chosenZ) < count {
            ArrayPush(this.m_chosenZ, 0.0);
        }
    }

    // 2026-11-30: rebuilt around the user's hand-curated 153-row export (Other/
    // stronghold_candidates_export.xlsx) - positions are NewCoords, trusted directly, so there is no more
    // live mappin-discovery/journal-hash matching step. Every row is "known" the instant it's loaded;
    // EnsureJournalHashes/FindCandidate/IsSafeVariant's POI-matching half are gone with it (ScanMappins
    // below keeps only the quest/safe-zone mappin collection IsNearMappin still legitimately needs).
    private func EnsureCandidates() {
        if this.m_candLoaded {
            return;
        }
        this.m_candLoaded = true;
        this.m_candGangs = GRStrongholdCandidates.Gangs();
        this.m_candIds = GRStrongholdCandidates.Ids();
        this.m_candNeighborhoods = GRStrongholdCandidates.Neighborhoods();
        this.m_candTypes = GRStrongholdCandidates.Types();
        this.m_candFacts = GRStrongholdCandidates.CompletionFacts();
        let xs: array<Float> = GRStrongholdCandidates.PosX();
        let ys: array<Float> = GRStrongholdCandidates.PosY();
        let zs: array<Float> = GRStrongholdCandidates.PosZ();
        this.m_candCount = Min(GRStrongholdCandidates.Count(), Min(ArraySize(xs), Min(ArraySize(ys), ArraySize(zs))));
        let i: Int32 = 0;
        while i < this.m_candCount {
            ArrayPush(this.m_candPos, new Vector4(xs[i], ys[i], zs[i], 1.0));
            ArrayPush(this.m_candNames, this.m_candIds[i]);
            ArrayPush(this.m_candKnown, true);
            ArrayPush(this.m_candBad, false);
            i += 1;
        }
    }

    // Dogtown lockout - overrides every other rule. Generalizes the old Barghest-only IsEP1() gate in
    // EnsureSites() (now removed) to every Dogtown-neighborhood row regardless of gang/type.
    private func IsDogtownLocked(neighborhood: String) -> Bool {
        return StrBeginsWith(neighborhood, "Dogtown") && !IsEP1();
    }

    // Real completion check for a Gig/Quest/Cyberpsycho/Minor Activity row's gating id, resolved
    // 2026-11-30 via WolvenKit.CLI (see StrongholdCandidates.CompletionFacts()' header comment for the
    // full method). "NONE" = no gate (Always* rows). "JOURNAL" = the one id (q110_voodoo) that's a real
    // main quest, checked via the same JournalManager pattern GRSpawner.GetQuestGateRequirement() already
    // uses. "UNRESOLVED" = fails closed (never completes) - the row stays exclusive to its own gang.
    private func IsRowIdComplete(fact: String) -> Bool {
        if Equals(fact, "NONE") {
            return true;
        }
        if Equals(fact, "UNRESOLVED") {
            return false;
        }
        if Equals(fact, "JOURNAL") {
            let journal: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
            if !IsDefined(journal) {
                return false;
            }
            let entry: wref<JournalEntry> = journal.GetEntryByString("quests/main_quest/act_01/q110_voodoo", "gameJournalQuest");
            return IsDefined(entry) && Equals(journal.GetEntryState(entry), gameJournalEntryState.Succeeded);
        }
        let quests: ref<QuestsSystem> = GameInstance.GetQuestsSystem(this.GetGameInstance());
        return IsDefined(quests) && quests.GetFact(StringToName(fact)) > 0;
    }

    private func HasTerritoryFoothold(neighborhood: String, gang: String) -> Bool {
        let territory: ref<GRTerritory> = GRTerritory.Get(this.GetGameInstance());
        if !IsDefined(territory) {
            return false;
        }
        let gangs: array<String> = territory.DistrictGangs(neighborhood);
        for g in gangs {
            if Equals(g, gang) {
                return true;
            }
        }
        return false;
    }

    // Core eligibility rule for a candidate row - see the user's original spec (NOTES.md "Stronghold
    // overhaul") and StrongholdCandidates.reds' header comment for the full Type taxonomy.
    public func IsRowEligible(index: Int32, gang: String) -> Bool {
        if index < 0 || index >= this.m_candCount {
            return false;
        }
        if this.IsDogtownLocked(this.m_candNeighborhoods[index]) {
            return false;
        }
        let typ: String = this.m_candTypes[index];
        if StrBeginsWith(typ, "Always ") {
            let suffix: String = StrReplace(typ, "Always ", "");
            if Equals(suffix, "Free") {
                return this.HasTerritoryFoothold(this.m_candNeighborhoods[index], gang);
            }
            return Equals(suffix, gang);
        }
        // 2026-12-01 (RedFalcon): only a Minor Activity row is always open to its own gang (the vanilla
        // encounter there already belongs to that gang). Gig / Quest / Cyberpsycho rows are closed to EVERY
        // gang until V completes them - a stronghold there could break the vanilla content. Once complete,
        // any of these rows opens with the same foothold rule as "Always Free". Any other/unknown type is
        // treated like a Gig (fails closed).
        if Equals(typ, "Minor Activity") && Equals(this.m_candGangs[index], gang) {
            return true;
        }
        return this.IsRowIdComplete(this.m_candFacts[index]) && this.HasTerritoryFoothold(this.m_candNeighborhoods[index], gang);
    }

    // Hard blocks only (Dogtown without Phantom Liberty, or a Gig/Quest/Cyberpsycho row V hasn't completed).
    // Used to revalidate a gang's saved site on load: unlike IsRowEligible it ignores territory footholds,
    // so a stronghold doesn't jump on reload just because its gang lost influence in a war.
    private func IsRowBlocked(index: Int32) -> Bool {
        if index < 0 || index >= this.m_candCount {
            return true;
        }
        if this.IsDogtownLocked(this.m_candNeighborhoods[index]) {
            return true;
        }
        let typ: String = this.m_candTypes[index];
        if StrBeginsWith(typ, "Always ") || Equals(typ, "Minor Activity") {
            return false;
        }
        return !this.IsRowIdComplete(this.m_candFacts[index]);
    }

    private func IsSafeVariant(variant: gamedataMappinVariant) -> Bool {
        return Equals(variant, gamedataMappinVariant.ApartmentVariant)
            || Equals(variant, gamedataMappinVariant.Zzz05_ApartmentToPurchaseVariant)
            || Equals(variant, gamedataMappinVariant.FixerVariant)
            || Equals(variant, gamedataMappinVariant.DropboxVariant)
            || Equals(variant, gamedataMappinVariant.ServicePointBarVariant)
            || Equals(variant, gamedataMappinVariant.ServicePointClothesVariant)
            || Equals(variant, gamedataMappinVariant.ServicePointDropPointVariant)
            || Equals(variant, gamedataMappinVariant.ServicePointFoodVariant)
            || Equals(variant, gamedataMappinVariant.ServicePointGunsVariant)
            || Equals(variant, gamedataMappinVariant.ServicePointJunkVariant)
            || Equals(variant, gamedataMappinVariant.ServicePointMedsVariant)
            || Equals(variant, gamedataMappinVariant.ServicePointMeleeTrainerVariant)
            || Equals(variant, gamedataMappinVariant.ServicePointNetTrainerVariant)
            || Equals(variant, gamedataMappinVariant.ServicePointProstituteVariant)
            || Equals(variant, gamedataMappinVariant.ServicePointRipperdocVariant)
            || Equals(variant, gamedataMappinVariant.ServicePointTechVariant)
            || Equals(variant, gamedataMappinVariant.Zzz14_ServicePointBlackMarketVariant)
            || Equals(variant, gamedataMappinVariant.Zzz21_ServicePointGlamdocVariant);
    }

    // 2026-11-30: no longer discovers/matches candidate POIs (see EnsureCandidates) - kept only for the
    // quest/safe-zone mappin positions IsNearMappin() still legitimately uses to avoid overlapping a
    // chosen candidate with unrelated live content.
    private func ScanMappins() {
        this.EnsureCandidates();
        if this.m_scanDone && this.m_ticks - this.m_scanTick < 5 {
            return;
        }
        let system: ref<MappinSystem> = GameInstance.GetMappinSystem(this.GetGameInstance());
        if !IsDefined(system) {
            return;
        }
        this.m_scanDone = true;
        this.m_scanTick = this.m_ticks;
        let all: array<ref<IMappin>>;
        system.GetMappins(gamemappinsMappinTargetType.Map, all);
        ArrayClear(this.m_questPos);
        ArrayClear(this.m_safePos);
        let i: Int32 = 0;
        while i < ArraySize(all) {
            let mappin: ref<IMappin> = all[i];
            if IsDefined(mappin) {
                let variant: gamedataMappinVariant = mappin.GetVariant();
                if mappin.IsQuestMappin() || mappin.IsQuestAreaMappin() {
                    // Our own bounty quest pins don't count (a boss contract's pin sits on the stronghold itself).
                    if !GRBountyQuest.IsOwnMarkerAt(this.GetGameInstance(), mappin.GetWorldPosition()) {
                        ArrayPush(this.m_questPos, mappin.GetWorldPosition());
                    }
                } else if this.IsSafeVariant(variant) {
                    ArrayPush(this.m_safePos, mappin.GetWorldPosition());
                }
            }
            i += 1;
        }
    }

    private func LogScan() {
        let line: String = "";
        let g: Int32 = 0;
        while g < ArraySize(this.m_gangList) {
            let total: Int32 = 0;
            let i: Int32 = 0;
            while i < this.m_candCount {
                if Equals(this.m_candGangs[i], this.m_gangList[g]) {
                    total += 1;
                }
                i += 1;
            }
            if StrLen(line) > 0 {
                line += ", ";
            }
            line += this.m_gangList[g] + " " + IntToString(total);
            g += 1;
        }
        this.Log("Guaridas: " + IntToString(this.m_candCount) + " candidatos curados en total (NewCoords, sin escaneo de mappins) | por banda propia: " + line);
    }

    private func GetChosen(site: Int32) -> Int32 {
        let slot: Int32 = this.GangSlot(this.m_siteGangs[site]);
        if slot < 0 || slot >= ArraySize(this.m_chosen) {
            return 0;
        }
        return this.m_chosen[slot];
    }

    private func SiteLabel(site: Int32) -> String {
        let chosen: Int32 = this.GetChosen(site);
        if chosen <= 0 || chosen > this.m_candCount {
            return "sitio fijo";
        }
        return this.m_candIds[chosen - 1];
    }

    private func ApplyChoices() {
        this.EnsureCandidates();
        this.EnsureChoices();
        let i: Int32 = 0;
        while i < ArraySize(this.m_siteGangs) {
            let slot: Int32 = this.GangSlot(this.m_siteGangs[i]);
            if slot >= 0 && this.m_chosen[slot] > 0 {
                let cand: Int32 = this.m_chosen[slot] - 1;
                let x: Float = this.m_chosenX[slot];
                let y: Float = this.m_chosenY[slot];
                // 2026-12-01: was "row's own gang only", which threw away a legitimate move onto an Always Free
                // row or another gang's completed row on every reload. Now any row is kept unless it's hard-blocked
                // (an uncompleted Gig/Quest/Cyberpsycho, or Dogtown without PL) - that sends a gang sitting on one
                // back to its own site. The saved position must also match the row (within 5 m): the old gang check
                // was what caught saves from before the curated table, whose row indexes now point at other sites.
                if cand >= 0 && cand < this.m_candCount && !this.IsRowBlocked(cand) && (AbsF(x) > 0.01 || AbsF(y) > 0.01)
                    && Vector4.Distance2D(new Vector4(x, y, 0.0, 1.0), this.m_candPos[cand]) < 5.0 {
                    this.m_sitePos[i] = new Vector4(x, y, this.m_chosenZ[slot], 1.0);
                    this.Log("Guarida (" + this.m_siteGangs[i] + "): en " + this.m_candIds[cand] + " (eleccion guardada en la partida)");
                } else {
                    this.m_chosen[slot] = 0;
                    this.Log("Guarida (" + this.m_siteGangs[i] + "): eleccion guardada invalida (candidato " + IntToString(cand) + "), vuelve al sitio fijo");
                }
            }
            i += 1;
        }
    }

    private func IsNearMappin(mission: Bool, pos: Vector4, radius: Float) -> Bool {
        let count: Int32 = mission ? ArraySize(this.m_questPos) : ArraySize(this.m_safePos);
        let i: Int32 = 0;
        while i < count {
            let other: Vector4 = mission ? this.m_questPos[i] : this.m_safePos[i];
            if Vector4.Distance2D(pos, other) < radius {
                return true;
            }
            i += 1;
        }
        return false;
    }

    private func IsNearOtherSite(site: Int32, pos: Vector4, radius: Float) -> Bool {
        let i: Int32 = 0;
        while i < ArraySize(this.m_sitePos) {
            if i != site && Vector4.Distance2D(pos, this.m_sitePos[i]) < radius {
                return true;
            }
            i += 1;
        }
        return false;
    }

    private func ChooseCandidate(site: Int32, exclude: Int32, avoid: Vector4, useAvoid: Bool, out discarded: String) -> Int32 {
        let gang: String = this.m_siteGangs[site];
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        let hasPlayer: Bool = IsDefined(player);
        let playerPos: Vector4;
        if hasPlayer {
            playerPos = player.GetWorldPosition();
        }
        let candidates: array<Int32>;
        let nMission: Int32 = 0;
        let nSafe: Int32 = 0;
        let nOther: Int32 = 0;
        let nPlayer: Int32 = 0;
        let nNoPos: Int32 = 0;
        let nBad: Int32 = 0;
        let i: Int32 = 0;
        while i < this.m_candCount {
            if i != exclude && this.IsRowEligible(i, gang) {
                let pos: Vector4 = this.m_candPos[i];
                if !this.m_candKnown[i] {
                    nNoPos += 1;
                } else if this.m_candBad[i] {
                    nBad += 1;
                } else if hasPlayer && Vector4.Distance2D(pos, playerPos) < 200.0 {
                    nPlayer += 1;
                } else if this.IsNearOtherSite(site, pos, 400.0) || (useAvoid && Vector4.Distance2D(pos, avoid) < 400.0) {
                    nOther += 1;
                } else if this.IsNearMappin(false, pos, 60.0) {
                    nSafe += 1;
                } else if this.IsNearMappin(true, pos, 150.0) {
                    nMission += 1;
                } else {
                    ArrayPush(candidates, i);
                }
            }
            i += 1;
        }
        discarded = "descartados: mision " + IntToString(nMission) + ", zona segura " + IntToString(nSafe) + ", cerca de otra "
            + IntToString(nOther) + ", cerca de V " + IntToString(nPlayer) + " | sin posicion " + IntToString(nNoPos) + ", sin puestos "
            + IntToString(nBad) + " | validos: " + IntToString(ArraySize(candidates));
        let count: Int32 = ArraySize(candidates);
        if count > 0 {
            return candidates[Min(RandRange(0, count), count - 1)];
        }
        return -1;
    }

    private func MoveSite(site: Int32, cand: Int32) {
        this.EnsureChoices();
        let slot: Int32 = this.GangSlot(this.m_siteGangs[site]);
        if slot < 0 {
            return;
        }
        if cand >= 0 {
            let pos: Vector4 = this.m_candPos[cand];
            this.m_chosen[slot] = cand + 1;
            this.m_chosenX[slot] = pos.X;
            this.m_chosenY[slot] = pos.Y;
            this.m_chosenZ[slot] = pos.Z;
            this.m_sitePos[site] = pos;
        } else {
            this.m_chosen[slot] = 0;
            this.m_chosenX[slot] = 0.0;
            this.m_chosenY[slot] = 0.0;
            this.m_chosenZ[slot] = 0.0;
            this.m_sitePos[site] = this.m_siteFixed[site];
        }
        this.m_siteChoiceLog[site] = "";
        this.RemoveSiteMappin(site);
        if this.m_visitSite == site + 1 {
            this.m_visitSite = 0;
        }
    }

    private func LogChosen(site: Int32, cand: Int32, discarded: String) {
        this.Log("Guarida (" + this.m_siteGangs[site] + "): elegida " + this.m_candIds[cand]
            + " a " + IntToString(Cast<Int32>(this.GetSiteDistance(site))) + " m de V | " + discarded);
    }

    private func Relocate(site: Int32, reason: String) -> Bool {
        let gang: String = this.m_siteGangs[site];
        let current: Int32 = this.GetChosen(site) - 1;
        let oldPos: Vector4 = this.m_sitePos[site];
        let oldLabel: String = this.SiteLabel(site);
        this.ScanMappins();
        let discarded: String;
        let cand: Int32 = this.ChooseCandidate(site, current, oldPos, true, discarded);
        if cand < 0 && current < 0 {
            this.Log("Guarida (" + gang + "): no se muda (" + reason + "), sin candidato valido: sigue en el sitio fijo | " + discarded);
            return false;
        }
        this.MoveSite(site, cand);
        if cand >= 0 {
            this.LogChosen(site, cand, discarded);
        } else {
            this.Log("Guarida (" + gang + "): sin candidato valido, vuelve al sitio fijo | " + discarded);
        }
        this.Log("Guarida (" + gang + "): se muda de " + oldLabel + " a " + this.SiteLabel(site) + " (" + reason + ")");
        return true;
    }

    private func TickCandidates() {
        this.m_ticks += 1;
        // 2026-11-30: candidates are curated NewCoords, available instantly (no more live-discovery
        // retry/wait loop needed before the first log/choice).
        if !this.m_scanLogged {
            this.EnsureCandidates();
            this.m_scanLogged = true;
            this.LogScan();
        }
        if this.m_choiceWait > 0 {
            this.m_choiceWait -= 1;
            return;
        }
        this.AutoChoose();
    }

    private func AutoChoose() {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) {
            return;
        }
        let intel: ref<GRIntelSystem> = GRIntelSystem.Get(this.GetGameInstance());
        if !IsDefined(intel) {
            return;
        }
        let none: Vector4;
        let pending: Bool = false;
        let scanned: Bool = false;
        let i: Int32 = 0;
        while i < ArraySize(this.m_siteGangs) {
            let gang: String = this.m_siteGangs[i];
            if this.GetChosen(i) == 0 && !intel.IsLocated(gang) && this.HasCandidates(gang) {
                let busy: Bool = (this.m_active && this.m_activeSite == i) || this.GetSiteDistance(i) < 250.0;
                if busy {
                    pending = true;
                } else {
                    if !scanned {
                        this.ScanMappins();
                        scanned = true;
                    }
                    let discarded: String;
                    let cand: Int32 = this.ChooseCandidate(i, -1, none, false, discarded);
                    if cand >= 0 {
                        this.MoveSite(i, cand);
                        this.LogChosen(i, cand, discarded);
                    } else {
                        pending = true;
                        if NotEquals(this.m_siteChoiceLog[i], discarded) {
                            this.m_siteChoiceLog[i] = discarded;
                            this.Log("Guarida (" + gang + "): sin candidato valido, sigue en el sitio fijo (reintenta cada 60 s) | " + discarded);
                        }
                    }
                }
            }
            i += 1;
        }
        if pending {
            this.m_choiceWait = 60;
        }
    }

    private func HasCandidates(gang: String) -> Bool {
        let i: Int32 = 0;
        while i < this.m_candCount {
            if this.IsRowEligible(i, gang) {
                return true;
            }
            i += 1;
        }
        return false;
    }

    private func CountPoliceNear(pos: Vector4, radius: Float) -> Int32 {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) {
            return 0;
        }
        let query: TargetSearchQuery;
        query.testedSet = TargetingSet.Complete;
        query.searchFilter = TSF_NPC();
        query.maxDistance = Vector4.Distance(player.GetWorldPosition(), pos) + radius;
        query.filterObjectByDistance = true;
        query.includeSecondaryTargets = false;
        query.ignoreInstigator = true;
        let parts: array<TS_TargetPartInfo>;
        GameInstance.GetTargetingSystem(this.GetGameInstance()).GetTargetParts(player, query, parts);
        let seen: array<EntityID>;
        let i: Int32 = 0;
        while i < ArraySize(parts) {
            let component: wref<TargetingComponent> = TS_TargetPartInfo.GetComponent(parts[i]);
            if IsDefined(component) {
                let npc: ref<ScriptedPuppet> = component.GetEntity() as ScriptedPuppet;
                if IsDefined(npc) && !GRDetection.IsNeutralized(npc) && Vector4.Distance2D(npc.GetWorldPosition(), pos) < radius
                    && !ArrayContains(seen, npc.GetEntityID()) {
                    let record: wref<Character_Record> = npc.GetRecord();
                    if IsDefined(record) && IsDefined(record.Affiliation()) && Equals(record.Affiliation().Type(), gamedataAffiliation.NCPD) {
                        ArrayPush(seen, npc.GetEntityID());
                    }
                }
            }
            i += 1;
        }
        return ArraySize(seen);
    }

    private func Revalidate(spawner: ref<GRSpawner>, site: Int32, near: Bool) -> Int32 {
        let gang: String = this.m_siteGangs[site];
        let pos: Vector4 = this.m_sitePos[site];
        let where: String = near ? "de cerca" : "de lejos";
        let reason: String = "";
        let badPosts: Bool = false;
        if !near {
            this.ScanMappins();
            if spawner.IsQuestObjectiveNearby() {
                reason = "objetivo de mision seguido a menos de 150 m de V";
            } else if this.IsNearMappin(true, pos, 150.0) {
                reason = "mappin de mision a menos de 150 m";
            }
        }
        let postsText: String = "ya validados";
        if StrLen(reason) == 0 && !this.m_visitPosts {
            let nav: ref<NavigationSystem> = GameInstance.GetNavigationSystem(this.GetGameInstance());
            let streamed: Bool = nav.IsNavmeshStreamedInLocation(pos, 2.0);
            let posts: Int32 = this.TestSite(pos.X, pos.Y, pos.Z);
            postsText = IntToString(posts) + "/20 (navmesh " + (streamed ? "cargado" : "sin cargar") + ")";
            if posts >= GRStronghold.MinPosts() {
                this.m_visitPosts = true;
            } else if near {
                this.m_visitTries += 1;
                if this.m_visitTries < GRStronghold.SpotWait() {
                    return 1;
                }
                let snapped: Vector4 = nav.GetNearestNavmeshPointBelowOnlyHumanNavmesh(pos + new Vector4(0.0, 0.0, 2.0, 0.0), 3.0, 6);
                let retry: Int32 = 0;
                if !Vector4.IsZero(snapped) && Vector4.Distance(snapped, pos) > 0.5 {
                    retry = this.TestSite(snapped.X, snapped.Y, snapped.Z);
                }
                if retry >= GRStronghold.MinPosts() {
                    snapped.W = 1.0;
                    this.Log("Guarida (" + gang + "): centro de " + this.SiteLabel(site) + " ajustado al navmesh (" + IntToString(posts) + " -> "
                        + IntToString(retry) + " puestos; Z " + FloatToStringPrec(pos.Z, 2) + " -> " + FloatToStringPrec(snapped.Z, 2) + ", "
                        + FloatToStringPrec(Vector4.Distance2D(snapped, pos), 1) + " m en planta)");
                    this.SetSitePosition(site, snapped);
                    pos = snapped;
                    postsText = IntToString(retry) + "/20 (centro ajustado)";
                    this.m_visitPosts = true;
                } else {
                    reason = "solo " + IntToString(posts) + " de 20 puestos (navmesh " + (streamed ? "cargado" : "sin cargar") + ")";
                    badPosts = true;
                }
            } else {
                postsText += ", se repite de cerca";
            }
        }
        if StrLen(reason) == 0 {
            let police: Int32 = this.CountPoliceNear(pos, 50.0);
            if police > 0 {
                reason = IntToString(police) + " NCPD a menos de 50 m";
            }
        }
        if StrLen(reason) == 0 {
            this.Log("Guarida (" + gang + "): revalidada " + where + " (" + this.SiteLabel(site) + ", V a "
                + IntToString(Cast<Int32>(this.GetSiteDistance(site))) + " m): sin mision, sin NCPD, puestos " + postsText);
            return 0;
        }
        let intel: ref<GRIntelSystem> = GRIntelSystem.Get(this.GetGameInstance());
        if !IsDefined(intel) || intel.IsLocated(gang) {
            this.Log("Guarida (" + gang + "): falla la revalidacion " + where + " (" + reason + ") pero ya esta localizada: no se muda");
            return 0;
        }
        let current: Int32 = this.GetChosen(site) - 1;
        if badPosts && current >= 0 && current < this.m_candCount {
            this.m_candBad[current] = true;
        }
        this.Log("Guarida (" + gang + "): falla la revalidacion " + where + " de " + this.SiteLabel(site) + " (" + reason + "), se muda en silencio");
        if this.Relocate(site, "revalidacion") {
            return 2;
        }
        return 0;
    }

    private func SetSitePosition(site: Int32, pos: Vector4) {
        this.m_sitePos[site] = pos;
        let slot: Int32 = this.GangSlot(this.m_siteGangs[site]);
        if slot >= 0 && slot < ArraySize(this.m_chosen) && this.m_chosen[slot] > 0 {
            this.m_chosenX[slot] = pos.X;
            this.m_chosenY[slot] = pos.Y;
            this.m_chosenZ[slot] = pos.Z;
        }
        this.RemoveSiteMappin(site);
    }

    public func DevMove(gang: String) -> String {
        let site: Int32 = this.FindSite(gang);
        if site < 0 {
            return "No stronghold for " + gang;
        }
        let from: String = this.SiteLabel(site);
        if !this.Relocate(site, "dev") {
            return gang + ": no valid candidate, stays at " + from + " (see log)";
        }
        let intel: ref<GRIntelSystem> = GRIntelSystem.Get(this.GetGameInstance());
        if IsDefined(intel) {
            intel.ResetIntel(gang, "mudanza dev");
        }
        return gang + ": " + from + " -> " + this.SiteLabel(site) + ", " + IntToString(Cast<Int32>(this.GetSiteDistance(site))) + " m from V";
    }

    // 2026-12-21 (RedFalcon: "a move stronghold here button that moves the stronghold of the default gang to the
    // potential stronghold spot i'm within the radius of"): the candidate row nearest V, if V is within its post area
    // (WideRadius, 18 m), becomes its own gang's site. No pick rules (dev tool; locked rows too). Clears any active
    // stronghold so it spawns fresh there (pressing it on the active spot = respawn), and marks it located so the first-visit revalidation can't move it away.
    public func DevMoveHere() -> String {
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) {
            return "no player";
        }
        this.EnsureSites();
        this.EnsureCandidates();
        let at: Vector4 = player.GetWorldPosition();
        let cand: Int32 = -1;
        let best: Float = 0.0;
        let i: Int32 = 0;
        while i < this.m_candCount {
            let d: Float = Vector4.Distance2D(at, this.m_candPos[i]);
            if cand < 0 || d < best {
                cand = i;
                best = d;
            }
            i += 1;
        }
        if cand < 0 {
            return "no candidate spots loaded";
        }
        if best > GRStronghold.WideRadius() {
            return "not within " + FloatToStringPrec(GRStronghold.WideRadius(), 0) + " m of a stronghold spot (nearest: " + this.m_candIds[cand] + ", "
                + this.m_candGangs[cand] + ", " + IntToString(Cast<Int32>(best)) + " m)";
        }
        let gang: String = this.m_candGangs[cand];
        let site: Int32 = this.FindSite(gang);
        if site < 0 {
            return gang + " has no stronghold (Barghest needs Phantom Liberty)";
        }
        let from: String = this.SiteLabel(site);
        // RedFalcon: "i would expect to respawn if ones already there" - whatever stronghold is active (any gang, this
        // spot included) is cleared: only one runs at a time, so another gang's would block this one until V left.
        let cleared: String = "";
        if this.m_active {
            cleared = ", cleared active " + this.GetSiteGang(this.m_activeSite);
            this.Respawn();
        }
        this.MoveSite(site, cand);
        this.MarkLocated(gang, "mudanza dev aqui");
        this.Log("Guarida (" + gang + "): mudanza dev de " + from + " a " + this.m_candIds[cand] + " (V a " + IntToString(Cast<Int32>(best)) + " m)");
        return gang + ": " + from + " -> " + this.m_candIds[cand] + " (" + IntToString(Cast<Int32>(best)) + " m from V" + cleared + "); spawns when the next check runs";
    }

    public func GetSiteInfo(gang: String) -> String {
        let site: Int32 = this.FindSite(gang);
        if site < 0 {
            return "No stronghold for " + gang;
        }
        let pos: Vector4 = this.m_sitePos[site];
        return gang + ": " + this.SiteLabel(site) + " @ " + FloatToStringPrec(pos.X, 1) + ", " + FloatToStringPrec(pos.Y, 1) + ", "
            + FloatToStringPrec(pos.Z, 1) + " | " + IntToString(Cast<Int32>(this.GetSiteDistance(site))) + " m from V, "
            + IntToString(this.m_siteMembers[site]) + " inside | " + IntToString(this.m_candCount) + " candidates curated";
    }


    public func Tick() {
        this.EnsureSites();
        this.TickCandidates();
        this.RefreshMappins();
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) {
            return;
        }
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());

        if this.m_active {
            if !spawner.IsStrongholdActive() {
                this.m_active = false;
                this.StopPopulating();
                return;
            }
            let gang: String = this.m_siteGangs[this.m_activeSite];
            // 2026-12-01 (user's diagnosis after several misdiagnosed crashes: "Opening the menu or map or
            // any overlay freezes the game. If done while loading the enemies in the stronghold i think it
            // crashes the script") - FillPosts is exactly "loading the enemies in" (staggered guard
            // CreateEntity calls); skip it entirely for this tick while any menu/overlay is open instead of
            // issuing a fresh spawn call right as the game is about to freeze or just as it's unfreezing -
            // it simply resumes where it left off once the menu closes, no state lost.
            if this.m_populating && !GRIsInMenu(this.GetGameInstance()) {
                this.FillPosts(spawner, player);
                if !this.m_active {
                    return;
                }
            }
            this.CheckGroundless();
            this.CheckLowered(spawner, player);
            if this.m_hunt > 0 {
                if !this.m_populating && !this.m_cleared && spawner.CountStanding() == 0 {
                    this.m_cleared = true;
                    this.Log(this.ActiveLabel() + ": no queda nadie en pie");
                }
                // RedFalcon 2026-12-12 ("reduce the despawn range when dead to 100m" / "just for bounties"): once nobody is left
                // standing, the hunt group's bodies go at 100 m; while anyone stands it stays 250 m. Strongholds are unchanged.
                let leave: Float = this.m_cleared ? 100.0 : 250.0;
                if Vector4.Distance2D(player.GetWorldPosition(), this.m_activePos) > leave && !player.IsInCombat() {
                    this.Log(this.ActiveLabel() + ": V se fue (>" + IntToString(Cast<Int32>(leave)) + " m, fuera de combate), se recogen" + (this.m_cleared ? " (todos caidos)" : "; vuelven si V regresa con el contrato abierto"));
                    spawner.DespawnAll();
                    this.m_active = false;
                    this.StopPopulating();
                }
                return;
            }
            if !this.m_populating && !this.m_cleared && spawner.AllNemesesNeutralized() {
                this.m_cleared = true;
                ArrayPush(this.m_events, "cleared:" + gang);
                this.Log("Guarida (" + gang + "): tomada");
                if this.Relocate(this.m_activeSite, "tomada") {
                    let intel: ref<GRIntelSystem> = GRIntelSystem.Get(this.GetGameInstance());
                    if IsDefined(intel) {
                        intel.ResetIntel(gang, "guarida tomada, la banda se muda");
                    }
                } else {
                    let takenIntel: ref<GRIntelSystem> = GRIntelSystem.Get(this.GetGameInstance());
                    if IsDefined(takenIntel) {
                        takenIntel.ResetIntel(gang, "guarida tomada, sin sitio nuevo: se quita la marca del mapa");
                    }
                }
            }
            // 2026-11-30 (user: "let's make it calculate promotions once V is 200m away. Basically that
            // should reset the stronghold") - a hard safety net on top of TickGuards' own per-guard
            // de-escalation (Spawner.reds): if that system ever fails to calm a guard down (the whole
            // multi-round bug hunt this session), player.IsInCombat() can stay stuck true indefinitely,
            // which permanently blocks the plain >250m/not-in-combat cleanup below from ever firing at
            // all. This check doesn't care about combat state - once V is a flat 200m from the site's
            // anchor, the encounter is over regardless. Calls GRDetection's real combat-ended processing
            // (GRDetectionCall.CombatEnded(), the same path the native combat-end callback already uses -
            // Detection.reds's HandleCall/OnPlayerCombatEnded) BEFORE despawning, so every still-live guard
            // gets a genuine promotion/knockout/escape decision from its actual health and awareness
            // first, instead of just vanishing with no consequence.
            // 2026-12-01 (RedFalcon): reset distance 200 -> 100 m ("200 seems pretty far to lock it down"), and guards
            // still fighting V are no longer reset: GRSpawner.ReleaseStronghold() leaves them as "chaser" leftovers
            // under native combat (kills still tracked), so running away stays risky - and the encounter slot is
            // freed, so an ambush can land on top of the chase.
            let fromCenter: Float = Vector4.Distance2D(player.GetWorldPosition(), this.m_activePos);
            if fromCenter <= GRStronghold.SpawnDistance() || this.m_resetDistance < GRStronghold.ResetDistance() {
                this.m_resetDistance = GRStronghold.ResetDistance();
            }
            if fromCenter > this.m_resetDistance {
                // Promotions first (they need the guards still in the world). Same day, RedFalcon: "remove the promotion
                // blocker. I think it still makes sense" - runs even with guards still fighting: badly hurt ones get their
                // escape/"held V off" chance (including fighters inside 50 m that are about to be removed). It clears
                // Detection's fight list, so nobody is promoted twice; a chaser V hits again is re-added on that hit.
                // Guards about to become chasers are skipped by this pass (GRSpawner.WillBecomeChaser) and evaluated only
                // once their chase ends ("ones switched to chasers should not be promoted until that is completed").
                let det: ref<GRDetection> = GRDetection.Get(this.GetGameInstance());
                if IsDefined(det) {
                    let noId: EntityID;
                    spawner.BeginRelease(this.m_activePos);
                    det.HandleCall(GRDetectionCall.CombatEnded(), noId);
                    spawner.EndRelease();
                }
                let chasers: Int32 = spawner.ReleaseStronghold(this.m_activePos);
                this.m_active = false;
                this.StopPopulating();
                ArrayPush(this.m_events, "left:" + gang);
                if chasers > 0 {
                    this.Log("Guarida (" + gang + "): V a mas de " + FloatToStringPrec(this.m_resetDistance, 0) + " m, se calculan ascensos y se reinicia la guarida; " + IntToString(chasers) + " siguen persiguiendo a V por su cuenta");
                } else {
                    this.Log("Guarida (" + gang + "): V a mas de " + FloatToStringPrec(this.m_resetDistance, 0) + " m, se calculan ascensos y se reinicia la guarida");
                }
            }
            return;
        }

        this.TickIntelExpiry();

        if this.TryHunt(spawner, player) {
            return;
        }

        let site: Int32 = this.FindNearest(true);
        if site < 0 {
            this.m_visitSite = 0;
            return;
        }
        let distance: Float = this.GetSiteDistance(site);
        let driving: Bool = VehicleComponent.IsMountedToVehicle(this.GetGameInstance(), player);
        if this.m_visitSite != site + 1 {
            this.m_visitSite = 0;
            if distance > (driving ? GRStronghold.CheckDistanceDriving() : GRStronghold.CheckDistance()) {
                return;
            }
            this.m_visitSite = site + 1;
            this.m_visitPosts = false;
            this.m_visitNear = false;
            this.m_visitTries = 0;
            if this.Revalidate(spawner, site, false) == 2 {
                return;
            }
        } else if distance > (driving ? 250.0 : 200.0) {
            this.m_visitSite = 0;
            return;
        }
        if distance > (driving ? GRStronghold.SpawnDistanceDriving() : GRStronghold.SpawnDistance()) {
            return;
        }
        // 2026-12-01: strongholds always spawn (combat, vehicle, etc. no longer block) - see GetStrongholdBlocker.
        let blocker: String = spawner.GetStrongholdBlocker();
        if StrLen(blocker) > 0 {
            return;
        }
        if !this.m_visitNear {
            if this.Revalidate(spawner, site, true) != 0 {
                return;
            }
            this.m_visitNear = true;
        }
        this.m_resetDistance = distance > GRStronghold.SpawnDistance() ? GRStronghold.ResetDistanceFar() : GRStronghold.ResetDistance();
        if driving {
            this.Log("Guarida: V en vehiculo a " + FloatToStringPrec(distance, 0) + " m, espera de suelo " + IntToString(GRStronghold.GroundWaitDriving())
                + " (se reinicia a " + FloatToStringPrec(this.m_resetDistance, 0) + " m)");
        }
        this.BeginPopulate(spawner, player, site);
        this.m_drivingSpawn = driving;
    }

    // User request 2026-11-28: once a gang's stronghold is fully located (100% intel), if V never goes
    // and clears it within 5 in-game days, the gang gets the hint and moves - same Relocate()/ResetIntel()
    // pair already used when V actually does clear it (see "tomada" above), just on a timeout instead of a
    // fight. Only runs when no stronghold fight is currently active (caller already returns early for that).
    private func TickIntelExpiry() {
        let intel: ref<GRIntelSystem> = GRIntelSystem.Get(this.GetGameInstance());
        if !IsDefined(intel) {
            return;
        }
        let gangs: array<String> = GRIntelSystem.Gangs();
        for gang in gangs {
            let days: Float = intel.DaysSinceLocated(gang);
            // One day before the move, warn once via SMS (handled in Lua's strongholdEvents()) - gated on
            // m_moveWarned so it fires exactly once per located period, not every tick between day 4 and 5.
            if days >= 4.0 && !intel.WasMoveWarned(gang) {
                intel.MarkMoveWarned(gang);
                ArrayPush(this.m_events, "movingsoon:" + gang);
                this.Log("Guarida (" + gang + "): aviso de mudanza, queda 1 dia");
            }
            if days >= 5.0 {
                let site: Int32 = this.FindSite(gang);
                if site >= 0 {
                    this.Log("Guarida (" + gang + "): localizada 5 dias sin que V la visite, se muda");
                    this.Relocate(site, "5 dias localizada sin visita");
                }
                intel.ResetIntel(gang, "5 dias localizada sin visita, la banda se muda");
            }
        }
    }

    // 2026-12-05 (RedFalcon): ~5 s after a guard spawned with no ground under it, compare its height with
    // the spawn height. A drop over 1.5 m means it fell through a floor that hadn't loaded yet. A position
    // that isn't valid yet (0 or garbage) is re-checked every second up to 30 s.
    private func CheckGroundless() {
        let i: Int32 = 0;
        while i < ArraySize(this.m_groundlessIDs) {
            this.m_groundlessTicks[i] += 1;
            let ticks: Int32 = this.m_groundlessTicks[i];
            let finished: Bool = false;
            if ticks >= 5 {
                let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_groundlessIDs[i]) as ScriptedPuppet;
                if !IsDefined(npc) {
                    finished = true;
                } else {
                    // 2026-12-22: store the position first. Reading .Z straight off the call gives 0 or garbage, so guards
                    // standing at their posts (boss #322) counted as never placed and were deleted and respawned.
                    let npcPos: Vector4 = npc.GetWorldPosition();
                    let z: Float = npcPos.Z;
                    let who: String = NameToString(npc.GetCurrentAppearanceName());
                    // 2026-12-05: right after a save load the game hasn't placed the guard yet and its position
                    // reads exactly 0 (or garbage like -1e27); seen at Maelstrom, where all 17 "fell" yet were
                    // posing at their posts 5 s later. Such a reading means "not placed yet": check again, up to 30 s.
                    let valid: Bool = AbsF(z) > 0.01 && AbsF(z) < 100000.0;
                    if valid {
                        let fell: Float = this.m_groundlessZ[i] - z;
                        if fell > 1.5 {
                            this.Log(this.ActiveLabel() + ": guardia sin suelo (" + who + ") CAYO " + FloatToStringPrec(fell, 2) + " m (Z "
                                + FloatToStringPrec(this.m_groundlessZ[i], 2) + " -> " + FloatToStringPrec(z, 2) + ", a los " + IntToString(ticks) + " s)");
                        } else {
                            this.Log(this.ActiveLabel() + ": guardia sin suelo (" + who + ") sigue a su altura a los " + IntToString(ticks) + " s (cambio "
                                + FloatToStringPrec(-fell, 2) + " m)");
                        }
                        finished = true;
                    } else if ticks >= 30 {
                        // 2026-12-05 (RedFalcon, option A): two Scavengers guards still read Z 0 after 30 s - the game
                        // likely never placed them. Delete it and put its post back in the queue; FillPosts waits for
                        // ground and for V to look away again. Once per post, so a post whose ground never loads
                        // doesn't loop.
                        let post: ref<GRPendingPost> = this.m_groundlessPosts[i];
                        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
                        if IsDefined(post) && !post.respawned && IsDefined(spawner) && spawner.RemoveUnplaced(this.m_groundlessIDs[i]) {
                            post.respawned = true;
                            post.waited = 0;
                            post.waitedGround = false;
                            post.waitedSight = false;
                            ArrayPush(this.m_pending, post);
                            this.m_placed -= 1;
                            this.m_populating = true;
                            this.Log(this.ActiveLabel() + ": guardia sin suelo (" + who + ") sin posicion valida en 30 s (Z " + FloatToStringPrec(z, 2)
                                + "): se borra y su puesto se vuelve a llenar");
                        } else {
                            this.Log(this.ActiveLabel() + ": guardia sin suelo (" + who + ") sin posicion valida en 30 s (Z " + FloatToStringPrec(z, 2)
                                + ")" + (IsDefined(post) && post.respawned ? ", ya se habia repuesto una vez: se deja" : ""));
                        }
                        finished = true;
                    }
                }
            }
            if finished {
                ArrayErase(this.m_groundlessIDs, i);
                ArrayErase(this.m_groundlessZ, i);
                ArrayErase(this.m_groundlessTicks, i);
                ArrayErase(this.m_groundlessPosts, i);
            } else {
                i += 1;
            }
        }
    }

    // 2026-12-28 (RedFalcon: "one guy spawn half into the floor the other is full in the floor"): guards spawn while V is
    // 100 m+ away, and two were moved 0.70 m down onto something under a floor that most likely hadn't loaded. Every second
    // the ground at his feet is looked up again. A surface over 0.15 m above his feet that agrees with the navmesh (so not
    // a table or a crate) = sunk: lifted onto it, at once from 0.6 m, otherwise when V isn't looking. With V within 30 m and
    // no such surface the gap was real, and he is left alone.
    private func CheckLowered(spawner: ref<GRSpawner>, player: ref<PlayerPuppet>) {
        let i: Int32 = ArraySize(this.m_loweredIDs) - 1;
        while i >= 0 {
            this.m_loweredTicks[i] += 1;
            let finished: Bool = false;
            let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), this.m_loweredIDs[i]) as ScriptedPuppet;
            if !IsDefined(npc) {
                finished = this.m_loweredTicks[i] > 60;
            } else if GRDetection.IsNeutralized(npc) {
                finished = true;
            } else {
                let npcPos: Vector4 = npc.GetWorldPosition();
                // Right after a spawn the position can read 0 or garbage (see CheckGroundless).
                if AbsF(npcPos.Z) > 0.01 && AbsF(npcPos.Z) < 100000.0 {
                    let who: String = NameToString(npc.GetCurrentAppearanceName());
                    let post: Vector4 = this.m_loweredPos[i];
                    let navZ: Float = post.Z;
                    if Vector4.Distance2D(npcPos, post) > 1.0 {
                        let nav: Vector4 = GameInstance.GetNavigationSystem(this.GetGameInstance())
                            .GetNearestNavmeshPointBelowOnlyHumanNavmesh(npcPos + new Vector4(0.0, 0.0, 2.0, 0.0), 1.0, 5);
                        navZ = Vector4.IsZero(nav) ? npcPos.Z : nav.Z;
                    }
                    let probe: Vector4 = npcPos;
                    probe.Z = navZ;
                    let floorZ: Float = 0.0;
                    let ground: Bool = spawner.GroundBelow(probe, floorZ);
                    let depth: Float = floorZ - npcPos.Z;
                    let near: Bool = Vector4.Distance(npcPos, player.GetWorldPosition()) < 30.0;
                    if ground && depth > 0.15 && depth < 2.0 && AbsF(floorZ - navZ) < 0.5 {
                        let dest: Vector4 = npcPos;
                        dest.Z = floorZ;
                        if this.m_loweredLifts[i] >= 5 {
                            this.Log(this.ActiveLabel() + ": guardia hundido (" + who + ") sigue " + FloatToStringPrec(depth, 2) + " m bajo el suelo tras 5 intentos, se deja");
                            finished = true;
                        } else if (depth >= 0.6 || !spawner.IsSeenInCone(player, dest, 80.0)) && spawner.LiftGuard(npc as NPCPuppet, dest) {
                            this.m_loweredLifts[i] += 1;
                            this.Log(this.ActiveLabel() + ": guardia hundido (" + who + ") " + FloatToStringPrec(depth, 2) + " m bajo el suelo, se sube (Z "
                                + FloatToStringPrec(npcPos.Z, 2) + " -> " + FloatToStringPrec(floorZ, 2) + ", intento " + IntToString(this.m_loweredLifts[i]) + ")");
                        }
                    } else if this.m_loweredLifts[i] > 0 {
                        this.Log(this.ActiveLabel() + ": guardia hundido (" + who + ") ya esta sobre el suelo (Z " + FloatToStringPrec(npcPos.Z, 2) + ")");
                        finished = true;
                    } else if ground && near {
                        this.Log(this.ActiveLabel() + ": guardia bajado (" + who + ") bien colocado (Z " + FloatToStringPrec(npcPos.Z, 2)
                            + ", suelo " + FloatToStringPrec(floorZ, 2) + ")");
                        finished = true;
                    }
                }
            }
            if finished {
                ArrayErase(this.m_loweredIDs, i);
                ArrayErase(this.m_loweredPos, i);
                ArrayErase(this.m_loweredTicks, i);
                ArrayErase(this.m_loweredLifts, i);
            }
            i -= 1;
        }
    }

    private func StopPopulating() {
        ArrayClear(this.m_pending);
        ArrayClear(this.m_groundlessIDs);
        ArrayClear(this.m_groundlessZ);
        ArrayClear(this.m_groundlessTicks);
        ArrayClear(this.m_groundlessPosts);
        ArrayClear(this.m_loweredIDs);
        ArrayClear(this.m_loweredPos);
        ArrayClear(this.m_loweredTicks);
        ArrayClear(this.m_loweredLifts);
        this.m_populating = false;
        this.m_hunt = 0;
        ArrayClear(this.m_origins);
    }

    private func ActiveLabel() -> String {
        let gang: String = this.GetSiteGang(this.m_activeSite);
        if this.m_hunt > 0 {
            return "Caza #" + IntToString(this.m_hunt) + " (" + gang + ")";
        }
        return "Guarida (" + gang + ")";
    }

    // Zona de caza del Bounty Board: si V esta a menos de 90 m del punto real de un contrato aceptado,
    // aparecen el Nemesis y 2-3 escoltas ahi (mismo relleno de puestos que la guarida, sin Lua).
    private func TryHunt(spawner: ref<GRSpawner>, player: ref<PlayerPuppet>) -> Bool {
        if this.m_huntWait > 0 {
            this.m_huntWait -= 1;
            return false;
        }
        let bounties: ref<GRBounties> = GRBounties.Get(this.GetGameInstance());
        if !IsDefined(bounties) {
            return false;
        }
        let nemesisId: Int32 = 0;
        let spot: Vector4;
        // Antes de poder aparecer: los puntos de caza sin validar a < 200 m de V se revalidan contra la superficie (si estan cubiertos, la zona se muda).
        bounties.CheckHuntSurface(player.GetWorldPosition());
        if !bounties.NearestHunt(player.GetWorldPosition(), GRBounties.HuntSpawnDistance(), nemesisId, spot) {
            this.m_huntLog = "";
            return false;
        }
        let blocker: String = spawner.GetAmbushBlocker(true);
        if StrLen(blocker) == 0 && spawner.IsNemesisSpawned(nemesisId) {
            blocker = "el Nemesis ya esta en el mundo";
        }
        let member: Int32 = ArrayFindFirst(this.m_ids, nemesisId);
        if StrLen(blocker) == 0 && member < 0 {
            blocker = "no esta entre los miembros vivos de su banda (sin record)";
        }
        if StrLen(blocker) > 0 {
            let key: String = IntToString(nemesisId) + ":" + blocker;
            if NotEquals(this.m_huntLog, key) {
                this.m_huntLog = key;
                GRLog("Caza #" + IntToString(nemesisId) + ": V a " + IntToString(Cast<Int32>(Vector4.Distance2D(player.GetWorldPosition(), spot))) + " m del punto, espera ("
                    + blocker + ")");
            }
            return false;
        }
        this.m_huntLog = "";
        return this.BeginHunt(spawner, player, member, nemesisId, spot);
    }

    private func HuntCenter(spawner: ref<GRSpawner>, spot: Vector4) -> Vector4 {
        let nav: ref<NavigationSystem> = GameInstance.GetNavigationSystem(this.GetGameInstance());
        let radii: array<Float> = [0.0, 6.0, 12.0, 20.0, 30.0];
        for radius in radii {
            let k: Int32 = 0;
            let steps: Int32 = radius > 0.0 ? 6 : 1;
            while k < steps {
                let angle: Float = 2.0 * Pi() * Cast<Float>(k) / Cast<Float>(steps);
                let raw: Vector4 = spot + new Vector4(CosF(angle) * radius, SinF(angle) * radius, 2.0, 0.0);
                let pos: Vector4 = nav.GetNearestNavmeshPointBelowOnlyHumanNavmesh(raw, 3.0, 6);
                if !Vector4.IsZero(pos) && AbsF(pos.Z - spot.Z) < 6.0 && spawner.IsClearSpot(pos) {
                    pos.W = 1.0;
                    return pos;
                }
                k += 1;
            }
        }
        return Vector4.EmptyVector();
    }

    // Reubica el centro de spawn cuando el punto elegido no es alcanzable: busca puntos de navmesh a 30-70 m de V (dentro del circulo de la zona si lo hay),
    // en el mismo nivel, libres y con camino corto desde V; se queda con uno fuera de la linea de vision de V y lo mas cerca posible del POI.
    // Nemesis y escoltas salen juntos alrededor del punto devuelto. Vacio = ninguno.
    private func ReachableCenter(spawner: ref<GRSpawner>, player: ref<PlayerPuppet>, nemesisId: Int32, spot: Vector4) -> Vector4 {
        let gi: GameInstance = this.GetGameInstance();
        let nav: ref<NavigationSystem> = GameInstance.GetNavigationSystem(gi);
        let playerPos: Vector4 = player.GetWorldPosition();
        let bounties: ref<GRBounties> = GRBounties.Get(gi);
        let cx: Float = 0.0;
        let cy: Float = 0.0;
        let radius: Float = 0.0;
        let hasCircle: Bool = IsDefined(bounties) && bounties.HuntCircle(nemesisId, cx, cy, radius);
        let best: Vector4 = Vector4.EmptyVector();
        let bestScore: Float = -1.0;
        let dists: array<Float> = [30.0, 50.0, 70.0];
        let baseAngle: Float = RandRangeF(0.0, 2.0 * Pi());
        for dist in dists {
            let k: Int32 = 0;
            while k < 8 {
                let angle: Float = baseAngle + 2.0 * Pi() * Cast<Float>(k) / 8.0;
                let raw: Vector4 = playerPos + new Vector4(CosF(angle) * dist, SinF(angle) * dist, 2.0, 0.0);
                if !hasCircle || Vector4.Distance2D(raw, new Vector4(cx, cy, 0.0, 1.0)) <= radius {
                    let pos: Vector4 = nav.GetNearestNavmeshPointBelowOnlyHumanNavmesh(raw, 3.0, 6);
                    if !Vector4.IsZero(pos) && AbsF(pos.Z - playerPos.Z) < 8.0 && spawner.IsClearSpot(pos) {
                        let pathLen: Float = 0.0;
                        let straight: Float = 0.0;
                        if GRReachCheck(gi, playerPos, pos, pathLen, straight) == 1 && pathLen <= straight * 1.8 + 10.0 {
                            let score: Float = Vector4.Distance2D(pos, spot) + (spawner.HasLineOfSight(player, pos) ? 1000.0 : 0.0);
                            if bestScore < 0.0 || score < bestScore {
                                bestScore = score;
                                best = pos;
                                best.W = 1.0;
                            }
                        }
                    }
                }
                k += 1;
            }
        }
        return best;
    }

    private func BeginHunt(spawner: ref<GRSpawner>, player: ref<PlayerPuppet>, member: Int32, nemesisId: Int32, spot: Vector4) -> Bool {
        let site: Int32 = this.m_memberSites[member];
        let gang: String = this.m_siteGangs[site];
        let center: Vector4 = this.HuntCenter(spawner, spot);
        if Vector4.IsZero(center) {
            this.m_huntWait = 10;
            GRLog("Caza #" + IntToString(nemesisId) + " (" + gang + "): sin navmesh libre a menos de 30 m del punto (" + FloatToStringPrec(spot.X, 1) + ", "
                + FloatToStringPrec(spot.Y, 1) + ", " + FloatToStringPrec(spot.Z, 1) + "), reintenta en 10 s");
            return false;
        }
        // El punto final de spawn tiene que ser alcanzable desde V por navmesh (si no, aparecen detras de una pared/persiana).
        let pathLen: Float = 0.0;
        let straight: Float = 0.0;
        let reach: Int32 = GRReachCheck(this.GetGameInstance(), player.GetWorldPosition(), center, pathLen, straight);
        if reach == 2 {
            GRLog("Caza #" + IntToString(nemesisId) + " (" + gang + "): punto de spawn " + FloatToStringPrec(center.X, 1) + ", " + FloatToStringPrec(center.Y, 1) + ", "
                + FloatToStringPrec(center.Z, 1) + " inalcanzable (" + GRReachText(reach, pathLen, straight) + "), se reubica dentro del circulo");
            let moved: Vector4 = this.ReachableCenter(spawner, player, nemesisId, spot);
            if Vector4.IsZero(moved) {
                this.m_huntWait = 10;
                GRLog("Caza #" + IntToString(nemesisId) + " (" + gang + "): sin punto alcanzable en el circulo a 25-75 m de V, reintenta en 10 s");
                return false;
            }
            GRLog("Caza #" + IntToString(nemesisId) + " (" + gang + "): spawn reubicado a " + FloatToStringPrec(moved.X, 1) + ", " + FloatToStringPrec(moved.Y, 1) + ", "
                + FloatToStringPrec(moved.Z, 1) + " (" + FloatToStringPrec(Vector4.Distance2D(moved, spot), 1) + " m del POI)");
            center = moved;
        }
        ArrayClear(this.m_pending);
        let leader: ref<GRPendingPost> = new GRPendingPost();
        leader.nemesisId = nemesisId;
        leader.record = this.m_records[member];
        leader.appearance = this.m_appearances[member];
        leader.speaker = this.m_speakers[member];
        // 2026-12-01 (RedFalcon: "let's spawn the bounty target 0-2 m from center"): was exactly on the point.
        leader.angle = RandRangeF(0.0, 2.0 * Pi());
        leader.radius = RandRangeF(0.0, 2.0);
        leader.minRadius = 0.0;
        leader.maxRadius = 2.0;
        ArrayPush(this.m_pending, leader);
        let guards: array<String>;
        let records: String = this.m_siteGuards[site];
        if StrLen(records) > 0 {
            guards = StrSplit(records, ",");
        }
        let crew: array<String>;
        if StrLen(this.m_siteCrew[site]) > 0 {
            crew = StrSplit(this.m_siteCrew[site], ",");
        }
        let escorts: Int32 = Min(RandRange(2, 4), ArraySize(guards));
        let start: Int32 = ArraySize(guards) > 0 ? RandRange(0, ArraySize(guards)) : 0;
        let k: Int32 = 0;
        while k < escorts {
            let escort: ref<GRPendingPost> = new GRPendingPost();
            escort.record = guards[(start + k) % ArraySize(guards)];
            escort.crew = this.CrewTag(site, crew, (start + k) % ArraySize(guards));
            escort.angle = 2.0 * Pi() * Cast<Float>(k) / Cast<Float>(Max(escorts, 1)) + RandRangeF(-0.3, 0.3);
            escort.radius = RandRangeF(3.0, 6.0);
            escort.minRadius = 3.0;
            escort.maxRadius = 6.0;
            ArrayPush(this.m_pending, escort);
            k += 1;
        }
        spawner.BeginStronghold();
        this.m_active = true;
        this.m_activeSite = site;
        this.m_activePos = center;
        this.m_hunt = nemesisId;
        this.m_drivingSpawn = false;
        ArrayClear(this.m_origins);
        this.m_cleared = false;
        this.m_populating = true;
        this.m_announced = false;
        this.m_fillTicks = 0;
        this.m_placed = 0;
        this.m_failed = 0;
        this.m_fillStats = [0, 0, 0, 0, 0, 0];
        this.Log(this.ActiveLabel() + ": V a " + IntToString(Cast<Int32>(Vector4.Distance2D(player.GetWorldPosition(), center))) + " m del punto de caza, Nemesis + "
            + IntToString(escorts) + " escoltas (centro ajustado " + FloatToStringPrec(Vector4.Distance2D(center, spot), 1) + " m)");
        this.FillPosts(spawner, player);
        return true;
    }

    private func ActiveGroundWait() -> Int32 {
        return this.m_drivingSpawn ? GRStronghold.GroundWaitDriving() : GRStronghold.GroundWait();
    }

    private func BeginPopulate(spawner: ref<GRSpawner>, player: ref<PlayerPuppet>, site: Int32) {
        this.m_drivingSpawn = false;
        let gang: String = this.m_siteGangs[site];
        ArrayClear(this.m_pending);
        ArrayClear(this.m_origins);
        this.m_hunt = 0;
        let slot: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_ids) {
            if this.m_memberSites[i] == site && this.m_posted[i] {
                let member: ref<GRPendingPost> = new GRPendingPost();
                member.nemesisId = this.m_ids[i];
                member.record = this.m_records[i];
                member.appearance = this.m_appearances[i];
                member.speaker = this.m_speakers[i];
                // 2026-11-29 (user's call: "the boss and all the lieutenants and soldiers were grouped
                // up on each other" - a single grenade could wipe the whole roster): Nemeses used to be
                // packed within 4-6m of dead center (boss literally AT center, radius 0.0). Rank now sets
                // a distinct band - boss stays close to the site's heart (0-6m, same as before), each
                // rank out from there gets progressively wider so a single blast can't catch them all,
                // soldiers landing in the same outer band as the plain guards. Jitter added to the angle
                // spacing so they don't land in a perfectly rigid ring.
                member.angle = Cast<Float>(slot) * 2.1 + RandRangeF(-0.3, 0.3);
                let rank: Int32 = this.m_ranks[i];
                if rank >= 3 {
                    member.minRadius = 0.0;
                    member.maxRadius = 6.0;
                } else if rank == 2 {
                    member.minRadius = 6.0;
                    member.maxRadius = 15.0;
                } else {
                    member.minRadius = 6.0;
                    member.maxRadius = GRStronghold.WideRadius();
                }
                member.radius = RandRangeF(member.minRadius, member.maxRadius);
                ArrayPush(this.m_pending, member);
                slot += 1;
            }
            i += 1;
        }
        let guards: array<String>;
        let records: String = this.m_siteGuards[site];
        if StrLen(records) > 0 {
            guards = StrSplit(records, ",");
        }
        let count: Int32 = ArraySize(guards);
        let crew: array<String>;
        if StrLen(this.m_siteCrew[site]) > 0 {
            crew = StrSplit(this.m_siteCrew[site], ",");
        }
        // Dropped the fixed inner/outer ring-and-slot formula, 2026-11-27 (user's call: "i'd rather use
        // the random ring now that we are trying to be a bit more realistic and they can move") - every
        // guard now gets a fully independent random angle/radius instead of a deterministic slot angle
        // with only +-0.2 rad of jitter on top. Confirmed empirically this session: a cramped/pillared
        // site (Tyger Claws garage) got stuck placing only 1-10/20 guards with the old fixed-angle rings
        // (FindPost's own fallback only nudges angle a little while shrinking radius toward center, so a
        // ray that starts blocked by a wall/pillar stays blocked on every retry) while the debug guard
        // preview tool - which already used a full random spread - placed guards fine from the same spot.
        // No formation to hold here anyway now that guards patrol/pose independently rather than needing
        // to stay in a tight ring.
        i = 0;
        while i < count {
            let guard: ref<GRPendingPost> = new GRPendingPost();
            guard.record = guards[i];
            guard.crew = this.CrewTag(site, crew, i);
            guard.angle = RandRangeF(0.0, 2.0 * Pi());
            guard.minRadius = 6.0;
            guard.maxRadius = GRStronghold.WideRadius();
            guard.radius = RandRangeF(guard.minRadius, guard.maxRadius);
            ArrayPush(this.m_pending, guard);
            i += 1;
        }
        if ArraySize(this.m_pending) == 0 {
            return;
        }
        spawner.BeginStronghold();
        this.m_active = true;
        this.m_activeSite = site;
        this.m_activePos = this.m_sitePos[site];
        this.m_cleared = false;
        this.m_populating = true;
        this.m_announced = false;
        this.m_fillTicks = 0;
        this.m_placed = 0;
        this.m_failed = 0;
        this.m_fillStats = [0, 0, 0, 0, 0, 0];
        this.Log("Guarida (" + gang + "): V a " + IntToString(Cast<Int32>(this.GetSiteDistance(site))) + " m, "
            + IntToString(ArraySize(this.m_pending)) + " puestos por ocupar");
        this.FillPosts(spawner, player);
    }

    private func FillPosts(spawner: ref<GRSpawner>, player: ref<PlayerPuppet>) {
        let gang: String = this.m_siteGangs[this.m_activeSite];
        let center: Vector4 = this.m_activePos;
        let playerPos: Vector4 = player.GetWorldPosition();
        this.m_fillTicks += 1;
        let spawnedNow: Int32 = 0;
        let waitSpot: Int32 = 0;
        let waitGround: Int32 = 0;
        let waitSight: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_pending) {
            let post: ref<GRPendingPost> = this.m_pending[i];
            let done: Bool = false;
            post.waited += 1;
            // 2026-12-01: a Nemesis still loose as a chaser from this stronghold's last reset (or anywhere else in
            // the world) doesn't get spawned a second time at its post.
            if post.nemesisId > 0 && spawner.IsNemesisSpawned(post.nemesisId) {
                this.Log(this.ActiveLabel() + ": Nemesis #" + IntToString(post.nemesisId) + " ya anda suelto (persiguiendo a V), no se genera en su puesto");
                done = true;
            } else if !post.hasPos {
                let found: Vector4 = this.FindPost(spawner, center, post.angle, post.radius, this.TakenPosts(spawner));
                if !Vector4.IsZero(found) {
                    post.pos = found;
                    post.hasPos = true;
                    post.waited = 1;
                } else if post.waited >= GRStronghold.SpotWait() {
                    this.m_failed += 1;
                    if post.nemesisId > 0 {
                        this.Log(this.ActiveLabel() + ": Nemesis #" + IntToString(post.nemesisId) + " sin sitio, no aparece");
                    }
                    done = true;
                } else {
                    // 2026-12-04 (RedFalcon): a blocked post used to retry the same angle/radius every second, so
                    // a wall in the way stayed in the way for all 20 tries (cramped Tyger Claws garage: 10 of 20
                    // placed). Every retry now rolls a new spot: inside the post's own band for the first half
                    // of its tries, then anywhere 0-18 m from the center whatever the rank (a hunt spot widens to
                    // 0-6 m instead, so the target and escorts stay a tight group).
                    if post.waited >= GRStronghold.SpotWait() / 2 {
                        post.widened = true;
                        post.minRadius = 0.0;
                        post.maxRadius = this.m_hunt > 0 ? GRStronghold.HuntWideRadius() : GRStronghold.WideRadius();
                    }
                    post.angle = RandRangeF(0.0, 2.0 * Pi());
                    post.radius = RandRangeF(post.minRadius, post.maxRadius);
                    waitSpot += 1;
                }
            }
            if !done && post.hasPos {
                let groundZ: Float = 0.0;
                let ground: Bool = spawner.GroundBelow(post.pos, groundZ);
                let seen: Bool = spawner.IsPostSeen(player, post.pos);
                let groundOk: Bool = ground || post.waited > this.ActiveGroundWait();
                let sightOk: Bool = !seen || Vector4.Distance(playerPos, post.pos) < GRStronghold.ForcedDistance() || post.waited > GRStronghold.SightWait();
                if !groundOk {
                    post.waitedGround = true;
                    waitGround += 1;
                } else if !sightOk {
                    post.waitedSight = true;
                    waitSight += 1;
                } else {
                    let spawnPos: Vector4 = post.pos;
                    let drop: Float = ground ? post.pos.Z - groundZ : 0.0;
                    // 2026-12-05 (RedFalcon): never move a guard down more than MaxSnapDrop - the 3 m ray can
                    // hit the floor below when the post's own floor hasn't loaded. Real navmesh gaps seen so far
                    // stay under 1.4 m (Maelstrom ma_wat_nid_19).
                    let snap: Bool = ground && drop > -0.4 && drop <= GRStronghold.MaxSnapDrop() && AbsF(drop) > 0.05;
                    if ground && drop > GRStronghold.MaxSnapDrop() {
                        this.Log(this.ActiveLabel() + ": suelo encontrado " + FloatToStringPrec(drop, 2) + " m por debajo del puesto (Z "
                            + FloatToStringPrec(post.pos.Z, 2) + " -> " + FloatToStringPrec(groundZ, 2) + "), posible piso inferior: aparece a la altura del navmesh");
                    }
                    if snap {
                        spawnPos.Z = groundZ;
                    }
                    if spawner.SpawnPosted(post.nemesisId, post.record, post.appearance, spawnPos, center, post.speaker) {
                        this.m_placed += 1;
                        spawnedNow += 1;
                        if StrLen(post.crew) > 0 {
                            spawner.TagCrew(post.crew);
                        }
                        if post.widened {
                            this.m_fillStats[5] += 1;
                        }
                        if post.nemesisId > 0 && this.m_hunt == 0 && !ArrayContains(this.m_origins, post.nemesisId) {
                            ArrayPush(this.m_origins, post.nemesisId);
                        }
                        if snap {
                            this.m_fillStats[4] += 1;
                            if drop > 0.15 {
                                ArrayPush(this.m_loweredIDs, spawner.LastSpawnedID());
                                ArrayPush(this.m_loweredPos, post.pos);
                                ArrayPush(this.m_loweredTicks, 0);
                                ArrayPush(this.m_loweredLifts, 0);
                            }
                            if AbsF(drop) > 0.3 {
                                this.Log(this.ActiveLabel() + ": puesto con el navmesh a " + FloatToStringPrec(drop, 2) + " m del suelo real (Z "
                                    + FloatToStringPrec(post.pos.Z, 2) + " -> " + FloatToStringPrec(groundZ, 2) + "): aparece en el suelo");
                            }
                        }
                        if !ground || drop > GRStronghold.MaxSnapDrop() {
                            ArrayPush(this.m_groundlessIDs, spawner.LastSpawnedID());
                            ArrayPush(this.m_groundlessZ, spawnPos.Z);
                            ArrayPush(this.m_groundlessTicks, 0);
                            ArrayPush(this.m_groundlessPosts, post);
                        }
                        if post.waitedGround {
                            this.m_fillStats[0] += 1;
                            if !ground {
                                this.m_fillStats[1] += 1;
                            }
                        }
                        if post.waitedSight {
                            this.m_fillStats[2] += 1;
                            if seen {
                                this.m_fillStats[3] += 1;
                            }
                        }
                        done = true;
                    } else if post.waited > this.ActiveGroundWait() {
                        this.m_failed += 1;
                        done = true;
                    }
                }
            }
            if done {
                ArrayErase(this.m_pending, i);
            } else {
                i += 1;
            }
        }
        if this.m_placed > 0 && !this.m_announced {
            this.m_announced = true;
            if this.m_hunt == 0 {
                ArrayPush(this.m_events, "spawned:" + gang);
                this.MarkLocated(gang, "V llego a la guarida");
            }
        }
        if this.m_fillTicks == 1 {
            this.Log(this.ActiveLabel() + ": primer intento, " + IntToString(spawnedNow) + " aparecen, " + IntToString(waitGround)
                + " esperan suelo, " + IntToString(waitSight) + " esperan a que V no mire, " + IntToString(waitSpot) + " sin sitio todavia");
        }
        if ArraySize(this.m_pending) > 0 {
            return;
        }
        this.m_populating = false;
        if this.m_placed == 0 {
            this.Log(this.ActiveLabel() + ": sin puestos validos en el navmesh");
            if this.m_hunt > 0 {
                this.m_huntWait = 30;
            }
            spawner.DespawnAll();
            this.m_active = false;
            this.StopPopulating();
            return;
        }
        this.Log(this.ActiveLabel() + ": " + IntToString(this.m_placed) + " en sus puestos, " + IntToString(this.m_failed) + " sin sitio, en "
            + IntToString(this.m_fillTicks) + " s | esperaron suelo " + IntToString(this.m_fillStats[0]) + " (" + IntToString(this.m_fillStats[1])
            + " aparecieron sin suelo) | esperaron a que V no mire " + IntToString(this.m_fillStats[2]) + " (" + IntToString(this.m_fillStats[3])
            + " aparecieron a la vista) | bajados al suelo " + IntToString(this.m_fillStats[4]) + " | colocados con el rango ampliado " + IntToString(this.m_fillStats[5]));
    }

    // 2026-12-01 (RedFalcon: "stagger the enemies a meter apart when spawning? and then if not possible pick any
    // available spot"): the planned spot and a few sideways nudges at each scale; the first valid one at least 1 m from
    // every guard already spawned or already given a post wins, else the first valid one at all.
    private func FindPost(spawner: ref<GRSpawner>, center: Vector4, angle: Float, radius: Float, taken: array<Vector4>) -> Vector4 {
        let tries: array<Float> = [1.0, 0.7, 0.4];
        let nudges: array<Float> = [0.0, 0.35, -0.35];
        let fallback: Vector4 = Vector4.EmptyVector();
        for scale in tries {
            for nudge in nudges {
                let pos: Vector4 = spawner.PostSpot(center, angle + (1.0 - scale) + nudge, radius * scale);
                if !Vector4.IsZero(pos) {
                    if spawner.IsSpaced(pos, taken) {
                        return pos;
                    }
                    if Vector4.IsZero(fallback) {
                        fallback = pos;
                    }
                }
            }
        }
        return fallback;
    }

    private func TakenPosts(spawner: ref<GRSpawner>) -> array<Vector4> {
        let taken: array<Vector4> = spawner.SpawnedPositions();
        for post in this.m_pending {
            if post.hasPos {
                ArrayPush(taken, post.pos);
            }
        }
        return taken;
    }

    // Debug tool: dumps the full stronghold candidate pool (GRStrongholdCandidates, ~100 real vanilla
    // GangWatch/Outpost locations) to CSV - gang, coded id, and world position once ScanMappins() has
    // resolved it, so the pool can be reviewed outside the game instead of only seeing whichever one each
    // gang happens to be occupying right now.
    public func ExportCandidates() -> String {
        this.EnsureCandidates();
        this.ScanMappins();
        let result: String = "Gang,Id,Name,Known,X,Y,Z\n";
        let i: Int32 = 0;
        while i < this.m_candCount {
            let known: Bool = i < ArraySize(this.m_candKnown) && this.m_candKnown[i];
            let pos: Vector4 = i < ArraySize(this.m_candPos) ? this.m_candPos[i] : Vector4.EmptyVector();
            // GetDisplayName() only resolves once the mappin has actually been scanned (m_candKnown) - a
            // name from a previous scan is kept around rather than cleared, so re-running the export after
            // roaming more of the map fills in names without losing ones already found.
            let name: String = i < ArraySize(this.m_candNames) ? this.m_candNames[i] : "";
            result += this.m_candGangs[i] + "," + this.m_candIds[i] + ",\"" + name + "\"," + (known ? "YES" : "no") + ","
                + FloatToStringPrec(pos.X, 1) + "," + FloatToStringPrec(pos.Y, 1) + "," + FloatToStringPrec(pos.Z, 1) + "\n";
            i += 1;
        }
        return result;
    }

    // Debug tool: one row per candidate with Gang/Id/Neighborhood/Type/EP1-lockout/Completed (Y/N/NA)
    // plus EligibleGangsNow - every one of the 9 gangs actually passing IsRowEligible() for that row right
    // now, pipe-separated - so a "semi-gated" row's full limit chain (Dogtown lockout, own-gang-always,
    // territory foothold, completion) is checkable in one glance: pre-completion it should list only the
    // row's own Gang; post-completion, every territory-matching gang too. Mirrors the proven
    // GRSpawner.DebugQuestGateReport() pattern, generalized to the full 153-row curated pool. "NA" =
    // Always*-type row, no completion gate to check at all.
    public func ExportCompletionReport() -> String {
        this.EnsureCandidates();
        let allGangs: array<String> = GRIntelSystem.Gangs();
        let result: String = "Gang,Id,Neighborhood,Type,DogtownLockedNow,Completed,EligibleGangsNow\n";
        let i: Int32 = 0;
        while i < this.m_candCount {
            let fact: String = this.m_candFacts[i];
            let completed: String = "NA";
            if !Equals(fact, "NONE") {
                completed = this.IsRowIdComplete(fact) ? "Y" : "N";
            }
            let locked: Bool = this.IsDogtownLocked(this.m_candNeighborhoods[i]);
            let eligible: String = "";
            for gang in allGangs {
                if this.IsRowEligible(i, gang) {
                    eligible += (StrLen(eligible) > 0 ? "|" : "") + gang;
                }
            }
            result += this.m_candGangs[i] + "," + this.m_candIds[i] + "," + this.m_candNeighborhoods[i] + ","
                + this.m_candTypes[i] + "," + (locked ? "YES" : "no") + "," + completed + ",\"" + eligible + "\"\n";
            i += 1;
        }
        return result;
    }
}

public class GRPendingPost {
    public let nemesisId: Int32;
    public let record: String;
    public let appearance: String;
    public let speaker: String;
    // 2026-12-05 guard crew: "<gang>:<place>" for a crew guard, else empty.
    public let crew: String;
    public let angle: Float;
    public let radius: Float;
    public let minRadius: Float;
    public let maxRadius: Float;
    public let widened: Bool;
    public let pos: Vector4;
    public let hasPos: Bool;
    public let waited: Int32;
    public let waitedGround: Bool;
    public let waitedSight: Bool;
    // 2026-12-05: set once the post's guard was deleted for never getting a position and the post re-queued.
    public let respawned: Bool;
}

public class GRStrongholdMappinData extends MappinScriptData {
    public let gang: String;
    private let m_loggedMap: Bool;
    private let m_loggedMinimap: Bool;
    private let m_loggedWorld: Bool;
    private let m_loggedTooltip: Bool;
    private let m_loggedFilter: Int32;

    public static func IconPart() -> CName {
        return n"devil_horns";
    }

    public func LogFilter(shown: Bool) -> Void {
        let state: Int32 = shown ? 1 : 2;
        if this.m_loggedFilter == state {
            return;
        }
        this.m_loggedFilter = state;
        let what: String = shown ? "visible" : "oculta";
        GRLog("Guarida (" + this.gang + "): " + what + " en el mapa por la casilla GUARIDAS");
    }

    public static func ViewMap() -> Int32 { return 0; }
    public static func ViewMinimap() -> Int32 { return 1; }
    public static func ViewWorld() -> Int32 { return 2; }
    public static func ViewTooltip() -> Int32 { return 3; }

    public static func Of(mappin: wref<IMappin>) -> wref<GRStrongholdMappinData> {
        if !IsDefined(mappin) {
            return null;
        }
        return mappin.GetScriptData() as GRStrongholdMappinData;
    }

    public func LogOnce(view: Int32) -> Void {
        let what: String;
        if view == GRStrongholdMappinData.ViewMap() {
            if this.m_loggedMap {
                return;
            }
            this.m_loggedMap = true;
            what = "icono devil_horns en el mapa grande";
        } else if view == GRStrongholdMappinData.ViewMinimap() {
            if this.m_loggedMinimap {
                return;
            }
            this.m_loggedMinimap = true;
            what = "icono devil_horns en el minimapa";
        } else if view == GRStrongholdMappinData.ViewWorld() {
            if this.m_loggedWorld {
                return;
            }
            this.m_loggedWorld = true;
            what = "icono devil_horns en el marcador del mundo";
        } else {
            if this.m_loggedTooltip {
                return;
            }
            this.m_loggedTooltip = true;
            what = "titulo propio en el tooltip del mapa";
        }
        GRLog("Guarida (" + this.gang + "): " + what);
    }
}

public func GRApplyMappinIcon(mappin: wref<IMappin>, icon: inkImageRef, view: Int32) -> Void {
    if !IsDefined(mappin) {
        return;
    }
    let data: wref<MappinScriptData> = mappin.GetScriptData();
    if !IsDefined(data) {
        return;
    }
    let stronghold: wref<GRStrongholdMappinData> = data as GRStrongholdMappinData;
    if IsDefined(stronghold) {
        inkImageRef.SetTexturePart(icon, GRStrongholdMappinData.IconPart());
        stronghold.LogOnce(view);
        return;
    }
    let zone: wref<GRBountyZoneMappinData> = data as GRBountyZoneMappinData;
    if IsDefined(zone) {
        inkImageRef.SetTexturePart(icon, zone.IconPart());
        zone.LogOnce(view);
        return;
    }
    // Diagnostico: el mappin del circulo del minimapa cayo en un controlador POI/mapa (en vez de MinimapDeviceMappinController).
    let circle: wref<GRZoneCircleData> = data as GRZoneCircleData;
    if IsDefined(circle) {
        circle.poiHit += 1;
        if circle.poiHit == 1 {
            GRLog("Zona #" + IntToString(circle.nemesisId) + ": ERROR el mappin del circulo cayo en un controlador POI/mapa (vista " + IntToString(view) + "), no en MinimapDeviceMappinController");
        }
    }
}

// Circulo del minimapa: MinimapDeviceMappinController dibuja el circulo (SetEffectAreaRadius) en Update. Aca solo se loguea cuando se crea/actualiza
// el controlador para el mappin del circulo de la zona (una vez), y se cuentan las actualizaciones (DevZoneInfo).
@wrapMethod(MinimapDeviceMappinController)
protected func Update() -> Void {
    wrappedMethod();
    let mappin: wref<IMappin> = this.GetMappin();
    if !IsDefined(mappin) {
        return;
    }
    let circle: wref<GRZoneCircleData> = mappin.GetScriptData() as GRZoneCircleData;
    if IsDefined(circle) {
        circle.updates += 1;
        if circle.updates == 1 {
            GRLog("Zona #" + IntToString(circle.nemesisId) + ": MinimapDeviceMappinController creado para el circulo (m_range=" + IntToString(Cast<Int32>(circle.m_range))
                + " m, showOnMiniMap=" + GRGigZone.Flag(circle.m_showOnMiniMap) + ", currentTarget=" + GRGigZone.Flag(circle.m_isCurrentTarget) + ")");
        }
        circle.controller = this;
        this.GRApplyCircleColor(circle);
        this.GRApplyCircleIcon(circle);
    }
}

// Circle icon (the wanted poster): hidden while that bounty's quest is tracked (its quest pin already shows the poster there),
// and in the gig colour instead of yellow, elevation arrows and edge arrow included (RedFalcon 2026-12-12).
@addMethod(MinimapDeviceMappinController)
public func GRApplyCircleIcon(circle: wref<GRZoneCircleData>) -> Void {
    let bounties: ref<GRBounties> = GRBounties.Get(GetGameInstance());
    if !IsDefined(bounties) {
        return;
    }
    let tracked: Bool = circle.tracked || bounties.IsContractTracked(circle.nemesisId);
    // Opacity as well as visibility: vanilla's UpdateClamping sets the icon visible again on every Update.
    inkWidgetRef.SetOpacity(this.iconWidget, tracked ? 0.0 : 1.0);
    if (tracked && circle.iconLogged != 1) || (!tracked && circle.iconLogged != 2) {
        circle.iconLogged = tracked ? 1 : 2;
        GRLog("Zona #" + IntToString(circle.nemesisId) + ": icono del circulo " + (tracked ? "oculto" : "visible") + " (seguida=" + GRGigZone.Flag(tracked)
            + ", clamp=" + GRGigZone.Flag(this.IsClamped()) + ")");
    }
    if tracked {
        inkWidgetRef.SetVisible(this.iconWidget, false);
        inkWidgetRef.SetVisible(this.clampArrowWidget, false);
        if IsDefined(this.m_aboveWidget) {
            this.m_aboveWidget.SetVisible(false);
        }
        if IsDefined(this.m_belowWidget) {
            this.m_belowWidget.SetVisible(false);
        }
    } else {
        // 2026-12-14 (RedFalcon: the circle's poster didn't come back after untracking): vanilla's UpdateClamping does not
        // re-show the icon here, so only the opacity came back. Same rule as UpdateClamping: icon when not clamped, arrow when clamped.
        let clamped: Bool = this.IsClamped();
        let hasArrow: Bool = inkWidgetRef.IsValid(this.clampArrowWidget);
        let keep: Bool = this.KeepIconOnClamping();
        inkWidgetRef.SetVisible(this.iconWidget, !hasArrow || keep || !clamped);
        if hasArrow && !keep {
            inkWidgetRef.SetVisible(this.clampArrowWidget, clamped);
        }
    }
    let tint: HDRColor;
    if bounties.GigTint(tint) {
        let fresh: Bool = circle.iconColored != 2;
        GRTintTree(inkWidgetRef.Get(this.iconWidget), tint, fresh, 0);
        GRTintTree(inkWidgetRef.Get(this.clampArrowWidget), tint, fresh, 0);
        GRTintTree(this.m_aboveWidget, tint, fresh, 0);
        GRTintTree(this.m_belowWidget, tint, fresh, 0);
        circle.iconColored = 2;
    } else {
        if circle.iconColored == 0 {
            GRBindTree(inkWidgetRef.Get(this.iconWidget), 0);
            GRBindTree(inkWidgetRef.Get(this.clampArrowWidget), 0);
            GRBindTree(this.m_aboveWidget, 0);
            GRBindTree(this.m_belowWidget, 0);
            circle.iconColored = 1;
        }
    }
}

// Tints a widget and everything under it (the elevation arrows are canvases with image children bound to the yellow style).
public func GRTintTree(widget: wref<inkWidget>, tint: HDRColor, unbind: Bool, depth: Int32) -> Void {
    if !IsDefined(widget) || depth > 4 {
        return;
    }
    if unbind {
        widget.UnbindProperty(n"tintColor");
    }
    let compound: wref<inkCompoundWidget> = widget as inkCompoundWidget;
    if IsDefined(compound) {
        let n: Int32 = compound.GetNumChildren();
        let k: Int32 = 0;
        while k < n {
            GRTintTree(compound.GetWidgetByIndex(k), tint, unbind, depth + 1);
            k += 1;
        }
    } else {
        widget.SetTintColor(tint);
    }
}

// Fallback until the gig colour is known: the game's cyan style on every leaf.
public func GRBindTree(widget: wref<inkWidget>, depth: Int32) -> Void {
    if !IsDefined(widget) || depth > 4 {
        return;
    }
    let compound: wref<inkCompoundWidget> = widget as inkCompoundWidget;
    if IsDefined(compound) {
        let n: Int32 = compound.GetNumChildren();
        let k: Int32 = 0;
        while k < n {
            GRBindTree(compound.GetWidgetByIndex(k), depth + 1);
            k += 1;
        }
    } else {
        widget.BindProperty(n"tintColor", n"MainColors.Blue");
    }
}

// Color del circulo segun GRZoneCircleData.colorMode (ver GRBounties.ZoneColorModeName). El tintColor del widget effectArea esta ENLAZADO al estilo
// "Mappin.AreaColor" (blanco): se re-enlaza a MainColors.ActiveYellow dentro de la zona (BindProperty, como hace el juego) y ademas se fija el valor con
// SetTintColor. Se reaplica en cada Update mientras V esta adentro; al salir se vuelve al binding y tinte originales.
@addMethod(MinimapDeviceMappinController)
private func GRApplyCircleColor(circle: wref<GRZoneCircleData>) -> Void {
    let mode: Int32 = circle.colorMode;
    let widget: wref<inkWidget> = inkWidgetRef.Get(this.effectAreaWidget);
    let root: wref<inkWidget> = this.GetRootWidget();
    if !circle.hasBase {
        circle.baseTint = inkWidgetRef.GetTintColor(this.effectAreaWidget);
        circle.hasBase = true;
        GRLog("Zona #" + IntToString(circle.nemesisId) + ": tinte base del circulo r" + FloatToStringPrec(circle.baseTint.Red, 2) + " g" + FloatToStringPrec(circle.baseTint.Green, 2)
            + " b" + FloatToStringPrec(circle.baseTint.Blue, 2) + " a" + FloatToStringPrec(circle.baseTint.Alpha, 2) + " (widget " + (IsDefined(widget) ? "ok" : "NULO") + ")");
    }
    let want: Bool = circle.inside && mode > 0 && mode != 4;
    // Limpieza: salio de la zona, o DevZoneColorMode cambio el modo (se deshace lo del modo anterior).
    if (circle.tinted || circle.rootTinted) && (!want || circle.colorDirty) {
        if IsDefined(widget) {
            widget.BindProperty(n"tintColor", GRBounties.ZoneCircleBaseStyle());
        }
        inkWidgetRef.SetTintColor(this.effectAreaWidget, circle.baseTint);
        if circle.rootTinted && IsDefined(root) {
            root.SetTintColor(new HDRColor(1.0, 1.0, 1.0, 1.0));
        }
        circle.tinted = false;
        circle.rootTinted = false;
        GRLog("Zona #" + IntToString(circle.nemesisId) + ": color del circulo restaurado");
    }
    circle.colorDirty = false;
    if !want {
        return;
    }
    let first: Bool = !circle.tinted;
    if GRZoneCircleData.UsesBind(mode) && IsDefined(widget) {
        widget.BindProperty(n"tintColor", GRBounties.ZoneCircleInsideStyle());
    }
    if GRZoneCircleData.UsesTint(mode) {
        inkWidgetRef.SetTintColor(this.effectAreaWidget, GRBounties.ZoneCircleInsideColor());
    }
    if mode == 6 && IsDefined(root) {
        root.SetTintColor(GRBounties.ZoneCircleInsideColor());
        circle.rootTinted = true;
    }
    circle.tinted = true;
    if first {
        GRLog("Zona #" + IntToString(circle.nemesisId) + ": color del circulo aplicado (modo " + GRBounties.ZoneColorModeName(mode) + ")");
    }
}

// El mappin del circulo usa la definicion del juego (showInWorld=true), asi que el mundo 3D le crea un icono ("i 58M"). Se oculta la raiz
// del widget del mundo al final de cada OnUpdate (el minimapa usa MinimapDeviceMappinController, no se toca).
@wrapMethod(GameplayMappinController)
protected cb func OnUpdate() -> Bool {
    let result: Bool = wrappedMethod();
    let mappin: wref<IMappin> = this.GetMappin();
    if IsDefined(mappin) && IsDefined(mappin.GetScriptData() as GRZoneCircleData) {
        this.SetRootVisible(false);
    }
    return result;
}

public func GRBountyZoneTooltip(zone: wref<GRBountyZoneMappinData>, gi: GameInstance, out title: String, out desc: String) -> Bool {
    if !IsDefined(zone) {
        return false;
    }
    let core: ref<GRSystem> = GRSystem.Get(gi);
    if !IsDefined(core) {
        return false;
    }
    title = StrReplaceAll(core.GetText("GR-BountyZoneTitle"), "{name}", zone.name);
    desc = StrReplaceAll(core.GetText(zone.boss ? "GR-BountyZoneLairDesc" : "GR-BountyZoneDesc"), "{name}", zone.name);
    zone.LogOnce(GRStrongholdMappinData.ViewTooltip());
    return true;
}

// 2026-12-14 (RedFalcon: the big map's wanted poster was yellow while its bounty wasn't tracked): bounty-zone pins have no
// mappins group of their own, so vanilla fell back to the yellow "Quest" state. They take the state of a vanilla bounty-hunt
// gig pin (BountyHuntVariant), the gig colour the bounty quest pins already use.
@wrapMethod(BaseWorldMapMappinController)
protected func ComputeRootState() -> CName {
    if IsDefined(GRBountyZoneMappinData.Of(this.GetMappin())) {
        let group: wref<MappinsGroup_Record> = MappinUtils.GetMappinsGroup(gamedataMappinVariant.BountyHuntVariant);
        if IsDefined(group) && NotEquals(group.WidgetState(), n"None") {
            return group.WidgetState();
        }
    }
    return wrappedMethod();
}

@wrapMethod(BaseWorldMapMappinController)
protected func UpdateIcon() -> Void {
    wrappedMethod();
    GRApplyMappinIcon(this.GetMappin(), this.iconWidget, GRStrongholdMappinData.ViewMap());
    GRBountyQuest.ApplyPoster(GetGameInstance(), this.GetMappin(), this.iconWidget);
}

// Bounty quest pins on the minimap: wanted poster instead of the gig icon (GRBountyQuest.IsOwnPin).
@wrapMethod(MinimapQuestMappinController)
protected final func UpdateIcon() -> Void {
    wrappedMethod();
    GRBountyQuest.ApplyPoster(GetGameInstance(), this.GetMappin(), this.iconWidget);
}

@wrapMethod(MinimapPOIMappinController)
protected final func UpdateIcon() -> Void {
    wrappedMethod();
    GRApplyMappinIcon(this.GetMappin(), this.iconWidget, GRStrongholdMappinData.ViewMinimap());
    // Bounty quest pins on the minimap are drawn by this controller (not MinimapQuestMappinController): poster, not the gig icon.
    GRBountyQuest.ApplyPoster(GetGameInstance(), this.GetMappin(), this.iconWidget);
    // Zona de caza: en el minimapa va solo el circulo (MinimapDeviceMappinController); el pin central y el anillo se ocultan aca y quedan en el mapa grande.
    if GRBounties.HideZonePinsOnMinimap() && IsDefined(GRBountyZoneMappinData.Of(this.GetMappin())) {
        this.SetForceHide(true);
    }
}

// Update llama a UpdateVisibility despues de UpdateIcon; se vuelve a ocultar al final por si lo reseteara.
@wrapMethod(MinimapPOIMappinController)
protected func Update() -> Void {
    wrappedMethod();
    // Our bounty quest pin is drawn in the gig colour: read it once for the minimap circle's icon (GRApplyCircleIcon).
    if GRBountyQuest.IsOwnPin(GetGameInstance(), this.GetMappin()) {
        let bounties: ref<GRBounties> = GRBounties.Get(GetGameInstance());
        let root: wref<inkWidget> = this.GetRootWidget();
        if IsDefined(bounties) && IsDefined(root) {
            bounties.NoteGigTint(inkWidgetRef.GetTintColor(this.iconWidget), root.GetTintColor());
        }
    }
    if GRBounties.HideZonePinsOnMinimap() && IsDefined(GRBountyZoneMappinData.Of(this.GetMappin())) {
        this.SetForceHide(true);
    }
}

@wrapMethod(QuestMappinController)
protected func UpdateIcon() -> Void {
    wrappedMethod();
    GRApplyMappinIcon(this.GetMappin(), this.iconWidget, GRStrongholdMappinData.ViewWorld());
    GRBountyQuest.ApplyPoster(GetGameInstance(), this.GetMappin(), this.iconWidget);
    let mappin: wref<IMappin> = this.GetMappin();
    if !IsDefined(mappin) || !Equals(mappin.GetVariant(), gamedataMappinVariant.HuntForPsychoVariant) {
        return;
    }
    let spawner: ref<GRSpawner> = GRSpawner.Get(GetGameInstance());
    if !IsDefined(spawner) {
        return;
    }
    let rank: Int32 = spawner.GetNemesisRank(mappin.GetEntityID());
    if rank > 0 {
        inkWidgetRef.SetTintColor(this.iconWidget, GRHud.RankMappinColor(rank));
    }
}

@wrapMethod(WorldMappinsContainerController)
public func CreateMappinUIProfile(mappin: wref<IMappin>, mappinVariant: gamedataMappinVariant, customData: ref<MappinControllerCustomData>) -> MappinUIProfile {
    if Equals(mappinVariant, gamedataMappinVariant.CPO_PingDoorVariant) {
        if IsDefined(GRStrongholdMappinData.Of(mappin)) {
            return wrappedMethod(mappin, gamedataMappinVariant.OutpostVariant, customData);
        }
    }
    return wrappedMethod(mappin, mappinVariant, customData);
}

@addField(WorldMapTooltipController)
private let m_grBanner: wref<inkCompoundWidget>;

@wrapMethod(WorldMapTooltipController)
protected cb func OnInitialize() -> Bool {
    let result: Bool = wrappedMethod();
    let root: ref<inkCompoundWidget> = this.GetRootCompoundWidget();
    if !IsDefined(root) {
        return result;
    }
    let content: ref<inkCompoundWidget> = root.GetWidgetByPathName(n"tooltip/tooltipFlex/mainLayout/content/mainContent") as inkCompoundWidget;
    if !IsDefined(content) {
        return result;
    }
    let banner: ref<inkCanvas> = new inkCanvas();
    banner.SetName(n"grStrongholdBanner");
    banner.SetSize(680.0, 288.0);
    banner.SetAnchor(inkEAnchor.BottomRight);
    banner.SetAnchorPoint(1.0, 1.0);
    banner.SetMargin(inkMargin(0.0, 0.0, 32.0, 16.0));
    banner.SetAffectsLayoutWhenHidden(false);
    banner.SetVisible(false);
    let image: ref<inkImage> = new inkImage();
    image.SetName(n"image");
    image.SetSize(680.0, 288.0);
    image.Reparent(banner);
    banner.Reparent(content);
    this.m_grBanner = banner;
    return result;
}

@wrapMethod(WorldMapTooltipController)
protected final func Reset() -> Void {
    wrappedMethod();
    if IsDefined(this.m_grBanner) {
        this.m_grBanner.SetVisible(false);
    }
}

@wrapMethod(WorldMapTooltipController)
public func SetData(const data: script_ref<WorldMapTooltipData>, menu: ref<WorldMapMenuGameController>) -> Void {
    wrappedMethod(data, menu);
    if IsDefined(this.m_grBanner) {
        this.m_grBanner.SetVisible(false);
    }
    if !IsDefined(menu) {
        return;
    }
    let mark: wref<GRStrongholdMappinData> = GRStrongholdMappinData.Of(Deref(data).mappin);
    let player: wref<GameObject> = menu.GetPlayer();
    if !IsDefined(player) {
        return;
    }
    let zoneTitle: String;
    let zoneDesc: String;
    if GRBountyZoneTooltip(GRBountyZoneMappinData.Of(Deref(data).mappin), player.GetGame(), zoneTitle, zoneDesc) {
        inkTextRef.SetText(this.m_titleText, zoneTitle);
        inkTextRef.SetText(this.m_descText, zoneDesc);
        return;
    }
    if !IsDefined(mark) {
        return;
    }
    let core: ref<GRSystem> = GRSystem.Get(player.GetGame());
    if !IsDefined(core) {
        return;
    }
    let title: String = StrReplace(core.GetText("GR-StrongholdMapTitle"), "{gang}", GRIntelSystem.GangLabel(mark.gang));
    inkTextRef.SetText(this.m_titleText, title);
    inkTextRef.SetText(this.m_descText, core.GetText("GR-StrongholdMapDesc"));
    let settings: ref<GRSettings> = GRSettings.Get(player.GetGame());
    let showBanner: Bool = !IsDefined(settings) || settings.strongholdBanner;
    if showBanner && IsDefined(this.m_grBanner) {
        let banner: ref<inkImage> = this.m_grBanner.GetWidgetByPathName(n"image") as inkImage;
        if IsDefined(banner) {
            banner.SetAtlasResource(r"gangretaliation\\gui\\stronghold_banners.inkatlas");
            banner.SetTexturePart(StringToName(StrLower(mark.gang)));
            this.m_grBanner.SetVisible(true);
        }
    }
    mark.LogOnce(GRStrongholdMappinData.ViewTooltip());
}

@wrapMethod(WorldMapPoliceTooltipController)
public func SetData(const data: script_ref<WorldMapTooltipData>, menu: ref<WorldMapMenuGameController>) -> Void {
    wrappedMethod(data, menu);
    if !IsDefined(menu) {
        return;
    }
    let mark: wref<GRStrongholdMappinData> = GRStrongholdMappinData.Of(Deref(data).mappin);
    let player: wref<GameObject> = menu.GetPlayer();
    if !IsDefined(player) {
        return;
    }
    let zoneTitle: String;
    let zoneDesc: String;
    if GRBountyZoneTooltip(GRBountyZoneMappinData.Of(Deref(data).mappin), player.GetGame(), zoneTitle, zoneDesc) {
        inkTextRef.SetText(this.m_titleText, zoneTitle);
        return;
    }
    if !IsDefined(mark) {
        return;
    }
    let core: ref<GRSystem> = GRSystem.Get(player.GetGame());
    if !IsDefined(core) {
        return;
    }
    let title: String = StrReplace(core.GetText("GR-StrongholdMapTitle"), "{gang}", GRIntelSystem.GangLabel(mark.gang));
    inkTextRef.SetText(this.m_titleText, title);
    mark.LogOnce(GRStrongholdMappinData.ViewTooltip());
}


@wrapMethod(WorldMapMenuGameController)
protected cb func OnInitialize() -> Bool {
    let result: Bool = wrappedMethod();
    let system: ref<GRStronghold> = GRStronghold.Get(GetGameInstance());
    if IsDefined(system) {
        let filter: gamedataWorldMapFilter = GRStronghold.MapFilter();
        if !system.IsMapFilterSeeded() && !this.IsFastTravelEnabled() {
            this.SetCustomFilter(filter);
            system.MarkMapFilterSeeded();
        }
        system.SetMapFilter(Equals(this.GetQuickFilter(), gamedataWorldMapFilter.CustomFilter), this.HasCustomFilter(filter));
    }
    return result;
}

public class GRIntelSystem extends ScriptableSystem {
    private persistent let m_values: array<Int32>;
    // In-game day (GetGameTimeStamp()/86400, see GRSpawner.GetGameDay()) each gang's intel last hit 100% -
    // -1.0 means "not currently located". Drives the stronghold auto-relocation countdown in
    // GRStronghold.Tick() (RedFalcon 2026-11-28, user request: "once 100% intel reached start a countdown
    // of 5 in game days to move stronghold and reset intel to 0" if V never visits).
    private persistent let m_locatedDay: array<Float>;

    // Whether the "stronghold moving tomorrow" SMS has already fired for this located period - cleared
    // whenever m_locatedDay resets (RedFalcon 2026-11-29, so the 1-day-left warning only sends once per
    // countdown instead of every tick between day 4 and day 5).
    private persistent let m_moveWarned: array<Bool>;

    private let m_coinIds: array<EntityID>;
    private let m_coinFlee: array<Bool>;

    private let m_fightSeen: array<EntityID>;
    private let m_fightChosen: EntityID;
    private let m_hasChosen: Bool;
    private let m_chosenUsed: Bool;

    private let m_active: Bool;
    private let m_gang: String;
    private let m_rank: Int32;
    private let m_start: Float;

    private let m_suppressShardPickup: EntityID;

    private let m_shardIds: array<EntityID>;
    private let m_shardRanks: array<Int32>;
    private let m_shardNemesis: array<Int32>;
    private let m_moneyIds: array<EntityID>;
    private let m_moneyRanks: array<Int32>;

    public static func Get(gi: GameInstance) -> ref<GRIntelSystem> {
        return GameInstance.GetScriptableSystemsContainer(gi).Get(n"GangRetaliation.GRIntelSystem") as GRIntelSystem;
    }

    public static func Gangs() -> array<String> {
        return ["Maelstrom", "TygerClaws", "Valentinos", "SixthStreet", "Animals", "VoodooBoys", "Wraiths", "Scavengers", "Barghest"];
    }

    public static func Duration() -> Float {
        return 3.0;
    }

    public static func AmountFor(rank: Int32) -> Int32 {
        if rank >= 3 {
            return 50;
        }
        if rank == 2 {
            return 25;
        }
        if rank == 1 {
            return 10;
        }
        return 5;
    }

    public static func RankName(rank: Int32) -> String {
        if rank >= 3 {
            return "Jefe";
        }
        if rank == 2 {
            return "Teniente";
        }
        if rank == 1 {
            return "Soldado";
        }
        return "comun";
    }

    public static func GangLabel(gang: String) -> String {
        return StrLen(gang) > 0 ? GRText("GR-Gangs-" + gang, gang) : gang;
    }

    public static func ShardRecordFor(gang: String) -> TweakDBID {
        if Equals(gang, "Maelstrom") {
            return t"Items.GRIntelShard_Maelstrom";
        }
        if Equals(gang, "TygerClaws") {
            return t"Items.GRIntelShard_TygerClaws";
        }
        if Equals(gang, "Valentinos") {
            return t"Items.GRIntelShard_Valentinos";
        }
        if Equals(gang, "SixthStreet") {
            return t"Items.GRIntelShard_SixthStreet";
        }
        if Equals(gang, "Animals") {
            return t"Items.GRIntelShard_Animals";
        }
        if Equals(gang, "VoodooBoys") {
            return t"Items.GRIntelShard_VoodooBoys";
        }
        if Equals(gang, "Wraiths") {
            return t"Items.GRIntelShard_Wraiths";
        }
        if Equals(gang, "Scavengers") {
            return t"Items.GRIntelShard_Scavengers";
        }
        if Equals(gang, "Barghest") {
            return t"Items.GRIntelShard_Barghest";
        }
        return TDBID.None();
    }

    public static func IsShardRecord(id: TweakDBID) -> Bool {
        let gangs: array<String> = GRIntelSystem.Gangs();
        for gang in gangs {
            if Equals(id, GRIntelSystem.ShardRecordFor(gang)) {
                return true;
            }
        }
        return false;
    }

    // Safety net for @wrapMethod(PlayerPuppet) OnItemAddedToInventory below (user-reported: a shard can
    // end up actually sitting in V's inventory instead of being removed the instant it's looted, same
    // "Money Shard" trick vanilla uses for Gen_MoneyShard - root cause not yet found). Called periodically
    // from Lua's tick (init.lua) via the shared n"GRIntelShard" tag (shard.yaml) rather than walking the
    // whole inventory and checking each item against IsShardRecord.
    public func SweepPlayerInventory() -> Int32 {
        let gi: GameInstance = this.GetGameInstance();
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        if !IsDefined(player) {
            return 0;
        }
        let items: array<wref<gameItemData>>;
        GameInstance.GetTransactionSystem(gi).GetItemListByTag(player, n"GRIntelShard", items);
        let removed: Int32 = 0;
        for item in items {
            if IsDefined(item) {
                GameInstance.GetTransactionSystem(gi).RemoveItem(player, item.GetID(), item.GetQuantity());
                removed += 1;
            }
        }
        return removed;
    }

    private func GangIndex(gang: String) -> Int32 {
        let gangs: array<String> = GRIntelSystem.Gangs();
        let i: Int32 = 0;
        while i < ArraySize(gangs) {
            if Equals(gangs[i], gang) {
                return i;
            }
            i += 1;
        }
        return -1;
    }

    public func GetIntel(gang: String) -> Int32 {
        let index: Int32 = this.GangIndex(gang);
        if index < 0 || index >= ArraySize(this.m_values) {
            return 0;
        }
        return this.m_values[index];
    }

    public func IsLocated(gang: String) -> Bool {
        return this.GetIntel(gang) >= 100;
    }

    private func EnsureValues() {
        let gangs: array<String> = GRIntelSystem.Gangs();
        let count: Int32 = ArraySize(gangs);
        while ArraySize(this.m_values) < count {
            ArrayPush(this.m_values, 0);
        }
        while ArraySize(this.m_locatedDay) < count {
            ArrayPush(this.m_locatedDay, -1.0);
        }
        while ArraySize(this.m_moveWarned) < count {
            ArrayPush(this.m_moveWarned, false);
        }
    }

    public func WasMoveWarned(gang: String) -> Bool {
        let index: Int32 = this.GangIndex(gang);
        if index < 0 || index >= ArraySize(this.m_moveWarned) {
            return false;
        }
        return this.m_moveWarned[index];
    }

    public func MarkMoveWarned(gang: String) {
        let index: Int32 = this.GangIndex(gang);
        if index < 0 {
            return;
        }
        this.EnsureValues();
        this.m_moveWarned[index] = true;
    }

    private func Today() -> Float {
        return GameInstance.GetTimeSystem(this.GetGameInstance()).GetGameTimeStamp() / 86400.0;
    }

    // -1.0 if the gang isn't currently located (100% intel); otherwise how many in-game days have
    // passed since it was. GRStronghold.Tick() relocates + resets intel once this reaches 5.
    public func DaysSinceLocated(gang: String) -> Float {
        let index: Int32 = this.GangIndex(gang);
        if index < 0 || index >= ArraySize(this.m_locatedDay) || this.m_locatedDay[index] < 0.0 {
            return -1.0;
        }
        return this.Today() - this.m_locatedDay[index];
    }

    public func AddIntel(gang: String, amount: Int32, reason: String) -> Int32 {
        let index: Int32 = this.GangIndex(gang);
        if index < 0 || amount <= 0 {
            return 0;
        }
        this.EnsureValues();
        if index >= ArraySize(this.m_values) {
            GRLog("Intel: ERROR, " + gang + " sin lugar en la lista (" + IntToString(ArraySize(this.m_values)) + " valores)");
            return 0;
        }
        let before: Int32 = this.m_values[index];
        let after: Int32 = Min(100, before + amount);
        this.m_values[index] = after;
        GRLog("Intel: " + gang + " +" + IntToString(after - before) + "% = " + IntToString(after) + "% (" + reason + ")");
        let msg: String = this.Format(this.Text("GR-IntelGained"), gang, after);
        if before < 100 && after >= 100 {
            this.m_locatedDay[index] = this.Today();
            this.m_moveWarned[index] = false;
            GRLog("Intel: guarida de " + gang + " localizada");
            msg += "\n" + this.Format(this.Text("GR-IntelLocated"), gang, after);
        }
        this.Notify(msg);
        return after;
    }

    public func MarkLocated(gang: String, reason: String) {
        let index: Int32 = this.GangIndex(gang);
        if index < 0 || this.IsLocated(gang) {
            return;
        }
        this.EnsureValues();
        this.m_values[index] = 100;
        this.m_locatedDay[index] = this.Today();
        this.m_moveWarned[index] = false;
        GRLog("Intel: guarida de " + gang + " localizada (" + reason + ")");
    }

    public func ResetIntel(gang: String, reason: String) {
        let index: Int32 = this.GangIndex(gang);
        if index < 0 {
            return;
        }
        this.EnsureValues();
        if index >= ArraySize(this.m_values) {
            return;
        }
        let before: Int32 = this.m_values[index];
        this.m_values[index] = 0;
        this.m_locatedDay[index] = -1.0;
        this.m_moveWarned[index] = false;
        GRLog("Intel: " + gang + " " + IntToString(before) + "% -> 0% (" + reason + ")");
    }


    public func OnFightReset() {
        ArrayClear(this.m_coinIds);
        ArrayClear(this.m_coinFlee);
        ArrayClear(this.m_fightSeen);
        this.m_hasChosen = false;
        this.m_chosenUsed = false;
    }

    public func NoteCombatant(npc: ref<ScriptedPuppet>) {
        if !IsDefined(npc) || this.m_chosenUsed || StrLen(GRDetection.GetGang(npc)) == 0 || this.NemesisRank(npc) > 0 {
            return;
        }
        let id: EntityID = npc.GetEntityID();
        for seen in this.m_fightSeen {
            if seen == id {
                return;
            }
        }
        ArrayPush(this.m_fightSeen, id);
        if RandRange(0, ArraySize(this.m_fightSeen)) == 0 {
            this.m_fightChosen = id;
            this.m_hasChosen = true;
        }
    }

    public func TryKnockOut(npc: ref<ScriptedPuppet>, health: Float, threshold: Float) -> Bool {
        if !IsDefined(npc) || npc.IsDead() || GRDetection.IsNeutralized(npc) || health <= 0.0 || health > threshold {
            return false;
        }
        let gang: String = GRDetection.GetGang(npc);
        let rank: Int32 = this.NemesisRank(npc);
        if StrLen(gang) == 0 || this.GangIndex(gang) < 0 {
            return false;
        }
        if rank == 0 {
            if !this.m_hasChosen || this.m_chosenUsed || this.m_fightChosen != npc.GetEntityID() {
                return false;
            }
            this.m_chosenUsed = true;
        } else {
            if this.FleeCoin(npc) {
                return false;
            }
        }
        StatusEffectHelper.ApplyStatusEffect(npc, t"BaseStatusEffect.Unconscious");
        GRLog("Intel: " + gang + " inconsciente (" + GRIntelSystem.RankName(rank) + ", vida " + IntToString(RoundF(health))
            + "% <= " + IntToString(RoundF(threshold)) + "%) " + TDBID.ToStringDEBUG(npc.GetRecordID()));
        this.RollForShard(npc, gang, rank, false);
        return true;
    }

    // 2026-11-19, user's call: any downed enemy, knocked out OR killed, has the same flat shot at the
    // shard - no longer guaranteed on knockout, and no longer zero on a kill. Shared by TryKnockOut above
    // and TryIntelOnDeath below so both paths roll identically. Configurable (0-25%, default 10) via
    // GRSettings.intelDropPercent, right under "max per gang" in the mod's config menu.
    private func ShardChancePercent() -> Int32 {
        let settings: ref<GRSettings> = GRSettings.Get(this.GetGameInstance());
        return IsDefined(settings) ? settings.intelDropPercent : 10;
    }

    // onDeath picks which delayed-call kind to queue: GiveShard's own OnGiveShardDelayed bails out if the
    // NPC is dead by the time it fires (correct for a knockout gone bad in the meantime - see its comment),
    // but that would silently eat every kill-granted shard too, since the NPC is dead by definition there.
    // GiveShardOnDeath skips that guard instead. A promoted Nemesis (rank > 0) also uses it on a knockout,
    // so the shard stays on them if they die afterwards (OnNPCDeath keeps the shard of a ranked one).
    //
    // 2026-11-19, user's call: an already-promoted Nemesis (rank > 0 - see NemesisRank) always drops the
    // shard, no roll - a named enemy's intel is worth more than a random ganger's. The configurable chance
    // (ShardChancePercent) still applies to a plain, never-promoted gang member (rank == 0).
    // The shard goes through QueueShard so the Nemesis id and rank are remembered until it is looted.
    private func RollForShard(npc: ref<ScriptedPuppet>, gang: String, rank: Int32, onDeath: Bool) {
        // 2026-12-05 (RedFalcon: "I'd like them not to spawn on bodies near a stronghold", then "cut those too" for
        // Nemeses), then "they shouldnt drop shards near only their own stronghold": nobody within 100 m of
        // their OWN gang's stronghold drops a shard. Near another gang's stronghold they drop as usual.
        if this.NearOwnStronghold(npc.GetWorldPosition(), gang) {
            GRLog("Intel: sin shard, cerca de su guarida (" + gang + ") " + TDBID.ToStringDEBUG(npc.GetRecordID()));
            if rank > 0 {
                this.QueueMoney(npc.GetEntityID(), rank);
            }
            return;
        }
        if rank == 0 && RandRange(0, 100) >= this.ShardChancePercent() {
            GRLog("Intel: tirada de shard fallida (" + IntToString(this.ShardChancePercent()) + "%) " + TDBID.ToStringDEBUG(npc.GetRecordID()));
            return;
        }
        // Dado via CET a mano en juego (2026-11-18): GiveItem() dentro del propio evento de golpe/muerte
        // (sincrono, a mitad de combate) reporta exito pero el item no persiste - algo en la transicion a
        // "derribado"/"muerto" probablemente reinicia/limpia el inventario justo despues. Dar el shard con
        // el mismo metodo pero DEMORADO (0.5 s, una vez asentado el estado) si funciono manualmente, asi
        // que se encola igual.
        let kind: Int32 = (onDeath || rank > 0) ? GRIntelCall.GiveShardOnDeath() : GRIntelCall.GiveShard();
        this.QueueShard(npc.GetEntityID(), this.NemesisIdOf(npc.GetEntityID()), rank, kind);
    }

    // Llamado por GRSpawner.RecordDeath (Spawner.reds) cuando la muerte quedo atribuida a V, directa o
    // indirectamente (mismo chequeo que "cause == v" ya usa para las notificaciones/el retorno) - antes
    // del redisenio de 2026-11-19 un cadaver nunca tiraba intel, solo un derribo.
    // El rango sale de ShardRank: GRSpawner.MarkDead ya solto el id de Nemesis de este cadaver, pero
    // OnNemesisDown lo dejo recordado en la cola de shards.
    public func TryIntelOnDeath(npc: ref<ScriptedPuppet>) {
        if !IsDefined(npc) {
            return;
        }
        let gang: String = GRDetection.GetGang(npc);
        if StrLen(gang) == 0 || this.GangIndex(gang) < 0 {
            return;
        }
        let rank: Int32 = this.ShardRank(npc);
        GRLog("Intel: tirada de shard por muerte atribuida a V (" + gang + ", " + GRIntelSystem.RankName(rank) + ") " + TDBID.ToStringDEBUG(npc.GetRecordID()));
        this.RollForShard(npc, gang, rank, true);
    }

    private func NearOwnStronghold(pos: Vector4, gang: String) -> Bool {
        if StrLen(gang) == 0 {
            return false;
        }
        let stronghold: ref<GRStronghold> = GRStronghold.Get(this.GetGameInstance());
        return IsDefined(stronghold) && stronghold.IsNearGangSite(pos, gang, 100.0);
    }

    public func OnNemesisDown(id: EntityID, nemesisId: Int32, rank: Int32) {
        if rank <= 0 || nemesisId <= 0 {
            return;
        }
        let body: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as ScriptedPuppet;
        if IsDefined(body) && this.NearOwnStronghold(body.GetWorldPosition(), GRDetection.GetGang(body)) {
            GRLog("Intel: sin shard del Nemesis #" + IntToString(nemesisId) + ", cerca de su guarida (" + GRDetection.GetGang(body) + ")");
            this.QueueMoney(id, rank);
            return;
        }
        this.QueueShard(id, nemesisId, rank, GRIntelCall.GiveShardOnDeath());
    }

    // 2026-12-05 (RedFalcon: "can we put money shards on the nemeses instead when within that limit?" -> "plain
    // eddies"): a Nemesis downed within 100 m of a stronghold carries eddies instead of the intel shard. Soldier
    // 500-1,000, lieutenant 1,500-2,500, boss 4,000-6,000 (a fraction of a bounty). Given after 0.5 s like the
    // shard (GiveItem during the death event doesn't stick); once per body.
    private func QueueMoney(id: EntityID, rank: Int32) {
        if ArrayContains(this.m_moneyIds, id) {
            return;
        }
        ArrayPush(this.m_moneyIds, id);
        ArrayPush(this.m_moneyRanks, rank);
        if ArraySize(this.m_moneyIds) > 50 {
            ArrayErase(this.m_moneyIds, 0);
            ArrayErase(this.m_moneyRanks, 0);
        }
        GRIntelCall.Send(this.GetGameInstance(), GRIntelCall.GiveMoney(), id, 0.5);
    }

    public func OnGiveMoneyDelayed(id: EntityID) {
        let i: Int32 = ArrayFindFirst(this.m_moneyIds, id);
        let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as ScriptedPuppet;
        if i < 0 || !IsDefined(npc) {
            return;
        }
        let rank: Int32 = this.m_moneyRanks[i];
        let amount: Int32 = rank >= 3 ? RandRange(40, 61) * 100 : rank == 2 ? RandRange(15, 26) * 100 : RandRange(5, 11) * 100;
        let given: Bool = GameInstance.GetTransactionSystem(this.GetGameInstance()).GiveItem(npc, MarketSystem.Money(), amount);
        npc.EvaluateLootQualityEvent();
        // 2026-12-06 (RedFalcon: a despawned Nemesis dropped its native loot but not the shard): the bag a body
        // leaves when it's removed is built from loot cached at death; we add this 0.5 s later, so re-cache it.
        npc.CacheLootForDropping();
        GRLog("Intel: en vez del shard, €$" + IntToString(amount) + (given ? " dados" : " FALLO al dar") + " (" + GRIntelSystem.RankName(rank) + ", cerca de una guarida) "
            + TDBID.ToStringDEBUG(npc.GetRecordID()));
    }

    private func QueueShard(id: EntityID, nemesisId: Int32, rank: Int32, kind: Int32) {
        if this.ShardIndex(id) >= 0 {
            return;
        }
        ArrayPush(this.m_shardIds, id);
        ArrayPush(this.m_shardRanks, rank);
        ArrayPush(this.m_shardNemesis, nemesisId);
        GRIntelCall.Send(this.GetGameInstance(), kind, id, 0.5);
    }

    private func ShardIndex(id: EntityID) -> Int32 {
        let i: Int32 = 0;
        while i < ArraySize(this.m_shardIds) {
            if this.m_shardIds[i] == id {
                return i;
            }
            i += 1;
        }
        return -1;
    }

    private func ForgetShard(id: EntityID) {
        let i: Int32 = this.ShardIndex(id);
        if i >= 0 {
            ArrayErase(this.m_shardIds, i);
            ArrayErase(this.m_shardRanks, i);
            ArrayErase(this.m_shardNemesis, i);
        }
    }

    private func NemesisIdOf(id: EntityID) -> Int32 {
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        return IsDefined(spawner) ? spawner.GetNemesisId(id) : 0;
    }

    private func ShardRank(npc: ref<ScriptedPuppet>) -> Int32 {
        let i: Int32 = this.ShardIndex(npc.GetEntityID());
        if i >= 0 {
            return this.m_shardRanks[i];
        }
        return this.NemesisRank(npc);
    }


    public func OnGiveShardDelayed(id: EntityID, allowDead: Bool) {
        let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as ScriptedPuppet;
        if !IsDefined(npc) {
            this.ForgetShard(id);
            return;
        }
        if npc.IsDead() && !allowDead {
            this.ForgetShard(id);
            return;
        }
        let gang: String = GRDetection.GetGang(npc);
        if StrLen(gang) == 0 {
            this.ForgetShard(id);
            return;
        }
        let i: Int32 = this.ShardIndex(id);
        let rank: Int32 = i >= 0 ? this.m_shardRanks[i] : this.NemesisRank(npc);
        let nemesisId: Int32 = i >= 0 ? this.m_shardNemesis[i] : 0;
        this.GiveIntelShard(npc, gang, rank, nemesisId);
    }

    private func GiveIntelShard(npc: ref<ScriptedPuppet>, gang: String, rank: Int32, nemesisId: Int32) {
        let recordID: TweakDBID = GRIntelSystem.ShardRecordFor(gang);
        if !TDBID.IsValid(recordID) {
            return;
        }
        let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(this.GetGameInstance());
        let id: ItemID = ItemID.FromTDBID(recordID);
        let state: String = npc.IsDead() ? "muerto" : "noqueado";
        if ts.GetItemQuantity(npc, id) > 0 {
            GRLog("Intel: shard ya presente en " + (nemesisId > 0 ? "Nemesis #" + IntToString(nemesisId) : gang)
                + " (" + GRIntelSystem.RankName(rank) + ", " + state + "), no se da otro");
            return;
        }
        let given: Bool = ts.GiveItem(npc, id, 1);
        npc.EvaluateLootQualityEvent();
        // 2026-12-06 (RedFalcon: a despawned Nemesis dropped its native loot but not the shard): the bag a body
        // leaves when it's removed is built from loot cached at death; we add this 0.5 s later, so re-cache it.
        npc.CacheLootForDropping();
        if !given {
            this.ForgetShard(npc.GetEntityID());
        }
        let who: String = nemesisId > 0 ? "Nemesis #" + IntToString(nemesisId) : gang;
        GRLog("Intel: shard " + (given ? "dado" : "FALLO al dar") + " a " + who + " (" + GRIntelSystem.RankName(rank) + ", " + state + ") "
            + TDBID.ToStringDEBUG(npc.GetRecordID()));
    }

    private func DestroyIntelShard(npc: ref<ScriptedPuppet>, gang: String) {
        let recordID: TweakDBID = GRIntelSystem.ShardRecordFor(gang);
        if !TDBID.IsValid(recordID) {
            return;
        }
        let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(this.GetGameInstance());
        let id: ItemID = ItemID.FromTDBID(recordID);
        let qty: Int32 = ts.GetItemQuantity(npc, id);
        if qty > 0 {
            this.m_suppressShardPickup = npc.GetEntityID();
            ts.RemoveItem(npc, id, qty);
            let none: EntityID;
            this.m_suppressShardPickup = none;
            GRLog("Intel: shard (prueba) destruido, el NPC murio antes de que lo saquearan ("
                + TDBID.ToStringDEBUG(npc.GetRecordID()) + ")");
        }
    }

    public func OnShardLooted(npc: ref<ScriptedPuppet>) {
        if !IsDefined(npc) || Equals(npc.GetEntityID(), this.m_suppressShardPickup) {
            return;
        }
        let gang: String = GRDetection.GetGang(npc);
        let tracked: Bool = this.ShardIndex(npc.GetEntityID()) >= 0;
        let rank: Int32 = this.ShardRank(npc);
        this.ForgetShard(npc.GetEntityID());
        GRLog("Intel: shard saqueado, rango usado " + GRIntelSystem.RankName(rank) + (tracked ? " (recordado al darlo)" : " (sin registro, rango actual)"));
        if StrLen(gang) == 0 {
            GRLog("Intel: shard (prueba) recogido pero sin banda valida, ignorado ("
                + TDBID.ToStringDEBUG(npc.GetRecordID()) + ")");
            return;
        }
        if this.m_active {
            GRLog("Intel: shard (prueba) recogido con otra barra ya activa, sumado al instante sin animacion, "
                + gang + " (" + GRIntelSystem.RankName(rank) + ")");
            this.AddIntel(gang, GRIntelSystem.AmountFor(rank), "shard (prueba, sin animacion): " + GRIntelSystem.RankName(rank));
            this.RevealTraitFromShard(gang);
            return;
        }
        GRLog("Intel: shard (prueba) recogido, " + gang + " (" + GRIntelSystem.RankName(rank) + "), arrancando barra cosmetica");
        this.StartShardBar(gang, rank);
    }

    public func OnNPCDeath(id: EntityID) {
        let i: Int32 = this.ShardIndex(id);
        if i >= 0 && this.m_shardRanks[i] > 0 {
            return;
        }
        this.ForgetShard(id);
        let npc: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as ScriptedPuppet;
        if !IsDefined(npc) {
            return;
        }
        let gang: String = GRDetection.GetGang(npc);
        if StrLen(gang) == 0 {
            return;
        }
        this.DestroyIntelShard(npc, gang);
    }

    private func FleeCoin(npc: ref<ScriptedPuppet>) -> Bool {
        let id: EntityID = npc.GetEntityID();
        let i: Int32 = 0;
        while i < ArraySize(this.m_coinIds) {
            if this.m_coinIds[i] == id {
                return this.m_coinFlee[i];
            }
            i += 1;
        }
        let flee: Bool = RandRange(0, 2) == 0;
        ArrayPush(this.m_coinIds, id);
        ArrayPush(this.m_coinFlee, flee);
        let name: String = "";
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        if IsDefined(spawner) {
            name = spawner.GetNemesisLabel(id);
        }
        if StrLen(name) == 0 {
            name = TDBID.ToStringDEBUG(npc.GetRecordID());
        }
        GRLog("Intel: " + name + " moneda -> " + (flee ? "huye" : "inconsciente"));
        return flee;
    }

    private func NemesisRank(npc: ref<ScriptedPuppet>) -> Int32 {
        let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetGameInstance());
        if !IsDefined(spawner) || spawner.GetNemesisId(npc.GetEntityID()) <= 0 {
            return 0;
        }
        return Max(1, spawner.GetNemesisRank(npc.GetEntityID()));
    }


    private func Now() -> Float {
        return EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance()));
    }

    private func StartShardBar(gang: String, rank: Int32) {
        this.m_active = true;
        this.m_gang = gang;
        this.m_rank = rank;
        this.m_start = this.Now();
        let bar: ref<IBlackboard> = this.ProgressBar();
        let defs = GetAllBlackboardDefs();
        bar.SetString(defs.UI_HUDProgressBar.Header, this.Text("GR-IntelExtracting"), true);
        bar.SetString(defs.UI_HUDProgressBar.BottomText, this.Format(this.Text("GR-IntelBottom"), gang, this.GetIntel(gang)), true);
        bar.SetString(defs.UI_HUDProgressBar.CompletedText, this.Text("GR-IntelDone"), true);
        bar.SetString(defs.UI_HUDProgressBar.FailedText, this.Text("GR-IntelFailed"), true);
        bar.SetFloat(defs.UI_HUDProgressBar.Progress, 0.0, true);
        bar.SetBool(defs.UI_HUDProgressBar.Active, true, true);
        GRIntelCall.Send(this.GetGameInstance(), GRIntelCall.Tick(), new EntityID(), 0.1);
    }

    public func OnTick() {
        if !this.m_active {
            return;
        }
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if !IsDefined(player) || player.IsDead() {
            this.Stop(false, "V muerto o sin jugador");
            return;
        }
        let progress: Float = (this.Now() - this.m_start) / GRIntelSystem.Duration();
        this.ProgressBar().SetFloat(GetAllBlackboardDefs().UI_HUDProgressBar.Progress, MinF(1.0, progress), true);
        if progress >= 1.0 {
            let gang: String = this.m_gang;
            let rank: Int32 = this.m_rank;
            this.Stop(true, "");
            this.AddIntel(gang, GRIntelSystem.AmountFor(rank), "shard (prueba): " + GRIntelSystem.RankName(rank));
            this.RevealTraitFromShard(gang);
            return;
        }
        GRIntelCall.Send(this.GetGameInstance(), GRIntelCall.Tick(), new EntityID(), 0.1);
    }

    private func RevealTraitFromShard(gang: String) {
        let traits: ref<GRTraits> = GRTraits.Get(this.GetGameInstance());
        if IsDefined(traits) {
            traits.RevealFromIntel(gang);
        }
    }

    private func Stop(done: Bool, reason: String) {
        this.m_active = false;
        let bar: ref<IBlackboard> = this.ProgressBar();
        if done {
            bar.SetFloat(GetAllBlackboardDefs().UI_HUDProgressBar.Progress, 1.0, true);
        }
        bar.SetBool(GetAllBlackboardDefs().UI_HUDProgressBar.Active, false, true);
        if !done {
            GRLog("Intel: extraccion cancelada, " + reason);
        }
    }

    private func ProgressBar() -> ref<IBlackboard> {
        return GameInstance.GetBlackboardSystem(this.GetGameInstance()).Get(GetAllBlackboardDefs().UI_HUDProgressBar);
    }

    private func Text(key: String) -> String {
        let core: ref<GRSystem> = GRSystem.Get(this.GetGameInstance());
        return IsDefined(core) ? core.GetText(key) : key;
    }

    private func Format(text: String, gang: String, value: Int32) -> String {
        return StrReplace(StrReplace(text, "{gang}", GRIntelSystem.GangLabel(gang)), "{pct}", IntToString(value));
    }

    private func Notify(text: String) {
        let det: ref<GRDetection> = GRDetection.Get(this.GetGameInstance());
        if IsDefined(det) {
            det.Notify(text);
        }
    }
}

public class GRIntelCall extends DelayCallback {
    public let gi: GameInstance;
    public let kind: Int32;
    public let entityID: EntityID;

    public static func Tick() -> Int32 { return 1; }
    public static func GiveShard() -> Int32 { return 3; }
    public static func GiveShardOnDeath() -> Int32 { return 4; }
    public static func GiveMoney() -> Int32 { return 5; }

    public static func Send(gi: GameInstance, kind: Int32, id: EntityID, delay: Float) {
        let call: ref<GRIntelCall> = new GRIntelCall();
        call.gi = gi;
        call.kind = kind;
        call.entityID = id;
        GameInstance.GetDelaySystem(gi).DelayCallback(call, delay, false);
    }

    public func Call() -> Void {
        let intel: ref<GRIntelSystem> = GRIntelSystem.Get(this.gi);
        if !IsDefined(intel) {
            return;
        }
        if this.kind == GRIntelCall.GiveShard() {
            intel.OnGiveShardDelayed(this.entityID, false);
            return;
        }
        if this.kind == GRIntelCall.GiveShardOnDeath() {
            intel.OnGiveShardDelayed(this.entityID, true);
            return;
        }
        if this.kind == GRIntelCall.GiveMoney() {
            intel.OnGiveMoneyDelayed(this.entityID);
            return;
        }
        intel.OnTick();
    }
}

@wrapMethod(ScriptedPuppet)
protected cb func OnItemRemovedEvent(evt: ref<ItemBeingRemovedEvent>) -> Bool {
    let result: Bool = wrappedMethod(evt);
    if IsDefined(evt) && GRIntelSystem.IsShardRecord(ItemID.GetTDBID(evt.itemID)) {
        let intelSystem: ref<GRIntelSystem> = GRIntelSystem.Get(this.GetGame());
        if IsDefined(intelSystem) {
            intelSystem.OnShardLooted(this);
        }
    }
    return result;
}

@wrapMethod(PlayerPuppet)
protected cb func OnItemAddedToInventory(evt: ref<ItemAddedEvent>) -> Bool {
    let result: Bool = wrappedMethod(evt);
    if IsDefined(evt) && GRIntelSystem.IsShardRecord(ItemID.GetTDBID(evt.itemID)) {
        GameInstance.GetTransactionSystem(this.GetGame()).RemoveItem(this, evt.itemID, evt.currentQuantity);
    }
    return result;
}
