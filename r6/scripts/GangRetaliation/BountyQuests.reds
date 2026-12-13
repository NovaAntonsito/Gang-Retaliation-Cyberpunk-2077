module GangRetaliation

// Bounty quests (RedFalcon 2026-12-12): one journal quest per accepted Bounty Board contract, up to 3 at once, from
// GangRetaliationBounties.archive (build/build_bounty_quests.py). Each slot n has:
//   quests/street_stories/gr_bounty_s<n>   title "Bounty: {0}", description
//     phase/objective_1                    "Find {0}" (hunt) / "Locate the <gang> stronghold" (boss, text from GRBounties)
//     phase/objective_2                    "Kill {0}" ("Finish off the <rank>" once V downed the target)
//   each objective has one entity pin ("marker") on $/gangretaliation/bounty/marker_<n>, so the "!" follows that marker,
//   which GRBounties moves (zone center, stronghold, or the Nemesis itself).
// The texts are set by the UI wraps in GigZone.reds (GRBounties.BountyText). JournalQuest.GetTitle is native, so screens
// we don't wrap (the small "new quest" toast) show the plain title from the archive: "Bounty". Nova's single slot gr_bounty_1 is no longer used.
// Static helpers only: the per-slot state lives in GRBounties (TickGig).
public abstract class GRBountyQuest {

    public static func Slots() -> Int32 {
        return 3;
    }

    public static func QuestPath(slot: Int32) -> String {
        return "quests/street_stories/gr_bounty_s" + IntToString(slot);
    }

    public static func PhasePath(slot: Int32) -> String {
        return GRBountyQuest.QuestPath(slot) + "/phase";
    }

    public static func ObjectivePath(slot: Int32, step: Int32) -> String {
        return GRBountyQuest.PhasePath(slot) + "/objective_" + IntToString(step);
    }

    public static func PinPath(slot: Int32, step: Int32) -> String {
        return GRBountyQuest.ObjectivePath(slot, step) + "/marker";
    }

    // Must match MARKER_REF in build/build_bounty_quests.py.
    public static func MarkerRef(slot: Int32) -> String {
        return "$/gangretaliation/bounty/marker_" + IntToString(slot);
    }

    public static func Present(journal: ref<JournalManager>) -> Bool {
        return IsDefined(journal.GetEntryByString(GRBountyQuest.ObjectivePath(1, 1), "gameJournalQuestObjective"));
    }

    public static func Marker(gi: GameInstance, slot: Int32) -> ref<GameObject> {
        return GameInstance.FindEntityByID(gi, ToEntityID(CreateNodeRef(GRBountyQuest.MarkerRef(slot)))) as GameObject;
    }

    // True when pos is one of our own quest pins (the 3 slot markers): GR's own scans for "a mission marker nearby"
    // must skip them, or a contract's pin on a hunt zone / stronghold blocks GR itself.
    public static func IsOwnMarkerAt(gi: GameInstance, pos: Vector4) -> Bool {
        let slot: Int32 = 1;
        while slot <= GRBountyQuest.Slots() {
            let marker: ref<GameObject> = GRBountyQuest.Marker(gi, slot);
            if IsDefined(marker) && Vector4.Distance2D(marker.GetWorldPosition(), pos) < 3.0 {
                return true;
            }
            slot += 1;
        }
        return false;
    }

    // True for the quest pin of one of our slots (it is attached to that slot's marker entity). Used to draw the wanted poster
    // on it: the pins use BountyHuntVariant for the gig colour, which would otherwise also bring the gig icon (RedFalcon 2026-12-12:
    // "can we not still use the poster icon? I just wanted the gig color").
    public static func IsOwnPin(gi: GameInstance, mappin: wref<IMappin>) -> Bool {
        if !IsDefined(mappin) || !mappin.IsQuestMappin() {
            return false;
        }
        let id: EntityID = mappin.GetEntityID();
        let slot: Int32 = 1;
        while slot <= GRBountyQuest.Slots() {
            if Equals(id, ToEntityID(CreateNodeRef(GRBountyQuest.MarkerRef(slot)))) {
                return true;
            }
            slot += 1;
        }
        return false;
    }

    public static func ApplyPoster(gi: GameInstance, mappin: wref<IMappin>, icon: inkImageRef) {
        if GRBountyQuest.IsOwnPin(gi, mappin) {
            inkImageRef.SetTexturePart(icon, n"bounty_hunt");
        }
    }

