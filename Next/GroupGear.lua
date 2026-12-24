local ADDON, ns = ...

local type, pairs, next, pcall = type, pairs, next, pcall
local format, concat, sort = string.format, table.concat, table.sort

local Core = ns.Core

local Group = {}
ns.GroupGear = Group

Core.Defaults({ groupUpgrade = true })

local ASK_GAP, WATCH_GAP, FRESH, AGAIN, BACKOFF = 3, 20, 900, 60, 25
local BUDGET, SHOWN, LEAST = 8, 3, 0.05
local OTHER = { other = true }

local members, units = {}, {}
local answers, answerCount = {}, 0
local rev, lastAsk, watching = 0, -ASK_GAP, false
local askedGuid

local function ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if not ok then return nil end
    return a, b, c
end

local function yes(fn, ...)
    local v = ask(fn, ...)
    return not Core.Secret(v) and v == true
end

local function bump()
    rev = rev + 1
    answers, answerCount = {}, 0
end

function Group.Wanted()
    return ns.db ~= nil and ns.db.groupUpgrade ~= false and yes(_G.IsInGroup)
end

local function nameOf(unit)
    local first, second = ask(_G.UnitName, unit)
    first, second = Core.Str(first), Core.Str(second)
    if not first then return nil end
    if second and second ~= "" and second ~= Core.Str(ask(_G.GetRealmName)) then return first .. " " .. second end
    return first
end

function Group.Roster()
    units = {}
    if not Group.Wanted() then return units end
    local own = ns.player.guid
    local raid = yes(_G.IsInRaid)
    for i = 1, raid and 40 or 4 do
        local unit = (raid and "raid" or "party") .. i
        local guid = yes(_G.UnitExists, unit) and Core.Str(ask(_G.UnitGUID, unit)) or nil
        if guid and guid ~= own then units[guid] = unit end
    end
    return units
end

local function rosterChanged()
    Group.Roster()
    for guid in pairs(members) do
        if not units[guid] then members[guid] = nil end
    end
    bump()
    Group.Watch()
end

local function windowOpen()
    local frame = rawget(_G, "InspectFrame")
    return type(frame) == "table" and yes(frame.IsShown, frame)
end

function Group.Next(now)
    local pick, oldest
    for guid, unit in pairs(units) do
        local row = members[guid]
        local due = not row or (now >= (row.retryAt or 0) and (row.stale or not row.at or now - row.at > FRESH))
        if due and yes(_G.UnitIsConnected, unit) and yes(_G.UnitIsVisible, unit) and yes(_G.CanInspect, unit) then
            local at = row and row.at or -1
            if not oldest or at < oldest or (at == oldest and guid < pick) then pick, oldest = guid, at end
        end
    end
    return pick
end

function Group.Step()
    if not Group.Wanted() then return nil end
    if Core.InCombat() or windowOpen() then return WATCH_GAP end
    local now = Core.Now()
    if now - lastAsk < ASK_GAP then return ASK_GAP end
    local guid = Group.Next(now)
    if not guid then return WATCH_GAP end
    local row = members[guid] or {}
    members[guid] = row
    row.retryAt = now + BACKOFF
    askedGuid, lastAsk = guid, now
    if type(_G.NotifyInspect) == "function" then pcall(_G.NotifyInspect, units[guid]) end
    return ASK_GAP
end

local function tick()
    watching = false
    local wait = Group.Step()
    if wait then Group.Watch(wait) end
end

function Group.Watch(wait)
    if watching or not Group.Wanted() then return end
    watching = true
    Core.Later(wait or ASK_GAP, tick)
end

local function specOf(class, role)
    local specs = ns.Rules.specs[class]
    if not specs then return nil end
    local want = role == "TANK" and "tank" or role == "HEALER" and "heal" or role == "DAMAGER" and "dps" or nil
    local found = ns.Score.InspectedSpec(class, want)
    if found then return found, false end
    if #specs == 1 then return 1, false end
    for i = 1, #specs do
        if specs[i].role == (want or "dps") then return i, true end
    end
    return 1, true
