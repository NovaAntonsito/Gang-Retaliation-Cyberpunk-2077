// Compatibility with other mods' treatment of GR's own spawns (DynamicEntitySystem tag "GangRetaliation").
module GangRetaliation

@if(ModuleExists("StreetSense"))
import StreetSense.*

@if(ModuleExists("GangBattlePower"))
import GangBattlePower.*

public abstract class GRCompat {
    // 2026-12-24 (RedFalcon walked up to a Tyger Claws stronghold in plain sight, yellow eye until ~3 m): Street Sense's
    // "One of the Crowd" makes hostile gangers on a public street recognise V before they react. GR's strongholds are
    // ordinary street spots, so it covered our guards too. It skips anyone who fought V in the last 180 s, so that time is
    // kept fresh on our NPCs: normal (red) detection, and gang clothes still slow it down.
    // m_unrFoughtVAt is internal to Street Sense (7.0.1): if an update renames it, this stops compiling.
    @if(ModuleExists("StreetSense"))
    public static func KnowsV(npc: ref<ScriptedPuppet>, now: Float) {
        UNREnsureState(npc).m_unrFoughtVAt = now;
    }

    @if(!ModuleExists("StreetSense"))
    public static func KnowsV(npc: ref<ScriptedPuppet>, now: Float) {}

    @if(ModuleExists("StreetSense"))
    public static func HasStreetSense() -> Bool { return true; }

    @if(!ModuleExists("StreetSense"))
    public static func HasStreetSense() -> Bool { return false; }

    // 2026-12-29: Combat Evolved's limited ammo (see GRDetection.CheckOutOfAmmo). InItsFight = it still counts him as
    // fighting (Combat, Alerted, Fear, or running from its own panic).
    @if(ModuleExists("GangBattlePower"))
    public static func IsOutOfAmmo(npc: ref<ScriptedPuppet>) -> Bool { return GBPAmmo.IsDryNpc(npc); }

    @if(!ModuleExists("GangBattlePower"))
    public static func IsOutOfAmmo(npc: ref<ScriptedPuppet>) -> Bool { return false; }

    @if(ModuleExists("GangBattlePower"))
    public static func InItsFight(npc: ref<ScriptedPuppet>) -> Bool { return GBPInTheFight(npc); }

    @if(!ModuleExists("GangBattlePower"))
    public static func InItsFight(npc: ref<ScriptedPuppet>) -> Bool { return true; }

    // 2026-12-29 (RedFalcon: "she was also kinda just standing in place doing nothing"): out of ammo, and Combat Evolved has
    // him wait for a gun instead of switching him to melee.
    @if(ModuleExists("GangBattlePower"))
    public static func WaitsUnarmed(npc: ref<ScriptedPuppet>) -> Bool {
        let mode: Int32 = GBPEnsureState(npc).GBP_ammoMode;
        return mode != GBPAmmo.ModeMelee() && mode != GBPAmmo.ModePanic();
    }

    @if(!ModuleExists("GangBattlePower"))
    public static func WaitsUnarmed(npc: ref<ScriptedPuppet>) -> Bool { return false; }

    // Its panic because he is alone and out of ammo, not because he is scared.
    @if(ModuleExists("GangBattlePower"))
    public static func PanicsOutOfAmmo(npc: ref<ScriptedPuppet>) -> Bool {
        return GBPAmmo.IsDryNpc(npc) && GBPEnsureState(npc).GBP_ammoMode == GBPAmmo.ModePanic();
    }

    @if(!ModuleExists("GangBattlePower"))
    public static func PanicsOutOfAmmo(npc: ref<ScriptedPuppet>) -> Bool { return false; }

    // Combat Evolved is sending him to a gun on the ground.
    @if(ModuleExists("GangBattlePower"))
    public static func IsGoingForGun(npc: ref<ScriptedPuppet>) -> Bool {
        let scavenge: ref<GBPScavenge> = GBPScavenge.Get(npc.GetGame());
        return IsDefined(scavenge) && scavenge.IsBusy(npc.GetEntityID());
    }

