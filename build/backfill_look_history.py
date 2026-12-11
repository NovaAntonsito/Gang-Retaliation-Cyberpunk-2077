"""One-time backfill of Nemesis look history (RedFalcon, 2026-12-10).

GR records past looks in Looks.reconcile (n.lookHistory / n.lookWhy) from 1.6.3 on. This fills the history of the
looks Nemeses wore before that, from the "Nemesis: ... | antes <look> [...] <record> -> despues <look> [...] <record>"
lines in data/debug_onscreen.log ("antes" = before, "despues" = after).

  python -I build/backfill_look_history.py            dry run: prints what it would write
  python -I build/backfill_look_history.py --apply    backs up the save, then writes it (game must be closed)

Matching: name + gang, across all campaigns (a name in several campaigns: the living one wearing the last logged
look); still ambiguous or unmatched names are skipped and reported. Dead Nemeses
and ones that already have a lookHistory are skipped. A Nemesis whose last logged look isn't the one it wears now
is skipped too (the log missed a change).
"""
import json
import re
import shutil
import subprocess
import sys
from datetime import datetime
from pathlib import Path

GAME = Path(r"H:\SteamLibrary\steamapps\common\Cyberpunk 2077")
MOD = GAME / "bin/x64/plugins/cyber_engine_tweaks/mods/GangRetaliation"
SAVE = MOD / "data/gang_retaliation.json"
LOG = MOD / "data/debug_onscreen.log"
ROSTER = MOD / "modules/rosterdata.lua"
BACKUPS = Path(__file__).resolve().parent.parent / "backups"

LINE = re.compile(r"^(\S+ \S+)\s+Nemesis: (.+?) \(([^()]+)\) - (.*?) \| antes (sin look|\S+) \[[^\]]*\] (\S+)"
                  r" -> despues (sin look|\S+) \[[^\]]*\] (\S+)")
NO_LOOK = {"sin look", "random", "None", ""}


def norm_gang(g):
    g = re.sub(r"[^a-z0-9]", "", g.lower())
    return {"6thstreet": "sixthstreet", "scavs": "scavengers"}.get(g, g)


def templates():
    """record id (with or without 'Character.') -> template without .ent, from rosterdata.lua"""
    exact, patterns = {}, []
    for m in re.finditer(r'id = "([^"]+)"[^}]*?template = "([^"]+)"[^}]*?source = "([^"]+)"',
                         ROSTER.read_text(encoding="utf-8")):
        fid, tpl, src = m.group(1), m.group(2).removesuffix(".ent"), m.group(3)
        patterns.append((re.compile("^" + re.escape(fid).replace("%s", "[a-z]+") + "$"), tpl))
        exact.setdefault(src.removeprefix("Character."), tpl)

    def lookup(rec):
        rec = rec.removeprefix("Character.")
        for rx, tpl in patterns:
            if rx.match(rec):
                return tpl
        return exact.get(rec, "")
    return lookup


def why_of(events):
    if "ascenso" in events or "casco" in events:  # rank up / helmet unmask
        return "promo"
    if "cromo" in events:  # chrome gain
        return "chrome"
    return "first"


def main():
    apply = "--apply" in sys.argv
    tpl = templates()
    save = json.loads(SAVE.read_text(encoding="utf-8"))

    index = {}
    for cid, camp in save["campaigns"].items():
        for n in camp.get("nemeses", []):
            index.setdefault((n.get("name", ""), norm_gang(n.get("gang", ""))), []).append(n)

    changes = {}
    for line in LOG.read_text(encoding="utf-8", errors="replace").splitlines():
        m = LINE.match(line)
        if not m:
            continue
        name = re.sub(r' ".*"$', "", m.group(2))
        changes.setdefault((name, norm_gang(m.group(3))), []).append(m.groups())

    written, skipped = 0, []
    for key, rows in changes.items():
        hits = index.get(key, [])
        label = f"{key[0]} ({key[1]})"
        last = next((r[6] for r in reversed(rows) if r[4] != r[6]), None)
        if len(hits) > 1:
            # the same name in several campaigns: keep the living one that wears the last logged look
            hits = [h for h in hits if h.get("status") != "dead" and h.get("appearance") == last] or hits
        if len(hits) != 1:
            skipped.append(f"{label}: {'not in the save' if not hits else f'{len(hits)} matches'}")
            continue
        n = hits[0]
        if n.get("status") == "dead":
            continue
        if n.get("lookHistory"):
            skipped.append(f"#{n['id']} {label}: already has a history")
            continue
        history, why = [], "first"
        for _, _, _, events, before, before_rec, after, _ in rows:
            if before == after:
                continue
            if before not in NO_LOOK:
                history.append({"app": before, "set": tpl(before_rec), "why": why})
            why = why_of(events)
        if last is None:
            continue
        if last != n.get("appearance"):
            skipped.append(f"#{n['id']} {label}: log ends on {last}, wears {n.get('appearance')}")
            continue
        if not history and why == "first":
            continue
        print(f"#{n['id']} {label}: {len(history)} past look(s), current = {why}")
        for h in history:
            print(f"      {h['app']}  [{h['set'] or '?'}]  {h['why']}")
        if apply:
            if history:
                n["lookHistory"] = history
            n["lookWhy"] = why
        written += 1

    print(f"\n{written} Nemeses {'updated' if apply else 'would be updated'}; {len(skipped)} skipped:")
    for s in skipped:
        print("   " + s)

    if apply:
        if "Cyberpunk2077.exe" in subprocess.run(["tasklist"], capture_output=True, text=True).stdout:
            sys.exit("game is running: not writing")
        dest = BACKUPS / f"save-before-look-backfill-{datetime.now():%Y-%m-%d-%H%M%S}"
        dest.mkdir(parents=True)
        shutil.copy2(SAVE, dest / SAVE.name)
        SAVE.write_text(json.dumps(save, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
        print(f"backup: {dest}\nwritten: {SAVE}")


if __name__ == "__main__":
    main()
