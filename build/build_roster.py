"""Builds r6/tweaks/GangRetaliation/roster.yaml (TweakXL) and build/roster_index.json from build/roster.csv.

  python -I build/build_roster.py

2026-12-02 (RedFalcon: "what if we basically built our own roster of normal rare and elites from the templates and records
so we have pretty much full control over our nemesis roster"). Every roster row becomes our own Character record:

  Character.gr_<gang>_<archetype>_<NNN>_n_<body>   $base: the vanilla source record (build: archetype, weapon pools,
                                                    abilities, stats); entityTemplatePath = the row's template (body,
                                                    looks, voice); visualTags = the row's tags; rarity Normal (mooks)
  ..._r_<body> / _e_<body> / _b_<body>              $base: the _n record, rarity Rare / Elite / Elite + BOSS_EXTRAS
                                                    (Nemesis soldier / lieutenant / boss)

A promotion swaps _r -> _e -> _b of the same fighter, so a Nemesis keeps their build and look and only gets tougher
(rarity carries real stat modifiers: verified in game 2026-12-02, Officer reuses Rare's).

<body> is the last part of the name on purpose: ma / wa / mb / wb, so anything that reads gender from the record name's
ending (modules/cyberlooks.lua, hierarchy.lua: "_[wf][a-z]$") gets it right.

Loot: build/roster_loot.json (made by build/make_roster_loot.py from an in-game dump) maps source record -> {flat: value};
those flats are written on the _n record built from that source, so a roster fighter never hands out a source's recipe /
shard drop, never carries its street-story / minor-activity quest tag, and never has an empty loot table. Without the
file the source's own loot is kept and the script says so.

Checks (the build fails on any of them):
  - no test / base / tutorial / machine / cutscene (_cs) / Boss-only sources (see BANNED)
  - gender and body come from the template; a big-skeleton source (mb/mba) only goes on a big template
  - every big-skeleton row has the Big visual tag (the stronghold pose code uses it to pick big poses)
  - every gang has at least 2 fighters per gender
Never touches the game folder.
"""
import collections
import csv
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
MOD = HERE.parent
SRC = HERE / "roster.csv"
LOOT = HERE / "roster_loot.json"
OUT_YAML = MOD / "r6" / "tweaks" / "GangRetaliation" / "roster.yaml"
OUT_INDEX = HERE / "roster_index.json"

GANG_KEY = {"Animals": "animals", "Barghest": "barghest", "Maelstrom": "maelstrom", "Scavengers": "scavengers",
            "SixthStreet": "sixthstreet", "TygerClaws": "tygerclaws", "Valentinos": "valentinos", "VoodooBoys": "voodooboys",
            "Wraiths": "wraiths"}
ATTITUDE_GROUP = {"Animals": "animals", "Barghest": "kurtz_army", "Maelstrom": "maelstrom", "Scavengers": "scavenger", "SixthStreet": "6thStreet", "TygerClaws": "tygerClaws", "Valentinos": "valentinos", "VoodooBoys": "voodooBoys", "Wraiths": "wraiths"}
# Boss = Elite rarity + BOSS_EXTRAS, not Boss rarity (RedFalcon 2026-12-04): Boss rarity zeroes the wound / dismember
# thresholds and adds knockdown / wounded immunity; we keep those and add only Boss's stat difference over Elite
# (measured in game at level 58: accuracy 1.40 vs 1.25, hacking resistance 3 vs 1, stamina x1.25) plus health x1.5 over
# Elite (Elite is 2x Rare). No armor extra: NPC Armor is 0 on every gang fighter (verified in game 2026-12-04, even armored
# Barghest), so the rarity's HitShapeArmor = Armor x 1.20 / 1.25 multiplies nothing.
# _w = Weak (RedFalcon 2026-12-04): stronghold guards past the first 5-8 Normal ones.
TIERS = [("n", "NPCRarity.Normal"), ("r", "NPCRarity.Rare"), ("e", "NPCRarity.Elite"), ("b", "NPCRarity.Elite"),
         ("w", "NPCRarity.Weak")]
