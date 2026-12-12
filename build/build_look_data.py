"""Builds bin/x64/plugins/cyber_engine_tweaks/mods/GangRetaliation/modules/rosterdata.lua (the roster + usable looks the
mod picks from) from build/roster_index.json + build/roster.csv and RedFalcon's look sheet
Other/gang_looks/roster_appearances.xlsx.

  python -I build/build_look_data.py

Run build/build_roster.py first when roster.csv changes. Never touches the game folder.

Unusable rows a fighter can wear go to `other` (never picked; only to move an existing Nemesis onto a roster record).

Rules applied here (NOTES.md "Look rules for promotions and chrome", agreed 2026-12-04):
  - fighters gr_barghest_genericranged_020_ma and gr_valentinos_genericranged_011_ma are repeats: never used
  - a sheet row with a blank chrome_level or promotionlevel, or "do not use" in notes, is not usable
  - a look is only kept if at least one usable fighter of its body can wear it (its template)
Everything else (face / chrome / promotion search, "in use", helmets) is done by the mod at run time.

Fighter type: melee (GenericMelee / FastMelee / HeavyMelee), hack (Netrunner / Techie), ranged (everything else).
The Lua tables are read once at load; picks happen only on events (new Nemesis, chrome, promotion, recruit, spawn),
never per tick.
"""
import json
import os
import shutil
import sys
import tempfile
from pathlib import Path

import openpyxl

HERE = Path(__file__).resolve().parent
MOD = HERE.parent
ROOT = MOD.parent.parent  # CYBERPUNK MODS
INDEX = HERE / "roster_index.json"
SHEET = ROOT / "Other" / "gang_looks" / "roster_appearances.xlsx"
OUT = MOD / "bin" / "x64" / "plugins" / "cyber_engine_tweaks" / "mods" / "GangRetaliation" / "modules" / "rosterdata.lua"

EXCLUDED_FIGHTERS = {"gr_barghest_genericranged_020_{tier}_ma", "gr_valentinos_genericranged_011_{tier}_ma"}
BODY = {"Man": "ma", "Woman": "wa", "Big man": "mb", "Big woman": "wb"}
MELEE = {"GenericMelee", "FastMelee", "HeavyMelee"}
HACK = {"Netrunner", "Techie"}


def fail(msg):
    sys.exit("BUILD FAILED: " + msg)


def fighter_type(archetype):
    if archetype in MELEE:
        return "melee"
    if archetype in HACK:
        return "hack"
    return "ranged"


def lua_str(s):
    return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"') + '"'