end

function Group.Read(guid)
    local unit = units[guid]
    if not unit or Core.Str(ask(_G.UnitGUID, unit)) ~= guid then return false end
    local _, class = ask(_G.UnitClass, unit)
    class = Core.Str(class)
    local level = Core.Num(ask(_G.UnitLevel, unit))
    if not class or not level or level < 1 then return false end
    local links, count, holes = {}, 0, false
    for i = 1, #ns.Outfit.SLOTS do
        local slot = ns.Outfit.SLOTS[i]
        local link = Core.Str(ask(_G.GetInventoryItemLink, unit, slot))
        if link then
            links[slot], count = link, count + 1
        elseif Core.Num(ask(_G.GetInventoryItemID, unit, slot)) then
            holes = true
        end
    end
    if count == 0 then return false end
    local now = Core.Now()
    local spec, guess = specOf(class, Core.Str(ask(_G.UnitGroupRolesAssigned, unit)))
    members[guid] = {
        at = now, retryAt = now + (holes and BACKOFF or AGAIN), stale = holes or nil,
        name = nameOf(unit), class = class, level = level, links = links, spec = spec, guess = guess,
    }
    bump()
    return true
end

local function outfitOf(row)
    local now = Core.Now()
    if not row.outfit or (next(row.outfit.loading) and now - row.madeAt >= 1) then
        row.outfit, row.madeAt = ns.Outfit.Make(row.links), now
        row.total = nil
    end
    return row.outfit, next(row.outfit.loading) ~= nil
end

local function gainOf(key, rec, row)
    if not ns.Outfit.Usable(rec, row.class, row.level) then return 0, true end
    local outfit, loading
    if row.own then outfit = ns.Outfit.Worn() else outfit, loading = outfitOf(row) end
    if loading or next(outfit.loading) then return nil, false end
    local hints = not row.own and OTHER or nil
    local result = ns.Compare.Item(key, { class = row.class, spec = row.spec, level = row.level, outfit = outfit, hints = hints })
    if not result then return nil, false end
    local best = result.best
    if result.unscored or not best or best.same or best.delta <= 0 then return 0, true end
    if not row.total then
        local profile = ns.Score.Profile(row.class, row.spec, result.level, hints)
        row.total = ns.Score.Points(profile, ns.Outfit.Totals(outfit), ns.Score.Base(profile))
    end
    if not row.total or row.total <= 0 then return nil, false end
    return 100 * best.delta / row.total, true
end

local function clock()
    return type(debugprofilestop) == "function" and debugprofilestop() or 0
end

local function everyone()
    local list = {}
    for guid in pairs(units) do
        local row = members[guid]
        list[#list + 1] = { guid = guid, row = row and row.links and row or nil }
    end
    sort(list, function(a, b) return a.guid < b.guid end)
    local player = ns.player
    if player.class and player.level then
        list[#list + 1] = { guid = "player", row = { own = true, class = player.class, level = player.level,
            spec = ns.Score.Active(), name = nameOf("player") } }
    end
    return list
end

