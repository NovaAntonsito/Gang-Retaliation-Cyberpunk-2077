
local Names = require("modules/names")

local War = {}

War.rankWeight = { 1, 3, 5 }
War.weakDays = 3
War.weakPenalty = 3
War.maxWars = 2
War.maxRumors = 8

-- 2026-11-30: influence data (district.inf, per-gang 0-100) moved out of this table into the new native
-- GRTerritory system (persistent, save-scoped automatically, unlike this module's own on-disk Store which
-- has to manually key everything by campaignId to keep playthroughs apart) - see Stronghold overhaul
-- notes. Only the roster-dependent simulation (Strength/RecentLosses need the Lua-only nemesis roster)
-- and the wars/rumors timeline stay here, now reading/writing influence through GRTerritory's API instead
-- of a local `inf` table.
local function territory()
    local container = Game.GetScriptableSystemsContainer()
    if not container then return nil end
    return container:Get("GangRetaliation.GRTerritory")
end

local function roundShift(v)
    if v >= 0 then return math.floor(v + 0.5) end
    return -math.floor(-v + 0.5)
end

local function state(campaign)
    campaign.war = campaign.war or {}
    local w = campaign.war
    w.districts = w.districts or {}
    w.order = w.order or {}
    w.wars = w.wars or {}
    w.rumors = w.rumors or {}
    return w
end

-- One-time per district: if this save still has a pre-port `.inf` table left over from before
-- GRTerritory existed, hand it to the native migration call once and drop it - after this, GRTerritory
-- is the only source of truth for this district's influence.
local function migrateIfNeeded(t, key, district)
    if not district.inf then return end
    local parts = {}
    for gang, value in pairs(district.inf) do
        table.insert(parts, gang .. ":" .. tostring(math.floor(value + 0.5)))
    end
    t:MigrateFromLua(key .. "|" .. (district.label or key) .. "|" .. (district.region or "") .. "|" .. table.concat(parts, ","))
    district.inf = nil
end

function War.init(campaign, list, known)
    local w = state(campaign)
    local t = territory()
    local valid = {}
    for entry in string.gmatch(list or "", "[^;]+") do
        local key = string.match(entry, "^([^|]*)|")
        if key then valid[key] = true end
    end
    if next(valid) then
        local order = {}
        for _, key in ipairs(w.order) do
            if valid[key] then table.insert(order, key) else w.districts[key] = nil end
        end
        w.order = order
        local wars = {}
        for _, war in ipairs(w.wars) do
            if valid[war.district] then table.insert(wars, war) end
        end
        w.wars = wars
    end
    for entry in string.gmatch(list or "", "[^;]+") do
        local key, label, region, gangs = string.match(entry, "^([^|]*)|([^|]*)|([^|]*)|(.*)$")
        if key and w.districts[key] then
            if t then
                migrateIfNeeded(t, key, w.districts[key])
                local index = t:EnsureDistrict(key, label, region, "")
                -- 2026-11-29: repairs saves hit by the GangCount()==0 bug (every district registered
                -- with zero influence slots, so every Owner() fell back to the first gang in the fixed
                -- list). No-ops once a district has any real influence - safe to call every load.
                local present = {}
                for gang in string.gmatch(gangs, "[^,]+") do
                    if known(gang) then table.insert(present, gang) end
                end
                t:RepairIfEmpty(index, table.concat(present, ","))
            end
        elseif key then
            local present = {}
            for gang in string.gmatch(gangs, "[^,]+") do
                if known(gang) then table.insert(present, gang) end
            end
            if #present > 0 then
                w.districts[key] = { label = label, region = region }
                table.insert(w.order, key)
                if t then
                    t:EnsureDistrict(key, label, region, table.concat(present, ","))
                end
            end
        end
    end
    -- w.order is persisted in the save, and up to here only ever grows by appending newly-discovered
    -- keys - a district's position otherwise stays wherever it happened to land the first time it was
    -- ever seen, even after GetAllDistricts() starts returning a different, deliberately chosen order
    -- (region/column layout on the Territory screen - Menu.reds buckets columns by first-seen region
    -- index mod 4). Re-sort w.order to match this call's incoming list exactly, every time, so the
    -- display order is always whatever the current code produces instead of being locked in by
    -- whichever order things were historically first discovered in a given save.
    local rank = {}
    local nextRank = 0
    for entry in string.gmatch(list or "", "[^;]+") do
        local key = string.match(entry, "^([^|]*)|")
        if key and not rank[key] then
            nextRank = nextRank + 1
            rank[key] = nextRank
        end
    end
    table.sort(w.order, function(a, b)
        return (rank[a] or math.huge) < (rank[b] or math.huge)
    end)
end

-- Takes a district KEY now, not the old Lua table (which no longer holds influence) - reads straight
-- from GRTerritory.
function War.owner(key)
    local t = territory()
    if not t then return nil end
    local index = t:FindDistrictIndex(key)
    if index < 0 then return nil end
    local owner = t:Owner(index)
    return (owner and owner ~= "") and owner or nil
end

function War.recentLosses(campaign, gang, day)
    local count = 0
    for _, n in ipairs(campaign.nemeses) do
        if n.gang == gang and n.status == "dead" and (n.diedBy == nil or n.diedBy == "v") and n.deathDay
            and day - n.deathDay <= War.weakDays then
            count = count + 1
        end
    end
    return count
