-- Gang Retaliation - Nemesis look picker (roster step 4, RedFalcon 2026-12-04; replaces modules/cyberlooks.lua).
-- Rules: NOTES.md "Look rules for promotions and chrome". Data: modules/rosterdata.lua (RedFalcon's look sheet).
--
-- Every Nemesis tracks, apart from its look:
--   n.chrome  1-3   starts at its look's chrome level (1 if the look is not in the sheet); +1 (cap 3) when it loses a
--                   limb or dies and returns (Looks.addChrome queues it, the pass below applies it)
--   n.promo   1/2   1 = soldier, 2 = lieutenant or boss (follows n.rank)
--   n.lookRank      the rank the last pass saw, to spot promotions / demotions
-- Looks.reconcile runs whenever the campaign data changes (init.lua, same place step 3's record pass ran). Each
-- chrome gain or promotion re-searches the look at exactly (chrome, promo); a demotion keeps the look. The record
-- always follows the rank (soldier _r, lieutenant _e, boss _b) on a roster fighter that can wear the look.
-- A Nemesis with no known look gets one here (never a random look at spawn). Gender comes from the record body.
-- Picks only happen on changes, never per tick.

local Data = require("modules/rosterdata")
local Roster = require("modules/roster")

local Looks = {}

local IN_USE_DAYS = 20
local TIER = { "r", "e", "b" }
local FEMALE = { wa = true, wb = true }

-- ---------------------------------------------------------------- helpers

local function promoOf(rank) return (rank or 1) >= 2 and 2 or 1 end

local function bodyOf(recordID)
    return string.match(recordID or "", "_([mw][ab])$")
end

-- "Female" / "Male" from the record body, else from the body in the look's name when one is passed (named characters such
-- as ma_std_arr_02_alma have no body ending; she became "Joaquin" #638, 2026-12-28), or nil when neither has one.
function Looks.genderOf(recordID, appearance)
    local body = bodyOf(recordID) or string.match(appearance or "", "_([mw][ab])_")
    if not body then return nil end
    return FEMALE[body] and "Female" or "Male"
end

local function hasLook(n)
    return n.appearance and n.appearance ~= "" and n.appearance ~= "random" and n.appearance ~= "None"
end

local function usable(gang, app)
    return ((Data.looks or {})[gang] or {})[app]
end

local function fighterIndex(gang, recordID)
    local pattern = Roster.split(recordID)
    if not pattern then return nil end
    for i, f in ipairs((Data.fighters or {})[gang] or {}) do
        if f.id == pattern then return i end
    end
    return nil
end

-- Look set (template file name without .ent) of a record: roster records by id, pre-roster ones by source. "" if
-- unknown. Only used for the look history and the menu (portrait addon); nothing else reads it.
local function templateFor(gang, recordID)
    local list = (Data.fighters or {})[gang] or {}
    local i = fighterIndex(gang, recordID)
    local f = i and list[i]
    if not f then
        for _, g in ipairs(list) do
            if g.source == recordID then f = g break end
        end
    end
    return f and (string.gsub(f.template or "", "%.ent$", "")) or ""
end

function Looks.templateOf(n)
    return templateFor(n.gang, n.recordID)
end

local function guessType(recordID)
    local r = string.lower(recordID or "")
    if r:find("netrunner", 1, true) or r:find("techie", 1, true) then return "hack" end
    if r:find("melee", 1, true) then return "melee" end
    return "ranged"
end

local function typeOf(n)
    local i = fighterIndex(n.gang, n.recordID)
    if i then return Data.fighters[n.gang][i].type end
    return guessType(n.recordID)
end

local function canWearType(look, gang, ftype)
    for _, i in ipairs(look.fighters) do
        if Data.fighters[gang][i].type == ftype then return true end
    end
    return false
end

local function pickRandom(list)
    if #list == 0 then return nil end
    table.sort(list)
    return list[math.random(#list)]
end

-- Looks worn (final look) by any other Nemesis alive now or dead within the last 20 game days.
local function inUse(campaign, self, day)
    local used = {}
    for _, o in ipairs(campaign.nemeses) do
        if o ~= self and o.gang == self.gang and hasLook(o) then
            if o.status ~= "dead" or (o.deathDay and day - o.deathDay <= IN_USE_DAYS) then
                used[o.appearance] = true
            end
        end
    end
    return used
end

-- Fighter (index) to wear a look: the current fighter if it can, else one of the same type, else any.
local function fighterFor(n, app)
    local look = usable(n.gang, app) or Roster.look(n.gang, app)
    if not look or #look.fighters == 0 then return nil end
    local cur = fighterIndex(n.gang, n.recordID)
    local same, any = {}, {}
    local want = typeOf(n)
    for _, i in ipairs(look.fighters) do
        if i == cur then return i end
        local f = Data.fighters[n.gang][i]
        if f.source == n.recordID then return i end
        if f.type == want then table.insert(same, i) end
        table.insert(any, i)
    end
    if #same > 0 then return same[math.random(#same)] end
    return any[math.random(#any)]
end

local function recordOf(n, fighter)
    return "Character." .. string.format(Data.fighters[n.gang][fighter].id, TIER[math.max(1, math.min(3, n.rank or 1))])
end

-- ---------------------------------------------------------------- search (chrome gain / promotion)

local function isUpgrade(cand, cur)
    return cand.chrome > cur.chrome or (cand.chrome == cur.chrome and cand.promo > cur.promo)
end

-- Same face at exactly (chrome, promo): same type unused -> any type unused -> in use (only an upgrade).
local function faceSearch(n, cur, chrome, promo, used)
    local typed, anyType, reused = {}, {}, {}
    local want = typeOf(n)
    for app, l in pairs(Data.looks[n.gang]) do
        if app ~= n.appearance and l.face == cur.face and l.body == cur.body and l.chrome == chrome and l.promo == promo then
            if not used[app] then
                table.insert(anyType, app)
                if canWearType(l, n.gang, want) then table.insert(typed, app) end
            elseif isUpgrade(l, cur) then
                table.insert(reused, app)
            end
        end
    end
    if #typed > 0 then return pickRandom(typed), "misma cara y tipo" end
    if #anyType > 0 then return pickRandom(anyType), "misma cara, otro tipo" end
    if #reused > 0 then return pickRandom(reused), "misma cara, ya en uso (mejora)" end
    return nil
end

local function isHelmet(face) return string.sub(face or "", 1, 6) == "helmet" end

-- "Less accurate chrome" (RedFalcon 2026-12-04): same face + promotion, the highest chrome below the target that is
-- still an upgrade over the current look. Unused first.
local function faceSearchBelow(n, cur, chrome, promo, used)
    for c = chrome - 1, 1, -1 do
        local free, taken = {}, {}
        for app, l in pairs(Data.looks[n.gang]) do
            if app ~= n.appearance and l.face == cur.face and l.body == cur.body and l.chrome == c and l.promo == promo
                and isUpgrade(l, cur) then
                table.insert(used[app] and taken or free, app)
            end
        end
        if #free > 0 then return pickRandom(free), "misma cara, cromo " .. c .. " (no hay " .. chrome .. ")" end
        if #taken > 0 then return pickRandom(taken), "misma cara, cromo " .. c .. " (no hay " .. chrome .. "), ya en uso" end
    end
    return nil
end

-- A helmet reaching promotion 2 takes its face off (RedFalcon 2026-12-04): unique promotion-2 look first, then a
-- numbered face; each at its chrome, else lower chrome (3 -> 2 -> 1), else one chrome level higher (RedFalcon
-- 2026-12-12: some gangs have no promotion-2 face at low chrome, e.g. Tyger Claws women at chrome 1); same body;
-- unused before in use; same fighter type preferred.
local function unmaskSearch(n, cur, chrome, used)
    local want = typeOf(n)
    local levels = {}
    for c = chrome, 1, -1 do table.insert(levels, c) end
    if chrome < 3 then table.insert(levels, chrome + 1) end
    for _, allowUsed in ipairs({ false, true }) do
        for _, uniq in ipairs({ true, false }) do
            for _, c in ipairs(levels) do
                local typed, any = {}, {}
                for app, l in pairs(Data.looks[n.gang]) do
                    if l.body == cur.body and l.promo == 2 and l.chrome == c and not isHelmet(l.face)
                        and (l.face == "unique") == uniq and (allowUsed or not used[app]) then
                        table.insert(any, app)
                        if canWearType(l, n.gang, want) then table.insert(typed, app) end
                    end
                end
                local pick = pickRandom(#typed > 0 and typed or any)
                if pick then
                    return pick, string.format("casco -> %s promo 2, cromo %d%s", uniq and "cara unica" or "cara", c,
                        allowUsed and used[pick] and ", ya en uso" or "")
                end
            end
        end
    end
    return nil
end

-- New look for (chrome, promo), or nil + why it is kept. Helmets only ever come from ordinary members (promotion 1);
-- a face never moves into a helmet.
local function search(n, chrome, promo, chromeGain, used)
    if not hasLook(n) then return nil, "sin look" end
    local cur = usable(n.gang, n.appearance)
    if not cur then return nil, "se queda: look fuera de la hoja" end
    if isHelmet(cur.face) then
        if promo < 2 then return nil, "se queda: casco (el cromo no cuenta)" end
        local app, how = unmaskSearch(n, cur, chrome, used)
        if app then return app, how end
        return nil, "se queda: casco, sin look de promo 2"
    end
    if cur.chrome == chrome and cur.promo == promo then return nil, "se queda: ya tiene ese nivel" end
    if cur.face == "unique" then return nil, "se queda: cara unica" end
    local app, how = faceSearch(n, cur, chrome, promo, used)
    if app then return app, how end
    if chromeGain and promo == 2 then
        app, how = faceSearch(n, cur, chrome, 1, used)
        if app then return app, how .. ", cromo nuevo con promo 1" end
    end
    app, how = faceSearchBelow(n, cur, chrome, promo, used)
    if app then return app, how end
    if chromeGain and promo == 2 then
        app, how = faceSearchBelow(n, cur, chrome, 1, used)
        if app then return app, how .. ", promo 1" end
    end
    return nil, "se queda: sin coincidencia"
end

-- ---------------------------------------------------------------- backfill (no look known)

-- Fighters a Nemesis with no look could be: its roster fighter, else the roster clones of its vanilla record, else
-- the same body + type, else the same body.
local function candidateFighters(n)
    local fighters = (Data.fighters or {})[n.gang] or {}
    local i = fighterIndex(n.gang, n.recordID)
    if i then return { i } end
    local body = bodyOf(n.recordID) or (n.gender == "Female" and "wa" or "ma")
    local src, typed, bodied = {}, {}, {}
    local want = guessType(n.recordID)
    for k, f in ipairs(fighters) do
        if f.body == body then
            if f.source == n.recordID then table.insert(src, k) end
            table.insert(bodied, k)
            if f.type == want then table.insert(typed, k) end
        end
    end
    if #src > 0 then return src end
    if #typed > 0 then return typed end
    return bodied
end

local function backfill(n, used)
    local fl = candidateFighters(n)
    if #fl == 0 then return nil end
    local can = {}
    for _, k in ipairs(fl) do can[k] = true end
    local promo = promoOf(n.rank)
    local tiers = { {}, {}, {}, {} }
    for app, l in pairs((Data.looks or {})[n.gang] or {}) do
        local wearable = not isHelmet(l.face) -- helmets only come from ordinary members (RedFalcon 2026-12-04)
        if wearable then
            wearable = false
            for _, k in ipairs(l.fighters) do if can[k] then wearable = true break end end
        end
        if wearable then
            local free = not used[app]
            if promo == 2 then
                -- recruits / seeded officers: chrome 3 + promotion 2 first (NOTES "Recruited Nemesis")
                if free and l.chrome == 3 and l.promo == 2 then table.insert(tiers[1], app) end
                if free and l.promo == 2 then table.insert(tiers[2], app) end
            elseif free and l.promo == 1 then
                table.insert(tiers[2], app)
            end
            if free then table.insert(tiers[3], app) end
            table.insert(tiers[4], app)
        end
    end
    for t = 1, 4 do
        local app = pickRandom(tiers[t])
        if app then
            local look = Data.looks[n.gang][app]
            local options = {}
            for _, k in ipairs(look.fighters) do if can[k] then table.insert(options, k) end end
            return app, options[math.random(#options)], ({ "cromo 3 + promo 2 libre", "promo de su rango libre", "cualquiera libre", "cualquiera (todas en uso)" })[t]
        end
    end
    return nil
end

-- A look outside the gang's sheet (a world enemy dressed as a civilian, a special look marked "do not use"...):
-- RedFalcon 2026-12-10: a Nemesis only ever wears a known look, and an unknown one counts as chrome 1 + the
-- promotion of its rank (1 = soldier, 2 = lieutenant / boss). Returns a look at that level (never a helmet) and a
-- fighter for it: same body, unused before in use, same fighter type preferred. An officer whose gang has no
-- chrome 1 + promotion 2 look takes the lowest-chrome promotion 2 one, else chrome 1 + promotion 1.
local function knownLook(n, used)
    local looks, fighters = (Data.looks or {})[n.gang], (Data.fighters or {})[n.gang]
    if not looks or not fighters then return nil end
    -- the record name often has no body here (quest / minor-activity enemies), the look name usually does
    local body = bodyOf(n.recordID) or string.match(n.appearance or "", "_([mw][ab])_")
    local bodies = n.gender == "Female" and { "wa", "wb" } or { "ma", "mb" }
    if body then table.insert(bodies, 1, body) end
    local want = guessType(n.recordID)
    local levels = { { 1, 1 } }
    if promoOf(n.rank) == 2 then levels = { { 1, 2 }, { 2, 2 }, { 3, 2 }, { 1, 1 } } end
    for _, b in ipairs(bodies) do
        for _, level in ipairs(levels) do
            for _, allowUsed in ipairs({ false, true }) do
                local typed, any = {}, {}
                for app, l in pairs(looks) do
                    if l.body == b and l.chrome == level[1] and l.promo == level[2] and not isHelmet(l.face)
                        and #l.fighters > 0 and (allowUsed or not used[app]) then
                        table.insert(any, app)
                        if canWearType(l, n.gang, want) then table.insert(typed, app) end
                    end
                end
                local app = pickRandom(#typed > 0 and typed or any)
                if app then
                    return app, fighterFor(n, app), string.format("look fuera de la hoja -> cromo %d + promo %d%s",
                        level[1], level[2], allowUsed and ", ya en uso" or "")
                end
            end
        end
    end
    return nil
end

-- ---------------------------------------------------------------- events

-- Queues a chrome gain (limb loss, died and returned); applied by the next reconcile pass.
function Looks.addChrome(n, reason)
    n.chromeGain = (n.chromeGain or 0) + 1
    n.chromeWhy = n.chromeWhy and (n.chromeWhy .. " + " .. reason) or reason
end

-- ---------------------------------------------------------------- the pass

local function state(n)
    local look = usable(n.gang, n.appearance)
    local rec = string.gsub(n.recordID or "?", "^Character%.", "")
    return string.format("%s [cromo %s, promo %s] %s", hasLook(n) and n.appearance or "sin look",
        tostring(n.chrome or (look and look.chrome) or "?"), tostring(n.promo or promoOf(n.rank)), rec)
end

-- log(msg) gets one line per Nemesis that changed. day = current game day (for "in use"). label(n) = display name.
-- Returns true when anything was changed (the caller saves).
function Looks.reconcile(campaign, day, log, label)
    local changed = false
    for _, n in ipairs(campaign.nemeses) do
        if n.status ~= "dead" then
            local before = state(n)
            local events, how = {}, nil
            local oldRecord, oldLook = n.recordID, n.appearance
            local newWhy = nil -- why the look below was taken on (look history only)

            -- gender from the record body (game value only for a record without one)
            local g = Looks.genderOf(n.recordID, n.appearance)
            if g and n.gender ~= g then
                table.insert(events, "genero " .. tostring(n.gender) .. " -> " .. g)
                n.gender = g
            end

            local used = inUse(campaign, n, day)

            -- no look known: pick one now
            if not hasLook(n) then
                local app, fighter, why = backfill(n, used)
                if app then
                    n.appearance = app
                    n.recordID = recordOf(n, fighter)
                    n.chrome = nil
                    newWhy = "first"
                    table.insert(events, "look asignado")
                    how = why
                    g = Looks.genderOf(n.recordID)
                    if g then n.gender = g end
                end
            end

            -- wearing a look that isn't in the sheet: swap it for a known one, counted as chrome 1 + the
            -- promotion of its rank. A queued chrome gain is then added by the steps below.
            local unknownLook = false
            if hasLook(n) and not usable(n.gang, n.appearance) then
                local app, fighter, why = knownLook(n, used)
                if app and fighter then
                    n.appearance = app
                    n.recordID = recordOf(n, fighter)
                    n.chrome, n.promo, n.lookRank = 1, promoOf(n.rank), n.rank or 1
                    newWhy, unknownLook = "first", true
                    table.insert(events, "look desconocido")
                    how = why
                    g = Looks.genderOf(n.recordID)
                    if g then n.gender = g end
                end
            end

            -- first time tracked: chrome from the look (1 if not in the sheet), promo from the rank
            if n.chrome == nil then
                local look = usable(n.gang, n.appearance)
                -- the rank its record still shows (r/e/b): a rank change made before the first pass (e.g. while
                -- dead) is then handled as a promotion / demotion below
                local _, tier = Roster.split(n.recordID)
                local seen = (tier and tier ~= "n" and tier ~= "w") and Roster.TIER_ORDER[tier] or (n.rank or 1)
                n.chrome = look and look.chrome or 1
                n.promo = promoOf(seen)
                n.lookRank = seen
                if tier == "n" or tier == "w" then table.insert(events, "nuevo Nemesis (" .. tostring(n.origin) .. ")") end
                changed = true -- start values are saved, but not logged on their own
            end

            local gain = n.chromeGain or 0
            local newChrome = math.min(3, n.chrome + gain)
            local newPromo = promoOf(n.rank)
            local rankNow, rankWas = n.rank or 1, n.lookRank or (n.rank or 1)
            local search_
            if gain > 0 then
                table.insert(events, string.format("cromo %d -> %d (%s)%s", n.chrome, newChrome, n.chromeWhy or "?",
                    (n.chrome + gain > 3) and " tope" or ""))
                search_ = newChrome > n.chrome
                if not search_ then how = "se queda: cromo al tope" end
            end
            if rankNow > rankWas then
                table.insert(events, string.format("ascenso rango %d -> %d", rankWas, rankNow))
                if newPromo > (n.promo or 1) then search_ = true end
            elseif rankNow < rankWas then
                table.insert(events, string.format("degradacion rango %d -> %d (mantiene look)", rankWas, rankNow))
            end
            local changedLevels = newChrome ~= n.chrome or newPromo ~= n.promo
            n.chrome, n.promo, n.lookRank = newChrome, newPromo, rankNow
            n.chromeGain, n.chromeWhy = nil, nil

            -- helmets are for soldiers only: a lieutenant / boss still in one unmasks on this pass
            local curLook = usable(n.gang, n.appearance)
            local unmask = false
            -- a failed unmask is remembered (look, chrome, promotion, gang look count) and only retried when one
            -- of those changes; it used to retry, log and mark the save dirty on every pass (Nexus bug 1191633)
            local unmaskKey
            if n.promo == 2 and curLook and isHelmet(curLook.face) then
                local count = 0
                for _ in pairs(Data.looks[n.gang] or {}) do count = count + 1 end
                unmaskKey = string.format("%s|%d|%d|%d", tostring(n.appearance), n.chrome or 0, n.promo or 0, count)
                if n.unmaskFailed ~= unmaskKey then
                    search_, changedLevels, unmask = true, true, true
                    if #events == 0 then table.insert(events, "casco con promo 2") end
                end
            elseif n.unmaskFailed then
                n.unmaskFailed = nil
                changed = true
            end
            if search_ and changedLevels then
                local appBefore = n.appearance
                local app, why = search(n, n.chrome, n.promo, gain > 0, used)
                if app then
                    local fighter = fighterFor(n, app)
                    if fighter then
                        n.appearance = app
                        n.recordID = recordOf(n, fighter)
                        newWhy = unknownLook and "first" or (rankNow > rankWas or unmask) and "promo" or "chrome"
                        how = why
                        -- only worth a log line (and a save) when the look really changed; with no free look the helmet stays
                        if unmask and app ~= oldLook and #events == 0 then table.insert(events, "casco con promo 2") end
                    else
                        how = "se queda: ningun luchador puede llevar " .. app
                    end
                else
                    how = why
                end
                if unmask then
                    -- still in the helmet: remember it; unmasked: forget any older failure
                    n.unmaskFailed = (n.appearance == appBefore and unmaskKey) or nil
                end
            end

            -- record follows the rank (and moves a pre-roster record onto the roster when its look allows)
            local fromRecord = n.recordID
            if Roster.realign(n) then
                local _, oldTier = Roster.split(fromRecord)
                if not oldTier then
                    table.insert(events, "migracion al roster")
                elseif #events == 0 then
                    table.insert(events, "record al rango")
                end
            end
            g = Looks.genderOf(n.recordID)
            if g and n.gender ~= g then n.gender = g end

            -- look history (never used by GR itself; the optional portrait addon shows it): the look being
            -- replaced goes on the list with the reason it was taken on; the new look's reason is kept in lookWhy
            if n.appearance ~= oldLook then
                -- (an unknown look isn't kept: it was never really theirs, and it has no portrait)
                if not unknownLook and oldLook and oldLook ~= "" and oldLook ~= "random" and oldLook ~= "None" then
                    n.lookHistory = n.lookHistory or {}
                    table.insert(n.lookHistory, { app = oldLook, set = templateFor(n.gang, oldRecord), why = n.lookWhy or "first" })
                end
                n.lookWhy = newWhy or "first"
                changed = true
            end

            if #events > 0 or n.recordID ~= oldRecord or n.appearance ~= oldLook then
                changed = true
                log(string.format("Nemesis: %s - %s | antes %s -> despues %s%s", label(n), table.concat(events, ", "),
                    before, state(n), how and (" | " .. how) or ""))
            end
        elseif n.lookHistory then
            -- dead: only the last seen look (n.appearance) is kept
            n.lookHistory = nil
            changed = true
        end
    end
    return changed
end

return Looks
