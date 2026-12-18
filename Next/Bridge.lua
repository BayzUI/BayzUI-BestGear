local ADDON, ns = ...

local type, pairs, tonumber, rawget, setmetatable, getmetatable = type, pairs, tonumber, rawget, setmetatable, getmetatable
local floor, abs, sort, concat, format = math.floor, math.abs, table.sort, table.concat, string.format
local match = string.match

local Core = ns.Core

local Bridge = {}
ns.Bridge = Bridge

Bridge.RANKED = 6

local MAIN_WINDOW = "BayzUIBestGearFrame"
local MAP_ADDON, MAP_SLASH = "BayzUI-MapFinder", "BAYZUIMAPFINDER"
local INDEX_STATE = { idle = "idle", building = "running", ready = "done", empty = "empty" }

local function mainFrame()
    local all = ns.Widgets and ns.Widgets.windows
    local win = type(all) == "table" and all[MAIN_WINDOW] or nil
    if type(win) == "table" and win.frame then return win.frame end
    local frame = rawget(_G, MAIN_WINDOW)
    return type(frame) == "table" and frame or nil
end

local LIVE = {
    indexState = function()
        local catalog = ns.Catalog
        return catalog and INDEX_STATE[catalog.State()] or "idle"
    end,
    frame = mainFrame,
}

do
    local meta = getmetatable(ns)
    if type(meta) ~= "table" then meta = {} end
    local before = meta.__index
    meta.__index = function(t, key)
        local read = LIVE[key]
        if read then return read() end
        if type(before) == "function" then return before(t, key) end
        if type(before) == "table" then return before[key] end
        return nil
    end
    setmetatable(ns, meta)
end

function ns:GetSpecList()
    local out = {}
    local class = ns.viewClass or ns.player.class
    local rules = ns.Rules
    local list = class and rules and rules.specs[class] or nil
    for i = 1, list and #list or 0 do
        local spec = list[i]
        out[i] = { index = i, key = spec.key, name = ns.T(spec.ko, spec.en), nameKo = spec.ko, role = spec.role }
    end
    return out
end

local GROUPS = {}
ns.GROUPS = GROUPS

local function nameGroups()
    local rules = ns.Rules
    for i = 1, rules and #rules.groups or 0 do
        local group = rules.groups[i]
        local entry = GROUPS[i]
        if not entry then
            entry = { key = group.key }
            GROUPS[i] = entry
        end
        entry.label = ns.T(group.ko, group.en)
    end
end

local held = {}

local function candidate(row, weights)
    local option = row.option
    local old = type(option) == "table" and type(option.old) == "table" and option.old[1] or nil
    return {
        id = row.id, link = row.link, name = row.name, req = row.req or 0,
        upgrade = row.upgrade == true, worn = row.worn == true, relic = row.relic,
        rec = ns.Catalog.Get(row.id) or { id = row.id },
        score = row.score or 0, baseScore = row.prior or 0, baseLink = old and old.link or nil,
        compareNote = type(option) == "table" and option.note or nil,
        weights = weights, rank = row.rank, bis = row.bis,
    }
end

local function byRank(a, b) return a.rank < b.rank end