    @if(!ModuleExists("GangBattlePower"))
    public static func IsGoingForGun(npc: ref<ScriptedPuppet>) -> Bool { return false; }

    // Its own search for a gun within reach (GBPAmmo.Decide does the same), which it stops doing once he leaves the Combat
    // state. True = he is on his way to one.
    @if(ModuleExists("GangBattlePower"))
    public static func SendForGun(npc: ref<ScriptedPuppet>) -> Bool {
        let puppet: ref<NPCPuppet> = npc as NPCPuppet;
        let config: ref<GBPConfig> = GBPConfig.Get(npc.GetGame());
        let scavenge: ref<GBPScavenge> = GBPScavenge.Get(npc.GetGame());
        if !IsDefined(puppet) || !IsDefined(config) || !IsDefined(scavenge) || !config.scavengeGuns || !scavenge.Start(puppet, 1) {
            return false;
        }
        GBPEnsureState(puppet).GBP_ammoMode = GBPAmmo.ModeScavenge();
        return true;
    }

    @if(!ModuleExists("GangBattlePower"))
    public static func SendForGun(npc: ref<ScriptedPuppet>) -> Bool { return false; }

    // 2026-12-29 (RedFalcon: "there was a one armed person who didnt run until the others were down"): while his gang still
    // fights, Combat Evolved lets a squad mate radio anyone who isn't fighting back in (GBPPressure.Propagate/Recruit:
    // hostile again, V's position given), our runners too. This keeps them off its list for the next seconds.
    @if(ModuleExists("GangBattlePower"))
    public static func LeaveAlone(npc: ref<ScriptedPuppet>, now: Float) {
        GBPEnsureState(npc).GBP_recruitRetryAt = now + 3.0;
    }

    @if(!ModuleExists("GangBattlePower"))
    public static func LeaveAlone(npc: ref<ScriptedPuppet>, now: Float) {}

    // 2026-12-30: an enemy an unfinished minor activity needs dead or down (GRDetection.ActivityOf). Uses Combat Evolved's own
    // "never panics" switch, and ends a panic that has already started.
    @if(ModuleExists("GangBattlePower"))
    public static func NeverPanic(npc: ref<ScriptedPuppet>) {
        let state: ref<GBPNpcState> = GBPEnsureState(npc);
        state.GBP_unbreakable = true;
        if state.GBP_shouldFlee || state.GBP_gone {
            state.GBP_gone = false;
            GBPEndPanic(npc, GetPlayer(npc.GetGame()));
        }
    }

    @if(!ModuleExists("GangBattlePower"))
    public static func NeverPanic(npc: ref<ScriptedPuppet>) {}

    // 2026-12-29 (RedFalcon: "if they go down at full health they should be treated as knocked out"): Combat Evolved puts
    // someone with crippled limbs straight into the game's "defeated" state, without lethal damage.
    @if(ModuleExists("GangBattlePower"))
    public static func IsCrippledDown(npc: ref<ScriptedPuppet>) -> Bool {
        let puppet: ref<NPCPuppet> = npc as NPCPuppet;
        return IsDefined(puppet) && GBPStateOf(puppet).GBP_incapacitated;
    }

    @if(!ModuleExists("GangBattlePower"))
    public static func IsCrippledDown(npc: ref<ScriptedPuppet>) -> Bool { return false; }
}

// Some mods leave quest NPCs alone at the one moment they decide something, so ours carry the quest mark for that frame
// only. Cleared next frame, not right after wrappedMethod: the other mod's wrap may be outside ours and check later.
public class GRQuestMarkOff extends DelayCallback {
    public let m_npc: wref<NPCPuppet>;

