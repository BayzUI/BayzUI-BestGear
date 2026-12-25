local ADDON, ns = ...

local type, pairs, select, tostring, tonumber = type, pairs, select, tostring, tonumber
local pcall, xpcall, setmetatable, tremove = pcall, xpcall, setmetatable, table.remove
local min = math.min
local create, resume, yield, status, current = coroutine.create, coroutine.resume, coroutine.yield,
    coroutine.status, coroutine.running
local GetTime, clock = GetTime, debugprofilestop

local Core = {}
ns.Core = Core
_G.BayzUI_BestGear = ns

Core.budget = { normal = 2.5, combat = 1, front = 14, frontShare = 0.35, frontMost = 18 }

local function isSecret(v)
    return type(issecretvalue) == "function" and issecretvalue(v) == true
end

function Core.Secret(v) return isSecret(v) end

function Core.Num(v)
    if isSecret(v) or type(v) ~= "number" then return nil end
    return v
end

function Core.Str(v)
    if isSecret(v) or type(v) ~= "string" then return nil end
    return v
end

function Core.InCombat()
    return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

function Core.Now() return GetTime() end

function Core.ServerTime()
    if type(GetServerTime) == "function" then
        local now = GetServerTime()
        if Core.Num(now) then return now end
    end
    return time()
end

local function report(message)
    local handler = type(geterrorhandler) == "function" and geterrorhandler() or nil
    if type(handler) == "function" then pcall(handler, message) end
    return message
end

local argsPass = select(2, xpcall(function(v) return v end, report, true)) == true

local function reported(ok, ...)
    if not ok then report((...)) end
    return ok, ...
end

local function call(fn, ...)
    if argsPass then return xpcall(fn, report, ...) end
    return reported(pcall(fn, ...))
end

function Core.Call(fn, ...) return call(fn, ...) end

local function newList() return { n = 0, count = 0, walks = 0, holes = 0 } end

local function add(list, fn)
    for i = 1, list.n do
        if list[i] == fn then return false end
    end
    local n = list.n + 1
    list.n, list[n] = n, fn
    list.count = list.count + 1
    return true
end

local function drop(list, fn)
    for i = 1, list.n do
        if list[i] == fn then
            list.count = list.count - 1
            if list.walks > 0 then
                list[i] = false
                list.holes = list.holes + 1
            else
                tremove(list, i)
                list.n = list.n - 1
            end
            return true
        end
    end
    return false
end

local function walk(list, ...)
    local last = list.n
    list.walks = list.walks + 1
    for i = 1, last do
        local fn = list[i]
        if fn then call(fn, ...) end
    end
    list.walks = list.walks - 1
    if list.walks == 0 and list.holes > 0 then
        local n = 0
        for i = 1, list.n do
            local fn = list[i]
            list[i] = nil
            if fn then
                n = n + 1
                list[n] = fn
            end
        end
        list.n, list.holes = n, 0
    end
end

local frame = CreateFrame("Frame")
frame:Hide()

local handlers = {}

local function forget(event, list)
    if list.count == 0 and list.walks == 0 and handlers[event] == list then
        handlers[event] = nil
        pcall(frame.UnregisterEvent, frame, event)
    end
end

frame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    walk(list, event, ...)
    forget(event, list)
end)

function Core.On(event, fn)
    if type(event) ~= "string" or type(fn) ~= "function" then return false end
    local list = handlers[event]
    if not list then
        local ok, registered = pcall(frame.RegisterEvent, frame, event)
        if not ok then return false end
        if registered == false and not frame:IsEventRegistered(event) then return false end
        list = newList()
        handlers[event] = list
    end
    add(list, fn)
    return true
end

function Core.Off(event, fn)
    local list = handlers[event]
    if not list then return false end
    local dropped = drop(list, fn)
    forget(event, list)
    return dropped
end

local topics = {}

function Core.Listen(topic, fn)
    if topic == nil or type(fn) ~= "function" then return false end
    local list = topics[topic]
    if not list then
        list = newList()
        topics[topic] = list
    end
    return add(list, fn)
end

function Core.Unlisten(topic, fn)
    local list = topics[topic]
    return list ~= nil and drop(list, fn)
end

function Core.Tell(topic, ...)
    local list = topics[topic]
    if list and list.count > 0 then walk(list, topic, ...) end
end

