"""Builds archive/pc/mod/GangRetaliationBounties.archive: one quest per accepted Bounty Board contract (up to 3), each
with two steps and its own map marker (RedFalcon 2026-12-12).

  python -I build/build_bounty_quests.py

Contents (merged by ArchiveXL, see GangRetaliation.archive.xl):
  journal   quests/street_stories/gr_bounty_s1..s3, each: description, phase, objective_1 (Find / Locate) and
            objective_2 (Kill), both with one entity map pin on that slot's marker. Cloned from Nova's gr_bounty_1 so
            every field matches what the game already accepts; Nova's slot is left untouched (no longer used).
  sectors   gangretaliation/bounty/sectors/bounty_marker_<n>.streamingsector: one marker entity each
            ($/gangretaliation/bounty/marker_<n>), exact copies of Nova's gig_markers sector with only the node
            reference, its id hash (FNV-1a 64 of the reference) and the debug name changed. One node per sector on
            purpose: the packed node fields of a multi-node sector were not worth guessing.
  block     gangretaliation/bounty/all.streamingblock, one descriptor per sector.
  phone     contacts/<fixer>/gr_bounty_board/sms_50..sms_55 for every fixer contact (Nova's threads, merged): the
            fixer's own line when V abandons a contract (RedFalcon 2026-12-12). Same message fields as Nova's slots,
            text key GR_Phone_Fixer_Abandon_<contact>; the gr_fixers (Barghest) contact uses Mr. Hands' line.
            Must match GRBounties.SmsAbandonFirst()/SmsAbandonLast().
  text      gangretaliation_bounties.json (en-us, es-es, es-mx). {0} = the target's name, filled in by the UI wraps
            in GigZone.reds; the boss "Locate the <gang> stronghold" step text comes from Localization.reds.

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
OUT_NAME = "GangRetaliationBounties"
OUT_ARCHIVE = MOD / "archive" / "pc" / "mod" / f"{OUT_NAME}.archive"
LANGS = ["en-us", "es-es", "es-mx"]
SLOTS = 3                               # = GRBounties.MaxOpen()

JOURNAL_DEPOT = "gangretaliation/journal/gangretaliation_bounties.journal"
LOC_DEPOT = "gangretaliation/localization/{lang}/onscreens/gangretaliation_bounties.json"
SECTOR_DEPOT = "gangretaliation/bounty/sectors/bounty_marker_{n}.streamingsector"
BLOCK_DEPOT = "gangretaliation/bounty/all.streamingblock"
SOURCE_MARKER_REF = "$/gangretaliation/gig/marker_1"
PIN_VARIANT = "BountyHuntVariant"
MARKER_REF = "$/gangretaliation/bounty/marker_{n}"    # must match GRGigZone.SlotMarkerRef()

ABANDON_SLOTS = range(50, 56)          # = GRBounties.SmsAbandonFirst()..SmsAbandonLast()
FIXER_THREAD = "gr_bounty_board"
# contact -> whose line it sends (gr_fixers is Mr. Hands for Barghest contracts)
ABANDON_LINE_OF = {
    "sebastian_padre_perez": "padre", "muamar_el_capitan_reyes": "capitan", "regina_jones": "regina",
    "wakako_okada": "wakako", "rogue": "rogue", "mr_hands": "hands", "dakota_smith": "dakota", "gr_fixers": "hands",
}
# RedFalcon's lines (2026-12-12). Padre's is Proverbs 25:14, kept as written; the Spanish uses the Reina-Valera wording.
ABANDON_TEXT = {
    "en-us": {
        "padre": '"Like clouds and wind without rain is a man who boasts of a gift he does not give." The contract is cancelled. Go with God.',
        "rogue": "I don't blame ya kid. I've been through the wringer once or twice. Cancelling the contract.",
        "regina": "The streets are less safe for ordinary folks now, but I don't begrudge you stepping away. Contract cancelled.",
        "hands": "I thought I picked someone reliable and professional. Guess I'll have to look elsewhere. The contract has been cancelled.",
        "capitan": "V, you fucked up. My contact is disappointed, and I ain't too happy either. Hopefully another merc will be more reliable. Contract cancelled.",
        "dakota": "Things in the badlands can be unpredictable. I'd hoped you wouldn't be. Oh well, contract cancelled.",
        "wakako": 'There is a saying. "If you don\'t enter the tiger\'s cave, you can\'t catch its cub." Consider the contract cancelled.',
    },
    "es": {
        "padre": '"Como nubes y vientos sin lluvia, así es el hombre que se jacta de falsa liberalidad." El contrato queda cancelado. Ve con Dios.',
        "rogue": "No te culpo. Yo también me he visto entre la espada y la pared una o dos veces. Cancelo el contrato.",
        "regina": "Las calles son ahora menos seguras para la gente común, pero no te reprocho que te apartes. Contrato cancelado.",
        "hands": "Creí haber elegido a alguien fiable y profesional. Supongo que tendré que buscar en otra parte. El contrato ha sido cancelado.",
        "capitan": "V, la cagaste. Mi contacto está decepcionado, y yo tampoco estoy muy contento. Ojalá otro mercenario sea más fiable. Contrato cancelado.",
        "dakota": "En las Badlands las cosas pueden ser impredecibles. Esperaba que tú no lo fueras. En fin, contrato cancelado.",
        "wakako": 'Hay un dicho. "Si no entras en la cueva del tigre, no puedes atrapar a su cachorro." Considera el contrato cancelado.',
    },
}

TEXT = {
    "en-us": {
        "GR_Bounty_Title": "Bounty",
        "GR_Bounty_Description": "A fixer has put a price on {0}'s head.",
        "GR_Bounty_Find": "Find {0}",
        "GR_Bounty_Kill": "Eliminate {0}",
    },
    "es": {
        "GR_Bounty_Title": "Recompensa",
        "GR_Bounty_Description": "Un fixer puso precio a la cabeza de {0}.",
        "GR_Bounty_Find": "Encuentra a {0}",
        "GR_Bounty_Kill": "Elimina a {0}",
    },
}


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


def replace_strings(node, old, new):
    """Every string value equal to old becomes new (node refs, debug names); returns how many changed."""
    count = 0
    if isinstance(node, dict):
        for k, v in node.items():
            if isinstance(v, str) and v == old:
                node[k] = new
                count += 1
            else:
                count += replace_strings(v, old, new)
    elif isinstance(node, list):
        for i, v in enumerate(node):
            if isinstance(v, str) and v == old:
                node[i] = new
                count += 1
            else:
                count += replace_strings(v, old, new)
    return count


def fnv1a64(text):
    h = 0xcbf29ce484222325
    for c in text.encode("utf-8"):
        h ^= c
        h = (h * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF
    return h


def check_no_control_bytes(path):
    bad = [c for c in path.read_bytes() if c < 32 and c not in (9, 10, 13)]
    if bad:
        fail(f"{path} has control bytes {sorted(set(bad))} (a backslash escape went wrong)")


def deserialize(json_path, depot, stage):
    target = stage / Path(depot).parent
    target.mkdir(parents=True, exist_ok=True)
    run("convert", "deserialize", json_path, "-o", target)
    built = target / Path(depot).name
    if not built.is_file():
        fail(f"deserialize produced no {depot}")


def main():
    if not CLI.is_file():
        fail(f"WolvenKit.CLI not found at {CLI}")

    work = Path(tempfile.gettempdir()) / "gr_bounties_build"     # system temp: no OneDrive locks
    if work.exists():
        shutil.rmtree(work)
    raw, ser, out_json, stage = work / "raw", work / "ser", work / "json", work / "stage" / OUT_NAME
    for p in (raw, ser, out_json, stage):
        p.mkdir(parents=True)

    print("== extracting the template quest, marker sector and text from GangRetaliation.archive")
    run("extract", SOURCE_ARCHIVE, "-o", raw)
    for rel in ("journal/gangretaliation.journal", "gig/sectors/gig_markers.streamingsector", "gig/all.streamingblock"):
        run("convert", "serialize", raw / "gangretaliation" / rel, "-o", ser)
    (ser / "loc").mkdir()
    run("convert", "serialize", raw / "gangretaliation/localization/en-us/onscreens/gangretaliation.json", "-o", ser / "loc")
    journal = json.loads((ser / "gangretaliation.journal.json").read_text(encoding="utf-8"))
    sector = json.loads((ser / "gig_markers.streamingsector.json").read_text(encoding="utf-8"))
    block = json.loads((ser / "all.streamingblock.json").read_text(encoding="utf-8"))
    loc_template = json.loads((ser / "loc" / "gangretaliation.json.json").read_text(encoding="utf-8"))

    print("== building the journal")
    rc = journal["Data"]["RootChunk"]
    template = find_handle(rc, "gameJournalQuest", "gr_bounty_1")
    quests = find_handle(rc, "gameJournalPrimaryFolderEntry", "quests")
    street = find_handle(rc, "gameJournalFolderEntry", "street_stories")
    if not template or not quests or not street:
        fail("gr_bounty_1, the quests folder or street_stories not found")
    t = template["Data"]
    phase_t = [e for e in t["entries"] if e["Data"]["id"] == "phase"]
    desc_t = [e for e in t["entries"] if e["Data"]["id"] == "description"]
    if len(phase_t) != 1 or len(desc_t) != 1:
        fail("gr_bounty_1 doesn't have exactly one phase and one description")
    obj_t = [e for e in phase_t[0]["Data"]["entries"] if e["Data"]["id"] == "objective_1"]
    if len(obj_t) != 1:
        fail("gr_bounty_1/phase has no objective_1")
    marker_t = [e for e in obj_t[0]["Data"]["entries"] if e["Data"]["id"] == "marker"]
    if len(marker_t) != 1 or marker_t[0]["Data"]["reference"]["reference"]["$value"] != SOURCE_MARKER_REF:
        fail("gr_bounty_1 objective_1 has no entity marker pin on " + SOURCE_MARKER_REF)

    slots = []
    for n in range(1, SLOTS + 1):
        q = copy.deepcopy(template)
        d = q["Data"]
        d["id"] = f"gr_bounty_s{n}"
        d["title"]["value"] = "GR_Bounty_Title"
        desc = copy.deepcopy(desc_t[0])
        desc["Data"]["description"]["value"] = "GR_Bounty_Description"
        phase = copy.deepcopy(phase_t[0])
        objectives = []
        for k, key in ((1, "GR_Bounty_Find"), (2, "GR_Bounty_Kill")):
            o = copy.deepcopy(obj_t[0])
            o["Data"]["id"] = f"objective_{k}"
            o["Data"]["description"]["value"] = key
            pin = copy.deepcopy(marker_t[0])
            pin["Data"]["reference"]["reference"]["$value"] = MARKER_REF.format(n=n)
            # Gig look on the maps (RedFalcon 2026-12-12): vanilla bounty-hunt gigs use BountyHuntVariant (gig icon, gig colour,
            # "Bounty Hunt" tooltip, Gigs map filter). Nova's template pin is DefaultQuestVariant (plain side-quest look).
            pin["Data"]["mappinData"]["variant"] = PIN_VARIANT
            o["Data"]["entries"] = [pin]
            objectives.append(o)
        phase["Data"]["entries"] = objectives
        d["entries"] = [desc, phase]
        slots.append(q)
    street["Data"]["entries"] = slots
    quests["Data"]["entries"] = [street]

    # Abandon texts: copies of each fixer contact and its thread holding only the new slots (ArchiveXL merges them
    # into Nova's by path, like the quests above into street_stories). Message fields are copied from Nova's sms_01.
    contacts = find_handle(rc, "gameJournalPrimaryFolderEntry", "contacts")
    if not contacts:
        fail("contacts folder not found")
    new_contacts = []
    for contact_id in ABANDON_LINE_OF:
        c = [e for e in contacts["Data"]["entries"] if e["Data"]["id"] == contact_id]
        if len(c) != 1:
            fail(f"contact {contact_id} not found exactly once")
        c = copy.deepcopy(c[0])
        conv = [e for e in c["Data"]["entries"] if e["Data"]["id"] == FIXER_THREAD]
        if len(conv) != 1:
            fail(f"{contact_id} has no {FIXER_THREAD} thread")
        conv = conv[0]
        ids = [e["Data"]["id"] for e in conv["Data"]["entries"]]
        if "sms_01" not in ids or any(f"sms_{n:02d}" in ids for n in ABANDON_SLOTS):
            fail(f"{contact_id}/{FIXER_THREAD}: no sms_01, or an abandon slot id is already taken")
        msg_t = [e for e in conv["Data"]["entries"] if e["Data"]["id"] == "sms_01"][0]
        msgs = []
        for n in ABANDON_SLOTS:
            m = copy.deepcopy(msg_t)
            m["Data"]["id"] = f"sms_{n:02d}"
            m["Data"]["text"]["value"] = f"GR_Phone_Fixer_Abandon_{contact_id}"
            msgs.append(m)
        conv["Data"]["entries"] = msgs
        c["Data"]["entries"] = [conv]
        new_contacts.append(c)
    contacts["Data"]["entries"] = new_contacts
    rc["entry"]["Data"]["entries"] = [contacts, quests]
    renumber(rc, [0])
    jpath = out_json / (Path(JOURNAL_DEPOT).name + ".json")
    jpath.write_text(json.dumps(journal, indent=2, ensure_ascii=False), encoding="utf-8")
    deserialize(jpath, JOURNAL_DEPOT, stage)

    print("== building the marker sectors and the streaming block")
    src_hash = str(fnv1a64(SOURCE_MARKER_REF))
    descriptor_t = block["Data"]["RootChunk"]["descriptors"]
    if len(descriptor_t) != 1:
        fail("template streaming block doesn't have exactly one descriptor")
    descriptors = []
    for n in range(1, SLOTS + 1):
        s = copy.deepcopy(sector)
        ref = MARKER_REF.format(n=n)
        if replace_strings(s, SOURCE_MARKER_REF, ref) != 1:
            fail("template sector: node reference not found exactly once")
        if replace_strings(s, src_hash, str(fnv1a64(ref))) != 2:
            fail("template sector: node id hash " + src_hash + " not found in nodeData + persistentNodes")
        if replace_strings(s, "[Entity Template] gig_marker_1", f"[Entity Template] bounty_marker_{n}") != 1:
            fail("template sector: debug name not found")
        depot = SECTOR_DEPOT.format(n=n)
        spath = out_json / (Path(depot).name + ".json")
        spath.write_text(json.dumps(s, indent=2, ensure_ascii=False), encoding="utf-8")
        deserialize(spath, depot, stage)
        dsc = copy.deepcopy(descriptor_t[0])
        dsc["data"]["DepotPath"]["$value"] = depot.replace("/", "\\")
        descriptors.append(dsc)
    block["Data"]["RootChunk"]["descriptors"] = descriptors
    bpath = out_json / (Path(BLOCK_DEPOT).name + ".json")
    bpath.write_text(json.dumps(block, indent=2, ensure_ascii=False), encoding="utf-8")
    deserialize(bpath, BLOCK_DEPOT, stage)

    print("== building the localization files")
    for lang in LANGS:
        loc = copy.deepcopy(loc_template)
        sample = loc["Data"]["RootChunk"]["root"]["Data"]["entries"][0]
        entries = []
        texts = dict(TEXT["en-us" if lang == "en-us" else "es"])
        for contact_id, who in ABANDON_LINE_OF.items():
            texts[f"GR_Phone_Fixer_Abandon_{contact_id}"] = ABANDON_TEXT["en-us" if lang == "en-us" else "es"][who]
        for key, text in texts.items():
            e = copy.deepcopy(sample)
            e["secondaryKey"], e["femaleVariant"], e["maleVariant"], e["primaryKey"] = key, text, "", "0"
            entries.append(e)
        loc["Data"]["RootChunk"]["root"]["Data"]["entries"] = entries
        depot = LOC_DEPOT.format(lang=lang)
        (out_json / lang).mkdir()
        lpath = out_json / lang / (Path(depot).name + ".json")
        lpath.write_text(json.dumps(loc, indent=2, ensure_ascii=False), encoding="utf-8")
        deserialize(lpath, depot, stage)

    print("== packing")
    out = work / "out"
    out.mkdir()
    run("pack", stage, "-o", out)
    packed = out / f"{OUT_NAME}.archive"
    if not packed.is_file():
        fail("pack produced no archive")
    shutil.copy2(packed, OUT_ARCHIVE)
    print(f"OK: {OUT_ARCHIVE} ({OUT_ARCHIVE.stat().st_size} bytes)")
    for n in range(1, SLOTS + 1):
        print(f"   quests/street_stories/gr_bounty_s{n}  marker {MARKER_REF.format(n=n)}  node id {fnv1a64(MARKER_REF.format(n=n))}")
    print(f"   contacts/<{len(ABANDON_LINE_OF)} fixers>/{FIXER_THREAD}/sms_{ABANDON_SLOTS[0]}..sms_{ABANDON_SLOTS[-1]} (abandon texts)")

    print("== checking the packed archive")
    check = work / "check"
    check.mkdir()
    run("extract", OUT_ARCHIVE, "-o", check)
    found = sorted(str(p.relative_to(check)).replace("\\", "/") for p in check.rglob("*") if p.is_file())
    want = sorted([JOURNAL_DEPOT, BLOCK_DEPOT] + [SECTOR_DEPOT.format(n=n) for n in range(1, SLOTS + 1)]
                  + [LOC_DEPOT.format(lang=lang) for lang in LANGS])
    if found != want:
        fail(f"archive contents differ:\n  found {found}\n  want  {want}")
    print(f"   {len(found)} files, as expected")


if __name__ == "__main__":
    main()