    public func Call() {
        if IsDefined(this.m_npc) {
            this.m_npc.GRSetQuestMark(false);
        }
    }
}

@addMethod(NPCPuppet)
public func GRSetQuestMark(on: Bool) {
    this.MarkAsQuest(on);
}

@addMethod(NPCPuppet)
public func GRQuestMarkOneFrame(why: String) {
    let des: ref<DynamicEntitySystem> = GameInstance.GetDynamicEntitySystem();
    if !IsDefined(des) || !des.IsTagged(this.GetEntityID(), n"GangRetaliation") || this.IsQuest() {
        return;
    }
    this.GRSetQuestMark(true);
    let off: ref<GRQuestMarkOff> = new GRQuestMarkOff();
    off.m_npc = this;
    GameInstance.GetDelaySystem(this.GetGame()).DelayCallbackNextFrame(off);
    GRLog(why + ": marca de mision un instante (" + EntityID.ToDebugString(this.GetEntityID()) + ")");
}

// Night City Remembers' spawn culling (off by default) deletes gang spawns of a gang V has thinned out. It decides inside
// NPCPuppet.OnGameAttached and skips quest NPCs.
@if(ModuleExists("NightCityRemembers"))
@wrapMethod(NPCPuppet)
protected cb func OnGameAttached() -> Bool {
    this.GRQuestMarkOneFrame("NCR");
    return wrappedMethod();
}

@if(ModuleExists("GangBattlePower"))
public func GRHasCombatEvolved() -> Bool { return true; }

@if(!ModuleExists("GangBattlePower"))
public func GRHasCombatEvolved() -> Bool { return false; }

// 2026-12-24 (RedFalcon carried a knocked-out sniper and she vanished): Combat Evolved deletes every Codeware spawn 180 s
// after its death or knockout, even in V's arms. It starts that timer inside OnDeath / OnDefeated and skips quest NPCs.
// Our bodies are left to our own cleanup (GRSpawner.TickLeftovers), which keeps a carried one.
@if(ModuleExists("GangBattlePower"))
@wrapMethod(NPCPuppet)
protected cb func OnDeath(evt: ref<gameDeathEvent>) -> Bool {
    this.GRQuestMarkOneFrame("Combat Evolved (muerte)");
    return wrappedMethod(evt);
}

@if(ModuleExists("GangBattlePower"))
@wrapMethod(ScriptedPuppet)
protected cb func OnDefeated(evt: ref<DefeatedEvent>) -> Bool {
    let npc: ref<NPCPuppet> = this as NPCPuppet;
    if IsDefined(npc) {
        npc.GRQuestMarkOneFrame("Combat Evolved (derribo)");
    }
    return wrappedMethod(evt);
}

// 2026-12-25 (RedFalcon): Combat Evolved's panic (run, or hands up) starts by putting the fighter in the game's Fear state.
// Only passes the id on: this can run on an AI worker thread, so GRDetection's lists are touched from the delay system.
@if(ModuleExists("GangBattlePower"))
@wrapMethod(NPCPuppet)
public final static func ChangeHighLevelState(obj: ref<GameObject>, newState: gamedataNPCHighLevelState) -> Void {
    let npc: ref<NPCPuppet> = obj as NPCPuppet;
    if Equals(newState, gamedataNPCHighLevelState.Fear) && IsDefined(npc) && StrLen(GRDetection.GetGang(npc)) > 0 {
        let player: ref<PlayerPuppet> = GetPlayer(npc.GetGame());
        if IsDefined(player) && Equals(GameObject.GetAttitudeTowards(npc, player), EAIAttitude.AIA_Hostile)
            && (NPCPuppet.IsInCombat(npc) || GRDetection.IsAwareOfPlayer(npc, player)) {
            GRDetectionCall.SendDelayed(npc.GetGame(), GRDetectionCall.Scared(), npc.GetEntityID(), 0.1);
        }
    }
    wrappedMethod(obj, newState);
}
