local ADDON, ns = ...

local type, ipairs, pairs, tonumber, tostring, pcall, rawget = type, ipairs, pairs, tonumber, tostring, pcall, rawget
local floor, min, max = math.floor, math.min, math.max
local concat, sort, insert, remove = table.concat, table.sort, table.insert, table.remove

local Core = ns.Core

-- Who picked and rolled what on every item of the group, who won it, what was bid in a raid's gold auction, and who
-- received what. Everything is read from the game's loot history, its loot lines and the group chat; nothing is ever
-- sent, rolled or bid. Kept in the saved settings, newest first.
local Log = {}
ns.RollLog = Log

Core.Defaults({ lootRollHistory = true, lootRollAuto = true, lootRollClose = 15 })

local WINDOW = "BayzUIBestGearRollLog"
local MAX_ITEMS, MAX_GOT = 500, 500
local ROLL_TIME, DICE_TIME, BID_TIME, LINK_TIME = 130, 30, 180, 90
local SAME_RUN, SAME_BOSS, FRESH = 7200, 180, 60
local MIN_BID, MAX_BID = 5, 9999999
local CLOSE_TIME, TRADE_TIME = 8, 10800                   -- quiet after the countdown; how long after it a trade counts
local ROW, CELL_WIDTH = 16, 118                          -- a line; the least width of one rank
local BID_WIDTH = 150                                    -- the same with a price: "10,000골" beside a whole name
local LIVE_WINDOW, LIVE_WIDTH, LIVE_EDGE = "BayzUIBestGearRollLive", 264, 42
local LIVE_ROWS, LIVE_OPEN, LIVE_RANKS = 13, 2, 8        -- lines at most, items unfolded, ranks before "more"
Log.MAX_ITEMS, Log.MAX_GOT = MAX_ITEMS, MAX_GOT

local STATES = { [0] = "need", [1] = "off", [2] = "mog", [3] = "greed", [4] = "wait", [5] = "pass" }
local ORDER = { need = 1, off = 2, mog = 3, greed = 4, de = 5, wait = 6, pass = 7 }
local COLORS = {
    need = { 0.35, 0.92, 0.52 }, off = { 0.55, 0.85, 0.62 }, mog = { 0.95, 0.60, 0.85 }, greed = { 0.96, 0.80, 0.32 },
    de = { 0.72, 0.56, 0.98 }, pass = { 0.58, 0.62, 0.68 }, wait = { 0.72, 0.76, 0.82 }, gold = { 1.00, 0.82, 0.25 },
    win = { 0.45, 0.92, 0.58 }, live = { 0.95, 0.82, 0.40 }, soft = { 0.58, 0.62, 0.68 },
    check = { 1.00, 0.58, 0.30 },
}

local fresh = setmetatable({}, { __mode = "k" })     -- entries made in this login
local live = {}          -- entries of this login that can still change, newest first
local lastBoss, lastLink, auction
local window, small                    -- the history, and the small window of the running rolls
local view, folded, find = "items", {}, ""
local auto = { on = false, quietAt = nil, muted = false }

local function ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
    if not ok then return nil end
    return a, b, c, d, e, f, g, h
end

local function api(space, name)
    local t = rawget(_G, space)
    return type(t) == "table" and t[name] or nil
end

local function open(v)
    if Core.Secret and Core.Secret(v) then return nil end
    return v
end

local function words(v)
    v = Core.Str(v)
    return v ~= "" and v or nil
end

local function now() return Core.ServerTime() end

local function enabled() return ns.db ~= nil and ns.db.lootRollHistory ~= false end

local function book()
    local db = ns.db
    if not db then return nil end
    local b = db.rollLog
    if type(b) ~= "table" then b = {}; db.rollLog = b end
    if type(b.list) ~= "table" then b.list = {} end
    if type(b.got) ~= "table" then b.got = {} end
    return b
end

function Log.List() local b = book() return b and b.list or {} end
function Log.Got() local b = book() return b and b.got or {} end

local function changed()
    Core.Tell("loot-history")
end

------------------------------------------------------------------------------------------------ people

local function mine()
    local p = ns.player
    if p and words(p.display) then return p.display, p.name end
    if p and words(p.name) then return p.name, p.name end
    local name = words((ask(rawget(_G, "UnitName"), "player")))
    return name or ns.T("나", "You"), name
end

