module GangRetaliation

@if(ModuleExists("ModSettingsModule"))
public func GRRegisterSettingsListener(listener: ref<IScriptable>) {
    ModSettings.RegisterListenerToClass(listener);
    ModSettings.RegisterListenerToModifications(listener);
}

@if(ModuleExists("ModSettingsModule"))
public func GRUnregisterSettingsListener(listener: ref<IScriptable>) {
    ModSettings.UnregisterListenerToClass(listener);
    ModSettings.UnregisterListenerToModifications(listener);
}

// 2026-12-21 (RedFalcon: "if its at 30 then it was left at default", "just the one time, not every load"): Mod
// Settings saves every GR value on any save, so the 1.7.1 war-chance default (70) never reached players who had
// saved GR's settings before. A saved 30 is taken as the old default left alone and set to 70 through Mod Settings,
// which writes user.ini. Lua calls this once per install (flag warChance70 in gang_retaliation.json).
@if(ModuleExists("ModSettingsModule"))
public func GRMigrateWarChance(settings: ref<GRSettings>) -> Bool {
    if settings.warChancePercent != 30 {
        return false;
    }
    for category in ModSettings.GetCategories(n"GR-ModName") {
        for v in ModSettings.GetVars(n"GR-ModName", category) {
            let iv: ref<ModConfigVarInt32> = v as ModConfigVarInt32;
            if IsDefined(iv) && Equals(iv.GetName(), n"warChancePercent") {
                iv.SetValue(70);
                ModSettings.AcceptChanges();
                settings.warChancePercent = 70;
                GRLog("Ajustes: guerra nueva 30% -> 70% (valor por defecto de 1.7.1, una sola vez)");
                return true;
            }
        }
    }
    GRLog("Ajustes: no se encontro warChancePercent en Mod Settings");
    return false;
}

// 2026-12-28 (RedFalcon: "can we have the last man flee disable itself the first time it detects CE is installed but keep
// dismember on?"): Combat Evolved has its own panic, so "Last one standing flees" is turned off once through Mod Settings.
// Returns 0 = nothing to remember (no Combat Evolved), 1 = seen, nothing to change, 2 = turned off. Lua calls it until
// it returns 1 or 2, then never again (flag ceLastMan in gang_retaliation.json), so a player can turn it back on.
@if(ModuleExists("ModSettingsModule"))
public func GRLastManForCombatEvolved(settings: ref<GRSettings>) -> Int32 {
    if !GRHasCombatEvolved() {
        return 0;
    }
    if !settings.lastManFlees {
        return 1;
    }
    for category in ModSettings.GetCategories(n"GR-ModName") {
        for v in ModSettings.GetVars(n"GR-ModName", category) {
            let bv: ref<ModConfigVarBool> = v as ModConfigVarBool;
            if IsDefined(bv) && Equals(bv.GetName(), n"lastManFlees") {
                bv.SetValue(false);
                ModSettings.AcceptChanges();
                settings.lastManFlees = false;
                GRLog("Ajustes: Combat Evolved detectado, \"el ultimo en pie huye\" desactivado (una sola vez)");
                return 2;
            }
        }
    }
    GRLog("Ajustes: no se encontro lastManFlees en Mod Settings");
    return 1;
}

// Without Mod Settings nothing is saved and the player has no switch: off for this session, every session.
@if(!ModuleExists("ModSettingsModule"))
public func GRLastManForCombatEvolved(settings: ref<GRSettings>) -> Int32 {
    if GRHasCombatEvolved() {
        settings.lastManFlees = false;
    }
    return 0;
}

@if(!ModuleExists("ModSettingsModule"))
public func GRRegisterSettingsListener(listener: ref<IScriptable>) {}

@if(!ModuleExists("ModSettingsModule"))
public func GRMigrateWarChance(settings: ref<GRSettings>) -> Bool {
    return false;
}

@if(!ModuleExists("ModSettingsModule"))
public func GRUnregisterSettingsListener(listener: ref<IScriptable>) {}

