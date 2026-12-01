# Gang Retaliation - map filter, stronghold and intel work

## Changes on `RedFalcon` since the last merge to `main` (PR #16, 2026-11-24)

Three commits, not yet in a PR. Full detail is in `NOTES.md` / `NOTES.es.md` and `CHANGELOG.md`.

### 1. v1.5.7 (`d8e6bf0`, already in `CHANGELOG.md`)
- **Gang vehicle chase while V is driving.** Ambushes and raids used to be skipped in a vehicle; now a gang car
  spawns behind or beside V and gives chase, with escorts sized to its seats. It ends on a kill, on outrunning
  them (new setting **Vehicle Chase Escape Distance**, default 300 m), on a wreck, or when they bail out on foot.
- **Named interiors excluded** from ambush/raid spawns (Konpeki Plaza, Arasaka Tower floors, apartments, clinics...).
- **"Fled"/"escaped" notices** only fire once the Nemesis is really gone, not while still visible.
- History timelines scroll to the top when opened; more debug output reaches the on-screen overlay.

### 2. Pre-overhaul checkpoint (`305ca8f`)
- Fleeing **wild** (non-mod) NPCs are no longer teleported or deleted.
- The intel-100% popup is merged into one notification; new SMS a day before a **stronghold moves**.
- Gang-war skirmish spawn-clearance fix.
- New `GRTerritory` system scaffold (native per-district influence storage) - **inert, not wired up yet**; it is the
  start of moving `war.lua`'s territory simulation out of Lua.

### 3. Stronghold guard behavior overhaul (`c4a9ec9`)
Tested in game unless marked otherwise.
- **Guards spawn Neutral** and stay calm, posed and idle until they genuinely notice V (their own sight, a
  scripted sight check for blind spots, a direct hit, or a teammate within 3 m raising the alarm). The faction's
  default hostility, which used to flip them Hostile instantly, is quietly reset.
- **De-escalation:** if V breaks contact (hides or gets 50 m from the site), guards look around for 10 s, then walk
  back to their posts and pose again. A guard V actually shot holds a personal grudge (50 m from V instead of the
  site). 200 m from the site resets the stronghold and works out promotions. Once a real fight starts, the game's
  own squad behavior pulls the rest of the base in - left as native behavior on purpose.
- **Stealth:** stealth kills lead to body discovery and search; hiding works.
- **Quickhacks:** **Bait** pulls guards out of their pose. **Distract Enemies** now works: the guard the game
  highlights while aiming is released from its pose and walks to the device (we walk it there if the game doesn't),
  then returns to its post.
- **Three crash fixes** around the idle-pose system:
  - pose anchors are kept loaded, so walking up to a base no longer re-creates every anchor at once;
  - guards more than 90 m from V are taken out of their pose before the game unloads them, so walking away or
    fast-travelling can't leave a pose pointing at a guard that no longer exists;
  - new poses are rate-limited across the whole base.
- **Gangs tab:** the fallen list shows newest first.
- **Open:** Nemesis skull icons don't show when they spawn near V (raids, ambushes, gang events, loading a save
  next to a stronghold). Two attempted fixes are in the code but didn't work; next idea is our own marker definition.

---

Source tree for our changes to NovaAntonsito's Gang Retaliation (Cyberpunk 2077), laid out like the game folder
(`archive/`, `r6/`, `bin/` at the top). Same layout as the other mods in `Working/`.

- `r6/scripts/GangRetaliation/` Redscript (`Stronghold.reds`: strongholds, intel, map filter, tooltips)
- `r6/tweaks/GangRetaliation/intel.yaml` TweakXL (marker variant, filter group, extract action)
- `archive/pc/mod/` compiled archives (`GangRetaliationBanners.archive` = stronghold banners)
- `bin/x64/plugins/cyber_engine_tweaks/mods/GangRetaliation/` CET Lua
- `build/gang-logo-atlas/` scripts and sheets used to build the banner atlas (WolvenKit project: `../../WolvenkitProjects/gangretaliation`)
- `docs/` diffs and the change summary
- `NOTES.md` working notes (context, design, verified facts, open items; `NOTES.es.md` = Spanish copy, keep both in sync); `CLAUDE.md` pointer for AI assistants
- `CHANGELOG.md` release notes; built releases go in `../../Distribution/GangRetaliation/<version>/`

Current version: 1.5.7. Nova's original zips are kept in `Other/GangRetaliation_vendor_zips/`.
