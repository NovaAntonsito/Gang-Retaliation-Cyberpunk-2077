local Store = {
    path = "data/gang_retaliation.json",
    schema = 1,
    data = nil,
    version = 0,
}

local dirty = false
setmetatable(Store, {
    __index = function(_, key)
        if key == "dirty" then return dirty end
    end,
    __newindex = function(t, key, value)
        if key == "dirty" then
            dirty = value
            if value then rawset(t, "version", t.version + 1) end
        else
            rawset(t, key, value)
        end
    end,
})

local function emptyData()
    return { schema = Store.schema, campaigns = {} }
end

-- A complete second copy, always written before the main file: a crash in the middle of a write can only break
-- one of the two (2026-12-30).
Store.copyPath = Store.path .. ".copy"
Store.sliceMs = 2      -- work per frame while a save is being prepared
Store.saveDelay = 5    -- seconds from a plain change (Store.dirty) to its save
Store.maxRestarts = 3  -- changes during a save restart it; after this many it is done in one go

local function readFile(path)
    local file = io.open(path, "r")
    if not file then return nil end
    local content = file:read("*a")
    file:close()
    return content or ""
end

local function writeFile(path, content)
    local file = io.open(path, "w")
    if not file then return false end
    local ok = file:write(content)
    file:close()
    return ok and true or false
end

local function decodeData(content)
    if not content then return nil end
    local ok, decoded = pcall(json.decode, content)
    if ok and type(decoded) == "table" and type(decoded.campaigns) == "table" then return decoded end
    return nil
end