// Where the NEMESES and BOUNTY BOARD buttons go in the main (hub) menu. Other mods put buttons in the same columns
// (Hot Scenes adds one above JOURNAL on hover, after ours is placed, so it can't be detected).
public enum GRMenuPlacement {
    AboveJournal = 0,
    UnderNemeses = 1,
    BottomBar = 2
}

public class GRSettings extends ScriptableSystem {
    public static func Get(gi: GameInstance) -> ref<GRSettings> {
        return GameInstance.GetScriptableSystemsContainer(gi).Get(n"GangRetaliation.GRSettings") as GRSettings;
    }

    private func OnAttach() {
        GRRegisterSettingsListener(this);
    }

    private func OnDetach() {
        GRUnregisterSettingsListener(this);
    }

    public func OnModSettingsChange() {
        GRLog("Ajustes actualizados");
    }

    public func LastManForCombatEvolved() -> Int32 {
        return GRLastManForCombatEvolved(this);
    }

    public func MigrateWarChance() -> Bool {
        return GRMigrateWarChance(this);
    }

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatGeneral")
    @runtimeProperty("ModSettings.category.order", "10")
    @runtimeProperty("ModSettings.displayName", "GR-SetEnabled")
    @runtimeProperty("ModSettings.description", "GR-SetEnabledDesc")
    public let enabled: Bool = true;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatGeneral")
    @runtimeProperty("ModSettings.category.order", "10")
    @runtimeProperty("ModSettings.displayName", "GR-SetMaxPerGang")
    @runtimeProperty("ModSettings.description", "GR-SetMaxPerGangDesc")
    @runtimeProperty("ModSettings.step", "1")
    @runtimeProperty("ModSettings.min", "3")
    @runtimeProperty("ModSettings.max", "12")
    public let maxPerGang: Int32 = 8;

