module GangRetaliation

import Codeware.Localization.*

public class GRPhone extends ScriptableSystem {
    private let m_queue: wref<JournalNotificationQueue>;
    // 2026-11-30: reverted the title-retitle approach (back to native "Unknown Caller"/"NCPD" - simpler,
    // and that's as far as the native UI can correctly go anyway: GetLocalizedName() only ever reads a
    // name baked once into that CONTACT's own journal resource, nemeses aren't a small enumerable set we
    // could pre-author a matching real contact for the way gr_ncpd's one fixed "NCPD" contact works).
    // Personal touch instead goes into the MESSAGE BODY as a signature line, which the popup wrap below
    // can freely override per-instance. Keyed by entry ref (not path string - a ref compare is simpler
    // and doesn't need a path-reconstruction helper). Empty string = no signature for this entry (TWR/NCPD
    // messages aren't personal, so they're never registered here at all).
    // 2026-12-01 (RedFalcon: "name signatures not added to the text messages"): was an in-memory entry-ref list, so
    // only the arrival popup ever got the signature and it was gone after a reload. Now keyed by the message's journal
    // entry hash and saved with the game (persistent rejects String, so the signature is stored as a CName), and also
    // applied to the message bubble in the phone's conversation view (MessangerItemRenderer wrap below). A reused slot
    // simply overwrites its signature.
    private persistent let m_sigHashes: array<Int32>;
    private persistent let m_sigNames: array<CName>;
    // 2026-12-01 (RedFalcon: "go in order for now, but just drop the oldest"): last slot used per thread range
    // ("contact/conversation/first"), so a full range recycles only its oldest message instead of wiping the thread.
    private persistent let m_lastSlotKeys: array<CName>;
    private persistent let m_lastSlots: array<Int32>;
    // 2026-12-11 (RedFalcon: "is it possible for the bounty texts to open to the bounty its related to by pressing a
    // key?" / "same with texts from nemeses"): what each thread's NEWEST text is about, by the conversation's journal
    // hash (a thread shows all its texts in one window, so only the newest one matters).
    // kind: 1-4 = bounty text (offer / accepted / paid / failed), LinkNemesis() = Nemesis text. day = the contract's offer day.
    private persistent let m_linkThreads: array<Int32>;
    private persistent let m_linkKinds: array<Int32>;
    private persistent let m_linkIds: array<Int32>;
    private persistent let m_linkDays: array<Int32>;

    public static func LinkNemesis() -> Int32 {
        return 10;
    }

    // kind 0 = this thread's newest text isn't about anyone.
    public func SetLink(contactId: String, conversationId: String, kind: Int32, nemesisId: Int32, day: Int32) {
        let journal: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
        let thread: wref<JournalEntry> = journal.GetEntryByString("contacts/" + contactId + "/" + conversationId, "gameJournalPhoneConversation");
        if !IsDefined(thread) {
            return;
        }
        let hash: Int32 = journal.GetEntryHash(thread);
        let i: Int32 = ArrayFindFirst(this.m_linkThreads, hash);
        if i >= 0 {
            ArrayErase(this.m_linkThreads, i);
            ArrayErase(this.m_linkKinds, i);
            ArrayErase(this.m_linkIds, i);
            ArrayErase(this.m_linkDays, i);
        }
        if kind > 0 && nemesisId > 0 {
            ArrayPush(this.m_linkThreads, hash);
            ArrayPush(this.m_linkKinds, kind);
            ArrayPush(this.m_linkIds, nemesisId);
            ArrayPush(this.m_linkDays, day);
        }
    }