def main():
    index = json.loads(INDEX.read_text(encoding="utf-8"))
    # read a copy: Excel may hold the sheet open
    tmp = Path(tempfile.mkdtemp()) / "sheet.xlsx"
    shutil.copyfile(SHEET, tmp)
    rows = list(openpyxl.load_workbook(tmp, read_only=True, data_only=True).active.iter_rows(values_only=True))
    head = {k: i for i, k in enumerate(rows[0])}
    for col in ("gang", "appearance", "body", "templates", "chrome_level", "promotionlevel", "face_id", "notes", "skin"):
        if col not in head:
            fail(f"sheet has no {col!r} column")

    fighters = {}      # gang -> list of dicts (1-based position = Lua index)
    by_template = {}   # (gang, template basename) -> [lua index]
    for gang, genders in index.items():
        lst = fighters.setdefault(gang, [])
        for gender, items in genders.items():
            for f in items:
                if f["id"] in EXCLUDED_FIGHTERS:
                    continue
                tpl = os.path.basename(f["template"].replace("\\", "/")).lower()
                lst.append(dict(id=f["id"].replace("{tier}", "%s"), body=f["body"], type=fighter_type(f["archetype"]),
                                template=tpl, source=f["source"], kind=f["kind"]))
                by_template.setdefault((gang, tpl), []).append(len(lst))

    def wearers(gang, body, templates):
        fl = []
        for t in str(templates or "").replace(",", ";").split(";"):
            for i in by_template.get((gang, t.strip().lower()), []):
                if fighters[gang][i - 1]["body"] == body and i not in fl:
                    fl.append(i)
        return sorted(fl)

    looks = {g: {} for g in fighters}
    other = {g: {} for g in fighters}   # unusable rows a fighter can still wear: only to move an existing Nemesis
    skipped = {"blank": 0, "do_not_use": 0, "no_fighter": 0}
    for r in rows[1:]:
        gang, app = r[head["gang"]], r[head["appearance"]]
        if not gang or not app:
            continue
        if gang not in fighters:
            fail(f"sheet gang {gang!r} is not in the roster")
        # 2026-12-09: the sheet now has one row per look set + appearance (look_set column). A name that renders as a
        # different person on a second template (e.g. Scavenger grunts on gang__scavenger_ma vs gang__ep1_scavenger_ma)
        # gets a "second version" row. Looks are still keyed by name here, so skip those rows until the look data and
        # GR's look picking learn about look sets.
        if "review" in head and str(r[head["review"]] or "").startswith("second version"):
            skipped["second_version"] = skipped.get("second_version", 0) + 1
            continue
        notes = str(r[head["notes"]] or "").lower()
        chrome, promo = r[head["chrome_level"]], r[head["promotionlevel"]]
        body = BODY.get(r[head["body"]])
        if not body:
            fail(f"{gang} {app}: unknown body {r[head['body']]!r}")
        unusable = None
        if "do not use" in notes:
            unusable = "do_not_use"
        elif chrome is None or promo is None:
            unusable = "blank"
        if unusable:
            skipped[unusable] += 1
            fl = wearers(gang, body, r[head["templates"]])
            if fl and app not in other[gang]:
                other[gang][app] = dict(body=body, fighters=fl)
            continue
        chrome, promo = int(chrome), int(promo)
        if chrome not in (1, 2, 3) or promo not in (1, 2):
            fail(f"{gang} {app}: chrome {chrome} / promotion {promo} out of range")
        face = r[head["face_id"]]
        face = "unique" if face is None else str(face).strip()
        if face.endswith(".0") and face[:-2].isdigit():
            face = face[:-2]
        if not face.isdigit():
            face = face.lower()
            # "set <name>": a matched gear set (Barghest military kits, RedFalcon 2026-12-04) - acts like a face, so a
            # Nemesis moves up _01 -> _02 -> _03 within its own set and never to a bare face or another set.
            if face not in ("unique", "helmet", "helmet-dark", "helmet-white") and not face.startswith("set "):
                fail(f"{gang} {app}: unknown face_id {face!r}")
        fl = wearers(gang, body, r[head["templates"]])
        if not fl:
            skipped["no_fighter"] += 1
            continue
        if app in looks[gang]:
            fail(f"{gang} {app}: listed twice")
        looks[gang][app] = dict(body=body, face=face, chrome=chrome, promo=promo,
                                skin=str(r[head["skin"]] or ""), fighters=fl)

    out = [
        "-- Gang Retaliation - roster fighters and usable looks (GENERATED by build/build_look_data.py from",
        "-- build/roster_index.json and Other/gang_looks/roster_appearances.xlsx; do not edit by hand).",
        "-- fighters[gang][i] = { id (string.format with tier n/r/e/b), body, type (melee/ranged/hack), template, source }",
        "-- looks[gang][appearance] = { body, face (number per gang, or unique / helmet / helmet-dark / helmet-white / set <name>),",
        "--     chrome 1-3, promo 1 (soldier) / 2 (lieutenant, boss), skin, fighters = indexes into fighters[gang] }",
        "-- other[gang][appearance] = { body, fighters } - unusable looks (blank levels / do not use): never picked, only used",
        "--     to move an existing Nemesis already wearing one onto a roster record",
        "return {",
        "    fighters = {",
    ]
    for gang in sorted(fighters):
        out.append(f"        {gang} = {{")
        for f in fighters[gang]:
            out.append("            { id = %s, body = %s, type = %s, template = %s, source = %s }," % (
                lua_str(f["id"]), lua_str(f["body"]), lua_str(f["type"]), lua_str(f["template"]), lua_str(f["source"])))
        out.append("        },")
    out += ["    },", "    looks = {"]
    for gang in sorted(looks):
        out.append(f"        {gang} = {{")
        for app in sorted(looks[gang]):
            l = looks[gang][app]
            out.append("            [%s] = { body = %s, face = %s, chrome = %d, promo = %d, skin = %s, fighters = { %s } }," % (
                lua_str(app), lua_str(l["body"]), lua_str(l["face"]), l["chrome"], l["promo"], lua_str(l["skin"]),
                ", ".join(map(str, l["fighters"]))))
        out.append("        },")
    out += ["    },", "    other = {"]
    for gang in sorted(other):
        out.append(f"        {gang} = {{")
        for app in sorted(other[gang]):
            l = other[gang][app]
            out.append("            [%s] = { body = %s, fighters = { %s } }," % (
                lua_str(app), lua_str(l["body"]), ", ".join(map(str, l["fighters"]))))
        out.append("        },")
    out += ["    },", "}", ""]
    OUT.write_text("\n".join(out), encoding="utf-8", newline="\n")

    total = sum(len(v) for v in looks.values())
    print(f"OK: {sum(len(v) for v in fighters.values())} fighters, {total} usable looks -> {OUT}")
    print(f"   skipped rows: {skipped}; unusable looks kept for moving existing Nemeses: {sum(len(v) for v in other.values())}")
    for gang in sorted(looks):
        ls = looks[gang].values()
        p1 = {b: sum(1 for l in ls if l["promo"] == 1 and l["body"] == b) for b in ("ma", "wa", "mb", "wb")}
        bodies = {f["body"] for f in fighters[gang]}
        warn = [b for b in bodies if p1[b] == 0]
        print(f"   {gang:12} looks {len(looks[gang]):3}  promotion-1 by body {p1}" + (f"  NO PROMOTION-1 LOOK FOR {warn}" if warn else ""))


if __name__ == "__main__":
    main()