    // 2026-12-30: dead Nemeses kept per gang (init.lua GR.trimFallen); 0 = all of them.
    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatGeneral")
    @runtimeProperty("ModSettings.category.order", "10")
    @runtimeProperty("ModSettings.displayName", "GR-SetMaxFallen")
    @runtimeProperty("ModSettings.description", "GR-SetMaxFallenDesc")
    @runtimeProperty("ModSettings.step", "1")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "30")
    public let maxFallen: Int32 = 20;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatGeneral")
    @runtimeProperty("ModSettings.category.order", "10")
    @runtimeProperty("ModSettings.displayName", "GR-SetIntelDropChance")
    @runtimeProperty("ModSettings.description", "GR-SetIntelDropChanceDesc")
    @runtimeProperty("ModSettings.step", "1")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "25")
    public let intelDropPercent: Int32 = 10;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatGeneral")
    @runtimeProperty("ModSettings.category.order", "10")
    @runtimeProperty("ModSettings.displayName", "GR-SetBossBar")
    @runtimeProperty("ModSettings.description", "GR-SetBossBarDesc")
    public let bossBar: Bool = true;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatGeneral")
    @runtimeProperty("ModSettings.category.order", "10")
    @runtimeProperty("ModSettings.displayName", "GR-SetMenuPlacement")
    @runtimeProperty("ModSettings.description", "GR-SetMenuPlacementDesc")
    @runtimeProperty("ModSettings.displayValues.AboveJournal", "GR-MenuPlaceJournal")
    @runtimeProperty("ModSettings.displayValues.UnderNemeses", "GR-MenuPlaceNemeses")
    @runtimeProperty("ModSettings.displayValues.BottomBar", "GR-MenuPlaceBottom")
    public let menuPlacement: GRMenuPlacement = GRMenuPlacement.AboveJournal;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatGeneral")
    @runtimeProperty("ModSettings.category.order", "10")
    @runtimeProperty("ModSettings.displayName", "GR-SetStrongholdBanner")
    @runtimeProperty("ModSettings.description", "GR-SetStrongholdBannerDesc")
    public let strongholdBanner: Bool = true;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatGeneral")
    @runtimeProperty("ModSettings.category.order", "10")
    @runtimeProperty("ModSettings.displayName", "GR-SetNotifyCenter")
    @runtimeProperty("ModSettings.description", "GR-SetNotifyCenterDesc")
    public let notifyCenter: Bool = false;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatGeneral")
    @runtimeProperty("ModSettings.category.order", "10")
    @runtimeProperty("ModSettings.displayName", "GR-SetBountySms")
    @runtimeProperty("ModSettings.description", "GR-SetBountySmsDesc")
    public let bountySms: Bool = true;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatToughness")
    @runtimeProperty("ModSettings.category.order", "15")
    // 2026-12-04 roster step 3 (RedFalcon): Nemeses are on rank-rarity records now (soldier Rare 1.5x a regular
    // ganger, lieutenant Elite 3x, boss Elite + extras 4.5x), so these are extra health on top of that: 0.5-3, default
    // 1. Renamed from healthSoldier / healthLieutenant / healthBoss so saved values (1-10, defaults 1.5 / 2.5 / 4.0,
    // which would now stack) reset to 1 once.
    @runtimeProperty("ModSettings.displayName", "GR-SetHealthSoldier")
    @runtimeProperty("ModSettings.description", "GR-SetHealthSoldierDesc")
    @runtimeProperty("ModSettings.step", "0.25")
    @runtimeProperty("ModSettings.min", "0.5")
    @runtimeProperty("ModSettings.max", "3.0")
    public let rankHealthSoldier: Float = 1.0;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatToughness")
    @runtimeProperty("ModSettings.category.order", "15")
    @runtimeProperty("ModSettings.displayName", "GR-SetHealthLieutenant")
    @runtimeProperty("ModSettings.description", "GR-SetHealthLieutenantDesc")
    @runtimeProperty("ModSettings.step", "0.25")
    @runtimeProperty("ModSettings.min", "0.5")
    @runtimeProperty("ModSettings.max", "3.0")
    public let rankHealthLieutenant: Float = 1.0;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatToughness")
    @runtimeProperty("ModSettings.category.order", "15")
    @runtimeProperty("ModSettings.displayName", "GR-SetHealthBoss")
    @runtimeProperty("ModSettings.description", "GR-SetHealthBossDesc")
    @runtimeProperty("ModSettings.step", "0.25")
    @runtimeProperty("ModSettings.min", "0.5")
    @runtimeProperty("ModSettings.max", "3.0")
    public let rankHealthBoss: Float = 1.0;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatToughness")
    @runtimeProperty("ModSettings.category.order", "15")
    @runtimeProperty("ModSettings.displayName", "GR-SetLevelMatchV")
    @runtimeProperty("ModSettings.description", "GR-SetLevelMatchVDesc")
    public let levelMatchV: Bool = false;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatToughness")
    @runtimeProperty("ModSettings.category.order", "15")
    @runtimeProperty("ModSettings.displayName", "GR-SetLevelPerRank")
    @runtimeProperty("ModSettings.description", "GR-SetLevelPerRankDesc")
    @runtimeProperty("ModSettings.step", "1")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "10")
    public let levelPerRank: Int32 = 3;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatTriggers")
    @runtimeProperty("ModSettings.category.order", "20")
    @runtimeProperty("ModSettings.displayName", "GR-SetEscapeHealth")
    @runtimeProperty("ModSettings.description", "GR-SetEscapeHealthDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "5")
    @runtimeProperty("ModSettings.max", "50")
    public let escapeHealthPercent: Int32 = 25;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatTriggers")
    @runtimeProperty("ModSettings.category.order", "20")
    @runtimeProperty("ModSettings.displayName", "GR-SetKnockoutChance")
    @runtimeProperty("ModSettings.description", "GR-SetKnockoutChanceDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "100")
    public let knockoutChancePercent: Int32 = 40;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatTriggers")
    @runtimeProperty("ModSettings.category.order", "20")
    @runtimeProperty("ModSettings.displayName", "GR-SetReturnChance")
    @runtimeProperty("ModSettings.description", "GR-SetReturnChanceDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "100")
    public let returnChancePercent: Int32 = 40;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatTriggers")
    @runtimeProperty("ModSettings.category.order", "20")
    @runtimeProperty("ModSettings.displayName", "GR-SetLastManFlees")
    @runtimeProperty("ModSettings.description", "GR-SetLastManFleesDesc")
    public let lastManFlees: Bool = true;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatTriggers")
    @runtimeProperty("ModSettings.category.order", "20")
    @runtimeProperty("ModSettings.displayName", "GR-SetFleeHealth")
    @runtimeProperty("ModSettings.description", "GR-SetFleeHealthDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "10")
    @runtimeProperty("ModSettings.max", "60")
    public let fleeHealthPercent: Int32 = 35;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatTriggers")
    @runtimeProperty("ModSettings.category.order", "20")
    @runtimeProperty("ModSettings.displayName", "GR-SetLimbLossFlees")
    @runtimeProperty("ModSettings.description", "GR-SetLimbLossFleesDesc")
    public let limbLossFlees: Bool = true;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatTriggers")
    @runtimeProperty("ModSettings.category.order", "20")
    @runtimeProperty("ModSettings.displayName", "GR-SetKillers")
    @runtimeProperty("ModSettings.description", "GR-SetKillersDesc")
    public let killersRemembered: Bool = true;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatTriggers")
    @runtimeProperty("ModSettings.category.order", "20")
    @runtimeProperty("ModSettings.displayName", "GR-SetCorpseRemoval")
    @runtimeProperty("ModSettings.description", "GR-SetCorpseRemovalDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "5")
    @runtimeProperty("ModSettings.max", "120")
    public let corpseRemovalSeconds: Int32 = 30;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatAmbush")
    @runtimeProperty("ModSettings.category.order", "30")
    @runtimeProperty("ModSettings.displayName", "GR-SetAmbushEnabled")
    @runtimeProperty("ModSettings.description", "GR-SetAmbushEnabledDesc")
    public let ambushEnabled: Bool = true;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatAmbush")
    @runtimeProperty("ModSettings.category.order", "30")
    @runtimeProperty("ModSettings.displayName", "GR-SetAmbushCooldown")
    @runtimeProperty("ModSettings.description", "GR-SetAmbushCooldownDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "5")
    @runtimeProperty("ModSettings.max", "120")
    public let ambushCooldownMinutes: Int32 = 20;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatAmbush")
    @runtimeProperty("ModSettings.category.order", "30")
    @runtimeProperty("ModSettings.displayName", "GR-SetAmbushChance")
    @runtimeProperty("ModSettings.description", "GR-SetAmbushChanceDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "5")
    @runtimeProperty("ModSettings.max", "100")
    public let ambushChancePercent: Int32 = 25;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatAmbush")
    @runtimeProperty("ModSettings.category.order", "30")
    @runtimeProperty("ModSettings.displayName", "GR-SetAmbushEscorts")
    @runtimeProperty("ModSettings.description", "GR-SetAmbushEscortsDesc")
    @runtimeProperty("ModSettings.step", "1")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "4")
    public let ambushMaxEscorts: Int32 = 2;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatAmbush")
    @runtimeProperty("ModSettings.category.order", "30")
    @runtimeProperty("ModSettings.displayName", "GR-SetAmbushSms")
    @runtimeProperty("ModSettings.description", "GR-SetAmbushSmsDesc")
    @runtimeProperty("ModSettings.step", "15")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "180")
    public let ambushSmsSeconds: Int32 = 60;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatAmbush")
    @runtimeProperty("ModSettings.category.order", "30")
    @runtimeProperty("ModSettings.displayName", "GR-SetHomeSafeDistance")
    @runtimeProperty("ModSettings.description", "GR-SetHomeSafeDistanceDesc")
    @runtimeProperty("ModSettings.step", "10")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "200")
    public let homeSafeDistance: Int32 = 60;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatAmbush")
    @runtimeProperty("ModSettings.category.order", "30")
    @runtimeProperty("ModSettings.displayName", "GR-SetVehicleChaseDistance")
    @runtimeProperty("ModSettings.description", "GR-SetVehicleChaseDistanceDesc")
    @runtimeProperty("ModSettings.step", "50")
    @runtimeProperty("ModSettings.min", "100")
    @runtimeProperty("ModSettings.max", "2000")
    public let vehicleChaseEvadeDistance: Int32 = 300;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatGig")
    @runtimeProperty("ModSettings.category.order", "40")
    @runtimeProperty("ModSettings.displayName", "GR-SetGigEnabled")
    @runtimeProperty("ModSettings.description", "GR-SetGigEnabledDesc")
    public let gigEnabled: Bool = true;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatGig")
    @runtimeProperty("ModSettings.category.order", "40")
    @runtimeProperty("ModSettings.displayName", "GR-SetGigChance")
    @runtimeProperty("ModSettings.description", "GR-SetGigChanceDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "5")
    @runtimeProperty("ModSettings.max", "100")
    public let gigChancePercent: Int32 = 50;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatHierarchy")
    @runtimeProperty("ModSettings.category.order", "50")
    @runtimeProperty("ModSettings.displayName", "GR-SetVacancyDays")
    @runtimeProperty("ModSettings.description", "GR-SetVacancyDaysDesc")
    @runtimeProperty("ModSettings.step", "1")
    @runtimeProperty("ModSettings.min", "1")
    @runtimeProperty("ModSettings.max", "7")
    public let vacancyDays: Int32 = 2;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatHierarchy")
    @runtimeProperty("ModSettings.category.order", "50")
    @runtimeProperty("ModSettings.displayName", "GR-SetFeudChance")
    @runtimeProperty("ModSettings.description", "GR-SetFeudChanceDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "100")
    public let feudChancePercent: Int32 = 25;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatHierarchy")
    @runtimeProperty("ModSettings.category.order", "50")
    @runtimeProperty("ModSettings.displayName", "GR-SetPoliceChance")
    @runtimeProperty("ModSettings.description", "GR-SetPoliceChanceDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "100")
    public let policeChancePercent: Int32 = 10;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatHierarchy")
    @runtimeProperty("ModSettings.category.order", "50")
    @runtimeProperty("ModSettings.displayName", "GR-SetRaidChance")
    @runtimeProperty("ModSettings.description", "GR-SetRaidChanceDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "100")
    public let raidChancePercent: Int32 = 10;

    // 2026-12-15 (RedFalcon: "sliders with 5% for NCPD Hunts, 10% Barghest Hunts, and 100% Militech Hunts. Then the rest
    // of the percent would mean regular on foot raids"): chance a raid by this force comes by car (StartRaidConvoy).
    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatHierarchy")
    @runtimeProperty("ModSettings.category.order", "50")
    @runtimeProperty("ModSettings.displayName", "GR-SetNcpdHunt")
    @runtimeProperty("ModSettings.description", "GR-SetNcpdHuntDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "100")
    public let ncpdHuntPercent: Int32 = 5;

    // 2026-12-15 (RedFalcon: "sliders with 5% for NCPD Hunts, 10% Barghest Hunts, and 100% Militech Hunts. Then the rest
    // of the percent would mean regular on foot raids"): chance a raid by this force comes by car (StartRaidConvoy).
    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatHierarchy")
    @runtimeProperty("ModSettings.category.order", "50")
    @runtimeProperty("ModSettings.displayName", "GR-SetBarghestHunt")
    @runtimeProperty("ModSettings.description", "GR-SetBarghestHuntDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "100")
    public let barghestHuntPercent: Int32 = 10;

    // 2026-12-15 (RedFalcon: "sliders with 5% for NCPD Hunts, 10% Barghest Hunts, and 100% Militech Hunts. Then the rest
    // of the percent would mean regular on foot raids"): chance a raid by this force comes by car (StartRaidConvoy).
    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatHierarchy")
    @runtimeProperty("ModSettings.category.order", "50")
    @runtimeProperty("ModSettings.displayName", "GR-SetMilitechHunt")
    @runtimeProperty("ModSettings.description", "GR-SetMilitechHuntDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "100")
    public let militechHuntPercent: Int32 = 100;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatWar")
    @runtimeProperty("ModSettings.category.order", "60")
    @runtimeProperty("ModSettings.displayName", "GR-SetWarChance")
    @runtimeProperty("ModSettings.description", "GR-SetWarChanceDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "100")
    // 2026-12-21 (RedFalcon: "let's do 2 at 70"): was 30 (a war every ~3.6 days); 70 with War.maxWars 2 = about one
    // every 2 days, 2 running most days. Only reaches players with no saved GR settings: Mod Settings writes every
    // value to user.ini on any save, so anyone who ever saved keeps 30 (RedFalcon's own user.ini did).
    public let warChancePercent: Int32 = 70;

    // 2026-12-20 (RedFalcon: "slider seems best, with 25/75 by default to test"): share of new wars that are turf
    // incursions (a gang already holding influence in a rival's district pushes in) vs power grabs (a gang drawn by
    // strength attacks any district of a weaker owner). Before: fixed 75% incursions, so the few districts that start
    // shared (Pacifica: Voodoo Boys + Animals) got most wars.
    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatWar")
    @runtimeProperty("ModSettings.category.order", "60")
    @runtimeProperty("ModSettings.displayName", "GR-SetWarIncursion")
    @runtimeProperty("ModSettings.description", "GR-SetWarIncursionDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "100")
    public let warIncursionPercent: Int32 = 25;

    // 2026-12-21 (RedFalcon: "15% with a 10% chance, but make it a slider"): power grabs now only reach districts next
    // to the attacker's own (War.reds AdjacencyRows); Scavengers have no real turf, so this share of their power grabs
    // ignores borders and can hit anywhere.
    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatWar")
    @runtimeProperty("ModSettings.category.order", "60")
    @runtimeProperty("ModSettings.displayName", "GR-SetWarScavAnywhere")
    @runtimeProperty("ModSettings.description", "GR-SetWarScavAnywhereDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "100")
    public let warScavAnywherePercent: Int32 = 10;

    // 2026-12-29: only does something with Night City Remembers installed (War.population in war.lua).
    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatWar")
    @runtimeProperty("ModSettings.category.order", "60")
    @runtimeProperty("ModSettings.displayName", "GR-SetWarHeadcount")
    @runtimeProperty("ModSettings.description", "GR-SetWarHeadcountDesc")
    public let warHeadcount: Bool = true;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatWar")
    @runtimeProperty("ModSettings.category.order", "60")
    @runtimeProperty("ModSettings.displayName", "GR-SetSkirmishChance")
    @runtimeProperty("ModSettings.description", "GR-SetSkirmishChanceDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "100")
    public let skirmishChancePercent: Int32 = 35;

    // 2026-12-22 (RedFalcon: make areas represent our territory control): see Streets.reds.
    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatWar")
    @runtimeProperty("ModSettings.category.order", "60")
    @runtimeProperty("ModSettings.displayName", "GR-SetStreetGangs")
    @runtimeProperty("ModSettings.description", "GR-SetStreetGangsDesc")
    public let streetGangs: Bool = true;

    // 2026-12-15 (RedFalcon: "Vehicular Gang Wars: NC - default is 5% / Dogtown - 10% / Badlands - 100%"): chance a war
    // skirmish near V is a gang convoy fight (one gang's Nemesis chased in by the other gang's cars) instead of on foot.
    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatWar")
    @runtimeProperty("ModSettings.category.order", "60")
    @runtimeProperty("ModSettings.displayName", "GR-SetVehWarCity")
    @runtimeProperty("ModSettings.description", "GR-SetVehWarCityDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "100")
    public let vehWarCityPercent: Int32 = 5;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatWar")
    @runtimeProperty("ModSettings.category.order", "60")
    @runtimeProperty("ModSettings.displayName", "GR-SetVehWarDogtown")
    @runtimeProperty("ModSettings.description", "GR-SetVehWarDogtownDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "100")
    public let vehWarDogtownPercent: Int32 = 10;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatWar")
    @runtimeProperty("ModSettings.category.order", "60")
    @runtimeProperty("ModSettings.displayName", "GR-SetVehWarBadlands")
    @runtimeProperty("ModSettings.description", "GR-SetVehWarBadlandsDesc")
    @runtimeProperty("ModSettings.step", "5")
    @runtimeProperty("ModSettings.min", "0")
    @runtimeProperty("ModSettings.max", "100")
    public let vehWarBadlandsPercent: Int32 = 100;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatHud")
    @runtimeProperty("ModSettings.category.order", "80")
    @runtimeProperty("ModSettings.displayName", "GR-SetNameplateScale")
    @runtimeProperty("ModSettings.description", "GR-SetNameplateScaleDesc")
    @runtimeProperty("ModSettings.step", "0.1")
    @runtimeProperty("ModSettings.min", "1.0")
    @runtimeProperty("ModSettings.max", "2.0")
    public let nameplateScale: Float = 1.5;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatHud")
    @runtimeProperty("ModSettings.category.order", "80")
    @runtimeProperty("ModSettings.displayName", "GR-SetFleeMark")
    @runtimeProperty("ModSettings.description", "GR-SetFleeMarkDesc")
    public let fleeMarkEnabled: Bool = true;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatHud")
    @runtimeProperty("ModSettings.category.order", "80")
    @runtimeProperty("ModSettings.displayName", "GR-SetThreatPanel")
    @runtimeProperty("ModSettings.description", "GR-SetThreatPanelDesc")
    public let threatPanelEnabled: Bool = true;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatHud")
    @runtimeProperty("ModSettings.category.order", "80")
    @runtimeProperty("ModSettings.displayName", "GR-SetThreatX")
    @runtimeProperty("ModSettings.description", "GR-SetThreatXDesc")
    @runtimeProperty("ModSettings.step", "10.0")
    @runtimeProperty("ModSettings.min", "0.0")
    @runtimeProperty("ModSettings.max", "3600.0")
    public let threatPanelX: Float = 70.0;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatHud")
    @runtimeProperty("ModSettings.category.order", "80")
    @runtimeProperty("ModSettings.displayName", "GR-SetThreatY")
    @runtimeProperty("ModSettings.description", "GR-SetThreatYDesc")
    @runtimeProperty("ModSettings.step", "10.0")
    @runtimeProperty("ModSettings.min", "0.0")
    @runtimeProperty("ModSettings.max", "2000.0")
    public let threatPanelY: Float = 380.0;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatHud")
    @runtimeProperty("ModSettings.category.order", "80")
    @runtimeProperty("ModSettings.displayName", "GR-SetThreatScale")
    @runtimeProperty("ModSettings.description", "GR-SetThreatScaleDesc")
    @runtimeProperty("ModSettings.step", "0.05")
    @runtimeProperty("ModSettings.min", "0.5")
    @runtimeProperty("ModSettings.max", "2.0")
    public let threatPanelScale: Float = 1.0;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatHud")
    @runtimeProperty("ModSettings.category.order", "80")
    @runtimeProperty("ModSettings.displayName", "GR-SetThreatOpacity")
    @runtimeProperty("ModSettings.description", "GR-SetThreatOpacityDesc")
    @runtimeProperty("ModSettings.step", "0.05")
    @runtimeProperty("ModSettings.min", "0.0")
    @runtimeProperty("ModSettings.max", "1.0")
    public let threatPanelOpacity: Float = 0.5;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatHud")
    @runtimeProperty("ModSettings.category.order", "80")
    @runtimeProperty("ModSettings.displayName", "GR-SetThreatRows")
    @runtimeProperty("ModSettings.description", "GR-SetThreatRowsDesc")
    @runtimeProperty("ModSettings.step", "1")
    @runtimeProperty("ModSettings.min", "1")
    @runtimeProperty("ModSettings.max", "10")
    public let threatPanelRows: Int32 = 6;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatDebug")
    @runtimeProperty("ModSettings.category.order", "90")
    @runtimeProperty("ModSettings.displayName", "GR-SetDebugLog")
    @runtimeProperty("ModSettings.description", "GR-SetDebugLogDesc")
    public let debugLog: Bool = false;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatDebug")
    @runtimeProperty("ModSettings.category.order", "90")
    @runtimeProperty("ModSettings.displayName", "GR-SetDistrictPanel")
    @runtimeProperty("ModSettings.description", "GR-SetDistrictPanelDesc")
    public let districtPanelEnabled: Bool = false;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatDebug")
    @runtimeProperty("ModSettings.category.order", "90")
    @runtimeProperty("ModSettings.displayName", "GR-SetDebugOnScreen")
    @runtimeProperty("ModSettings.description", "GR-SetDebugOnScreenDesc")
    public let debugOnScreen: Bool = false;

    // 2026-12-07 (RedFalcon: separate the on-screen window from the log file). Writes the same lines the
    // on-screen panel gets (same category checkboxes) to data/debug_onscreen.log, flushed per line, with or
    // without the panel showing. The panel toggle above is now display-only.
    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatDebug")
    @runtimeProperty("ModSettings.category.order", "90")
    @runtimeProperty("ModSettings.displayName", "GR-SetEventLog")
    @runtimeProperty("ModSettings.description", "GR-SetEventLogDesc")
    public let eventLog: Bool = false;

    // 2026-11-29 (user's call: separate toggle from the general debug log) - previously RefreshMappins()
    // showed every gang's stronghold mappin (and, via the same code path, a Lair-bounty contract's zone
    // pin) regardless of real intel progress whenever debugLog was on, so turning on log spam also spoiled
    // not-yet-discovered locations. Own switch now, default off.
    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatDebug")
    @runtimeProperty("ModSettings.category.order", "90")
    @runtimeProperty("ModSettings.displayName", "GR-SetRevealHiddenSites")
    @runtimeProperty("ModSettings.description", "GR-SetRevealHiddenSitesDesc")
    public let revealHiddenSites: Bool = false;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatDebug")
    @runtimeProperty("ModSettings.category.order", "90")
    @runtimeProperty("ModSettings.displayName", "GR-SetDebugOnScreenDetection")
    @runtimeProperty("ModSettings.description", "GR-SetDebugOnScreenDetectionDesc")
    public let debugOnScreenDetection: Bool = true;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatDebug")
    @runtimeProperty("ModSettings.category.order", "90")
    @runtimeProperty("ModSettings.displayName", "GR-SetDebugOnScreenSpawner")
    @runtimeProperty("ModSettings.description", "GR-SetDebugOnScreenSpawnerDesc")
    public let debugOnScreenSpawner: Bool = true;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatDebug")
    @runtimeProperty("ModSettings.category.order", "90")
    @runtimeProperty("ModSettings.displayName", "GR-SetDebugOnScreenCampaign")
    @runtimeProperty("ModSettings.description", "GR-SetDebugOnScreenCampaignDesc")
    public let debugOnScreenCampaign: Bool = true;

    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatDebug")
    @runtimeProperty("ModSettings.category.order", "90")
    @runtimeProperty("ModSettings.displayName", "GR-SetDebugOnScreenStronghold")
    @runtimeProperty("ModSettings.description", "GR-SetDebugOnScreenStrongholdDesc")
    public let debugOnScreenStronghold: Bool = true;

    // No plain label/read-only row exists in the Mod Settings framework (checked its
    // source: every ConfigVar type is an interactive Bool/Int/Float/Name/list widget).
    // This field is a no-op by design, purely to show the version at the bottom of the
    // screen; keep its displayName in sync with VERSION in build/build_release.py,
    // CHANGELOG.md and README.md whenever any of those change.
    @runtimeProperty("ModSettings.mod", "GR-ModName")
    @runtimeProperty("ModSettings.category", "GR-CatAbout")
    @runtimeProperty("ModSettings.category.order", "95")
    @runtimeProperty("ModSettings.displayName", "GR-SetVersion")
    @runtimeProperty("ModSettings.description", "GR-SetVersionDesc")
    public let aboutVersion: Bool = true;
}