local function legacy(spec, groupKey, ranked)
    local Ranking, db = ns.Ranking, ns.db
    local key = spec .. (ranked and ":r:" or ":v:") .. groupKey
    local keep = held[key]
    if not keep then
        keep = { list = {} }
        held[key] = keep
    end
    if not (Ranking and db) or ns.viewClass then
        if keep.rows ~= nil or #keep.list > 0 then keep.rows, keep.list = nil, {} end
        return keep.list
    end
    local rows, state = Ranking.Get(spec, groupKey)

    if state.stale then rows = nil end
    if keep.rows == rows and keep.rev == state.rev and keep.complete == state.complete
        and keep.perSlot == db.perSlot and keep.upgradeOnly == db.upgradeOnly then
        return keep.list
    end
    local list = {}
    if rows then
        local class = ns.player.class
        local profile = class and ns.Score.Profile(class, spec, ns.player.level) or nil
        local weights = profile and profile.weights or nil
        if ranked then
            if state.complete then
                for i = 1, #rows do
                    local row = rows[i]
                    if row.rank and row.rank <= Bridge.RANKED then list[#list + 1] = candidate(row, weights) end
                end
                sort(list, byRank)
            end
        else
            local most = tonumber(db.perSlot) or 3
            for i = 1, #rows do
                local row = rows[i]
                if not row.blocked and not row.future
                    and (not db.upgradeOnly or row.upgrade or row.worn or row.bis == 2) then
                    list[#list + 1] = candidate(row, weights)
                    if #list >= most then break end
                end
            end
        end
    end
    keep.rows, keep.rev, keep.complete = rows, state.rev, state.complete
    keep.perSlot, keep.upgradeOnly, keep.list = db.perSlot, db.upgradeOnly, list
    return list
end

local function validSpec(spec)
    local class = ns.viewClass or ns.player.class
    local rules = ns.Rules
    return type(spec) == "number" and class ~= nil and rules ~= nil and rules.Spec(class, spec) ~= nil
end

local function view(ranked)
    local bySpec = {}
    return setmetatable({}, { __index = function(_, spec)
        if not validSpec(spec) then return nil end
        local groups = bySpec[spec]
        if not groups then
            groups = setmetatable({}, { __index = function(_, groupKey)
                if type(groupKey) ~= "string" or not ns.Rules.Group(groupKey) then return nil end
                return legacy(spec, groupKey, ranked)
            end })
            bySpec[spec] = groups
        end
        return groups
    end })
end

ns.views = view(false)
ns.rankedLists = view(true)

function ns:EvaluateAllSlotCandidates()
    local Ranking, rules = ns.Ranking, ns.Rules
    local class = ns.player.class
    if not (Ranking and rules and class) or ns.viewClass then return 0 end
    local specs = rules.specs[class]
    if not specs then return 0 end
    local active = ns.Score.Active()
    Ranking.Want(active)
    for i = 1, #specs do
        if i ~= active then Ranking.Want(i) end
    end
    local pending = 0
    for i = 1, #specs do
        for j = 1, #rules.groups do
            local rows, state = Ranking.Peek(i, rules.groups[j].key)
            if not rows or state.stale or state.building then pending = pending + 1 end
            pending = pending + (state.pending or 0)
        end
    end
    return pending
end

function ns:EnsureIndex()
    local catalog = ns.Catalog
    if not catalog then return "idle" end
    return INDEX_STATE[catalog.Ensure()] or "idle"
end

function ns:IsItemUsableByActiveClass(rec, id)
    local catalog = ns.Catalog
    id = Core.Num(id) or (type(rec) == "table" and Core.Num(rec.id)) or nil
    local entry = id and catalog and catalog.Get(id) or nil
    if not entry then return false end
    return catalog.Usable(entry, ns.viewClass or ns.player.class, ns.player.level) ~= false
end

function ns.IsDropSourceCategoryAllowed(row)
    if type(row) ~= "table" or not ns.Sources then return false end
    return ns.Sources.Allowed(row) and true or false
end

function ns:PrimarySource(rec)
    local sources = ns.Sources
    if not sources then return nil end
    if type(rec) == "table" and type(rec.id) ~= "number" and type(rawget(rec, "src")) == "table" then
        return sources.Primary(rec.src)
    end
    return sources.Primary(rec)
end

function ns:FormatDetailedDropSource(row)
    return ns.Sources.Text.Detailed(row)
end

local function amount(value)
    if abs(value - floor(value + 0.5)) < 0.05 then return format("%+d", ns.Text.Whole(floor(value + 0.5))) end
    return format("%+.1f", value)
end

local function byWorth(a, b)
    if a.worth ~= b.worth then return a.worth > b.worth end
    return a.label < b.label
end

function ns.FormatStatComparisonDelta(link, wornLink, weights, count)
    local stats = ns.Stats
    if not stats then return nil end
    local new = stats.Item(link, false)
    if not new then return nil end
    local old = wornLink and stats.Item(wornLink, false) or nil
    weights = type(weights) == "table" and weights or nil
    local rows, seen = {}, {}
    local function take(key, now, before, worth)
        if seen[key] then return end
        seen[key] = true
        local delta = (now or 0) - (before or 0)
        if abs(delta) < 0.5 then return end
        local weight = worth or (weights and tonumber(weights[key])) or 1
        rows[#rows + 1] = { label = stats.Label(key), delta = delta, worth = abs(delta) * abs(weight) }
    end
    local oldStats = old and old.stats or nil
    for key, value in pairs(new.stats or {}) do take(key, value, oldStats and oldStats[key]) end
    for key, value in pairs(oldStats or {}) do take(key, new.stats and new.stats[key], value) end

    if new.dps or (old and old.dps) then
        local worth = weights and (tonumber(weights.dpsMain) or tonumber(weights.dpsRanged) or tonumber(weights.dpsOff)) or nil
        take("dps", new.dps, old and old.dps, worth)
    end
    if #rows == 0 then return nil end
    sort(rows, byWorth)
    local parts = {}
    for i = 1, #rows do
        if i > (tonumber(count) or 3) then break end
        parts[i] = rows[i].label .. " " .. amount(rows[i].delta)
    end
    return concat(parts, ", ")
end

function ns:ToggleMainGearWindow()
    local window = ns.Window
    if type(window) ~= "table" or type(window.Toggle) ~= "function" then return false end
    local ok, open = Core.Call(window.Toggle)
    return ok and open and true or false
end

local function mapSearch()
    local list = rawget(_G, "SlashCmdList")
    local run = type(list) == "table" and list[MAP_SLASH] or nil
    if type(run) == "function" then return run end
    if Core.InCombat() then return nil end
    local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, MAP_ADDON)
    if not (ok and loaded) then pcall(C_AddOns.LoadAddOn, MAP_ADDON) end
    run = type(list) == "table" and list[MAP_SLASH] or nil
    return type(run) == "function" and run or nil
end

function Bridge.MapQuery(id, rec, link)
    local sources = ns.Sources
    local row
    if type(rec) == "table" then
        local rows = rawget(rec, "src")
        if type(rows) == "table" then row = sources.Primary(rows) or rows[1] end
        if not row and type(rec.kind) == "string" then row = rec end
    end
    if not row and Core.Num(id) then row = sources.Primary(id) end
    local text = sources.Text
    if type(row) == "table" then
        if row.kind == "quest" then
            local title = text.QuestTitle(row)
            if title and title ~= text.LOADING() then return "Q " .. title end
        elseif row.kind == "vendor" then
            local who = text.Boss(row)
            if who then return "N " .. who end
        elseif row.kind == "drop" then
            local who = text.Boss(row)
            if who then

                who = match(who, "^(.-) 외 %d+$") or match(who, "^(.-) and %d+ more$") or who
                return who
            end
        end
    end
    local name
    local item = ns.Stats and ns.Stats.Item(Core.Str(link) or Core.Num(id), false) or nil
    if item then name = item.name end
    if not name and Core.Str(link) then name = match(link, "%[(.-)%]") end
    if name and name ~= "" then return "I " .. name end
    return nil
end

function ns:OpenInMapFinder(id, rec, link)
    local query = Bridge.MapQuery(id, rec, link)
    if not query then return false end
    local run = mapSearch()
    if not run then return false end
    local ok = Core.Call(run, query)
    return ok and true or false
end

Core.Ready(function()
    nameGroups()
    Core.Listen("language", nameGroups)
    Core.Listen("class-view", function() held = {} end)
end)
