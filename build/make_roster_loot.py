"""Builds build/roster_loot.json (per-source-record flat overrides used by build_roster.py) from an in-game dump.

  python -I build/make_roster_loot.py <dump.txt>

The dump is the GRLOOT2 lines a CET console command prints for every roster source record (lootDrop, quest, ... - see
NOTES.md, "Roster"). RedFalcon, 2026-12-02: "the recipe and shards should not hand out. no quest on the street story
ones. The ones with no loot table, let's grab a loot table from a generic, preferably from a similar rarity if possible."

Rules:
  - lootDrop that is not a generic gang table (Loot.<Gang>..., Loot.Kurtz..., Loot.Militech...) - a recipe / shard /
    activity table - or LootTables.Empty -> replaced by a generic table from the same gang: same archetype family first,
    then closest vanilla rarity, then the most used one.
  - quest set (StreetStory, MinorActivity, ...) -> cleared.
  - dropsWeaponOnDeath and everything else: untouched.
"""
import collections
import csv
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROSTER = HERE / "roster.csv"
OUT = HERE / "roster_loot.json"
GENERIC = re.compile(r"^Loot\.(Animals|Kurtz|Barghest|Militech|Maelstrom|Scavengers|SixthStreet|Sixth|TygerClaws|Tyger|Valentinos|Voodoo|VoodooBoys|Wraiths)\w*$")
ORDER = ["Trash", "Weak", "Normal", "Rare", "Officer", "Elite", "Boss"]
EMPTY_ID = ("<TDBID:00000000:00>", "-", "")


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    dump = {}
    for line in open(sys.argv[1], encoding="utf-8", errors="replace"):
        if "GRLOOT2|" not in line:
            continue
        parts = line.rstrip("\n").split("GRLOOT2|", 1)[1].split("|")
        dump[parts[0]] = dict(p.split("=", 1) for p in parts[1:] if "=" in p)
    rarity = {}
    for line in open(sys.argv[2], encoding="utf-8", errors="replace") if len(sys.argv) > 2 else []:
        m = re.search(r"GRFULL1\|([^|]+)\|[^|]*\|NPCRarity\.(\w+)", line)
        if m:
            rarity[m.group(1)] = m.group(2)

    rows = list(csv.DictReader(open(ROSTER, encoding="utf-8-sig")))
    info = {}
    for r in rows:
        src = r["source_record"]
        info.setdefault(src, dict(gang=r["gang"], arch=r["archetype"], rarity=rarity.get(src, "Normal")))

    generic = collections.defaultdict(list)          # gang -> [(arch, rarity, table)]
    for src, i in info.items():
        t = dump.get(src, {}).get("lootDrop", "")
        if GENERIC.match(t):
            generic[i["gang"]].append((i["arch"], i["rarity"], t))

    def pick(gang, arch, rar):
        cands = generic.get(gang, [])
        if not cands:
            return None
        ri = ORDER.index(rar) if rar in ORDER else 2
        use = collections.Counter(t for _, _, t in cands)

        def score(c):
            a, r, t = c
            return (0 if a == arch else 1, abs((ORDER.index(r) if r in ORDER else 2) - ri), -use[t], t)
        return min(cands, key=score)[2]

    out = {}
    report = []
    for src, i in sorted(info.items()):
        d = dump.get(src)
        if not d:
            report.append(f"MISSING from dump: {src}")
            continue
        ov = {}
        t = d.get("lootDrop", "")
        if not GENERIC.match(t):
            new = pick(i["gang"], i["arch"], i["rarity"])
            if new:
                ov["lootDrop"] = new
                report.append(f"{src}: lootDrop {t} -> {new}")
            else:
                report.append(f"{src}: lootDrop {t} - no generic table found for {i['gang']}")
        if d.get("quest", "") not in EMPTY_ID:
            ov["quest"] = "''"
            report.append(f"{src}: quest {d['quest']} -> cleared")
        if ov:
            out[src] = ov
    OUT.write_text(json.dumps(out, indent=1, sort_keys=True), encoding="utf-8", newline="\n")
    print("\n".join(report))
    print(f"{len(out)} source records get overrides -> {OUT}")


if __name__ == "__main__":
    main()
