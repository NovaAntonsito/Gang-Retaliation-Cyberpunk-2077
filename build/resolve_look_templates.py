"""Adds the entity template path to the in-game gang look export.

  python -I build/resolve_look_templates.py

The CET button "Debug: export gang looks (CSV)" writes gang_looks_export.csv in the game's GangRetaliation CET folder.
Script can't turn a ResRef back into a path, so that file only has each template's hash (template_hash). This lists
every .ent path in the game's archives with WolvenKit.CLI (read-only), hashes each path the way the engine does
(FNV-1a 64 of the lower-case backslash path), and writes Other/gang_looks/gang_looks_export.csv with an extra
entity_template column. Never writes to the game folder.
"""
import csv
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent.parent                       # CYBERPUNK MODS
CLI = ROOT / "Tools" / "WolvenKit.Console-10.0.0-beta.1" / "WolvenKit.CLI.exe"
GAME = Path(r"H:\SteamLibrary\steamapps\common\Cyberpunk 2077")
SRC = GAME / "bin/x64/plugins/cyber_engine_tweaks/mods/GangRetaliation/gang_looks_export.csv"
OUT = ROOT / "Other" / "gang_looks" / "gang_looks_export.csv"


def fnv1a64(text):
    h = 0xCBF29CE484222325
    for b in text.encode("utf-8"):
        h ^= b
        h = (h * 0x100000001B3) & 0xFFFFFFFFFFFFFFFF
    return h


def main():
    if not SRC.is_file():
        sys.exit(f"no export found at {SRC} - run the CET button first")
    paths = {}
    for folder in (GAME / "archive/pc/content", GAME / "archive/pc/ep1"):
        r = subprocess.run([str(CLI), "archive", str(folder), "-l", "-r", r"\.ent$"], capture_output=True, text=True, errors="replace")
        for line in r.stdout.splitlines():
            line = line.strip()
            if line.lower().endswith(".ent") and ("\\" in line or "/" in line) and not line.startswith("["):
                p = line.replace("/", "\\").lower()
                paths[fnv1a64(p)] = line
    print(f"{len(paths)} .ent paths listed")
    rows = list(csv.DictReader(open(SRC, encoding="utf-8")))
    hit = 0
    for r in rows:
        try:
            r["entity_template"] = paths.get(int(r.get("template_hash") or 0), "")
        except ValueError:
            r["entity_template"] = ""
        hit += bool(r["entity_template"])
    OUT.parent.mkdir(parents=True, exist_ok=True)
    fields = list(rows[0].keys()) if rows else []
    if "entity_template" in fields:
        fields.remove("entity_template")
        fields.insert(fields.index("template_hash"), "entity_template")
    with open(OUT, "w", encoding="utf-8-sig", newline="") as f:
        w = csv.DictWriter(f, fieldnames=fields)
        w.writeheader()
        w.writerows(rows)
    print(f"{OUT}: {len(rows)} rows, {hit} with a resolved template path")


if __name__ == "__main__":
    main()
