# Gang Retaliation - RedFalcon working branch

## Catch-up for Nova: everything on `RedFalcon` since PR #18

PR #18 was merged into `main` on 2026-12-06 (merge commit `5f65b96`) and released as **1.6.0** (2026-12-07). The
previous catch-up (everything from PR #17 to PR #18) is in git history at `f071ff9`, and every 1.6.0 change is
summarized for players in `CHANGELOG.md`. Nothing new since then yet.

**Tags:** **[tested]** = confirmed in game by RedFalcon. **[untested]** = compiles and is deployed, but not
confirmed in game yet. Untagged items are logging, tooling or internal changes.

## Repository layout
Source tree for our changes to NovaAntonsito's Gang Retaliation (Cyberpunk 2077), laid out like the game folder
(`archive/`, `r6/`, `bin/` at the top). Same layout as the other mods in `Working/`.

- `r6/scripts/GangRetaliation/` Redscript. The files touched most on this branch:
  - `Spawner.reds`: encounters, guard AI, poses
  - `Stronghold.reds`: sites, intel, map filter
  - `StrongholdCandidates.reds`: the curated site table
  - `War.reds`: `GRTerritory`, skirmishes
  - `Detection.reds`: flee and promotion
- `r6/tweaks/GangRetaliation/` TweakXL: `intel.yaml` (map marker variants and the GANG RETALIATION filter group) and
  `roster.yaml` (our gang fighters, generated; don't edit by hand)
- `archive/pc/mod/` compiled archives (`GangRetaliationBanners.archive` = stronghold banners,
  `GangRetaliationGangPhones.archive` = per-gang phone contacts, built by `build/build_gang_phones.py`)
- `bin/x64/plugins/cyber_engine_tweaks/mods/GangRetaliation/` CET Lua (Nemesis roster, messages, settings window, debug
  tools). New: `modules/roster.lua` (member picks, record tiers), `modules/looks.lua` (look rules),
  `modules/rosterdata.lua` (generated look data)
- `build/` release script, banner atlas sources (WolvenKit project: `../../WolvenkitProjects/gangretaliation`) and
  the roster pipeline: `roster.csv` (source of truth) -> `build_roster.py` -> `roster.yaml`; `build_look_data.py` ->
  `rosterdata.lua`; `make_roster_loot.py` -> `roster_loot.json`; `build_gang_phones.py` -> the phone archive
- `docs/` diffs and change summaries
- `NOTES.md` working notes: context, design, verified facts, open items. `NOTES.es.md` is the Spanish copy and is kept
  in sync. `CLAUDE.md` is a pointer for AI assistants.
- `CHANGELOG.md` release notes. Built releases go in `../../Distribution/GangRetaliation/<version>/`.

Current version: 1.6.0 (built 2026-12-07). Nova's original zips are kept in `Other/GangRetaliation_vendor_zips/`.