    public static func PlaceMarker(gi: GameInstance, slot: Int32, pos: Vector4) -> String {
        let marker: ref<GameObject> = GRBountyQuest.Marker(gi, slot);
        if !IsDefined(marker) {
            return "marcador " + IntToString(slot) + " NO encontrado (sector de GangRetaliationBounties.archive sin cargar?)";
        }
        GameInstance.GetTeleportationFacility(gi).Teleport(marker, pos, new EulerAngles());
        return "marcador " + IntToString(slot) + " en " + GRGigZone.Vec4(pos);
    }

    public static func IsActive(journal: ref<JournalManager>, slot: Int32) -> Bool {
        let entry: wref<JournalEntry> = journal.GetEntryByString(GRBountyQuest.QuestPath(slot), "gameJournalQuest");
        return IsDefined(entry) && Equals(journal.GetEntryState(entry), gameJournalEntryState.Active);
    }

    // Quest, description, phase and the step's objective + pin on; the other objective Succeeded (step 2) or Inactive.
    // loud: the quest and the shown objective notify (live accept, or a step change).
    public static func Show(journal: ref<JournalManager>, slot: Int32, step: Int32, loud: Bool) -> String {
        let active: gameJournalEntryState = gameJournalEntryState.Active;
        let dont: JournalNotifyOption = JournalNotifyOption.DoNotNotify;
        let notify: JournalNotifyOption = loud ? JournalNotifyOption.Notify : dont;
        let q: Bool = journal.ChangeEntryState(GRBountyQuest.QuestPath(slot), "gameJournalQuest", active, notify);
        let d: Bool = journal.ChangeEntryState(GRBountyQuest.QuestPath(slot) + "/description", "gameJournalQuestDescription", active, dont);
        let p: Bool = journal.ChangeEntryState(GRBountyQuest.PhasePath(slot), "gameJournalQuestPhase", active, dont);
        return "q/d/p=" + GRGigZone.Flag(q) + GRGigZone.Flag(d) + GRGigZone.Flag(p) + ", " + GRBountyQuest.SetObjectives(journal, slot, step, notify);
    }

    // Objective states for a step. Back from 2 to 1 (a located stronghold moved) puts objective_1 back to Active.
    public static func SetObjectives(journal: ref<JournalManager>, slot: Int32, step: Int32, notify: JournalNotifyOption) -> String {
        let dont: JournalNotifyOption = JournalNotifyOption.DoNotNotify;
        let o1: gameJournalEntryState = step == 1 ? gameJournalEntryState.Active : gameJournalEntryState.Succeeded;
        let o2: gameJournalEntryState = step == 2 ? gameJournalEntryState.Active : gameJournalEntryState.Inactive;
        let a: Bool = journal.ChangeEntryState(GRBountyQuest.ObjectivePath(slot, 1), "gameJournalQuestObjective", o1, step == 1 ? notify : dont);
        let b: Bool = journal.ChangeEntryState(GRBountyQuest.ObjectivePath(slot, 2), "gameJournalQuestObjective", o2, step == 2 ? notify : dont);
        let pa: Bool = journal.ChangeEntryState(GRBountyQuest.PinPath(slot, 1), "gameJournalQuestMapPin", step == 1 ? gameJournalEntryState.Active : gameJournalEntryState.Inactive, dont);
        let pb: Bool = journal.ChangeEntryState(GRBountyQuest.PinPath(slot, 2), "gameJournalQuestMapPin", step == 2 ? gameJournalEntryState.Active : gameJournalEntryState.Inactive, dont);
        return "paso " + IntToString(step) + " o1/o2/pin1/pin2=" + GRGigZone.Flag(a) + GRGigZone.Flag(b) + GRGigZone.Flag(pa) + GRGigZone.Flag(pb);
    }

    // Step change on a shown quest. Tracking only follows along when the player was already tracking this quest.
    public static func SetStep(journal: ref<JournalManager>, slot: Int32, step: Int32) -> String {
        let wasTracked: Bool = GRBountyQuest.IsTracked(journal, slot);
        let result: String = GRBountyQuest.SetObjectives(journal, slot, step, JournalNotifyOption.Notify);
        if wasTracked {
            result += ", " + GRBountyQuest.Track(journal, slot, step);
        }
        return result;
    }

    public static func Track(journal: ref<JournalManager>, slot: Int32, step: Int32) -> String {
        let objective: wref<JournalEntry> = journal.GetEntryByString(GRBountyQuest.ObjectivePath(slot, step), "gameJournalQuestObjective");
        if !IsDefined(objective) {
            return "sin objetivo para seguir";
        }
        journal.TrackEntry(objective);
        return journal.IsEntryTracked(objective) ? "seguido" : "TrackEntry no lo marco";
    }

