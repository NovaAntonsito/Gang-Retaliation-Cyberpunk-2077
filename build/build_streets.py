"""Generates r6/scripts/GangRetaliation/StreetData.reds: the vanilla street gang groups GR can hand to another gang,
the GR fighters that can stand in them and the vehicles that can be parked there.

Sources: Other/gang_communities/gang_communities.json (groups, read from the game's own sectors and quest phases) and
modules/rosterdata.lua (fighters + soldier looks). Add a district to DISTRICTS to include its groups.
Usage: python build/build_streets.py
"""
import json
import re
from pathlib import Path

import lupa

MOD = Path(__file__).resolve().parent.parent
SRC = MOD.parent.parent / "Other" / "gang_communities" / "gang_communities.json"
ROSTER = MOD / "bin/x64/plugins/cyber_engine_tweaks/mods/GangRetaliation/modules/rosterdata.lua"
OUT = MOD / "r6/scripts/GangRetaliation/StreetData.reds"

# name in the json -> GRTerritory district key. Left out: Downtown + Corporate Plaza (neutral, nobody holds them).
# Dogtown itself comes from dogtown.json (below).
DISTRICTS = {"Little China": "LittleChina", "Arasaka Waterfront": "ArasakaWaterfront", "Northside": "Northside",
             "Kabuki": "Kabuki", "Japantown": "JapanTown", "North Oak": "NorthOaks", "The Glen": "Glen",
             "Vista del Rey": "VistaDelRey", "Wellsprings": "Wellsprings", "Arroyo": "Arroyo",
             "Rancho Coronado": "RanchoCoronado", "Coast View": "Coastview", "West Wind Estate": "WestWindEstate",
             "Red Peaks": "Badlands_RedPeaks", "Rocky Ridge": "Badlands_RockyRidge",
             "Sierra Sonora": "Badlands_SierraSonora", "Biotechnica Flats": "Badlands_BiotechnicaFlats",
             "Jackson Plains": "Badlands_JacksonPlains",
             "Dogtown": "WestWindEstate"}       # two West Wind Estate groups right at the wall
GANGS = {"Maelstrom": "Maelstrom", "Tyger": "TygerClaws", "Valentinos": "Valentinos", "Sixth": "SixthStreet",
         "Animals": "Animals", "Scav": "Scavengers", "Voodoo": "VoodooBoys", "Wraiths": "Wraiths",
         "Barghest": "Barghest"}
SKIP = ("netrunner", "techie", "sniper", "heavyranged")     # too much for people hanging out on a corner

data = json.loads(SRC.read_text(encoding="utf-8"))
# ref -> the facts the vanilla event waits for before the group can ever spawn (gang_communities/scripts/street_locks.py).
# Only "has been done" facts lock a group; "not right now" ones (== 0) come and go.
LOCKS = json.loads((SRC.parent / "street_locks.json").read_text(encoding="utf-8"))
ENTRIES = dict(json.loads((SRC.parent / "street_entries.json").read_text(encoding="utf-8")))
NOT_A_LOCK = {"kabuki_content_tr_inside"}       # on while V is inside Kabuki, off outside
# Groups that use one and the same template in the game's data: changing one changes all of them (shared_templates.py).
SHARED = {i: n for n, ids in enumerate(json.loads((SRC.parent / "shared_templates.json").read_text(encoding="utf-8")), 1) for i in ids}
rows_, left = [], []
for g in (data.values() if isinstance(data, dict) else data):
    if not g.get("street") or g["district"] not in DISTRICTS or g["gang"] not in GANGS:
        continue
    assert g.get("ref") and g.get("xyz") and "|" not in g["ref"], g
    x, y, _ = g["xyz"]
    # The game's own id of the community, not its path: some paths are aliases ("#name") only the game can resolve.
    n = int(g["id"])        # written as billions: 15.701544180.198480886
    name = re.sub(r"_?prefab\w{7}", "", "/".join(g["ref"].split("/")[-3:]))
    if LOCKS[g["ref"]] is None:     # the game's quest files only ever switch it off: it never appears
        left.append(("never appears", g["ref"]))
        continue
    odd = [e[1] for e in ENTRIES[g["id"]] if "drone" in e[1] or "colby_pickup" in e[1]]
    if odd:                         # flies, or belongs to a quest car: stays vanilla
        left.append((odd[0], g["ref"]))
        continue
    locks = [f"{f}:{v + 1 if op == 'Greater' else v}" for f, op, v in LOCKS[g["ref"]]
             if (op in ("Greater", "GreaterOrEqual") or (op == "Equal" and v > 0)) and f not in NOT_A_LOCK]
    rows_.append((DISTRICTS[g["district"]], GANGS[g["gang"]], x, y, n, name, SHARED.get(g["id"], 0), locks))
