"""Builds the Gang Retaliation (map filter / stronghold / intel work) release package from Working/.

  python -I build_release.py [--skip-checks]

1. Pre-flight (unless --skip-checks): offline redscript compile check of THIS tree's scripts (Working/GangRetaliation)
   with Codeware + TweakXL, using the game's own scc.exe in a scratch folder. Aborts on failure.
2. Verifies VERSION below matches CHANGELOG.md and README.md.
3. Writes the in-game tree (archive/, bin/, r6/) to Distribution/GangRetaliation/<version>/ and builds
   "Gang Retaliation V<version>.zip" from only that tree. README, CHANGELOG, docs/ and build/ are NOT shipped.
   RELEASE_NOTES.md in the version folder is regenerated from CHANGELOG.md, and NEXUS_CHANGELOG.txt next to it
   (one line per entry, "ADDED: ...", English only) for the Nexus upload, since Nexus makes every line its own entry.
4. Local builds also copy the newest addon zips into that folder for Nova: Gang Retaliation Portraits
   (Distribution/GangRetaliationPortraits/<newest>/) and GR Spawn Studio (Distribution/GRSpawnStudio/<newest>/).
Never touches the game folder. Warns (does not fail) if the installed scripts differ from this tree.
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
MOD = HERE.parent                                   # Working/GangRetaliation
ROOT = MOD.parent.parent                            # CYBERPUNK MODS
NAME = "GangRetaliation"
VERSION = "1.7.6"
ZIP_NAME = f"Gang Retaliation V{VERSION}.zip"

GAME = Path(r"H:\SteamLibrary\steamapps\common\Cyberpunk 2077")
SCC = GAME / "engine" / "tools" / "scc.exe"
SHIPPED_TOP = ["archive", "bin", "r6"]              # top-level folders that go in the zip
SCRIPTS = Path("r6/scripts") / NAME
INIT_LUA = Path("bin/x64/plugins/cyber_engine_tweaks/mods") / NAME / "init.lua"


def fail(msg):
    sys.exit("BUILD FAILED: " + msg)


def ship_files():
    files = []
    for top in SHIPPED_TOP:
        for p in sorted((MOD / top).rglob("*")):
            if p.is_file():
                files.append(p.relative_to(MOD))
    return files


def compile_check():
    print("== pre-flight: offline compile check")
    if not SCC.is_file():
        fail(f"scc.exe not found at {SCC}")
    scratch = Path(tempfile.gettempdir()) / "gr_build_scc"      # system temp: no OneDrive locks
    if scratch.exists():
        def unlock(func, path, _exc):
            Path(path).chmod(0o700)
            func(path)
        shutil.rmtree(scratch, onerror=unlock)
    scripts = scratch / "r6" / "scripts"
    (scratch / "r6" / "cache").mkdir(parents=True)
    (scratch / "out").mkdir()
    shutil.copy(GAME / "r6" / "cache" / "final.redscripts", scratch / "r6" / "cache" / "final.redscripts")
    shutil.copytree(MOD / SCRIPTS, scripts / NAME)
    shutil.copytree(GAME / "red4ext" / "plugins" / "Codeware" / "Scripts", scripts / "_deps" / "Codeware")
    shutil.copytree(GAME / "red4ext" / "plugins" / "TweakXL" / "Scripts", scripts / "_deps" / "TweakXL")
    out = scratch / "out" / "final.redscripts"
    r = subprocess.run([str(SCC), "-compile", str(scripts), str(out)], cwd=scratch,
                       capture_output=True, text=True, errors="replace")
    text = (r.stdout or "") + (r.stderr or "")
    if r.returncode != 0 or not out.exists():
        print(text[-3000:])
        fail(f"redscript compile failed (exit code {r.returncode})")
    print("   compiles cleanly")


def check_version():
    checks = [
        (Path("CHANGELOG.md"), rf"^## \[?{re.escape(VERSION)}\]?\b"),
        (Path("README.md"), rf"Current version: {re.escape(VERSION)}\b"),
        # Mod Settings version display (en + es, same untranslated "Gang Retaliation vX.X.X" text in both).
        (Path("r6/scripts/GangRetaliation/English.reds"), rf'"Gang Retaliation v{re.escape(VERSION)}"'),
        (Path("r6/scripts/GangRetaliation/Spanish.reds"), rf'"Gang Retaliation v{re.escape(VERSION)}"'),
        # CET overlay window title.
        (INIT_LUA, rf'VERSION = "{re.escape(VERSION)}"'),
    ]
    for rel, pattern in checks:
        text = (MOD / rel).read_text(encoding="utf-8")
        if not re.search(pattern, text, re.M):
            fail(f"version check failed for {rel} (expected {pattern})")
    print(f"== version {VERSION} consistent")


def transform_init_lua(text: str) -> str:
    # Never ship with dev mode on - it turns on the FPS/perf overlay, benchmark tooling, the fly hotkey,
    # etc., none of which belongs in a build players run. Mirrors the toggle NovaAntonsito's own release
    # build makes (found 2026-11-19 by diffing the packaged 1.4.9 Nexus zip against the exact git commit
    # it was built from - see NOTES.md section 2).
    replaced, count = re.subn(r"dev = true,\s*--\s*GR_DEV_FLAG", "dev = false,", text)
    if count != 1:
        fail(f"expected exactly one GR_DEV_FLAG line in init.lua, found {count}")
    return replaced


def shipped_bytes(rel: Path) -> bytes:
    data = (MOD / rel).read_bytes()
    if rel == INIT_LUA:
        data = transform_init_lua(data.decode("utf-8")).encode("utf-8")
    return data


def warn_if_installed_differs():
    for p in sorted((MOD / SCRIPTS).glob("*.reds")) + [MOD / "r6/tweaks/GangRetaliation/intel.yaml"]:
        installed = GAME / p.relative_to(MOD)
        if not installed.is_file() or installed.read_bytes() != p.read_bytes():
            print(f"   WARNING: installed copy differs from Working: {p.relative_to(MOD)}")


def release_notes():
    text = (MOD / "CHANGELOG.md").read_text(encoding="utf-8")
    m = re.search(rf"^## \[?{re.escape(VERSION)}\]?\b.*?(?=^## |\Z)", text, re.M | re.S)
    return m.group(0).rstrip() + "\n"


# 2026-12-16 (RedFalcon: "Nexus treats each line as an individual entry so we may want to do ADDED: note"): the
# English part of this version's CHANGELOG section, one line per top-level entry with its type in front; sub-bullets
# are folded into their entry, all Markdown stripped (plain text only).
NEXUS_TYPES = {"added": "ADDED", "changed": "CHANGED", "fixed": "FIXED", "removed": "REMOVED"}


def plain(text):
    """Markdown -> plain text (RedFalcon: "no formatting either. only plain text")."""
    text = re.sub(r"\[([^\]]+)\]\([^)]*\)", r"\1", text)    # [label](url) -> label
    text = re.sub(r"(\*\*|__|\*|`)", "", text)                # bold, italic, code marks
    return re.sub(r"\s+", " ", text).strip()


def nexus_changelog():
    section = release_notes()
    english = re.split(r"^### (?!English)", section, flags=re.M)[0]
    kind, entries = None, []
    for line in english.splitlines():
        head = re.match(r"^#### (.+)", line)
        if head:
            kind = NEXUS_TYPES.get(head.group(1).strip().lower(), head.group(1).strip().upper())
            continue
        if not kind or not line.strip():
            continue
        text = plain(line.strip().lstrip("-").strip())
        if line.startswith("- "):
            entries.append([kind, text])
        elif entries:
            entries[-1][1] += " " + text
    if not entries:
        fail("no English changelog entries for the Nexus notes")
    return "".join(f"{k}: {t}\n" for k, t in entries)


# 2026-12-16 (RedFalcon: "always include the latest version of GR spawn and portraits"): every local GR distro carries
# the newest zip of each addon. CI has no Distribution folder, so there it's skipped.
ADDONS = ["GangRetaliationPortraits", "GRSpawnStudio"]

# 2026-12-22 (RedFalcon): GitHub releases carry only GR's zip. The addons and the Translation Kit have their own release
# pages (tags portraits, spawn-studio, translation-kit); these links go under the changelog, on GitHub only.
PAGES = "https://github.com/NovaAntonsito/Gang-Retaliation-Cyberpunk-2077/releases/tag/"
EXTRAS = f"""### Optional downloads / Descargas opcionales
- [Nemesis Portraits]({PAGES}portraits): portraits in the NEMESIS menu / retratos en el menú NEMESIS
- [Translation Kit]({PAGES}translation-kit): for translators / para traductores
"""


def version_key(name):
    return [int(x) if x.isdigit() else x for x in re.split(r"[.\-]", name)]


def copy_addons(out):
    for addon in ADDONS:
        base = ROOT / "Distribution" / addon
        versions = sorted((d for d in base.iterdir() if d.is_dir()), key=lambda d: version_key(d.name)) if base.is_dir() else []
        zips = sorted(versions[-1].glob("*.zip")) if versions else []
        if not zips:
            print(f"WARNING: no {addon} zip found in {base}")
            continue
        for z in zips:
            shutil.copy2(z, out / z.name)
            print(f"  + addon {z.name} ({versions[-1].name})")


def main():
    if "--skip-checks" not in sys.argv:
        compile_check()
    check_version()
    warn_if_installed_differs()
    files = ship_files()
    if not files:
        fail("nothing to ship")

    # GR_OUT lets CI (GitHub Actions) write the package inside the workspace instead of next to the repo.
    out = (Path(os.environ["GR_OUT"]) if os.environ.get("GR_OUT") else ROOT / "Distribution" / NAME / VERSION)
    stage = Path(tempfile.mkdtemp(prefix="grmod_release_"))
    zip_path = stage / ZIP_NAME
    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as z:
        for rel in files:
            z.writestr(rel.as_posix(), shipped_bytes(rel))

    out.mkdir(parents=True, exist_ok=True)
    for rel in files:                                   # copy file by file; never delete anything there
        target = out / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(shipped_bytes(rel))
    shutil.copy2(zip_path, out / ZIP_NAME)
    (out / "RELEASE_NOTES.md").write_text(release_notes().rstrip() + "\n\n" + EXTRAS, encoding="utf-8")
    (out / "NEXUS_CHANGELOG.txt").write_text(nexus_changelog(), encoding="utf-8")
    if not os.environ.get("GR_OUT"):
        copy_addons(out)

    with zipfile.ZipFile(out / ZIP_NAME) as z:
        names = z.namelist()
    for bad in ("README.md", "CHANGELOG.md", "RELEASE_NOTES.md", "NEXUS_CHANGELOG.txt", "build_release.py"):
        if any(n.endswith(bad) for n in names):
            fail(f"{bad} must not be inside the zip")
    if sorted(names) != sorted(f.as_posix() for f in files):
        fail("zip contents do not match the in-game tree")
    print(f"\nOK: {out / ZIP_NAME}  ({(out / ZIP_NAME).stat().st_size} bytes, {len(names)} files)")


if __name__ == "__main__":
    main()