    // The conversation a message window shows: its journal entry is a conversation, a message or a contact (then
    // only if that contact has a single open conversation).
    private func ThreadOf(entry: wref<JournalEntry>) -> wref<JournalEntry> {
        let none: wref<JournalEntry>;
        let journal: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
        if IsDefined(entry as JournalPhoneConversation) {
            return entry;
        }
        if IsDefined(entry as JournalPhoneMessage) {
            return journal.GetParentEntry(entry);
        }
        if !IsDefined(entry as JournalContact) {
            return none;
        }
        let filter: JournalRequestStateFilter;
        filter.active = true;
        let children: array<wref<JournalEntry>>;
        journal.GetChildren(entry, filter, children);
        let thread: wref<JournalEntry>;
        for child in children {
            if IsDefined(child as JournalPhoneConversation) {
                if IsDefined(thread) {
                    return none;
                }
                thread = child;
            }
        }
        return thread;
    }

    // Index into the m_link arrays for what the message window shows, or -1: not one of ours, the mod is off, or its
    // Nemesis is gone. (A bounty text always has something to open: the board keeps paid and failed contracts.)
    private func LinkFor(entry: wref<JournalEntry>) -> Int32 {
        let settings: ref<GRSettings> = GRSettings.Get(this.GetGameInstance());
        if IsDefined(settings) && !settings.enabled {
            return -1;
        }
        let thread: wref<JournalEntry> = this.ThreadOf(entry);
        if !IsDefined(thread) {
            return -1;
        }
        let i: Int32 = ArrayFindFirst(this.m_linkThreads, GameInstance.GetJournalManager(this.GetGameInstance()).GetEntryHash(thread));
        if i < 0 || i >= ArraySize(this.m_linkKinds) || i >= ArraySize(this.m_linkIds) || i >= ArraySize(this.m_linkDays) {
            return -1;
        }
        if this.m_linkKinds[i] == GRPhone.LinkNemesis() {
            let bounties: ref<GRBounties> = GRBounties.Get(this.GetGameInstance());
            if !IsDefined(bounties) || !IsDefined(bounties.FindEntry(this.m_linkIds[i])) {
                return -1;
            }
        }
        return i;
    }

    public func HasLink(entry: wref<JournalEntry>) -> Bool {
        return this.LinkFor(entry) >= 0;
    }

    // Asks the menu to open on it. Returns the menu to open, or None.
    public func RequestLink(entry: wref<JournalEntry>) -> CName {
        let i: Int32 = this.LinkFor(entry);
        let data: ref<GRMenuData> = GRMenuData.Get(this.GetGameInstance());
        if i < 0 || !IsDefined(data) {
            return n"None";
        }
        GRLog("SMS: se abre el menu desde un mensaje (tipo " + IntToString(this.m_linkKinds[i]) + ", #" + IntToString(this.m_linkIds[i]) + ", dia " + IntToString(this.m_linkDays[i]) + ")");
        if this.m_linkKinds[i] == GRPhone.LinkNemesis() {
            data.RequestNemesisFocus(this.m_linkIds[i]);
            return n"gangretaliation_nemesis_menu";
        }
        data.RequestContractFocus(this.m_linkIds[i], this.m_linkDays[i], this.m_linkKinds[i]);
        return n"gangretaliation_bounty_menu";
    }

    private func RememberSender(entry: wref<JournalEntry>, signature: String) {
        if !IsDefined(entry) {
            return;
        }
        let hash: Int32 = GameInstance.GetJournalManager(this.GetGameInstance()).GetEntryHash(entry);
        let i: Int32 = 0;
        while i < ArraySize(this.m_sigHashes) {
            if this.m_sigHashes[i] == hash {
                this.m_sigNames[i] = StringToName(signature);
                return;
            }
            i += 1;
        }
        ArrayPush(this.m_sigHashes, hash);
        ArrayPush(this.m_sigNames, StringToName(signature));
    }

    public func LookupSender(entry: wref<JournalEntry>) -> String {
        if !IsDefined(entry) {
            return "";
        }
        let hash: Int32 = GameInstance.GetJournalManager(this.GetGameInstance()).GetEntryHash(entry);
        let i: Int32 = 0;
        while i < ArraySize(this.m_sigHashes) {
            if this.m_sigHashes[i] == hash {
                // "" is saved as the CName None, which reads back as the text "None" (it showed under every NCPD text)
                return IsNameValid(this.m_sigNames[i]) ? NameToString(this.m_sigNames[i]) : "";
            }
            i += 1;
        }
        return "";
    }

