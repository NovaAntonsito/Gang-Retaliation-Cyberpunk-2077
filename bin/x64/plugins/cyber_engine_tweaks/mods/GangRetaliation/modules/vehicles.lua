local generic = {
    "Vehicle.v_standard2_archer_hella",
    "Vehicle.v_standard25_villefort_columbus",
}

local Vehicles = {
    Maelstrom = {
        "Vehicle.v_standard2_chevalier_thrax_maelstrom",
        "Vehicle.v_standard2_thorton_galena_maelstrom",
    },
    TygerClaws = {
        "Vehicle.v_sport1_quadra_turbo_tyger_claw",
        "Vehicle.v_sport2_mizutani_shion_tyger",
        "Vehicle.v_standard25_villefort_columbus_tyger",
        "Vehicle.v_standard2_archer_quartz_tyger",
    },
    Valentinos = {
        "Vehicle.v_sport2_villefort_alvarado_valentinos",
        "Vehicle.v_standard2_chevalier_thrax_valentino",
        "Vehicle.v_standard2_thorton_colby_valentinos",
        "Vehicle.v_standard3_thorton_mackinaw_valentinos",
    },
    Barghest = {
        "Vehicle.v_standard2_archer_hella_kurtz",
        "Vehicle.v_standard3_mahir_supron_kurtz",
        "Vehicle.v_standard25_thorton_colby_pickup_kurtz",
        "Vehicle.v_utility4_kaukaz_zeya_kurtz",
    },
    Wraiths = {
        "Vehicle.v_sport2_mizutani_shion_nomad_wraith",
        "Vehicle.v_sport2_quadra_type66_nomad_wraith",
        "Vehicle.v_standard25_thorton_colby_nomad_wraith",
        "Vehicle.v_standard2_archer_quartz_nomad_wraith",
        "Vehicle.v_standard2_thorton_galena_nomad_wraith",
    },
    VoodooBoys = {
        "Vehicle.v_standard25_mahir_voodoo_boys",
        "Vehicle.v_standard2_thorton_galena_voodoo_boys",
    },
    Scavengers = {
        "Vehicle.v_standard25_villefort_columbus_scavengers",
        "Vehicle.v_standard2_archer_hella_scavengers",
        "Vehicle.v_standard2_chevalier_thrax_scavengers",
        "Vehicle.v_standard2_thorton_colby_scavengers",
    },
    -- 2026-12-22 (RedFalcon): the game has no Animals car, so plain ones, the Mackinaw pickup included.
    Animals = {
        "Vehicle.v_standard2_archer_hella",
        "Vehicle.v_standard25_villefort_columbus",
        "Vehicle.v_standard3_thorton_mackinaw",
    },
    -- 2026-12-22 (RedFalcon: gang-branded vehicles wherever possible).
    SixthStreet = {
        "Vehicle.v_standard2_archer_hella_sixth_street",
        "Vehicle.v_standard2_chevalier_thrax_sixth_street",
        "Vehicle.v_standard25_villefort_columbus_sixth_street",
        "Vehicle.v_standard3_thorton_mackinaw_sixth_street",
    },
}

Vehicles.chancePercent = 20
-- Moving traffic within this many metres of V (on foot) forces a car ambush (2026-12-05).
Vehicles.roadRadius = 30.0

-- 2026-12-14 (RedFalcon): Badlands Militech raids, the gang's cars (record, AMM appearance). Seat-tested 4-seaters.
Vehicles.raid = {
    Wraiths = { "Vehicle.v_standard2_thorton_galena", "thorton_galena__basic_q000_galena_bobas" },
    TygerClaws = { "Vehicle.v_sport1_herrera_outlaw", "herrera_outlaw__basic_premium_07" },
}

-- "record|appearance,...": every car a convoy side may take, each model twice (two of the same can come), shuffled;
-- Spawner.reds (ConvoyFitPick) takes the 1-2 that seat the crew best. 2026-12-15 (RedFalcon: "wraiths and tyger claws
-- could use their two seaters also for raids 5 or under"): the raid pick joins the gang's own cars instead of
-- replacing them.
function Vehicles.raidCars(gang)
    local cars = {}
    local r = Vehicles.raid[gang]
    if r then
        local one = r[1] .. "|" .. r[2]
        table.insert(cars, one)
        table.insert(cars, one)
    end
    for _, rec in ipairs(Vehicles[gang] or generic) do
        table.insert(cars, rec .. "|")
        table.insert(cars, rec .. "|")
    end
    for i = #cars, 2, -1 do
        local j = math.random(i)
        cars[i], cars[j] = cars[j], cars[i]
    end
    return table.concat(cars, ",")
end

function Vehicles.pick(gang)
    local list = Vehicles[gang] or generic
    return list[math.random(#list)]
end

return Vehicles