BOSS_EXTRAS = [
    ("GangRetaliation.BossHealth", "ConstantStatModifier", "BaseStats.Health", "Multiplier", "1.5", None),
    ("GangRetaliation.BossAccuracy", "ConstantStatModifier", "BaseStats.Accuracy", "Additive", "0.15", None),
    ("GangRetaliation.BossHackingResistance", "ConstantStatModifier", "BaseStats.HackingResistance", "Additive", "2", None),
    ("GangRetaliation.BossStamina", "ConstantStatModifier", "BaseStats.Stamina", "Multiplier", "1.25", None),
]
BANNED = re.compile(r"(^|[._])(test|base|tutorial)([._]|$)|droid|android|wyvern|griffin|minotaur|centaur|mech|_cs$", re.I)


def fail(msg):
    sys.exit("BUILD FAILED: " + msg)


def body_of(template):
    n = template.lower().replace(".ent", "")
    if n.endswith(("_mb", "_mba")) or "male_big" in n:
        return "mb"
    if n.endswith(("_wb", "_wba")):
        return "wb"
    if n.endswith("_ma"):
        return "ma"
    if n.endswith("_wa"):
        return "wa"
    return ""


# Quest templates don't always end in _ma / _wa / _mb (q304_kurt_soldier_male.ent, q000_kid_bar_valentinos.ent ...): for
# those the row's body_type column says the body. Kept to templates with no recognizable ending, so a standard
# template can never be overridden by a typo.
BODY_TYPE = {"Man Average": "ma", "Woman Average": "wa", "Man Big": "mb", "Woman Big": "wb"}


def row_body(r):
    return body_of(r["entity_template"]) or BODY_TYPE.get(r.get("body_type", "").strip(), "")


def slug(text):
    s = re.sub(r"[^a-z0-9]+", "", text.lower().replace("arch:", ""))
    return s[:16] or "misc"