local deferred, deferredByKey, waiting = {}, {}, 0
local due, spare = {}, {}
local jobs, jobByKey = {}, {}
local turn = {}
local running
local driving = false
local frameMs = 0
local step

local function hasWork(inCombat)
    if waiting > 0 then return true end
    for i = 1, #jobs do
        if not inCombat or jobs[i].combat == "slow" then return true end
    end
    return false
end

local function drive(inCombat)
    if inCombat == nil then inCombat = Core.InCombat() end
    local work = hasWork(inCombat)
    if work and not driving then
        driving = true
        frameMs = 0
        frame:SetScript("OnUpdate", step)
        frame:Show()
    elseif driving and not work then
        driving = false
        frame:SetScript("OnUpdate", nil)
        frame:Hide()
    end
end

function Core.Defer(key, fn, delay)
    if key == nil or type(fn) ~= "function" then return false end
    local at = GetTime()
    if type(delay) == "number" and delay > 0 then at = at + delay end
    local entry = deferredByKey[key]
    if entry then
        entry.fn = fn
        if at < entry.at then entry.at = at end
    else
        entry = tremove(spare) or {}
        entry.key, entry.fn, entry.at = key, fn, at
        deferredByKey[key] = entry
        deferred[#deferred + 1] = entry
        waiting = waiting + 1
    end
    drive()
    return true
end

function Core.Later(seconds, fn)
    if type(fn) ~= "function" then return false end
    local timer = rawget(_G, "C_Timer")
    local after = type(timer) == "table" and timer.After
    if type(after) == "function" and pcall(after, tonumber(seconds) or 0, function() Core.Call(fn) end) then
        return true
    end
    return Core.Defer(fn, fn, tonumber(seconds))
end

local function release(entry)
    entry.key, entry.fn, entry.at = nil, nil, nil
    spare[#spare + 1] = entry
end

local function runDeferred(now)

    local found, kept = 0, 0
    for i = 1, #deferred do
        local entry = deferred[i]
        deferred[i] = nil
        if not entry.fn then
            release(entry)
        elseif entry.at <= now then
            found = found + 1
            due[found] = entry
        else
            kept = kept + 1
            deferred[kept] = entry
        end
    end
    for i = 1, found do
        local entry = due[i]
        due[i] = nil
        local fn = entry.fn
        if fn then
            if deferredByKey[entry.key] == entry then deferredByKey[entry.key] = nil end
            waiting = waiting - 1
            release(entry)
            call(fn)
        else
            release(entry)
        end
    end
end

local Job = {}
Job.__index = Job

function Job:Pause(seconds)
    if running ~= self or current() ~= self.co then return end
    if not self.alive then
        yield()
        return
    end
    if seconds then
        self.wake = GetTime() + (tonumber(seconds) or 0)
        yield()
    elseif clock() >= self.deadline then
        yield()
    end
end

local function retire(job)
    if not job.alive then return false end
    job.alive = false
    for i = 1, #jobs do
        if jobs[i] == job then
            tremove(jobs, i)
            break
        end
    end
    if jobByKey[job.key] == job then jobByKey[job.key] = nil end
    return true
end

local fronts, frontKeys = 0, {}
local spentBy, jobFrames = {}, 0

function Core.Front(key, on)
    if key == nil then return fronts end
    on = on and true or false
    if (frontKeys[key] == true) ~= on then
        frontKeys[key] = on or nil
        fronts = fronts + (on and 1 or -1)
    end
    return fronts
end

function Core.Spent() return spentBy, jobFrames end

local function runJobs(now, inCombat, frameBegan)
    local count = #jobs
    jobFrames = jobFrames + 1
    for i = 1, count do turn[i] = jobs[i] end
    local budget = Core.budget
    local share = budget.normal
    if inCombat then
        share = budget.combat
    elseif fronts > 0 then
        share = budget.front
        local wide = min(frameMs * (budget.frontShare or 0), budget.frontMost or share)
        if wide > share then share = wide end
    end
    local began = frameBegan or clock()
    local deadline = began + share
    if not inCombat and fronts == 0 and clock() >= deadline then
        for i = 1, count do turn[i] = nil end
        return
    end

    local others = false
    for i = 1, count do
        local job = turn[i]
        if not job.low and job.alive and (not inCombat or job.combat == "slow") and (not job.wake or job.wake <= now) then
            others = true
            break
        end
    end
    local spent = false
    for i = 1, count do
        local job = turn[i]
        turn[i] = nil
        if not spent and job.alive and (not inCombat or job.combat == "slow")
            and (not job.wake or job.wake <= now) and not (others and job.low) then
            job.wake, job.deadline = nil, deadline
            running = job
            local ok, message = resume(job.co, job)
            running = nil
            local ended = clock()
            local name = tostring(job.key)
            spentBy[name] = (spentBy[name] or 0) + (ended - began)
            began = ended
            if not ok then
                retire(job)
                message = tostring(message)
                local trace = type(debugstack) == "function" and select(2, pcall(debugstack, job.co)) or nil
                report(type(trace) == "string" and (message .. "\n" .. trace) or message)
                Core.Tell("job-failed", job.key, message)
            elseif status(job.co) == "dead" then
                retire(job)
            end
            if ended >= deadline then
                spent = true

                if job.alive and not job.wake and #jobs > 1 then
                    for at = 1, #jobs do
                        if jobs[at] == job then
                            tremove(jobs, at)
                            jobs[#jobs + 1] = job
                            break
                        end
                    end
                end
            end
        end
    end
end

step = function(_, elapsed)
    local now = GetTime()
    local frameBegan = clock()
    if type(elapsed) == "number" and elapsed > 0 and elapsed < 1 then
        local ms = elapsed * 1000
        frameMs = frameMs > 0 and (frameMs + (ms - frameMs) * 0.2) or ms
    end
    if waiting > 0 or #deferred > 0 then runDeferred(now) end
    if #jobs > 0 then runJobs(now, Core.InCombat(), frameBegan) end
    drive()
end

function Core.Job(key, fn, opts)
    if key == nil or type(fn) ~= "function" then return nil end
    local old = jobByKey[key]
    if old then retire(old) end
    local job = setmetatable({
        key = key, co = create(fn), alive = true,
        combat = (type(opts) == "table" and opts.combat == "slow") and "slow" or "pause",
        low = (type(opts) == "table" and opts.low == true) or nil,
    }, Job)
    jobByKey[key] = job
    jobs[#jobs + 1] = job
    drive()
    return job
end

function Core.Cancel(key)
    local stopped = false
    local job = jobByKey[key]
    if job then stopped = retire(job) end
    local entry = deferredByKey[key]
    if entry then
        deferredByKey[key] = nil
        entry.fn = nil
        waiting = waiting - 1
        stopped = true
    end
    if stopped then drive() end
    return stopped
end

function Core.Busy(key)
    if jobByKey[key] then return true, "job" end
    if deferredByKey[key] then return true, "defer" end
    return false
end

function Core.Pending() return waiting, #jobs end

local DEFAULTS = {

    currencyOffers = true, reputationOffers = true, rankOffers = false, dungeonSources = true, raidSources = true,
    crafting = true, quests = true, auction = true, unknownItems = false, sourcedOnly = false,
    minChance = 1,

    qual = { [2] = true, [3] = true, [4] = true },
    armorMaterials = {}, perSlot = 3, upgradeOnly = true, mobCut = true, classFilter = true,
    range = {}, collapsed = {},

    itemTooltip = true, showEquipCompare = true, iconShown = true, learn = true, learnNotify = true,
    scan = {},

    allModules = false, spec = {},

    realmNames = {},
}

local function fill(db, values)
    for key, value in pairs(values) do
        local have = db[key]
        if type(value) == "table" then
            if type(have) ~= "table" then
                local copy = {}
                for k, v in pairs(value) do copy[k] = v end
                db[key] = copy
            end
        elseif have == nil then
            db[key] = value
        end
    end
end

-- First install only: accounts that already have saved settings keep theirs (db.firstLayout marks the new ones).
local FIRST = {
    point = { "TOP", "TOP", -131, -63 },
    searchPoint = { "CENTER", "CENTER", 155, -63 },
}
function Core.FirstPlace(db, key)
    local p = db.firstLayout and FIRST[key]
    db[key] = p and { p[1], p[2], p[3], p[4] } or nil
end

local function openSaved()
    local db = _G.BayzUI_BestGearDB
    if type(db) ~= "table" then
        db = { firstLayout = 1 }
        Core.FirstPlace(db, "point")
        Core.FirstPlace(db, "searchPoint")
        _G.BayzUI_BestGearDB = db
    end
    fill(db, DEFAULTS)

    local rows = db.perSlot
    if type(rows) ~= "number" or rows < 2 then db.perSlot = 2 elseif rows > 10 then db.perSlot = 10 end
    if type(db.minChance) ~= "number" then db.minChance = DEFAULTS.minChance end
    ns.db = db
end

function Core.Defaults(values)
    if type(values) ~= "table" then return end
    for key, value in pairs(values) do
        if DEFAULTS[key] == nil then DEFAULTS[key] = value end
    end
    if ns.db then fill(ns.db, values) end
end

local player = {}
ns.player = player

local function text(v)
    v = Core.Str(v)
    if v == "" then return nil end
    return v
end

local function homeRealm(guid)
    local db = ns.db
    local server = guid and guid:match("^Player%-(%d+)%-") or nil
    local live = text(GetRealmName())
    if live then
        if server and db then db.realmNames[server] = live end
        return live, live
    end
    local seen = server and db and text(db.realmNames[server])
    if seen then return seen, nil end
    local short
    if type(GetNormalizedRealmName) == "function" then short = text(GetNormalizedRealmName()) end
    return short or "", nil
end

local function adoptRows(name, key)
    local rows = ns.db and ns.db.range
    local bare = name .. "-"
    if type(rows) ~= "table" or key == bare or rows[key] ~= nil or type(rows[bare]) ~= "table" then return end
    local copy = {}
    for k, v in pairs(rows[bare]) do copy[k] = v end
    rows[key] = copy
end

local function readPlayer(level)
    local name, second = UnitName("player")
    name, second = text(name), text(second)
    local _, class = UnitClass("player")
    local _, race, raceID = UnitRace("player")
    local faction = UnitFactionGroup("player")
    local guid = text(UnitGUID("player"))
    local realm, live = homeRealm(guid)

    player.guid = guid or player.guid
    player.class = text(class) or player.class
    player.race, player.raceID = text(race) or player.race, Core.Num(raceID) or player.raceID
    player.faction = text(faction) or player.faction
    if name then

        local short
        if type(GetNormalizedRealmName) == "function" then short = text(GetNormalizedRealmName()) end
        if second and (second == realm or second == live or second == short) then second = nil end
        player.name, player.surname = name, second
        player.display = second and (name .. " " .. second) or name
        player.realm = realm
        player.key = name .. "-" .. realm
        adoptRows(name, player.key)
    end

    local rank = 0
    local readRank = rawget(_G, "UnitPVPRank")
    if type(readRank) == "function" then
        local ok, value = pcall(readRank, "player")
        rank = ok and Core.Num(value) or 0
    end
    if rank ~= player.rank then
        local known = player.rank
        player.rank = rank
        if known ~= nil then Core.Tell("filters", "rank") end
    end

    level = Core.Num(level) or Core.Num(UnitLevel("player"))
    if level and level > 0 and level ~= player.level then
        local known = player.level
        player.level = level
        if known then Core.Tell("level", level) end
    end
end

local ready, loggedIn, readyList = false, false, {}

local function becomeReady()
    if ready or not ns.db or not loggedIn then return end
    ready = true
    local i = 1
    while readyList[i] do
        local fn = readyList[i]
        readyList[i] = nil
        i = i + 1
        call(fn)
    end
end

function Core.Ready(fn)
    if type(fn) ~= "function" then return end
    if ready then
        call(fn)
    else
        readyList[#readyList + 1] = fn
    end
end

local function onAddonLoaded(_, name)
    if name ~= ADDON then return end
    Core.Off("ADDON_LOADED", onAddonLoaded)
    openSaved()

    if type(IsLoggedIn) == "function" and IsLoggedIn() then
        loggedIn = true
        readPlayer()
    end
    becomeReady()
end

Core.On("ADDON_LOADED", onAddonLoaded)

Core.On("PLAYER_LOGIN", function()
    loggedIn = true
    readPlayer()
    becomeReady()
end)

Core.On("PLAYER_LEVEL_UP", function(_, level)
    readPlayer(level)
end)

Core.On("PLAYER_PVP_RANK_CHANGED", function(_, unit)
    unit = Core.Str(unit)
    if ready and (unit == nil or unit == "player") then readPlayer() end
end)

Core.On("PLAYER_REGEN_ENABLED", function()
    drive(false)
end)
