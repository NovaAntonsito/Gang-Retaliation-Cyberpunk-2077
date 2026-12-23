"""Writes translation/GangRetaliation_<Language>.reds: a ready-to-fill translation mod with every player-facing text,
one for each game language GR doesn't cover itself, and packs them with the guide into the translation kit zip
(Distribution/GangRetaliation/Translation Kit), an optional download for translators.

On Nexus the kit must be a manual-only download: if a mod manager installed it, the unfinished .reds files would stop
every script mod from loading.

  python -I build/make_translation_template.py               the starter files (English text, to be translated)
  python -I build/make_translation_template.py --piglatin X  the Japanese file in pig latin, written to X (testing)

Sources: English.reds (menus, settings, messages), the en-us texts packed in the three archives (phone, quests) and
the nicknames in names.lua. Run it again after any text change so translators can compare versions.
Never touches the game folder. WolvenKit.CLI is only given input/output paths (see NOTES: no unlisted options).
"""
import json
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

MOD = Path(__file__).resolve().parent.parent
CLI = MOD.parent.parent / "Tools" / "WolvenKit.Console-10.0.0-beta.1" / "WolvenKit.CLI.exe"
ENGLISH = MOD / "r6/scripts/GangRetaliation/English.reds"
NAMES = MOD / "bin/x64/plugins/cyber_engine_tweaks/mods/GangRetaliation/modules/names.lua"
ARCHIVES = ["GangRetaliation", "GangRetaliationGangPhones", "GangRetaliationBounties"]
OUT = MOD / "translation"
KIT = MOD.parent.parent / "Distribution/GangRetaliation/Translation Kit/Gang Retaliation Translation Kit.zip"
SKIP = {"GR-SetVersion", "GR-Lang"}     # the version must keep coming from GR; GR-Lang is set in the header part

# the game's language codes (Codeware's list) without the ones GR ships itself: en-us, es-es, es-mx
LANGUAGES = {
    "Arabic": "ar-ar", "BrazilianPortuguese": "pt-br", "Czech": "cz-cz", "French": "fr-fr", "German": "de-de",
    "Hungarian": "hu-hu", "Italian": "it-it", "Japanese": "jp-jp", "Korean": "kr-kr", "Polish": "pl-pl",
    "Russian": "ru-ru", "SimplifiedChinese": "zh-cn", "Thai": "th-th", "TraditionalChinese": "zh-tw",
    "Turkish": "tr-tr", "Ukrainian": "ua-ua",
}

HEADER = """// Gang Retaliation translation: @LANG@. See README.md in this folder.
// Replace <YOUR_NAME> with your own name (letters, digits and _ only). The file won't compile until you do.
module GangRetaliation.Translation.@LANG@_<YOUR_NAME>

import Codeware.Localization.*
@if(ModuleExists("GangRetaliation.Translation"))
import GangRetaliation.Translation.*

@if(ModuleExists("GangRetaliation.Translation"))
public class GR@LANG@ extends GRTranslation {
    public func Language() -> CName {
        return n"@CODE@";
    }

    protected func DefineTexts() -> Void {
        this.Text("GR-Lang", "@CODE@");
        this.DefineMenus();
        this.DefinePhone();
        this.DefineNicknames();
    }
"""


def run(*args):
    r = subprocess.run([str(CLI), *map(str, args)], capture_output=True, text=True, errors="replace")
    if r.returncode != 0 or "Error" in r.stdout:
        sys.exit("FAILED: WolvenKit.CLI " + str(args[0]) + "\n" + r.stdout[-1500:])


