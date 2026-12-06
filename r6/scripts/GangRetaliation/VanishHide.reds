module GangRetaliation

// Vanished fleers (2026-12-05, RedFalcon).
//
// A game-spawned fleer that got away is made invisible, walk-through and silent where it stands
// (GRDetection.VanishInPlace). This file holds the parts that live outside Detection.reds:
//   - GRHideEntityParts: the component pass (verified in the CET console first).
//   - The two marker wraps: the overhead arrow (StealthMappinController) and the grey/red minimap dot
//     (MinimapStealthMappinController) are force-hidden for a vanished entity. Both controllers update constantly
//     and are recycled between NPCs, so the owner is looked up again on a new owner or once a second.

// Meshes: chunkMask 0 and a Toggle off/on so the mesh reloads with it (survives LOD swaps). With full, also switch
// off audio (class name has Audio/Sound/Voice/Vo, as tested), senses and scanning.
public func GRHideEntityParts(ent: ref<Entity>, full: Bool) {
    if !IsDefined(ent) {
        return;
    }
    let comps: array<ref<IComponent>> = ent.GetComponents();
    let k: Int32 = 0;
    while k < ArraySize(comps) {
        let c: ref<IComponent> = comps[k];
        if IsDefined(c) {
            let mesh: ref<MeshComponent> = c as MeshComponent;
            let skinned: ref<entSkinnedMeshComponent> = c as entSkinnedMeshComponent;
            let morph: ref<entMorphTargetSkinnedMeshComponent> = c as entMorphTargetSkinnedMeshComponent;
            if IsDefined(mesh) {
                mesh.chunkMask = 0ul;
                c.Toggle(false);
                c.Toggle(true);
            } else if IsDefined(skinned) {
                skinned.chunkMask = 0ul;
                c.Toggle(false);
                c.Toggle(true);
            } else if IsDefined(morph) {
                morph.chunkMask = 0ul;
                c.Toggle(false);
                c.Toggle(true);
            } else if full {
                let cls: String = NameToString(c.GetClassName());
                if StrContains(cls, "Audio") || StrContains(cls, "Sound") || StrContains(cls, "Voice") || StrContains(cls, "Vo")
                    || IsDefined(c as SenseComponent) || IsDefined(c as ScanningComponent)
                    || IsDefined(c as ReactionManagerComponent) {
                    // ReactionManagerComponent: stim reactions and their stock voice lines (2026-12-05).
                    c.Toggle(false);
                }
            }
        }
        k += 1;
    }
}

public func GRIsVanishedEntity(gi: GameInstance, id: EntityID) -> Bool {
    let det: ref<GRDetection> = GRDetection.Get(gi);
    return IsDefined(det) && det.IsVanished(id);
}

// Overhead arrow / detection meter / nameplate.
@addField(StealthMappinController)
private let m_grVanishOwner: EntityID;

@addField(StealthMappinController)
private let m_grVanishCheckedAt: Float;

@addField(StealthMappinController)
private let m_grVanished: Bool;

@addField(StealthMappinController)
private let m_grVanishHid: Bool;

@wrapMethod(StealthMappinController)
protected cb func OnUpdate() -> Bool {
    let result: Bool = wrappedMethod();
    let owner: ref<GameObject> = this.m_ownerObject;
    let vanished: Bool = false;
    if IsDefined(owner) {
        let gi: GameInstance = owner.GetGame();
        let id: EntityID = owner.GetEntityID();
        let now: Float = EngineTime.ToFloat(GameInstance.GetSimTime(gi));
        if !(this.m_grVanishOwner == id) || now - this.m_grVanishCheckedAt >= 1.0 || now < this.m_grVanishCheckedAt {
            this.m_grVanishOwner = id;
            this.m_grVanishCheckedAt = now;
            this.m_grVanished = GRIsVanishedEntity(gi, id);
        }
        vanished = this.m_grVanished;
    }
    let root: ref<inkWidget> = this.GetRootWidget();
    if vanished {
        if IsDefined(root) {
            root.SetVisible(false);
        }
        this.m_grVanishHid = true;
    } else if this.m_grVanishHid {
        // Recycled controller (or the entity is gone): give the marker back.
        if IsDefined(root) {
            root.SetVisible(true);
        }
        this.m_grVanishHid = false;
    }
    return result;
}

// Minimap dot. Vanilla Update ends with SetForceHide(!shouldShowMappin) every pass, so no restore is needed.
@addField(MinimapStealthMappinController)
private let m_grVanishOwner: EntityID;

@addField(MinimapStealthMappinController)
private let m_grVanishCheckedAt: Float;

@addField(MinimapStealthMappinController)
private let m_grVanished: Bool;

@wrapMethod(MinimapStealthMappinController)
protected func Update() {
    wrappedMethod();
    if !IsDefined(this.m_stealthMappin) {
        return;
    }
    let owner: ref<GameObject> = this.m_stealthMappin.GetGameObject();
    if !IsDefined(owner) {
        return;
    }
    let gi: GameInstance = owner.GetGame();
    let id: EntityID = owner.GetEntityID();
    let now: Float = EngineTime.ToFloat(GameInstance.GetSimTime(gi));
    if !(this.m_grVanishOwner == id) || now - this.m_grVanishCheckedAt >= 1.0 || now < this.m_grVanishCheckedAt {
        this.m_grVanishOwner = id;
        this.m_grVanishCheckedAt = now;
        this.m_grVanished = GRIsVanishedEntity(gi, id);
    }
    if this.m_grVanished {
        this.SetForceHide(true);
    }
}

// Crosshair nameplate / health bar (RedFalcon 2026-12-05: "his health bar" came back when looking at him). The game
// reuses one nameplate for whoever is under the crosshair and calls SetVisualData with each new target.
@addField(NameplateVisualsLogicController)
private let m_grVanishHid: Bool;

@wrapMethod(NameplateVisualsLogicController)
public final func SetVisualData(puppet: ref<GameObject>, const incomingData: script_ref<NPCNextToTheCrosshair>, opt isNewNpc: Bool) {
    wrappedMethod(puppet, incomingData, isNewNpc);
    let vanished: Bool = IsDefined(puppet) && GRIsVanishedEntity(puppet.GetGame(), puppet.GetEntityID());
    let root: ref<inkWidget> = this.GetRootWidget();
    if vanished {
        if IsDefined(root) {
            root.SetVisible(false);
        }
        this.m_grVanishHid = true;
    } else if this.m_grVanishHid {
        if IsDefined(root) {
            root.SetVisible(true);
        }
        this.m_grVanishHid = false;
    }
}

// Script-side voice lines (RedFalcon 2026-12-05: "his voice" came back - Cazanu Limb Survival plays crawl pain lines
// through GameObject.PlayVoiceOver every 4-5 s; the native chatter is already cut by the audio components being off).
// Hooking the vanilla call keeps this independent of that mod being installed.
@wrapMethod(GameObject)
public final static func PlayVoiceOver(self: ref<GameObject>, voName: CName, debugInitialContext: CName, opt delay: Float, opt answeringEntityID: EntityID, opt canPlayInVehicle: Bool) -> DelayID {
    if IsDefined(self) && GRIsVanishedEntity(self.GetGame(), self.GetEntityID()) {
        let none: DelayID;
        return none;
    }
    return wrappedMethod(self, voName, debugInitialContext, delay, answeringEntityID, canPlayInVehicle);
}