    // The gang contacts' message text ends with this second line (see build/build_gang_phones.py SIG_LINE): it makes
    // the phone size the bubble for two lines, and is replaced by the signature when drawn.
    public static func SigPlaceholder() -> String {
        return "\n ";
    }

    // The message text without the signature placeholder line.
    public static func BaseText(text: String) -> String {
        let tail: String = GRPhone.SigPlaceholder();
        if StrEndsWith(text, tail) {
            return StrLeft(text, StrLen(text) - StrLen(tail));
        }
        return text;
    }

    public static func Get(gi: GameInstance) -> ref<GRPhone> {
        return GameInstance.GetScriptableSystemsContainer(gi).Get(n"GangRetaliation.GRPhone") as GRPhone;
    }

    public func SetQueue(queue: ref<JournalNotificationQueue>) {
        this.m_queue = queue;
    }

    // 2026-12-01 (RedFalcon: per-gang contacts "for a little more personalization"; "the messages should now only
    // need to be signed by their name with their nickname"): threats (slots 1-12) and return texts (13-15) come from
    // the Nemesis's own gang contact (gr_gang_<gang>, built by build/build_gang_phones.py into
    // GangRetaliationGangPhones.archive), signed with just their name and nickname. If that contact isn't in the
    // journal (archive missing), they fall back to "Unknown number" with the old name + gang signature.
    public func SendThreat(from: String, gang: String, fallbackText: String, opt nemesisId: Int32) -> Bool {
        let contact: String = this.GangContact(gang);
        if StrLen(contact) > 0 {
            return this.SendJournalSms(contact, "gr_threats", 1, 12, from, "   - " + from, fallbackText, nemesisId);
        }
        return this.SendJournalSms("gr_unknown", "gr_threats", 1, 12, from, this.Signature(from, gang), fallbackText, nemesisId);
    }

    public func SendReturn(from: String, gang: String, fallbackText: String, opt nemesisId: Int32) -> Bool {
        let contact: String = this.GangContact(gang);
        if StrLen(contact) > 0 {
            // 2026-12-06 (RedFalcon: "gonna move to 5 return lines"): gang threads have return slots 13-17;
            // gr_unknown (Nova's journal, below) still has 13-15.
            return this.SendJournalSms(contact, "gr_threats", 13, this.HasSlot(contact, "gr_threats", 17) ? 17 : 15, from, "   - " + from, fallbackText, nemesisId);
        }
        return this.SendJournalSms("gr_unknown", "gr_threats", 13, 15, from, this.Signature(from, gang), fallbackText, nemesisId);
    }

    // "gr_gang_maelstrom" etc. if that gang's contact exists in the journal, else "".
    public func GangContact(gang: String) -> String {
        if StrLen(gang) == 0 {
            return "";
        }
        let id: String = "gr_gang_" + StrLower(gang);
        let journal: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
        return IsDefined(journal.GetEntryByString("contacts/" + id, "gameJournalContact")) ? id : "";
    }

    // 2026-12-05 (RedFalcon: the "moving tomorrow" tip showed only as a popup; "the phone should be done with unknown
    // number like the gangs used to do"): thread gr_moving on gr_unknown, built by build/build_gang_phones.py - slot
    // gangIndex * 4 + line, gang order as MOVING_GANGS there. line = 1-4. Popup only if the slot isn't in the journal.
    public func SendMoving(gang: String, line: Int32, from: String, fallbackText: String) -> Bool {
        let gangs: array<String> = ["Animals", "Barghest", "Maelstrom", "Scavengers", "SixthStreet", "TygerClaws", "Valentinos", "VoodooBoys", "Wraiths"];
        let g: Int32 = 0;
        let found: Int32 = -1;
        while g < ArraySize(gangs) {
            if Equals(gangs[g], gang) {
                found = g;
            }
            g += 1;
        }
        let slot: Int32 = found * 4 + Max(1, Min(4, line));
        if found < 0 || !this.HasSlot("gr_unknown", "gr_moving", slot) {
            GRLog("SMS: falta el hilo de mudanza en el journal, solo aviso");
            return this.SendSms(from, fallbackText);
        }
        this.ActivateSlot("gr_unknown", "gr_moving", slot, true);
        GRLog("SMS al telefono: mudanza sms_" + GRPhone.Pad(slot) + " (" + gang + ")");
        return true;
    }

