local Store = require("modules/store")
local History = require("modules/history")
local Names = require("modules/names")
local Ambush = require("modules/ambush")
local Traits = require("modules/traits")
local Hierarchy = require("modules/hierarchy")
local War = require("modules/war")
local Escorts = require("modules/escorts")
local Vehicles = require("modules/vehicles")
local Looks = require("modules/looks")
local Roster = require("modules/roster")
local RosterData = require("modules/rosterdata")

-- Keep in sync with build/build_release.py's VERSION whenever it changes (that script's check_version()
-- enforces this, along with CHANGELOG.md/README.md/Localization.reds's "Gang Retaliation vX.X.X" strings).
local VERSION = "1.8.0"

local GR = {
    -- 2026-12-15 (RedFalcon: GR Spawn Studio's car sets): the convoy car lists, read-only, for GRS. Unused by GR.
    Vehicles = Vehicles,
    dev = true, -- GR_DEV_FLAG
    overlayOpen = false,
    campaignId = 0,
    sessionToken = 0,
    lastAction = "",

    messages = {},
    messageTimer = 0,

    pendingAmbush = nil,

    gigRolled = {},

    encounterId = nil,

    dayOffset = 0,
}

local function getSystem(name)
    local container = Game.GetScriptableSystemsContainer()
    if not container then return nil end
    return container:Get(name)
end

local function text(key, fallback)
    -- GR.textCache is only set while pushMenu runs: it asks for the same ~200 texts thousands of times
    local cache = GR.textCache
    if cache then
        local value = cache[key]
        if value == nil then
            local sys = getSystem("GangRetaliation.GRSystem")
            value = sys and sys:GetText(key) or ""
            cache[key] = value
        end
        if value ~= "" and value ~= key then return value end
        return fallback or key
    end
    local sys = getSystem("GangRetaliation.GRSystem")
    if sys then
        local value = sys:GetText(key)
        if value and value ~= "" and value ~= key then return value end
    end
    return fallback or key
end

local function lang()
    return text("GR-Lang", "en")
end

Names.translate = text

local function getSettings()
    return getSystem("GangRetaliation.GRSettings")
end

local function getDetection()
    return getSystem("GangRetaliation.GRDetection")
end

local function getSpawner()
    return getSystem("GangRetaliation.GRSpawner")
end

local function debugLog(msg)
    local settings = getSettings()
    if not settings then return end
    if settings.debugLog then
        print("[GangRetaliation] " .. msg)
    end
    if settings.debugOnScreen or settings.eventLog then
        local sys = getSystem("GangRetaliation.GRSystem")
        if sys then sys:PushDebugLine(msg) end
    end
end

-- One debug line per save of the campaign file: how long the game waited for it (2026-12-30).
Store.onSaved = function(job, writeMs, bytes)
    debugLog(string.format("Guardado: %.1f ms en %d cuadros (el peor %.1f), escribir %.1f, %d KB%s", job.ms, job.frames, job.peak, writeMs,
        math.floor(bytes / 1024), job.restarts > 0 and (", empezado de nuevo " .. job.restarts) or ""))
end

-- Roster step 2 test aid (2026-12-04): one debug line per ordinary member picked (record + look).
Roster.onPick = function(gang, ids)
    for i, entry in ipairs(ids) do
        local rec, app = string.match(entry, "^Character%.(.-)#(.+)$")
        debugLog(string.format("Miembro %d/%d (%s): %s | look %s", i, #ids, gang, rec or entry, app or "-"))
    end
end

local function notify(msg)
    table.insert(GR.messages, msg)
    print("[GangRetaliation] " .. msg)
end

local function flushMessages(delta)
    GR.messageTimer = GR.messageTimer - delta
    if GR.messageTimer > 0 or #GR.messages == 0 then return end
    local det = getDetection()
    if not det then return end
    if not det:CanNotify() then
        GR.messageTimer = 1.0
        return
    end
    det:Notify(table.remove(GR.messages, 1))
    GR.messageTimer = 3.5
end

local function traitName(key)
    return text("GR-Trait-" .. key, key)
end

local function rankLabel(rank, gender)
    if rank == 3 and gender == "Female" then return text("GR-RankBossF", "Boss") end
    if rank == 3 then return text("GR-RankBoss", "Boss") end
    if rank == 2 then return text("GR-RankLieutenant", "Lieutenant") end
    return text("GR-RankSoldier", "Soldier")
end

local function getSpawner()
    return getSystem("GangRetaliation.GRSpawner")
end

local function findNemesis(id)
    for _, n in ipairs(Store.campaign(GR.campaignId).nemeses) do
        if n.id == id then return n end
    end
    return nil
end

local function labelOf(n)
    return Names.display(n, lang()) .. " (" .. Names.gangLabel(n.gang) .. ")"
end

local function fullName(n)
    if (n.rank or 1) <= 1 then return Names.display(n, lang()) end
    return rankLabel(n.rank, n.gender) .. " " .. Names.display(n, lang())
end

local function gameDay()
    local spawner = getSystem("GangRetaliation.GRSpawner")
    return (spawner and spawner:GetGameDay() or 0) + GR.dayOffset
end

local function pushTraits(n)
    if Traits.ensure(n) then Store.dirty = true end
    local sys = getSystem("GangRetaliation.GRTraits")
    if sys then sys:SetTraits(n.id, Traits.csv(n)) end
end

-- Fires the one message a deferred knockout promotion ends up showing, once processPendingReveals()
-- decides it's time (see deferOrAnnounceKnockout).
local function announceKnockout(n, limbsMissing, again)
    local label = labelOf(n)
    if again then
        if limbsMissing then
            local key = "GR-MsgAgainKnockedOutDismembered"
            local msg = string.format(text(key, "%s came to again with new chrome. They won't forget this."), label)
            notify(msg)
            History.record(key, { n.gang }, { n.name }, { label })
        else
            local key = "GR-MsgAgainKnockedOut"
            local msg = string.format(text(key, "%s came to again, vowing revenge."), label)
            notify(msg)
            History.record(key, { n.gang }, { n.name }, { label })
        end
    else
        if limbsMissing then
            local key = "GR-MsgKnockedOutDismembered"
            local msg = string.format(text(key, "%s awoke with new chrome. They won't forget this."), label)
            notify(msg)
            History.record(key, { n.gang }, { n.name }, { label })
        else
            local key = "GR-MsgKnockedOut"
            local msg = string.format(text(key, "%s staggered to their feet, vowing revenge."), label)
            notify(msg)
            History.record(key, { n.gang }, { n.name }, { label })
        end
    end
end

-- A wild (non-own-spawn) knockout promotion is recorded immediately (same as any other origin - see
-- createNemesis/updateNemesis) but the player isn't told yet, and the Nemesis stays off the roster
-- (pushMenu) until the reveal: V wouldn't actually know this particular mook got recruited, and by the
-- time 6 in-game hours pass nobody's tracking which one it was anyway, so there's no need to keep
-- watching the body for a behead/despawn - a plain timer is enough. If they die for real before the
-- reveal (confirmed or otherwise), n.status == "dead" already guards it off below - the death message
-- from processDeaths() covers that case and the reveal just never fires.
local function deferOrAnnounceKnockout(n, limbsMissing, again)
    n.pendingReveal = true
    n.revealDay = gameDay() + 0.25
    n.pendingLimbsMissing = limbsMissing
    n.pendingAgain = again
    Store.dirty = true
end

local function updateNemesis(evt)
    local n = findNemesis(evt.nemesisId)
    if not n or n.status == "dead" then return end
    n.encounters = (n.encounters or 1) + 1
    n.health = evt.health
    n.pos = { x = evt.posX, y = evt.posY, z = evt.posZ }

    n.escapes = (n.escapes or 0) + 1
    n.escapedDay = gameDay()
    -- 2026-12-04 (RedFalcon): only a defeat (fled / knocked out) sends a Nemesis to rest away from the stronghold;
    -- one who escaped or chased V off ("escaped") can be back at once.
    if evt.origin == "fled" or evt.origin == "fleddismembered" or evt.origin == "knockedout" then n.restDay = gameDay() end
    -- 2026-11-30 (user's call: "protecting a stronghold is important so more points") - holding off V at
    -- a stronghold again is worth more than a generic repeat fled/knockedout/escaped encounter (2).
    local repeatHeldOffAtStronghold = evt.atStronghold and evt.origin ~= "fled" and evt.origin ~= "fleddismembered" and evt.origin ~= "knockedout"
    Hierarchy.addRenown(n, repeatHeldOffAtStronghold and 3 or 2)
    Traits.ensure(n)
    Traits.grow(n)
    -- 2026-12-04 roster step 4: a limb loss is +1 chrome; the look pass (Looks.reconcile) picks the new look.
    if evt.limbsMissing then Looks.addChrome(n, "miembro perdido") end

    -- Mirrors createNemesis's origin branching below - this used to always say "escaped you again"
    -- regardless of evt.origin, which was wrong for a recaptured knockout (the body is still right
    -- there, not gone) and confusing when followed moments later by an actual kill. The knockedout
    -- case is further deferred rather than shown immediately - see deferOrAnnounceKnockout.
    local label = labelOf(n)
    if evt.origin == "fled" or evt.origin == "fleddismembered" then
        if evt.limbsMissing then
            local key = "GR-MsgAgainFledDismembered"
            local msg = string.format(text(key, "%s ran from you again, injured. They will come back for you."), label)
            notify(msg)
            History.record(key, { n.gang }, { n.name }, { label })
        else
            local key = "GR-MsgAgainFled"
            local msg = string.format(text(key, "%s ran from you again. They will come back for you."), label)
            notify(msg)
            History.record(key, { n.gang }, { n.name }, { label })
        end
    elseif evt.origin == "knockedout" then
        -- Own-spawns are also tracked by GRSpawner.CheckNeutralized(), which records this same
        -- knockout as a death and lets processDeaths() announce it ("is dead... for now", or
        -- "For good this time" if beheaded first) - skip the toast here so it isn't duplicated.
        if not evt.ownSpawn then
            deferOrAnnounceKnockout(n, evt.limbsMissing, true)
        end
    elseif evt.atStronghold then
        -- 2026-11-30 (user's call: "let's change the wording of it for a stronghold though, as its not
        -- an actual escape") - a mook holding their ground at their own gang's stronghold isn't "escaping"
        -- V, they successfully defended it and earned a promotion for it.
        if evt.limbsMissing then
            local key = "GR-MsgAgainEscapedStrongholdDismembered"
            local msg = string.format(text(key, "%s has forced you to turn tail. They have earned more chrome and more accolades. They vow to tear you to pieces."), label)
            notify(msg)
            History.record(key, { n.gang }, { n.name }, { label })
        else
            local key = "GR-MsgAgainEscapedStronghold"
            local msg = string.format(text(key, "%s chased you off like the scared mouse that you are. They are moving up the ranks and keeping their eye on you."), label)
            notify(msg)
            History.record(key, { n.gang }, { n.name }, { label })
        end
    else
        if evt.limbsMissing then
            local key = "GR-MsgAgainEscapedDismembered"
            local msg = string.format(text(key, "%s escaped you again. They are injured but getting stronger."), label)
            notify(msg)
            History.record(key, { n.gang }, { n.name }, { label })
        else
            local key = "GR-MsgAgainEscaped"
            local msg = string.format(text(key, "%s escaped you again. They are getting stronger."), label)
            notify(msg)
            History.record(key, { n.gang }, { n.name }, { label })
        end
    end
    Store.dirty = true
    Store.save()
end

local function createNemesis(evt)
    if evt.nemesisId and evt.nemesisId > 0 then
        updateNemesis(evt)
        return
    end

    local gang = evt.gang
    local settings = getSettings()
    local maxPerGang = settings and settings.maxPerGang or 8

    if Store.countAlive(GR.campaignId, gang) >= maxPerGang then
        debugLog(string.format(text("GR-MsgGangFull", "%s already has its maximum of Nemeses."), Names.gangLabel(gang)))
        return
    end

    local taken = Hierarchy.takenNames(Store.campaign(GR.campaignId), gang)
    -- 2026-12-04 roster step 4: gender from the record body (_wa/_wb female); the game's value (often "None") only
    -- for a record without one. Fixes female Nemeses getting male names.
    local gender = Looks.genderOf(evt.recordID, evt.appearance)
    if not gender then gender = (evt.gender == "Female" or evt.gender == "Male") and evt.gender or "Male" end
    local name, titleEn, titleEs = Names.generate(gang, gender, evt.origin, taken)
    local nemesis = Store.addNemesis(GR.campaignId, {
        name = name,
        titleEn = titleEn,
        titleEs = titleEs,
        gang = gang,
        rank = 1,
        origin = evt.origin,
        status = "alive",
        encounters = 1,
        recordID = evt.recordID,
        appearance = evt.appearance,
        gender = gender,
        health = evt.health,
        pos = { x = evt.posX, y = evt.posY, z = evt.posZ },
        created = os.time(),
        escapedDay = gameDay(),
        restDay = (evt.origin == "fled" or evt.origin == "fleddismembered" or evt.origin == "knockedout") and gameDay() or nil,
        recruitDay = evt.origin == "killedv" and gameDay() or nil,
        traits = {},
    })
    Traits.ensure(nemesis)
    if evt.limbsMissing then Looks.addChrome(nemesis, "miembro perdido") end
    Store.save()
    -- 2026-12-11: lets GRDetection take this promotion back if V puts the body in a trunk (see processDeaths).
    if evt.origin == "knockedout" then
        local det = getDetection()
        if det then det:LinkPromotion(evt, nemesis.id) end
    end

    local label = Names.display(nemesis, lang()) .. " (" .. Names.gangLabel(gang) .. ")"
    if evt.origin == "killedv" then
        local key = "GR-MsgKilledV"
        notify(string.format(text(key, "%s flatlined you. They have been given a title and are tasked with finishing you again."), label))
        History.record(key, { gang }, { nemesis.name }, { label })
        return nemesis
    end
    if evt.origin == "fled" or evt.origin == "fleddismembered" then
        if evt.limbsMissing then
            local key = "GR-MsgFledDismembered"
            local msg = string.format(text(key, "%s ran away injured. They will come back for you."), label)
            notify(msg)
            History.record(key, { gang }, { nemesis.name }, { label })
        else
            local key = "GR-MsgFled"
            local msg = string.format(text(key, "%s ran away. They will come back for you."), label)
            notify(msg)
            History.record(key, { gang }, { nemesis.name }, { label })
        end
    elseif evt.origin == "knockedout" then
        -- See updateNemesis: own-spawns let processDeaths() be the sole announcer.
        if not evt.ownSpawn then
            deferOrAnnounceKnockout(nemesis, evt.limbsMissing, false)
        end
    elseif evt.atStronghold then
        -- 2026-11-30 (user's call: "let's change the wording of it for a stronghold though, as its not
        -- an actual escape" / "protecting a stronghold is important so more points") - a mook holding
        -- their ground at their own gang's stronghold isn't "escaping" V, they successfully defended it
        -- and earned a promotion for it - worth more renown than a generic promotion (0 otherwise, no
        -- explicit grant below for the other origins in this function).
        Hierarchy.addRenown(nemesis, 2)
        if evt.chasedOff then
            -- 2026-12-01 (RedFalcon): V hid out of an ambush/chase - a brand-new Nemesis gets its own "ran you
            -- out of town" wording (existing Nemeses keep "chased you off"), not the stronghold "held you off".
            local key = evt.limbsMissing and "GR-MsgChasedOffDismembered" or "GR-MsgChasedOff"
            local fallback = evt.limbsMissing
                and "Despite losing a limb, %s chased you away. They have earned new chrome and a seat at the table."
                or "%s ran you out of town. They look forward to running you through next time."
            notify(string.format(text(key, fallback), label))
            History.record(key, { gang }, { nemesis.name }, { label })
        elseif evt.limbsMissing then
            local key = "GR-MsgEscapedStrongholdDismembered"
            local msg = string.format(text(key, "%s successfully held you off despite losing a limb and has been recognized with some new chrome. They plan on taking one of yours in return."), label)
            notify(msg)
            History.record(key, { gang }, { nemesis.name }, { label })
        else
            local key = "GR-MsgEscapedStronghold"
            local msg = string.format(text(key, "%s successfully held you off and has been recognized with some new chrome. They'll be back to finish the job."), label)
            notify(msg)
            History.record(key, { gang }, { nemesis.name }, { label })
        end
    else
        if evt.limbsMissing then
            local key = "GR-MsgEscapedDismembered"
            local msg = string.format(text(key, "%s got away missing a limb. They will remember you."), label)
            notify(msg)
            History.record(key, { gang }, { nemesis.name }, { label })
        else
            local key = "GR-MsgEscaped"
            local msg = string.format(text(key, "%s got away wounded. They will remember you."), label)
            notify(msg)
            History.record(key, { gang }, { nemesis.name }, { label })
        end
    end
end

-- 2027-01-01 (RedFalcon): whoever kills V is recruited at the normal renown ("being recruited is their reward"), or
-- gains 3 renown if already a Nemesis, at most once per game day. The death is written to the data file at once, because
-- V is about to load a save from before it; applyKilledBy rewards it after that load, with the loaded save's day.
local KILLED_V_RENOWN = 3
local KILLED_V_KEYS = 200 -- newest kept: people already recruited for it, so a reload can't recruit them twice

local function noteKilledBy()
    local det = getDetection()
    local evt = det and det:TakeKilledV()
    if not evt then return end
    local campaign = Store.ensureCampaign(GR.campaignId)
    campaign.killedBy = campaign.killedBy or {}
    table.insert(campaign.killedBy, {
        origin = "killedv", nemesisId = evt.nemesisId, gang = evt.gang, recordID = evt.recordID, appearance = evt.appearance,
        gender = evt.gender, health = evt.health, posX = evt.posX, posY = evt.posY, posZ = evt.posZ,
        key = evt.entityKey, session = GR.sessionToken,
    })
    Store.dirty = true
    local saved = Store.saveNow()
    debugLog(string.format("V ha muerto: anotado %s %s (Nemesis #%d), se aplica al cargar (guardado=%s)", evt.gang, evt.recordID, evt.nemesisId, tostring(saved)))
end

local function rewardKiller(campaign, note)
    if (note.nemesisId or 0) > 0 then
        local n = findNemesis(note.nemesisId)
        if not n or n.status == "dead" then
            debugLog("V ha muerto: el Nemesis #" .. tostring(note.nemesisId) .. " ya no vive, sin renombre")
            return
        end
        local today = math.floor(gameDay())
        if n.killedVDay == today then
            debugLog(string.format("V ha muerto: %s ya gano renombre por esto hoy (dia %d)", labelOf(n), today))
            return
        end
        n.killedVDay = today
        Hierarchy.addRenown(n, KILLED_V_RENOWN)
        GR.hierarchyNow = true -- the new renown may be enough for an open seat
        local label = labelOf(n)
        local key = "GR-MsgAgainKilledV"
        notify(string.format(text(key, "You were taken down by %s. Their renown has grown, and with it their strength. Watch out."), label))
        History.record(key, { n.gang }, { n.name }, { label })
        debugLog(string.format("V ha muerto: %s +%d renombre (ahora %d)", label, KILLED_V_RENOWN, n.renown))
        return
    end
    campaign.killedByKeys = campaign.killedByKeys or {}
    for _, key in ipairs(campaign.killedByKeys) do
        if key == note.key then
            debugLog("V ha muerto: " .. note.key .. " ya fue reclutado por esto, no se repite")
            return
        end
    end
    local n = createNemesis(note)
    if not n then return end -- the gang is full
    table.insert(campaign.killedByKeys, note.key)
    while #campaign.killedByKeys > KILLED_V_KEYS do table.remove(campaign.killedByKeys, 1) end
    debugLog(string.format("V ha muerto: reclutado %s #%d (%s)", labelOf(n), n.id, note.key))
end

local function applyKilledBy()
    local campaign = Store.campaign(GR.campaignId)
    local notes = campaign.killedBy
    if not notes or #notes == 0 then return end
    local waiting = {}
    local due = {}
    for _, note in ipairs(notes) do
        table.insert(note.session == GR.sessionToken and waiting or due, note)
    end
    if #due == 0 then return end
    campaign.killedBy = #waiting > 0 and waiting or nil
    for _, note in ipairs(due) do
        local ok, err = pcall(rewardKiller, campaign, note)
        if not ok then print("[GangRetaliation] Error con quien mato a V: " .. tostring(err)) end
    end
    Store.dirty = true
    Store.save()
end

local function processPending()
    local det = getDetection()
    if not det then return end
    local count = det:GetPendingCount()
    if count == 0 then return end

    for i = 0, count - 1 do
        local evt = det:GetPending(i)
        if evt then
            local ok, err = pcall(createNemesis, evt)
            if not ok then print("[GangRetaliation] Error creando Nemesis: " .. tostring(err)) end
        end
    end
    det:ClearPending()
end

-- Resolves whatever deferOrAnnounceKnockout held back: once enough in-game time has passed, show the
-- toast. If the Nemesis died for real in the meantime, n.status == "dead" already skips it - the death
-- message (processDeaths) already covered that, and nobody's tracking which mook it was anyway.
local function processPendingReveals()
    local campaign = Store.campaign(GR.campaignId)
    if not campaign then return end
    local today = gameDay()
    local dirty = false
    for _, n in ipairs(campaign.nemeses) do
        if n.pendingReveal and n.status ~= "dead" and today >= (n.revealDay or 0) then
            announceKnockout(n, n.pendingLimbsMissing, n.pendingAgain)
            n.pendingReveal = nil
            n.revealDay = nil
            n.pendingLimbsMissing = nil
            n.pendingAgain = nil
            dirty = true
        end
    end
    if dirty then
        Store.dirty = true
        Store.save()
    end
end

local function giveBossWeapon(n, force)
    local rewards = getSystem("GangRetaliation.GRRewards")
    if not rewards or not n.gang then return "" end
    local escapes = (n.escapes or 0) + ((n.origin == "escaped" or n.origin == "fled" or n.origin == "escapeddismembered" or n.origin == "fleddismembered") and 1 or 0)
    rewards:AddName(n.id, Names.display(n, lang()))
    local weapon = rewards:GiveBossWeapon(n.id, n.gang, Traits.csv(n), escapes, force)
    if weapon and weapon ~= "" then
        local key = "GR-MsgBossWeapon"
        local msg = string.format(text(key, "You took %s."), weapon)
        notify(msg)
        History.record(key, { n.gang }, { n.name }, { weapon })
    end
    return weapon or ""
end

local function pushRewardNames()
    local rewards = getSystem("GangRetaliation.GRRewards")
    if not rewards then return end
    rewards:ClearNames()
    for _, n in ipairs(Store.campaign(GR.campaignId).nemeses) do
        if (n.rank or 1) >= Hierarchy.BOSS or rewards:HasGiven(n.id) then rewards:AddName(n.id, Names.display(n, lang())) end
    end
end

-- Holds each death for a window before resolving return/no-return, so a decapitation landed after
-- the kill (GRSpawner.MarkHeadRemoved) still has time to flip the recorded kind to "confirmed" (no return)
-- before the outcome is locked in and the notification shown. A decapitation is terminal - once confirmed,
-- nothing can un-confirm it - so that case resolves immediately instead of waiting out the rest of the window.
-- The window itself tracks the player's "Nemesis Corpse Removal" slider (GRSettings.corpseRemovalSeconds):
-- there's no point holding a death longer than the corpse can possibly still be standing to be decapitated.
local function deathResolutionDelaySeconds()
    local settings = getSettings()
    return settings and settings.corpseRemovalSeconds or 30.0
end

-- 2026-12-11 (RedFalcon, trunk arrests): V put a knocked-out Nemesis in a car trunk (GRSpawner.OnBodyTrunked).
local function arrestByV(n)
    Hierarchy.arrest(Store.ensureCampaign(GR.campaignId), n, { day = gameDay(), random = math.random })
    debugLog(string.format("%s metido en un maletero: arrestado hasta el dia %.1f", labelOf(n), n.jailedUntil))
    local key = "GR-MsgNemesisArrestedByV"
    notify(string.format(text(key, "%s was handed over to the NCPD. They will be out in a few days."), labelOf(n)))
    History.record(key, { n.gang }, { n.name }, { labelOf(n) })
    Store.dirty = true
end

local function processDeaths()
    local spawner = getSpawner()
    if not spawner then return end
    -- 2026-12-11: a knockout already resolved, then put in a trunk -> arrested after all.
    local lateArrests = spawner:GetLateArrestCount()
    if lateArrests > 0 then
        for i = 0, lateArrests - 1 do
            local n = findNemesis(spawner:GetLateArrest(i))
            if n and n.status == "dead" and n.koDeath and not n.confirmed then arrestByV(n) end
        end
        spawner:ClearLateArrests()
        Store.save()
    end
    -- 2026-12-11 (RedFalcon: "ordinary gang members: treat them as dead. no promotions"): a gang member promoted for
    -- being knocked out, then put in a trunk, is taken back off the roster (only a brand-new one from that knockout).
    local det = getDetection()
    if det then
        local trunked = det:GetTrunkedNemesisCount()
        if trunked > 0 then
            for i = 0, trunked - 1 do
                local id = det:GetTrunkedNemesis(i)
                local nemeses = Store.campaign(GR.campaignId).nemeses
                for j = #nemeses, 1, -1 do
                    local n = nemeses[j]
                    if n.id == id and n.origin == "knockedout" and (n.encounters or 1) <= 1 and n.status ~= "dead" then
                        debugLog(string.format("%s (ascendido por derribo) metido en un maletero: se anula el ascenso", labelOf(n)))
                        table.remove(nemeses, j)
                    end
                end
            end
            det:ClearTrunkedNemeses()
            Store.dirty = true
            Store.save()
        end
    end
    -- 2026-12-07: a knockout already locked in, then beheaded while still down (GRSpawner.MarkHeadRemoved).
    local late = spawner:GetLateConfirmCount()
    if late > 0 then
        for i = 0, late - 1 do
            local n = findNemesis(spawner:GetLateConfirm(i))
            if n and n.status == "dead" and not n.confirmed then
                n.returnDay = nil
                n.confirmed = true
                n.koDeath = false
                debugLog(string.format("%s decapitado tras el derribo: no vuelve", labelOf(n)))
                local key = "GR-MsgNemesisConfirmed"
                notify(string.format(text(key, "%s is dead. For good this time."), labelOf(n)))
                History.record(key, { n.gang }, { n.name }, { labelOf(n) })
            end
        end
        spawner:ClearLateConfirms()
        Store.dirty = true
        Store.save()
    end
    local count = spawner:GetDeathCount()
    if count == 0 then return end

    local delay = deathResolutionDelaySeconds()
    local dirty = false
    for i = count - 1, 0, -1 do
        local pendingKind = spawner:GetDeathKind(i)
        if pendingKind == "arrest" then
            local n = findNemesis(spawner:GetDeath(i))
            if n and n.status ~= "dead" then arrestByV(n) end
            spawner:RemoveDeathAt(i)
            dirty = true
        elseif spawner:GetDeathAge(i) >= delay or pendingKind == "confirmed" then
            local n = findNemesis(spawner:GetDeath(i))
            if n and n.status ~= "dead" then
                local kind = spawner:GetDeathKind(i)
                local cause = spawner:GetDeathCause(i)
                n.status = "dead"
                n.diedAt = os.time()
                n.deathDay = gameDay()
                n.diedByGang = nil
                n.koDeath = (kind == "knockout")
                if string.sub(cause, 1, 5) == "gang:" then
                    n.diedBy, n.diedByGang = "gang", string.sub(cause, 6)
                else
                    n.diedBy = cause
                end
                Store.dirty = true

                local settings = getSettings()
                local returns = Hierarchy.resolveDeath(n, kind, {
                    day = gameDay(), random = math.random,
                    settings = { returnChancePercent = settings and settings.returnChancePercent or 40 },
                })
                debugLog(string.format("%s muere (%s, %s): %s", labelOf(n), kind, cause, returns and ("vuelve el dia " .. string.format("%.1f", n.returnDay)) or "no vuelve"))
                if n.diedBy == "police" then
                    local key = "GR-MsgNemesisDeadPolice"
                    local msg = string.format(text(key, "Rumor: the NCPD took down %s."), labelOf(n))
                    notify(msg)
                    History.record(key, { n.gang }, { n.name }, { labelOf(n) })
                elseif n.diedBy == "gang" then
                    local key = "GR-MsgNemesisDeadGang"
                    local msg = string.format(text(key, "Rumor: %s was taken down by the %s."), labelOf(n), Names.gangLabel(n.diedByGang))
                    notify(msg)
                    History.record(key, { n.gang, n.diedByGang }, { n.name }, { labelOf(n), Names.gangLabel(n.diedByGang) })
                elseif n.diedBy == "other" then
                    local key = "GR-MsgNemesisDeadOther"
                    local msg = string.format(text(key, "%s is dead. Nobody knows who did it."), labelOf(n))
                    notify(msg)
                    History.record(key, { n.gang }, { n.name }, { labelOf(n) })
                elseif kind == "knockout" then
                    -- 2026-12-11 (RedFalcon's wording): a knockout used to show the plain "dead... for now" text.
                    local key = "GR-MsgNemesisKnockedOut"
                    local msg = string.format(text(key, "%s was knocked out cold. They're in for a doozy of a headache."), labelOf(n))
                    notify(msg)
                    History.record(key, { n.gang }, { n.name }, { labelOf(n) })
                elseif kind == "confirmed" then
                    local key = "GR-MsgNemesisConfirmed"
                    local msg = string.format(text(key, "%s is dead. For good this time."), labelOf(n))
                    notify(msg)
                    History.record(key, { n.gang }, { n.name }, { labelOf(n) })
                else
                    local key = "GR-MsgNemesisDead"
                    local msg = string.format(text(key, "%s is dead... for now."), labelOf(n))
                    notify(msg)
                    History.record(key, { n.gang }, { n.name }, { labelOf(n) })
                end
                Hierarchy.onDeath(Store.ensureCampaign(GR.campaignId), n, gameDay())
                if (n.rank or 1) == Hierarchy.BOSS and n.diedBy == "v" then
                    local okW, errW = pcall(giveBossWeapon, n, false)
                    if not okW then print("[GangRetaliation] Error en arma de Jefe: " .. tostring(errW)) end
                end
                if (n.rank or 1) == Hierarchy.BOSS then
                    local key = "GR-MsgBossDown"
                    local msg = string.format(text(key, "The %s lost their boss. Someone will want the throne..."), Names.gangLabel(n.gang))
                    notify(msg)
                    History.record(key, { n.gang }, {}, { Names.gangLabel(n.gang) })
                end
            end
            spawner:RemoveDeathAt(i)
            dirty = true
        end
    end
    if dirty then
        Store.save()
    end
end

-- 2026-12-29 (RedFalcon: "yes, as it can get a bit much"): a quiet gap shared by every random event (ambush, texted ambush,
-- chase, skirmish, raid): none starts within GR.eventGap s of the last one ending, on top of GRSpawner.GetEventHold.
-- campaign.lastEvent is saved, like lastAmbush / lastSkirmish / lastRaid. "" = go.
GR.eventGap = 300
-- 2026-12-29 (RedFalcon: "i would check BEFORE the text"): tryAmbush checks this before it sends the text; from then on
-- the text reserves the next event, so nothing slips in ahead of the ambush. Let go 2 min after it was due, if the ambush
-- itself is still blocked (V driving, in a safe zone...). forText = the texted ambush's own check.
function GR.eventHold(forText)
    local spawner = getSpawner()
    local p = GR.pendingAmbush
    if p and not forText and spawner and spawner:GetTime() < p.giveUp - 1800 + 120 then return "waiting: texted ambush on its way" end
    local hold = spawner and spawner:GetEventHold() or ""
    if hold ~= "" then return "waiting: " .. hold end
    local left = GR.eventGap - (os.time() - (Store.campaign(GR.campaignId).lastEvent or 0))
    if left > 0 then return string.format("quiet gap (%.0f s left)", left) end
    return ""
end

-- Once a second: stamps lastEvent when an event starts and when it ends. Strongholds are places, not events.
function GR.trackEvents()
    local spawner, warSys = getSpawner(), getSystem("GangRetaliation.GRWar")
    local active = (spawner and spawner:IsAmbushActive() and not spawner:IsStrongholdActive()) or (warSys and warSys:IsActive()) or false
    if active ~= (GR.eventActive or false) then
        GR.eventActive = active
        Store.ensureCampaign(GR.campaignId).lastEvent = os.time()
        Store.dirty = true
        if not active then debugLog(string.format("Eventos: termino uno, %d s de calma", GR.eventGap)) end
    end
end

Ambush.day = function() return gameDay() end

local function launchAmbush(n, forceVehicle)
    local settings = getSettings()
    local spawner = getSpawner()
    if not settings or not spawner then return "no systems" end

    local speaker = fullName(n)
    local line = text(Ambush.lineKey(n), "...")
    local escorts = Ambush.escorts(n, settings.ambushMaxEscorts)
    pushTraits(n)
    -- 2026-12-05 (RedFalcon): V on foot near a road (moving traffic within Vehicles.roadRadius m) always gets a
    -- car; anywhere else the normal roll (Vehicles.chancePercent, lowered 40 -> 20).
    local nearRoad = not forceVehicle and spawner:IsPlayerNearRoad(Vehicles.roadRadius)
    local useVehicle = forceVehicle or nearRoad or math.random(100) <= Vehicles.chancePercent
    debugLog(string.format("Emboscada: #%d cerca de carretera = %s, vehiculo = %s", n.id, tostring(nearRoad), tostring(useVehicle)))
    local crew = 1
    for _ in escorts:gmatch("[^,]+") do crew = crew + 1 end
    crew = math.min(crew, 4) -- StartVehicleAmbush brings 3 escorts at most
    local vehicle = useVehicle and Vehicles.pickFor(n.gang, crew, function(rec) return spawner:CarSeats(rec) end) or nil
    local started = vehicle and spawner:StartVehicleAmbush(n.id, n.recordID, n.appearance or "", escorts, line, speaker, vehicle)
    local vehicleFailReason = (vehicle and not started) and tostring(spawner:GetLastSpawnFailReason()) or nil
    if started then
        print(string.format("[GangRetaliation] Transporte #%d (%s): vehiculo %s", n.id, n.gang, vehicle))
    elseif vehicleFailReason and vehicleFailReason:find("^lane test") then
        -- 2026-12-11 (RedFalcon: "they keep spawning without cars"): a dev lane-car test that finds no lane spot just fails.
        debugLog(string.format("Emboscada: #%d prueba de carril sin sitio, no se genera (%s)", n.id, vehicleFailReason))
        return "spawn failed: " .. vehicleFailReason
    else
        if not spawner:StartAmbush(n.id, n.recordID, n.appearance or "", escorts, line, speaker) then
            local reason = tostring(spawner:GetLastSpawnFailReason())
            print(string.format("[GangRetaliation] Transporte #%d (%s): ninguno, no se pudo generar (%s)",
                n.id, n.gang, reason))
            return "spawn failed: " .. reason
        end
        local why = vehicle and ("vehicle " .. vehicle .. " failed: " .. vehicleFailReason) or "vehicle roll failed"
        print(string.format("[GangRetaliation] Transporte #%d (%s): a pie (fallback de %s)", n.id, n.gang, why))
        debugLog(string.format("Emboscada: #%d a pie (fallback de %s)", n.id, why))
    end

    n.ambushes = (n.ambushes or 0) + 1
    GR.encounterId = n.id
    Store.dirty = true
    do
        local key = "GR-MsgAmbush"
        local msg = string.format(text(key, "Ambush! %s found you."), labelOf(n))
        notify(msg)
        History.record(key, { n.gang }, { n.name }, { labelOf(n) })
    end
    return "ambush #" .. n.id
end

local function tryAmbush(force, warnSeconds, forceVehicle)
    local settings = getSettings()
    local spawner = getSpawner()
    if not settings or not spawner then return "no systems" end
    if not settings.enabled or (not force and not settings.ambushEnabled) then return "disabled" end
    if GR.pendingAmbush then return "sms sent, waiting" end

    local campaign = Store.campaign(GR.campaignId)

    local blocker = spawner:GetAmbushBlocker()
    if blocker ~= "" then return "blocked: " .. blocker end

    if not force then
        local hold = GR.eventHold()
        if hold ~= "" then return hold end
        local safe, distance = Ambush.nearHome(campaign, settings.homeSafeDistance)
        if safe then return string.format("near home (%.0f m)", distance) end
        local waited = os.time() - (campaign.lastAmbush or 0)
        if waited < settings.ambushCooldownMinutes * 60 then return "cooldown" end
        local heat = spawner:GetHeatFactor()
        local halfChance = spawner:IsAmbushRaidHalfChanceHere()
        local half = halfChance and 0.5 or 1.0
        if math.random(100) > settings.ambushChancePercent * heat * half then
            return halfChance and "roll failed (half-chance zone)" or "roll failed"
        end
    end

    local warSys = getSystem("GangRetaliation.GRWar")
    local districtGangs = (warSys and War.districtGangs(campaign, warSys:GetCurrentDistrict()))
        or Ambush.parseGangs(spawner:GetDistrictGangs())
    local today = gameDay()
    -- 2026-12-15 (RedFalcon: "i need to be able to select the gang for that too" / "Ambush on V"): dev gang picker,
    -- only that gang's Nemeses, anywhere (to test same-gang locals joining an ambush on their turf).
    local candidates = campaign.nemeses
    if GR.debugAmbushGang then
        candidates = {}
        for _, c in ipairs(campaign.nemeses) do
            if c.gang == GR.debugAmbushGang then table.insert(candidates, c) end
        end
        districtGangs = {}
        if #candidates == 0 then return "no " .. GR.debugAmbushGang .. " Nemesis" end
    end
    local n, resting = Ambush.pick(candidates, districtGangs, not force, not force and today or nil)
    for _, r in ipairs(resting) do
        debugLog(string.format("Emboscada: %s descartado, escapo hace %.2f dias (espera %s)", labelOf(r), today - r.escapedDay, tostring(Ambush.escapeRestDays)))
    end
    if not n then return #resting > 0 and "all resting after escape" or "no living Nemesis" end

    Store.ensureCampaign(GR.campaignId).lastAmbush = os.time()
    Store.dirty = true

    local delay = warnSeconds or settings.ambushSmsSeconds or 0
    local phone = getSystem("GangRetaliation.GRPhone")
    if delay <= 0 or not phone or not phone:SendThreat(Names.display(n, lang()), n.gang, text(Ambush.smsKey(n), "..."), n.id) then
        return launchAmbush(n, forceVehicle)
    end
    local now = spawner:GetTime()

    GR.pendingAmbush = { id = n.id, due = now + delay, giveUp = now + delay + 1800, vehicle = forceVehicle, forced = force }
    return "sms #" .. n.id .. ", ambush in " .. delay .. " s"
end

-- Vehicle-chase ambush: when V is already driving, GetAmbushBlocker() (and so tryAmbush) always bails
-- out with "in vehicle" - this is the replacement for that case instead of just skipping the roll
-- entirely. Shares tryAmbush's own settings/cooldown/chance roll and campaign.lastAmbush timer (the
-- user's call: "no adjuster, it's part of the ambushes", not a separate frequency), so the two are
-- naturally mutually exclusive via GetVehicleChaseBlocker()/GetAmbushBlocker() requiring opposite
-- in-vehicle states. 2026-11-24, not yet confirmed in game - in particular whether a seated occupant
-- actually opens fire from the moving vehicle without further setup.
local function tryVehicleChase(force)
    local settings = getSettings()
    local spawner = getSpawner()
    if not settings or not spawner then return "no systems" end
    if not settings.enabled or (not force and not settings.ambushEnabled) then return "disabled" end

    local campaign = Store.campaign(GR.campaignId)

    local blocker = spawner:GetVehicleChaseBlocker()
    if blocker ~= "" then return "blocked: " .. blocker end

    if not force then
        local hold = GR.eventHold()
        if hold ~= "" then return hold end
        local safe, distance = Ambush.nearHome(campaign, settings.homeSafeDistance)
        if safe then return string.format("near home (%.0f m)", distance) end
        local waited = os.time() - (campaign.lastAmbush or 0)
        if waited < settings.ambushCooldownMinutes * 60 then return "cooldown" end
        local heat = spawner:GetHeatFactor()
        local halfChance = spawner:IsAmbushRaidHalfChanceHere()
        local half = halfChance and 0.5 or 1.0
        if math.random(100) > settings.ambushChancePercent * heat * half then
            return halfChance and "roll failed (half-chance zone)" or "roll failed"
        end
    end

    local warSys = getSystem("GangRetaliation.GRWar")
    local districtGangs = (warSys and War.districtGangs(campaign, warSys:GetCurrentDistrict()))
        or Ambush.parseGangs(spawner:GetDistrictGangs())
    local today = gameDay()
    local n, resting = Ambush.pick(campaign.nemeses, districtGangs, not force, not force and today or nil)
    for _, r in ipairs(resting) do
        debugLog(string.format("Persecucion: %s descartado, escapo hace %.2f dias (espera %s)", labelOf(r), today - r.escapedDay, tostring(Ambush.escapeRestDays)))
    end
    if not n then return #resting > 0 and "all resting after escape" or "no living Nemesis" end

    Store.ensureCampaign(GR.campaignId).lastAmbush = os.time()
    Store.dirty = true

    local speaker = fullName(n)
    local line = text(Ambush.lineKey(n), "...")
    pushTraits(n)
    local vehicle = Vehicles.pick(n.gang)
    local escorts = Ambush.escorts(n, settings.ambushMaxEscorts)
    if not spawner:StartVehicleChase(n.id, n.recordID, n.appearance or "", escorts, line, speaker, vehicle) then
        local reason = tostring(spawner:GetLastSpawnFailReason())
        print(string.format("[GangRetaliation] Persecucion #%d (%s): no se pudo generar (%s)", n.id, n.gang, reason))
        return "spawn failed: " .. reason
    end

    n.ambushes = (n.ambushes or 0) + 1
    GR.encounterId = n.id
    Store.dirty = true
    do
        local key = "GR-MsgVehicleChase"
        local msg = string.format(text(key, "You've got a tail! %s has found you."), labelOf(n))
        notify(msg)
        History.record(key, { n.gang }, { n.name }, { labelOf(n) })
    end
    return "vehicle chase #" .. n.id .. " (" .. vehicle .. ")"
end

local function updatePendingAmbush()
    local pending = GR.pendingAmbush
    local spawner = getSpawner()
    if not pending or not spawner then return end

    local now = spawner:GetTime()
    if now < pending.due then return end

    local n = findNemesis(pending.id)
    if not n or n.status == "dead" then
        GR.pendingAmbush = nil
        return
    end
    local blocker = spawner:GetAmbushBlocker()
    -- 2026-12-30: a dev-button ambush skips the hold here too, not only before its text.
    if blocker == "" and not pending.forced then blocker = GR.eventHold(true) end

    local result = blocker == "" and launchAmbush(n, pending.vehicle) or ("blocked: " .. blocker)
    if not result:match("^spawn failed") and blocker == "" then
        GR.pendingAmbush = nil
        -- 2026-12-14 (RedFalcon: events felt back-to-back): the cooldown was stamped when the SMS went out, so an ambush
        -- held back for a long time (34 min in the log) could be followed by the next one right away. Restart it here.
        Store.ensureCampaign(GR.campaignId).lastAmbush = os.time()
        Store.dirty = true
        debugLog("Emboscada anunciada: " .. result)
    elseif now > pending.giveUp then
        GR.pendingAmbush = nil
        debugLog("Emboscada anunciada cancelada: " .. blocker)
    else
        -- 2026-12-14: say what is holding the texted ambush back (at most once a minute, or when the reason changes).
        if blocker ~= "" and (blocker ~= pending.lastBlocker or os.time() - (pending.loggedAt or 0) >= 60) then
            debugLog("Emboscada anunciada: esperando, bloqueada por " .. blocker)
            pending.lastBlocker = blocker
            pending.loggedAt = os.time()
        end
        pending.due = now + 5
    end
end

local function updateHomes()
    local homes = getSystem("GangRetaliation.GRHomes")
    if not homes or GR.campaignId == 0 then return end
    local count = homes:GetSleepCount()
    if count == 0 then return end
    local campaign = Store.ensureCampaign(GR.campaignId)
    for i = 0, count - 1 do
        local x, y = homes:GetSleepX(i), homes:GetSleepY(i)
        if Ambush.recordSleep(campaign, x, y, homes:GetSleepDay(i)) then
            debugLog(string.format("Nueva casa en %.1f, %.1f", x, y))
        end
    end
    homes:ClearSleeps()
    Store.dirty = true
end

local function drawHomes()
    if GR.campaignId == 0 then return end
    local campaign = Store.campaign(GR.campaignId)
    local player = Game.GetPlayer()
    ImGui.Separator()
    ImGui.Text(string.format("%s: %d", text("GR-UiHomes", "Safe homes (no ambushes nearby)"), #Ambush.allHomes(campaign)))
    if player then
        local _, distance = Ambush.homeFactor(player:GetWorldPosition(), campaign)
        ImGui.TextDisabled(string.format("%.0f m", distance))
    end
    if player and #(campaign.homes or {}) > 0 and ImGui.Button(text("GR-UiRemoveHome", "Remove nearest home")) then
        local removed = Ambush.removeNearestHome(Store.ensureCampaign(GR.campaignId), player:GetWorldPosition())
        if removed then
            Store.dirty = true
            debugLog(string.format("Casa quitada (a %.0f m)", removed))
        end
    end
end

local function tryGig(force)
    local settings = getSettings()
    local spawner = getSpawner()
    local det = getDetection()
    if not settings or not spawner or not det then return "no systems" end
    if not settings.enabled or (not force and not settings.gigEnabled) then return nil end

    local gigId = spawner:GetActiveGigId()
    if gigId == "" and not force then return nil end
    local blocker = spawner:GetReinforcementBlocker()
    if blocker ~= "" then return force and ("blocked: " .. blocker) or nil end

    local campaign = Store.campaign(GR.campaignId)
    for gang in pairs(Ambush.parseGangs(det:GetFightGangs())) do
        local key = gigId .. "/" .. gang
        if force or not GR.gigRolled[key] then
            GR.gigRolled[key] = true
            local n = Ambush.pickFromGang(campaign.nemeses, gang)
            local roll = math.random(100)
            if n and (force or roll <= settings.gigChancePercent) then
                local speaker = fullName(n)
                local line = text(Ambush.gigLineKey(n), "...")
                local escorts = Ambush.escorts(n, math.min(1, settings.ambushMaxEscorts))
                pushTraits(n)
                if not spawner:StartReinforcement(n.id, n.recordID, n.appearance or "", escorts, line, speaker) then
                    return "spawn failed: " .. tostring(spawner:GetLastSpawnFailReason())
                end
                n.gigs = (n.gigs or 0) + 1
                GR.encounterId = n.id
                Store.dirty = true
                do
                    local key = "GR-MsgGig"
                    local msg = string.format(text(key, "%s heard you were coming and brought backup!"), labelOf(n))
                    notify(msg)
                    History.record(key, { n.gang }, { n.name }, { labelOf(n) })
                end
                return "gig reinforcement #" .. n.id
            end
            debugLog(string.format("Gig %s / %s: %s", gigId, gang, n and ("tirada " .. roll .. " fallida") or "sin Nemesis vivo"))
        end
    end
    return force and "no Nemesis for this fight" or nil
end

local function tryExternalSquad()
    local settings = getSettings()
    local spawner = getSpawner()
    if not settings or not spawner or not settings.enabled or not settings.gigEnabled then return nil end

    local squad = spawner:GetExternalSquad()
    if squad == "" then
        GR.externalRolled = {}
        return nil
    end
    GR.externalRolled = GR.externalRolled or {}
    if GR.externalRolled[squad] then return nil end
    if spawner:GetReinforcementBlocker() ~= "" then return nil end
    GR.externalRolled[squad] = true

    local source, gang = string.match(squad, "^(%a+)|(.+)$")
    local n = gang and Ambush.pickFromGang(Store.campaign(GR.campaignId).nemeses, gang)
    local roll = math.random(100)
    if not n or roll > settings.gigChancePercent then
        return string.format("%s: %s", squad, n and ("tirada " .. roll .. " fallida") or "sin Nemesis vivo")
    end

    local line = text(Ambush.gigLineKey(n), "...")
    local escorts = Ambush.escorts(n, math.min(1, settings.ambushMaxEscorts))
    pushTraits(n)
    if not spawner:StartReinforcement(n.id, n.recordID, n.appearance or "", escorts, line, fullName(n)) then
        return squad .. ": spawn failed: " .. tostring(spawner:GetLastSpawnFailReason())
    end
    n.gigs = (n.gigs or 0) + 1
    GR.encounterId = n.id
    Store.dirty = true
    if source == "TWR" then
        local key = "GR-MsgSquadTWR"
        local msg = string.format(text(key, "%s is leading the vengeance squad!"), labelOf(n))
        notify(msg)
        History.record(key, { n.gang }, { n.name }, { labelOf(n) })
    else
        local key = "GR-MsgSquadDD"
        local msg = string.format(text(key, "%s came with the crew hitting your business!"), labelOf(n))
        notify(msg)
        History.record(key, { n.gang }, { n.name }, { labelOf(n) })
    end
    return squad .. ": Nemesis #" .. n.id
end

-- Roster step 3 (2026-12-04): every living Nemesis wears its rank's roster record (soldier _r, lieutenant _e,
-- boss _b); Nemeses on a pre-roster vanilla record move to the roster fighter wearing their look. Runs when the
-- campaign data changes (promotions, demotions, new Nemeses, returns), so the change is in place before the next
-- spawn. One line per change, always in the CET log + on the on-screen debug panel.
local function rankLog(msg)
    print("[GangRetaliation] " .. msg)
    local sys = getSystem("GangRetaliation.GRSystem")
    if sys then sys:PushDebugLine(msg) end
end

-- 2026-12-04 roster step 4: the look picker (modules/looks.lua) now does the whole pass: gender from the record,
-- a look for Nemeses with none, chrome gains, promotions / demotions, and the rank record (step 3's realign).
local function realignRecords()
    local campaign = Store.campaign(GR.campaignId)
    if not campaign then return end
    if Looks.reconcile(campaign, gameDay(), rankLog, labelOf) then Store.dirty = true end
end

local function processAppearances()
    local spawner = getSpawner()
    if not spawner or spawner:GetAppearanceReportCount() == 0 then return end
    for i = 0, spawner:GetAppearanceReportCount() - 1 do
        local id, appearance = string.match(spawner:GetAppearanceReport(i) or "", "^(%d+):(.+)$")
        local n = id and findNemesis(tonumber(id))
        if n and (not n.appearance or n.appearance == "" or n.appearance == "random") and appearance ~= "None" then
            n.appearance = appearance
            Store.dirty = true
        end
    end
    spawner:ClearAppearanceReports()
end

-- 2026-11-24, user's call: when a vehicle-chase car gets left 600m behind while still actively chasing,
-- GRSpawner.EvadeVehicleChase() (Spawner.reds) despawns it immediately and queues the nemesis id here -
-- same poll-then-clear pattern as processAppearances() above.
local function processVehicleEvaded()
    local spawner = getSpawner()
    if not spawner or spawner:GetVehicleEvadedCount() == 0 then return end
    for i = 0, spawner:GetVehicleEvadedCount() - 1 do
        local n = findNemesis(spawner:GetVehicleEvadedId(i))
        if n then
            -- 2026-12-07: same queue carries "called off" (Nemesis never saw V before V hid): no survival renown.
            local key = spawner:GetVehicleEvadedKey(i) or "GR-MsgEvaded"
            local fallback = "%s was evaded, but they vow to get you next time."
            if key == "GR-MsgCalledOff" then
                fallback = "%s called off the ambush. Don't worry, they'll try again."
                if GR.encounterId == n.id then GR.encounterId = nil end
            end
            local msg = string.format(text(key, fallback), labelOf(n))
            notify(msg)
            History.record(key, { n.gang }, { n.name }, { labelOf(n) })
        end
    end
    spawner:ClearVehicleEvadedIds()
end

local function checkEncounter()
    local spawner = getSpawner()
    if not GR.encounterId or not spawner or spawner:IsAmbushActive() then return end
    if spawner:IsNemesisSpawned(GR.encounterId) then return end
    local n = findNemesis(GR.encounterId)
    GR.encounterId = nil
    -- 2026-12-11: not for a Nemesis whose knockout/death is still being settled (e.g. held while V carries the body).
    -- 2026-12-11 (Jorge Rivera #382): nor for one V just handed to the NCPD (trunk arrest already gave its own renown).
    if n and n.status ~= "dead" and not n.jailedUntil and not spawner:HasPendingDeath(n.id) then
        Hierarchy.addRenown(n, 1)
        n.survived = (n.survived or 0) + 1
        Store.dirty = true
        debugLog(Names.display(n, lang()) .. " sobrevive al encuentro: renombre " .. n.renown)
    end
end

local function hierarchyEvent(kind, a, b, extra)
    local gang = Names.gangLabel(a.gang)
    local nameA = Names.display(a, lang())
    local nameB = b and Names.display(b, lang()) or ""
    local rankA = rankLabel(a.rank, a.gender)
    if kind == "promoted" then
        local key = "GR-MsgPromoted"
        local msg = string.format(text(key, "%s rose to %s of the %s."), nameA, rankA, gang)
        notify(msg)
        History.record(key, { a.gang }, { a.name }, { nameA, rankA, gang })
    elseif kind == "returned" then
        if a.origin == "returnedknockout" then
            local key = "GR-MsgReturnedKnockedOut"
            local msg = string.format(text(key, "%s was recovered and has been upgraded with chrome. Watch your back."), nameA .. " (" .. gang .. ")")
            notify(msg)
            History.record(key, { a.gang }, { a.name }, { nameA .. " (" .. gang .. ")" })
        else
            local key = "GR-MsgReturned"
            local msg = string.format(text(key, "%s is back from the dead, rebuilt with chrome. They are coming for you."), nameA .. " (" .. gang .. ")")
            notify(msg)
            History.record(key, { a.gang }, { a.name }, { nameA .. " (" .. gang .. ")" })
        end
        local phone = getSystem("GangRetaliation.GRPhone")
        if phone then
            phone:SendReturn(nameA, a.gang, text("GR-SmsReturn-" .. math.random(3), "..."), a.id)
        end
    elseif kind == "recruited" then
        local key = "GR-MsgRecruited"
        local msg = string.format(text(key, "New face in the %s: %s, %s."), gang, nameA, rankA)
        notify(msg)
        History.record(key, { a.gang }, { a.name }, { gang, nameA, rankA })
    elseif kind == "feudKill" then
        local key = "GR-MsgFeudKill"
        local msg = string.format(text(key, "Rumor: %s killed %s and is now %s of the %s."), nameA, nameB, rankA, gang)
        notify(msg)
        History.record(key, { a.gang }, { a.name, b.name }, { nameA, nameB, rankA, gang })
    elseif kind == "feudDemote" then
        local key = "GR-MsgFeudDemote"
        local msg = string.format(text(key, "Rumor: %s overthrew %s and is now %s of the %s."), nameA, nameB, rankA, gang)
        notify(msg)
        History.record(key, { a.gang }, { a.name, b.name }, { nameA, nameB, rankA, gang })
    elseif kind == "feudFail" then
        local key = "GR-MsgFeudFail"
        local msg = string.format(text(key, "Rumor: %s put %s in their place."), nameA, nameB)
        notify(msg)
        History.record(key, { a.gang }, { a.name, b.name }, { nameA, nameB })
    elseif kind == "policeKill" then
        local key = "GR-MsgNemesisDeadPolice"
        local msg = string.format(text(key, "Rumor: the NCPD took down %s."), nameA .. " (" .. gang .. ")")
        notify(msg)
        History.record(key, { a.gang }, { a.name }, { nameA .. " (" .. gang .. ")" })
    elseif kind == "policeArrest" then
        local key = "GR-MsgPoliceArrest"
        local msg = string.format(text(key, "Rumor: the NCPD arrested %s. They will be out in a few days."), nameA .. " (" .. gang .. ")")
        notify(msg)
        History.record(key, { a.gang }, { a.name }, { nameA .. " (" .. gang .. ")" })
    elseif kind == "policeEscape" then
        local key = "GR-MsgPoliceEscape"
        local msg = string.format(text(key, "Rumor: %s shot their way out of an NCPD raid."), nameA .. " (" .. gang .. ")")
        notify(msg)
        History.record(key, { a.gang }, { a.name }, { nameA .. " (" .. gang .. ")" })
    elseif kind == "released" then
        local key = "GR-MsgReleased"
        local msg = string.format(text(key, "%s is back on the street."), nameA .. " (" .. gang .. ")")
        notify(msg)
        History.record(key, { a.gang }, { a.name }, { nameA .. " (" .. gang .. ")" })
    elseif kind == "culled" then
        -- 2026-12-10 (RedFalcon): a soldier culled because "Max Nemeses per gang" was lowered (Hierarchy cullExcess);
        -- an open bounty contract on them closes as "The target skipped town". No rumor for one V doesn't know yet.
        local bounties = getSystem("GangRetaliation.GRBounties")
        if bounties then bounties:DropTarget(a.id) end
        print(string.format("[GangRetaliation] Nemesis #%s (%s) retirado: supera el maximo por banda", tostring(a.id), tostring(a.gang)))
        if not a.pendingReveal then
            History.record("GR-MsgCulled", { a.gang }, { a.name }, { nameA .. " (" .. gang .. ")" })
        end
    elseif kind == "culledGang" then
        -- the notification for a whole cull: by name for one soldier, a count for more
        if (extra or 1) == 1 then
            notify(string.format(text("GR-MsgCulled", "Rumor: %s skipped town."), nameA .. " (" .. gang .. ")"))
        else
            notify(string.format(text("GR-MsgCulledMany", "Rumor: %d soldiers of the %s skipped town."), extra, gang))
        end
    elseif kind == "feudFailDead" then
        local key = "GR-MsgFeudFailDead"
        local msg = string.format(text(key, "Rumor: %s challenged %s and paid with their life."), nameB, nameA)
        notify(msg)
        History.record(key, { a.gang }, { a.name, b.name }, { nameB, nameA })
    end
    Store.dirty = true
end

local function districtLabel(campaign, key)
    local d = campaign.war and campaign.war.districts[key]
    return d and d.label or key
end

local function warLine(kind, a, d, place)
    if kind == "warStart" then
        local msgKey = "GR-MsgWarStart"
        local args = { Names.gangLabel(a), Names.gangLabel(d), place }
        return string.format(text(msgKey, "Rumor: the %s are attacking the %s in %s."), table.unpack(args)), msgKey, args
    elseif kind == "warWon" then
        local msgKey = "GR-MsgWarWon"
        local args = { Names.gangLabel(a), place, Names.gangLabel(d) }
        return string.format(text(msgKey, "The %s took %s from the %s."), table.unpack(args)), msgKey, args
    end
    local msgKey = "GR-MsgWarHeld"
    local args = { Names.gangLabel(a), place, Names.gangLabel(d) }
    return string.format(text(msgKey, "The %s held %s against the %s."), table.unpack(args)), msgKey, args
end

local function warEvent(kind, a, d, key)
    local msg, msgKey, args = warLine(kind, a, d, districtLabel(Store.campaign(GR.campaignId), key))
    notify(msg)
    History.record(msgKey, { a, d }, {}, args)
    Store.dirty = true
end

-- 2026-12-29: gang headcount from Night City Remembers for the wars (war.lua, War.population); nil without it.
War.population = {
    percent = function(gang)
        local settings, warSys = getSettings(), getSystem("GangRetaliation.GRWar")
        if not settings or not settings.warHeadcount or not warSys then return nil end
        local value = warSys:PopulationPercent(gang)
        return value and value >= 0 and value or nil
    end,
    adjust = function(gang, share)
        local warSys = getSystem("GangRetaliation.GRWar")
        if warSys then warSys:AdjustPopulation(gang, share) end
    end,
}

local function warContext(campaign, settings)
    return {
        day = gameDay(),
        random = math.random,
        settings = { warChancePercent = settings.warChancePercent, warIncursionPercent = settings.warIncursionPercent,
            warScavAnywherePercent = settings.warScavAnywherePercent },
        gangs = Hierarchy.knownGangs(campaign),
        event = warEvent,
    }
end

local function updateWar(campaign, settings)
    local warSys = getSystem("GangRetaliation.GRWar")
    if not warSys then return end
    -- every time, not only on load: right after a load the texts may not be there yet (seen 2026-12-22)
    Names.refreshLabels()
    local core = getSystem("GangRetaliation.GRSystem")
    local language = core and core:GetLanguage() or ""
    if GR.warInit ~= GR.campaignId or GR.namesLanguage ~= language then
        GR.namesLanguage = language
        local list = warSys:GetAllDistricts()
        War.init(campaign, list, function(gang) return Names.gangLabels[gang] ~= nil end)
        GR.warInit = GR.campaignId
        print(string.format('[GangRetaliation] Territorio: %d distritos del juego, %d con bandas del mod',
            select(2, string.gsub(list, '[^;]+', '')), #((campaign.war or {}).order or {})))
        Store.dirty = true
    end
    War.update(campaign, warContext(campaign, settings))
end

local function groupRecords(gang, count, quiet, normal)
    -- 2026-12-04 roster step 2: our own Normal-rarity roster with a picked promotion-1 look ("record#look");
    -- the old vanilla escort list only for a gang the roster doesn't have. normal: see Roster.members (Weak after it).
    local picked = Roster.members(gang, count, quiet, normal)
    if picked then return picked end
    local list = Escorts[gang]
    if not list or #list == 0 then return nil end
    local ids = {}
    for i = 1, count do ids[i] = list[math.random(#list)] end
    return table.concat(ids, ",")
end

-- Defined further down (after the raid code); trySkirmish hands a vehicular war skirmish to it.
local tryConvoyWar

local function trySkirmish(force)
    local settings = getSettings()
    local warSys = getSystem("GangRetaliation.GRWar")
    if not settings or not warSys or not settings.enabled then return "no systems" end
    if not force and (settings.skirmishChancePercent or 0) <= 0 then return "disabled" end
    local blocker = warSys:GetBlocker()
    if blocker ~= "" then return "blocked: " .. blocker end
    local campaign = Store.campaign(GR.campaignId)
    local key = warSys:GetCurrentDistrict()
    local war = War.activeWarAt(campaign, key)
    local a, d = war and war.a, war and war.d
    if GR.debugPair then
        -- 2026-12-15 dev side-picker: the two gangs chosen in the panel, on foot (no vehicular roll below).
        -- 2026-12-16 (RedFalcon picked Scavengers vs Valentinos, got Animals vs Valentinos): the pick now wins over
        -- the district's own war.
        a, d = GR.debugPair[1], GR.debugPair[2]
    elseif not war then
        if not force then return "no war here" end

        local gangs = Hierarchy.knownGangs(campaign)
        a, d = gangs[1], gangs[2]
        if campaign.war and campaign.war.districts[key] then
            local sorted = {}
            for gang in pairs(Names.gangLabels) do
                if War.influence(key, gang) > 0 then table.insert(sorted, gang) end
            end
            table.sort(sorted, function(x, y) return War.influence(key, x) > War.influence(key, y) end)
            if sorted[2] then a, d = sorted[1], sorted[2] end
        end
    elseif not force then
        local hold = GR.eventHold()
        if hold ~= "" then return hold end
        if os.time() - (campaign.lastSkirmish or 0) < 300 then return "cooldown" end
        if math.random(100) > settings.skirmishChancePercent then return "roll failed" end
    end
    -- 2026-12-15 (RedFalcon: "Vehicular Gang Wars: NC - default is 5% / Dogtown - 10% / Badlands - 100%"): roll the
    -- region's slider; a hit makes this skirmish a gang convoy fight between the two war gangs (tryConvoyWar). If that
    -- can't start (blocked, no Nemesis, no road), the usual on-foot skirmish below.
    local spawner = getSpawner()
    if spawner and a and d and not GR.debugPair then
        local region, pct = "NC", settings.vehWarCityPercent or 0
        if spawner:IsInDogtown() then region, pct = "Dogtown", settings.vehWarDogtownPercent or 0
        elseif spawner:IsInBadlands() then region, pct = "Badlands", settings.vehWarBadlandsPercent or 0 end
        if math.random(100) <= pct then
            local okC, resC = pcall(tryConvoyWar, a, d)
            debugLog("Skirmish: vehicular (" .. region .. " " .. tostring(pct) .. "%): " .. tostring(resC))
            if okC and type(resC) == "string" and resC:find("^convoy war") then
                Store.ensureCampaign(GR.campaignId).lastSkirmish = os.time()
                Store.dirty = true
                return resC
            end
        else
            debugLog("Skirmish: on foot (" .. region .. " vehicular slider " .. tostring(pct) .. "%)")
        end
    end
    local ra, rd = groupRecords(a, 3), groupRecords(d, 3)
    if not ra or not rd then return "no records for " .. tostring(a) .. "/" .. tostring(d) end
    if not warSys:Start(ra, rd) then return "spawn failed: " .. tostring(warSys:GetLastError()) end
    Store.ensureCampaign(GR.campaignId).lastSkirmish = os.time()
    Store.dirty = true
    do
        local key = "GR-MsgSkirmish"
        local msg = string.format(text(key, "The %s and the %s are shooting it out nearby!"), Names.gangLabel(a), Names.gangLabel(d))
        notify(msg)
        History.record(key, { a, d }, {}, { Names.gangLabel(a), Names.gangLabel(d) })
    end
    return "skirmish " .. a .. " vs " .. d
end

local RAID_OUTSIDE_TERRITORY_PERCENT = 10

-- 2027-01-01 (RedFalcon): the target of a contract V accepted stays out of raids, police hunts and gang car wars, where
-- someone else could kill them and fail the contract. Ambushes and chases on V still use them (V gets paid).
GR.onContract = function(n)
    local bounties = getSystem("GangRetaliation.GRBounties")
    return bounties ~= nil and n.id ~= nil and bounties:HasAcceptedHunt(n.id)
end

local function tryRaid(force)
    local settings = getSettings()
    local spawner = getSpawner()
    if not settings or not spawner or not settings.enabled then return "no systems" end
    if not force and (settings.raidChancePercent or 0) <= 0 then return "disabled" end

    local blocker = spawner:GetAmbushBlocker()
    if blocker ~= "" then return "blocked: " .. blocker end

    if not force then
        local hold = GR.eventHold()
        if hold ~= "" then return hold end
        local safe, distance = Ambush.nearHome(Store.campaign(GR.campaignId), settings.homeSafeDistance)
        if safe then return string.format("near home (%.0f m)", distance) end
        if os.time() - (Store.campaign(GR.campaignId).lastRaid or 0) < 900 then return "cooldown" end
        local halfChance = spawner:IsAmbushRaidHalfChanceHere()
        local half = halfChance and 0.5 or 1.0
        if math.random(100) > settings.raidChancePercent * half then
            return halfChance and "roll failed (half-chance zone)" or "roll failed"
        end
    end

    local campaign = Store.campaign(GR.campaignId)
    local warSys = getSystem("GangRetaliation.GRWar")
    local districtGangs = (warSys and War.districtGangs(campaign, warSys:GetCurrentDistrict()))
        or Ambush.parseGangs(spawner:GetDistrictGangs())
    local raidForce = spawner:GetRaidForce()
    local pool = {}
    for _, c in ipairs(campaign.nemeses) do
        if c.gang ~= "Barghest" and not GR.onContract(c) then table.insert(pool, c) end
    end
    -- 2026-12-15 dev side-picker: only Nemeses of the picked gang, anywhere.
    if GR.debugGang then
        local only = {}
        for _, c in ipairs(pool) do
            if c.gang == GR.debugGang then table.insert(only, c) end
        end
        pool = only
        districtGangs = {}
        if #pool == 0 then return "no living " .. tostring(GR.debugGang) .. " Nemesis (Barghest can't be raided)" end
    end
    local n
    if raidForce == "Barghest" then
        districtGangs = {}
        n = Ambush.pick(pool, districtGangs, false)
        if not n then return "no outsider Nemesis for a Barghest raid" end
    else
        local source = pool
        if next(districtGangs) ~= nil and math.random(100) > RAID_OUTSIDE_TERRITORY_PERCENT then
            source = {}
            for _, c in ipairs(pool) do
                if districtGangs[c.gang] then table.insert(source, c) end
            end
        end
        n = Ambush.pick(source, districtGangs, false)
        -- 2026-12-14: the dev "Debug: raid now" button skips the territory limit (Badlands test campaign: every
        -- Wraith Nemesis dead, jailed or the boss, so 9 of 10 clicks found nobody).
        if not n and force and source ~= pool then n = Ambush.pick(pool, districtGangs, false) end
        if not n then
            if source ~= pool and Ambush.pick(pool, districtGangs, false) then return "no raid: outside territory" end
            if Ambush.pick(campaign.nemeses, {}, false) then return "no raid: only Barghest or contract targets" end
            return "no living Nemesis"
        end
    end

    pushTraits(n)
    -- 2026-12-15 (RedFalcon: "build an equivalent of militech for NCPD and barghest as well"): every raid force now
    -- comes by car (StartRaidConvoy), so every raid hands over the gang's cars; no car spot -> the on-foot raid as before.
    -- 2026-12-15 (RedFalcon): the per-force hunt sliders (NCPD 5, Barghest 10, Militech 100 % by default) decide car
    -- hunt vs on-foot raid; no cars handed over = on foot. The "police hunt now" dev button always hunts.
    local huntPct = ({ NCPD = settings.ncpdHuntPercent, Barghest = settings.barghestHuntPercent, Militech = settings.militechHuntPercent })[raidForce] or 0
    local hunt = not GR.forceFootRaid and (GR.forceCarRaid or math.random(100) <= huntPct)
    debugLog("Raid: " .. raidForce .. (hunt and " car hunt" or " on foot") .. " (hunt slider " .. tostring(huntPct) .. "%" .. (GR.forceCarRaid and ", forced" or "") .. ")")
    spawner:SetRaidConvoyCars(hunt and Vehicles.raidCars(n.gang) or "")
    -- 2026-12-14: the raid's gang, for the survivors' retreat to its stronghold after a car raid.
    spawner:SetRaidGang(n.gang or "")
    -- 2026-12-14 (RedFalcon: "Militech is much stronger so maybe keep a single militech car and more gang members"):
    -- then "If militech brings even 3 people a single car may not be enough": a Badlands raid's gang fills two cars
    -- (Nemesis + 7), a boss three (Nemesis + 11), against one Militech SUV of 3-4 troopers.
    local raidEscorts
    -- 2026-12-15 (RedFalcon: "can we use the same ratios as the gang hunts? so up to 8, matching numbers, etc?" / "yes,
    -- with the same ratio of weak, etc"): a car hunt rolls one size 4-8 for both sides, like a convoy war. Gang side =
    -- Nemesis + size-1 escorts with 2 Weak; the authority side (Spawner.SetHuntSize) = size with 2 Weak, 1 Rare lead
    -- (Elite against a boss), the rest Normal. On-foot raids keep the old sizing.
    local huntSize = 0
    if hunt then
        huntSize = math.random(4, 8)
        raidEscorts = Roster.members(n.gang, huntSize - 1, false, huntSize - 3) or Ambush.escorts(n, huntSize - 1, true)
        debugLog("Raid hunt size: " .. huntSize .. " a side" .. (((n.rank or 1) >= 3) and " (boss: Elite lead)" or ""))
    end
    spawner:SetHuntSize(huntSize, (n.rank or 1) >= 3)
    if hunt then
        -- sized above
    elseif raidForce == "Militech" then
        -- 2026-12-14 test: 8 Maelstrom in 4 cars vs 3 weak troopers was lopsided; RedFalcon: "meet in the middle" =
        -- Nemesis + 5 (about 3 cars) against two SUVs of 4-6 troopers.
        raidEscorts = Ambush.escorts(n, 5, true)
    else
        raidEscorts = Ambush.escorts(n, settings.ambushMaxEscorts)
    end
    if not spawner:StartRaid(n.id, n.recordID, n.appearance or "", raidEscorts, fullName(n), Ambush.police(n)) then
        return "spawn failed: " .. tostring(spawner:GetLastSpawnFailReason())
    end
    Store.ensureCampaign(GR.campaignId).lastRaid = os.time()
    Store.dirty = true
    GR.raidId = n.id
    GR.raidForce = raidForce
    if raidForce == "Barghest" then
        local key = "GR-MsgRaidBarghest"
        local msg = string.format(text(key, "Barghest is raiding %s nearby!"), labelOf(n))
        if spawner:IsConvoyActive() then
            msg = string.format(text("GR-MsgRaidBarghestConvoy", "Barghest is chasing down %s of the %s nearby!"), fullName(n), Names.gangLabel(n.gang))
        end
        notify(msg)
        History.record(key, { n.gang }, { n.name }, { labelOf(n) })
    elseif raidForce == "Militech" then
        local key = "GR-MsgRaidMilitech"
        local msg = string.format(text(key, "Militech is raiding %s nearby!"), labelOf(n))
        -- 2026-12-15 (RedFalcon: convoy alert "The Soandsos are chasing down the Othersosandsos nearby!", Militech too).
        if spawner:IsConvoyActive() then
            msg = string.format(text("GR-MsgRaidMilitechConvoy", "Militech is chasing down %s of the %s nearby!"), fullName(n), Names.gangLabel(n.gang))
        end
        notify(msg)
        History.record(key, { n.gang }, { n.name }, { labelOf(n) })
    else
        local key = "GR-MsgRaid"
        local msg = string.format(text(key, "The NCPD is raiding %s nearby!"), labelOf(n))
        if spawner:IsConvoyActive() then
            msg = string.format(text("GR-MsgRaidConvoy", "The NCPD is chasing down %s of the %s nearby!"), fullName(n), Names.gangLabel(n.gang))
        end
        notify(msg)
        History.record(key, { n.gang }, { n.name }, { labelOf(n) })
    end
    return "raid #" .. n.id .. " (" .. raidForce .. ")"
end

-- 2026-12-15 (RedFalcon: "a special button just to summon a convoy fight ... no gang one"): dev only. The Badlands
-- car raid with a rival gang in Militech's place: a Nemesis' crew drives in with the rival gang's cars right behind,
-- both bail out near V and fight each other (V neutral to both), survivors drive home. 4-6 a side.
-- Not counted as a raid (no GR.raidId): no reward, rumour or history entry.
-- 2026-12-15: warA / warD (optional) = the two gangs of the district's war, from trySkirmish's vehicular roll: the
-- chased Nemesis comes from one of them and the other is the rival. Barghest is never the chased side (as below).
tryConvoyWar = function(warA, warD)
    local spawner = getSpawner()
    if not spawner then return "no systems" end
    local blocker = spawner:GetAmbushBlocker()
    if blocker ~= "" then return "blocked: " .. blocker end
    local campaign = Store.campaign(GR.campaignId)
    local pool = {}
    for _, c in ipairs(campaign.nemeses) do
        if c.gang ~= "Barghest" and (not warA or c.gang == warA or c.gang == warD) and (not GR.debugChased or c.gang == GR.debugChased)
            and not GR.onContract(c) then
            table.insert(pool, c)
        end
    end
    local n = Ambush.pick(pool, {}, false)
    if not n then return warA and ("no Nemesis of " .. tostring(warA) .. "/" .. tostring(warD)) or "no Nemesis available" end
    local rivals = {}
    if warA then
        table.insert(rivals, n.gang == warA and warD or warA)
    else
        for gang in pairs(Names.gangLabels) do
            if gang ~= n.gang and gang ~= "Barghest" then table.insert(rivals, gang) end
        end
    end
    if #rivals == 0 then return "no rival gang" end
    -- 2026-12-15 (RedFalcon: "Soandso of the Gangname1s is hunting down Soandso2 of the Gangnames2 nearby!"): the
    -- chasers are led by one of their own Nemeses; their gang is the rival. No living rival Nemesis: a random gang, no lead.
    local rivalPool = {}
    for _, c in ipairs(campaign.nemeses) do
        if c.gang ~= "Barghest" and c.gang ~= n.gang and c.id ~= n.id and Names.gangLabels[c.gang] and not spawner:IsNemesisSpawned(c.id)
            and (not warA or c.gang == rivals[1]) and not GR.onContract(c) then
            table.insert(rivalPool, c)
        end
    end
    local rn = Ambush.pick(rivalPool, {}, false)
    local rival = rn and rn.gang or rivals[math.random(#rivals)]
    -- 2026-12-15 (RedFalcon: "a bit more risky and have 4-8 enemies and match them up 1:1 escort wise. a couple weak,
    -- mostly normal and the nemesis"): one size for both sides; the chased side is the Nemesis + 2 weak + normals,
    -- the rival the same headcount, 2 weak + normals.
    local size = math.random(4, 8)
    local records = rn and groupRecords(rival, size - 1, false, size - 3) or groupRecords(rival, size, false, size - 2)
    if not records then return "no records for " .. rival end
    local escorts = Roster.members(n.gang, size - 1, false, size - 3) or Ambush.escorts(n, size - 1, true)
    pushTraits(n)
    spawner:SetForceMilitechRaid(true)
    spawner:SetConvoyRival(rival, Vehicles.raidCars(rival), records)
    if rn then
        pushTraits(rn)
        spawner:SetConvoyRivalNemesis(rn.id, rn.recordID, rn.appearance or "", fullName(rn))
    else
        spawner:SetConvoyRivalNemesis(0, "", "", "")
    end
    spawner:SetRaidConvoyCars(Vehicles.raidCars(n.gang))
    spawner:SetRaidGang(n.gang or "")
    local ok = spawner:StartRaid(n.id, n.recordID, n.appearance or "", escorts, fullName(n), "")
    spawner:SetForceMilitechRaid(false)
    if not ok then
        spawner:SetConvoyRival("", "", "")
        spawner:SetConvoyRivalNemesis(0, "", "", "")
        return "spawn failed: " .. tostring(spawner:GetLastSpawnFailReason())
    end
    if rn then
        notify(string.format(text("GR-MsgConvoyChase", "%s of the %s is hunting down %s of the %s nearby!"), fullName(rn), Names.gangLabel(rival), fullName(n), Names.gangLabel(n.gang)))
    else
        notify(string.format(text("GR-MsgConvoyChaseGang", "The %s are hunting down %s of the %s nearby!"), Names.gangLabel(rival), fullName(n), Names.gangLabel(n.gang)))
    end
    return "convoy war #" .. n.id .. " " .. tostring(n.gang) .. " vs " .. (rn and ("#" .. rn.id .. " ") or "") .. rival .. ", " .. size .. " a side"
end

local raidBounty = { 1000, 2500, 5000 }

-- A knockout death sits in the spawner's death queue for up to corpseRemovalSeconds (see
-- deathResolutionDelaySeconds) before processDeaths() flips n.status to "dead" - giving a trailing
-- decapitation time to upgrade it to "confirmed". A raid that ends inside that window (e.g. the NCPD
-- mops up right after the Nemesis goes down) would otherwise still see n.status as alive and wrongly
-- fire the "shot their way out" escape rumor on someone who is, in fact, already dead.
local function hasPendingDeath(spawner, nemesisId)
    for i = spawner:GetDeathCount() - 1, 0, -1 do
        if spawner:GetDeath(i) == nemesisId then return true end
    end
    return false
end

local function checkRaid()
    local spawner = getSpawner()
    if not GR.raidId or not spawner or spawner:IsRaidActive() then return end
    local n = findNemesis(GR.raidId)
    GR.raidId = nil
    local barghest = GR.raidForce == "Barghest"
    local militech = GR.raidForce == "Militech"
    GR.raidForce = nil
    local outcome = spawner:TakeRaidOutcome()
    if not barghest and not militech and (outcome == "helpedPolice" or outcome == "helpedPoliceHurtCops") then
        local bounty = raidBounty[(n and n.rank) or 1] or raidBounty[1]
        local deducted = outcome == "helpedPoliceHurtCops"
        local amount = deducted and math.floor(bounty / 2) or bounty
        if spawner:GiveMoney(amount) then
            local msg
            if deducted then
                msg = string.format(text("GR-SmsRaidBountyCut", "Thanks for the assist, citizen. %d eurodollars were deducted for our wounded officers' medical bills. %d eurodollars have been wired to your account."), bounty - amount, amount)
            else
                msg = string.format(text("GR-SmsRaidBounty", "Thanks for the assist, citizen. %d eurodollars have been wired to your account."), amount)
            end
            local phone = getSystem("GangRetaliation.GRPhone")
            if not phone or not phone:SendBounty(deducted, msg, amount) then notify(msg) end
            debugLog("Redada: recompensa NCPD " .. amount .. (deducted and " (con descuento)" or ""))
        end
    end
    if n and n.status ~= "dead" and not hasPendingDeath(spawner, n.id) then
        Hierarchy.addRenown(n, 2)
        Store.dirty = true
        if militech then
            local key = "GR-MsgMilitechEscape"
            local msg = string.format(text(key, "Rumor: %s shot their way out of a Militech raid."), labelOf(n))
            notify(msg)
            History.record(key, { n.gang }, { n.name }, { labelOf(n) })
        elseif barghest then
            local key = "GR-MsgBarghestEscape"
            local msg = string.format(text(key, "Rumor: %s shot their way out of a Barghest raid."), labelOf(n))
            notify(msg)
            History.record(key, { n.gang }, { n.name }, { labelOf(n) })
        else
            local key = "GR-MsgPoliceEscape"
            local msg = string.format(text(key, "Rumor: %s shot their way out of an NCPD raid."), labelOf(n))
            notify(msg)
            History.record(key, { n.gang }, { n.name }, { labelOf(n) })
        end
    end
end

local STRONGHOLD_MAX = 20
local STRONGHOLD_NEMESES = 5
local STRONGHOLD_REST_DAYS = 1

-- 2026-12-05 guard crew (RedFalcon): each gang keeps a saved crew of 20 guards (campaign.crews[gang], one entry per
-- place: e = "record#look", w = Weak, back = game day a lost place gets a new recruit). 5-8 places are Normal, the
-- rest Weak, fixed when the crew is made. Every look is unique in the crew and not worn by a living Nemesis of the
-- gang. A guard who dies or becomes a Nemesis is reported by GRSpawner ("crewlost" event); the place is refilled
-- 1-2 game days later with a new look. The crew belongs to the gang, so a relocated stronghold keeps its survivors.
-- Bounty-hunt escorts come from the crew too; ambush escorts and war fighters stay random.
local function nemesisLooks(campaign, gang)
    local worn = {}
    for _, n in ipairs(campaign.nemeses) do
        if n.gang == gang and n.status ~= "dead" and n.appearance then worn[n.appearance] = true end
    end
    return worn
end

local function crewLook(entry)
    return entry and string.match(entry, "#(.+)$")
end

local function ensureCrew(campaign, gang, today)
    if not Roster.hasGang(gang) then return nil end
    campaign.crews = campaign.crews or {}
    local crew = campaign.crews[gang]
    local worn = nemesisLooks(campaign, gang)
    local changed = {}
    if not crew then
        crew = {}
        for i = 1, STRONGHOLD_MAX do crew[i] = {} end
        campaign.crews[gang] = crew
        Store.dirty = true
    end
    -- 2026-12-05 (RedFalcon): Normal / Weak is rolled again every time places are filled: roll 5-8 Normals; new
    -- recruits are Normal until the living crew has that many, the rest Weak (a roll at or below the Normals already
    -- there makes every recruit Weak). Living guards keep their tier.
    local filling, normals = {}, 0
    for i, slot in ipairs(crew) do
        if not slot.e or (slot.back and today >= slot.back) then
            filling[i] = true
        elseif not slot.back and not slot.w then
            normals = normals + 1
        end
    end
    local roll
    if next(filling) then
        roll = math.random(5, 8)
        local had = normals
        for i in pairs(filling) do crew[i].w = nil end
        for i = 1, STRONGHOLD_MAX do
            if filling[i] then
                crew[i].w = normals >= roll
                if not crew[i].w then normals = normals + 1 end
            end
        end
        table.insert(changed, string.format("tirada %d normales (habia %d)", roll, had))
    end
    -- Looks in use: the crew's living guards plus the gang's living Nemeses.
    local avoid = {}
    for app in pairs(worn) do avoid[app] = true end
    for _, slot in ipairs(crew) do
        local app = crewLook(slot.e)
        if app and not slot.back and not worn[app] then avoid[app] = true end
    end
    for i, slot in ipairs(crew) do
        local app = crewLook(slot.e)
        local refill = slot.back and today >= slot.back
        if not slot.e or refill or (not slot.back and app and worn[app]) then
            slot.e = Roster.crewMember(gang, avoid, slot.w and "w" or "n")
            if refill or (app and worn[app]) then
                table.insert(changed, string.format("%d %s", i, refill and (slot.w and "nuevo recluta debil" or "nuevo recluta normal") or "cambia de cara (la lleva un Nemesis)"))
            end
            slot.back = nil
            Store.dirty = true
        end
    end
    if #changed > 1 or (#changed == 1 and not roll) then debugLog(string.format("Guarida (%s): tripulacion: %s", gang, table.concat(changed, ", "))) end
    return crew
end

local function pushStronghold()
    local sys = getSystem("GangRetaliation.GRStronghold")
    if not sys then return end
    GR.strongholdRestUntil = nil
    local campaign = Store.campaign(GR.campaignId)
    if campaign.stronghold then
        campaign.stronghold = nil
        Store.dirty = true
    end

    local byGang = {}
    local now = gameDay()
    for _, n in ipairs(campaign.nemeses) do
        if n.status ~= "dead" and Ambush.isNewRecruit(n, now) then
            -- away for a game day (Ambush.isNewRecruit): not a member, so no post and no contract; listed again after it
            local back = n.recruitDay + 1
            if not GR.strongholdRestUntil or back < GR.strongholdRestUntil then GR.strongholdRestUntil = back end
        elseif n.gang and n.status ~= "dead" and not n.jailedUntil and not n.pendingReveal and n.recordID then
            byGang[n.gang] = byGang[n.gang] or {}
            table.insert(byGang[n.gang], n)
        end
    end
    sys:ClearMembers()
    for gang, members in pairs(byGang) do
        if sys:HasSite(gang) then
            table.sort(members, function(a, b)
                if (a.rank or 1) ~= (b.rank or 1) then return (a.rank or 1) > (b.rank or 1) end
                return (a.renown or 0) > (b.renown or 0)
            end)
            for i, n in ipairs(members) do
                if i > STRONGHOLD_MAX then break end
                pushTraits(n)
                sys:AddMember(gang, n.id, n.recordID, n.appearance or "", fullName(n), n.rank or Hierarchy.SOLDIER)
            end
            -- 2026-12-04 (RedFalcon): at most 5 Nemeses stand at the stronghold. With a boss: boss + 1 lieutenant +
            -- 3 soldiers; without: 2 lieutenants + 3 soldiers; empty places filled with what's left (soldiers first,
            -- then lieutenants). Best renown first in each rank (members is already sorted that way). The rest stay
            -- members (bounty hunts) but are not posted.
            -- 2026-12-04 (RedFalcon): lieutenants / soldiers with an accepted hunt contract are on their way to the
            -- hunt spot, so they are left out of that pick entirely (as if they weren't there) and only used if the 5
            -- places can't be filled otherwise: soldiers first, then lieutenants. The boss is never held back.
            local bounties = getSystem("GangRetaliation.GRBounties")
            local byRank, hunted, resting = { {}, {}, {} }, { {}, {}, {} }, {}
            -- 2026-12-04 (RedFalcon): a Nemesis who fled V (or was just made from a fleeing / knocked-out ganger) sits out
            -- the stronghold for a game day, so leaving and coming straight back can't farm them. restDay is stamped
            -- only by fled / knocked-out events (createNemesis / updateNemesis), not by "escaped" (chased V off);
            -- knocked-out Nemeses are away 2-4 days anyway. They stay members.
            local today = gameDay()
            for i, n in ipairs(members) do
                if i > STRONGHOLD_MAX then break end
                local rank = math.max(1, math.min(3, n.rank or 1))
                local since = n.restDay and (today - n.restDay)
                if since and since >= 0 and since < STRONGHOLD_REST_DAYS then
                    table.insert(resting, n)
                    local back = n.restDay + STRONGHOLD_REST_DAYS
                    if not GR.strongholdRestUntil or back < GR.strongholdRestUntil then GR.strongholdRestUntil = back end
                elseif rank < 3 and bounties and bounties:HasAcceptedHunt(n.id) then
                    table.insert(hunted[rank], n)
                else
                    table.insert(byRank[rank], n)
                end
            end
            local posted, count = {}, { 0, 0, 0 }
            local function take(rank, max, pool)
                for _, n in ipairs((pool or byRank)[rank]) do
                    if max <= 0 or #posted >= STRONGHOLD_NEMESES then return end
                    if not posted[n] then
                        posted[n] = true
                        table.insert(posted, n)
                        count[rank] = count[rank] + 1
                        max = max - 1
                    end
                end
            end
            local hasBoss = #byRank[3] > 0
            take(3, 1)
            take(2, hasBoss and 1 or 2)
            take(1, 3)
            take(1, STRONGHOLD_NEMESES)
            take(2, STRONGHOLD_NEMESES)
            take(1, STRONGHOLD_NEMESES, hunted)
            take(2, STRONGHOLD_NEMESES, hunted)
            for i, n in ipairs(members) do
                if i > STRONGHOLD_MAX then break end
                if not posted[n] then sys:Unpost(n.id) end
            end
            -- Guards grow with rank and with the number of Nemeses: 5 + 4 boss + 3 per lieutenant + 1 per soldier
            -- (boss + 1 lieutenant + 3 soldiers = 15 guards, 20 bodies).
            local guards = 5 + 4 * count[3] + 3 * count[2] + count[1]
            guards = math.min(guards, STRONGHOLD_MAX - #posted)
            -- 2026-12-05: the first living places of the gang's crew (Normal / Weak fixed per place). A gang the roster
            -- doesn't have keeps the old random list.
            local crew = ensureCrew(campaign, gang, today)
            local nNormal, nWeak, nAway, nextBack = 0, 0, 0, nil
            if crew then
                -- Living Normals go out first, then Weak, so the rolled Normals are the ones fielded.
                local entries, slots = {}, {}
                for pass = 1, 2 do
                    for i, slot in ipairs(crew) do
                        if slot.back then
                            if pass == 1 then
                                nAway = nAway + 1
                                if not nextBack or slot.back < nextBack then nextBack = slot.back end
                                if not GR.strongholdRestUntil or slot.back < GR.strongholdRestUntil then GR.strongholdRestUntil = slot.back end
                            end
                        elseif #entries < guards and (slot.w and pass == 2 or not slot.w and pass == 1) then
                            table.insert(entries, slot.e)
                            table.insert(slots, tostring(i))
                            if slot.w then nWeak = nWeak + 1 else nNormal = nNormal + 1 end
                        end
                    end
                end
                guards = #entries
                sys:SetGuards(gang, table.concat(entries, ","))
                sys:SetGuardCrew(gang, table.concat(slots, ","))
            else
                local normal = math.random(5, 8)
                sys:SetGuards(gang, guards > 0 and groupRecords(gang, guards, true, normal) or "")
                sys:SetGuardCrew(gang, "")
                nNormal, nWeak = math.min(normal, guards), math.max(0, guards - normal)
            end
            local rankTag = { "soldado", "teniente", "jefe" }
            local names, held, rest = {}, {}, {}
            for _, n in ipairs(resting) do
                table.insert(rest, string.format("%s (vuelve el dia %.1f)", fullName(n), n.restDay + STRONGHOLD_REST_DAYS))
            end
            for _, n in ipairs(posted) do
                local r = math.max(1, math.min(3, n.rank or 1))
                table.insert(names, fullName(n) .. " (" .. rankTag[r] .. (bounties and r < 3 and bounties:HasAcceptedHunt(n.id) and ", con caza" or "") .. ")")
            end
            for r = 1, 2 do
                for _, n in ipairs(hunted[r]) do
                    if not posted[n] then table.insert(held, fullName(n) .. " (" .. rankTag[r] .. ")") end
                end
            end
            -- Logged only when something in the line changed (the sync re-runs on every save change).
            local line = string.format("Guarida (%s): Nemeses en la guarida: %s | fuera por caza aceptada: %s | descansando tras huir: %s | guardias %d (%d normales, %d debiles)%s",
                gang, #names > 0 and table.concat(names, ", ") or "ninguno", #held > 0 and table.concat(held, ", ") or "ninguno",
                #rest > 0 and table.concat(rest, ", ") or "ninguno", guards, nNormal, nWeak,
                nAway > 0 and string.format(" | tripulacion: %d bajas, el proximo recluta llega el dia %.1f", nAway, nextBack) or "")
            GR.strongholdLines = GR.strongholdLines or {}
            if GR.strongholdLines[gang] ~= line then
                GR.strongholdLines[gang] = line
                debugLog(line)
            end
        end
    end
end

local function strongholdEvents()
    local sys = getSystem("GangRetaliation.GRStronghold")
    if not sys then return end
    local ev = sys:TakeEvent()
    while ev ~= "" do
        local kind, gang = string.match(ev, "^(%a+):(.+)$")
        if kind == "crewlost" then
            -- 2026-12-05 guard crew: "<gang>:<place>:<muerto|nemesis>" -> the place gets a new recruit in 1-2 game days.
            local g, place, why = string.match(gang, "^(.-):(%d+):(%a+)$")
            local campaign = Store.campaign(GR.campaignId)
            local crew = g and campaign.crews and campaign.crews[g]
            local slot = crew and crew[tonumber(place)]
            if slot and not slot.back then
                slot.back = gameDay() + 1 + math.random()
                Store.dirty = true
                GR.strongholdVersion = nil
                debugLog(string.format("Guarida (%s): guardia %s de la tripulacion %s, nuevo recluta el dia %.1f",
                    g, place, why == "nemesis" and "ahora es Nemesis" or "caido", slot.back))
            end
        elseif kind == "cleared" then
            local msgKey = "GR-MsgStrongholdCleared"
            local msg = string.format(text(msgKey, "The %s stronghold has fallen."), Names.gangLabel(gang))
            notify(msg)
            History.record(msgKey, { gang }, {}, { Names.gangLabel(gang) })
        elseif kind == "movingsoon" then
            local fallbacks = {
                "Hey V. A little bird told me that the %s are moving their base tomorrow. Just thought you should know.",
                "Word on the street is that tomorrow the %s are finding a new home. Do with that what you will.",
                "Tomorrow is moving day for the %s. Maybe you make sure all their trucks are loaded.",
                "You don't know who I am, but I'm going straight. Tomorrow the %s are relocating. Just FYI.",
            }
            local pick = math.random(1, 4)
            local msgKey = "GR-SmsMovingSoon-" .. pick
            local msg = string.format(text(msgKey, fallbacks[pick]), Names.gangLabel(gang))
            local phone = getSystem("GangRetaliation.GRPhone")
            local from = text("GR-SmsCallerUnknown", "Unknown Caller")
            if phone then phone:SendMoving(gang, pick, from, msg) else notify(msg) end
        end
        ev = sys:TakeEvent()
    end
end

local SITE_GANGS = {}
for gang in pairs(Names.gangLabels) do table.insert(SITE_GANGS, gang) end
table.sort(SITE_GANGS)

local function siteContext(campaign)
    local now = os.clock()
    if GR.siteCtx and now - GR.siteCtx.t < 1 then return GR.siteCtx end
    local warSys = getSystem("GangRetaliation.GRWar")
    local spawner = getSpawner()
    local district = warSys and warSys:GetCurrentDistrict() or ""
    local set = (warSys and War.districtGangs(campaign, district))
        or Ambush.parseGangs(spawner and spawner:GetDistrictGangs() or "")
    local list = {}
    for gang in pairs(set) do table.insert(list, gang) end
    table.sort(list)
    GR.siteCtx = { t = now, district = district, label = districtLabel(campaign, district), gangs = list }
    return GR.siteCtx
end

local function updateHierarchy(feudChance, policeChance)
    local settings = getSettings()
    local spawner = getSpawner()
    if not settings or not spawner or not settings.enabled then return end

    local ctx = {
        day = gameDay(),
        settings = {
            vacancyDays = settings.vacancyDays,
            feudChancePercent = feudChance or settings.feudChancePercent,
            policeChancePercent = policeChance or settings.policeChancePercent,
            maxPerGang = settings.maxPerGang,
            returnChancePercent = settings.returnChancePercent,
        },
        random = math.random,
        isSpawned = function(id) return spawner:IsNemesisSpawned(id) end,
        hasBounty = function(id)
            local bounties = getSystem("GangRetaliation.GRBounties")
            return bounties ~= nil and bounties:HasOpenBounty(id)
        end,
        addNemesis = function(data) return Store.addNemesis(GR.campaignId, data) end,
        event = hierarchyEvent,
    }
    local campaign = Store.ensureCampaign(GR.campaignId)
    if Hierarchy.seed(campaign, ctx) then
        debugLog("Campana nueva: cupulas de las bandas creadas (" .. #campaign.nemeses .. " Nemesis)")
        Store.save()
    end
    Hierarchy.update(campaign, ctx)
    updateWar(campaign, settings)
end

local function menuTraits(n)
    local lines = {}
    for _, t in ipairs(n.traits or {}) do
        if t.revealed then
            local full = traitName(t.key)
            local sign = Traits.isWeakness(t.key) and "-" or "+"
            table.insert(lines, sign .. "|" .. text("GR-TraitShort-" .. t.key, full) .. "|" .. full)
        else
            table.insert(lines, "?|???|" .. text("GR-MenuScanHint", "??? - scan them to find out"))
        end
    end
    return table.concat(lines, "\n")
end

local function renownHint(n)
    local rank = n.rank or 1
    if rank >= Hierarchy.BOSS then
        return text("GR-MenuRenownTop", "At the top. They only fall if you kill them or someone overthrows them.")
    end
    local need = Hierarchy.fastRenown[rank + 1] - (n.renown or 0)
    local nextRank = rankLabel(rank + 1, n.gender)
    if need <= 0 then
        return string.format(text("GR-MenuRenownReady", "Ready to become %s as soon as a spot opens."), nextRank)
    end
    return string.format(text("GR-MenuRenownNeed", "%d more for a fast promotion to %s."), need, nextRank)
end

local function vacancyNote(campaign, gang, rank)
    local state = campaign.hierarchy and campaign.hierarchy[gang]
    local since = state and state.vacant and state.vacant[tostring(rank)]
    local settings = getSettings()
    if not since or not settings then return "" end
    local left = settings.vacancyDays - (gameDay() - since)
    if left <= 0 then return text("GR-MenuVacantSoon", "Being filled soon") end
    return string.format(text("GR-MenuVacantIn", "Filled in %.1f days"), left)
end

local function pushTerritory(sys, campaign)
    local w = campaign.war
    if not w or not w.order then return end
    local today = gameDay()
    for _, key in ipairs(w.order) do
        local district = w.districts[key]
        local gangs, share = {}, {}
        for gang in pairs(Names.gangLabels) do
            share[gang] = War.influence(key, gang)
            if share[gang] > 0 then table.insert(gangs, gang) end
        end
        table.sort(gangs, function(x, y) return share[x] > share[y] end)
        local parts = {}
        for _, gang in ipairs(gangs) do
            table.insert(parts, gang .. "|" .. Names.gangLabel(gang) .. "|" .. tostring(share[gang]))
        end
        local war = War.activeWarAt(campaign, key)
        local warText = ""
        if war then
            warText = table.concat({ war.a, war.d, War.strength(campaign, war.a, today), War.strength(campaign, war.d, today),
                math.floor(today) - war.start + 1, war.finish - war.start + 1 }, "|")
        end
        sys:AddDistrict(key, district.label or key, district.region or "", War.owner(key) or "", table.concat(parts, ","), warText)
    end
    local ranking = {}
    for _, gang in ipairs(Hierarchy.knownGangs(campaign)) do
        table.insert(ranking, { gang = gang, value = War.strength(campaign, gang, today) })
    end
    table.sort(ranking, function(x, y) return x.value > y.value end)
    for _, r in ipairs(ranking) do
        local losses = War.recentLosses(campaign, r.gang, today)
        local note = ""
        if losses > 0 then
            note = string.format(text("GR-MenuWeakNote", "-%d: V killed %d Nemeses"), losses * War.weakPenalty, losses)
        end
        local left = War.populationPercent(r.gang)
        if left and left < 99.5 then
            note = note .. (note ~= "" and ", " or "") .. string.format(text("GR-MenuHeadcountNote", "%d%% of members left"), math.floor(left + 0.5))
        end
        sys:AddGangStrength(r.gang, Names.gangLabel(r.gang), r.value, note)
    end
    for _, m in ipairs(w.rumors or {}) do
        -- warLine returns (msg, msgKey, args) since the History data-recording redesign - only msg is
        -- wanted here, so it's pulled into a local first instead of passing the call straight through
        -- (as the last argument, all 3 return values would splice into AddRumor's call, which only
        -- takes 2 parameters and errored on every tick until this was caught).
        local msg = warLine(m.kind, m.a, m.d, districtLabel(campaign, m.district))
        sys:AddRumor(string.format(text("GR-MenuDay", "DAY %d"), m.day), msg)
    end
end

-- 2026-12-30: sends only the Nemeses whose shown data changed since the last time (GR.menuRows: id -> what was sent);
-- everything again after a campaign change or when the game made a new GRMenuData (its stamp isn't ours).
-- The rows are compared a slice per frame; what the game sees changes in one frame, in rosterSend.
local function rosterNeedsAll(sys)
    return GR.menuRows == nil or GR.menuRowsCampaign ~= GR.campaignId or sys:GetStamp() ~= GR.menuStamp
end

local function rosterStart(sys, campaign, job)
    job.full = rosterNeedsAll(sys)
    job.known = job.full and {} or GR.menuRows
    job.rows, job.order, job.changed, job.at = {}, {}, {}, 1
    local list = {}
    job.list = list
    for _, n in ipairs(campaign.nemeses) do
        -- Still counts toward the gang's roster cap (Store.countAlive) and exists in the Store, but stays
        -- off this list - and the player's awareness - until processPendingReveals() reveals them.
        if n.gang and not n.pendingReveal then table.insert(list, n) end
    end
    table.sort(list, function(a, b)
        if a.gang ~= b.gang then return Names.gangLabel(a.gang) < Names.gangLabel(b.gang) end
        local aDead, bDead = a.status == "dead", b.status == "dead"
        if aDead ~= bDead then return bDead end
        if aDead and (a.diedAt or 0) ~= (b.diedAt or 0) then return (a.diedAt or 0) < (b.diedAt or 0) end
        return (a.renown or 0) > (b.renown or 0)
    end)

    job.lang = lang()
end

local function rosterRows(job, budgetMs)
    local started = os.clock()
    local l, known, rows, order = job.lang, job.known, job.rows, job.order
    while job.at <= #job.list do
        local n = job.list[job.at]
        job.at = job.at + 1
        local cause = ""
        if n.status == "dead" then
            if n.diedBy == "feud" then
                cause = text("GR-MenuDiedFeud", "Killed by their own gang")
            elseif n.diedBy == "police" then
                cause = text("GR-MenuDiedPolice", "Killed by the NCPD")
            elseif n.diedBy == "gang" then
                cause = string.format(text("GR-MenuDiedGang", "Killed by the %s"), Names.gangLabel(n.diedByGang))
            elseif n.diedBy == "other" then
                cause = text("GR-MenuDiedOther", "Died in unclear circumstances")
            else
                cause = text("GR-MenuDiedV", "Killed by V")
            end
        end
        local title = Names.title(n, l)

        local escapes = (n.escapes or 0) + ((n.origin == "escaped" or n.origin == "fled" or n.origin == "escapeddismembered" or n.origin == "fleddismembered") and 1 or 0)
        local label, known_v, traits, hint = Names.gangLabel(n.gang), Ambush.hasMetV(n), menuTraits(n), renownHint(n)
        local origin, keys = text("GR-Origin-" .. (n.origin or "escaped"), n.origin or ""), Traits.csv(n)
        -- look + look history for the optional portrait addon (GR itself never reads these back)
        local past = {}
        for _, h in ipairs(n.lookHistory or {}) do
            table.insert(past, (h.app or "") .. "|" .. (h.set or "") .. "|" .. (h.why or "first"))
        end
        local look, set, why, looks = n.appearance or "", Looks.templateOf(n), n.lookWhy or "first", table.concat(past, ";")
        local row = table.concat({ n.gang, label, n.rank or 1, tostring(n.status == "dead"), n.name or "?", title or "", tostring(known_v),
            n.renown or 0, traits, hint, origin, cause, n.encounters or 1, escapes, n.ambushes or 0, n.gigs or 0, keys, look,
            tostring(set), why, looks }, "\1")
        rows[n.id] = row
        order[#order + 1] = n.id
        if known[n.id] ~= row then
            local gang, rank, dead, name, renown = n.gang, n.rank or 1, n.status == "dead", n.name or "?", n.renown or 0
            local met, ambushes, gigs, id = n.encounters or 1, n.ambushes or 0, n.gigs or 0, n.id
            table.insert(job.changed, function(sys)
                sys:Add(gang, label, rank, dead, name, title or "", known_v, renown)
                sys:AddDetail(traits, hint, origin, cause)
                sys:AddStats(met, escapes, ambushes, gigs)
                sys:AddIds(id, keys)
                sys:AddLook(look, set, why, looks)
            end)
        end
        if budgetMs and (os.clock() - started) * 1000 >= budgetMs then return false end
    end
    return true
end

local function rosterSend(sys, job)
    local full, rows, sent = job.full, job.rows, #job.changed
    GR.menuRows = nil -- an error below = everything again next time
    if full then sys:Clear() end
    for _, add in ipairs(job.changed) do add(sys) end
    local ids = table.concat(job.order, ",")
    if full or sent > 0 or ids ~= GR.menuOrder then sys:Arrange(ids) end
    if full then
        GR.menuStamp = (GR.menuStamp or 0) + 1
        sys:SetStamp(GR.menuStamp)
        debugLog("Menu: lista completa enviada (" .. sent .. " Nemesis)")
    end
    GR.menuRows, GR.menuOrder, GR.menuRowsCampaign = rows, ids, GR.campaignId
end

-- One step of the menu refresh; true = finished. budgetMs = nil does the whole refresh at once.
-- job.roster = false: only the territory, vacancy and rumour texts (they change with time).
local menuStep
menuStep = function(job, budgetMs)
    local sys = getSystem("GangRetaliation.GRMenuData")
    if not sys then return true end
    local campaign = Store.campaign(GR.campaignId)
    if not job.started then
        job.started = true
        Names.refreshLabels()
        if job.roster or GR.menuRows == nil then
            rosterStart(sys, campaign, job)
            if budgetMs then return false end
        end
    end
    if job.list then
        if not rosterRows(job, budgetMs) then return false end
        if not job.checked then
            job.checked = true
            if budgetMs then return false end
        end
        -- The game made a new GRMenuData meanwhile: only the changed rows wouldn't be enough.
        if not job.full and rosterNeedsAll(sys) then
            job.started, job.checked, job.list, job.roster = nil, nil, nil, true
            return menuStep(job, budgetMs)
        end
        rosterSend(sys, job)
        job.list = nil
        if budgetMs then return false end
    end
    sys:ClearInfo()
    for _, gang in ipairs(Hierarchy.knownGangs(campaign)) do
        sys:SetVacancy(gang, vacancyNote(campaign, gang, 3), vacancyNote(campaign, gang, 2))
    end
    pushTerritory(sys, campaign)
    return true
end

local function stepMenu(job, budgetMs)
    job.texts = job.texts or {}
    GR.textCache = job.texts
    local ok, done = pcall(menuStep, job, budgetMs)
    GR.textCache = nil
    if not ok then
        GR.menuRows = nil
        error(done, 0)
    end
    return done
end

local function processReveals()
    local sys = getSystem("GangRetaliation.GRTraits")
    if not sys then return end
    local count = sys:GetRevealCount()
    if count == 0 then return end

    for i = 0, count - 1 do
        local id, what = string.match(sys:GetReveal(i) or "", "^(%d+):(.+)$")
        local gang = id == "0" and string.match(what, "^intel:(.+)$")
        local n = id and not gang and findNemesis(tonumber(id))
        if gang then
            local best, pool = 0, {}
            for _, c in ipairs(Store.campaign(GR.campaignId).nemeses) do
                local hidden = {}
                for _, t in ipairs(c.traits or {}) do if not t.revealed then table.insert(hidden, t) end end
                local rank = c.rank or 1
                if c.gang == gang and c.status ~= "dead" and #hidden > 0 and rank >= best then
                    if rank > best then best, pool = rank, {} end
                    table.insert(pool, { n = c, hidden = hidden })
                end
            end
            local pick = pool[1] and pool[math.random(#pool)]
            if pick then
                local t = pick.hidden[math.random(#pick.hidden)]
                t.revealed = true
                Store.dirty = true
                local weak = Traits.isWeakness(t.key)
                local msgKey = weak and "GR-MsgIntelWeak" or "GR-MsgIntelStrong"
                local msg = string.format(text(msgKey, weak and "Intel on %s - weakness: %s" or "Intel on %s - strength: %s"), fullName(pick.n), traitName(t.key))
                notify(msg)
                History.record(msgKey, { pick.n.gang }, { pick.n.name }, { fullName(pick.n), traitName(t.key) })
                print(string.format("[GangRetaliation] Intel: shard revela rasgo %s de Nemesis #%s (%s, %s)", t.key, tostring(pick.n.id), gang, ({ "Soldado", "Teniente", "Jefe" })[best] or "?"))
            else
                print("[GangRetaliation] Intel: shard sin rasgos por revelar (" .. gang .. ")")
            end
        end
        if n then
            if what == "scan" then
                if Traits.revealAll(n) then
                    local none = text("GR-UiNone", "none")
                    local strong = Traits.list(n, traitName, false, true)
                    local weak = Traits.list(n, traitName, true, true)
                    local msgKey = "GR-MsgScan"
                    local msg = string.format(text(msgKey, "%s - Strengths: %s. Weaknesses: %s."), Names.display(n, lang()), strong ~= "" and strong or none, weak ~= "" and weak or none)
                    notify(msg)
                    History.record(msgKey, { n.gang }, { n.name }, { Names.display(n, lang()), strong ~= "" and strong or none, weak ~= "" and weak or none })
                end
            elseif Traits.reveal(n, what) then
                local key = Traits.isWeakness(what) and "GR-MsgTraitWeak" or "GR-MsgTraitStrong"
                local fallback = Traits.isWeakness(what) and "Weakness found - %s: %s" or "Strength found - %s: %s"
                local msg = string.format(text(key, fallback), Names.display(n, lang()), traitName(what))
                notify(msg)
                History.record(key, { n.gang }, { n.name }, { Names.display(n, lang()), traitName(what) })
            end
            Store.dirty = true
        end
    end
    sys:ClearReveals()
end

local function purgeMachines()
    local spawner = getSpawner()
    local nemeses = Store.campaign(GR.campaignId).nemeses
    for i = #nemeses, 1, -1 do
        local n = nemeses[i]
        if spawner and n.status ~= "dead" and type(n.recordID) == "string" and spawner:IsMachineRecordID(n.recordID) then
            print(string.format("[GangRetaliation] Nemesis #%s (%s) borrado: su record es una maquina (%s)", tostring(n.id), tostring(n.gang), n.recordID))
            table.remove(nemeses, i)
            Store.dirty = true
        end
    end
end

-- Once a minute of play: "Fallen Nemeses kept per gang". The data file is copied once before the first removal.
function GR.trimFallen()
    local settings, bounties, rewards = getSettings(), getSystem("GangRetaliation.GRBounties"), getSystem("GangRetaliation.GRRewards")
    if not settings or not settings.enabled or not bounties or not rewards then return end
    local campaign = Store.campaign(GR.campaignId)
    local removed = Hierarchy.trimFallen(campaign, settings.maxFallen, gameDay(), War.weakDays, function(n)
        -- a contract still on the Bounties screen or a weapon of theirs V got: both show their name
        return bounties:HasAnyBounty(n.id) or rewards:HasGiven(n.id)
    end, function()
        local ok = Store.backupOnce(".before_fallen_cleanup")
        if not ok then print("[GangRetaliation] Caidos: no se pudo guardar la copia, no se borra nada") end
        return ok
    end)
    if removed > 0 then
        Store.dirty = true
        debugLog(string.format("Caidos: %d Nemesis antiguos borrados (limite %d por banda), quedan %d", removed, settings.maxFallen, #campaign.nemeses))
    end
end

local function refreshCampaign()
    if not Game.GetPlayer() then
        GR.campaignId = 0
        return
    end
    local sys = getSystem("GangRetaliation.GRSystem")
    if not sys then return end

    if not sys:IsInGame() then
        GR.campaignId = 0
        return
    end

    local id = sys:GetCampaignId()
    if id == 0 then GR.campaignId = 0 return end
    local token = sys:GetSessionToken()
    if id ~= 0 and (id ~= GR.campaignId or token ~= GR.sessionToken) then
        GR.campaignId = id
        GR.sessionToken = token
        GR.pendingAmbush = nil
        GR.gigRolled = {}
        GR.encounterId = nil
        GR.strongholdVersion = nil
        GR.rewardsVersion = nil
        GR.menuVersion = nil
        GR.passes, GR.passLog = {}, nil -- what was still waiting belongs to the session before
        debugLog("Campana activa: " .. tostring(id))
        if Store.loadMs then
            debugLog(string.format("Lectura del archivo al iniciar el juego: %.1f ms, %d KB%s", Store.loadMs, math.floor(Store.loadBytes / 1024),
                Store.loadNote and (" | " .. Store.loadNote) or ""))
            Store.loadMs = nil
        end

        GR.warmup = 15

        GR.hierarchyNow = true
    end
end

local function onDismemberment(self, bodyPart, woundType, strength, isCritical)
    local ok, err = pcall(function()
        local label = tostring(bodyPart)
        debugLog(string.format("Desmembramiento: bodyPart=%s woundType=%s strength=%s isCritical=%s",
            label, tostring(woundType), tostring(strength), tostring(isCritical)))
        if label:lower():find("head") then
            local entity = self:GetEntity()
            local spawner = getSpawner()
            if entity and spawner then
                spawner:MarkHeadRemoved(entity:GetEntityID())
                debugLog("Decapitacion detectada, marcada para muerte confirmada")
            end
        -- 2026-12-30 (RedFalcon: "treat it the same", Dieudonné Louis #667): BODY + COARSE + critical = blown apart.
        -- An ordinary bullet hole in the torso is BODY + HOLE, not critical.
        elseif isCritical and label:find("BODY", 1, true) and tostring(woundType):find("COARSE", 1, true) then
            local entity = self:GetEntity()
            local spawner = getSpawner()
            if entity and spawner then
                spawner:MarkBlownApart(entity:GetEntityID())
                debugLog("Cuerpo destrozado detectado, marcado para muerte confirmada")
            end
        end
    end)
    if not ok then
        print("[GangRetaliation] Error en gancho DoDismemberment: " .. tostring(err))
    end
end

-- 2026-11-22: gamelog.log (CET's own file) only reliably flushes on a clean game exit - a crash (as
-- happened this same session) loses whatever was still buffered, including the tail of exactly the
-- debug trail you'd want to diagnose the crash with. This mirrors every PushDebugLine call (the same
-- text already shown on the on-screen debug panel, GRHud.reds) into its own file instead, flushed after
-- every line, so it survives a crash - not gated on the Debug Log setting, since it IS that log.
local debugLogFile = nil
local function appendDebugLogLine(msg)
    if not debugLogFile then
        debugLogFile = io.open("data/debug_onscreen.log", "a")
    end
    if debugLogFile then
        debugLogFile:write(os.date("%Y-%m-%d %H:%M:%S") .. "  " .. tostring(msg) .. "\n")
        debugLogFile:flush()
    end
end

local function onPushDebugLine(self, msg)
    -- 2026-12-07: the file is its own setting now (Gang Retaliation Event Log); the panel toggle is display-only.
    local settings = getSettings()
    if not settings or not settings.eventLog then return end
    local ok, err = pcall(appendDebugLogLine, msg)
    if not ok then
        print("[GangRetaliation] Error en gancho PushDebugLine: " .. tostring(err))
    end
end

registerForEvent("onInit", function()
    math.randomseed(os.time())
    Store.load()
    History.init(getSystem, gameDay, appendDebugLogLine)

    local okObserve, errObserve = pcall(function()
        Observe("gameDismembermentComponent", "DoDismemberment", onDismemberment)
    end)
    if not okObserve then
        print("[GangRetaliation] No se pudo enganchar DoDismemberment, la deteccion de decapitacion queda inactiva: " .. tostring(errObserve))
    end

    local okObserveDebug, errObserveDebug = pcall(function()
        Observe("GangRetaliation.GRHud", "PushDebugLine", onPushDebugLine)
    end)
    if not okObserveDebug then
        print("[GangRetaliation] No se pudo enganchar PushDebugLine, el log de depuracion a archivo queda inactivo: " .. tostring(errObserveDebug))
    end

    print("[GangRetaliation] CET cargado")
end)

registerForEvent("onShutdown", function()
    Store.onSaved = nil -- its log line calls into the game, which is closing
    if Store.pending() then Store.saveNow() end
    if debugLogFile then
        debugLogFile:close()
        debugLogFile = nil
    end
end)

GR.prof = { cur = {}, last = {}, window = 0, counts = "", state = "" }
local function profAdd(sections, name, ms)
    local s = sections[name]
    if not s then
        s = { calls = 0, total = 0, max = 0 }
        sections[name] = s
    end
    s.calls, s.total, s.max = s.calls + 1, s.total + ms, math.max(s.max, ms)
end

local function prof(name, fn, ...)
    if not GR.dev then return fn(...) end
    local t0 = os.clock()
    local a, b = fn(...)
    local ms = (os.clock() - t0) * 1000
    profAdd(GR.prof.cur, name, ms)
    if GR.bench and GR.bench.measuring then profAdd(GR.bench.sections, name, ms) end
    return a, b
end

-- The passes over the whole Nemesis list that run after a change get a frame each instead of all landing on the same
-- tick (2026-12-30). Each entry is { key, name for prof, label for the log, fn }; fn returns false while it isn't done.
GR.passes = {}
GR.passSliceMs = 2
local function notePass(label, ms)
    local t = GR.passLog or { ms = 0, frames = 0, peak = 0, order = {}, by = {} }
    GR.passLog = t
    t.ms, t.frames, t.peak = t.ms + ms, t.frames + 1, math.max(t.peak, ms)
    if not t.by[label] then table.insert(t.order, label) end
    t.by[label] = (t.by[label] or 0) + ms
end

local function queuePass(key, name, label, fn)
    table.insert(GR.passes, { key = key, name = name, label = label, fn = fn })
end

local function hasPass(key)
    for _, pass in ipairs(GR.passes) do if pass.key == key then return true end end
    return false
end

local function runPass()
    local pass = GR.passes[1]
    if not pass then return end
    local started = os.clock()
    local ok, done = prof(pass.name, pcall, pass.fn)
    if pass.label then notePass(pass.label, (os.clock() - started) * 1000) end
    if not ok then print("[GangRetaliation] Error en " .. pass.name .. ": " .. tostring(done)) end
    if not ok or done ~= false then table.remove(GR.passes, 1) end
    local t = GR.passLog
    if #GR.passes == 0 and t then
        GR.passLog = nil
        local parts = {}
        for _, label in ipairs(t.order) do table.insert(parts, string.format("%s %.1f", label, t.by[label])) end
        debugLog(string.format("Repaso de Nemesis: %.1f ms en %d cuadros (el peor %.1f): %s", t.ms, t.frames, t.peak, table.concat(parts, ", ")))
    end
end

local function update(delta)
    GR.fleeTimer = (GR.fleeTimer or 0) + delta
    local tick = GR.fleeTimer >= 1
    if tick then
        GR.fleeTimer = 0
        prof("refreshCampaign", refreshCampaign)
        History.onCampaignTick(GR.campaignId)
    end
    if GR.campaignId == 0 then return end
    -- 2026-12-14 (RedFalcon: events back to back after leaving the game in the menu): sim time stops while paused but
    -- os.time() doesn't, so every cooldown ran out in the menu and the events piled up on resume. While paused, push the
    -- cooldown stamps forward by the paused time and skip the minute rolls (onUpdate still runs in the pause menu).
    -- Checked twice a second, not every frame.
    GR.pauseAcc = (GR.pauseAcc or 0) + delta
    if GR.pauseAcc >= 0.5 then
        local spP = getSpawner()
        local sim = spP and spP:GetTime() or nil
        GR.paused = sim ~= nil and GR.lastSim ~= nil and sim <= GR.lastSim
        GR.lastSim = sim
        if GR.paused then
            local c = Store.campaign(GR.campaignId)
            for _, key in ipairs({ "lastAmbush", "lastSkirmish", "lastRaid", "lastEvent" }) do
                if c and c[key] then c[key] = c[key] + GR.pauseAcc end
            end
        end
        GR.pauseAcc = 0
    end
    -- 2026-12-11: sidewalk routes (Sidewalks.reds) hand over legs 4x a second; the call returns at once when idle.
    GR.routeTimer = (GR.routeTimer or 0) + delta
    if GR.routeTimer >= 0.25 then
        GR.routeTimer = 0
        local routes = getSystem("GangRetaliation.GRWalkRoutes")
        if routes then
            prof("WalkRoutes:Tick", function() routes:Tick() end)
            GR.routePlanning = routes:IsPlanning()
        end
    elseif GR.routePlanning then
        -- 2026-12-30: the route search itself runs a little every frame instead of ~25 ms at once
        local routes = getSystem("GangRetaliation.GRWalkRoutes")
        GR.routePlanning = routes ~= nil and routes:PlanFrame()
    end
    if tick then prof("noteKilledBy", noteKilledBy) end -- also during the warm-up: V can die right after loading
    if (GR.warmup or 0) > 0 then
        GR.warmup = GR.warmup - delta
        return
    end
    -- 2026-12-10: "Max Nemeses per gang" changed -> run the hierarchy now, so a lowered max culls straight away
    local maxSettings = getSettings()
    -- 2026-12-21: once per install, a saved war chance of 30 (the old default) becomes the new 70 (Settings.reds)
    if maxSettings and Store.data and not Store.data.warChance70 then
        local ok, changed = pcall(function() return maxSettings:MigrateWarChance() end)
        if ok then
            Store.data.warChance70 = true
            Store.dirty = true
            if changed then print("[GangRetaliation] Ajustes: guerra nueva 30% -> 70%") end
        end
    end
    -- 2026-12-28: the first time Combat Evolved is found, "Last one standing flees" is turned off, once (Settings.reds)
    if tick and maxSettings and Store.data and not Store.data.ceLastMan then
        local ok, res = pcall(function() return maxSettings:LastManForCombatEvolved() end)
        if ok and res and res > 0 then
            Store.data.ceLastMan = true
            Store.dirty = true
            if res == 2 then print("[GangRetaliation] Ajustes: Combat Evolved detectado, el ultimo en pie ya no huye") end
        end
    end
    if maxSettings and maxSettings.maxPerGang ~= GR.lastMaxPerGang then
        if GR.lastMaxPerGang then GR.hierarchyNow = true end
        GR.lastMaxPerGang = maxSettings.maxPerGang
    end
    -- 2026-12-29 (RedFalcon: "link war days with the 24 hour cycle ... if time is skipped it should still check it"): a new
    -- game day runs the Nemesis + war check at once instead of at the next 60 s mark, so back-to-back time skips each
    -- count (one skip is 24 h at most, so it crosses midnight once).
    if tick and not GR.paused then
        local day = math.floor(gameDay())
        if day ~= GR.checkedDay then
            if GR.checkedDay then debugLog("Dia nuevo " .. day .. ": se revisan Nemesis y guerras") end
            GR.checkedDay = day
            GR.hierarchyNow = true
        end
    end
    if GR.hierarchyNow then
        GR.hierarchyNow = false
        local okP, errP = pcall(purgeMachines)
        if not okP then print("[GangRetaliation] Error al borrar Nemesis-maquina: " .. tostring(errP)) end
        local ok, err = prof("updateHierarchy", pcall, updateHierarchy)
        if not ok then print("[GangRetaliation] Error en jerarquia: " .. tostring(err)) end
    end

    runPass()

    if tick then
        if Store.version ~= GR.rosterVersion or GR.campaignId ~= GR.rosterCampaign then
            GR.rosterVersion = Store.version
            GR.rosterCampaign = GR.campaignId
            local looksAt = os.clock()
            local okR, errR = prof("realignRecords", pcall, realignRecords)
            notePass("aspectos", (os.clock() - looksAt) * 1000)
            if not okR then print("[GangRetaliation] Error al ajustar records: " .. tostring(errR)) end
        end
        prof("applyKilledBy", applyKilledBy)
        prof("processPending", processPending)
        prof("processPendingReveals", processPendingReveals)
        prof("processDeaths", processDeaths)
        prof("processVehicleEvaded", processVehicleEvaded)
        prof("checkEncounter", checkEncounter)
        prof("checkRaid", checkRaid)
        prof("processAppearances", processAppearances)
        prof("processReveals", processReveals)

        local det = getDetection()
        if det then prof("Detection:UpdateFleeing", function() det:UpdateFleeing() end) end
        -- 2026-12-05: game spawns that got away are removed here. Entity.Dispose() works from CET but not when
        -- declared from redscript, so GRDetection.RemoveEscaped queues the ids and this makes the call.
        if det then
            local n = det:GetDisposeCount()
            if n > 0 then
                for i = 0, n - 1 do
                    local ok, err = pcall(function()
                        local ent = Game.FindEntityByID(det:GetDispose(i))
                        if ent then ent:Dispose() end
                    end)
                    if not ok then print("[GangRetaliation] Error en Dispose: " .. tostring(err)) end
                end
                det:ClearDisposeQueue()
            end
        end
        local speech = getSystem("GangRetaliation.GRSpeech")
        if speech then prof("Speech:Tick", function() speech:Tick() end) end
        local spawner = getSpawner()
        if spawner then prof("Spawner:Tick", function() spawner:Tick() end) end
        local warSys = getSystem("GangRetaliation.GRWar")
        if warSys then prof("War:Tick", function() warSys:Tick() end) end
        prof("trackEvents", pcall, GR.trackEvents)
        -- 2026-12-05: stronghold events (crew losses) before the stronghold sync, so a guard just promoted to Nemesis
        -- frees its crew place before the sync sees "a Nemesis wears this guard's face".
        prof("strongholdEvents", pcall, strongholdEvents)
        -- 2026-12-04 (RedFalcon): accepting / closing a hunt contract changes who is posted, so re-send then too.
        local huntBounties = getSystem("GangRetaliation.GRBounties")
        local huntStamp = huntBounties and huntBounties:HuntStamp() or 0
        -- Both go before a menu refresh that is still under way. A push still waiting (very low fps) = next tick.
        if not hasPass("strongholdTick") then
            -- Always right after the sync below: its tick must not see the members from before the change.
            table.insert(GR.passes, 1, { key = "strongholdTick", name = "Stronghold:Tick", fn = function()
                local stronghold = getSystem("GangRetaliation.GRStronghold")
                if stronghold then stronghold:Tick() end
            end })
            if Store.version ~= GR.strongholdVersion or GR.campaignId ~= GR.strongholdCampaign or huntStamp ~= GR.strongholdHunts
                or (GR.strongholdRestUntil and gameDay() >= GR.strongholdRestUntil) then
                GR.strongholdVersion = Store.version
                GR.strongholdHunts = huntStamp
                GR.strongholdCampaign = GR.campaignId
                table.insert(GR.passes, 1, { key = "stronghold", name = "pushStronghold", label = "guaridas", fn = pushStronghold })
            end
        end
        -- 2026-12-22: names pushed right after a load stay English until the next push (the texts aren't there yet), so
        -- push them again as soon as the texts arrive or change language.
        local textsStamp = text("GR-Lang", "") .. "|" .. text("GR-MenuDay", "") .. "|" .. text("GR-Gangs-TygerClaws", "")
        if textsStamp ~= GR.textsStamp then
            GR.textsStamp = textsStamp
            GR.menuVersion, GR.rewardsVersion = nil, nil
        end
        if (Store.version ~= GR.rewardsVersion or GR.campaignId ~= GR.rewardsCampaign) and not hasPass("rewards") then
            GR.rewardsVersion = Store.version
            GR.rewardsCampaign = GR.campaignId
            queuePass("rewards", "pushRewardNames", "armas", pushRewardNames)
        end
        prof("updatePendingAmbush", pcall, updatePendingAmbush)
        prof("updateHomes", pcall, updateHomes)
        GR.menuTimer = (GR.menuTimer or 0) + 1
        local menuSys = getSystem("GangRetaliation.GRMenuData")
        local roster = Store.version ~= GR.menuVersion or GR.campaignId ~= GR.menuCampaign
            or (menuSys ~= nil and menuSys:GetStamp() ~= GR.menuStamp)
        if (roster or GR.menuTimer >= 30) and not hasPass("menu") then
            GR.menuTimer = 0
            GR.menuVersion = Store.version
            GR.menuCampaign = GR.campaignId
            local job = { roster = roster }
            queuePass("menu", "pushMenu", "menu", function() return stepMenu(job, GR.passSliceMs) end)
        end
        -- 2026-12-06 (RedFalcon): GR Spawn Studio's "No Gang Retaliation events" sets GR.holdEvents (not saved).
        if not GR.holdEvents and not GR.paused then
            local ok, result = prof("tryGig", pcall, tryGig, false)
            if result then debugLog("Gig: " .. tostring(result)) end
            local okE, resultE = prof("tryExternalSquad", pcall, tryExternalSquad)
            if resultE then debugLog("Escuadron externo: " .. tostring(resultE)) end
        end
    end

    if not GR.paused then GR.ambushTimer = (GR.ambushTimer or 0) + delta end
    if tick and (GR.ambushTimer or 0) >= 60 then
        GR.ambushTimer = 0
        if GR.holdEvents then
            debugLog("Eventos: en pausa (GR Spawn Studio)")
        else
            local ok, result = prof("tryAmbush", pcall, tryAmbush, false)
            debugLog("Emboscada: " .. tostring(result))
            local okV, resultV = prof("tryVehicleChase", pcall, tryVehicleChase, false)
            debugLog("Persecucion: " .. tostring(resultV))
        end
        local okH, errH = prof("updateHierarchy", pcall, updateHierarchy)
        if not okH then print("[GangRetaliation] Error en jerarquia: " .. tostring(errH)) end
        local okT, errT = prof("trimFallen", pcall, GR.trimFallen)
        if not okT then print("[GangRetaliation] Error al borrar caidos: " .. tostring(errT)) end
        if not GR.holdEvents then
            local okS, resultS = prof("trySkirmish", pcall, trySkirmish, false)
            debugLog("Escaramuza: " .. tostring(resultS))
            local okR, resultR = prof("tryRaid", pcall, tryRaid, false)
            debugLog("Redada: " .. tostring(resultR))
        end
        local intelSys = getSystem("GangRetaliation.GRIntelSystem")
        if intelSys then
            local okSweep, swept = pcall(function() return intelSys:SweepPlayerInventory() end)
            if okSweep and swept and swept > 0 then
                debugLog("Intel: " .. swept .. " Intel Shard(s) sobrantes retirados del inventario")
            end
        end
    end

    flushMessages(delta)

end

GR.perf = { sum = 0, frames = 0, peak = 0, time = 0, avgMs = 0, peakMs = 0 }
GR.fly = { on = false, f = 0, b = 0, l = 0, r = 0, up = 0, down = 0, fast = false, godUntil = 0 }

local function setFlyGod(on)
    local player = Game.GetPlayer()
    if not player then return end
    local god = Game.GetGodModeSystem()
    if on then
        god:AddGodMode(player:GetEntityID(), gameGodModeType.Invulnerable, CName.new("GRFly"))
    else
        god:RemoveGodMode(player:GetEntityID(), gameGodModeType.Invulnerable, CName.new("GRFly"))
    end
end

local function toggleFly()
    local fly = GR.fly
    local player = Game.GetPlayer()
    if not player then return end
    fly.on = not fly.on
    if fly.on then
        fly.hold = player:GetWorldPosition()
        fly.godUntil = 0
        setFlyGod(true)
    else
        fly.godUntil = os.clock() + 10
    end
end

local function updateFly(delta)
    local fly = GR.fly
    if not fly.on then
        if fly.godUntil > 0 and os.clock() > fly.godUntil then
            fly.godUntil = 0
            setFlyGod(false)
        end
        return
    end
    local player = Game.GetPlayer()
    if not player or not fly.hold then return end
    local cam = Game.GetCameraSystem()
    local fwd, right = cam:GetActiveCameraForward(), cam:GetActiveCameraRight()
    local step = (fly.fast and 60 or 15) * math.min(delta, 0.1)
    local ahead, side, lift = fly.f - fly.b, fly.r - fly.l, fly.up - fly.down
    local h = fly.hold
    fly.hold = ToVector4{
        x = h.x + (fwd.x * ahead + right.x * side) * step,
        y = h.y + (fwd.y * ahead + right.y * side) * step,
        z = h.z + (fwd.z * ahead + lift) * step,
        w = 1,
    }
    Game.GetTeleportationFacility():Teleport(player, fly.hold, ToEulerAngles{ roll = 0, pitch = 0, yaw = player:GetWorldYaw() })
end

if GR.dev then
    local function held(key)
        return function(down) GR.fly[key] = down and 1 or 0 end
    end
    registerInput("gr_fly_forward", "Fly: forward", held("f"))
    registerInput("gr_fly_back", "Fly: back", held("b"))
    registerInput("gr_fly_left", "Fly: left", held("l"))
    registerInput("gr_fly_right", "Fly: right", held("r"))
    registerInput("gr_fly_up", "Fly: up", held("up"))
    registerInput("gr_fly_down", "Fly: down", held("down"))
    registerInput("gr_fly_fast", "Fly: fast (hold)", function(down) GR.fly.fast = down end)
    registerHotkey("gr_fly_toggle", "Fly: on/off", function() pcall(toggleFly) end)
    registerHotkey("gr_preview_guards_spawn", "Stronghold: spawn guard preview (non-hostile)", function()
        local ok, res = pcall(function()
            local sh = getSystem("GangRetaliation.GRStronghold")
            local spawner = getSystem("GangRetaliation.GRSpawner")
            if not sh or not spawner then return "missing system" end
            -- Prefer a known nearby site's own roster if one happens to be close by, but that's not
            -- required - fall back to whichever gang actually controls the current district (same
            -- source a real stronghold population draws from, see fillStrongholdGuards above) and
            -- generate a fresh roster on the spot with groupRecords, exactly like a real spawn would.
            local records = sh:GetNearestGuards()
            if records == "" then
                local gang = next(Ambush.parseGangs(spawner:GetDistrictGangs()))
                if not gang then return "no gang controls this district" end
                records = groupRecords(gang, 8)
                if not records then return "no guard records known for " .. gang end
            end
            return spawner:SpawnGuardPreview(records) .. " guard(s) spawned"
        end)
        local msg = ok and res or tostring(res)
        print("[GangRetaliation] Guard preview spawn: " .. msg)
        debugLog("Guard preview spawn: " .. msg)
    end)
    registerHotkey("gr_preview_guards_despawn", "Stronghold: despawn guard preview", function()
        local ok, res = pcall(function()
            local spawner = getSystem("GangRetaliation.GRSpawner")
            if not spawner then return "missing system" end
            return spawner:DespawnGuardPreview() .. " guard(s) removed"
        end)
        local msg = ok and res or tostring(res)
        print("[GangRetaliation] Guard preview despawn: " .. msg)
        debugLog("Guard preview despawn: " .. msg)
    end)
    -- Proof-of-concept only, 2026-11-27: tests whether a self-spawned device entity can anchor a
    -- PlayInDevice workspot for one of our own guards, needs a preview guard spawned first (above) and
    -- ZZ_GRWorkspotTest.archive installed. Not meant to ship.
    registerHotkey("gr_workspot_test", "TEST: workspot on preview guard", function()
        local ok, res = pcall(function()
            local spawner = getSystem("GangRetaliation.GRSpawner")
            if not spawner then return "missing system" end
            return spawner:TestWorkspotNearPlayer()
        end)
        local msg = ok and res or tostring(res)
        print("[GangRetaliation] Workspot test: " .. msg)
        debugLog("Workspot test: " .. msg)
    end)
    registerHotkey("gr_workspot_test_clear", "TEST: clear workspot test device", function()
        local ok, res = pcall(function()
            local spawner = getSystem("GangRetaliation.GRSpawner")
            if not spawner then return "missing system" end
            return spawner:DespawnWorkspotTest()
        end)
        local msg = ok and res or tostring(res)
        print("[GangRetaliation] Workspot test clear: " .. msg)
        debugLog("Workspot test clear: " .. msg)
    end)
    registerHotkey("gr_toggle_v_invisible", "TEST: toggle V invisible to AI", function()
        local ok, res = pcall(function()
            local spawner = getSystem("GangRetaliation.GRSpawner")
            if not spawner then return "missing system" end
            return spawner:ToggleVInvisible()
        end)
        local msg = ok and res or tostring(res)
        print("[GangRetaliation] Toggle V invisible: " .. msg)
        debugLog("Toggle V invisible: " .. msg)
    end)
end

GR.fps = { frames = 0, time = 0, worst = 0, value = 0, worstMs = 0 }
local BENCH_PHASES = {
    { name = "all on" },
    { name = "Lua off", luaOff = true },
    { name = "redscript hooks off", hooksOff = true },
    { name = "all off", luaOff = true, hooksOff = true },
    { name = "all on (again)" },
}
local BENCH_SETTLE, BENCH_MEASURE = 3, 10

local function profiler()
    return getSystem("GangRetaliation.GRProfiler")
end

local function sortedSections(sections, seconds)
    local list = {}
    for name, s in pairs(sections) do
        table.insert(list, { name = name, calls = s.calls, totalMs = s.total, maxMs = s.max, msPerSecond = s.total / seconds })
    end
    table.sort(list, function(a, b) return a.totalMs > b.totalMs end)
    return list
end

local function percentile(values, p)
    if #values == 0 then return 0 end
    table.sort(values)
    return values[math.max(1, math.ceil(#values * p))]
end

local function benchFinish(aborted)
    local b = GR.bench
    GR.bench = nil
    local pr = profiler()
    if pr then pr:SetHooksOff(false) end
    if aborted then
        GR.benchStatus = "Benchmark cancelled"
        return
    end
    local run = { date = os.date("%Y-%m-%d %H:%M:%S"), campaign = GR.campaignId, nemeses = #Store.campaign(GR.campaignId).nemeses, phases = b.results }
    print("[GangRetaliation] PERF ===== benchmark " .. run.date .. " (" .. run.nemeses .. " nemeses) =====")
    for _, r in ipairs(b.results) do
        print(string.format("[GangRetaliation] PERF %-22s %6.1f fps  avg %.2f ms  p99 %.2f ms  worst %.2f ms  lua %.3f ms/s", r.name, r.fps, r.avgFrameMs, r.p99FrameMs, r.worstFrameMs, r.luaMsPerSecond))
    end
    local path = "data/perf_results.json"
    local runs = {}
    local f = io.open(path, "r")
    if f then
        local ok, decoded = pcall(json.decode, f:read("*a"))
        f:close()
        if ok and type(decoded) == "table" then runs = decoded end
    end
    table.insert(runs, run)
    f = io.open(path, "w")
    if f then
        f:write(json.encode(runs))
        f:close()
    end
    GR.benchLast = b.results
    GR.benchStatus = "Benchmark done (" .. run.date .. "), saved to data/perf_results.json"
end

local function benchStep(delta)
    local b = GR.bench
    if GR.overlayOpen then
        b.t, b.measuring = 0, false
        GR.benchStatus = "Benchmark: close the CET overlay to start. Stand still, do not move the camera."
        return
    end
    local phase = BENCH_PHASES[b.phase]
    if b.t == 0 then
        local pr = profiler()
        if pr then pr:SetHooksOff(phase.hooksOff == true) end
    end
    b.t = b.t + delta
    if not b.measuring and b.t >= BENCH_SETTLE then
        b.measuring, b.frames, b.time, b.deltas, b.sections = true, 0, 0, {}, {}
        local pr = profiler()
        if pr then pr:TakeCounts() end
    end
    if b.measuring then
        b.frames, b.time = b.frames + 1, b.time + delta
        table.insert(b.deltas, delta * 1000)
    end
    GR.benchStatus = string.format("Benchmark: phase %d/%d (%s) %.0f s", b.phase, #BENCH_PHASES, phase.name, b.t)
    if b.t >= BENCH_SETTLE + BENCH_MEASURE then
        local pr = profiler()
        local sections = sortedSections(b.sections, b.time)
        local luaMs = 0
        for _, s in ipairs(sections) do luaMs = luaMs + s.msPerSecond end
        local worst = 0
        for _, d in ipairs(b.deltas) do worst = math.max(worst, d) end
        table.insert(b.results, {
            name = phase.name,
            fps = b.frames / b.time,
            avgFrameMs = b.time * 1000 / b.frames,
            p99FrameMs = percentile(b.deltas, 0.99),
            worstFrameMs = worst,
            luaMsPerSecond = luaMs,
            luaSections = sections,
            hookCalls = pr and pr:TakeCounts() or "",
            state = pr and pr:GetState() or "",
        })
        b.phase, b.t, b.measuring = b.phase + 1, 0, false
        if b.phase > #BENCH_PHASES then benchFinish(false) end
    end
end

-- 2026-12-01 (RedFalcon: "can you add the enemy look export button"): polls GRLookDump (LookDump.reds) while its
-- entity templates load, then writes gang_looks_export.csv in this mod's folder.
local function pollLookDump()
    if not GR.lookDump then return end
    local sys = getSystem("GangRetaliation.GRLookDump")
    if not sys then GR.lookDump = nil return end
    if not sys:Tick() then return end
    GR.lookDump = nil
    local inEscorts = {}
    for gang, list in pairs(Escorts) do
        if type(list) == "table" then
            for _, rec in ipairs(list) do inEscorts[rec] = gang end
        end
    end
    local function q(v)
        v = tostring(v or "")
        if v:find('[,"]') then v = '"' .. v:gsub('"', '""') .. '"' end
        return v
    end
    local rows = {}
    for line in (sys:Result() or ""):gmatch("[^\n]+") do
        local gang, rec, rarity, default, tags, hash, apps = line:match("^(.-)|(.-)|(.-)|(.-)|(.-)|(.-)|(.*)$")
        if gang then
            local count = 0
            for _ in apps:gmatch("[^;]+") do count = count + 1 end
            table.insert(rows, { gang, rec, rarity, default, tags, inEscorts[rec] and "yes" or "no", hash, count, apps })
        end
    end
    table.sort(rows, function(a, b)
        if a[1] ~= b[1] then return a[1] < b[1] end
        if a[6] ~= b[6] then return a[6] > b[6] end
        return a[2] < b[2]
    end)
    -- 2026-12-01 (RedFalcon: "for each record, have a row for every appearance"): one row per record + appearance, in
    -- the template's own order (appearance_index 1..appearance_count); a record with no appearances keeps one row.
    local out = { "gang,record,rarity,default_appearance,visual_tags,in_escort_list,template_hash,appearance_count,appearance_index,appearance" }
    local lines = 0
    for _, r in ipairs(rows) do
        local apps = {}
        for a in tostring(r[9] or ""):gmatch("[^;]+") do table.insert(apps, a) end
        if #apps == 0 then apps = { "" } end
        for i, a in ipairs(apps) do
            local cells = {}
            for k = 1, 8 do cells[k] = q(r[k]) end
            cells[9] = a ~= "" and tostring(i) or ""
            cells[10] = q(a)
            table.insert(out, table.concat(cells, ","))
            lines = lines + 1
        end
    end
    local file = io.open("gang_looks_export.csv", "w")
    if not file then
        GR.lastAction = "could not open gang_looks_export.csv for write"
        return
    end
    file:write(table.concat(out, "\n") .. "\n")
    file:close()
    GR.lastAction = string.format("wrote gang_looks_export.csv (%d gang characters, %d rows)", #rows, lines)
    debugLog("LookDump: " .. GR.lastAction)
end

-- 2026-12-14 (RedFalcon: "a command that spawns one of each and captures it"): Militech types for the stat sheet
-- (Badlands copies where they exist, plus the two police troopers for comparison). Drones and mechs left out.
local MILITECH_SHEET = {
    "Character.bls_se_militech_ranger1_ranged1_saratoga_ma",
    "Character.militech_ranger1_ranged1_lexington_ma",
    "Character.bls_se_militech_ranger2_ranged2_ajax_ma",
    "Character.bls_se_militech_ranger2_ranged2_omaha_ma",
    "Character.militech_officer_officer_omaha_ma",
    "Character.bls_se_militech_tech_franged2_omaha_ma_rare",
    "Character.militech_tech_grenadier2_omaha_ma_rare",
    "Character.bls_se_militech_recon_sniper2_achilles_ma_rare",
    "Character.bls_se_militech_enforcer2_shotgun2_tactician_mah_rare",
    "Character.bls_se_militech_soldier3_shotgun3_crusher_mah_elite",
    "Character.bls_se_militech_enforcer3_gunner3_HMG_mb_elite",
    "Character.bls_se_militech_strongarms_hmelee3_fists_mb_elite",
    "Character.bls_se_militech_android_android2_ajax_ma",
    "Character.bls_se_militech_android_android2_crusher_ma",
    "Character.bls_se_militech_guard_medium_range_m_hard",
    "Character.bls_se_militech_fast_elite_medium_range_m_hard",
    "Character.bls_se_militech_strong_elite_short_range_m_medium",
    "Character.prevention_militech_HMG_mb",
    "Character.prevention_militech_smg_ma",
}

local function statSheetStart()
    local sp = getSystem("GangRetaliation.GRSpawner")
    if not sp then return "missing system" end
    local placed = sp:SpawnStatSheet(table.concat(MILITECH_SHEET, ","))
    if placed > 0 then GR.statSheetAt = os.clock() + 6 end
    return placed .. " of " .. #MILITECH_SHEET .. " spawned, stats in 6 s"
end

registerForEvent("onUpdate", function(delta)
    prof("Store.step (JSON)", Store.step, delta, GR.campaignId)
    pcall(pollLookDump)
    if GR.statSheetAt and os.clock() >= GR.statSheetAt then
        GR.statSheetAt = nil
        local ok, res = pcall(function()
            local sp = getSystem("GangRetaliation.GRSpawner")
            return sp and (sp:LogStatSheet() .. " logged") or "missing system"
        end)
        debugLog("Militech stat sheet: " .. tostring(res))
    end
    if GR.dev then
        local okF, errF = pcall(updateFly, delta)
        if not okF then
            GR.fly.on = false
            print("[GangRetaliation] Error en fly: " .. tostring(errF))
        end
    end
    if not GR.dev then return update(delta) end

    local fps = GR.fps
    fps.frames, fps.time, fps.worst = fps.frames + 1, fps.time + delta, math.max(fps.worst, delta)
    if fps.time >= 1 then
        fps.value, fps.worstMs = fps.frames / fps.time, fps.worst * 1000
        fps.frames, fps.time, fps.worst = 0, 0, 0
    end

    local skipLua = false
    if GR.bench then
        benchStep(delta)
        local b = GR.bench
        skipLua = b ~= nil and BENCH_PHASES[b.phase].luaOff == true and not GR.overlayOpen
    end

    if not skipLua then
        local start = os.clock()
        update(delta)
        local p, ms = GR.perf, (os.clock() - start) * 1000
        p.sum, p.frames, p.peak, p.time = p.sum + ms, p.frames + 1, math.max(p.peak, ms), p.time + delta
        if p.time >= 1 then
            p.avgMs, p.peakMs = p.sum / p.frames, p.peak
            p.sum, p.frames, p.peak, p.time = 0, 0, 0, 0
        end
    end

    local pf = GR.prof
    pf.window = pf.window + delta
    if pf.window >= 10 then
        pf.last = sortedSections(pf.cur, pf.window)
        pf.cur, pf.window = {}, 0
        local pr = profiler()
        if pr and not GR.bench then
            pf.counts, pf.state = pr:TakeCounts(), pr:GetState()
        end
    end
end)

registerForEvent("onOverlayOpen", function() GR.overlayOpen = true end)
registerForEvent("onOverlayClose", function() GR.overlayOpen = false end)

local function drawReleaseWindow()
    -- 2026-12-16 (RedFalcon: "lets move version to the body. Change the title messes with things like window
    -- manager"): a fixed title, so window managers keep the same window across versions and dev mode.
    if ImGui.Begin("Gang Retaliation") then
        ImGui.TextDisabled("v" .. VERSION)
        if GR.campaignId == 0 then
            ImGui.Text(text("GR-UiWaiting", "Waiting for a loaded save..."))
        else
            local alive, dead = 0, 0
            for _, n in ipairs(Store.campaign(GR.campaignId).nemeses) do
                if n.status == "dead" then dead = dead + 1 else alive = alive + 1 end
            end
            ImGui.Text(text("GR-UiCampaign", "Campaign") .. ": " .. tostring(GR.campaignId))
            ImGui.Text(string.format("%s: %d (+%d %s)", text("GR-UiNemeses", "Nemeses"), alive, dead, text("GR-UiDead", "dead")))
            ImGui.TextDisabled(string.format("game day %.2f", gameDay()))
            drawHomes()
        end
    end
    ImGui.End()
end

registerForEvent("onDraw", function()
    if not GR.overlayOpen then return end
    if not GR.dev then
        drawReleaseWindow()
        return
    end

    if ImGui.Begin("Gang Retaliation") then
        ImGui.TextDisabled("v" .. VERSION .. " (dev)")
        if GR.campaignId == 0 then
            ImGui.Text(text("GR-UiWaiting", "Waiting for a loaded save..."))
        else
            local campaign = Store.campaign(GR.campaignId)
            local l = lang()
            ImGui.Text(text("GR-UiCampaign", "Campaign") .. ": " .. tostring(GR.campaignId))
            ImGui.Text(text("GR-UiNemeses", "Nemeses") .. ": " .. tostring(#campaign.nemeses))
            ImGui.TextDisabled(string.format("onUpdate: %.3f ms/frame avg, %.3f ms peak (last second)", GR.perf.avgMs, GR.perf.peakMs))
            ImGui.TextDisabled(string.format("FPS %.0f, worst frame %.1f ms (overlay open lowers it)", GR.fps.value, GR.fps.worstMs))
            if ImGui.CollapsingHeader("Performance") then
                if GR.bench then
                    if ImGui.Button("Cancel benchmark") then benchFinish(true) end
                elseif ImGui.Button("Run benchmark (~65 s)") then
                    GR.bench = { phase = 1, t = 0, measuring = false, results = {} }
                end
                ImGui.TextWrapped(GR.benchStatus or "Stand still in a busy street, close the overlay and do not touch the mouse.")
                for _, r in ipairs(GR.benchLast or {}) do
                    ImGui.Text(string.format("%-22s %5.1f fps  p99 %5.1f ms  worst %5.1f ms  lua %.2f ms/s", r.name, r.fps, r.p99FrameMs, r.worstFrameMs, r.luaMsPerSecond))
                end
                ImGui.Separator()
                ImGui.TextDisabled("Lua sections, last 10 s (ms/s, max ms, calls):")
                for i, s in ipairs(GR.prof.last) do
                    if i > 10 then break end
                    ImGui.TextDisabled(string.format("  %-26s %7.3f  %6.1f  %d", s.name, s.msPerSecond, s.maxMs, s.calls))
                end
                ImGui.TextDisabled("Hooks, last 10 s: " .. GR.prof.counts)
                ImGui.TextWrapped("Alive: " .. GR.prof.state)
            end

            local det = getDetection()
            if det then
                ImGui.Text(text("GR-UiCandidates", "Wounded gangers in this fight") .. ": " .. tostring(det:GetCandidateCount()))
            end
            local sp = getSpawner()
            if sp then
                ImGui.TextDisabled(string.format("%s [%s]  ambush: %s", sp:GetDistrictName(), sp:GetDistrictGangs(), sp:IsAmbushActive() and "ACTIVE" or (sp:GetAmbushBlocker() ~= "" and sp:GetAmbushBlocker() or "ready")))
                local overlaySettings = getSettings()
                local homeFactor, homeDistance = Ambush.homeFactor(Game.GetPlayer():GetWorldPosition(), Store.campaign(GR.campaignId), overlaySettings and overlaySettings.homeSafeDistance)
                ImGui.TextDisabled(string.format("home: %.0f m  (ambush chance x%.2f)", homeDistance, homeFactor))
                drawHomes()
                ImGui.TextDisabled(sp:GetTrackedObjectiveInfo())
                if GR.pendingAmbush then
                    ImGui.TextDisabled(string.format("SMS #%d: ambush in %.0f s", GR.pendingAmbush.id, GR.pendingAmbush.due - sp:GetTime()))
                end
                local gigId = sp:GetActiveGigId()
                ImGui.TextDisabled(string.format("gig: %s  fight: [%s]", gigId ~= "" and (sp:GetActiveGigTitle() .. " (" .. gigId .. ")") or "-", det and det:GetFightGangs() or ""))
            end

            local settings = getSettings()
            if settings then
                ImGui.Separator()
                ImGui.Text(string.format("enabled=%s  maxPerGang=%d  debugLog=%s", tostring(settings.enabled), settings.maxPerGang, tostring(settings.debugLog)))
                ImGui.Text(string.format("escapeHealth=%d%%  fleeHealth=%d%%", settings.escapeHealthPercent, settings.fleeHealthPercent))
            end

            ImGui.Separator()
            if ImGui.Button(text("GR-UiPromoteTarget", "Debug: make target a Nemesis")) then
                local det2 = getDetection()
                if det2 then
                    GR.lastAction = det2:DebugPromoteLookAt() and "OK" or "No valido / not valid"
                end
            end
            ImGui.SameLine()
            if ImGui.Button(text("GR-UiFleeTarget", "Debug: make target flee")) then
                local det3 = getDetection()
                if det3 then
                    GR.lastAction = det3:DebugFleeLookAt() and "Flee OK" or "No valido / not valid"
                end
            end
            if ImGui.Button(text("GR-UiWeaponTarget", "Debug: check target hands")) then
                local det5 = getDetection()
                if det5 then
                    GR.lastAction = det5:DebugWeaponLookAt()
                end
            end
            local det4 = getDetection()
            if det4 then
                local mode = det4:GetFleeMode()
                ImGui.Text("Flee mode:")
                local modes = { { 0, "A: run" }, { 1, "B: fear" }, { 2, "C: both" }, { 3, "D: wipe+run" },
                    { 4, "E: wipe+fear+run" }, { 5, "F: retreat" }, { 6, "G: terror+run" }, { 7, "H: native flee" } }
                for i, opt in ipairs(modes) do
                    if i ~= 5 then ImGui.SameLine() end
                    if ImGui.RadioButton(opt[2], mode == opt[1]) then det4:SetFleeMode(opt[1]) end
                end
            end
            if ImGui.Button(text("GR-UiForceAmbush", "Debug: ambush now")) then
                local ok, result = pcall(tryAmbush, true)
                GR.lastAction = tostring(result)
                print("[GangRetaliation] Debug: " .. GR.lastAction)
                debugLog("Debug ambush: " .. GR.lastAction)
            end
            ImGui.SameLine()
            if ImGui.Button(text("GR-UiSmsAmbush", "Debug: SMS + ambush in 15 s")) then
                local ok, result = pcall(tryAmbush, true, 15)
                GR.lastAction = tostring(result)
                print("[GangRetaliation] Debug: " .. GR.lastAction)
                debugLog("Debug SMS+ambush: " .. GR.lastAction)
            end
            do
                local gangKeys = { "Maelstrom", "TygerClaws", "Valentinos", "SixthStreet", "Animals", "VoodooBoys", "Wraiths", "Scavengers", "Barghest" }
                GR.pickAmbush = GR.pickAmbush or "SixthStreet"
                ImGui.SetNextItemWidth(150)
                if ImGui.BeginCombo("##grPickAmbush", Names.gangLabel(GR.pickAmbush) or GR.pickAmbush) then
                    for _, k in ipairs(gangKeys) do
                        local sel = k == GR.pickAmbush
                        if ImGui.Selectable((Names.gangLabel(k) or k) .. "##amb" .. k, sel) ~= sel then GR.pickAmbush = k end
                    end
                    ImGui.EndCombo()
                end
                ImGui.SameLine()
                if ImGui.Button("ambush by gang now##grPickAmbushGo") then
                    GR.debugAmbushGang = GR.pickAmbush
                    local ok, result = pcall(tryAmbush, true)
                    GR.debugAmbushGang = nil
                    GR.lastAction = GR.pickAmbush .. " ambush: " .. tostring(result)
                    debugLog("Debug ambush by gang: " .. GR.lastAction)
                end
            end
            if ImGui.Button("Debug: vehicle ambush now") then
                local ok, result = pcall(tryAmbush, true, 0, true)
                GR.lastAction = tostring(result)
                print("[GangRetaliation] Debug: " .. GR.lastAction)
                debugLog("Debug vehicle ambush: " .. GR.lastAction)
            end
            ImGui.SameLine()
            if ImGui.Button("Debug: vehicle chase now") then
                local ok, result = pcall(tryVehicleChase, true)
                GR.lastAction = tostring(result)
                print("[GangRetaliation] Debug: " .. GR.lastAction)
                debugLog("Debug vehicle chase: " .. GR.lastAction)
            end
            local hud = getSystem("GangRetaliation.GRHud")
            if hud then
                if ImGui.Button(hud:IsGodMode() and "Debug: god mode ON (click = off)" or "Debug: god mode OFF (click = on)") then
                    GR.lastAction = hud:ToggleGodMode() and "God mode ON" or "God mode OFF"
                end
                ImGui.TextDisabled(hud:GetGodModeInfo())
                ImGui.TextDisabled(hud:GetDebugInfo())
            end
            if ImGui.Button("Debug: gig reinforcement now") then
                local ok, result = pcall(tryGig, true)
                GR.lastAction = tostring(result)
                print("[GangRetaliation] Debug: " .. GR.lastAction)
                debugLog("Debug gig: " .. GR.lastAction)
            end
            ImGui.SameLine()
            if ImGui.Button("Hide lines") then
                local speech = getSystem("GangRetaliation.GRSpeech")
                if speech then speech:HideAll() end
            end
            ImGui.SameLine()
            if ImGui.Button(text("GR-UiDespawnAll", "Despawn all")) then
                local sp = getSpawner()
                if sp then sp:DespawnAll() end
                -- 2026-12-16 (RedFalcon: "despawn now didnt remove them"): skirmishes too, and the locals-join memory.
                local ws = getSystem("GangRetaliation.GRWar")
                if ws then ws:Despawn() end
                local al = getSystem("GangRetaliation.GRAllies")
                if al then al:Reset() end
                debugLog("Debug: despawn all (encounters, raids, skirmishes)")
            end
            do
                local camp = Store.campaign(GR.campaignId)
                local list, cur = {}, nil
                for _, n in ipairs(camp.nemeses or {}) do
                    if n.id and n.status ~= "dead" and (n.rank or 1) < 3 then
                        table.insert(list, n)
                        if n.id == GR.devHuntId then cur = n end
                    end
                end
                table.sort(list, function(a, b)
                    if a.gang ~= b.gang then return tostring(a.gang) < tostring(b.gang) end
                    return fullName(a) < fullName(b)
                end)
                local function huntLabel(n)
                    return string.format("%s - %s (%s)", Names.gangLabel(n.gang), fullName(n), (n.rank or 1) == 2 and "lt" or "soldier")
                end
                ImGui.SetNextItemWidth(320)
                if ImGui.BeginCombo("##grDevHunt", cur and huntLabel(cur) or "-") then
                    for _, n in ipairs(list) do
                        local sel = n.id == GR.devHuntId
                        if ImGui.Selectable(huntLabel(n), sel) ~= sel then GR.devHuntId = n.id end
                    end
                    ImGui.EndCombo()
                end
                ImGui.SameLine()
                if ImGui.Button("Debug: accept hunt") and GR.devHuntId then
                    local b = getSystem("GangRetaliation.GRBounties")
                    GR.lastAction = b and b:DevHunt(GR.devHuntId) or "no GRBounties"
                    debugLog("Debug hunt: " .. GR.lastAction)
                end
            end
            if ImGui.Button("Debug: moving text (nearest stronghold)") then
                local sh = getSystem("GangRetaliation.GRStronghold")
                local g = sh and sh:GetNearestGang() or ""
                if g ~= "" then sh:AddEvent("movingsoon:" .. g) end
                GR.lastAction = "moving text: " .. (g ~= "" and g or "no stronghold")
            end
            ImGui.TextDisabled(string.format("game day %.2f (+%d debug)", gameDay(), GR.dayOffset))
            if ImGui.Button("Debug: +1 game day") then
                GR.dayOffset = GR.dayOffset + 1
                local ok, err = pcall(updateHierarchy)
                GR.lastAction = ok and "+1 day" or tostring(err)
            end
            ImGui.SameLine()
            if ImGui.Button("Debug: force feud") then
                for _, state in pairs(Store.ensureCampaign(GR.campaignId).hierarchy or {}) do state.lastFeudDay = nil end
                local ok, err = pcall(updateHierarchy, 100)
                GR.lastAction = ok and "feud" or tostring(err)
            end
            ImGui.SameLine()
            if ImGui.Button("Debug: force NCPD clash") then
                for _, state in pairs(Store.ensureCampaign(GR.campaignId).hierarchy or {}) do state.lastPoliceDay = nil end
                local ok, err = pcall(updateHierarchy, nil, 100)
                GR.lastAction = ok and "NCPD clash" or tostring(err)
            end
            local rewards = getSystem("GangRetaliation.GRRewards")
            if rewards then
                if ImGui.Button("Debug: boss weapon (first Boss)") then
                    GR.lastAction = "no living Boss"
                    for _, n in ipairs(Store.campaign(GR.campaignId).nemeses) do
                        if (n.rank or 1) == Hierarchy.BOSS and n.status ~= "dead" then
                            pushRewardNames()
                            local okW, resW = pcall(giveBossWeapon, n, true)
                            GR.lastAction = "boss weapon: " .. tostring(resW)
                            break
                        end
                    end
                end
                ImGui.SameLine()
                if ImGui.Button("Debug: report unique weapons") then
                    rewards:DebugReport()
                    GR.lastAction = "unique weapons reported (see log)"
                end
                ImGui.SameLine()
                if ImGui.Button("Debug: remove test weapon") then
                    rewards:DebugRemoveLast()
                    GR.lastAction = "test weapon removal tried (see log)"
                end
            end
            if ImGui.Button("Debug: raid now") then
                local ok, res = pcall(tryRaid, true)
                GR.lastAction = tostring(res)
                print("[GangRetaliation] Debug: " .. GR.lastAction)
                debugLog("Debug raid: " .. GR.lastAction)
            end
            ImGui.SameLine()
            if ImGui.Button("Debug: gang convoy fight now") then
                local ok, res = pcall(tryConvoyWar)
                GR.lastAction = "gang convoy: " .. tostring(res)
                print("[GangRetaliation] Debug: " .. GR.lastAction)
                debugLog("Debug gang convoy: " .. GR.lastAction)
            end
            ImGui.SameLine()
            -- 2026-12-15 (RedFalcon): was "Debug: convoy raid now" (Militech anywhere). Now "can we change the militech
            -- convoy to police hunt and have it call the appropriate authority for where we are?" / "yes": a car hunt by
            -- the local force (NCPD city, Barghest Dogtown, Militech Badlands), ignoring the hunt sliders.
            if ImGui.Button("Debug: police hunt now") then
                GR.forceCarRaid = true
                local ok, res = pcall(tryRaid, true)
                GR.forceCarRaid = false
                GR.lastAction = "police hunt: " .. tostring(res)
                print("[GangRetaliation] Debug: " .. GR.lastAction)
                debugLog("Debug police hunt: " .. GR.lastAction)
            end
            -- 2026-12-15 (RedFalcon: "can you give me a debug that lets me specifically pick the two sides of a hunt or
            -- skermish"): chased gang + chaser (authority or gang), by car or on foot. Authority by car = car hunt
            -- (tryRaid, forced force); authority on foot = on-foot raid; gang by car = convoy war (tryConvoyWar); gang on
            -- foot = skirmish (trySkirmish, no vehicular roll).
            do
                local gangKeys = { "Maelstrom", "TygerClaws", "Valentinos", "SixthStreet", "Animals", "VoodooBoys", "Wraiths", "Scavengers", "Barghest" }
                local chasers = { "NCPD", "Barghest", "Militech", "Maelstrom", "TygerClaws", "Valentinos", "SixthStreet", "Animals", "VoodooBoys", "Wraiths", "Scavengers" }
                local authority = { NCPD = true, Barghest = true, Militech = true }
                GR.pickA = GR.pickA or "SixthStreet"
                GR.pickB = GR.pickB or "NCPD"
                local function label(k) return Names.gangLabel(k) or k end
                ImGui.SetNextItemWidth(150)
                if ImGui.BeginCombo("##grPickA", label(GR.pickA)) then
                    for _, k in ipairs(gangKeys) do
                        local sel = k == GR.pickA
                        if ImGui.Selectable(label(k) .. "##A" .. k, sel) ~= sel then GR.pickA = k end
                    end
                    ImGui.EndCombo()
                end
                ImGui.SameLine()
                ImGui.Text("chased by")
                ImGui.SameLine()
                ImGui.SetNextItemWidth(150)
                if ImGui.BeginCombo("##grPickB", label(GR.pickB)) then
                    for _, k in ipairs(chasers) do
                        local sel = k == GR.pickB
                        if ImGui.Selectable(label(k) .. "##B" .. k, sel) ~= sel then GR.pickB = k end
                    end
                    ImGui.EndCombo()
                end
                local function runPicked(byCar)
                    local a, b = GR.pickA, GR.pickB
                    if a == b then return "pick two different sides" end
                    local spawner = getSpawner()
                    if not spawner then return "no systems" end
                    local ok, res
                    if authority[b] then
                        spawner:SetDebugRaidForce(b)
                        GR.debugGang = a
                        GR.forceCarRaid = byCar
                        GR.forceFootRaid = not byCar
                        ok, res = pcall(tryRaid, true)
                        GR.forceCarRaid, GR.forceFootRaid, GR.debugGang = false, false, nil
                        spawner:SetDebugRaidForce("")
                    elseif byCar then
                        GR.debugChased = a
                        ok, res = pcall(tryConvoyWar, a, b)
                        GR.debugChased = nil
                    else
                        GR.debugPair = { a, b }
                        ok, res = pcall(trySkirmish, true)
                        GR.debugPair = nil
                    end
                    return tostring(res)
                end
                ImGui.SameLine()
                if ImGui.Button("by car##grPickCar") then
                    GR.lastAction = "picked " .. GR.pickA .. " vs " .. GR.pickB .. " by car: " .. runPicked(true)
                    debugLog("Debug picked: " .. GR.lastAction)
                end
                ImGui.SameLine()
                if ImGui.Button("on foot##grPickFoot") then
                    GR.lastAction = "picked " .. GR.pickA .. " vs " .. GR.pickB .. " on foot: " .. runPicked(false)
                    debugLog("Debug picked: " .. GR.lastAction)
                end
            end
            if ImGui.Button("Debug: Militech stat sheet") then
                local ok, res = pcall(statSheetStart)
                GR.lastAction = "Militech stat sheet: " .. tostring(res)
                debugLog(GR.lastAction)
            end
            ImGui.SameLine()
            if ImGui.Button("Debug: clear stat sheet") then
                local sp = getSystem("GangRetaliation.GRSpawner")
                GR.lastAction = "stat sheet cleared: " .. tostring(sp and sp:DespawnGuardPreview() or 0)
            end
            ImGui.SameLine()
            if ImGui.Button("Debug: start war") then
                local settings = getSettings()
                local campaign = Store.ensureCampaign(GR.campaignId)
                local ok, res = pcall(function()
                    updateWar(campaign, settings)
                    return War.forceWar(campaign, warContext(campaign, settings))
                end)
                GR.lastAction = ok and (res and "war started" or "no war possible") or tostring(res)
                print("[GangRetaliation] Debug: " .. GR.lastAction)
            end
            ImGui.SameLine()
            if ImGui.Button("Debug: skirmish now") then
                local ok, res = pcall(trySkirmish, true)
                GR.lastAction = tostring(res)
                print("[GangRetaliation] Debug: " .. GR.lastAction)
                debugLog("Debug skirmish: " .. GR.lastAction)
            end
            ImGui.SameLine()
            if ImGui.Button("Debug: export district list (CSV)") then
                local ok, res = pcall(function()
                    local warSys = getSystem("GangRetaliation.GRWar")
                    if not warSys then return "no GRWar system" end
                    local csv = warSys:ExportAllDistrictChains()
                    local file = io.open("district_export.csv", "w")
                    if not file then return "could not open district_export.csv for write" end
                    file:write(csv)
                    file:close()
                    local _, rows = csv:gsub("\n", "\n")
                    return "wrote district_export.csv (" .. tostring(rows) .. " rows)"
                end)
                GR.lastAction = ok and res or tostring(res)
            end
            ImGui.SameLine()
            if ImGui.Button("Debug: export stronghold candidates (CSV)") then
                local ok, res = pcall(function()
                    local sh = getSystem("GangRetaliation.GRStronghold")
                    if not sh then return "no GRStronghold system" end
                    local csv = sh:ExportCandidates()
                    local file = io.open("stronghold_candidates_export.csv", "w")
                    if not file then return "could not open stronghold_candidates_export.csv for write" end
                    file:write(csv)
                    file:close()
                    local _, rows = csv:gsub("\n", "\n")
                    return "wrote stronghold_candidates_export.csv (" .. tostring(rows) .. " rows)"
                end)
                GR.lastAction = ok and res or tostring(res)
            end
            ImGui.SameLine()
            if ImGui.Button("Debug: export stronghold completion report (CSV)") then
                local ok, res = pcall(function()
                    local sh = getSystem("GangRetaliation.GRStronghold")
                    if not sh then return "no GRStronghold system" end
                    local csv = sh:ExportCompletionReport()
                    local file = io.open("stronghold_completion_report.csv", "w")
                    if not file then return "could not open stronghold_completion_report.csv for write" end
                    file:write(csv)
                    file:close()
                    local _, rows = csv:gsub("\n", "\n")
                    return "wrote stronghold_completion_report.csv (" .. tostring(rows) .. " rows)"
                end)
                GR.lastAction = ok and res or tostring(res)
            end
            -- 2026-12-01 (RedFalcon: "add a button to generate a car list similar to the npc form list" / "all gang vehicles
            -- and note which we are using and which we are not"): every TweakDB vehicle record tied to a gang (by its ID or
            -- its Affiliation record), plus anything modules/vehicles.lua uses, with in_use + used_by.
            if ImGui.Button("Debug: export gang vehicle list (CSV)") then
                local ok, res = pcall(function()
                    local used = {}
                    for gang, list in pairs(Vehicles) do
                        if type(list) == "table" then
                            for _, id in ipairs(list) do
                                used[id] = used[id] or {}
                                table.insert(used[id], gang)
                            end
                        end
                    end
                    local keywords = {
                        { "maelstrom", "Maelstrom" }, { "tyger", "TygerClaws" }, { "valentino", "Valentinos" },
                        { "kurtz", "Barghest" }, { "barghest", "Barghest" }, { "wraith", "Wraiths" },
                        { "voodoo", "VoodooBoys" }, { "scav", "Scavengers" }, { "animal", "Animals" },
                        { "6th", "SixthStreet" }, { "sixth", "SixthStreet" }, { "mox", "Mox" }, { "aldecaldo", "Aldecaldos" },
                        { "maxtac", "MaxTac" }, { "max_tac", "MaxTac" }, { "police", "Police" },
                    }
                    local function q(v)
                        v = tostring(v or "")
                        if v:find('[,"' .. string.char(10) .. ']') then v = '"' .. v:gsub('"', '""') .. '"' end
                        return v
                    end
                    local rows = {}
                    for _, rec in ipairs(TweakDB:GetRecords("gamedataVehicle_Record") or {}) do
                        local id = TDBID.ToStringDEBUG(rec:GetID())
                        local aff = ""
                        pcall(function()
                            local a = rec:Affiliation()
                            if a then aff = TDBID.ToStringDEBUG(a:GetID()) end
                        end)
                        local hay = (id .. " " .. aff):lower()
                        local gang = nil
                        for _, kw in ipairs(keywords) do
                            if hay:find(kw[1], 1, true) then gang = kw[2]; break end
                        end
                        if gang or used[id] then
                            local name = ""
                            pcall(function() name = Game.GetLocalizedTextByKey(rec:DisplayName()) or "" end)
                            local by = used[id] and table.concat(used[id], " ") or ""
                            -- 2026-12-14 (RedFalcon: which cars hold the most people per gang): the record's own max
                            -- passenger count (what the chase code trims escorts to) and the seat set's real seat list.
                            local maxPass, seats, seatNames = "", "", ""
                            pcall(function() maxPass = tostring(rec:MaxVehiclePassengersCount()) end)
                            pcall(function()
                                local list = rec:VehDataPackage():VehSeatSet():VehSeats()
                                local names = {}
                                for _, seat in ipairs(list or {}) do
                                    local n = ""
                                    pcall(function() n = seat:SeatName().value end)
                                    table.insert(names, n)
                                end
                                seats = tostring(#(list or {}))
                                seatNames = table.concat(names, " ")
                            end)
                            table.insert(rows, { gang or "(generic)", id, name, aff, used[id] and "yes" or "no", by, maxPass, seats, seatNames })
                        end
                    end
                    table.sort(rows, function(a, b)
                        if a[1] ~= b[1] then return a[1] < b[1] end
                        if a[5] ~= b[5] then return a[5] > b[5] end
                        return a[2] < b[2]
                    end)
                    local out = { "gang,record,display_name,affiliation,in_use,used_by,max_passengers,seats,seat_names" }
                    local inUse = 0
                    for _, r in ipairs(rows) do
                        if r[5] == "yes" then inUse = inUse + 1 end
                        local cells = {}
                        for k, v in ipairs(r) do cells[k] = q(v) end
                        table.insert(out, table.concat(cells, ","))
                    end
                    local file = io.open("gang_vehicles_export.csv", "w")
                    if not file then return "could not open gang_vehicles_export.csv for write" end
                    file:write(table.concat(out, "\n") .. "\n")
                    file:close()
                    return string.format("wrote gang_vehicles_export.csv (%d vehicles, %d in use)", #rows, inUse)
                end)
                GR.lastAction = ok and res or tostring(res)
            end
            if GR.lookDump then
                local sysLD = getSystem("GangRetaliation.GRLookDump")
                ImGui.Text("Exporting gang looks... templates loaded " .. (sysLD and sysLD:Progress() or "?"))
            elseif ImGui.Button("Debug: export gang looks (CSV)") then
                local ok, res = pcall(function()
                    local sysLD = getSystem("GangRetaliation.GRLookDump")
                    if not sysLD then return "no GRLookDump system" end
                    local n = sysLD:Begin()
                    GR.lookDump = true
                    return "loading " .. tostring(n) .. " gang character templates..."
                end)
                GR.lastAction = ok and res or tostring(res)
            end
            if ImGui.Button("Debug: check special mission gates") then
                local ok, res = pcall(function()
                    local spawner = getSystem("GangRetaliation.GRSpawner")
                    if not spawner then return "no GRSpawner system" end
                    return spawner:DebugQuestGateReport()
                end)
                GR.lastAction = ok and res or tostring(res)
                print("[GangRetaliation] Debug: " .. GR.lastAction)
                debugLog("Debug quest gates: " .. GR.lastAction)
            end
            ImGui.Separator()
            local campaign = Store.ensureCampaign(GR.campaignId)
            local gangs = SITE_GANGS
            local ctx = siteContext(campaign)
            if ctx.district ~= GR.siteDistrict then
                GR.siteDistrict = ctx.district
                for i, gang in ipairs(gangs) do
                    if gang == ctx.gangs[1] then GR.siteGang = i end
                end
            end
            ImGui.Text(string.format("District: %s | Gangs here: %s", ctx.label ~= "" and ctx.label or "?",
                #ctx.gangs > 0 and table.concat(ctx.gangs, ", ") or "none"))
            if #gangs > 0 then
                GR.siteGang = math.min(GR.siteGang or 1, #gangs)
                GR.siteGang = ImGui.Combo("##sitegang", GR.siteGang - 1, gangs, #gangs) + 1
            end
            local inDistrict = false
            for _, gang in ipairs(ctx.gangs) do
                if gang == gangs[GR.siteGang or 1] then inDistrict = true end
            end
            if #gangs > 0 and ImGui.Button(string.format("Save site: %s @ %s%s##savesite", gangs[GR.siteGang or 1] or "?",
                ctx.label ~= "" and ctx.label or "?", inDistrict and "" or " (NOT their district)")) then
                local ok, res = pcall(function()
                    local pos = Game.GetPlayer():GetWorldPosition()
                    local sys = getSystem("GangRetaliation.GRStronghold")
                    local warSys = getSystem("GangRetaliation.GRWar")
                    local site = { gang = gangs[GR.siteGang], x = pos.x, y = pos.y, z = pos.z,
                        district = warSys and warSys:GetCurrentDistrict() or "", districtGangs = ctx.gangs,
                        posts = sys and sys:TestSite(pos.x, pos.y, pos.z) or -1 }
                    local list = Store.loadSites()
                    table.insert(list, site)
                    Store.saveSites(list)
                    return string.format("sitio #%d %s (%s): %d/20 puestos", #list, site.gang, site.district, site.posts)
                end)
                GR.lastAction = tostring(res)
            end
            ImGui.SameLine()
            if ImGui.Button("Test spot") then
                local pos = Game.GetPlayer():GetWorldPosition()
                local sys = getSystem("GangRetaliation.GRStronghold")
                GR.lastAction = sys and string.format("aqui entran %d/20 puestos", sys:TestSite(pos.x, pos.y, pos.z)) or "no system"
            end
            ImGui.SameLine()
            if ImGui.Button("Test spot (verbose)") then
                local pos = Game.GetPlayer():GetWorldPosition()
                local sys = getSystem("GangRetaliation.GRStronghold")
                local res = sys and sys:TestSiteVerbose(pos.x, pos.y, pos.z) or "no system"
                GR.lastAction = res
                debugLog("Test spot (verbose): " .. res)
            end
            ImGui.SameLine()
            if ImGui.Button("Remove last candidate") then
                local list = Store.loadSites()
                local removed = table.remove(list)
                Store.saveSites(list)
                GR.lastAction = removed and string.format("borrado %s (%s), quedan %d", removed.gang, removed.district, #list) or "no hay sitios"
            end
            if ImGui.Button("Check spot as guard post (nearest stronghold)") then
                local sys = getSystem("GangRetaliation.GRStronghold")
                GR.spotCheck = sys and sys:DevCheckSpot(false) or "FAIL no system"
                debugLog("Check spot: " .. (GR.spotCheck:gsub("\n", " | ")))
            end
            ImGui.SameLine()
            if ImGui.Button("Check spot with path fix") then
                local sys = getSystem("GangRetaliation.GRStronghold")
                GR.spotCheck = sys and sys:DevCheckSpot(true) or "FAIL no system"
                debugLog("Check spot (fix): " .. (GR.spotCheck:gsub("\n", " | ")))
            end
            if GR.spotCheck then
                ImGui.SameLine()
                if ImGui.Button("Clear##spotcheck") then GR.spotCheck = nil end
            end
            if GR.spotCheck then
                for line in GR.spotCheck:gmatch("[^\n]+") do
                    local col = line:find("^PASS") and { 0.4, 1, 0.4, 1 } or line:find("^FAIL") and { 1, 0.4, 0.4, 1 } or line:find("^WARN") and { 1, 0.85, 0.3, 1 } or { 0.8, 0.8, 0.8, 1 }
                    ImGui.TextColored(col[1], col[2], col[3], col[4], line)
                end
            end
            if ImGui.Button("Check living enemies") then
                local sp = getSpawner()
                GR.enemyCheck = sp and sp:DevEnemyReport() or "FAIL no system"
                debugLog("Check enemies: " .. (GR.enemyCheck:gsub("\n", " | ")))
            end
            if GR.enemyCheck then
                ImGui.SameLine()
                if ImGui.Button("Clear##enemycheck") then GR.enemyCheck = nil end
            end
            if GR.enemyCheck then
                local row = 0
                for line in GR.enemyCheck:gmatch("[^\n]+") do
                    local bad = line:find("^FAIL") ~= nil
                    if bad or line:find("^PASS") then
                        if ImGui.SmallButton("Bring##enemy" .. row) then
                            local sp = getSpawner()
                            GR.lastAction = sp and sp:DevBringEnemy(row) or "no system"
                            debugLog("Bring enemy: " .. GR.lastAction)
                        end
                        ImGui.SameLine()
                        row = row + 1
                    end
                    ImGui.TextColored(bad and 1 or 0.4, bad and 0.4 or 1, 0.4, 1, line)
                end
            end
            local shSys = getSystem("GangRetaliation.GRStronghold")
            if shSys then
                if not GR.shInfoAt or os.clock() - GR.shInfoAt > 1 then
                    GR.shInfo = shSys:GetNearestInfo()
                    GR.shInfoAt = os.clock()
                end
                ImGui.Text(GR.shInfo)
                local shGang = gangs[GR.siteGang or 1] or "?"
                if ImGui.Button(string.format("Stronghold: teleport to %s##shteleport", shGang)) then
                    GR.lastAction = shSys:DevTeleport(shGang) and ("teleport: guarida " .. shGang)
                        or (shGang .. " no tiene guarida (Barghest necesita Phantom Liberty)")
                end
                ImGui.SameLine()
                if ImGui.Button("Stronghold: respawn") then shSys:Respawn() end
                ImGui.SameLine()
                if ImGui.Button("Stronghold: move here##shmovehere") then GR.lastAction = shSys:DevMoveHere() end
                local walkSpawner = getSpawner()
                if walkSpawner and ImGui.Button(string.format("Test: scared target runs to %s stronghold##shwalk", shGang)) then
                    GR.lastAction = walkSpawner:DevWalkHome(shGang)
                end
                -- 2026-12-11: lane map tests (lanes.yaml). The next debug vehicle ambush spawns on a real car lane.
                local function laneCarTest(mode)
                    local r = walkSpawner:DevLaneCarTest(mode, shGang)
                    if r ~= "ok" then GR.lastAction = r return end
                    -- 2026-12-11 (RedFalcon thought it changed the running ambush): it starts its own, so clear any first.
                    walkSpawner:DespawnAll()
                    local ok, result = pcall(tryAmbush, true, 0, true)
                    walkSpawner:DevLaneCarTest(-1, "")
                    GR.lastAction = "lane car: " .. tostring(result)
                    debugLog("Prueba carril: " .. GR.lastAction)
                end
                if walkSpawner and ImGui.Button("Test: spawn lane car ambush -> V##lanecar") then laneCarTest(0) end
                if walkSpawner then ImGui.SameLine() end
                if walkSpawner and ImGui.Button(string.format("Test: spawn lane car -> %s stronghold##lanehome", shGang)) then laneCarTest(1) end
            end
            if ImGui.Button(GR.fly.on and "Fly: ON (click to land)" or "Fly (noclip)") then pcall(toggleFly) end
            ImGui.SameLine()
            ImGui.TextDisabled("keys: CET > Bindings > Gang Retaliation (Fly: ...)")
            ImGui.Separator()
            local ddSpawner = getSpawner()
            if ddSpawner then
                if not GR.ddInfoAt or os.clock() - GR.ddInfoAt > 1 then
                    GR.ddInfo = ddSpawner:GetDDDebugInfo()
                    GR.ddInfoAt = os.clock()
                end
                ImGui.Text(GR.ddInfo)
                local ddButtons = { "DD: capture random zone", "DD: contest this zone", "DD: terror +25", "DD: surrender all zones" }
                for i, label in ipairs(ddButtons) do
                    if i > 1 then ImGui.SameLine() end
                    if ImGui.Button(label) then GR.lastAction = ddSpawner:DebugDD(i - 1) end
                end
                if ImGui.Button("TWR: fake vengeance SMS") then GR.lastAction = ddSpawner:DebugTWR(0) end
                ImGui.SameLine()
                if ImGui.Button("TWR: fake payment refused") then GR.lastAction = ddSpawner:DebugTWR(1) end
            end
            if ImGui.Button("Save now") then Store.saveNow() end
            ImGui.SameLine()
            if ImGui.Button("Clear campaign") then Store.clearCampaign(GR.campaignId) end
            if ImGui.Button("Clear history log (this campaign, cannot be undone)") then
                local cleared = History.ClearCurrentCampaign()
                debugLog(cleared and "Historial borrado (boton Clear history log)" or "Clear history log: no hay campana activa, nada que borrar")
            end
            if ImGui.Button("Reset History Import (clears this campaign's history, re-imports, cannot be undone)") then
                local migrated = History.ResetImport()
                debugLog("Reset History Import: historial de la campana borrado, " .. tostring(migrated) .. " evento(s) importado(s) y recargados")
            end
            if GR.lastAction ~= "" then ImGui.TextDisabled(GR.lastAction) end
            -- 2026-12-05 (RedFalcon): living and dead Nemeses in two collapsible sections, dead underneath, both closed.
            ImGui.Separator()
            local spawner = getSpawner()
            local living, fallen = {}, {}
            for _, n in ipairs(campaign.nemeses) do
                table.insert(n.status == "dead" and fallen or living, n)
            end
            -- 2027-01-01 (RedFalcon): "Create contract" per Nemesis; hidden for other bosses while a boss contract is open.
            local rowBounties = getSystem("GangRetaliation.GRBounties")
            local bossOpen = rowBounties ~= nil and rowBounties:HasOpenBoss()
            local function nemesisRow(n)
                    local dead = n.status == "dead"
                    ImGui.Text(string.format("#%d %s", n.id or 0, Names.display(n, l)))
                    ImGui.Text(string.format("    %s - %s - %s - %.0f%% - x%d - ren %d", Names.gangLabel(n.gang), rankLabel(n.rank, n.gender), n.origin or "?", n.health or 0, n.encounters or 1, n.renown or 0))
                    if n.recordID then
                        if n.traits and #n.traits > 0 then
                            local parts = {}
                            for _, t in ipairs(n.traits) do
                                table.insert(parts, (Traits.isWeakness(t.key) and "-" or "+") .. traitName(t.key) .. (t.revealed and "" or " (?)"))
                            end
                            ImGui.TextWrapped("    " .. table.concat(parts, ", "))
                        end
                        ImGui.TextDisabled("    " .. tostring(n.recordID) .. " / " .. tostring(n.appearance))
                        if spawner and not dead and n.id then
                            ImGui.SameLine()
                            if ImGui.SmallButton(text("GR-UiSpawn", "Spawn") .. "##" .. tostring(n.id)) then
                                pushTraits(n)
                                local ok = spawner:SpawnNearPlayer(n.id, n.recordID, n.appearance or "", 8.0, fullName(n))
                                GR.lastAction = ok and ("Spawn #" .. n.id) or "Spawn: no disponible / not available"
                            end
                            ImGui.SameLine()
                            if ImGui.SmallButton(text("GR-UiMarkDead", "Mark dead") .. "##dead" .. tostring(n.id)) then
                                n.status = "dead"
                                n.diedAt = os.time()
                                Store.save()
                            end
                            ImGui.SameLine()

                            if ImGui.SmallButton("Debug: dies, returns##ret" .. tostring(n.id)) then
                                n.status = "dead"
                                n.diedAt = os.time()
                                n.confirmed = nil
                                n.returnDay = gameDay()
                                Hierarchy.onDeath(Store.ensureCampaign(GR.campaignId), n, gameDay())
                                Store.save()
                                GR.lastAction = "#" .. n.id .. " volvera con +1 game day"
                            end
                            -- 2026-12-05 (RedFalcon): force a chrome step / promotion to test look changes. Runs the
                            -- look pass right away (logs the usual "Nemesis:" line); the rank caps still apply later.
                            ImGui.SameLine()
                            if ImGui.SmallButton("+Chrome##chr" .. tostring(n.id)) then
                                Looks.addChrome(n, "debug")
                                realignRecords()
                                Store.save()
                                GR.lastAction = "#" .. n.id .. " +cromo -> " .. tostring(n.chrome)
                            end
                            ImGui.SameLine()
                            if ImGui.SmallButton("+Promo##pro" .. tostring(n.id)) then
                                Hierarchy.promote(n, { day = gameDay() })
                                realignRecords()
                                Store.save()
                                GR.lastAction = "#" .. n.id .. " +rango -> " .. tostring(n.rank)
                            end
                            if rowBounties and not ((n.rank or 1) >= 3 and bossOpen) and not rowBounties:HasOpenBounty(n.id) then
                                ImGui.SameLine()
                                if ImGui.SmallButton("Create contract##con" .. tostring(n.id)) then
                                    GR.lastAction = "Contract #" .. n.id .. ": " .. tostring(rowBounties:DevOfferTo(n.id))
                                end
                            end
                        end
                    end
            end
            -- 2026-12-06 (RedFalcon: "one to choose enemy template and one to choose aggression level"): spawn one roster
            -- enemy near V with a forced combat style, through GRSpawner.DevSpawnStyled (same style code as strongholds).
            if ImGui.CollapsingHeader("Test spawn###grDevTestSpawn") then
                if not GR.devFighters then
                    GR.devFighters = {}
                    local gangs = {}
                    for gang in pairs(RosterData.fighters or {}) do table.insert(gangs, gang) end
                    table.sort(gangs)
                    for _, gang in ipairs(gangs) do
                        for _, f in ipairs(RosterData.fighters[gang]) do
                            local short = f.id:gsub("^gr_[^_]+_", ""):gsub("_%%s_", "_")
                            table.insert(GR.devFighters, { id = f.id, label = gang .. "  " .. short .. "  (" .. f.type .. ")" })
                        end
                    end
                    GR.devFighterIdx = GR.devFighterIdx or 1
                    GR.devTier = GR.devTier or 1
                    GR.devStyle = GR.devStyle or 1
                    if GR.devHostile == nil then GR.devHostile = true end
                end
                local tiers = { { "n", "Normal" }, { "r", "Rare" }, { "e", "Elite" }, { "b", "Boss" }, { "w", "Weak" } }
                local styles = { { -1, "Record's own" }, { 0, "Reckless" }, { 1, "Aggressive" }, { 2, "Balanced" }, { 3, "Defensive" }, { 4, "Cautious" } }
                local curF = GR.devFighters[GR.devFighterIdx]
                ImGui.SetNextItemWidth(360)
                if ImGui.BeginCombo("Enemy##grDevFighter", curF and curF.label or "-") then
                    for i, f in ipairs(GR.devFighters) do
                        local sel = i == GR.devFighterIdx
                        if ImGui.Selectable(f.label .. "##grDevF" .. i, sel) ~= sel then GR.devFighterIdx = i end
                    end
                    ImGui.EndCombo()
                end
                ImGui.SetNextItemWidth(120)
                if ImGui.BeginCombo("Rarity##grDevTier", tiers[GR.devTier][2]) then
                    for i, t in ipairs(tiers) do
                        local sel = i == GR.devTier
                        if ImGui.Selectable(t[2] .. "##grDevT" .. i, sel) ~= sel then GR.devTier = i end
                    end
                    ImGui.EndCombo()
                end
                ImGui.SameLine()
                ImGui.SetNextItemWidth(140)
                if ImGui.BeginCombo("Style##grDevStyle", styles[GR.devStyle][2]) then
                    for i, st in ipairs(styles) do
                        local sel = i == GR.devStyle
                        if ImGui.Selectable(st[2] .. "##grDevS" .. i, sel) ~= sel then GR.devStyle = i end
                    end
                    ImGui.EndCombo()
                end
                ImGui.SameLine()
                GR.devHostile = ImGui.Checkbox("Hostile##grDevHostile", GR.devHostile)
                local spawner = getSystem("GangRetaliation.GRSpawner")
                if ImGui.Button("Spawn##grDevSpawn") and curF and spawner then
                    local record = "Character." .. string.format(curF.id, tiers[GR.devTier][1])
                    local ok, res = pcall(function() return spawner:DevSpawnStyled(record, styles[GR.devStyle][1], GR.devHostile) end)
                    GR.lastAction = ok and res or tostring(res)
                    debugLog("Test spawn: " .. GR.lastAction)
                end
                ImGui.SameLine()
                if ImGui.Button("Despawn all##grDevDespawn") and spawner then
                    GR.lastAction = tostring(spawner:DespawnGuardPreview()) .. " removed"
                end
                if spawner then
                    local ok, last = pcall(function() return spawner:DevLastResult() end)
                    if ok and last and last ~= "" then ImGui.TextDisabled(last) end
                end
            end
            if ImGui.CollapsingHeader(text("GR-UiNemeses", "Nemeses") .. " (" .. tostring(#living) .. ")###grNemesisList") then
                if #living == 0 then
                    ImGui.Text(text("GR-UiNoData", "No Nemeses yet."))
                end
                for _, n in ipairs(living) do nemesisRow(n) end
            end
            if ImGui.CollapsingHeader("Dead Nemeses (" .. tostring(#fallen) .. ")###grNemesisDead") then
                for _, n in ipairs(fallen) do nemesisRow(n) end
            end
        end
    end
    ImGui.End()
end)

return GR
