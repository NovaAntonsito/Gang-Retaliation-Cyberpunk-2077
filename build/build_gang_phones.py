"""Builds archive/pc/mod/GangRetaliationGangPhones.archive: one phone contact per gang, so a Nemesis's threat and
return texts arrive from (and stay in a thread under) their own gang.

  python -I build/build_gang_phones.py

Why a separate archive: GangRetaliation.archive is Nova's (journal, menu, localization, gig markers); repacking it
risks losing content. ArchiveXL merges this second journal and second set of localization files at load
(see GangRetaliation.archive.xl). The contacts are cloned from the existing "gr_unknown" contact so every field
matches what the game already accepts.

Per gang: contact id gr_gang_<gang lowercase>, display name GR_Phone_Gang_<Gang>, one thread gr_threats with slots
sms_01..sms_17 (01-12 ambush threats, 13-17 return texts; gr_unknown itself keeps 01-15 / returns 13-15).
Each slot has its OWN localization key GR_Phone_Gang_<Gang>_Sms_NN, filled from build/gang_phone_lines.json, else
the generic line (GR_Phone_Sms_NN; slots 16-17 have no generic line of their own and reuse GR_Phone_Sms_13/14).
2026-12-06 (RedFalcon: "gonna move to 5 return lines"): slots 16-17 are cloned from the template's sms_15.

Never touches the game folder. WolvenKit.CLI is only given input/output paths (see NOTES: no unlisted options).
"""
import copy
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
MOD = HERE.parent                                     # Working/GangRetaliation
ROOT = MOD.parent.parent                              # CYBERPUNK MODS
CLI = ROOT / "Tools" / "WolvenKit.Console-10.0.0-beta.1" / "WolvenKit.CLI.exe"
SOURCE_ARCHIVE = MOD / "archive" / "pc" / "mod" / "GangRetaliation.archive"
OUT_NAME = "GangRetaliationGangPhones"
OUT_ARCHIVE = MOD / "archive" / "pc" / "mod" / f"{OUT_NAME}.archive"
LINES = HERE / "gang_phone_lines.json"
LANGS = ["en-us", "es-es", "es-mx"]
SLOTS = 17                             # per gang thread: 01-12 threats, 13-17 return texts
TEMPLATE_SLOTS = 15                    # gr_unknown's own thread (Nova's journal) has sms_01..sms_15
GENERIC_FALLBACK = {16: 13, 17: 14}    # generic line reused for slots the template has no line for
SIG_LINE = "\n\u00a0"                  # must match GRPhone.SigPlaceholder() in Phone.reds

# gang key (as used everywhere in the mod) -> display name (RedFalcon, 2026-12-01)
GANGS = {
    "SixthStreet": "6th Street Patriots",
    "Animals": "The Animals",
    "Barghest": "Barghest Peacekeeping Force",
    "Maelstrom": "Maelstrom motherfucker",
    "Scavengers": "Scavengers",
    "TygerClaws": "Tyger Claw Dynasty",
    "Valentinos": "Valentino Familia",
    "VoodooBoys": "DA V00D00 B0Y5",
    "Wraiths": "Wraith Brotherhood",
}

# 2026-12-05 (RedFalcon: "the phone should be done with unknown number like the gangs used to do"): the "moving
# tomorrow" tip goes into a new thread gr_moving on the existing gr_unknown contact. Slot (gang index * 4 + line),
# gang order = MOVING_GANGS; GRPhone.SendMoving uses the same order. The whole gr_unknown contact is copied (with its
# own threads untouched) so ArchiveXL's journal merge ends up the same whether it merges or replaces the entry.
MOVING_GANGS = ["Animals", "Barghest", "Maelstrom", "Scavengers", "SixthStreet", "TygerClaws", "Valentinos", "VoodooBoys", "Wraiths"]
MOVING_LABELS = {"Maelstrom": "Maelstrom", "TygerClaws": "Tyger Claws", "Valentinos": "Valentinos", "SixthStreet": "6th Street",
                 "Animals": "Animals", "VoodooBoys": "Voodoo Boys", "Wraiths": "Wraiths", "Scavengers": "Scavs", "Barghest": "Barghest"}
MOVING_LINES = {
    "en-us": [
        "Hey V. A little bird told me that the %s are moving their base tomorrow. Just thought you should know.",
        "Word on the street is that tomorrow the %s are finding a new home. Do with that what you will.",
        "Tomorrow is moving day for the %s. Maybe you make sure all their trucks are loaded.",
        "You don't know who I am, but I'm going straight. Tomorrow the %s are relocating. Just FYI.",
    ],
    "es": [
        "Oye, V. Un pajarito me contó que los %s mudan su base mañana. Pensé que debías saberlo.",
        "Se rumorea que mañana los %s buscan un nuevo hogar. Haz con eso lo que quieras.",
        "Mañana es día de mudanza para los %s. Capaz y aseguras que carguen bien los camiones.",
        "No sabes quién soy, pero voy a dejarlo limpio. Mañana los %s se mudan. Solo te aviso.",
    ],
}

