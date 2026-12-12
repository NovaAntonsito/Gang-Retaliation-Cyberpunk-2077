"""Builds the optional Nemesis Portraits addon archive:
Working/GangRetaliationPortraits/archive/pc/mod/GangRetaliationPortraits.archive

  python -I build/build_portraits.py              all photographed looks
  python -I build/build_portraits.py party_03     only looks whose file name contains "party_03" (prototype)

Source: Other/gang_looks/roster_appearances.xlsx (gang, appearance, look_set; photo = x) and the approved square
crops in Other/gang_looks/rawimages/<gang>/portraits/<appearance>__<look_set>.png (RedFalcon 2026-12-10).

Per photographed look, under gangretaliation\\gui\\portraits\\:
  <appearance>__<look_set>.xbm / .inkatlas      512 px, BC7 (TCM_QualityColor)  - the expanded image
  <appearance>__<look_set>_t.xbm / _t.inkatlas  256 px, BC1 (TCM_DXTNoAlpha)    - the thumbnail
  <appearance>.inkatlas / _t.inkatlas           fallback for the appearance, pointing at its first photographed look set
Sheet rows noted "duplicate of <appearance>" (Barghest q304 copies etc.) get atlases pointing at that twin's image.
Every atlas has one part, "p", covering the whole texture. Texture group TEXG_Generic_UI like the stronghold banners.
Read by r6/scripts/GangRetaliationPortraits/Portraits.reds.

Why outside Working/GangRetaliation/archive/: build_release.py ships everything there; this addon is optional and
released on its own.

Never touches the game folder. WolvenKit.CLI is only given input/output paths (see NOTES: no unlisted options).
"""
import os
import copy
import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import openpyxl
from PIL import Image

HERE = Path(__file__).resolve().parent
MOD = HERE.parent                                      # Working/GangRetaliation
ROOT = MOD.parent.parent                               # CYBERPUNK MODS
CLI = ROOT / "Tools" / "WolvenKit.Console-10.0.0-beta.1" / "WolvenKit.CLI.exe"
LOOKS = ROOT / "Other" / "gang_looks"
SHEET = LOOKS / "roster_appearances.xlsx"
ATLAS_TEMPLATE = HERE / "portrait_atlas_template.json"
OUT_NAME = "GangRetaliationPortraits"
OUT_ARCHIVE = MOD.parent / OUT_NAME / "archive" / "pc" / "mod" / f"{OUT_NAME}.archive"
DEPOT = "gangretaliation\\gui\\portraits"
GANG_DIRS = {"Animals": "animals", "Barghest": "barghest", "Maelstrom": "maelstrom", "Scavengers": "scavengers",
             "SixthStreet": "sixth street", "TygerClaws": "tygerclaws", "Valentinos": "valentinos",
             "VoodooBoys": "voodooboys", "Wraiths": "wraiths"}
FULL, THUMB = int(os.environ.get("GRP_FULL_SIZE", 512)), 256
# GRP_FULL_COMP / GRP_FULL_SIZE: test overrides for the expanded image (e.g. TCM_None = uncompressed)
SETUP = {"full": os.environ.get("GRP_FULL_COMP", "TCM_QualityColor"), "thumb": "TCM_DXTNoAlpha"}


def fail(msg):
    sys.exit("BUILD FAILED: " + msg)


def run(*args):
    r = subprocess.run([str(CLI), *[str(a) for a in args]], capture_output=True, text=True, errors="replace")
    ok = r.returncode == 0
    if args[0] == "import":
        # import exits 3 even on success: trust its own "Imported N/N file(s)" line instead
        m = re.search(r"Imported (\d+)/(\d+) file", r.stdout)
        ok = bool(m) and m.group(1) == m.group(2) and m.group(1) != "0"
    if not ok or "Error" in r.stdout:
        print(r.stdout[-2000:], r.stderr[-1000:])
        fail("WolvenKit.CLI " + " ".join(str(a) for a in args[:1]) + " failed")
    return r.stdout


def sheet_looks():
    """[(gang, appearance, look_set)] photographed, in sheet order; {alias (app, set): twin appearance}."""
    ws = openpyxl.load_workbook(SHEET, read_only=True)["roster_appearances"]
    rows = list(ws.iter_rows(values_only=True))
    head = [str(h) for h in rows[0]]
    gi, ai, si, pi, ni = (head.index(k) for k in ("gang", "appearance", "look_set", "photo", "notes"))
    shot, alias = [], {}
    for r in rows[1:]:
        gang, app, lset = r[gi], r[ai], r[si]
        if not gang or not app or not lset:
            continue
        if str(r[pi] or "").strip().lower() == "x":
            shot.append((gang, app, lset))
        m = re.search(r"duplicate of (\S+?)[,)]", str(r[ni] or ""))
        if m:
            alias[(app, lset)] = m.group(1)
    return shot, alias