    public static func IsTracked(journal: ref<JournalManager>, slot: Int32) -> Bool {
        let tracked: wref<JournalEntry> = journal.GetTrackedEntry();
        if !IsDefined(tracked) {
            return false;
        }
        let hash: Int32 = journal.GetEntryHash(tracked);
        let step: Int32 = 1;
        while step <= 2 {
            let objective: wref<JournalEntry> = journal.GetEntryByString(GRBountyQuest.ObjectivePath(slot, step), "gameJournalQuestObjective");
            if IsDefined(objective) && journal.GetEntryHash(objective) == hash {
                return true;
            }
            step += 1;
        }
        return false;
    }

    public static func Hide(journal: ref<JournalManager>, slot: Int32) -> String {
        let untracked: String = "no estaba seguido";
        if GRBountyQuest.IsTracked(journal, slot) {
            journal.UntrackEntry();
            untracked = "untrack";
        }
        let off: gameJournalEntryState = gameJournalEntryState.Inactive;
        let dont: JournalNotifyOption = JournalNotifyOption.DoNotNotify;
        let step: Int32 = 1;
        while step <= 2 {
            journal.ChangeEntryState(GRBountyQuest.PinPath(slot, step), "gameJournalQuestMapPin", off, dont);
            journal.ChangeEntryState(GRBountyQuest.ObjectivePath(slot, step), "gameJournalQuestObjective", off, dont);
            step += 1;
        }
        journal.ChangeEntryState(GRBountyQuest.PhasePath(slot), "gameJournalQuestPhase", off, dont);
        journal.ChangeEntryState(GRBountyQuest.QuestPath(slot) + "/description", "gameJournalQuestDescription", off, dont);
        let q: Bool = journal.ChangeEntryState(GRBountyQuest.QuestPath(slot), "gameJournalQuest", off, dont);
        return "quest " + IntToString(slot) + " Inactive=" + GRGigZone.Flag(q) + ", " + untracked;
    }

    // Which slot (1..3) an entry belongs to, or 0. part: 0 = the quest, 1 / 2 = objective_1 / objective_2.
    public static func SlotOf(journal: ref<JournalManager>, entry: wref<JournalEntry>, out part: Int32) -> Int32 {
        part = -1;
        if !IsDefined(entry) || !IsDefined(journal) {
            return 0;
        }
        let hash: Int32 = journal.GetEntryHash(entry);
        let slot: Int32 = 1;
        while slot <= GRBountyQuest.Slots() {
            let quest: wref<JournalEntry> = journal.GetEntryByString(GRBountyQuest.QuestPath(slot), "gameJournalQuest");
            if IsDefined(quest) && journal.GetEntryHash(quest) == hash {
                part = 0;
                return slot;
            }
            let step: Int32 = 1;
            while step <= 2 {
                let objective: wref<JournalEntry> = journal.GetEntryByString(GRBountyQuest.ObjectivePath(slot, step), "gameJournalQuestObjective");
                if IsDefined(objective) && journal.GetEntryHash(objective) == hash {
                    part = step;
                    return slot;
                }
                step += 1;
            }
            slot += 1;
        }
        return 0;
    }

    // UI text for an entry of ours (title, objectives), else the text unchanged. description: the quest's description text.
    public static func Fill(gi: GameInstance, entry: wref<JournalEntry>, text: String, opt description: Bool) -> String {
        let journal: ref<JournalManager> = GameInstance.GetJournalManager(gi);
        let part: Int32;
        let slot: Int32 = GRBountyQuest.SlotOf(journal, entry, part);
        if slot <= 0 {
            return text;
        }
        let bounties: ref<GRBounties> = GRBounties.Get(gi);
        if !IsDefined(bounties) {
            return text;
        }
        return bounties.BountyText(slot, description && part == 0 ? 3 : part, text);
    }
}

// Journal: gang + fixer codex tiles under a bounty quest, like a vanilla gig (RedFalcon 2026-12-12). Our quests are shared slots,
// so the links can't be baked into the .journal: they're added here for whichever contract holds the slot.
@wrapMethod(QuestDetailsPanelController)
public final func PopulateCodexLinks(objective: ref<JournalQuestObjective>) -> Void {
    wrappedMethod(objective);
    this.GRAddBountyCodexLinks(objective);
}