JOURNAL_DEPOT = Path("gangretaliation/journal/gangretaliation_gangphones.journal")
LOC_DEPOT = "gangretaliation/localization/{lang}/onscreens/gangretaliation_gangphones.json"


def fail(msg):
    sys.exit("BUILD FAILED: " + msg)


def run(*args):
    r = subprocess.run([str(CLI), *[str(a) for a in args]], capture_output=True, text=True, errors="replace")
    if r.returncode != 0 or "Error" in r.stdout:
        print(r.stdout[-2000:], r.stderr[-1000:])
        fail("WolvenKit.CLI " + " ".join(str(a) for a in args[:1]) + " failed")
    return r.stdout


def find_handle(node, type_name, entry_id):
    if isinstance(node, dict):
        data = node.get("Data")
        if isinstance(data, dict) and data.get("$type") == type_name and data.get("id") == entry_id:
            return node
        for v in node.values():
            found = find_handle(v, type_name, entry_id)
            if found:
                return found
    elif isinstance(node, list):
        for v in node:
            found = find_handle(v, type_name, entry_id)
            if found:
                return found
    return None


def renumber(node, counter):
    if isinstance(node, dict):
        if "HandleId" in node:
            node["HandleId"] = str(counter[0])
            counter[0] += 1
        for v in node.values():
            renumber(v, counter)
    elif isinstance(node, list):
        for v in node:
            renumber(v, counter)


def contact_id(gang):
    return "gr_gang_" + gang.lower()


