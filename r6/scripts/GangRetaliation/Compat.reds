// Compatibility with other mods' treatment of GR's own spawns (DynamicEntitySystem tag "GangRetaliation").
module GangRetaliation

@if(ModuleExists("StreetSense"))
import StreetSense.*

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
}

// Night City Remembers' spawn culling (off by default) deletes gang spawns of a gang V has thinned out. It decides inside
// NPCPuppet.OnGameAttached and skips quest NPCs, so ours carry the quest mark for that one frame only.
@if(ModuleExists("NightCityRemembers"))
public class GRQuestMarkOff extends DelayCallback {
    public let m_npc: wref<NPCPuppet>;

    public func Call() {
        if IsDefined(this.m_npc) {
            this.m_npc.GRSetQuestMark(false);
        }
    }
}

@if(ModuleExists("NightCityRemembers"))
@addMethod(NPCPuppet)
public func GRSetQuestMark(on: Bool) {
    this.MarkAsQuest(on);
}

@if(ModuleExists("NightCityRemembers"))
@wrapMethod(NPCPuppet)
protected cb func OnGameAttached() -> Bool {
    let des: ref<DynamicEntitySystem> = GameInstance.GetDynamicEntitySystem();
    if IsDefined(des) && des.IsTagged(this.GetEntityID(), n"GangRetaliation") && !this.IsQuest() {
        this.GRSetQuestMark(true);
        // Next frame, not right after wrappedMethod: NCR's wrap may be outside this one and check after it returns.
        let off: ref<GRQuestMarkOff> = new GRQuestMarkOff();
        off.m_npc = this;
        GameInstance.GetDelaySystem(this.GetGame()).DelayCallbackNextFrame(off);
        GRLog("NCR: marca de mision un instante (" + EntityID.ToDebugString(this.GetEntityID()) + ")");
    }
    return wrappedMethod();
}