    public func SendTWR(first: Int32, fallbackText: String) -> Bool {
        return this.SendJournalSms("gr_unknown", "gr_threats", first, first + 2, "TWR", "", fallbackText);
    }

    // The journal texts are fixed, so the amount paid goes on the signature line. (fallbackText already has it.)
    public func SendBounty(deducted: Bool, fallbackText: String, amount: Int32) -> Bool {
        let gi: GameInstance = this.GetGameInstance();
        let sep: String = LocalizationSystem.GetInstance(gi).GetText("GR-BountySep");
        let paid: String = "+" + GRBounties.Money(amount, sep);
        let first: Int32 = deducted ? 7 : 1;
        if !IsDefined(GameInstance.GetJournalManager(gi).GetEntryByString("contacts/gr_ncpd", "gameJournalContact")) {
            paid = "";
        }
        return this.SendJournalSms("gr_ncpd", "gr_bounty", first, deducted ? 9 : 6, "NCPD", paid, fallbackText);
    }

    // "   - Rico Alvarez (Maelstrom)" - appended to the message body as the personal touch, since the
    // native popup title can't be (see the class comment above). Empty gang = no signature (TWR/NCPD).
    private func Signature(from: String, gang: String) -> String {
        if StrLen(gang) == 0 {
            return "";
        }
        return "   - " + from + " (" + GRIntelSystem.GangLabel(gang) + ")";
    }

    private func SendJournalSms(contactId: String, conversationId: String, first: Int32, last: Int32, from: String, signature: String, fallbackText: String, opt nemesisId: Int32) -> Bool {
        let journal: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
        let contact: String = "contacts/" + contactId;
        if !IsDefined(journal.GetEntryByString(contact, "gameJournalContact")) {
            GRLog("SMS: falta el journal del mod, solo aviso");
            return this.SendSms(from, StrLen(signature) > 0 ? fallbackText + "\n\n" + signature : fallbackText);
        }
        let next: Int32 = this.NextSlot(contactId, conversationId, first, last);
        this.ActivateSlot(contactId, conversationId, next, true);
        this.SetLink(contactId, conversationId, GRPhone.LinkNemesis(), nemesisId, 0);
        let path: String = contact + "/" + conversationId + "/sms_" + GRPhone.Pad(next);
        this.RememberSender(journal.GetEntryByString(path, "gameJournalPhoneMessage"), signature);
        GRLog("SMS al telefono: sms_" + GRPhone.Pad(next) + " (" + from + ")");
        return true;
    }

    public func IsContactActive(contactId: String) -> Bool {
        let journal: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
        let entry: wref<JournalEntry> = journal.GetEntryByString("contacts/" + contactId, "gameJournalContact");
        return IsDefined(entry) && Equals(journal.GetEntryState(entry), gameJournalEntryState.Active);
    }

    public func HasThread(contactId: String, conversationId: String) -> Bool {
        let journal: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
        return IsDefined(journal.GetEntryByString("contacts/" + contactId + "/" + conversationId + "/sms_01", "gameJournalPhoneMessage"));
    }

    public func HasSlot(contactId: String, conversationId: String, slot: Int32) -> Bool {
        let journal: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
        return IsDefined(journal.GetEntryByString("contacts/" + contactId + "/" + conversationId + "/sms_" + GRPhone.Pad(slot), "gameJournalPhoneMessage"));
    }

