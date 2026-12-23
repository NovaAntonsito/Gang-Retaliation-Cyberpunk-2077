module GangRetaliation

// 2026-12-14 (RedFalcon): Badlands raids come from Militech, and both sides arrive by car, "as if it were a chase":
// the gang's cars drive in toward V with the Militech SUVs behind them in pursuit; every car's crew bails out near V
// and the fight becomes a normal raid (TickRaid). Agreed: Militech = 2 + rank troopers (like NCPD), one SUV for 3-4,
// two for 5; the gang rides as many cars as it needs, up to two (Wraiths: Galena in the "Rattler" paint, Tyger Claws:
// Outlaw in green, other gangs: their usual cars, picked in init.lua); whoever doesn't fit gets out on foot beside a
// car when it stops. Seat counts (GRConvoySeats): the record's seat set, overridden by in-game seat tests where wrong.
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
    // In-game seat tests beat the game data, which is wrong on some cars (NOTES: seat test). 2026-12-15 GRS seat test
    // of every gang car: the game data was right on 25 of 27; the two wrong ones are below (Scav Columbus, and the
    // Valentino Mackinaw seats 4, so only the Nomad "Saguaro" keeps the 2026-12-14 result of 3).
    if Equals(record, "Vehicle.v_standard3_thorton_mackinaw_nomad") {
        return [n"seat_front_left", n"seat_front_right", n"seat_back_left"];
    }
    // Supron: kurtz_mahir_supron_heat_3 seated all 4 though the data lists 2; same body for every Supron.
    // Outlaw, plain Galena, plain Hella, Scavenger Columbus (data says 2): seat-tested 4.
    if StrBeginsWith(record, "Vehicle.v_standard3_mahir_supron") || Equals(record, "Vehicle.kurtz_mahir_supron_heat_3")
        || Equals(record, "Vehicle.v_sport1_herrera_outlaw") || Equals(record, "Vehicle.v_standard2_thorton_galena")
        // 2026-12-22 seat test (RedFalcon): the plain Mackinaw seated 4.
        || Equals(record, "Vehicle.v_standard3_thorton_mackinaw")
        || Equals(record, "Vehicle.v_standard2_archer_hella") || Equals(record, "Vehicle.v_standard25_villefort_columbus_scavengers")
        // 2026-12-15 CET seat test (RedFalcon: "the vehicle has 4 doors and seats"): the plain Militech Hellhound seated
        // all 4 (passenger-side check) though the data lists 2; same body for the _player / _police versions.
        || StrBeginsWith(record, "Vehicle.v_standard3_militech_hellhound") {
        return four;
    }
    // 2026-12-15 (RedFalcon, after the gang vehicle CSV export): every other car takes the record's own seat set,
    // the same data as the export's seats column, read live so new cars need no table entry. Replaces the by-sight
    // family rule (Columbus / Colby / Alvarado / Wraith Galena list 2, not 4). Militech Emperors list 4.
    let out: array<CName>;
    let rec: ref<Vehicle_Record> = TweakDBInterface.GetVehicleRecord(TDBID.Create(record));
    if IsDefined(rec) {
        let pkg: wref<VehicleDataPackage_Record> = rec.VehDataPackage();
        if IsDefined(pkg) {
            let seatSet: wref<VehicleSeatSet_Record> = pkg.VehSeatSet();
            if IsDefined(seatSet) {
                let seats: array<wref<VehicleSeat_Record>>;
                seatSet.VehSeats(seats);
                for seat in seats {
                    if IsDefined(seat) && NotEquals(seat.SeatName(), n"") && !GRHasSeat(out, seat.SeatName()) {
                        ArrayPush(out, seat.SeatName());
                    }
                }
            }
        }
    }
    if ArraySize(out) > 0 {
        return out;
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