@addMethod(QuestDetailsPanelController)
private func GRAddBountyCodexLinks(objective: ref<JournalQuestObjective>) -> Void {
    let journal: ref<JournalManager> = this.m_journalManager;
    let part: Int32;
    let slot: Int32 = GRBountyQuest.SlotOf(journal, objective, part);
    if slot <= 0 {
        return;
    }
    let bounties: ref<GRBounties> = GRBounties.Get(GetGameInstance());
    if !IsDefined(bounties) {
        return;
    }
    let paths: array<String> = bounties.SlotCodexPaths(slot);
    for path in paths {
        let entry: wref<JournalEntry> = StrLen(path) > 0 ? journal.GetEntryByString(path, "gameJournalCodexEntry") : null;
        if !IsDefined(entry) && StrBeginsWith(path, "ep1/") {
            entry = journal.GetEntryByString(StrAfterFirst(path, "ep1/"), "gameJournalCodexEntry");
        }
        if IsDefined(entry) {
            // Same as vanilla: a linked codex entry that is still locked gets unlocked silently.
            if Equals(journal.GetEntryState(entry), gameJournalEntryState.Inactive) {
                journal.ChangeEntryStateByHash(Cast<Uint32>(journal.GetEntryHash(entry)), gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
            }
            this.SpawnCodexLink(entry, CodexUtils.GetCodexReplacementRecord(journal, entry));
            inkWidgetRef.SetVisible(this.m_codexLinkLine, true);
        } else {
            GRLog("Mision de recompensa " + IntToString(slot) + ": no se encontro la entrada del codice " + path);
        }
    }
}

// Quest list: the fixer's face on a bounty quest, like a vanilla gig (RedFalcon 2026-12-12). Vanilla only shows it when the quest data
// links to the fixer's codex entry; our slots are shared, so it's set here from the fixer who sent the contract. Only the texture
// part changes (same fixer atlas vanilla uses), and vanilla resets the row when it is reused for another quest.
@addField(SimpleQuestListItemController)
private let m_grAtlasChanged: Bool;

@wrapMethod(SimpleQuestListItemController)
private final func UpdateFixerData() -> Void {
    wrappedMethod();
    // The row's fixer icon uses avatars_tooltips.inkatlas (square crops named like the codex link images). Rogue isn't in it, so
    // her square photo mode icon (photomode_npc_icons_atlas, rogue_old, 250 px) is used, and the atlas is put back when the row
    // is reused for another quest (vanilla only ever sets the texture part). The record's own atlas (codex assets_preview*) has
    // wide 676x380 tiles, which came out stretched in the square slot (RedFalcon 2026-12-12).
    if this.m_grAtlasChanged {
        inkImageRef.SetAtlasResource(this.m_fixerIcon, r"base\\gameplay\\gui\\common\\icons\\avatars\\avatars_tooltips.inkatlas");
        this.m_grAtlasChanged = false;
        wrappedMethod();
    }
    let journal: ref<JournalManager> = this.m_data.m_journalManager;
    let part: Int32;
    let slot: Int32 = GRBountyQuest.SlotOf(journal, this.m_data.m_questData, part);
    if slot <= 0 || part != 0 {
        return;
    }
    let bounties: ref<GRBounties> = GRBounties.Get(GetGameInstance());
    if !IsDefined(bounties) {
        return;
    }
    let paths: array<String> = bounties.SlotCodexPaths(slot);
    if ArraySize(paths) < 2 || StrLen(paths[1]) == 0 {
        return;
    }
    if Equals(paths[1], "codex/characters/quests/rogue") {
        inkWidgetRef.SetVisible(this.m_fixerIcon, true);
        inkImageRef.SetAtlasResource(this.m_fixerIcon, r"base\\gameplay\\gui\\fullscreen\\photo_mode\\npcs\\photomode_npc_icons_atlas.inkatlas");
        inkImageRef.SetTexturePart(this.m_fixerIcon, n"rogue_old");
        inkWidgetRef.SetVisible(this.m_typeIcon, false);
        this.m_grAtlasChanged = true;
        return;
    }
    let entry: wref<JournalCodexEntry> = journal.GetEntryByString(paths[1], "gameJournalCodexEntry") as JournalCodexEntry;
    if !IsDefined(entry) {
        return;
    }
    let replacement: wref<JournalCodexEntry> = CodexUtils.GetCodexReplacementRecord(journal, entry);
    if IsDefined(replacement) {
        entry = replacement;
    }
    let icon: ref<UIIcon_Record> = TweakDBInterface.GetUIIconRecord(entry.GetLinkImageID());
    if !IsDefined(icon) || Equals(icon.AtlasPartName(), n"None") {
        return;
    }
    inkWidgetRef.SetVisible(this.m_fixerIcon, true);
    inkImageRef.SetTexturePart(this.m_fixerIcon, icon.AtlasPartName());
    inkWidgetRef.SetVisible(this.m_typeIcon, false);
}
