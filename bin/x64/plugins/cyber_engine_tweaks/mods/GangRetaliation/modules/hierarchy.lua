
local Traits = require("modules/traits")
local Names = require("modules/names")
local Escorts = require("modules/escorts")
local Looks = require("modules/looks")
local Roster = require("modules/roster")

local Hierarchy = {}

Hierarchy.SOLDIER, Hierarchy.LIEUTENANT, Hierarchy.BOSS = 1, 2, 3
Hierarchy.cap = { [2] = 2, [3] = 1 }
Hierarchy.fastRenown = { [2] = 4, [3] = 8 }

-- Excludes a knockout promotion V hasn't been told about yet (pendingReveal - see deferOrAnnounceKnockout,
-- init.lua) from hierarchy consideration: promoting or naming them before the reveal (e.g. "X rose to
-- Lieutenant") would spoil a Nemesis the player doesn't know exists. They still count toward the gang's
-- raw per-gang cap via Store.countAlive, which is separate from this.
local function alive(n)
    return n.status ~= "dead" and not n.pendingReveal
end

-- Everyone the per-gang cap counts: every living Nemesis, unrevealed knockouts and jailed ones included (same as
-- Store.countAlive). 2026-12-10: recruits and returns used Hierarchy.members (no unrevealed ones) or nothing at all,
-- which let gangs drift over "Max Nemeses per gang".
function Hierarchy.countAlive(campaign, gang)
    local count = 0
    for _, n in ipairs(campaign.nemeses) do
        if n.gang == gang and n.status ~= "dead" then count = count + 1 end
    end
    return count
end

function Hierarchy.members(campaign, gang, rank)
    local list = {}
    for _, n in ipairs(campaign.nemeses) do
        if n.gang == gang and alive(n) and (rank == nil or (n.rank or 1) == rank) then
            table.insert(list, n)
        end
    end
    return list
end

function Hierarchy.activeGangs(campaign)
    local gangs, seen = {}, {}
    for _, n in ipairs(campaign.nemeses) do
        if alive(n) and n.gang and not seen[n.gang] then
            seen[n.gang] = true
            table.insert(gangs, n.gang)
        end
    end
    table.sort(gangs)
    return gangs
end

function Hierarchy.knownGangs(campaign)
    local gangs, seen = {}, {}
    for gang in pairs(Escorts) do
        seen[gang] = true
        table.insert(gangs, gang)
    end
    for _, gang in ipairs(Hierarchy.activeGangs(campaign)) do
        if not seen[gang] then
            seen[gang] = true
            table.insert(gangs, gang)
        end
    end
    table.sort(gangs)
    return gangs
end

local function gangState(campaign, gang)
    campaign.hierarchy = campaign.hierarchy or {}
    local state = campaign.hierarchy[gang]
    if not state then
        state = { vacant = {} }
        campaign.hierarchy[gang] = state
    end
    state.vacant = state.vacant or {}
    return state
end

local function best(list, ctx, skip)
    local top, topScore = nil, -1
    for _, n in ipairs(list) do
        if not (skip and skip(n)) then
            local score = (n.renown or 0) + ctx.random() * 0.5
            if score > topScore then top, topScore = n, score end
        end
    end
    return top
end

function Hierarchy.addRenown(n, amount)
    n.renown = (n.renown or 0) + amount
end

function Hierarchy.promote(n, ctx)
    n.rank = math.min(3, (n.rank or 1) + 1)
    n.promotedDay = ctx.day
    if n.rank == Hierarchy.BOSS and not Traits.has(n, "tough") then
        Traits.addKey(n, "tough")
    else
        Traits.grow(n, 4)
    end
end

local function recruit(campaign, gang, rank, ctx, origin)
    -- 2026-12-04 roster step 3: a recruit is a roster member (usable promotion-1 look); the rank pass in init.lua
    -- (realignRecords) then moves it to its rank's tier. Step 6 refines the look (chrome 3 + promotion 2 first).
    local recordID, appearance
    local entry = Roster.member(gang)
    if entry then recordID, appearance = string.match(entry, "^(.-)#(.+)$") end
    local list = Escorts[gang]
    if recordID then
        -- picked from the roster
    elseif list and #list > 0 then
        recordID = list[math.floor(ctx.random() * #list) + 1]
    else
        local any = Hierarchy.members(campaign, gang)[1]
        recordID = any and any.recordID
    end
    if not recordID then return nil end

    local gender = (string.match(recordID, "_[wf][a-z]$") and "Female") or "Male"
    local taken = Hierarchy.takenNames(campaign, gang)
    local name, titleEn, titleEs = Names.generate(gang, gender, "promoted", taken)
    local n = ctx.addNemesis({
        name = name, titleEn = titleEn, titleEs = titleEs,
        gang = gang, rank = 1, origin = origin or "promoted", status = "alive",
        encounters = 0, recordID = recordID, appearance = appearance, gender = gender, health = 100,
        renown = Hierarchy.fastRenown[rank] or 0, created = os.time(), traits = {},
    })
    Traits.ensure(n)
    while (n.rank or 1) < rank do Hierarchy.promote(n, ctx) end
    return n
end

function Hierarchy.seed(campaign, ctx)
    if campaign.seeded then return false end
    campaign.seeded = true
    local added = false
    for _, gang in ipairs(Hierarchy.knownGangs(campaign)) do
        for rank = 3, 2, -1 do
            local free = Hierarchy.cap[rank] - #Hierarchy.members(campaign, gang, rank)
            for _ = 1, free do
                if Hierarchy.countAlive(campaign, gang) < ctx.settings.maxPerGang
                    and recruit(campaign, gang, rank, ctx, "seeded") then
                    added = true
                end
            end
        end
    end
    return added
end

local function fillRanks(campaign, gang, ctx)
    local state = gangState(campaign, gang)
    local settings = ctx.settings
    for rank = 3, 2, -1 do
        local key = tostring(rank)
        local free = Hierarchy.cap[rank] - #Hierarchy.members(campaign, gang, rank)
        if free <= 0 then
            state.vacant[key] = nil
        else
            state.vacant[key] = state.vacant[key] or ctx.day
            local waited = ctx.day - state.vacant[key]
            local below = Hierarchy.members(campaign, gang, rank - 1)
            local candidate = best(below, ctx, function(n) return (n.renown or 0) < Hierarchy.fastRenown[rank] end)
            local reason = "fast"
            if not candidate and waited >= settings.vacancyDays then
                candidate = best(below, ctx)
                reason = "vacancy"
            end
            if candidate and not ctx.isSpawned(candidate.id) then
                Hierarchy.promote(candidate, ctx)
                state.vacant[key] = nil
                ctx.event("promoted", candidate, nil, reason)
            elseif not candidate and waited >= settings.vacancyDays and #below == 0
                and Hierarchy.countAlive(campaign, gang) < settings.maxPerGang then
                local n = recruit(campaign, gang, rank, ctx)
                state.vacant[key] = nil
                if n then ctx.event("recruited", n) end
            end
        end
    end
end

local function feud(campaign, gang, ctx)
    local state = gangState(campaign, gang)
    local today = math.floor(ctx.day)
    if state.lastFeudDay == today then return end
    state.lastFeudDay = today
    if ctx.random() * 100 >= ctx.settings.feudChancePercent then return end

    local challenger, target
    for rank = 2, 1, -1 do
        local above = Hierarchy.members(campaign, gang, rank + 1)
        if #above > 0 and not challenger then
            challenger = best(Hierarchy.members(campaign, gang, rank), ctx, function(n) return ctx.isSpawned(n.id) end)
            target = above[math.floor(ctx.random() * #above) + 1]
        end
    end
    if not challenger or not target or ctx.isSpawned(target.id) then return end

    local function score(n) return (n.renown or 0) + (n.rank or 1) * 2 + ctx.random() * 6 end
    local winner, loser = challenger, target
    if score(target) >= score(challenger) then winner, loser = target, challenger end

    local killed = ctx.random() < 0.5
    if winner == challenger then
        local targetRank = loser.rank or 1
        if killed then
            loser.status = "dead"
            loser.diedAt = os.time()
            loser.deathDay = ctx.day -- step 4: "in use" looks count the dead for 20 game days
            loser.diedBy = "feud"
        else
            loser.rank = math.max(1, targetRank - 1)
        end
        while (winner.rank or 1) < targetRank do Hierarchy.promote(winner, ctx) end
        Hierarchy.addRenown(winner, 2)
        ctx.event(killed and "feudKill" or "feudDemote", winner, loser)
    else
        if killed then
            loser.status = "dead"
            loser.diedAt = os.time()
            loser.deathDay = ctx.day
            loser.diedBy = "feud"
        else
            loser.renown = math.max(0, (loser.renown or 0) - 2)
        end
        Hierarchy.addRenown(winner, 1)
        ctx.event(killed and "feudFailDead" or "feudFail", winner, loser)
    end
end

local function policeClash(campaign, gang, ctx)
    local state = gangState(campaign, gang)
    local today = math.floor(ctx.day)
    if state.lastPoliceDay == today then return end
    state.lastPoliceDay = today
    if ctx.random() * 100 >= (ctx.settings.policeChancePercent or 0) then return end

    local pool = {}
    for _, n in ipairs(Hierarchy.members(campaign, gang)) do
        if not n.jailedUntil and not ctx.isSpawned(n.id) then table.insert(pool, n) end
    end
    if #pool == 0 then return end
    local n = pool[math.floor(ctx.random() * #pool) + 1]

    local power = (n.renown or 0) + (n.rank or 1) * 2 + ctx.random() * 6
    if power >= 5 + ctx.random() * 8 then
        Hierarchy.addRenown(n, 2)
        ctx.event("policeEscape", n)
    elseif ctx.random() < 0.5 then
        n.status = "dead"
        n.diedAt = os.time()
        n.diedBy = "police"
        n.deathDay = ctx.day
        Hierarchy.resolveDeath(n, "normal", ctx)
        Hierarchy.onDeath(campaign, n, ctx.day)
        ctx.event("policeKill", n)
    else
        n.jailedUntil = ctx.day + 2 + ctx.random() * 3
        n.renown = math.max(0, (n.renown or 0) - 1)
        ctx.event("policeArrest", n)
    end
end

local function processReleases(campaign, ctx)
    for _, n in ipairs(campaign.nemeses) do
        if n.jailedUntil and (n.status == "dead" or ctx.day >= n.jailedUntil) then
            n.jailedUntil = nil
            if n.status ~= "dead" then ctx.event("released", n) end
        end
    end
end

function Hierarchy.resolveDeath(n, kind, ctx)
    n.returnDay = nil
    if kind == "confirmed" then
        n.confirmed = true
        return false
    end
    local chance = kind == "knockout" and 100 or (ctx.settings.returnChancePercent or 40)
    if ctx.random() * 100 >= chance then return false end
    n.returnDay = ctx.day + 2 + ctx.random() * 2
    return true
end

-- 2026-12-11 (RedFalcon: "held: same as default" / "return as: grudge like escaped, but only knocked out"): V put the
-- knocked-out Nemesis in a car trunk (GRSpawner.OnBodyTrunked). Held like an NCPD arrest (2-5 days, released by
-- processReleases with the usual message), and grows like an escape (escapes, renown +2, a new trait). A knockout
-- already resolved ("dead... for now") is brought back first, a rank lower if the gang filled the slot meanwhile.
function Hierarchy.arrest(campaign, n, ctx)
    if n.status == "dead" then
        n.status = "alive"
        n.returnDay = nil
        n.diedAt = nil
        n.diedBy = nil
        n.diedByGang = nil
        n.deathDay = nil
        n.koDeath = nil
        local rank = n.rank or 1
        while rank > 1 and #Hierarchy.members(campaign, n.gang, rank) - 1 >= Hierarchy.cap[rank] do
            rank = rank - 1
        end
        n.rank = rank
    end
    n.jailedUntil = ctx.day + 2 + ctx.random() * 3
    n.encounters = (n.encounters or 1) + 1
    n.escapes = (n.escapes or 0) + 1
    n.escapedDay = ctx.day
    Hierarchy.addRenown(n, 2)
    Traits.ensure(n)
    Traits.grow(n)
end

function Hierarchy.revive(campaign, n, ctx)
    n.status = "alive"
    n.returnDay = nil
    n.diedAt = nil
    n.diedBy = nil
    n.diedByGang = nil
    n.returns = (n.returns or 0) + 1
    n.origin = n.koDeath and "returnedknockout" or "returned"
    n.koDeath = nil
    n.health = 100
    n.titleEn, n.titleEs = Names.returnedTitle(n.gender)
    Hierarchy.addRenown(n, 3)
    Traits.add(n, { "tough", "hardhead", "blastproof", "insulated", "deadly" })
    if not Traits.addKey(n, "weak_hack") then Traits.addKey(n, "weak_shock") end
    Looks.addChrome(n, "volvio de la muerte") -- roster step 4: the look pass picks the new look

    local rank = n.rank or 1
    while rank > 1 and #Hierarchy.members(campaign, n.gang, rank) - 1 >= Hierarchy.cap[rank] do
        rank = rank - 1
    end
    n.rank = rank
end

local function processReturns(campaign, ctx)
    local back = {}
    for _, n in ipairs(campaign.nemeses) do
        -- 2026-12-10: a return waits while the gang is at "Max Nemeses per gang" (returnDay kept, so they come back
        -- once a place opens) - returns used to ignore the cap and push gangs over it.
        if n.status == "dead" and n.returnDay and not n.confirmed and ctx.day >= n.returnDay
            and not ctx.isSpawned(n.id)
            and (not ctx.settings.maxPerGang or Hierarchy.countAlive(campaign, n.gang) < ctx.settings.maxPerGang) then
            Hierarchy.revive(campaign, n, ctx)
            table.insert(back, n)
            ctx.event("returned", n)
        end
    end
    return back
end

-- 2026-12-10 (RedFalcon): lowering "Max Nemeses per gang" mid-game left the extra Nemeses in place. Cull soldiers
-- until the gang is back at the max (the setting's minimum is 3, so the boss + 2 lieutenants never need to go): ones
-- V doesn't know yet first, then ones without an open bounty contract, then lowest renown. A Nemesis spawned right now
-- is left for a later pass. Culled ones are removed from the roster; ctx.event("culled") posts the rumor and closes
-- their contracts.
local function cullExcess(campaign, gang, ctx)
    local max = ctx.settings.maxPerGang
    if not max or max < 3 then return end
    local count = Hierarchy.countAlive(campaign, gang)
    if count <= max then return end
    local pool = {}
    for _, n in ipairs(campaign.nemeses) do
        if n.gang == gang and n.status ~= "dead" and (n.rank or 1) == Hierarchy.SOLDIER and not ctx.isSpawned(n.id) then
            table.insert(pool, n)
        end
    end
    local function key(n)
        return (n.pendingReveal and 0 or 2) + ((ctx.hasBounty and ctx.hasBounty(n.id)) and 1 or 0)
    end
    table.sort(pool, function(a, b)
        if key(a) ~= key(b) then return key(a) < key(b) end
        return (a.renown or 0) < (b.renown or 0)
    end)
    local cull = {}
    for i = 1, math.min(count - max, #pool) do cull[pool[i]] = true end
    local known = {}
    for i = #campaign.nemeses, 1, -1 do
        local n = campaign.nemeses[i]
        if cull[n] then
            table.remove(campaign.nemeses, i)
            ctx.event("culled", n)
            if not n.pendingReveal then table.insert(known, n) end
        end
    end
    -- one notification per gang (RedFalcon 2026-12-10), History keeps a line per soldier
    if #known > 0 then ctx.event("culledGang", known[1], nil, #known) end
end

-- Names a new Nemesis of the gang can't get: everyone on the list, dead included, and the fallen removed from it
-- (History finds people by name, so a second one would show the first one's past).
function Hierarchy.takenNames(campaign, gang)
    local taken = {}
    for _, other in ipairs(campaign.nemeses) do
        if other.gang == gang and other.name then taken[other.name] = true end
    end
    for _, name in ipairs(campaign.goneNames and campaign.goneNames[gang] or {}) do taken[name] = true end
    return taken
end

-- 2026-12-30 (RedFalcon: "keep only the most recent 20 killed nemeses ... of each gang", "adjustable from 0 (all) to 30"):
-- removes the fallen past the `max` most recent of each gang, for good. Kept anyway: one who may still come back, died in
-- the last `recentDays` days (War.recentLosses counts them) or keep(n). before() runs once ahead of the first removal;
-- false = remove nothing. Returns how many went.
function Hierarchy.trimFallen(campaign, max, day, recentDays, keep, before)
    if not max or max <= 0 then return 0 end
    local fallen = {}
    for _, n in ipairs(campaign.nemeses) do
        if n.status == "dead" and n.gang then
            fallen[n.gang] = fallen[n.gang] or {}
            table.insert(fallen[n.gang], n)
        end
    end
    local gone, count = {}, 0
    for _, list in pairs(fallen) do
        table.sort(list, function(a, b)
            if (a.diedAt or 0) ~= (b.diedAt or 0) then return (a.diedAt or 0) > (b.diedAt or 0) end
            return (a.id or 0) > (b.id or 0)
        end)
        for i = max + 1, #list do
            local n = list[i]
            if not (n.returnDay and not n.confirmed) and not (n.deathDay and day - n.deathDay <= recentDays) and not keep(n) then
                gone[n] = true
                count = count + 1
            end
        end
    end
    if count == 0 or not before() then return 0 end
    local left, maxId = {}, 0
    campaign.goneNames = campaign.goneNames or {}
    for _, n in ipairs(campaign.nemeses) do
        maxId = math.max(maxId, n.id or 0)
        if gone[n] then
            if n.name then
                campaign.goneNames[n.gang] = campaign.goneNames[n.gang] or {}
                table.insert(campaign.goneNames[n.gang], n.name)
            end
        else
            left[#left + 1] = n
        end
    end
    campaign.nextId = math.max(campaign.nextId or 0, maxId) -- ids are never reused
    campaign.nemeses = left
    return count
end

local function enforceCaps(campaign, gang, ctx)
    for rank = 3, 2, -1 do
        local members = Hierarchy.members(campaign, gang, rank)
        table.sort(members, function(a, b) return (a.renown or 0) > (b.renown or 0) end)
        for i = Hierarchy.cap[rank] + 1, #members do
            members[i].rank = rank - 1
        end
    end
end

function Hierarchy.update(campaign, ctx)
    processReturns(campaign, ctx)
    processReleases(campaign, ctx)
    for _, gang in ipairs(Hierarchy.knownGangs(campaign)) do
        cullExcess(campaign, gang, ctx)
        enforceCaps(campaign, gang, ctx)
        fillRanks(campaign, gang, ctx)
        feud(campaign, gang, ctx)
        policeClash(campaign, gang, ctx)
    end
end

function Hierarchy.onDeath(campaign, n, day)
    if (n.rank or 1) > 1 and n.gang then
        local state = gangState(campaign, n.gang)
        state.vacant[tostring(n.rank)] = state.vacant[tostring(n.rank)] or day
    end
end

return Hierarchy