# Dogtown (Phantom Liberty), sorted by hand-checked rules in scripts/dogtown: the corner groups follow the territory
# (RedFalcon, 2026-12-22); the Scavenger / scrapper ones are listed so they count, and always stay. Military positions,
# quest, chat and crowd groups are left out. None of them share a template.
DOGTOWN = json.loads((SRC.parent / "dogtown.json").read_text(encoding="utf-8"))
DOGTOWN_GANGS = {"Barghest": "Barghest", "VoodooBoys": "VoodooBoys", "Maelstrom": "Maelstrom",
                 "Scavengers": "Scavengers", "Scrappers": "Scavengers"}
NO_AREA = {"#cz_ctz_militia_05_com": (-2037.0, -2575.0)}    # no area of its own: where its spots are
# Groups the story takes away again (scripts/dogtown/leaves.py): a negative minimum = only while the fact is below it,
# "~" = or the one before. The Voodoo Boys leave once q303 starts; these patrols leave after q304 and only come back if
# Run This Town ends with Bennett in charge (one also with Jago).
Q304 = ["q304_done:-1", "~mq304_bennett_boss:1"]
LEAVES = {"#cz_ud_vdb_before_q303_com_001": ["q303_active:-1", "q303_done:-1"],
          "#cz_ud_vdb_before_q303_com_002": ["q303_active:-1", "q303_done:-1"],
          "#cz_ctz_militia_05_com": Q304, "#cz_mav_kurt_patrol_02_com": Q304, "#cz_mav_kurt_patrol_10_com": Q304,
          "#cz_mav_kurt_patrol_13_com": Q304, "#cz_mav_kurt_patrol_14_com": Q304 + ["~mq304_jago_boss:1"]}
assert set(LEAVES) <= {g["name"] for g in DOGTOWN if g["kind"] == "corner"}
for g in (DOGTOWN.values() if isinstance(DOGTOWN, dict) else DOGTOWN):
    if g["kind"] not in ("corner", "scav"):
        continue
    x, y = g["pos"][0][:2] if g["pos"] else NO_AREA[g["name"]]
    assert g["id"] not in SHARED and (g["kind"] == "corner") == (g["gang"] in ("Barghest", "VoodooBoys", "Maelstrom")), g
    locks = [f"{f}:{v + 1 if op == 'Greater' else v}" for f, op, v in g["locks"]
             if op in ("Greater", "GreaterOrEqual") or (op == "Equal" and v > 0)]
    locks += LEAVES.get(g["name"], [])
    rows_.append(("Dogtown_Worldmap_Sub", DOGTOWN_GANGS[g["gang"]], x, y, int(g["id"]), g["name"].lstrip("#"), 0, locks))
assert len({q[4] for q in rows_}) == len(rows_)
units = {}
for row in rows_:
    if row[6]:
        units.setdefault(row[6], []).append(row)
groups = []
for d, gang, x, y, n, name, unit, locks in rows_:
    owner = d
    if unit and len(units[unit]) > 1:
        assert {q[1] for q in units[unit]} == {gang}, units[unit]
        count = [q[0] for q in units[unit]]
        owner = max(sorted(set(count)), key=count.count)    # a set across districts follows the one with most of it
    else:
        unit = 0
    groups.append(f'{d}|{gang}|{float(x):.1f}|{float(y):.1f}|{n // 10**18}.{n // 10**9 % 10**9}.{n % 10**9}|{name}|{unit}|{owner}|{",".join(locks)}')
groups.sort()
assert len(groups) == len(set(groups))
for why, ref in left:
    print("left out:", why, ref[-90:])
print(sum(len(v) > 1 for v in units.values()), "shared sets,", sum(len(v) for v in units.values() if len(v) > 1), "groups in them")
for key in dict.fromkeys([*DISTRICTS.values(), "Dogtown_Worldmap_Sub"]):
    print(key, sum(x.startswith(key + "|") for x in groups), "groups", sum(x.startswith(key + "|") and x[-1] != "|" for x in groups), "locked by facts")

roster = lupa.LuaRuntime(unpack_returned_tuples=True).execute(ROSTER.read_text(encoding="utf-8"))
fighters = []
for gang in GANGS.values():
    looks = {}
    for app, look in roster["looks"][gang].items():
        if look["promo"] == 1:
            for i in look["fighters"].values():
                looks.setdefault(i, []).append(app)
    bodies = set()
    for i, f in roster["fighters"][gang].items():
        if i not in looks or any(s in f["id"] for s in SKIP):
            continue
        kind = "m" if f["type"] == "melee" else "r"
        bodies.add(f["body"])
        fighters.append(f'{gang}|{f["body"]}|{kind}|{f["id"].replace("%s", "n")}|{",".join(sorted(looks[i]))}')
    assert bodies, gang
    print(gang, sorted(bodies))