function Store.load()
    local started = os.clock()
    local content = readFile(Store.path)
    -- No main file = a fresh start, even with a copy next to it (deleting the file is how a player resets it).
    if not content then
        Store.data = emptyData()
        return
    end

    local decoded, bytes = decodeData(content), #content
    if not decoded then
        writeFile(Store.path .. ".bak", content)
        local copy = readFile(Store.copyPath)
        decoded = decodeData(copy)
        if decoded then
            bytes = #copy
            -- The main file is made whole now: the next save starts with the copy, the only good one left.
            local healed = writeFile(Store.path, copy)
            Store.loadNote = "Archivo de datos roto: se uso la copia" .. (healed and "" or " (no se pudo reparar el principal)")
        else
            if copy then writeFile(Store.copyPath .. ".bak", copy) end
            Store.loadNote = "Archivo de datos y copia rotos: guardados como .bak, se empieza de cero"
            Store.data = emptyData()
        end
        print("[GangRetaliation] " .. Store.loadNote)
    end
    if decoded then
        Store.data = decoded
        for key, campaign in pairs(Store.data.campaigns) do
            if type(campaign.nemeses) == "table" then
                for i = #campaign.nemeses, 1, -1 do
                    local record = campaign.nemeses[i].recordID
                    if type(record) == "string" and record:lower():find("jackie", 1, true) then
                        table.remove(campaign.nemeses, i)
                        Store.dirty = true
                    end
                end
            end
            if type(campaign.nemeses) ~= "table" or (#campaign.nemeses == 0 and #(campaign.homes or {}) == 0) then
                Store.data.campaigns[key] = nil
                Store.dirty = true
            end
        end
    end
    Store.loadMs, Store.loadBytes = (os.clock() - started) * 1000, bytes
end

-- Saving (2026-12-30). Turning ~670 Nemeses into text took 19-70 ms in one frame, so Store.step does it a slice per
-- frame and writes the finished text in one go. Every Nemesis is encoded whole, and any change on the way starts the
-- save over, so the file never mixes two moments.
local job = nil
local wanted = false    -- Store.save() was called: don't wait for saveDelay
local waited = 0
local otherText = {}    -- campaign key -> its text; only for campaigns not being played (they can't change)

local function inner(tbl)
    -- "key":value, without the braces, so every value is encoded exactly as it is inside a whole table
    local encoded = json.encode(tbl)
    return (encoded:gsub("^%s*{", "", 1):gsub("}%s*$", "", 1))
end

-- The list of small steps that builds the text. Each one returns its piece.
-- activeKey = nil: a save in one go, which neither uses nor keeps the stored texts.
local function newJob(activeKey)
    local j = { version = Store.version, steps = {}, at = 1, out = {}, ms = 0, frames = 0, peak = 0, restarts = 0 }
    local function step(fn) j.steps[#j.steps + 1] = fn end
    local function put(txt) step(function() return txt end) end

    put("{")
    for key, value in pairs(Store.data) do
        if key ~= "campaigns" then
            step(function() return inner({ [key] = value }) end)
            put(",")
        end
    end
    put('"campaigns":{')
    local first = true
    for key, campaign in pairs(Store.data.campaigns) do
        if not first then put(",") end
        first = false
        if activeKey and otherText[key] and key ~= activeKey then
            put(otherText[key])
        else
            local from
            step(function() from = #j.out + 1 return json.encode(tostring(key)) .. ":{" end)
            local comma = false
            for name, value in pairs(campaign) do
                if comma then put(",") end
                comma = true
                if name == "nemeses" and #value > 0 then
                    put('"nemeses":[')
                    for i, n in ipairs(value) do
                        if i > 1 then put(",") end
                        step(function() return json.encode(n) end)
                    end
                    put("]")
                else
                    step(function() return inner({ [name] = value }) end)
                end
            end
            step(function()
                if activeKey and key ~= activeKey then otherText[key] = table.concat(j.out, "", from) .. "}" end
                return "}"
            end)
        end
    end
    put("}}")
    return j
end

local function runJob(j, budgetMs)
    local started = os.clock()
    while j.at <= #j.steps do
        j.out[#j.out + 1] = j.steps[j.at]()
        j.at = j.at + 1
        if budgetMs and (os.clock() - started) * 1000 >= budgetMs then return false end
    end
    j.text = table.concat(j.out)
    return true
end

local function finish(j, writeMs)
    -- A change since the text was made keeps the store dirty: it gets its own save.
    if Store.version == j.version and not wanted then Store.dirty = false end
    if Store.onSaved then pcall(Store.onSaved, j, writeMs, #j.text) end
end

-- Everything at once, for quitting and for backups.
function Store.saveNow()
    if not Store.data then return false end
    job, wanted, waited = nil, false, 0
    local started = os.clock()
    local ok, j = pcall(function()
        local whole = newJob(nil)
        runJob(whole)
        return whole
    end)
    if not ok then
        print("[GangRetaliation] Error al serializar: " .. tostring(j))
        return false
    end
    j.ms = (os.clock() - started) * 1000
    j.frames, j.peak = 1, j.ms
    local wrote = os.clock()
    -- The main file is only touched once the copy is complete.
    if not writeFile(Store.copyPath, j.text) or not writeFile(Store.path, j.text) then
        print("[GangRetaliation] No se pudo escribir " .. Store.path)
        Store.dirty = true
        return false
    end
    finish(j, (os.clock() - wrote) * 1000)
    return true
end

-- Asks for a save as soon as possible; Store.step does it over the next frames.
function Store.save()
    if not Store.data then return false end
    wanted = true
    return true
end

function Store.pending()
    return dirty or wanted or job ~= nil
end

-- Every frame, menus included. activeId = the campaign being played (0 = none).
function Store.step(delta, activeId)
    local activeKey = tostring(activeId)
    otherText[activeKey] = nil
    if not Store.data then return end

    if not job then
        if not dirty and not wanted then return end
        waited = waited + delta
        if not wanted and waited < Store.saveDelay then return end
    end

    local started = os.clock()
    local ok, err = pcall(function()
        if job and not job.text and (job.version ~= Store.version or wanted) then
            local again = job.restarts + 1
            job = nil
            if again > Store.maxRestarts then
                Store.saveNow()
                return
            end
            wanted = false
            job = newJob(activeKey)
            job.restarts = again
        elseif not job then
            wanted, waited = false, 0
            job = newJob(activeKey)
        end

        if not job.text then
            runJob(job, Store.sliceMs)
        elseif not job.copied then
            if not writeFile(Store.copyPath, job.text) then error("no se pudo escribir " .. Store.copyPath, 0) end
            job.copied = (os.clock() - started) * 1000
        else
            if not writeFile(Store.path, job.text) then error("no se pudo escribir " .. Store.path, 0) end
            local done = job
            job = nil
            finish(done, done.copied + (os.clock() - started) * 1000)
            return
        end
        if job then
            local ms = (os.clock() - started) * 1000
            job.ms, job.frames, job.peak = job.ms + ms, job.frames + 1, math.max(job.peak, ms)
        end
    end)
    if not ok then
        print("[GangRetaliation] Error al guardar: " .. tostring(err))
        job, waited = nil, 0
        Store.dirty = true -- tried again after saveDelay
    end
end

-- One copy of the data file as it was before something is removed from it for good. An existing copy is kept.
-- False = there is no copy, so nothing may be removed.
function Store.backupOnce(suffix)
    local path = Store.path .. suffix
    local old = io.open(path, "r")
    if old then
        old:close()
        return true
    end
    if not Store.saveNow() then return false end
    local source = io.open(Store.path, "r")
    if not source then return false end
    local content = source:read("*a")
    source:close()
    local copy = io.open(path, "w")
    if not copy then return false end
    copy:write(content)
    copy:close()
    local check = io.open(path, "r")
    if not check then return false end
    local same = check:read("*a") == content
    check:close()
    return same
end

local EMPTY_CAMPAIGN = { nemeses = {} }

Store.sitesPath = "data/site_candidates.json"

function Store.loadSites()
    local file = io.open(Store.sitesPath, "r")
    if not file then return {} end
    local content = file:read("*a")
    file:close()
    local ok, decoded = pcall(json.decode, content)
    return (ok and type(decoded) == "table") and decoded or {}
end

function Store.saveSites(list)
    local file = io.open(Store.sitesPath, "w")
    if not file then return false end
    file:write(json.encode(list))
    file:close()
    return true
end

function Store.campaign(id)
    if not Store.data then Store.load() end
    return Store.data.campaigns[tostring(id)] or EMPTY_CAMPAIGN
end

function Store.ensureCampaign(id)
    if not Store.data then Store.load() end
    local key = tostring(id)
    local campaign = Store.data.campaigns[key]
    if not campaign then
        campaign = { created = os.time(), nemeses = {} }
        Store.data.campaigns[key] = campaign
        Store.dirty = true
    end
    return campaign
end

function Store.addNemesis(id, nemesis)
    local campaign = Store.ensureCampaign(id)
    campaign.nextId = (campaign.nextId or #campaign.nemeses) + 1
    nemesis.id = campaign.nextId
    table.insert(campaign.nemeses, nemesis)
    Store.dirty = true
    return nemesis
end

function Store.countAlive(id, gang)
    local count = 0
    for _, n in ipairs(Store.campaign(id).nemeses) do
        if n.gang == gang and n.status ~= "dead" then
            count = count + 1
        end
    end
    return count
end

function Store.clearCampaign(id)
    if not Store.data then return end
    Store.data.campaigns[tostring(id)] = nil
    Store.dirty = true
end

return Store
