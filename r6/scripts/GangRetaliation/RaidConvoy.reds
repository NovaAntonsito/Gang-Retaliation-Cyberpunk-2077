module GangRetaliation

// 2026-12-14 (RedFalcon): Badlands raids come from Militech, and both sides arrive by car, "as if it were a chase":
// the gang's cars drive in toward V with the Militech SUVs behind them in pursuit; every car's crew bails out near V
// and the fight becomes a normal raid (TickRaid). Agreed: Militech = 2 + rank troopers (like NCPD), one SUV for 3-4,
// two for 5; the gang rides as many cars as it needs, up to two (Wraiths: Galena in the "Rattler" paint, Tyger Claws:
// Outlaw in green, other gangs: their usual cars, picked in init.lua); whoever doesn't fit gets out on foot beside a
// car when it stops. Seat counts are hand-checked in game (GRConvoySeats), the game data is wrong on some cars.
// Fields are declared in GRSpawner (Spawner.reds): @addField here broke the compiler (constant pool error).
// Kept apart from the single-car ambush/chase code (m_vehicleID / TickVehicle) so neither can break the other.


// Seats per car record, checked in game 2026-12-14 (CET spawn + AIMountCommand per seat). Order = fill order is decided
// by the caller; this is just which seats exist. Unknown records: the two front seats (most gang cars are 2-seaters).
public func GRHasSeat(seats: array<CName>, seat: CName) -> Bool {
    for s in seats {
        if Equals(s, seat) {
            return true;
        }
    }
    return false;
}

public func GRConvoySeats(record: String) -> array<CName> {
    let four: array<CName> = [n"seat_front_left", n"seat_front_right", n"seat_back_left", n"seat_back_right"];
    if Equals(record, "Vehicle.v_standard3_thorton_mackinaw_nomad") {
        return [n"seat_front_left", n"seat_front_right", n"seat_back_left"];
    }
    if Equals(record, "Vehicle.v_sport1_herrera_outlaw") || Equals(record, "Vehicle.v_standard2_thorton_galena")
        || Equals(record, "Vehicle.v_standard2_archer_hella") || Equals(record, "Vehicle.kurtz_mahir_supron_heat_3")
        || StrBeginsWith(record, "Vehicle.v_standard3_chevalier_emperor_militech") {
        // Militech Emperor SUVs: 4 by the game data, not seat-tested.
        return four;
    }
    return [n"seat_front_left", n"seat_front_right"];
}

// The convoy methods live in GRSpawner (Spawner.reds, end of the class): @addMethod on our own class doesn't resolve.

// Hides an entity for V: every mesh gets chunkMask 0 then a Toggle off/on reload (plain Toggle(false) is undone by LOD
// swaps); with `full`, audio, senses and scanning components are switched off too. Recipe verified in CET 2026-12-05
// (memory: reference-hide-native-npc); from the removed VanishHide.reds (GR commit c5bcefb). Used for the convoy marker.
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
                    || IsDefined(c as SenseComponent) || IsDefined(c as ScanningComponent) {
                    c.Toggle(false);
                }
            }
        }
        k += 1;
    }
}
