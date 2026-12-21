local ADDON, ns = ...

local type, pairs, next, tonumber, pcall, setmetatable, rawget = type, pairs, next, tonumber, pcall, setmetatable, rawget
local floor, sort, insert = math.floor, table.sort, table.insert
local find, sub, match, gmatch = string.find, string.sub, string.match, string.gmatch
local GetTime = GetTime

local Core = ns.Core
local Rules = ns.Rules

local Catalog = {}
ns.Catalog = Catalog

Catalog.maxLevel = 60
Catalog.cacheLimit = 4000

local JOB = "catalog"

ns.ReferenceBiS = nil
local SOURCED, NO_FACTS = 1, 2
local KEY = 4194304

local INV_LOC = {
    [1] = "INVTYPE_HEAD", [2] = "INVTYPE_NECK", [3] = "INVTYPE_SHOULDER", [4] = "INVTYPE_BODY",
    [5] = "INVTYPE_CHEST", [6] = "INVTYPE_WAIST", [7] = "INVTYPE_LEGS", [8] = "INVTYPE_FEET",
    [9] = "INVTYPE_WRIST", [10] = "INVTYPE_HAND", [11] = "INVTYPE_FINGER", [12] = "INVTYPE_TRINKET",
    [13] = "INVTYPE_WEAPON", [14] = "INVTYPE_SHIELD", [15] = "INVTYPE_RANGED", [16] = "INVTYPE_CLOAK",
    [17] = "INVTYPE_2HWEAPON", [18] = "INVTYPE_BAG", [19] = "INVTYPE_TABARD", [20] = "INVTYPE_ROBE",
    [21] = "INVTYPE_WEAPONMAINHAND", [22] = "INVTYPE_WEAPONOFFHAND", [23] = "INVTYPE_HOLDABLE",
    [24] = "INVTYPE_AMMO", [25] = "INVTYPE_THROWN", [26] = "INVTYPE_RANGEDRIGHT", [27] = "INVTYPE_QUIVER",
    [28] = "INVTYPE_RELIC",
}

local NEEDS_KIND = {
    INVTYPE_HEAD = true, INVTYPE_SHOULDER = true, INVTYPE_CHEST = true, INVTYPE_ROBE = true, INVTYPE_WAIST = true,
    INVTYPE_LEGS = true, INVTYPE_FEET = true, INVTYPE_WRIST = true, INVTYPE_HAND = true,
    INVTYPE_WEAPON = true, INVTYPE_2HWEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true,
    INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true, INVTYPE_RELIC = true,
}

local function record(id)
    local facts = ns.GearFacts
    if type(facts) ~= "table" or type(facts.pages) ~= "table" or type(id) ~= "number" then return nil end
    local page = facts.pages[floor(id / (tonumber(facts.span) or 500))]
    if type(page) ~= "string" then return nil end
    local from, to = find(page, ";" .. id .. ":", 1, true)
    if not from then return nil end
    local stop = find(page, ";", to + 1, true)
    if not stop then return nil end
    return sub(page, to + 1, stop - 1)
end

local letters = {}
local function parse(text)
    local req, ilvl, quality, inv, more = match(text, "^(%d+),(%d+),(%d+),(%d+)(.*)$")
    if not req then return nil end
    for letter in pairs(letters) do letters[letter] = nil end
    for letter, number in gmatch(more, ",(%l)(%d+)") do letters[letter] = tonumber(number) end
    return tonumber(req), tonumber(ilvl), tonumber(quality), tonumber(inv)
end

function Catalog.Facts(id)
    local text = record(id)
    if not text then return nil end
    local req, ilvl, quality, inv = parse(text)
    if not req then return nil end
    local f = letters
    local partial = f.g == 1
    local none = (not partial) and 0 or nil
    return req, ilvl, quality, inv, f.c or none, f.s or 0, f.u or none, f.d or none, partial, f.x == 1
end

local function instantOf(id)
    local api = C_Item
    local instant = api and api.GetItemInfoInstant
    if type(instant) ~= "function" then return nil end
    local ok, _, _, _, loc, icon, classID, subID = pcall(instant, id)
    if not ok then return nil end
    loc = Core.Str(loc)
    if not loc then return nil end
    return loc, Core.Num(icon), Core.Num(classID), Core.Num(subID)
