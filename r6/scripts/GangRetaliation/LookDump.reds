module GangRetaliation

// 2026-12-01 (RedFalcon: "can you add the enemy look export button"): dev tool for curating looks (the chrome-upgrade
// list in modules/cyberlooks.lua, escorts in modules/escorts.lua). Begin() walks every Character record whose
// affiliation is one of our gangs (same mapping as GRDetection.GetGang) and asks Codeware's ResourceDepot to load its
// entity template; Tick() waits until every load finished (or 90 s), then Result() is one line per record:
// gang|record|rarity|defaultAppearance|visualTags(;)|templateHash|appearances(;)
// The CET debug button (init.lua) polls Tick() and writes gang_looks_export.csv.
public class GRLookDump extends ScriptableSystem {
    private let m_ids: array<String>;
    private let m_gangs: array<String>;
    private let m_rarities: array<String>;
    private let m_defaults: array<String>;
    private let m_tags: array<String>;
    private let m_tokens: array<ref<ResourceToken>>;
    private let m_active: Bool;
    private let m_done: Bool;
    private let m_started: Float;
    private let m_result: String;

    public static func Get(gi: GameInstance) -> ref<GRLookDump> {
        return GameInstance.GetScriptableSystemsContainer(gi).Get(n"GangRetaliation.GRLookDump") as GRLookDump;
    }

    private func Now() -> Float {
        return EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance()));
    }

    private static func GangOf(rec: ref<Character_Record>) -> String {
        if !IsDefined(rec) || !IsDefined(rec.Affiliation()) {
            return "";
        }
        switch rec.Affiliation().Type() {
            case gamedataAffiliation.Maelstrom: return "Maelstrom";
            case gamedataAffiliation.TygerClaws: return "TygerClaws";
            case gamedataAffiliation.Valentinos: return "Valentinos";
            case gamedataAffiliation.SixthStreet: return "SixthStreet";
            case gamedataAffiliation.Animals: return "Animals";
            case gamedataAffiliation.VoodooBoys: return "VoodooBoys";
            case gamedataAffiliation.Wraiths: return "Wraiths";
            case gamedataAffiliation.Scavengers: return "Scavengers";
            case gamedataAffiliation.Barghest: return "Barghest";
            default: return "";
        }
    }

    // Starts the export; returns how many gang records are being loaded.
    public func Begin() -> Int32 {
        ArrayClear(this.m_ids);
        ArrayClear(this.m_gangs);
        ArrayClear(this.m_rarities);
        ArrayClear(this.m_defaults);
        ArrayClear(this.m_tags);
        ArrayClear(this.m_tokens);
        this.m_result = "";
        this.m_done = false;
        let depot: ref<ResourceDepot> = GameInstance.GetResourceDepot();
        let records: array<ref<TweakDBRecord>> = TweakDBInterface.GetRecords(n"Character");
        for record in records {
            let rec: ref<Character_Record> = record as Character_Record;
            let gang: String = GRLookDump.GangOf(rec);
            if StrLen(gang) > 0 {
                ArrayPush(this.m_ids, TDBID.ToStringDEBUG(rec.GetID()));
                ArrayPush(this.m_gangs, gang);
                ArrayPush(this.m_rarities, IsDefined(rec.Rarity()) ? EnumValueToString("gamedataNPCRarity", Cast<Int64>(EnumInt(rec.Rarity().Type()))) : "");
                ArrayPush(this.m_defaults, NameToString(rec.AppearanceName()));
                let tags: String = "";
                for tag in rec.VisualTags() {
                    tags += (StrLen(tags) > 0 ? ";" : "") + NameToString(tag);
                }
                ArrayPush(this.m_tags, tags);
                ArrayPush(this.m_tokens, depot.LoadResource(rec.EntityTemplatePath()));
            }
        }
        this.m_active = true;
        this.m_started = this.Now();
        GRLog("LookDump: " + IntToString(ArraySize(this.m_ids)) + " personajes de banda, cargando plantillas");
        return ArraySize(this.m_ids);
    }

    // True once the result is ready.
    public func Tick() -> Bool {
        if !this.m_active {
            return this.m_done;
        }
        let pending: Int32 = 0;
        for token in this.m_tokens {
            if IsDefined(token) && !token.IsLoaded() && !token.IsFailed() {
                pending += 1;
            }
        }
        if pending > 0 && this.Now() - this.m_started < 90.0 {
            return false;
        }
        this.Build(pending);
        return true;
    }

    public func Progress() -> String {
        let loaded: Int32 = 0;
        for token in this.m_tokens {
            if IsDefined(token) && (token.IsLoaded() || token.IsFailed()) {
                loaded += 1;
            }
        }
        return IntToString(loaded) + "/" + IntToString(ArraySize(this.m_tokens));
    }

    private func Build(pending: Int32) {
        let out: String = "";
        let noTemplate: Int32 = 0;
        let i: Int32 = 0;
        while i < ArraySize(this.m_ids) {
            let apps: String = "";
            let hash: String = "";
            let token: ref<ResourceToken> = this.m_tokens[i];
            if IsDefined(token) && token.IsLoaded() {
                hash = ToString(token.GetHash());
                let template: ref<entEntityTemplate> = token.GetResource() as entEntityTemplate;
                if IsDefined(template) {
                    for app in template.appearances {
                        apps += (StrLen(apps) > 0 ? ";" : "") + NameToString(app.name);
                    }
                }
            }
            if StrLen(apps) == 0 {
                noTemplate += 1;
            }
            out += this.m_gangs[i] + "|" + this.m_ids[i] + "|" + this.m_rarities[i] + "|" + this.m_defaults[i] + "|" + this.m_tags[i]
                + "|" + hash + "|" + apps + "\n";
            i += 1;
        }
        this.m_result = out;
        this.m_active = false;
        this.m_done = true;
        ArrayClear(this.m_tokens);
        GRLog("LookDump: listo, " + IntToString(ArraySize(this.m_ids)) + " personajes, " + IntToString(noTemplate) + " sin apariencias, "
            + IntToString(pending) + " cargas sin terminar a los 90 s");
    }

    public func Result() -> String {
        return this.m_result;
    }
}