    public func NextSlot(contactId: String, conversationId: String, first: Int32, last: Int32) -> Int32 {
        let journal: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
        let thread: String = "contacts/" + contactId + "/" + conversationId + "/sms_";
        let next: Int32 = 0;
        let i: Int32 = first;
        while i <= last && next == 0 {
            let entry: wref<JournalEntry> = journal.GetEntryByString(thread + GRPhone.Pad(i), "gameJournalPhoneMessage");
            if IsDefined(entry) && NotEquals(journal.GetEntryState(entry), gameJournalEntryState.Active) {
                next = i;
            }
            i += 1;
        }
        let key: CName = StringToName(contactId + "/" + conversationId + "/" + IntToString(first));
        let k: Int32 = 0;
        let found: Int32 = -1;
        while k < ArraySize(this.m_lastSlotKeys) {
            if Equals(this.m_lastSlotKeys[k], key) {
                found = k;
            }
            k += 1;
        }
        if next == 0 {
            // Every slot in the range is showing: recycle only the oldest one (the slot after the last one used, in
            // order), which takes that message out of the thread before it comes back as the new text.
            next = first;
            if found >= 0 && this.m_lastSlots[found] >= first && this.m_lastSlots[found] < last {
                next = this.m_lastSlots[found] + 1;
            }
            journal.ChangeEntryState(thread + GRPhone.Pad(next), "gameJournalPhoneMessage", gameJournalEntryState.Inactive, JournalNotifyOption.DoNotNotify);
            GRLog("SMS: hilo contacts/" + contactId + "/" + conversationId + " lleno, se recicla el mensaje mas viejo (sms_" + GRPhone.Pad(next) + ")");
        }
        if found >= 0 {
            this.m_lastSlots[found] = next;
        } else {
            ArrayPush(this.m_lastSlotKeys, key);
            ArrayPush(this.m_lastSlots, next);
        }
        return next;
    }

    // Hilo con ranuras en bloques de 'kinds' tipos (la ranura i es del tipo ((i - 1) % kinds) + 1, ver build_archive.py).
    // Devuelve la primera ranura del tipo pedido despues de la ultima activa, asi los mensajes siempre quedan en orden.
    // Si no queda ninguna, vacia el hilo y empieza de nuevo. 0 = la ranura no existe en el journal (archive viejo).
    public func NextKindSlot(contactId: String, conversationId: String, kind: Int32, kinds: Int32, last: Int32) -> Int32 {
        let journal: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
        let thread: String = "contacts/" + contactId + "/" + conversationId + "/sms_";
        let highest: Int32 = 0;
        let i: Int32 = 1;
        while i <= last {
            let entry: wref<JournalEntry> = journal.GetEntryByString(thread + GRPhone.Pad(i), "gameJournalPhoneMessage");
            if IsDefined(entry) && Equals(journal.GetEntryState(entry), gameJournalEntryState.Active) {
                highest = i;
            }
            i += 1;
        }
        let slot: Int32 = highest + 1;
        while slot <= last && ((slot - 1) % kinds) + 1 != kind {
            slot += 1;
        }
        if slot > last {
            i = 1;
            while i <= last {
                journal.ChangeEntryState(thread + GRPhone.Pad(i), "gameJournalPhoneMessage", gameJournalEntryState.Inactive, JournalNotifyOption.DoNotNotify);
                i += 1;
            }
            slot = kind;
            GRLog("SMS: hilo contacts/" + contactId + "/" + conversationId + " lleno, se vacia y empieza de nuevo");
        }
        if !IsDefined(journal.GetEntryByString(thread + GRPhone.Pad(slot), "gameJournalPhoneMessage")) {
            return 0;
        }
        return slot;
    }