local function bare(name)
    name = words(name)
    if not name then return nil end
    return words((name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|Hplayer:[^|]*|h%[?(.-)%]?|h", "%1"):gsub("%-.*$", "")))
end

local function isMine(name)
    local full, first = mine()
    return name ~= nil and (name == full or name == first)
end

local function unitName(unit)
    local first, second = ask(rawget(_G, "UnitName"), unit)
    first, second = words(first), words(second)
    if not first then return nil end
    local realm = ns.player and ns.player.realm
    if second and second ~= realm then return first .. " " .. second, first end
    return first, first
end

local function unitOf(name)
    if not name then return nil end
    if isMine(name) then return "player" end
    local raid = open(ask(rawget(_G, "IsInRaid"))) == true
    local count = Core.Num(ask(rawget(_G, "GetNumGroupMembers"))) or 0
    local loose
    for i = 1, count do
        local unit = (raid and "raid" or "party") .. i
        local full, first = unitName(unit)
        if full == name then return unit end
        if first == name then
            if loose == nil then loose = unit else loose = false end
        end
    end
    return loose or nil
end

local function classOf(name, guid)
    guid = words(guid)
    if guid then
        local _, class = ask(rawget(_G, "GetPlayerInfoByGUID"), guid)
        if words(class) then return class end
    end
    local unit = unitOf(name)
    if not unit then return nil end
    local _, class = ask(rawget(_G, "UnitClass"), unit)
    return words(class)
end

local function grouped() return open(ask(rawget(_G, "IsInGroup"))) == true end

local function leads(event, name)
    if event:find("LEADER", 1, true) or event == "CHAT_MSG_RAID_WARNING" then return true end
    local unit = unitOf(name)
    if not unit then return false end
    return open(ask(rawget(_G, "UnitIsGroupLeader"), unit)) == true or open(ask(rawget(_G, "UnitIsGroupAssistant"), unit)) == true
end

------------------------------------------------------------------------------------------------ place and items

local function here()
    local name, kind, _, _, _, _, _, id = ask(rawget(_G, "GetInstanceInfo"))
    name, kind, id = words(name), words(kind), Core.Num(id)
    if kind == nil or kind == "none" then
        name = words((ask(rawget(_G, "GetRealZoneText")))) or name
        return name, "zone:" .. tostring(name), false
    end
    return name, "map:" .. tostring(id or name), kind == "party" or kind == "raid"
end

local function run()
    local b = book()
    local name, key = here()
    local at = now()
    local r = b.run
    if type(r) ~= "table" or r.key ~= key or at - (r.last or 0) > SAME_RUN then
        r = { key = key, name = name, id = at }
        b.run = r
        lastBoss = nil
    end
    r.last = at
    return r
end

local function itemID(link)
    link = Core.Str(link)
    return link and tonumber(link:match("item:(%d+)")) or nil
end

local HEX = { ["9d9d9d"] = 0, ["ffffff"] = 1, ["1eff00"] = 2, ["0070dd"] = 3, ["a335ee"] = 4, ["ff8000"] = 5 }
local function qualityOf(id, link)
    local q = Core.Num((ask(api("C_Item", "GetItemQualityByID"), id)))
    if q then return q end
    if not link then return nil end
    return tonumber(link:match("|cnIQ(%d)")) or HEX[(link:match("|c%x%x(%x%x%x%x%x%x)") or ""):lower()]
end

local function describe(e, link, icon, name, quality)
    local id = itemID(link)
    e.id, e.link = id, link
    e.name = words(name) or (link and words(link:match("%[(.-)%]"))) or (id and "#" .. id) or "?"
    e.icon = open(icon) or (id and open(ask(api("C_Item", "GetItemIconByID"), id))) or 134400
    e.quality = Core.Num(quality) or qualityOf(id, link) or 1
end

local function add(kind, link, icon, name, quality)
    local b, r = book(), run()
    b.seq = (tonumber(b.seq) or 0) + 1
    local e = { seq = b.seq, kind = kind, at = now(), run = r.id, place = r.name, people = {}, live = true,
        who = ns.player and ns.player.display or nil }
    if link then describe(e, link, icon, name, quality) end
    if lastBoss and lastBoss.run == r.id and e.at - lastBoss.at <= SAME_BOSS and kind == "loot" then e.boss = lastBoss.name end
    if kind ~= "loot" and e.id then
        for _, list in ipairs({ b.list, b.got }) do
            for i = 1, #list do
                local old = list[i]
                if old.run ~= r.id then break end
                if old.id == e.id and old.boss then e.boss = old.boss break end
            end
            if e.boss then break end
        end
    end
    fresh[e] = true
    insert(b.list, 1, e)
    insert(live, 1, e)
    while #b.list > MAX_ITEMS do remove(b.list) end
    return e
end

local function person(e, name, me, class)
    me = me or isMine(name)
    if me then name = mine() end
    if not name then return nil end
    for _, p in ipairs(e.people) do
        if (me and p.me) or (not me and p.name == name) then
            if class and not p.class then p.class = class end
            return p
        end
    end
    local p = { name = name, me = me or nil, class = class or classOf(name) }
    e.people[#e.people + 1] = p
    return p
end

local function finish(e)
    e.live, e.ends, e.over = nil, nil, Core.Now()
    if auction == e then auction = nil end
end

local function win(e, name, me, value, pick, class)
    me = me or isMine(name)
    if me then name = mine() end
    if not name then return end
    local p = person(e, name, me, class)
    if value then p.roll = value end
    if pick then p.pick = pick end
    e.winner, e.winnerMe, e.value, e.pick = name, me or nil, p.roll, p.pick
    if not e.got and e.id then
        local got = Log.Got()
        for i = 1, #got do
            local g = got[i]
            if e.at - g.at > (e.kind == "loot" and 600 or TRADE_TIME) then break end
            -- (whoever loots for the raid holds the item only until it is sold)
            if g.id == e.id and (g.owner == name or (e.kind ~= "loot" and g.run == e.run)) then
                e.got = g.owner == name or nil
                remove(got, i)
                break
            end
        end
    end
    finish(e)
end

------------------------------------------------------------------------------------------------ opening by itself

local function anyLive(but)
    for _, e in ipairs(live) do
        if e.live and e ~= but then return true end
    end
    return false
end

local tick
local function wake() Core.Defer("roll-log-tick", tick, 1) end

local function rect(f)
    if type(f) ~= "table" or type(f.GetRect) ~= "function" then return nil end
    local l, b, w, h = ask(f.GetRect, f)
    local s = Core.Num(ask(f.GetEffectiveScale, f))
    l, b, w, h = Core.Num(l), Core.Num(b), Core.Num(w), Core.Num(h)
    if not (l and b and w and h and s) then return nil end
    return l * s, b * s, (l + w) * s, (b + h) * s
end

-- The game's Need/Greed frames stay free: the window steps aside for as long as it is open and keeps its saved place.
local function stepAside()
    local frame = small and small.frame
    if not frame then return end
    local l, b, r, t
    for i = 1, 8 do
        local f = rawget(_G, "GroupLootFrame" .. i)
        if type(f) == "table" and f.IsShown and open(ask(f.IsShown, f)) == true then
            local fl, fb, fr, ft = rect(f)
            if fl then
                fb = fb - 24
                l, b, r, t = min(l or fl, fl), min(b or fb, fb), max(r or fr, fr), max(t or ft, ft)
            end
        end
    end
    local wl, wb, wr, wt = rect(frame)
    local _, _, sr, st = rect(UIParent)
    if not (l and wl and sr) or wr <= l or wl >= r or wt <= b or wb >= t then return end
    local w, h, gap = wr - wl, wt - wb, 8
    local x, y
    if r + gap + w <= sr then x, y = r + gap, wb
    elseif l - gap - w >= 0 then x, y = l - gap - w, wb
    elseif t + gap + h <= st then x, y = wl, t + gap
    elseif b - gap - h >= 0 then x, y = wl, b - gap - h
    else return end
    local s = frame:GetEffectiveScale()
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / s, y / s)
end

local function appear(e)
    wake()
    if not enabled() or ns.db.lootRollAuto == false then return end
    if auto.muted then
        if anyLive(e) then return end
        auto.muted = false
    end
    auto.quietAt = nil
    Core.Defer("roll-log-open", function()
        local pad = rawget(_G, "BayzUI_GamePad")
        if type(pad) == "table" and open(ask(pad.IsActive)) == true then return end
        local w = Log.Live()
        if not w or Log.IsOpen() then return end
        if not w:IsOpen() then
            auto.on = true
            w:Open()
        end
        if auto.on then stepAside() end
    end, 0.2)
end

local function keep() auto.on = false end

tick = function()
    local t, any = Core.Now(), false
    for i = #live, 1, -1 do
        local e = live[i]
        if e.live and e.ends and t >= e.ends then
            if e.kind == "dice" then Log.EndDice(e) else finish(e) end
            any = true
        elseif e.live and Log.Settle(e, t) then
            any = true
        elseif not e.live and t - (e.over or 0) > FRESH then
            remove(live, i)
            e.handle, e.loot, e.rollID, e.over = nil, nil, nil, nil
            e.count, e.closing, e.named, e.namedAt = nil, nil, nil, nil
            any = true
        end
    end
    if any then changed() end
    if auto.on and small and small:IsOpen() then
        local wait = Core.Num(ns.db and ns.db.lootRollClose) or 15
        if wait <= 0 then
            auto.on = false
        elseif anyLive() or open(ask(small.frame.IsMouseOver, small.frame)) == true then
            auto.quietAt = nil
        else
            auto.quietAt = auto.quietAt or t
            if t - auto.quietAt >= wait then
                auto.on = false
                small:Close()
            end
        end
    end
    if #live > 0 or auto.on then wake() end
end
Log.Tick = function() return tick() end

------------------------------------------------------------------------------------------------ loot rolls

local function match(id, handle, unkeyed)
    if handle then
        for _, e in ipairs(live) do
            if e.kind == "loot" and e.id == id and (e.handle == handle or e.loot == handle) then return e end
        end
    end
    for i = #live, 1, -1 do
        local e = live[i]
        if e.kind == "loot" and e.id == id and e.live and not (handle and e.handle) and not (unkeyed and e.key) then return e end
    end
    -- the same drop told a second way (chat, history) just after it was decided
    for i = #live, 1, -1 do
        local e = live[i]
        if e.kind == "loot" and e.id == id and not e.live and ((unkeyed and not e.key) or (handle and e.key and not e.handle)) then
            return e
        end
    end
    return nil
end

function Log.Start(rollID, millis, loot)
    rollID = Core.Num(rollID)
    if not (rollID and enabled()) then return nil end
    for _, e in ipairs(live) do
        if e.rollID == rollID and e.live then return e end
    end
    local link = words((ask(rawget(_G, "GetLootRollItemLink"), rollID)))
    if not link then return nil end
    local icon, name, _, quality = ask(rawget(_G, "GetLootRollItemInfo"), rollID)
    loot = Core.Num(loot)
    local id, e = itemID(link), nil
    for i = #live, 1, -1 do
        local have = live[i]
        if have.kind == "loot" and have.id == id and have.live and not have.rollID then e = have break end
    end
    if not e then e = add("loot", link, icon, name, quality) end
    e.rollID, e.loot = rollID, loot
    millis = Core.Num(millis)
    e.ends = Core.Now() + (millis and millis > 0 and millis / 1000 + 10 or ROLL_TIME)
    local Badge = ns.LootRollBadge
    local info = Badge and Badge.Evaluate and Badge.Evaluate(link)
    if info then e.eval = info.text end
    changed()
    appear(e)
    return e
end

local MINE = { [0] = "pass", [1] = "need", [2] = "greed", [3] = "de", [4] = "mog" }
function Log.Choose(rollID, rollType)
    rollID, rollType = Core.Num(rollID), Core.Num(rollType)
    local pick = rollType and MINE[rollType]
    if not (rollID and pick) then return false end
    for _, e in ipairs(live) do
        if e.rollID == rollID then
            if not e.key then person(e, (mine()), true).pick = pick end
            changed()
            return true
        end
    end
    return false
end

-- One drop of the game's own loot history: the full list of players, so it replaces what the chat lines gave.
function Log.Drop(encounterID, drop, boss)
    if not enabled() or type(drop) ~= "table" then return nil end
    local link = words(drop.itemHyperlink)
    local slot = Core.Num(drop.lootListKey) or Core.Num(drop.lootListID)
    local id = itemID(link)
    if not (id and slot) then return nil end
    local key = tostring(Core.Num(encounterID) or 0) .. ":" .. slot
    local start = Core.Num(drop.startTime)
    local t = now()
    local e
    for _, have in ipairs(Log.List()) do
        if t - have.at > SAME_RUN then break end
        if have.key == key and have.id == id and (have.start == start or not fresh[have]) then e = have break end
    end
    local clock, length = Core.Num(ask(api("C_LootHistory", "GetLootHistoryTime"))), Core.Num(drop.duration)
    local left = clock and start and length and start + length - clock or nil
    if left and length >= 1000 then left = left / 1000 end      -- told in milliseconds
    local winner, passed = open(drop.winner), open(drop.allPassed) == true
    local running = type(winner) ~= "table" and not passed and (left == nil or left > 0)
    if not e then e = match(id, nil, true) end
    local new = not e
    if not e then e = add("loot", link) end
    e.key, e.start = key, start
    if words(boss) then e.boss = boss end
    local rolls = open(drop.rollInfos)
    if type(rolls) == "table" then
        local people = {}
        for _, info in ipairs(rolls) do
            local me = open(info.isSelf) == true
            local name = me and mine() or bare(info.playerName)
            people[#people + 1] = { name = name or "?", me = me or nil, class = words(info.playerClass),
                pick = STATES[Core.Num(info.state) or 4] or "wait", roll = Core.Num(info.roll) }
        end
        if #people > 0 then e.people = people end
    end
    if type(winner) == "table" then
        local state = STATES[Core.Num(winner.state) or -1]
        win(e, bare(winner.playerName), open(winner.isSelf) == true, Core.Num(winner.roll), state, words(winner.playerClass))
        if e.live then finish(e) end
    elseif passed then
        e.passed = true
        finish(e)
    elseif not running then
        finish(e)
    else
        if not e.live then e.live = true; e.over = nil end
        e.ends = Core.Now() + (left or ROLL_TIME) + 10
        local known = false
        for _, have in ipairs(live) do known = known or have == e end
        if not known then insert(live, 1, e) end
        if new then appear(e) end
    end
    changed()
    wake()
    return e
end

-- Encounter 0 holds what trash and chests dropped. The game names it too ("Miscellaneous"), but it is no boss.
local function bossName(encounterID)
    if Core.Num(encounterID) == 0 then return nil end
    local info = open(ask(api("C_LootHistory", "GetInfoForEncounter"), encounterID))
    return type(info) == "table" and words(info.encounterName) or nil
end

local function onDrop(_, encounterID, slot)
    if not Core.Num(encounterID) or not Core.Num(slot) then return end
    Log.Drop(encounterID, open(ask(api("C_LootHistory", "GetSortedInfoForDrop"), encounterID, slot)), bossName(encounterID))
end

local function onEncounterDrops(_, encounterID)
    if not Core.Num(encounterID) then return end
    local drops = open(ask(api("C_LootHistory", "GetSortedDropsForEncounter"), encounterID))
    if type(drops) ~= "table" then return end
    local boss = bossName(encounterID)
    for _, drop in ipairs(drops) do Log.Drop(encounterID, drop, boss) end
end

------------------------------------------------------------------------------------------------ the game's loot lines

-- Most exact first: "You passed on" also fits "%s passed on".
local LINES = {
    { "LOOT_ROLL_YOU_WON_NO_SPAM_NEED", "win", "need", true }, { "LOOT_ROLL_YOU_WON_NO_SPAM_NEED_OFF_SPEC", "win", "off", true },
    { "LOOT_ROLL_YOU_WON_NO_SPAM_GREED", "win", "greed", true }, { "LOOT_ROLL_YOU_WON_NO_SPAM_DE", "win", "de", true },
    { "LOOT_ROLL_YOU_WON_NO_SPAM_TRANSMOG", "win", "mog", true },
    { "LOOT_ROLL_WON_NO_SPAM_NEED", "win", "need" }, { "LOOT_ROLL_WON_NO_SPAM_NEED_OFF_SPEC", "win", "off" },
    { "LOOT_ROLL_WON_NO_SPAM_GREED", "win", "greed" }, { "LOOT_ROLL_WON_NO_SPAM_DE", "win", "de" },
    { "LOOT_ROLL_WON_NO_SPAM_TRANSMOGRIFICATION", "win", "mog" },
    { "LOOT_ROLL_ROLLED_NEED_ROLE_BONUS", "roll", "need" }, { "LOOT_ROLL_ROLLED_NEED", "roll", "need" },
    { "LOOT_ROLL_ROLLED_GREED", "roll", "greed" }, { "LOOT_ROLL_ROLLED_DE", "roll", "de" },
    { "LOOT_ROLL_ROLLED_TRANSMOG", "roll", "mog" }, { "LOOT_ROLL_LOST_ROLL", "roll", nil, true },
    { "LOOT_ROLL_ALL_PASSED", "none" },
    { "LOOT_ROLL_NEED_SELF", "pick", "need", true }, { "LOOT_ROLL_GREED_SELF", "pick", "greed", true },
    { "LOOT_ROLL_DISENCHANT_SELF", "pick", "de", true }, { "LOOT_ROLL_PASSED_SELF_AUTO", "pick", "pass", true },
    { "LOOT_ROLL_PASSED_SELF", "pick", "pass", true }, { "LOOT_ROLL_YOU_WON", "win", nil, true },
    { "LOOT_ROLL_PASSED_AUTO", "pick", "pass" }, { "LOOT_ROLL_PASSED_AUTO_FEMALE", "pick", "pass" },
    { "LOOT_ROLL_PASSED", "pick", "pass" }, { "LOOT_ROLL_NEED", "pick", "need" }, { "LOOT_ROLL_GREED", "pick", "greed" },
    { "LOOT_ROLL_DISENCHANT", "pick", "de" }, { "LOOT_ROLL_WON", "win" },
    { "LOOT_ITEM_SELF_MULTIPLE", "got", nil, true }, { "LOOT_ITEM_SELF", "got", nil, true },
    { "LOOT_ITEM_PUSHED_SELF", "handed", nil, true },
    { "LOOT_ITEM_BONUS_ROLL_MULTIPLE", "got" }, { "LOOT_ITEM_BONUS_ROLL", "got" },
    { "LOOT_ITEM_WHILE_PLAYER_INELIGIBLE", "got" }, { "LOOT_ITEM_MULTIPLE", "got" }, { "LOOT_ITEM", "got" },
    { "LOOT_ITEM_PUSHED_MULTIPLE", "handed" }, { "LOOT_ITEM_PUSHED", "handed" },
}

local TAG = "|HlootHistory:[^|]*|h[^|]*|h"
local compiled = {}

-- A format of the client as a Lua pattern, and what each capture holds ("d" a number, "s" a text). What a text is (the
-- item or a player) is told by its content, so the order a language uses does not matter.
local function compile(name)
    local have = compiled[name]
    if have ~= nil then return have end
    local raw = words(rawget(_G, name))
    if not raw then return nil end
    raw = raw:gsub(TAG, "", 1):gsub("|1[^;|]*;[^;|]*;", "\1"):gsub("|%d[^;|]*;", "\1")
    local types, out, at = {}, {}, 1
    while at <= #raw do
        local kind, stop = raw:match("^%%%d*%$?([sd])()", at)
        if kind then
            types[#types + 1] = kind
            out[#out + 1] = kind == "d" and "(%d+)" or "(.-)"
            at = stop
        else
            local c = raw:sub(at, at)
            out[#out + 1] = c == "\1" and ".-" or (c:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
            at = at + 1
        end
    end
    have = { pattern = "^" .. concat(out) .. "$", types = types }
    compiled[name] = have
    return have
end

local function read(name, msg)
    local spec = compile(name)
    if not spec then return nil end
    local caps = { msg:match(spec.pattern) }
    if caps[1] == nil then return nil end
    local link, who, numbers = nil, nil, {}
    for i, kind in ipairs(spec.types) do
        if kind == "d" then
            numbers[#numbers + 1] = tonumber(caps[i])
        elseif caps[i]:find("|Hitem:", 1, true) then
            link = caps[i]
        else
            who = who or caps[i]
        end
    end
    return true, link, who, numbers
end

local function received(name, me, link, handed)
    local id = itemID(link)
    if not id then return false end
    me = me or isMine(name)
    if me then name = mine() end
    if not name then return false end
    local t = now()
    for _, e in ipairs(Log.List()) do
        if t - e.at > SAME_RUN then break end
        if e.id == id and e.winner == name and not e.got then
            e.got = true
            changed()
            return true
        end
        -- master loot after an auction or a /roll nobody closed: the item went to one of those who wanted it
        if e.id == id and e.kind ~= "loot" and not e.winner and not e.live and not e.unsold then
            for _, p in ipairs(e.people) do
                if p.name == name then
                    win(e, name, me, p.roll)
                    e.got = true
                    changed()
                    return true
                end
            end
        end
    end
    local _, _, dungeon = here()
    local quality = qualityOf(id, link)
    if handed or not (dungeon and grouped() and quality and quality >= 2) then return false end
    local r, got = run(), Log.Got()
    local g = { owner = name, me = me or nil, class = classOf(name), at = t, run = r.id, place = r.name,
        who = ns.player and ns.player.display or nil }
    describe(g, link, nil, nil, quality)
    if lastBoss and lastBoss.run == r.id and t - lastBoss.at <= SAME_BOSS then g.boss = lastBoss.name end
    insert(got, 1, g)
    while #got > MAX_GOT do remove(got) end
    changed()
    return true
end

-- What a loot line says, also with the record switched off: "win", "roll", "pick", "none", "got" or "handed", the item
-- and whether it is about the player. What the player crafts counts as received.
local CRAFTED = { "LOOT_ITEM_CREATED_SELF_MULTIPLE", "LOOT_ITEM_CREATED_SELF" }
function Log.ReadLoot(msg)
    msg = words(msg)
    if not msg or not msg:find("|Hitem:", 1, true) then return nil end
    msg = msg:gsub(TAG, "", 1)
    for _, line in ipairs(LINES) do
        local ok, link, who = read(line[1], msg)
        if ok and link and (line[4] or line[2] == "none" or who) then
            return line[2], itemID(link), line[4] or (who ~= nil and isMine(bare(who))) or false
        end
    end
    for _, name in ipairs(CRAFTED) do
        local ok, link = read(name, msg)
        if ok and link then return "got", itemID(link), true end
    end
    return nil
end

function Log.Chat(msg)
    msg = words(msg)
    if not (msg and enabled()) or not msg:find("|Hitem:", 1, true) then return false end
    local handle = tonumber(msg:match("|HlootHistory:(%d+)"))
    msg = msg:gsub(TAG, "", 1)
    for _, line in ipairs(LINES) do
        local ok, link, who, numbers = read(line[1], msg)
        if ok and link and (line[4] or line[2] == "none" or who) then
            local kind, pick, me = line[2], line[3], line[4]
            local name = not me and bare(who) or nil
            if kind == "got" or kind == "handed" then return received(name, me, link, kind == "handed") end
            local id = itemID(link)
            local e = match(id, handle)
            if not e then
                e = add("loot", link)
                e.ends = Core.Now() + ROLL_TIME
                appear(e)
            end
            if handle then e.handle = handle end
            local value = numbers[#numbers]
            if kind == "none" then
                e.passed = true
                finish(e)
            elseif kind == "win" then
                if not e.winner then win(e, name, me, value, pick) end
            elseif not e.key then
                local p = person(e, name, me)
                if p then
                    if pick then p.pick = pick end
                    if value then p.roll = value end
                end
            end
            changed()
            wake()
            return true
        end
    end
    return false
end

------------------------------------------------------------------------------------------------ /roll

-- The highest roll has it; a tie is rolled again for the same item.
function Log.EndDice(e)
    local best, tie
    for _, p in ipairs(e.people) do
        if not best or p.roll > best.roll then best, tie = p, false elseif p.roll == best.roll then tie = true end
    end
    e.tie = tie or nil
    if lastLink and e.link == lastLink.link then
        if tie then lastLink.at = Core.Now() else lastLink = nil end
    end
    if best and not tie then win(e, best.name, best.me, best.roll) else finish(e) end
end

function Log.Dice(msg)
    msg = words(msg)
    if not (msg and enabled() and grouped()) then return false end
    local ok, _, who, n = read("RANDOM_ROLL_RESULT", msg)
    if not (ok and who and n[3]) then return false end
    local name, value, low, high = bare(who), n[1], n[2], n[3]
    if not isMine(name) and not unitOf(name) then return false end
    local t, e = Core.Now(), nil
    for _, have in ipairs(live) do
        if have.kind == "dice" and have.live and have.low == low and have.high == high then e = have break end
    end
    if e then
        local p = person(e, name)
        if p.roll then return true end
        p.roll = value
    else
        local link = lastLink and t - lastLink.at <= LINK_TIME and lastLink.link or nil
        e = add("dice", link)
        e.low, e.high = low, high
        person(e, name).roll = value
    end
    e.ends = t + DICE_TIME
    changed()
    if e.link or #e.people > 1 then appear(e) else wake() end
    return true
end

------------------------------------------------------------------------------------------------ gold auctions in the group chat

local UNITS = { ["만"] = 10000, ["천"] = 1000, ["백"] = 100, k = 1000, ["萬"] = 10000, ["万"] = 10000, w = 10000, ["千"] = 1000 }
local HANGUL = { ["일"] = 1, ["이"] = 2, ["삼"] = 3, ["사"] = 4, ["오"] = 5, ["육"] = 6, ["칠"] = 7, ["팔"] = 8, ["구"] = 9 }
local BIDS = { "!bid", "bid", "입찰", "콜", "손" }
local TAILS = { "입찰", "이요", "요", "콜", "ㄱㄱ", "ㄱ", "!", "~", "bid", "골드", "골", "gold", "g", "金币", "金幣", "金" }

local function unitAt(text)
    for unit, value in pairs(UNITS) do
        if text:sub(1, #unit) == unit then return value, text:sub(#unit + 1) end
    end
    return nil, text
end

-- "1200", "1,200골", "1.5k", "1만5천", "이천", "만", "500요" or nil: the whole text has to be an amount.
local function amount(text)
    text = text:lower():gsub("[ ,]", "")
    for _, word in ipairs(BIDS) do
        if #text > #word and text:sub(1, #word) == word then text = text:sub(#word + 1) break end
    end
    local again = true
    while again do
        again = false
        for _, word in ipairs(TAILS) do
            if #text > #word and text:sub(-#word) == word then
                text, again = text:sub(1, -#word - 1), true
                break
            end
        end
    end
    local total, last = 0, nil
    while text ~= "" do
        local digits, rest = text:match("^(%d+%.?%d*)(.*)$")
        local count = digits and tonumber(digits)
        if not digits then
            count, rest = HANGUL[text:sub(1, 3)], text:sub(4)
            if not count then count, rest = 1, text end
        end
        local times, after = unitAt(rest)
        if not times then
            if not digits or rest ~= "" or digits:find(".", 1, true) then return nil end
            times = 1
        end
        if last and times >= last then return nil end
        total, last, text = total + count * times, times, after
    end
    total = floor(total + 0.5)
    return last and total >= MIN_BID and total <= MAX_BID and total or nil
end
Log.Amount = amount

local SOLD = { "낙찰", "판매완료", "판매 완료", "축하", "sold", "grats", "成交", "得标", "得標", "verkauft", "vendu", "vendido", "продано" }
local UNSOLD = { "유찰", "무득", "unsold", "no bids", "流拍" }
local CLOSED = { "마감", "땡", "종료", "끝", "closed", "stop" }
local STARTS = { "경매", "시작", "입찰", "주사위", "auction", "bid", "roll" }

local SALES = { "auction", "bid", "경매", "입찰", "시작" }
local DICE = { "roll", "dice", "주사위", "굴려", "굴리" }
local MONEY = { "bid", "g", "k", "w", "金", "萬", "万", "千", "입찰", "콜", "골", "만", "천", "백" }

local function holds(text, list)
    for _, word in ipairs(list) do
        if text:find(word, 1, true) then return true end
    end
    return false
end

-- "100골", "2k": an amount with its unit
local function priced(text)
    for word in text:gmatch("%S+") do
        if word:find("%d") and holds(word, MONEY) and amount(word) then return true end
    end
    return false
end

-- Whether a number said after an item was linked opens an auction. A number alone may be anything (a chat roll, a count,
-- an answer), so it needs a unit of money, a link put up for sale, an auction earlier in this run, or a raid and three digits.
local function opensAuction(event, text)
    if holds(text, MONEY) then return true end
    if lastLink.dice then return false end
    if lastLink.sale then return true end
    for _, e in ipairs(Log.List()) do
        if now() - e.at > SAME_RUN then break end
        if e.kind == "bid" then return true end
    end
    return event:find("RAID", 1, true) ~= nil and (amount(text) or 0) >= 100
end

-- "마감", "마감합니다", "땡!!" but not "곧 마감" or "마감할까요?"
local function closes(text)
    if text:find("?", 1, true) or #text > 24 or text:find("임박", 1, true) then return false end
    for _, word in ipairs(CLOSED) do
        if text:sub(1, #word) == word then return true end
    end
    return false
end

-- The price inside a sentence: the last number that reads as an amount.
local function priceIn(text)
    local found
    for word in text:gsub("[%[%]%(%)/:|~]", " "):gsub("(%d),(%d%d%d)", "%1%2"):gsub("(%d),(%d%d%d)", "%1%2"):gmatch("[^ %-]+") do
        if word:find("%d") then found = amount(word) or found end
    end
    return found
end

local function groupNames()
    local out = {}
    local raid = open(ask(rawget(_G, "IsInRaid"))) == true
    for i = 0, Core.Num(ask(rawget(_G, "GetNumGroupMembers"))) or 0 do
        local full, first = unitName(i == 0 and "player" or (raid and "raid" or "party") .. i)
        if full then out[#out + 1] = { full, first } end
    end
    return out
end

local function buyerIn(e, text)
    local best
    for _, p in ipairs(e and e.people or {}) do
        local first = p.name:match("^(%S+)")
        if text:find(p.name, 1, true) then return p.name, p.me end
        if first and text:find(first, 1, true) then
            if best == nil then best = p else best = false end
        end
    end
    if best then return best.name, best.me end
    if best == false then return nil end
    for _, n in ipairs(groupNames()) do
        if text:find(n[1], 1, true) or text:find(n[2], 1, true) then return n[1], isMine(n[1]) end
    end
    return nil
end

local function top(e)
    local best
    for _, p in ipairs(e.people) do
        if p.roll and (not best or p.roll > best.roll) then best = p end
    end
    return best
end
Log.Top = top

-- The auction is over. The highest bidder has it only when the chat said so: counted down or closed with nobody bidding
-- after it, or named with the price before the next item. Otherwise it stays open to be checked.
local function settle(e)
    local best = top(e)
    if best and (e.closing or (e.named == best.name and e.namedAt == best.roll)) then
        win(e, best.name, best.me, best.roll)
    else
        finish(e)
    end
end

function Log.Settle(e, t)
    if e.closing and t - e.closing >= CLOSE_TIME then
        settle(e)
        return true
    end
    return false
end

-- The leader moved on: what was rolled before belongs to the item before.
local function nextItem(link)
    for _, e in ipairs(live) do
        if e.live and e.kind == "dice" then Log.EndDice(e) end
    end
    if auction and (not link or auction.id ~= itemID(link)) then settle(auction) end
end

local host
local function sell(e, name, me, price)
    local p = person(e, name, me)
    if p then win(e, name, me, price or p.roll) end
end

function Log.Say(event, msg, sender, guid)
    msg, sender = words(msg), bare(sender)
    if not (msg and sender and enabled()) then return false end
    local link, more
    local at = 1
    while true do
        local from, to = msg:find("|Hitem:.-|h.-|h", at)
        if not from then break end
        if link then
            more = true
        else                                                -- with its colour: the quality, and a link that can be sent again
            local color = msg:sub(1, from - 1):match("|c[^|]*$")
            link = color and color .. msg:sub(from, to) .. "|r" or msg:sub(from, to)
        end
        at = to + 1
    end
    local text = msg:gsub("|c[^|]*|Hitem:.-|h.-|h|r", " "):gsub("|Hitem:.-|h.-|h", " "):gsub("^%s+", ""):gsub("%s+$", "")
    local lower = text:lower()
    local t = Core.Now()
    local leader = leads(event, sender)
    -- somebody else runs the auction: the one who puts up an item with words such as "경매" or "주사위"
    if not leader and link and not more and holds(lower, STARTS) and not auction and not lower:find("?", 1, true) then
        host = { name = sender, at = t }
    end
    if not leader and host and host.name == sender and t - host.at <= SAME_RUN then
        leader, host.at = true, t
    end
    if leader and holds(lower, UNSOLD) then
        if auction then
            auction.unsold = true
            finish(auction)
            changed()
        end
        if lastLink then lastLink.at = t end               -- nobody bought it: often rolled for next
        return true
    end
    if leader and holds(lower, SOLD) and not lower:find("?", 1, true) then
        local id, e = link and itemID(link), auction
        if id and not (e and e.id == id) then
            e = nil
            for _, have in ipairs(Log.List()) do
                if now() - have.at > 900 then break end
                if have.kind == "bid" and have.id == id and not have.winner then e = have break end
            end
        end
        local price = priceIn(text)
        local name, me = buyerIn(e, text)
        if not e and price and name then
            local from = link and not more and link or (lastLink and t - lastLink.at <= BID_TIME and lastLink.link)
            if from then e = add("bid", from) end
        end
        if not e then return false end
        local best = top(e)
        if not name and best and (price == nil or price == best.roll) then name, me = best.name, best.me end
        if not name then return false end
        sell(e, name, me, price)
        lastLink = nil
        changed()
        wake()
        return true
    end
    if leader and link then
        nextItem(not more and link or nil)
        lastLink = not more and { link = link, at = t, dice = holds(lower, DICE),
            sale = holds(lower, SALES) or priced(lower) } or nil
        changed()
        return true
    end
    if leader and auction then
        local count = tonumber((text:match("^[%s%.%-~!]*(%d%d?)[%s%.%-~!초]*$")))
        if count and count <= 10 then
            if count <= 1 and auction.count and auction.count > count then auction.closing = t end
            auction.count = count
            return true
        end
        local down = text:match("^%D*(%d[%d%s%.,~]*)%D*$")
        if down and down:gsub("[^%d]+", " "):find("3 2 1") or closes(lower) then
            auction.closing = t
            return true
        end
        if not lower:find("?", 1, true) then
            local name, price = buyerIn(auction, text), priceIn(text)
            if name and price then
                auction.named, auction.namedAt = name, price
                return true
            end
        end
    end
    if event == "CHAT_MSG_RAID_WARNING" then return false end
    local bid = amount(text)
    if not bid or (leader and bid <= 10) then return false end
    if not auction then
        if leader or not lastLink or t - lastLink.at > LINK_TIME or not opensAuction(event, lower) then return false end
        auction = add("bid", lastLink.link)
        appear(auction)
    end
    local best = top(auction)
    -- a small number between large bids, or the leader repeating the price, is no bid
    if best and (bid * 10 < best.roll or (leader and bid <= best.roll)) then return false end
    local p = person(auction, sender, nil, classOf(sender, guid))
    if not p.roll or bid > p.roll then p.roll = bid end
    auction.ends = t + BID_TIME
    auction.count, auction.closing = nil, nil
    if lastLink then lastLink.at = t end
    changed()
    wake()
    return true
end

------------------------------------------------------------------------------------------------ what the trade window proves

local deal
local function readTrade()
    local name = bare((unitName("NPC")))
    if not name then return end
    local out = { name = name, gave = {}, took = {} }
    for i = 1, 6 do
        local mineLink = words((ask(rawget(_G, "GetTradePlayerItemLink"), i)))
        local other = words((ask(rawget(_G, "GetTradeTargetItemLink"), i)))
        if mineLink then out.gave[#out.gave + 1] = mineLink end
        if other then out.took[#out.took + 1] = other end
    end
    out.paid = floor((Core.Num(ask(rawget(_G, "GetPlayerTradeMoney"))) or 0) / 10000)
    out.got = floor((Core.Num(ask(rawget(_G, "GetTargetTradeMoney"))) or 0) / 10000)
    deal = out
end

-- The trade went through: whoever got the item has it, and gold for a single item is its price.
function Log.Traded(d)
    if not (d and enabled()) then return false end
    local any = false
    local function moved(links, name, me, money)
        for _, link in ipairs(links) do
            local id = itemID(link)
            local best, owed
            for _, e in ipairs(Log.List()) do
                if now() - e.at > TRADE_TIME then break end
                if e.id == id and e.kind ~= "loot" and not e.got and not e.unsold then
                    if e.winner == name then
                        if money == 0 or #links > 1 or e.value == money then best = e break end
                        owed = owed or e
                    end
                    if not e.winner and not e.live then best = best or e end
                end
            end
            best = best or owed
            if best then
                local p = person(best, name, me)
                win(best, name, me, best.kind == "bid" and #links == 1 and money > 0 and money or p.roll)
                best.got, any = true, true
            end
        end
    end
    moved(d.gave, d.name, false, d.got)
    moved(d.took, (mine()), true, d.paid)
    if any then changed() end
    return any
end

-- Written in by hand: name nil = nobody took it.
function Log.Correct(e, name, value)
    e.unsold, e.tie, e.passed = nil, nil, nil
    e.winner, e.winnerMe, e.value, e.pick = nil, nil, nil, nil
    if name then
        win(e, name, isMine(name), value)
        e.byHand = true
    else
        e.unsold = true
        finish(e)
    end
    changed()
end

------------------------------------------------------------------------------------------------ what the rows say

function Log.Clear()
    local b = book()
    if not b then return end
    b.list, b.got = {}, {}
    live, folded, auction = {}, {}, nil
    changed()
end

local function comma(n)
    local s = tostring(floor(n))
    while true do
        local more, count = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
        if count == 0 then return s end
        s = more
    end
end

local function gold(n) return comma(n) .. ns.T("골", "g") end

local function pickText(pick)
    if pick == "need" then return ns.T("입찰", "Need") end
    if pick == "off" then return ns.T("입찰(부)", "Need (off)") end
    if pick == "greed" then return ns.T("차비", "Greed") end
    if pick == "de" then return ns.T("마추", "DE") end
    if pick == "mog" then return ns.T("형상", "Transmog") end
    if pick == "pass" then return ns.T("포기", "Pass") end
    return nil
end

local function waitText(e) return e.live and ns.T("고르는 중", "Choosing") or ns.T("안 굴림", "No roll") end

local function valueText(e, p)
    if e.kind == "bid" then return p.roll and gold(p.roll) or "", COLORS.gold end
    if e.kind == "dice" then return tostring(p.roll or ""), COLORS.wait end
    local pick = p.pick or "wait"
    local text = pickText(pick) or waitText(e)
    if p.roll then text = text .. " " .. p.roll end
    if not p.pick and e.winner == p.name then text = p.roll and tostring(p.roll) or "" end
    return text, COLORS[pick] or COLORS.wait
end

-- in the list of ranks the colour tells the choice, so the number alone is enough
local function shortValue(e, p)
    if e.kind == "loot" and p.roll then return tostring(p.roll), COLORS[p.pick or "wait"] or COLORS.wait end
    return valueText(e, p)
end

local function firstName(name) return name:match("^(%S+)") or name end

local function resultText(e)
    if e.winner then
        local value = e.kind == "bid" and e.value and gold(e.value) or e.value
        return firstName(e.winner) .. (value and " " .. value or ""), COLORS.win
    end
    if e.passed then return ns.T("전원 포기", "All passed"), COLORS.soft end
    if e.unsold then return ns.T("유찰", "Not sold"), COLORS.soft end
    if e.tie then return ns.T("동점", "Tie"), COLORS.live end
    if e.live then
        local best = e.kind ~= "loot" and top(e) or nil
        if best then return firstName(best.name) .. " " .. valueText(e, best), COLORS.live end
        return ns.T("진행 중", "Rolling"), COLORS.live
    end
    local best = e.kind == "bid" and top(e) or nil
    if best then return ns.F("확인 필요: %s %s", "Check: %s %s", firstName(best.name), gold(best.roll)), COLORS.check end
    return ns.T("결과 확인 못 함", "Result not seen"), COLORS.soft
end

local function title(e)
    if e.kind == "dice" then
        local range = ns.F("/주사위 %d-%d", "/roll %d-%d", e.low or 1, e.high or 100)
        return e.name and (e.high or 100) == 100 and e.name or e.name and e.name .. "  " .. range or range
    end
    return e.name or "?"
end

local function sorted(e)
    local out = {}
    for i, p in ipairs(e.people) do out[i] = { p = p, i = i, won = e.winner ~= nil and p.name == e.winner } end
    sort(out, function(a, b)
        if a.won ~= b.won then return a.won end
        local x, y = a.p, b.p
        if e.kind == "loot" then
            local ox, oy = ORDER[x.pick or "wait"] or 6, ORDER[y.pick or "wait"] or 6
            if ox ~= oy then return ox < oy end
        end
        local rx, ry = x.roll or -1, y.roll or -1
        if rx ~= ry then return rx > ry end
        return a.i < b.i
    end)
    for i = 1, #out do out[i] = out[i].p end
    return out
end
Log.Sorted = sorted

-- The players in the running (ranked), and how many passed or have not chosen: a raid's list is mostly passes.
local function split(e)
    local ranked, counts = {}, {}
    for _, p in ipairs(sorted(e)) do
        local pick = p.pick or "wait"
        if e.kind ~= "loot" or p.roll or p.name == e.winner or (pick ~= "pass" and pick ~= "wait") then ranked[#ranked + 1] = p end
        if e.kind == "loot" and (p.pick or p.name ~= e.winner) then counts[pick] = (counts[pick] or 0) + 1 end
    end
    return ranked, counts
end

local COUNTED = { "need", "off", "mog", "greed", "de", "wait", "pass" }
local function countText(e, counts)
    local out = {}
    for _, pick in ipairs(COUNTED) do
        if counts[pick] then
            local c = COLORS[pick]
            out[#out + 1] = ("|cff%02x%02x%02x%s %d|r"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255),
                pickText(pick) or waitText(e), counts[pick])
        end
    end
    return concat(out, "  ")
end

------------------------------------------------------------------------------------------------ the rows

local function has(text) return type(text) == "string" and text:lower():find(find, 1, true) ~= nil end

local function wanted(e)
    if find == "" or has(e.name) or has(e.place) or has(e.boss) or has(e.winner) then return true end
    for _, p in ipairs(e.people or {}) do
        if has(p.name) then return true end
    end
    return false
end

local function isOpen(key, usual)
    if folded[key] == nil then return usual end
    return not folded[key]
end

local function stamp(t)
    local ok, text = pcall(date, "%m-%d %H:%M", t)
    return ok and text or ""
end

-- An item's line, and unfolded the counts and the ranks side by side. most: so many ranks, then "more".
local function itemLines(rows, e, key, usual, columns, most)
    local on = isOpen(key, usual)
    rows[#rows + 1] = { key = key, kind = "item", entry = e, open = on }
    if not on then return end
    local ranked, counts = split(e)
    if next(counts) then rows[#rows + 1] = { key = key .. "|n", kind = "counts", entry = e, text = countText(e, counts) } end
    local all = isOpen(key .. "|all", false)
    if e.kind == "bid" then columns = max(1, floor(columns * CELL_WIDTH / BID_WIDTH)) end
    local shown = {}
    for i, p in ipairs(ranked) do
        if all or not most or #ranked <= most or i <= most then
            shown[#shown + 1] = { p = p, rank = i }
        elseif p.me then
            shown[most] = { p = p, rank = i }
        end
    end
    for i = 1, #shown, columns do
        local cells = {}
        for c = 0, columns - 1 do cells[c + 1] = shown[i + c] end
        rows[#rows + 1] = { key = key .. "|" .. i, kind = "people", entry = e, cells = cells, columns = columns }
    end
    if e.kind ~= "loot" and not e.live then
        rows[#rows + 1] = { key = key .. "|fix", kind = "fix", entry = e,
            text = e.winner and ns.T("받은 사람 고치기", "Change who got it") or ns.T("받은 사람 직접 적기", "Write in who got it") }
    end
    if most and #ranked > most then
        rows[#rows + 1] = { key = key .. "|all", kind = "more", open = all,
            text = all and ns.T("순위 줄이기", "Show fewer") or ns.F("외 %d명 더 보기", "Show %d more", #ranked - #shown) }
    end
end

-- Newest run first, in it the bosses in the order they died last, then the drops.
local function runs(list, into)
    for _, e in ipairs(list) do
        if wanted(e) then
            local key = tostring(e.run) .. "|" .. tostring(e.place)
            local r = into[key]
            if not r then
                r = { key = key, at = e.run, place = e.place, who = e.who, bosses = {}, order = {}, all = {}, count = 0 }
                into[key] = r
                into[#into + 1] = r
            end
            r.count = r.count + 1
            r.all[#r.all + 1] = e
            local boss = e.boss or ""
            if not r.bosses[boss] then
                r.bosses[boss] = {}
                r.order[#r.order + 1] = boss
            end
            insert(r.bosses[boss], e)
        end
    end
    sort(into, function(a, b)
        if a.at ~= b.at then return a.at > b.at end
        return a.key < b.key
    end)
    return into
end

local function header(rows, r, i, right)
    local me = ns.player and ns.player.display
    local text = stamp(r.at) .. "  " .. (r.place or "?")
    if r.who and me and r.who ~= me then text = text .. "  (" .. r.who .. ")" end
    local key = "run|" .. r.key
    local on = isOpen(key, i == 1 or find ~= "")
    rows[#rows + 1] = { key = key, kind = "run", text = text, right = right, open = on }
    return on
end

local function itemRows(columns)
    local rows = {}
    for i, r in ipairs(runs(Log.List(), {})) do
        if header(rows, r, i, ns.F("%d건", "Items: %d", r.count)) then
            for _, boss in ipairs(r.order) do
                local key = "boss|" .. r.key .. "|" .. boss
                local list = r.bosses[boss]
                local on = isOpen(key, true)
                rows[#rows + 1] = { key = key, kind = "boss", open = on, right = tostring(#list),
                    text = boss ~= "" and boss or ns.T("일반 몹·그 밖", "Trash and other") }
                if on then
                    for _, e in ipairs(list) do itemLines(rows, e, "item|" .. e.seq, false, columns) end
                end
            end
        end
    end
    return rows
end

local function peopleRows()
    local rows, all = {}, {}
    for _, e in ipairs(Log.List()) do
        if e.winner and e.id then all[#all + 1] = e end
    end
    for i, g in ipairs(Log.Got()) do
        all[#all + 1] = { seq = "g" .. i, kind = "got", at = g.at, run = g.run, place = g.place, boss = g.boss, who = g.who, id = g.id,
            link = g.link, name = g.name, icon = g.icon, quality = g.quality, winner = g.owner, class = g.class, people = {} }
    end
    for i, r in ipairs(runs(all, {})) do
        if header(rows, r, i, ns.F("%d개", "Items: %d", r.count)) then
            local people = {}
            for _, e in ipairs(r.all) do
                local p = people[e.winner]
                if not p then
                    p = { name = e.winner, items = {}, class = e.class }
                    people[e.winner] = p
                    people[#people + 1] = p
                end
                for _, one in ipairs(e.people) do
                    if one.name == e.winner then p.class, p.me = p.class or one.class, p.me or one.me end
                end
                insert(p.items, e)
            end
            sort(people, function(a, b)
                if #a.items ~= #b.items then return #a.items > #b.items end
                return a.name < b.name
            end)
            for _, p in ipairs(people) do
                local key = "who|" .. r.key .. "|" .. p.name
                local on = isOpen(key, #people <= 5 or find ~= "")
                rows[#rows + 1] = { key = key, kind = "who", person = p, open = on, right = ns.F("%d개", "Items: %d", #p.items) }
                if on then
                    for _, e in ipairs(p.items) do rows[#rows + 1] = { key = key .. e.seq, kind = "gain", entry = e } end
                end
            end
        end
    end
    return rows
end

function Log.Rows(which, columns)
    if (which or view) == "people" then return peopleRows() end
    return itemRows(columns or 2)
end

-- What is being rolled right now: the first two items open, the others one line each.
function Log.LiveRows()
    local rows, n = {}, 0
    for pass = 1, 2 do
        for _, e in ipairs(live) do
            if (pass == 1) == (e.live == true) then
                n = n + 1
                itemLines(rows, e, "live|" .. e.seq, n <= LIVE_OPEN, 2, LIVE_RANKS)
            end
        end
    end
    return rows
end

local function gainText(e)
    local how
    if e.kind == "loot" then
        how = pickText(e.pick)
        if how and e.value then how = how .. " " .. e.value end
    elseif e.kind == "bid" then
        how = e.value and gold(e.value) or ns.T("낙찰", "Bought")
    elseif e.kind == "dice" then
        how = ns.F("주사위 1등 %d", "Top roll %d", e.value or 0)
    end
    return how or ns.T("획득", "Looted")
end

local function classColor(p)
    local all = rawget(_G, "RAID_CLASS_COLORS")
    local c = p.class and type(all) == "table" and all[p.class] or nil
    if c and c.r then return c.r, c.g, c.b end
    return 0.92, 0.95, 0.98
end

------------------------------------------------------------------------------------------------ drawing

local INDENT = { run = 3, boss = 9, item = 15, counts = 33, more = 33, fix = 33, who = 9, gain = 24 }
local CELLS = 18           -- where the ranks begin

local function makeCell(row, i)
    local cell = CreateFrame("Frame", nil, row)
    cell:SetHeight(ROW)
    cell.back = cell:CreateTexture(nil, "BACKGROUND")
    cell.back:SetAllPoints(cell)
    cell.back:SetColorTexture(COLORS.win[1], COLORS.win[2], COLORS.win[3], 0.20)
    cell.rank = cell:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    cell.rank:SetPoint("RIGHT", cell, "LEFT", 17, 0)
    cell.rank:SetJustifyH("RIGHT")
    cell.value = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cell.value:SetPoint("RIGHT", cell, "RIGHT", -5, 0)
    cell.value:SetJustifyH("RIGHT")
    cell.name = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cell.name:SetPoint("LEFT", cell, "LEFT", 21, 0)
    cell.name:SetPoint("RIGHT", cell.value, "LEFT", -4, 0)
    cell.name:SetJustifyH("LEFT")
    cell.name:SetWordWrap(false)
    row.cells[i] = cell
    return cell
end

-- The first name alone, unless two players of the item share it.
local function nameIn(e, p)
    local first = firstName(p.name)
    for _, other in ipairs(e.people) do
        if other ~= p and firstName(other.name) == first then return p.name end
    end
    return first
end

local function drawCells(row, item)
    local wide = floor(((row:GetWidth() or 0) - CELLS) / item.columns)
    for i = 1, max(#row.cells, item.columns) do
        local at = item.cells[i]
        local cell = row.cells[i] or (at and makeCell(row, i))
        if at then
            local e, p = item.entry, at.p
            cell:SetWidth(max(1, wide - 3))
            cell:SetPoint("LEFT", row, "LEFT", CELLS + (i - 1) * wide, 0)
            cell.back:SetShown(e.winner == p.name)
            cell.rank:SetText(at.rank)
            cell.name:SetText(nameIn(e, p))
            cell.name:SetTextColor(classColor(p))
            local text, c = shortValue(e, p)
            cell.value:SetText(text)
            cell.value:SetTextColor(c[1], c[2], c[3])
            cell:Show()
        elseif cell then
            cell:Hide()
        end
    end
end

local function makeRow(row)
    row.cells = {}
    row.back = row:CreateTexture(nil, "BACKGROUND")
    row.back:SetAllPoints(row)
    row.sign = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ROW - 3, ROW - 3)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.right = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.right:SetPoint("RIGHT", row, "RIGHT", -5, 0)
    row.right:SetJustifyH("RIGHT")
    row.right:SetWordWrap(false)
    row.left = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.left:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
    row.left:SetJustifyH("LEFT")
    row.left:SetWordWrap(false)
end

local function put(region, text, r, g, b)
    region:SetText(text)
    region:SetTextColor(r, g, b)
end

local function drawRow(row, item)
    local kind, e = item.kind, item.entry
    local W = ns.Widgets
    if kind == "people" then
        row.back:Hide() row.icon:Hide()
        row.left:SetText("") row.right:SetText("") row.sign:SetText("")
        return drawCells(row, item)
    end
    for _, cell in ipairs(row.cells) do cell:Hide() end
    local x = INDENT[kind]
    row.sign:SetText(item.open ~= nil and kind ~= "more" and (item.open and "-" or "+") or "")
    row.sign:SetPoint("LEFT", row, "LEFT", x, 0)
    if item.open ~= nil and kind ~= "more" then x = x + 10 end
    row.icon:SetShown(kind == "item" or kind == "gain")
    if row.icon:IsShown() then
        row.icon:SetTexture(e.icon or 134400)
        row.icon:SetPoint("LEFT", row, "LEFT", x, 0)
        x = x + ROW
    end
    row.left:SetPoint("LEFT", row, "LEFT", x, 0)
    row.back:SetShown(kind == "run" or kind == "item")
    if kind == "run" then
        row.back:SetColorTexture(1, 0.827, 0.373, 0.12)
        put(row.left, item.text, 1, 0.827, 0.373)
        put(row.right, item.right, 0.72, 0.76, 0.82)
    elseif kind == "boss" then
        put(row.left, item.text, 0.62, 0.82, 0.98)
        put(row.right, item.right, 0.58, 0.62, 0.68)
    elseif kind == "item" then
        row.back:SetColorTexture(1, 1, 1, 0.05)
        put(row.left, title(e), W.QualityColor(e.quality or 1))
        local text, c = resultText(e)
        put(row.right, text, c[1], c[2], c[3])
    elseif kind == "counts" then
        put(row.left, item.text, 1, 1, 1)
        row.right:SetText("")
    elseif kind == "more" or kind == "fix" then
        put(row.left, item.text, 0.55, 0.80, 0.98)
        row.right:SetText("")
    elseif kind == "who" then
        put(row.left, item.person.name, classColor(item.person))
        put(row.right, item.right, 0.72, 0.76, 0.82)
    else
        put(row.left, e.name or "?", W.QualityColor(e.quality or 1))
        put(row.right, gainText(e), 0.72, 0.84, 0.98)
    end
end

-- Everybody of the item, two to a line so that forty still fit the screen.
local function tipPeople(e)
    local people = sorted(e)
    local half = #people > 12 and math.ceil(#people / 2) or #people
    local function said(p)
        local text, c = valueText(e, p)
        local r, g, b = classColor(p)
        return ("|cff%02x%02x%02x%s|r |cff%02x%02x%02x%s|r"):format(floor(r * 255), floor(g * 255), floor(b * 255), p.name,
            floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255), text)
    end
    for i = 1, half do
        local other = half < #people and people[half + i] or nil
        GameTooltip:AddDoubleLine(said(people[i]), other and said(other) or " ", 1, 1, 1, 1, 1, 1)
    end
end

local function tip(row, item)
    local e, kind = item.entry, item.kind
    if not (GameTooltip and e) or kind == "fix" then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if kind == "counts" or kind == "people" then
        GameTooltip:SetText(title(e), ns.Widgets.QualityColor(e.quality or 1))
        tipPeople(e)
        GameTooltip:Show()
        return
    end
    if not (e.link and pcall(GameTooltip.SetHyperlink, GameTooltip, e.link)) then
        GameTooltip:SetText(title(e), ns.Widgets.QualityColor(e.quality or 1))
    end
    if e.eval then GameTooltip:AddDoubleLine(ns.T("내 평가", "My Eval"), e.eval, 0.72, 0.78, 0.85, 1, 1, 1) end
    if e.winner then GameTooltip:AddDoubleLine(e.winner, gainText(e), 0.45, 0.92, 0.58, 0.72, 0.84, 0.98) end
    if e.kind == "bid" then GameTooltip:AddLine(ns.T("골드 경매", "Auction"), 1, 0.82, 0.25) end
    if e.kind == "dice" then GameTooltip:AddLine(ns.F("/주사위 %d-%d", "/roll %d-%d", e.low or 1, e.high or 100), 0.72, 0.76, 0.82) end
    if e.boss then GameTooltip:AddLine(e.boss, 0.62, 0.82, 0.98) end
    if e.link then GameTooltip:AddLine(ns.T("Shift+클릭: 채팅창에 아이템 링크", "Shift+click: link item in chat"), 0.55, 0.65, 0.75, true) end
    GameTooltip:Show()
end

local function redraw()
    if window then window:Refresh() end
    if small then small:Refresh() end
end

local function click(item)
    keep()
    local e = item.entry
    if e and e.link and IsShiftKeyDown and IsShiftKeyDown() then
        local putLink = api("ChatFrameUtil", "InsertLink") or rawget(_G, "ChatEdit_InsertLink")
        ask(putLink, e.link)
        return
    end
    if item.kind == "fix" then return Log.Edit(e) end
    if item.open ~= nil then
        folded[item.key] = item.open
        redraw()
    end
end

------------------------------------------------------------------------------------------------ writing in who got it

local editor
function Log.Editor()
    if editor then return editor end
    local W = ns.Widgets
    editor = W.Window({
        name = "BayzUIBestGearRollEdit", title = { "받은 사람 적기", "Who got it" }, width = 230, height = 142,
        topics = { "language" },
        build = function(w, _, body)
            w.item = W.Label(body, nil)
            w.item:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
            w.item:SetPoint("RIGHT", body, "RIGHT", 0, 0)
            w.item:SetWordWrap(false)
            w.who = W.Menu(body, { width = 210, height = 20, maxRows = 14,
                items = function()
                    local out, seen = {}, {}
                    for _, p in ipairs(sorted(w.entry)) do
                        seen[p.name] = true
                        out[#out + 1] = { value = p.name, text = p.name .. (p.roll and "  " .. valueText(w.entry, p) or "") }
                    end
                    for _, n in ipairs(groupNames()) do
                        if not seen[n[1]] then
                            seen[n[1]] = true
                            out[#out + 1] = { value = n[1], text = n[1] }
                        end
                    end
                    return out
                end,
                get = function() return w.name end,
                set = function(name)
                    w.name = name
                    for _, p in ipairs(w.entry.people) do
                        if p.name == name and p.roll then w.price:SetText(tostring(p.roll)) end
                    end
                end })
            w.who:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -18)
            w.price = W.Input(body, { width = 210, height = 20, maxLetters = 12, placeholder = { "금액 (예: 1만5천)", "Price (such as 1.5k)" } })
            w.price:SetPoint("TOPLEFT", w.who, "BOTTOMLEFT", 0, -5)
            w.save = W.Button(body, { text = { "저장", "Save" }, width = 102, height = 20, onClick = function()
                local typed = w.price:GetText() or ""
                local value = tonumber(typed) or amount(typed)
                if not w.name or (typed ~= "" and not value) then return end
                Log.Correct(w.entry, w.name, value)
                w:Close()
            end })
            w.save:SetPoint("TOPLEFT", w.price, "BOTTOMLEFT", 0, -7)
            w.none = W.Button(body, { text = { "아무도 안 받음", "Nobody" }, width = 102, height = 20, onClick = function()
                Log.Correct(w.entry, nil)
                w:Close()
            end })
            w.none:SetPoint("LEFT", w.save, "RIGHT", 6, 0)
        end,
        refresh = function(w)
            w.item:SetText(title(w.entry))
            w.item:SetTextColor(W.QualityColor(w.entry.quality or 1))
            w.price:SetShown(w.entry.kind == "bid")
            w.who:Sync()
        end,
    })
    return editor
end

function Log.Edit(e)
    local w = Log.Editor()
    local best = top(e)
    w.entry, w.name = e, e.winner or (best and best.name)
    w:Open()
    w.price:SetText(e.kind == "bid" and tostring(e.value or (best and best.roll) or "") or "")
    w:Refresh()
    return w
end

------------------------------------------------------------------------------------------------ the small window of the running rolls

local function liveTop()
    local frame = small.frame
    local left, up = Core.Num(frame:GetLeft()), Core.Num(frame:GetTop())
    if left and up then return left, up end
end

-- As high as its rows; it grows downwards and never past LIVE_ROWS rows.
local function liveFit(rows)
    local frame = small.frame
    local height = LIVE_EDGE + max(1, min(LIVE_ROWS, rows)) * ROW
    if floor((frame:GetHeight() or 0) + 0.5) == height then return end
    local left, up = liveTop()
    frame:SetHeight(height)
    if left then
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, max(up, height))
    end
end

function Log.Live()
    if small then return small end
    local W = ns.Widgets
    if not (W and type(W.Window) == "function") then return nil end
    small = W.Window({
        name = LIVE_WINDOW, title = { "주사위", "Rolls" }, width = LIVE_WIDTH, height = LIVE_EDGE + 6 * ROW,
        posKey = "rollLivePoint", alphaKey = "mainAlpha", default = { "TOPLEFT", "LEFT", 20, 140 },
        topics = { "loot-history", "language" },
        build = function(w, _, body)
            w.all = W.Button(w.header, { text = { "지난 기록", "History" }, width = 74, height = 18,
                onClick = function()
                    Log.Open()
                    w:Close()
                end,
                tip = { "저장된 주사위·경매·획득 기록을 엽니다.", "Opens the saved rolls, auctions and loot." } })
            w.all:SetPoint("RIGHT", w.close, "LEFT", -5, 0)
            w.list = W.List(body, { rowHeight = ROW, window = w, select = false, key = function(item) return item.key end,
                create = makeRow, draw = drawRow, onEnter = tip, onClick = click })
            w.list.frame:SetPoint("TOPLEFT", body, "TOPLEFT", -5, 5)
            w.list.frame:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 5, -5)
            w.header:HookScript("OnDragStart", function() keep() end)
            w.header:HookScript("OnDragStop", function()
                local left, up = liveTop()
                if left then ns.db.rollLivePoint = { "TOPLEFT", "BOTTOMLEFT", left, up } end
            end)
        end,
        refresh = function(w)
            local rows = Log.LiveRows()
            liveFit(#rows)
            w.list:SetItems(rows)
            if auto.on then stepAside() end
        end,
        onHide = function(w)
            if w.frame:IsShown() then return end
            if auto.on or anyLive() then auto.muted = anyLive() end
            auto.on = false
        end,
    })
    return small
end

------------------------------------------------------------------------------------------------ the history window

local sure
local function clearClick()
    if sure and Core.Now() - sure < 4 then
        sure = nil
        Log.Clear()
    else
        sure = Core.Now()
        Core.Defer("roll-log-sure", function()
            sure = nil
            redraw()
        end, 4)
    end
    redraw()
end

local function columnsOf(w)
    return max(1, floor(((Core.Num(w.list.frame:GetWidth()) or 0) - CELLS - 10) / CELL_WIDTH))
end

local function build(win_, _, body)
    local W = ns.Widgets
    win_.tabs = W.Tabs(body, {
        items = { { key = "items", text = { "아이템별", "Items" }, width = 66 },
            { key = "people", text = { "사람별", "Players" }, width = 66 } },
        height = 18, selected = view,
        onSelect = function(key)
            view = key
            win_.list:Reset()
            win_:Refresh()
        end,
    })
    win_.tabs.frame:SetPoint("TOPLEFT", body, "TOPLEFT", -4, 4)
    win_.search = W.Input(body, { width = 100, height = 18, maxLetters = 40, placeholder = { "검색", "Search" },
        onChange = function(text)
            local typed = text:lower():gsub("^%s+", ""):gsub("%s+$", "")
            if typed == find then return end
            find = typed
            win_:Refresh()
        end })
    win_.search:SetPoint("TOPLEFT", win_.tabs.frame, "TOPRIGHT", 6, 0)
    win_.search:SetPoint("RIGHT", body, "RIGHT", 4, 0)

    win_.list = W.List(body, {
        rowHeight = ROW, window = win_, select = false,
        key = function(item) return item.key end,
        empty = { "아직 기록이 없습니다.\n던전·공격대에서 주사위를 굴리면 저절로 기록됩니다.",
            "Nothing recorded yet.\nRolls in dungeons and raids are recorded automatically." },
        create = makeRow, draw = drawRow, onEnter = tip, onClick = click,
    })
    win_.list.frame:SetPoint("TOPLEFT", body, "TOPLEFT", -4, -18)
    win_.list.frame:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 4, 18)
    win_.frame:HookScript("OnSizeChanged", function()
        if win_.columns and win_.columns ~= columnsOf(win_) then win_:Refresh() end
    end)

    win_.clearBtn = W.Button(body, { text = { "기록 지우기", "Clear History" }, width = 116, height = 18, tone = "red",
        onClick = clearClick,
        tip = { "저장된 주사위·경매·획득 기록을 모두 지웁니다. 두 번 눌러야 지워집니다.",
            "Deletes every saved roll, auction and loot record. Takes two clicks." } })
    win_.clearBtn:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -10, -5)
    win_.countText = body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win_.countText:SetPoint("LEFT", body, "BOTTOMLEFT", -2, 4)
    win_.countText:SetPoint("RIGHT", win_.clearBtn, "LEFT", -6, 0)
    win_.countText:SetJustifyH("LEFT")
    win_.countText:SetWordWrap(false)
end

function Log.Window()
    if window then return window end
    local W = ns.Widgets
    if not (W and type(W.Window) == "function") then return nil end
    window = W.Window({
        name = WINDOW, title = { "주사위 입찰 기록", "Loot Roll History" },
        width = 300, height = 280, posKey = "rollLogPoint", alphaKey = "mainAlpha", default = { "LEFT", "LEFT", 20, 40 },
        resize = { key = "rollLogSize", minW = 270, maxW = 640, minH = 170, maxH = 700 },
        topics = { "loot-history", "language" },
        build = build,
        refresh = function(w)
            w.columns = columnsOf(w)
            w.list:SetItems(Log.Rows(nil, w.columns))
            w.countText:SetText(ns.F("저장 %d/%d건, 획득 %d/%d건", "Saved %d/%d, looted %d/%d",
                #Log.List(), MAX_ITEMS, #Log.Got(), MAX_GOT))
            if sure then
                W.SetText(w.clearBtn.text, "한 번 더 눌러 삭제", "Click again to delete")
            else
                W.SetText(w.clearBtn.text, "기록 지우기", "Clear History")
            end
            W.Enable(w.clearBtn, #Log.List() + #Log.Got() > 0)
        end,
    })
    return window
end

function Log.IsOpen() return window ~= nil and window:IsOpen() end

function Log.Open()
    local w = Log.Window()
    return w and w:Open() or nil
end

function Log.Close()
    if window then window:Close() end
end

function Log.Toggle()
    if Log.IsOpen() then
        Log.Close()
        return false
    end
    Log.Open()
    return true
end

------------------------------------------------------------------------------------------------ events

Core.Ready(function()
    if ns.db and not ns.db.rollLogSmall then             -- sizes saved for the wide window of before
        ns.db.rollLogSmall, ns.db.rollLogSize = true, nil
    end
    for _, e in ipairs(Log.List()) do
        e.live, e.ends, e.over, e.handle, e.loot, e.rollID = nil, nil, nil, nil, nil, nil
        e.count, e.closing, e.named, e.namedAt = nil, nil, nil, nil
        if type(e.people) ~= "table" then e.people = {} end
        if e.kind == "loot" and type(e.key) == "string" and e.key:sub(1, 2) == "0:" then e.boss = nil end   -- saved with that name before
    end
    if type(hooksecurefunc) == "function" and type(rawget(_G, "RollOnLoot")) == "function" then
        pcall(hooksecurefunc, "RollOnLoot", function(rollID, rollType) Log.Choose(rollID, rollType) end)
    end
    Core.On("START_LOOT_ROLL", function(_, rollID, millis, loot) Log.Start(rollID, millis, loot) end)
    Core.On("LOOT_HISTORY_UPDATE_DROP", onDrop)
    Core.On("LOOT_HISTORY_UPDATE_ENCOUNTER", onEncounterDrops)
    Core.On("CHAT_MSG_LOOT", function(_, msg) Log.Chat(msg) end)
    Core.On("CHAT_MSG_SYSTEM", function(_, msg) Log.Dice(msg) end)
    Core.On("TRADE_SHOW", function() deal = nil end)
    Core.On("TRADE_ACCEPT_UPDATE", readTrade)
    Core.On("UI_INFO_MESSAGE", function(_, _, msg)
        local done = words(rawget(_G, "ERR_TRADE_COMPLETE"))
        if deal and done and words(msg) == done then
            local d = deal
            deal = nil
            Log.Traded(d)
        end
    end)
    Core.On("ENCOUNTER_END", function(_, _, name, _, _, success)
        if Core.Num(success) == 1 and words(name) and book() then lastBoss = { name = name, at = now(), run = run().id } end
    end)
    for _, event in ipairs({ "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER",
        "CHAT_MSG_RAID_WARNING", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER" }) do
        Core.On(event, function(name, msg, sender, _, _, _, _, _, _, _, _, _, guid) Log.Say(name, msg, sender, guid) end)
    end
end)
