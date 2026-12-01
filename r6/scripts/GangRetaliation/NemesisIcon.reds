module GangRetaliation

// Rank icon over a Nemesis's head (2026-12-01, RedFalcon).
//
// Piggybacks on the game's own overhead NPC marker instead of registering a mappin of our own. Every NPC the
// game spawns gets a StealthMappinController (detection meter / nameplate). Its m_levelIcon image is the
// native elite skull: vanilla OnUpdate shows it only for Elite/MaxTac rarity and hides it while the detection
// meter or a status-effect icon is up (cyberpunk/UI/mappins/stealthMappins.swift). The marker exists from the
// moment the NPC spawns, so this works for Nemeses that spawn right next to V, which our registered skull
// mappin (the old Spawner.reds TickMappins, removed 2026-12-01) never managed.
//
// Icons per rank (picked by RedFalcon from Other/icon_sheets/):
//   soldier    mappin_icons.inkatlas    "smugglers"
//   lieutenant atlas_nameplate.inkatlas "icon_officer" (chevrons)
//   boss       mappin_icons.inkatlas    "outpost" (three skulls)
// Native look (restored for every non-Nemesis): atlas_nameplate.inkatlas "threat_level_4", 32x32, fit to content.
//
// The game recycles these marker controllers between NPCs, so the icon is put back to the native skull whenever
// the owner isn't a living Nemesis - otherwise an ordinary elite could inherit a Nemesis icon.

@addField(StealthMappinController)
private let m_grOwner: EntityID;

@addField(StealthMappinController)
private let m_grRank: Int32;

@addField(StealthMappinController)
private let m_grCheckedAt: Float;

// Rank whose icon is currently applied to m_levelIcon (0 = native skull, untouched).
@addField(StealthMappinController)
private let m_grApplied: Int32;

@wrapMethod(StealthMappinController)
protected cb func OnUpdate() -> Bool {
    let result: Bool = wrappedMethod();
    this.GRUpdateNemesisIcon();
    return result;
}

@addMethod(StealthMappinController)
private func GRUpdateNemesisIcon() {
    let owner: ref<GameObject> = this.m_ownerObject;
    if !IsDefined(owner) {
        this.GRApplyNemesisIcon(0);
        return;
    }
    let gi: GameInstance = owner.GetGame();
    let id: EntityID = owner.GetEntityID();
    let now: Float = EngineTime.ToFloat(GameInstance.GetSimTime(gi));
    // OnUpdate runs constantly for every NPC on screen: only look the owner up again when the controller got a
    // new owner, or once a second (a Nemesis can die, and its id is zeroed on death).
    if !(this.m_grOwner == id) || now - this.m_grCheckedAt >= 1.0 || now < this.m_grCheckedAt {
        this.m_grOwner = id;
        this.m_grCheckedAt = now;
        this.m_grRank = GRNemesisIconRank(gi, id);
    }
    this.GRApplyNemesisIcon(this.m_grRank);
    if this.m_grRank > 0 && !this.ShouldDisableMappin() {
        // Same rule vanilla uses for the elite skull: hidden while the detection meter or a status icon shows.
        inkWidgetRef.SetVisible(this.m_levelIcon, !this.m_statusEffectShowing && !this.m_detectionVisible);
    }
}

@addMethod(StealthMappinController)
private func GRApplyNemesisIcon(rank: Int32) {
    if rank == this.m_grApplied {
        return;
    }
    let image: ref<inkImage> = inkWidgetRef.Get(this.m_levelIcon) as inkImage;
    if !IsDefined(image) {
        return;
    }
    if rank == 3 {
        image.SetAtlasResource(r"base\\gameplay\\gui\\common\\icons\\mappin_icons.inkatlas");
        image.SetTexturePart(n"outpost");
        image.SetFitToContent(false);
        image.SetSize(new Vector2(36.0, 36.0));
    } else if rank == 2 {
        image.SetAtlasResource(r"base\\gameplay\\gui\\common\\icons\\atlas_nameplate.inkatlas");
        image.SetTexturePart(n"icon_officer");
        image.SetFitToContent(false);
        image.SetSize(new Vector2(26.0, 40.0));
    } else if rank == 1 {
        image.SetAtlasResource(r"base\\gameplay\\gui\\common\\icons\\mappin_icons.inkatlas");
        image.SetTexturePart(n"smugglers");
        image.SetFitToContent(false);
        image.SetSize(new Vector2(36.0, 36.0));
    } else {
        // Back to the native elite skull exactly as stealth_default_mappin.inkwidget defines it. Visibility is left
        // to vanilla's own rarity rule, which already ran this frame.
        image.SetAtlasResource(r"base\\gameplay\\gui\\common\\icons\\atlas_nameplate.inkatlas");
        image.SetTexturePart(n"threat_level_4");
        image.SetSize(new Vector2(32.0, 32.0));
        image.SetFitToContent(true);
        if this.m_grApplied > 0 {
            let npcRarity: gamedataNPCRarity = gamedataNPCRarity.Normal;
            let puppet: ref<ScriptedPuppet> = this.m_ownerObject as ScriptedPuppet;
            if IsDefined(puppet) {
                npcRarity = puppet.GetNPCRarity();
            }
            let elite: Bool = Equals(npcRarity, gamedataNPCRarity.Elite) || Equals(npcRarity, gamedataNPCRarity.MaxTac);
            inkWidgetRef.SetVisible(this.m_levelIcon, elite && !this.m_statusEffectShowing && !this.m_detectionVisible);
        }
    }
    this.m_grApplied = rank;
}

// 0 = not a living Nemesis (or the mod is off); otherwise 1 soldier, 2 lieutenant, 3 boss.
public func GRNemesisIconRank(gi: GameInstance, id: EntityID) -> Int32 {
    let settings: ref<GRSettings> = GRSettings.Get(gi);
    if IsDefined(settings) && !settings.enabled {
        return 0;
    }
    let spawner: ref<GRSpawner> = GRSpawner.Get(gi);
    if !IsDefined(spawner) || spawner.GetNemesisId(id) <= 0 {
        return 0;
    }
    let rank: Int32 = spawner.GetNemesisRank(id);
    if rank < 1 {
        return 1;
    }
    return rank > 3 ? 3 : rank;
}