def main():
    if not CLI.is_file():
        fail(f"WolvenKit.CLI not found at {CLI}")
    overrides = json.loads(LINES.read_text(encoding="utf-8")) if LINES.is_file() else {}

    work = Path(tempfile.gettempdir()) / "gr_gangphones_build"     # system temp: no OneDrive locks
    if work.exists():
        shutil.rmtree(work)
    raw, ser, stage = work / "raw", work / "ser", work / "stage" / OUT_NAME
    for p in (raw, ser, stage):
        p.mkdir(parents=True)

    print("== extracting the template contact and generic lines from GangRetaliation.archive")
    run("extract", SOURCE_ARCHIVE, "-o", raw, "-r", r"(gangretaliation\.journal|gangretaliation\.json)$")
    run("convert", "serialize", raw / "gangretaliation/journal/gangretaliation.journal", "-o", ser)
    journal = json.loads((ser / "gangretaliation.journal.json").read_text(encoding="utf-8"))
    generic = {}
    loc_template = None
    for lang in LANGS:
        (ser / lang).mkdir()
        run("convert", "serialize", raw / f"gangretaliation/localization/{lang}/onscreens/gangretaliation.json", "-o", ser / lang)
        loc = json.loads((ser / lang / "gangretaliation.json.json").read_text(encoding="utf-8"))
        loc_template = loc_template or loc
        entries = loc["Data"]["RootChunk"]["root"]["Data"]["entries"]
        generic[lang] = {e["secondaryKey"]: e.get("femaleVariant") or e.get("maleVariant") or "" for e in entries}
        for n in range(1, TEMPLATE_SLOTS + 1):
            if not generic[lang].get(f"GR_Phone_Sms_{n:02d}"):
                fail(f"{lang}: generic line GR_Phone_Sms_{n:02d} missing")

    print("== building the journal")
    rc = journal["Data"]["RootChunk"]
    template = find_handle(rc, "gameJournalContact", "gr_unknown")
    contacts_folder = find_handle(rc, "gameJournalPrimaryFolderEntry", "contacts")
    if not template or not contacts_folder:
        fail("template contact gr_unknown or the contacts folder not found")
    new_contacts = []
    for gang in GANGS:
        h = copy.deepcopy(template)
        c = h["Data"]
        c["id"] = contact_id(gang)
        c["name"]["value"] = f"GR_Phone_Gang_{gang}"
        conv = c["entries"][0]["Data"]
        conv["id"] = "gr_threats"
        conv["title"]["value"] = f"GR_Phone_Gang_{gang}"
        msgs = [m for m in conv["entries"] if m["Data"]["id"] in {f"sms_{n:02d}" for n in range(1, TEMPLATE_SLOTS + 1)}]
        if len(msgs) != TEMPLATE_SLOTS:
            fail("template thread doesn't have sms_01..sms_15")
        last = [m for m in msgs if m["Data"]["id"] == f"sms_{TEMPLATE_SLOTS:02d}"][0]
        for n in range(TEMPLATE_SLOTS + 1, SLOTS + 1):
            extra = copy.deepcopy(last)
            extra["Data"]["id"] = f"sms_{n:02d}"
            msgs.append(extra)
        for m in msgs:
            m["Data"]["text"]["value"] = f"GR_Phone_Gang_{gang}_Sms_{m['Data']['id'][4:]}"
        conv["entries"] = msgs
        c["entries"] = [c["entries"][0]]
        new_contacts.append(h)
    unknown = copy.deepcopy(template)
    moving = copy.deepcopy(unknown["Data"]["entries"][0])
    mconv = moving["Data"]
    mconv["id"] = "gr_moving"
    sample_msg = [m for m in mconv["entries"] if m["Data"]["id"] == "sms_01"][0]
    mconv["entries"] = []
    for n in range(1, len(MOVING_GANGS) * 4 + 1):
        m = copy.deepcopy(sample_msg)
        m["Data"]["id"] = f"sms_{n:02d}"
        m["Data"]["text"]["value"] = f"GR_Phone_Moving_{n:02d}"
        mconv["entries"].append(m)
    unknown["Data"]["entries"].append(moving)
    new_contacts.append(unknown)
    contacts_folder["Data"]["entries"] = new_contacts
    root_folder = rc["entry"]["Data"]
    root_folder["entries"] = [contacts_folder]
    renumber(rc, [0])
    (ser / "out_journal").mkdir()
    jpath = ser / "out_journal" / (JOURNAL_DEPOT.name + ".json")
    jpath.write_text(json.dumps(journal, indent=2, ensure_ascii=False), encoding="utf-8")
    (stage / JOURNAL_DEPOT.parent).mkdir(parents=True)
    run("convert", "deserialize", jpath, "-o", stage / JOURNAL_DEPOT.parent)

    print("== building the localization files")
    for lang in LANGS:
        loc = copy.deepcopy(loc_template)
        sample = loc["Data"]["RootChunk"]["root"]["Data"]["entries"][0]
        entries = []
        def add(key, text):
            e = copy.deepcopy(sample)
            e["secondaryKey"], e["femaleVariant"], e["maleVariant"], e["primaryKey"] = key, text, "", "0"
            entries.append(e)
        for gang, name in GANGS.items():
            add(f"GR_Phone_Gang_{gang}", name)
            for n in range(1, SLOTS + 1):
                line = (overrides.get(lang, {}).get(gang, {}).get(f"{n:02d}")
                        or generic[lang][f"GR_Phone_Sms_{GENERIC_FALLBACK.get(n, n):02d}"])
                # 2026-12-01 (RedFalcon: "can you add a carriage return to the original text?"): a second line holding one
                # non-breaking space, so the phone sizes the bubble for two lines; Phone.reds replaces it with the
                # Nemesis's signature (a signature added only at draw time was clipped out of the one-line bubble).
                line = line.rstrip() + SIG_LINE
                add(f"GR_Phone_Gang_{gang}_Sms_{n:02d}", line)
        lines = MOVING_LINES["en-us" if lang == "en-us" else "es"]
        for g, gang in enumerate(MOVING_GANGS):
            for k, line in enumerate(lines):
                add(f"GR_Phone_Moving_{g * 4 + k + 1:02d}", line % MOVING_LABELS[gang])
        loc["Data"]["RootChunk"]["root"]["Data"]["entries"] = entries
        depot = Path(LOC_DEPOT.format(lang=lang))
        (ser / "out_loc" / lang).mkdir(parents=True)
        lpath = ser / "out_loc" / lang / (depot.name + ".json")
        lpath.write_text(json.dumps(loc, indent=2, ensure_ascii=False), encoding="utf-8")
        (stage / depot.parent).mkdir(parents=True)
        run("convert", "deserialize", lpath, "-o", stage / depot.parent)

    print("== packing")
    out = work / "out"
    out.mkdir()
    run("pack", stage, "-o", out)
    packed = out / f"{OUT_NAME}.archive"
    if not packed.is_file():
        fail("pack produced no archive")
    shutil.copy2(packed, OUT_ARCHIVE)
    print(f"OK: {OUT_ARCHIVE} ({OUT_ARCHIVE.stat().st_size} bytes)")
    for gang in GANGS:
        print(f"   {contact_id(gang):24} {GANGS[gang]}")


if __name__ == "__main__":
    main()