def escape(text):
    return (text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\u00a0", "\\u{a0}"))


def menu_texts():
    out = []
    for line in ENGLISH.read_text(encoding="utf-8").splitlines():
        m = re.fullmatch(r'\s*this\.Text\("([^"]+)", "((?:[^"\\]|\\.)*)"\);\s*(?://.*)?', line)
        if m:
            if m[1] not in SKIP:
                out.append((m[1], m[2]))
        elif "this.Text(" in line and not line.strip().startswith("//"):
            sys.exit("FAILED: can't read this line of English.reds: " + line)
    return out


def packed_texts():
    work = Path(tempfile.gettempdir()) / "gr_translation"
    shutil.rmtree(work, ignore_errors=True)
    out = {}
    for name in ARCHIVES:
        raw, ser = work / name / "raw", work / name / "json"
        raw.mkdir(parents=True)
        ser.mkdir()
        run("extract", MOD / "archive/pc/mod" / f"{name}.archive", "-o", raw)
        for f in sorted(raw.rglob("en-us/onscreens/*.json")):
            run("convert", "serialize", f, "-o", ser)
        found = list(ser.glob("*.json"))
        if not found:
            sys.exit("FAILED: no en-us text in " + name)
        for f in found:
            for e in json.loads(f.read_text(encoding="utf-8"))["Data"]["RootChunk"]["root"]["Data"]["entries"]:
                out[e["secondaryKey"]] = escape(e["femaleVariant"])
    return list(out.items())


def nicknames():
    text = NAMES.read_text(encoding="utf-8")
    text = text[text.index("local titles = {"):text.index("local function pick")]
    seen = dict.fromkeys(re.findall(r'\ben = "((?:[^"\\]|\\.)*)"', text))
    return [("GR-Title-" + t, t) for t in seen]


# placeholders and escapes stay as they are: %s %d %.1f %% {0} {name} \n \" \u{a0}
KEEP = re.compile(r"""(%[-+0-9.]*[a-zA-Z%]|\{[^}]*\}|\\u\{[0-9a-f]+\}|\\.)""")


def pig_word(m):
    w = m[0]
    i = next((i for i, c in enumerate(w) if c.lower() in "aeiou"), 0)
    p = w[i:] + w[:i].lower() + ("ay" if i else "way")
    return p.upper() if w.isupper() and len(w) > 1 else p.capitalize() if w[0].isupper() else p


def pig(text):
    return "".join(s if i % 2 else re.sub(r"[A-Za-z][A-Za-z']*", pig_word, s) for i, s in enumerate(KEEP.split(text)))


def plain_guide():
    """The guide as plain text: headings in capitals, no Markdown marks."""
    lines = []
    for line in (OUT / "README.md").read_text(encoding="utf-8").splitlines():
        if line.strip().startswith("```"):
            continue
        if line.startswith("#"):
            line = line.lstrip("# ").upper()
        lines.append(line.replace("**", "").replace("`", ""))
    return "\n".join(lines) + "\n"


def make_kit():
    KIT.parent.mkdir(parents=True, exist_ok=True)
    top = "Gang Retaliation Translation Kit/"
    with zipfile.ZipFile(KIT, "w", zipfile.ZIP_DEFLATED) as z:
        # CRLF + BOM so every Windows editor shows them correctly
        z.writestr(top + "READ ME FIRST.txt", ("\ufeff" + plain_guide().replace("\n", "\r\n")).encode("utf-8"))
        for lang in LANGUAGES:
            z.write(OUT / f"GangRetaliation_{lang}.reds", top + f"GangRetaliation_{lang}.reds")
    print(f"OK: {KIT} ({KIT.stat().st_size} bytes)")


def main():
    test = len(sys.argv) == 3 and sys.argv[1] == "--piglatin"
    if len(sys.argv) > 1 and not test:
        sys.exit(__doc__)
    parts = [("DefineMenus", menu_texts()), ("DefinePhone", packed_texts()), ("DefineNicknames", nicknames())]
    body = ""
    for name, texts in parts:
        body += f"\n    private func {name}() -> Void {{\n"
        body += "".join(f'        this.Text("{k}", "{pig(v) if test else v}");\n' for k, v in texts)
        body += "    }\n"
        print(f"   {name}: {len(texts)} texts")
        for k, v in texts:
            if test and KEEP.findall(v) != KEEP.findall(pig(v)):
                sys.exit("FAILED: placeholders changed in " + k)
    body += "}\n"

    def write(path, lang):
        path.parent.mkdir(parents=True, exist_ok=True)
        head = HEADER.replace("@LANG@", lang).replace("@CODE@", LANGUAGES[lang])
        if test:
            head = head.replace("<YOUR_NAME>", "PigLatin")
        path.write_text(head + body, encoding="utf-8", newline="\n")
        print(f"OK: {path}")

    if test:
        write(Path(sys.argv[2]), "Japanese")
    else:
        for lang in LANGUAGES:
            write(OUT / f"GangRetaliation_{lang}.reds", lang)
        make_kit()


if __name__ == "__main__":
    main()