def main():
    rows = list(csv.DictReader(open(SRC, encoding="utf-8-sig")))
    loot = json.loads(LOOT.read_text(encoding="utf-8")) if LOOT.is_file() else {}
    errors = []
    counter = collections.Counter()
    out = []
    seen = set()
    for i, r in enumerate(rows, start=2):
        src = r["source_record"].strip()
        gang = r["gang"].strip()
        if gang not in GANG_KEY:
            errors.append(f"line {i}: unknown gang {gang!r}")
            continue
        if BANNED.search(src.replace("Character.", "")):
            errors.append(f"line {i}: banned source record {src}")
        body = row_body(r)
        if not body:
            errors.append(f"line {i}: template is not a gang body template: {r['entity_template']}")
            continue
        gender = "Woman" if body in ("wa", "wb") else "Man"
        if r["gender"].strip() and r["gender"].strip() != gender:
            errors.append(f"line {i}: gender column says {r['gender']} but template {r['entity_template']} is {gender}")
        src_big = re.search(r"_(mb|mba|wb|wba)(_|$)", src) is not None or "Big" in r.get("body_type", "") and r["kind"] == "vanilla"
        if src_big and body not in ("mb", "wb"):
            errors.append(f"line {i}: big-skeleton source {src} on a regular body template")
        tags = [t.strip() for t in r["visual_tags"].split(";") if t.strip()]
        if body in ("mb", "wb") and "Big" not in tags:
            tags.append("Big")
        if src in seen and r["kind"] == "vanilla" and not r["entity_template"]:
            errors.append(f"line {i}: duplicate row {src}")
        seen.add((src, r["entity_template"]))
        counter[(gang, body)] += 1
        nnn = counter[(gang, body)]
        stem = f"gr_{GANG_KEY[gang]}_{slug(r['archetype'])}_{nnn:03d}"
        out.append(dict(gang=gang, gender=gender, body=body, source=src, template=r["entity_template"], tags=tags, stem=stem,
                        kind=r["kind"], archetype=r["archetype"], weapons=r["primary_weapons"]))

    per = collections.Counter((o["gang"], o["gender"]) for o in out)
    for gang in GANG_KEY:
        for g in ("Man", "Woman"):
            if per[(gang, g)] < 2:
                errors.append(f"{gang} {g}: only {per[(gang, g)]} fighters (need 2)")
    if errors:
        print("\n".join(errors[:60]))
        fail(f"{len(errors)} problem(s) in {SRC.name}")

    lines = [
        "# Gang Retaliation - roster propio de pandilleros (GENERADO por build/build_roster.py desde build/roster.csv;",
        "# no editar a mano). Cada luchador tiene 4 variantes de rareza: _n (secuaces), _r / _e / _b (Nemesis soldado /",
        "# teniente / jefe). El final del nombre (_ma/_wa/_mb/_wb) es el cuerpo y el genero.",
        "",
    ]
    lines.append("# Extras del jefe (_b): rareza Elite + esto (vida x1.5, precision +0.15, resistencia a hackeo +2,")
    lines.append("# aguante x1.25)")
    for name, rtype, stat, mod, value, ref in BOSS_EXTRAS:
        lines.append(f"{name}:")
        lines.append(f"  $type: {rtype}")
        lines.append(f"  statType: {stat}")
        lines.append(f"  modifierType: {mod}")
        lines.append(f"  value: {value}")
        if ref:
            lines.append(f"  refStat: {ref}")
            lines.append("  refObject: Self")
            lines.append("  opSymbol: '*'")
    lines.append("")
    if not loot:
        print("note: build/roster_loot.json not found - roster records keep their source record's own loot")
    for o in out:
        base_name = f"Character.{o['stem']}_n_{o['body']}"
        lines.append(f"# {o['gang']} {o['gender']} {o['archetype']} ({o['kind']}) - {o['weapons'][:90]}")
        lines.append(f"{base_name}:")
        lines.append(f"  $base: {o['source']}")
        lines.append(f"  entityTemplatePath: '{o['template']}'")
        lines.append(f"  rarity: NPCRarity.Normal")
        lines.append("  visualTags: [ " + ", ".join(o["tags"]) + " ]")
        for flat, value in loot.get(o["source"], {}).items():
            lines.append(f"  {flat}: {value}")
        # 2026-12-06 (RedFalcon: Barghest Nemesis Nils Gallagher #400, on prevention_dogtown_shotgun_ma, was "treated like a
        # police officer" in a Kabuki ambush: one wanted star, then calmed with a blue marker). The Dogtown prevention
        # sources use ReactionPresets.Police_Aggressive (read from tweakdb_ep1.bin; every other roster source is
        # Ganger_Aggressive), and ScriptedPuppet.IsCharacterPolice() is just reaction group == "Police".
        if o["source"].startswith("Character.prevention_"):
            lines.append("  reactionPreset: ReactionPresets.Ganger_Aggressive")
        # 2026-12-30: one attitude group per gang. Some sources carry another (voodoo_ow, which the game never defines;
        # police on Barghest's prevention_*; an Arasaka child group), so gang mates weren't friendly and shot each other.
        lines.append(f"  baseAttitudeGroup: {ATTITUDE_GROUP[o['gang']]}")
        for letter, rarity in TIERS[1:]:
            lines.append(f"Character.{o['stem']}_{letter}_{o['body']}:")
            lines.append(f"  $base: {base_name}")
            lines.append(f"  rarity: {rarity}")
            if letter == "b":
                lines.append("  statModifiers:")
                for name, *_ in BOSS_EXTRAS:
                    lines.append(f"    - !append {name}")
        lines.append("")
    OUT_YAML.parent.mkdir(parents=True, exist_ok=True)
    OUT_YAML.write_text("\n".join(lines), encoding="utf-8", newline="\n")

    index = collections.defaultdict(lambda: collections.defaultdict(list))
    for o in out:
        index[o["gang"]][o["gender"]].append({
            "id": o["stem"] + "_{tier}_" + o["body"], "body": o["body"], "archetype": o["archetype"], "source": o["source"],
            "template": o["template"], "kind": o["kind"]})
    OUT_INDEX.write_text(json.dumps(index, indent=1), encoding="utf-8", newline="\n")

    print(f"OK: {len(out)} fighters x {len(TIERS)} rarities = {len(out) * len(TIERS)} records -> {OUT_YAML}")
    for gang in GANG_KEY:
        print(f"   {gang:12} men {per[(gang, 'Man')]:3}  women {per[(gang, 'Woman')]:3}")


if __name__ == "__main__":
    main()