# Gang-branded vehicles (RedFalcon, 2026-12-22: branded wherever the game has one). model -> (token, normal record).
# Each model has a scenery (cs_savable_), a hackable (hackable_) and a normal (v_) record sharing the same looks; the
# gang's own version of a record is used when there is one.
MODELS = {
    "thrax": ("chevalier_thrax", "v_standard2_chevalier_thrax"),
    "galena": ("thorton_galena", "v_standard2_thorton_galena"),
    "quartz": ("archer_quartz", "v_standard2_archer_quartz"),
    "shion": ("mizutani_shion", "v_sport2_mizutani_shion"),
    "turbo": ("quadra_turbo", "v_sport1_quadra_turbo"),
    "columbus": ("villefort_columbus", "v_standard25_villefort_columbus"),
    "hella": ("archer_hella", "v_standard2_archer_hella"),
    "mackinaw": ("thorton_mackinaw", "v_standard3_thorton_mackinaw"),
    "alvarado": ("villefort_alvarado", "v_sport2_villefort_alvarado"),
    "colby": ("thorton_colby", "v_standard2_thorton_colby"),
    "supron": ("mahir", "v_standard25_mahir"),
    "kusanagi": ("yaiba_kusanagi", "v_sportbike1_yaiba_kusanagi"),
    "arch": ("arch", "v_sportbike2_arch"),
    "apollo": ("brennan_apollo", "v_sportbike3_brennan_apollo"),
}
TWICE = {("Animals", "mackinaw")}     # listed twice = about half of the gang's cars (RedFalcon, 2026-12-22)
SUFFIX = {"Maelstrom": ["_maelstrom"], "TygerClaws": ["_tyger", "_tyger_claw"], "Valentinos": ["_valentino", "_valentinos"],
          "SixthStreet": ["_sixth_street"], "VoodooBoys": ["_voodoo_boys"], "Animals": ["_animal"]}
PLAIN_BIKES = {"kusanagi": "yaiba_kusanagi_basic_suburban_0[1-5]", "arch": "arch_nemesis_basic_sport_(blue_01|white_01|black_02)"}
PLAIN_APOLLO = "brennan_apollo_basic_(adventure_01|brennan_apollo_v[23]).*"
ANY_BIKE = {"kusanagi": "yaiba_kusanagi_basic_(suburban_0[1-5]|asm_r250_(naked|regular))",   # no player, quest or gang looks
            "arch": "arch_nemesis_basic_(sport|standard)_.*", "apollo": PLAIN_APOLLO}
PLAIN_CARS = {"mackinaw": "thorton_mackinaw__basic_poor_1_7", "galena": "thorton_galena__basic_poor_0[57]",
              "columbus": "villefort_columbus__basic_poor_0[123]"}
CARS = {
    "Maelstrom": {"thrax": ".*maelstrom.*", "galena": ".*maelstrom.*"},
    "TygerClaws": {m: ".*tygerclaws.*" for m in ("quartz", "shion", "turbo", "columbus")},
    "Valentinos": {m: ".*valentino.*" for m in ("thrax", "alvarado", "colby", "mackinaw")},
    "SixthStreet": {m: ".*(6th|sixth).*" for m in ("hella", "thrax", "columbus", "mackinaw")},
    "VoodooBoys": {"galena": ".*voodoo.*", "supron": ".*tap_tap.*"},
    "Animals": PLAIN_CARS,          # the game has no Animals car
    "Scavengers": PLAIN_CARS,       # their own paint is Phantom Liberty only, normal record only (EXTRA)
}
BIKES = {"TygerClaws": {"kusanagi": ".*tyger.*", "arch": ".*tygerclaws.*"}, "Animals": {"kusanagi": ".*animals.*"},
         "Wraiths": {"apollo": PLAIN_APOLLO}, "Scavengers": ANY_BIKE}     # RedFalcon, 2026-12-22