end

local state = "idle"
local info = {}
local lists = {}
local reqById = {}
local counts
local done, planned, failures = 0, 0, 0
local late = {}

local entries, slots, cursor, ringSize = {}, {}, 0, nil

local ENTRY = {}
ENTRY.__index = function(entry, key)
    if key == "src" then
        local sources = ns.Sources
        if sources then return (sources.Of(entry.id)) end
    elseif key == "new" then
        local sources = ns.Sources
        return sources ~= nil and sources.Unknown(entry.id)
    end
    return nil
end

local function forgetEntries()
    entries, slots, cursor = {}, {}, 0
end

local function fillKind(entry)
    local loc, icon, classID, subID = instantOf(entry.id)
    if not loc then return false end
    entry.icon, entry.classID, entry.subID = icon, classID, subID
    return true
end

local function make(id, flag)
    local entry = setmetatable({ id = id }, ENTRY)
    local loc
    local text = record(id)
    if text then
        local req, ilvl, quality, inv = parse(text)
        local f = letters
        if not req or f.x == 1 or req > Catalog.maxLevel then return nil end
        loc = INV_LOC[inv]
        local partial = f.g == 1
        local none = (not partial) and 0 or nil
        entry.req, entry.ilvl, entry.quality = req, ilvl, quality
        entry.setID = f.s or 0
        entry.classMask, entry.raceMask = f.c or none, f.a or none
        entry.unique, entry.speed = f.u or none, f.d or none
        entry.family, entry.faction, entry.standing = f.f, f.r, f.t
        entry.skillLine, entry.skillLevel, entry.rank = f.k, f.l, f.p
        if f.e == 1 then entry.uniqueEquipped = true end
        if partial then entry.partial = true end
        fillKind(entry)
    else
        local icon, classID, subID
        loc, icon, classID, subID = instantOf(id)
        if not loc then return nil end
        entry.icon, entry.classID, entry.subID = icon, classID, subID
        entry.noFacts = true
    end
    local groups = loc and Rules.GroupsOf(loc)
    if not groups then return nil end
    entry.loc, entry.group = loc, groups[1].key
    if #groups > 1 then
        local keys = {}
        for i = 1, #groups do keys[i] = groups[i].key end
        entry.groups = keys
    end
    if flag then entry.sourced = flag % 2 == 1 end
    return entry
end

function Catalog.Has(id) return info[id] ~= nil end

function Catalog.GroupOf(id)
    local flag = info[id]
    local group = flag and Rules.groups[floor(flag / 4)]
    return group and group.key or nil
end

function Catalog.Get(id)
    local limit = floor(tonumber(Catalog.cacheLimit) or 0)
    if limit ~= ringSize then
        forgetEntries()
        ringSize = limit
    end
    local entry = entries[id]
    if entry then return entry end
    local flag = info[id]
    if not flag and (state == "ready" or type(id) ~= "number") then return nil end
    entry = make(id, flag)
    if not entry then return nil end
    if limit >= 1 then
        cursor = cursor % limit + 1
        local old = slots[cursor]
        if old ~= nil and old ~= id then entries[old] = nil end
        slots[cursor] = id
        entries[id] = entry
    end
    return entry
end

function Catalog.Usable(entry, class, level)
    if type(entry) ~= "table" then return false, "class" end
    class = class or ns.viewClass or ns.player.class
    level = tonumber(level) or ns.player.level or 1
    local number = Rules.classNumber[class]
    if not number then return false, "class" end
    local mask = entry.classMask
    if mask and mask ~= 0 and floor(mask / 2 ^ (number - 1)) % 2 == 0 then return false, "class" end
    local races, race = entry.raceMask, ns.player.raceID
    if races and races ~= 0 and race and floor(races / 2 ^ (race - 1)) % 2 == 0 then return false, "race" end

    local rank = entry.rank
    if rank and rank > 0 and rank > (ns.player.rank or 0) and not (ns.db and ns.db.rankOffers == true) then
        local sources = ns.Sources
        if not (sources and rawget(entry, "id") and sources.Owned(entry.id)) then return false, "rank" end
    end
    local loc = entry.loc
    if entry.classID == nil and NEEDS_KIND[loc] then

        if not (rawget(entry, "id") and fillKind(entry)) or entry.classID == nil then
            if entry.req and entry.req > level then return false, "req" end
            return nil, "unknown"
        end
    end
    local ok, reason = Rules.Wearable(class, level, loc, entry.classID, entry.subID)
    if not ok then return false, reason end
    if entry.req and entry.req > level then return false, "req" end
    return true