def main():
    only = sys.argv[1] if len(sys.argv) > 1 else ""
    if not CLI.is_file():
        fail(f"WolvenKit.CLI not found at {CLI}")
    shot, alias = sheet_looks()

    # source files; key = <appearance>__<look_set>
    sources, missing = {}, []
    for gang, app, lset in shot:
        png = LOOKS / "rawimages" / GANG_DIRS[gang] / "portraits" / f"{app}__{lset}.png"
        if not png.is_file():
            missing.append(png.name)
            continue
        sources[f"{app}__{lset}"] = (app, png)
    if only:
        sources = {k: v for k, v in sources.items() if only in k}
    for name in missing:
        print(f"   skipped (photo = x but no crop): {name}")
    if not sources:
        fail("nothing to build")
    print(f"== {len(sources)} portraits")

    work = Path(tempfile.gettempdir()) / "gr_portraits_build"       # system temp: no OneDrive locks
    if work.exists():
        shutil.rmtree(work)
    raw, ser, tmpl = work / "raw" / DEPOT, work / "ser", work / "tmpl"
    stage = work / "stage" / OUT_NAME
    out = stage / DEPOT
    for p in (raw, ser, tmpl, out):
        p.mkdir(parents=True)

    print("== texture templates")
    probe = work / "probe" / "probe.png"
    probe.parent.mkdir()
    Image.new("RGB", (64, 64), (128, 128, 128)).save(probe)
    (work / "probe_out").mkdir()
    run("import", probe.parent, "-o", work / "probe_out")
    run("convert", "serialize", work / "probe_out" / "probe.xbm", "-o", ser)
    base = json.loads((ser / "probe.xbm.json").read_text(encoding="utf-8"))
    for kind, compression in SETUP.items():
        t = copy.deepcopy(base)
        t["Data"]["RootChunk"]["setup"].update(group="TEXG_Generic_UI", compression=compression, isStreamable=0,
                                               hasMipchain=0, isGamma=0)
        (tmpl / f"{kind}.xbm.json").write_text(json.dumps(t), encoding="utf-8")
    run("convert", "deserialize", tmpl, "-o", tmpl)

    print("== images")
    for key, (app, png) in sources.items():
        im = Image.open(png).convert("RGB")
        im.resize((FULL, FULL), Image.LANCZOS).save(raw / f"{key}.png")
        im.resize((THUMB, THUMB), Image.LANCZOS).save(raw / f"{key}_t.png")
        shutil.copy2(tmpl / "full.xbm", out / f"{key}.xbm")
        shutil.copy2(tmpl / "thumb.xbm", out / f"{key}_t.xbm")
    run("import", work / "raw", "-k", "-o", work / "stage" / OUT_NAME)

    # `import -k` keeps the compression but turns streaming back on: switch it off again (UI textures, like
    # the stronghold banners)
    print("== texture flags")
    xser = work / "xser"
    xser.mkdir()
    run("convert", "serialize", out, "-o", xser, "-w", "*.xbm")
    for j in xser.glob("*.xbm.json"):
        d = json.loads(j.read_text(encoding="utf-8"))
        setup = d["Data"]["RootChunk"]["setup"]
        want = SETUP["thumb"] if j.name.endswith("_t.xbm.json") else SETUP["full"]
        if setup.get("compression") != want:
            fail(f"{j.name}: compression {setup.get('compression')}, expected {want}")
        setup["isStreamable"] = 0
        setup["hasMipchain"] = 0  # no mips, like the stronghold banners: with them the menu drew a low mip, pixelated
        j.write_text(json.dumps(d), encoding="utf-8")
    run("convert", "deserialize", xser, "-o", out)

    print("== atlases")
    atlas_t = json.loads(ATLAS_TEMPLATE.read_text(encoding="utf-8"))
    aser = work / "aser"
    aser.mkdir()

    def atlas(name, texture_key):
        a = copy.deepcopy(atlas_t)
        a["Data"]["RootChunk"]["slots"]["Elements"][0]["texture"]["DepotPath"]["$value"] = f"{DEPOT}\\{texture_key}.xbm"
        (aser / f"{name}.inkatlas.json").write_text(json.dumps(a, indent=1), encoding="utf-8")

    fallback = {}
    for key, (app, _) in sources.items():
        atlas(key, key)
        atlas(f"{key}_t", f"{key}_t")
        fallback.setdefault(app, key)
    for app, key in fallback.items():
        atlas(app, key)
        atlas(f"{app}_t", f"{key}_t")
    aliases = 0
    for (app, lset), twin in alias.items():
        key = fallback.get(twin)
        if not key:
            continue
        atlas(f"{app}__{lset}", key)
        atlas(f"{app}__{lset}_t", f"{key}_t")
        if app not in fallback:
            atlas(app, key)
            atlas(f"{app}_t", f"{key}_t")
        aliases += 1
    run("convert", "deserialize", aser, "-o", out)
    print(f"   {len(sources)} looks, {len(fallback)} appearance fallbacks, {aliases} duplicate aliases")

    print("== packing")
    packed_dir = work / "packed"
    run("pack", stage, "-o", packed_dir)
    packed = packed_dir / f"{OUT_NAME}.archive"
    if not packed.is_file():
        fail("pack produced no archive")
    OUT_ARCHIVE.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(packed, OUT_ARCHIVE)
    print(f"== done: {OUT_ARCHIVE} ({OUT_ARCHIVE.stat().st_size / 1e6:.1f} MB)")


if __name__ == "__main__":
    main()