end

function War.strength(campaign, gang, day)
    local value = 0
    for _, n in ipairs(campaign.nemeses) do
        if n.gang == gang and n.status ~= "dead" then
            value = value + (War.rankWeight[n.rank or 1] or 1) + math.floor((n.renown or 0) / 3)
        end
    end
    value = value - War.recentLosses(campaign, gang, day) * War.weakPenalty
    return math.max(1, value)
end

function War.activeWarAt(campaign, key)
    for _, war in ipairs(state(campaign).wars) do
        if war.district == key then return war end
    end
    return nil
end

-- Returns a set (gang -> true) of every gang with a real foothold in this district (>=25% influence,
-- plus whoever's on top regardless), straight from GRTerritory.
function War.districtGangs(campaign, key)
    local t = territory()
    if not t or not key then return nil end
    local index = t:FindDistrictIndex(key)
    if index < 0 then return nil end
    local csv = t:DistrictGangsCsv(key)
    if not csv or csv == "" then return nil end
    local set = {}
    for gang in string.gmatch(csv, "[^,]+") do set[gang] = true end
    return set
end

-- Per-gang influence in a district, for display (Territory screen) - 0 for an unknown district/gang.
function War.influence(key, gang)
    local t = territory()
    if not t or not key then return 0 end
    local index = t:FindDistrictIndex(key)
    if index < 0 then return 0 end
    return t:GetInfluence(index, gang)
end

local function rumor(w, day, kind, a, d, key, ctx)
    table.insert(w.rumors, 1, { day = day, kind = kind, a = a, d = d, district = key })
    while #w.rumors > War.maxRumors do table.remove(w.rumors) end
    ctx.event(kind, a, d, key)
end

local function advanceWars(campaign, w, today, ctx)
    local t = territory()
    local i = 1
    while i <= #w.wars do
        local war = w.wars[i]
        local index = t and t:FindDistrictIndex(war.district) or -1
        if index < 0 then
            table.remove(w.wars, i)
        else
            local sa, sd = War.strength(campaign, war.a, today), War.strength(campaign, war.d, today)
            local shift = 6 + 14 * (sa - sd) / (sa + sd) + (ctx.random() * 6 - 3)
            shift = roundShift(math.max(-10, math.min(20, shift)))
            t:AdjustInfluence(index, war.a, shift)
            t:AdjustInfluence(index, war.d, -shift)
            t:Normalize(index)
            if today >= war.finish then
                table.remove(w.wars, i)
                if War.owner(war.district) == war.a then
                    rumor(w, today, "warWon", war.a, war.d, war.district, ctx)
                else
                    rumor(w, today, "warHeld", war.d, war.a, war.district, ctx)
                end
            else
                i = i + 1
            end
        end
    end
end

local function startWar(campaign, w, today, ctx, gangs)
    local t = territory()
    if not t then return end
    local candidates = {}
    for _, key in ipairs(w.order) do
        local index = t:FindDistrictIndex(key)
        if index >= 0 and not War.activeWarAt(campaign, key) then
            local owner = t:Owner(index)
            local best, bestStrength = nil, 0
            for gang in pairs(Names.gangLabels) do
                local value = t:GetInfluence(index, gang)
                if gang ~= owner and value > 0 then
                    local s = War.strength(campaign, gang, today)
                    if s > bestStrength then best, bestStrength = gang, s end
                end
            end
            if best then table.insert(candidates, { key = key, a = best, d = owner }) end
        end
    end
    local pick
    if #candidates > 0 and ctx.random() < 0.75 then
        pick = candidates[math.floor(ctx.random() * #candidates) + 1]
    else
        local strongest, top = nil, 0
        for _, gang in ipairs(gangs) do
            local s = War.strength(campaign, gang, today)
            if s > top then strongest, top = gang, s end
        end
        local targets = {}
        for _, key in ipairs(w.order) do
            local index = t:FindDistrictIndex(key)
            local owner = index >= 0 and t:Owner(index) or nil
            if owner and owner ~= "" and owner ~= strongest and not War.activeWarAt(campaign, key)
                and War.strength(campaign, owner, today) < top then
                table.insert(targets, { key = key, a = strongest, d = owner })
            end
        end
        if #targets > 0 then pick = targets[math.floor(ctx.random() * #targets) + 1] end
    end
    if not pick then return end
    table.insert(w.wars, { district = pick.key, a = pick.a, d = pick.d, start = today,
        finish = today + 2 + math.floor(ctx.random() * 3) })
    rumor(w, today, "warStart", pick.a, pick.d, pick.key, ctx)
end

function War.update(campaign, ctx)
    local w = state(campaign)
    if not next(w.districts) then return end
    local today = math.floor(ctx.day)
    if w.lastDay == nil then
        w.lastDay = today
        return
    end
    if w.lastDay >= today then return end
    w.lastDay = today
    advanceWars(campaign, w, today, ctx)
    if #w.wars < War.maxWars and ctx.random() * 100 < (ctx.settings.warChancePercent or 30) then
        startWar(campaign, w, today, ctx, ctx.gangs or {})
    end
end

function War.forceWar(campaign, ctx)
    local w = state(campaign)
    if #w.wars >= War.maxWars then return false end
    local before = #w.wars
    startWar(campaign, w, math.floor(ctx.day), ctx, ctx.gangs or {})
    return #w.wars > before
end

return War