    public func ActivateSlot(contactId: String, conversationId: String, slot: Int32, activateContact: Bool) {
        let journal: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
        let contact: String = "contacts/" + contactId;
        let conversation: String = contact + "/" + conversationId;
        let path: String = conversation + "/sms_" + GRPhone.Pad(slot);
        if activateContact {
            journal.ChangeEntryState(contact, "gameJournalContact", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
        }
        journal.ChangeEntryState(conversation, "gameJournalPhoneConversation", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
        // Force a genuine Inactive->Active transition rather than setting Active directly - if the entry's
        // underlying state already reads Active (e.g. a reused slot, or just not a fresh transition), the
        // native UI doesn't register it as new. Matches Virtual Atelier Delivery's shipped
        // NotifyAboutLastHistoryItem(), which does the same Inactive-then-Active toggle.
        journal.ChangeEntryState(path, "gameJournalPhoneMessage", gameJournalEntryState.Inactive, JournalNotifyOption.DoNotNotify);
        journal.ChangeEntryState(path, "gameJournalPhoneMessage", gameJournalEntryState.Active, JournalNotifyOption.Notify);
        // gameJournalEntryState has no "unread" value of its own - read/unread is a separate flag,
        // JournalManager.SetEntryVisited(entry, Bool). Re-fetch the entry now that it's Active and
        // explicitly mark it unvisited (RedFalcon 2026-11-21: confirmed in game).
        let entry: wref<JournalEntry> = journal.GetEntryByString(path, "gameJournalPhoneMessage");
        if IsDefined(entry) {
            journal.SetEntryVisited(entry, false);
        }
    }

    public static func Pad(i: Int32) -> String {
        return (i < 10 ? "0" : "") + IntToString(i);
    }

    public func SendSms(from: String, text: String) -> Bool {
        if !IsDefined(this.m_queue) {
            GRLog("SMS: cola de avisos no disponible");
            return false;
        }
        let view: ref<PhoneMessageNotificationViewData> = new PhoneMessageNotificationViewData();
        view.title = from;
        view.SMSText = text;
        view.text = text;
        view.animation = n"notification_phone_MSG";
        view.soundEvent = n"PhoneSmsPopup";
        view.soundAction = n"OnOpen";
        let data: gameuiGenericNotificationData;
        data.time = 8.0;
        data.widgetLibraryItemName = n"notification_message";
        data.notificationData = view;
        this.m_queue.AddNewNotificationData(data);
        GRLog("SMS de " + from + ": " + text);
        return true;
    }
}

@wrapMethod(JournalNotificationQueue)
protected cb func OnPlayerAttach(playerPuppet: ref<GameObject>) -> Bool {
    let result: Bool = wrappedMethod(playerPuppet);
    if IsDefined(playerPuppet) {
        let phone: ref<GRPhone> = GRPhone.Get(playerPuppet.GetGame());
        if IsDefined(phone) {
            phone.SetQueue(this);
        }
    }
    return result;
}

// 2026-11-30: no longer touches the popup's title (see GRPhone's class comment - the native title is a
// baked-per-contact name, "Unknown Caller"/"NCPD", and stays that way). Appends a signature line to the
// message BODY instead, re-deriving the same text+truncation ShowNotification() (vanilla, final, not
// wrapped directly here) already computed, since there's no getter to read back what it set on m_text -
// only entry.GetText()/m_maxMessageSize themselves (both accessible here) are the real source data to
// recompute from. Only fires for a journal entry GRPhone recognizes as its own with a real signature (any
// other phone message in the game, vanilla or otherwise, finds no match and is left untouched).
@wrapMethod(PhoneMessageNotificationsGameController)
protected cb func OnInitialize() -> Bool {
    let result: Bool = wrappedMethod();
    let phone: ref<GRPhone> = GRPhone.Get(this.m_player.GetGame());
    if IsDefined(phone) {
        let signature: String = phone.LookupSender(this.m_data.journalEntry);
        if StrLen(signature) > 0 {
            let entry: wref<JournalPhoneMessage> = this.m_data.journalEntry as JournalPhoneMessage;
            if IsDefined(entry) {
                // GetText() is the localization KEY (vanilla resolves it with GetLocalizedText, see
                // newHudPhoneGameController); SetText(key + anything) only shows the key's text.
                let text: String = GRPhone.BaseText(GetLocalizedText(entry.GetText()));
                if StrLen(text) > this.m_maxMessageSize {
                    text = StrLeft(text, this.m_maxMessageSize) + "...";
                }
                inkTextRef.SetText(this.m_text, text + "\n\n" + signature);
            }
        }
    }
    return result;
}

// 2026-12-01 (RedFalcon: "name signatures not added to the text messages"): the conversation view in the phone builds
// each bubble from the journal message's fixed text (MessangerItemRenderer.OnJournalEntryUpdated, vanilla
// messengerRenderers). For one of our messages with a remembered signature, append it the same way the popup does.
@wrapMethod(MessangerItemRenderer)
protected func OnJournalEntryUpdated(entry: wref<JournalEntry>, extraData: ref<IScriptable>) -> Void {
    wrappedMethod(entry, extraData);
    let message: wref<JournalPhoneMessage> = entry as JournalPhoneMessage;
    if !IsDefined(message) {
        return;
    }
    let player: ref<PlayerPuppet> = GetPlayer(GetGameInstance());
    if !IsDefined(player) {
        return;
    }
    let phone: ref<GRPhone> = GRPhone.Get(player.GetGame());
    if !IsDefined(phone) {
        return;
    }
    let signature: String = phone.LookupSender(message);
    if StrLen(signature) > 0 {
        // The bubble is sized for the journal text, which for gang contacts already has an empty second line
        // (GRPhone.SigPlaceholder); the signature replaces it. (Appending lines at draw time was clipped.)
        // 2026-12-01: GetText() is the localization key, not the text - resolve it first (sending key + signature made
        // the label show only the key's text, which is why the signature never appeared).
        inkTextRef.SetText(this.m_labelPathRef, GRPhone.BaseText(GetLocalizedText(message.GetText())) + "\n" + signature);    }
}

// The message window's own "open journal" key (vanilla: a text with a quest attached opens it in the journal), for our
// texts: opens the Bounty Board / NEMESES menu on what the thread's newest text is about.
@wrapMethod(PhoneMessagePopupGameController)
private final func SetupData() -> Void {
    wrappedMethod();
    let phone: ref<GRPhone> = GRPhone.Get(this.m_player.GetGame());
    if IsDefined(phone) && IsDefined(this.m_data) && phone.HasLink(this.m_data.journalEntry) {
        inkWidgetRef.SetVisible(this.m_hintTrack, true);
    }
}

@wrapMethod(PhoneMessagePopupGameController)
private final func HandleCommonInputActions(actionName: CName) -> Bool {
    if Equals(actionName, n"phone_open_journal") && IsDefined(this.m_data) {
        let phone: ref<GRPhone> = GRPhone.Get(this.m_player.GetGame());
        let menu: CName = IsDefined(phone) ? phone.RequestLink(this.m_data.journalEntry) : n"None";
        if NotEquals(menu, n"None") {
            this.QueueEvent(new KeepPhoneOpenWhenInHubMenuEvent());
            let evt: ref<StartHubMenuEvent> = new StartHubMenuEvent();
            evt.SetStartMenu(menu);
            this.QueueBroadcastEvent(evt);
            return true;
        }
    }
    return wrappedMethod(actionName);
}

// The hub opens a start menu by looking its name up among the vanilla menus, which don't include ours.
@wrapMethod(MenuHubLogicController)
public final func SelectMenuExternally(menuName: CName, opt submenuName: CName, opt userData: ref<IScriptable>) -> Void {
    let bounty: Bool = Equals(menuName, n"gangretaliation_bounty_menu");
    if !bounty && NotEquals(menuName, n"gangretaliation_nemesis_menu") {
        wrappedMethod(menuName, submenuName, userData);
        return;
    }
    let evt: ref<OpenMenuRequest> = new OpenMenuRequest();
    evt.m_eventData = bounty ? GRBountyMenuItem(GetGameInstance()) : GRNemesisMenuItem(GetGameInstance());
    evt.m_isMainMenu = true;
    this.QueueEvent(evt);
}