end

function Catalog.Candidate(id, level)
    if not info[id] then return false end
    local sources = ns.Sources
    return sources ~= nil and sources.ItemAllowed(nil, id, level)
end

local function reqOf(id)
    local text = record(id)
    return text and tonumber(match(text, "^(%d+)")) or 0
end

function Catalog.ReqOf(id)
    local req = reqById[id]
    if req ~= nil then return req end
    return reqOf(id)
end

local function build(job)
    local sources = ns.Sources
    local frames, seen, began = 1, GetTime(), GetTime()
    local function rest(seconds)
        job:Pause(seconds)
        local now = GetTime()
        if now ~= seen then
            seen = now
            frames = frames + 1
        end
    end
    local stepCount = 0
    local function restStep()
        stepCount = stepCount + 1
        if stepCount % 16 == 0 then rest() end
    end

    local facts = ns.GearFacts
    local pages = type(facts) == "table" and type(facts.pages) == "table" and facts.pages or nil
    local groups = Rules.groups
    done, planned = 0, 3 + #groups
    for _ in pairs(pages or {}) do planned = planned + 1 end

    while sources and not sources.Ready() do
        sources.Prepare()
        rest(0)
    end
    local tables = sources and sources.Tables() or {}
    planned = planned + #tables

    local found, foundReq, keys = {}, {}, {}
    local passed = {}
    local skipped = { unused = 0, level = 0, slot = 0, notGear = 0, unknown = 0, range = 0 }
    local total, sourced, noFacts = 0, 0, 0
    for g = 1, #groups do keys[g] = {} end

    local function place(id, loc, req, flags)
        local of = loc and Rules.GroupsOf(loc)
        if not of then
            skipped.slot = skipped.slot + 1
        elseif id < 1 or id >= KEY then
            skipped.range = skipped.range + 1
        else
            found[id] = of[1].index * 4 + flags
            foundReq[id] = req
            for i = 1, #of do
                local list = keys[of[i].index]
                list[#list + 1] = req * KEY + id
            end
            total = total + 1
            return true
        end
        passed[id] = true
        return false
    end

    local function look(id, flags)
        local loc = instantOf(id)
        if not loc then
            skipped.unknown = skipped.unknown + 1
            passed[id] = true
        elseif not Rules.equipLocs[loc] then
            skipped.notGear = skipped.notGear + 1
            passed[id] = true
        elseif place(id, loc, 0, flags + NO_FACTS) then
            noFacts = noFacts + 1
            if flags % 2 == 1 then sourced = sourced + 1 end
        end
    end

    local maxLevel = Catalog.maxLevel
    for _, page in pairs(pages or {}) do
        if type(page) == "string" then
            for idText, reqText, invText, more in gmatch(page, "(%d+):(%d+),%d+,%d+,(%d+)([^;]*);") do
                local id, req = tonumber(idText), tonumber(reqText)
                if find(more, ",x1,", 1, true) or sub(more, -3) == ",x1" then
                    skipped.unused = skipped.unused + 1
                    passed[id] = true
                elseif req > maxLevel then
                    skipped.level = skipped.level + 1
                    passed[id] = true
                else
                    place(id, INV_LOC[tonumber(invText)], req, 0)
                end
                restStep()
            end
        end
        done = done + 1
    end

    for t = 1, #tables do
        for id in pairs(tables[t]) do
            if type(id) == "number" then
                local flag = found[id]
                if flag then
                    if flag % 2 == 0 then
                        found[id] = flag + SOURCED
                        sourced = sourced + 1
                    end
                elseif not passed[id] then
                    look(id, SOURCED)
                end
            end
            restStep()
        end
        done = done + 1
    end

    local function lookAll(list)
        for i = 1, type(list) == "table" and #list or 0 do
            local id = list[i]
            if type(id) == "number" and not found[id] and not passed[id] then look(id, 0) end
            restStep()
        end
    end
    lookAll(ns.ItemSources and ns.ItemSources.items)
    lookAll(ns.ReferenceGearItems)
    done = done + 1
    local learned = ns.db and ns.db.learned
    if type(learned) == "table" then

        local ids = {}
        for _, byItem in pairs(learned) do
            if type(byItem) == "table" then
                for id in pairs(byItem) do ids[#ids + 1] = id end
            end
        end
        lookAll(ids)
    end

    for id in pairs(late) do
        late[id] = nil
        if not found[id] and not passed[id] then
            local req, _, _, inv, _, _, _, _, _, unused = Catalog.Facts(id)
            if not req then
                look(id, 0)
            elseif not unused and req <= maxLevel then
                place(id, INV_LOC[inv], req, 0)
            end
        end
    end
    done = done + 1

    local made, perGroup = {}, {}
    for g = 1, #groups do
        if g > 1 then rest() end
        local list = keys[g]
        sort(list)
        for i = 1, #list do list[i] = list[i] % KEY end
        made[groups[g].key], perGroup[groups[g].key] = list, #list
        done = done + 1
        rest()
    end

    info, lists, reqById = found, made, foundReq
    forgetEntries()
    counts = { total = total, sourced = sourced, unsourced = total - sourced, noFacts = noFacts, groups = perGroup,
        skipped = skipped, frames = frames, seconds = GetTime() - began }
    state = total > 0 and "ready" or "empty"
    done = planned
    Core.Tell("catalog")
end

local function start()
    state, done, planned = "building", 0, 0
    Core.Job(JOB, build)
    return state
end

function Catalog.State() return state, done, planned end

function Catalog.Ensure()
    if state ~= "idle" then return state end
    if failures >= 2 then
        state = "empty"
        return state
    end
    return start()
end

function Catalog.Rebuild()
    failures = 0
    return start()
end

function Catalog.Ids(groupKey) return lists[groupKey] end

function Catalog.Counts() return counts end

function Catalog.Add(id)
    if type(id) ~= "number" or info[id] or id < 1 or id >= KEY then return false end
    if state == "building" then
        late[id] = true
        return false
    end
    if state ~= "ready" and state ~= "empty" then return false end
    local loc, flags, req
    local reqFact, _, _, inv, _, _, _, _, _, unused = Catalog.Facts(id)
    if reqFact then
        if unused or reqFact > Catalog.maxLevel then return false end
        loc, flags, req = INV_LOC[inv], 0, reqFact
    else
        loc, flags, req = instantOf(id), NO_FACTS, 0
    end
    local of = loc and Rules.GroupsOf(loc)
    if not of then return false end
    info[id] = of[1].index * 4 + flags
    reqById[id] = req
    for i = 1, #of do
        local key = of[i].key
        local list = lists[key]
        if not list then
            list = {}
            lists[key] = list
        end

        local lo, hi = 1, #list
        while lo <= hi do
            local mid = floor((lo + hi) / 2)
            local other = list[mid]
            local otherReq = Catalog.ReqOf(other)
            if otherReq < req or (otherReq == req and other < id) then lo = mid + 1 else hi = mid - 1 end
        end
        insert(list, lo, id)
        if counts then counts.groups[key] = (counts.groups[key] or 0) + 1 end
    end
    if counts then
        counts.total, counts.unsourced = counts.total + 1, counts.unsourced + 1
        if flags == NO_FACTS then counts.noFacts = counts.noFacts + 1 end
    end
    entries[id] = nil
    state = "ready"
    Core.Tell("catalog", id)
    return true
end

Core.Ready(function()
    Rules = ns.Rules
    Core.Listen("job-failed", function(_, key)
        if key ~= JOB then return end
        failures = failures + 1
        state = next(lists) ~= nil and "ready" or "idle"
    end)

    Core.Listen("item", function(_, id)
        if id ~= nil then entries[id] = nil end
    end)
end)