function Group.Evaluate(key)
    if not Group.Wanted() or ns.viewClass then return nil end
    key = Core.Str(key) or Core.Num(key)
    if not key then return nil end
    local rec = ns.Stats.Item(key, 1)
    if not rec or not rec.id or not ns.Sources.IsGear(rec.id) or ns.Outfit.Wears(rec.id) then return nil end
    local answer = answers[key]
    if answer and answer.rev == rev and answer.epoch == ns.Stats.Epoch(rec.id) and answer.done then return answer end
    if Core.InCombat() then return answer end
    if not answer or answer.rev ~= rev or answer.epoch ~= ns.Stats.Epoch(rec.id) then
        if answerCount >= 60 then answers, answerCount = {}, 0 end
        answer = { rev = rev, epoch = ns.Stats.Epoch(rec.id), gains = {} }
        answers[key] = answer
        answerCount = answerCount + 1
    end
    local people = everyone()
    local began, checked, waiting = clock(), 0, false
    local rows = {}
    for i = 1, #people do
        local one = people[i]
        local gain = answer.gains[one.guid]
        if gain == nil and one.row then
            if clock() - began < BUDGET then
                local ok, value, sure = Core.Call(gainOf, key, rec, one.row)
                if ok and sure then
                    gain = value
                    answer.gains[one.guid] = value
                else
                    waiting = true
                end
            else
                waiting = true
            end
        end
        if gain then
            checked = checked + 1
            if gain >= LEAST and one.row then
                rows[#rows + 1] = { guid = one.guid, own = one.row.own, name = one.row.name, class = one.row.class, gain = gain, guess = one.row.guess }
            end
        end
    end
    sort(rows, function(a, b)
        if a.gain ~= b.gain then return a.gain > b.gain end
        return a.guid < b.guid
    end)
    answer.rows, answer.checked, answer.total, answer.done = rows, checked, #people, not waiting
    return answer
end

local function colored(row)
    local name = row.own and ns.T("나", "You") or row.name or "?"
    local colors = rawget(_G, "RAID_CLASS_COLORS")
    local color = type(colors) == "table" and colors[row.class] or nil
    local hex = type(color) == "table" and Core.Str(color.colorStr) or nil
    return hex and ("|c" .. hex .. name .. "|r") or name
end

function Group.Line(key)
    local answer = Group.Evaluate(key)
    if not answer or answer.total < 2 or answer.checked == 0 then return nil end
    local parts = {}
    for i = 1, #answer.rows do
        if i > SHOWN then break end
        local row = answer.rows[i]
        parts[i] = format("%s %s+%.1f%%", colored(row), row.guess and "~" or "", row.gain)
    end
    local text = #parts > 0 and concat(parts, " · ") or ns.T("업그레이드 없음", "No upgrade")
    if answer.checked < answer.total then
        text = text .. format(ns.T(" (확인 %d/%d)", " (checked %d/%d)"), answer.checked, answer.total)
    end
    return ns.T("파티·공격대 이득", "Group upgrade"), text
end

function ns.PeekGroupUpgrades(key)
    local ok, label, text = Core.Call(Group.Line, key)
    if ok and label then return { label = label, text = text } end
    return nil
end

function Group.Members() return members, units end

function Group.Changed()
    if Group.Wanted() then rosterChanged() else members, units = {}, {} bump() end
end

Core.Ready(function()
    if type(hooksecurefunc) == "function" and type(_G.NotifyInspect) == "function" then
        pcall(hooksecurefunc, "NotifyInspect", function() lastAsk = Core.Now() end)
    end
    Core.On("GROUP_ROSTER_UPDATE", function() Core.Defer("group.roster", Group.Changed, 0.5) end)
    Core.On("PLAYER_ENTERING_WORLD", function() Core.Defer("group.roster", Group.Changed, 1) end)
    Core.On("INSPECT_READY", function(_, guid)
        guid = Core.Str(guid)
        if not guid or not Group.Wanted() or not units[guid] then return end
        Group.Read(guid)
        if askedGuid == guid then askedGuid = nil end
    end)
    Core.On("UNIT_INVENTORY_CHANGED", function(_, unit)
        unit = Core.Str(unit)
        local guid = unit and (unit:match("^raid%d+$") or unit:match("^party%d+$")) and Core.Str(ask(_G.UnitGUID, unit))
        local row = guid and members[guid]
        if row then row.stale = true end
    end)
    for _, topic in pairs({ "outfit", "spec", "score", "level" }) do Core.Listen(topic, bump) end
    Core.Listen("tooltip", function(_, key)
        if key == "groupUpgrade" then Core.Defer("group.roster", Group.Changed, 0) end
    end)
    Core.Defer("group.roster", Group.Changed, 1)
end)