NO_MISSILES = "(?!.*missiles)"
EXTRA = {   # gang -> [(car/bike, kind, record, look pattern)]: models outside the naming scheme
    "Scavengers": [("car", "v", "v_standard2_chevalier_thrax_scavengers", ".*scavenger.*"),
                   ("car", "v", "v_standard2_archer_hella_scavengers", ".*scavenger.*"),
                   ("car", "v", "v_standard2_thorton_colby_scavengers", ".*scavenger.*")],
    "Wraiths": [("car", "s", "cs_savable_thorton_galena_nomad", NO_MISSILES + ".*wraiths.*"),
                ("car", "s", "cs_savable_quadra_type66_nomad", NO_MISSILES + ".*wraiths.*"),
                ("car", "s", "cs_savable_thorton_colby_nomad", NO_MISSILES + ".*wraiths.*"),
                ("car", "h", "hackable_thorton_galena_nomad", NO_MISSILES + ".*wraiths.*"),
                ("car", "h", "hackable_quadra_type66_nomad", NO_MISSILES + ".*wraiths.*"),
                ("car", "h", "hackable_mizutani_shion_nomad_wraith", NO_MISSILES + ".*wraiths.*"),
                ("car", "v", "v_standard2_thorton_galena_nomad_wraith", NO_MISSILES + ".*wraiths.*"),
                ("car", "v", "v_sport2_quadra_type66_nomad_wraith", NO_MISSILES + ".*wraiths.*"),
                ("car", "v", "v_sport2_mizutani_shion_nomad_wraith", NO_MISSILES + ".*wraiths.*"),
                ("car", "v", "v_standard2_archer_quartz_nomad_wraith", NO_MISSILES + ".*wraiths.*")],
    "Barghest": [("car", "s", "cs_savable_archer_hella_kurtz", ".*kurtz_[123]$"),
                 ("car", "s", "cs_savable_mahir_supron_kurtz", ".*basic_kurtz_01$"),
                 ("car", "h", "ep1_hackable_archer_hella_kurtz", ".*kurtz_[123]$"),
                 ("car", "h", "ep1_hackable_mahir_supron_kurtz", ".*basic_kurtz_01$"),
                 ("car", "v", "v_standard2_archer_hella_kurtz", ".*kurtz_[123]$"),
                 ("car", "v", "v_standard3_mahir_supron_kurtz", ".*basic_kurtz_01$"),
                 ("bike", "s", "v_sportbike3_brennan_apollo_kurtz", ".*kurtz_01$"),
                 ("bike", "h", "v_sportbike3_brennan_apollo_kurtz", ".*kurtz_01$"),
                 ("bike", "v", "v_sportbike3_brennan_apollo_kurtz", ".*kurtz_01$")],
}
RECORDS = json.loads((SRC.parent / "vehicle_records.json").read_text(encoding="utf-8"))
vehicles = []


def add_vehicle(gang, shape, kind, record, pattern):
    looks = [x for x in RECORDS["Vehicle." + record] if re.fullmatch(pattern, x)]
    assert looks, (gang, record, pattern)
    vehicles.append(f"{gang}|{shape}|{kind}|{record}|{','.join(looks)}")


for gang in GANGS.values():
    plain = {} if gang == "Barghest" else PLAIN_BIKES
    for shape, table in (("car", CARS.get(gang, {})), ("bike", BIKES.get(gang, plain))):
        for model, pattern in table.items():
            token, normal = MODELS[model]
            for kind, base in (("s", "cs_savable_" + token), ("h", "hackable_" + token), ("v", normal)):
                own = [base + x for x in SUFFIX.get(gang, []) if "Vehicle." + base + x in RECORDS]
                for _ in range(2 if (gang, model) in TWICE else 1):
                    add_vehicle(gang, shape, kind, own[0] if own else base, pattern)
    for row in EXTRA.get(gang, []):
        add_vehicle(gang, *row)
for gang in GANGS.values():     # every gang can fill every kind of spot
    for shape in ("car", "bike"):
        for kind in "shv":
            assert any(v.startswith(f"{gang}|{shape}|{kind}|") for v in vehicles), (gang, shape, kind)


def rows(items):
    return ",\n".join(f'            "{r}"' for r in items)


parts = [groups[i:i + 100] for i in range(0, len(groups), 100)]
cases = "\n".join(f"            case {i}: return GRStreetData.Groups{i}();" for i in range(len(parts)))
lists = "\n\n".join(f"    private static func Groups{i}() -> array<String> {{\n        return [\n{rows(x)}\n        ];\n    }}" for i, x in enumerate(parts))
OUT.write_text(f"""module GangRetaliation

// GENERATED by build/build_streets.py - do not edit by hand.
public abstract class GRStreetData {{
    public static func Parts() -> Int32 = {len(parts)};

    // district key | vanilla gang | x | y | community id (in billions) | name | set sharing one template (0 = none)
    // | district whose split decides | facts it waits for (fact:minimum; negative: only below it; ~: or the one before)
    public static func Groups(part: Int32) -> array<String> {{
        switch part {{
{cases}
        }}
        return [];
    }}

{lists}

    // gang | body | m(elee) / r(anged) | roster record | soldier looks it can wear
    public static func Fighters() -> array<String> {{
        return [
{rows(fighters)}
        ];
    }}

    // gang | car / bike | s(cenery) / h(ackable) / v (normal) | record | looks
    public static func Vehicles() -> array<String> {{
        return [
{rows(vehicles)}
        ];
    }}
}}
""", encoding="utf-8", newline="\n")
print(len(groups), "groups,", len(fighters), "fighters,", len(vehicles), "vehicles,", OUT.stat().st_size, "bytes")
