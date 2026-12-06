module GangRetaliation

// 2026-12-05 hostile-flip diagnostic (RedFalcon, Valentinos stronghold): stronghold guards turn Hostile toward V 1-2 s
// after spawning without detecting V, and our resets to Neutral are undone every ~3 s. For an aggressive NPC, vanilla
// AIActionHelper.TryChangingAttitudeToHostile sets Hostile for the guard's whole attitude group. This wrapper reports
// (GRSpawner.ReportHostileFlip) when it actually turns one of our guards hostile toward V, naming the caller when it is
// one of the two wrapped below; "otro" means some other script caller. If no line ever appears, the flip comes from
// native code. Logging only: every wrapped call runs unchanged.

@wrapMethod(AIActionHelper)
public final static func TryChangingAttitudeToHostile(owner: ref<ScriptedPuppet>, target: ref<GameObject>) -> Bool {
    let wasHostile: Bool = true;
    if IsDefined(owner) && IsDefined(target) && target.IsPlayer() && IsDefined(owner.GetAttitudeAgent()) && IsDefined(target.GetAttitudeAgent()) {
        wasHostile = Equals(owner.GetAttitudeAgent().GetAttitudeTowards(target.GetAttitudeAgent()), EAIAttitude.AIA_Hostile);
    }
    let result: Bool = wrappedMethod(owner, target);
    if result && !wasHostile {
        let spawner: ref<GRSpawner> = GRSpawner.Get(owner.GetGame());
        if IsDefined(spawner) {
            spawner.ReportHostileFlip(owner);
        }
    }
    return result;
}

@wrapMethod(TargetTrackingExtension)
protected cb func OnEnemyThreatDetected(th: ref<EnemyThreatDetected>) -> Bool {
    let thOwner: ref<GameObject> = IsDefined(th) ? th.owner as GameObject : null;
    let spawner: ref<GRSpawner> = IsDefined(thOwner) ? GRSpawner.Get(thOwner.GetGame()) : null;
    if IsDefined(spawner) {
        spawner.SetHostileContext("amenaza del rastreador");
    }
    let result: Bool = wrappedMethod(th);
    if IsDefined(spawner) {
        spawner.SetHostileContext("");
    }
    return result;
}

@wrapMethod(ReactionManagerComponent)
private final func HelpAlly(ally: wref<GameObject>, targetOfAlly: wref<GameObject>, onlyAlertNoThreat: Bool, opt dontTrySquad: Bool) -> Void {
    let spawner: ref<GRSpawner> = GRSpawner.Get(this.GetOwner().GetGame());
    if IsDefined(spawner) {
        spawner.SetHostileContext("ayuda a un aliado");
    }
    wrappedMethod(ally, targetOfAlly, onlyAlertNoThreat, dontTrySquad);
    if IsDefined(spawner) {
        spawner.SetHostileContext("");
    }
}
