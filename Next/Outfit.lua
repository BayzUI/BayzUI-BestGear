local ADDON, ns = ...

local type, pairs, next, pcall = type, pairs, next, pcall
local max, sort = math.max, table.sort

local Core, Rules = ns.Core, ns.Rules

local Outfit = {}
ns.Outfit = Outfit

local SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }
local MAIN, OFF, RANGED = 16, 17, 18
local IS_SLOT = {}
for i = 1, #SLOTS do IS_SLOT[SLOTS[i]] = true end
Outfit.SLOTS = SLOTS

local function clean(t)
    for key in pairs(t) do t[key] = nil end
    return t
end

local generation = 0
local worn
local changed = {}

local function build()
    generation = generation + 1
    local outfit = { gen = generation, items = {}, loading = {}, ids = {} }
    for i = 1, #SLOTS do
        local slot = SLOTS[i]
        local id = Core.Num(GetInventoryItemID("player", slot))
        if id then
            outfit.ids[slot] = id

            local link = Core.Str(GetInventoryItemLink("player", slot))
            local rec, state
            if link then
                rec, state = ns.Stats.Item(link, 1)
            else
                ns.Stats.Want(id, 1)
            end
            if rec then
                outfit.items[slot] = rec
            elseif state ~= "missing" then
                outfit.loading[slot] = true
            end
        end
    end
    return outfit
end

function Outfit.Worn()
    if not worn then worn = build() end
    return worn
end

function Outfit.Wears(id)
    if not worn then return false end
    for _, there in pairs(worn.ids) do
        if there == id then return true end
    end
    return false
end

function Outfit.Make(items)
    generation = generation + 1
    local outfit = { gen = generation, items = {}, loading = {}, ids = {}, made = true }
    if type(items) ~= "table" then return outfit end
    for i = 1, #SLOTS do
        local slot = SLOTS[i]
        local value = items[slot]
        if type(value) == "table" then
            outfit.items[slot], outfit.ids[slot] = value, value.id
        elseif value ~= nil then
            local rec, state = ns.Stats.Item(value, 2)
            if rec then
                outfit.items[slot], outfit.ids[slot] = rec, rec.id
            elseif state == "loading" then
                outfit.loading[slot] = true
            end
        end
    end
    return outfit
end

local function renew()
    local slots = {}
    for slot in pairs(changed) do slots[#slots + 1] = slot end
    sort(slots)
    clean(changed)
    worn = nil
    Core.Tell("outfit", slots)
end

Core.On("PLAYER_EQUIPMENT_CHANGED", function(_, slot)
    slot = Core.Num(slot)
    if slot then
        if not IS_SLOT[slot] then return end
        changed[slot] = true
    end
    Core.Defer("outfit.changed", renew, 0.1)
end)

Core.Listen("item", function(_, id)
    if not worn or not next(worn.loading) then return end
    for slot in pairs(worn.loading) do
        if worn.ids[slot] == id then
            changed[slot] = true
            Core.Defer("outfit.changed", renew, 0)
        end
    end
end)

function Outfit.DualWield(class, level)
    local player = ns.player
    if class == player.class and type(CanDualWield) == "function" then
        local ok, answer = pcall(CanDualWield)
        if ok and not Core.Secret(answer) then

            if answer then return true end
            if (level or 0) <= (player.level or 0) then return false end
        end
    end
    return Rules.DualWield(class, level)
end

function Outfit.Usable(rec, class, level)
    if type(rec) ~= "table" then return false, "class" end
    if rec.classes and not rec.classes[class] then return false, "class" end
    local ok, reason
    if rec.equipLoc == "INVTYPE_WEAPONOFFHAND" and rec.classID == Rules.ITEM_CLASS.WEAPON then

        ok, reason = Rules.Wearable(class, level, "INVTYPE_WEAPON", rec.classID, rec.subID)
        if ok and not Outfit.DualWield(class, level) then
            ok, reason = false, (Rules.classes[class].dualWield and "level" or "class")
        end
    else
        ok, reason = Rules.Wearable(class, level, rec.equipLoc, rec.classID, rec.subID)
    end
    if not ok then return false, reason or "class" end
    if (rec.req or 0) > (level or 0) then return false, "level" end
    return true
end

function Outfit.NeedLevel(rec, class, level)
    if type(rec) ~= "table" then return nil, "class" end
    level = max(level or 1, rec.req or 0)
    local ok, reason = Outfit.Usable(rec, class, level)
    if ok then return level end
    if reason ~= "level" then return nil, reason end
    for later = level + 1, Rules.caps.level do
        ok, reason = Outfit.Usable(rec, class, later)
        if ok then return later end
        if reason ~= "level" then return nil, reason end
    end
    return nil, "level"
end

local OFF_LOCS = { INVTYPE_WEAPONOFFHAND = true, INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }

local function isCleared(clear, slot)
    for i = 1, #clear do
        if clear[i] == slot then return true end
    end
    return false
end

local function overLimit(items, placement, rec)
    if not rec.unique then return false end
    local same, twins = 0, 0
    for i = 1, #SLOTS do
        local slot = SLOTS[i]
        local there = placement.put[slot]
        if there == nil and not isCleared(placement.clear, slot) then there = items[slot] end
        if there then
            if there.unique == rec.unique then same = same + 1 end
            if rec.uniqueSelf and there.id == rec.id then twins = twins + 1 end
        end
    end
    return same > (rec.uniqueLimit or 1) or twins > 1
end

local function add(list, key, slot, group, label, rec)
    local placement = { key = key, slot = slot, group = group, label = label, put = { [slot] = rec }, clear = {} }
    list[#list + 1] = placement
    return placement
end

function Outfit.Placements(outfit, rec, class, level)
    local list = {}
    if type(rec) ~= "table" then return list end
    local loc = rec.equipLoc
    local groups = Rules.GroupsOf(loc)
    if not groups then return list end
    local items = type(outfit) == "table" and outfit.items or {}
    local twoHander = items[MAIN] ~= nil and items[MAIN].equipLoc == "INVTYPE_2HWEAPON"
    local offGroup = Rules.Group("OFF")
    local offhand

    if loc == "INVTYPE_FINGER" then
        add(list, "FINGER1", 11, "FINGER", ns.T("반지 1", "Ring 1"), rec)
        add(list, "FINGER2", 12, "FINGER", ns.T("반지 2", "Ring 2"), rec)
    elseif loc == "INVTYPE_TRINKET" then
        add(list, "TRINKET1", 13, "TRINKET", ns.T("장신구 1", "Trinket 1"), rec)
        add(list, "TRINKET2", 14, "TRINKET", ns.T("장신구 2", "Trinket 2"), rec)
    elseif loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONMAINHAND" then
        add(list, "MAIN", MAIN, "MAIN1H", ns.T("주무기", "Main hand"), rec)
        if loc == "INVTYPE_WEAPON" and Outfit.DualWield(class, level) then
            offhand = add(list, "OFF", OFF, "OFF", ns.T(offGroup.ko, offGroup.en), rec)
        end
    elseif loc == "INVTYPE_2HWEAPON" then
        local group = Rules.Group("MAIN2H")
        local placement = add(list, "TWOHAND", MAIN, "MAIN2H", ns.T(group.ko, group.en), rec)
        placement.clear[1] = OFF
    elseif OFF_LOCS[loc] then
        offhand = add(list, "OFF", OFF, "OFF", ns.T(offGroup.ko, offGroup.en), rec)
    else
        local group = groups[1]
        add(list, group.key, group.slots[1], group.key, ns.T(group.ko, group.en), rec)
    end
    if offhand and twoHander then
        offhand.clear[1] = MAIN
        offhand.note = ns.T("주무기 필요", "Needs a main hand")
    end

    local ok, reason = Outfit.Usable(rec, class, level)
    for i = 1, #list do
        local placement = list[i]
        if not ok then
            placement.blocked = reason
        elseif overLimit(items, placement, rec) then
            placement.blocked = "unique"
        end
    end
    return list
end

local function part(totals, name)
    local t = totals[name]
    if t then return clean(t) end
    t = {}
    totals[name] = t
    return t
end

function Outfit.Totals(outfit, placement, without, into)
    local totals = type(into) == "table" and into or {}
    local stats, dps, speed, sets = part(totals, "stats"), part(totals, "dps"), part(totals, "speed"), part(totals, "sets")
    local subID, equipLoc, itemsList = part(totals, "subID"), part(totals, "equipLoc"), part(totals, "items")
    dps.main, dps.off, dps.ranged = 0, 0, 0
    totals.partial, totals.loading, totals.offWeapon = false, false, false
    local put = placement and placement.put or nil
    local clear = placement and placement.clear or nil
    local items = outfit.items
    local itemCount = 0
    for i = 1, #SLOTS do
        local slot = SLOTS[i]
        local rec = items[slot]
        local touched = false
        if put then
            if put[slot] ~= nil then
                touched = true
                rec = (not without) and put[slot] or nil
            elseif isCleared(clear, slot) then
                touched = true
                rec = nil
            end
        end
        if rec then
            itemCount = itemCount + 1
            itemsList[itemCount] = { slot = slot, rec = rec }
            for key, amount in pairs(rec.stats) do stats[key] = (stats[key] or 0) + amount end
            if rec.setID then sets[rec.setID] = (sets[rec.setID] or 0) + 1 end
            if rec.partial then totals.partial = true end
            if slot == MAIN then
                dps.main, speed.main, subID.main, equipLoc.main = rec.dps or 0, rec.speed, rec.subID, rec.equipLoc
            elseif slot == OFF then
                dps.off, speed.off, subID.off, equipLoc.off = rec.dps or 0, rec.speed, rec.subID, rec.equipLoc
                totals.offWeapon = rec.classID == Rules.ITEM_CLASS.WEAPON
            elseif slot == RANGED then
                dps.ranged, speed.ranged, subID.ranged, equipLoc.ranged = rec.dps or 0, rec.speed, rec.subID, rec.equipLoc
            end
        elseif not touched and outfit.loading[slot] then
            totals.loading, totals.partial = true, true
        end
    end

    for setID, pieces in pairs(sets) do
        local rows, complete = ns.Stats.SetBonuses(setID)
        if not rows or not complete then totals.partial = true end
        if rows then
            for i = 1, #rows do
                local row = rows[i]
                if row.count <= pieces then
                    if row.known then
                        for key, amount in pairs(row.stats) do stats[key] = (stats[key] or 0) + amount end
                    else
                        totals.partial = true
                    end
                end
            end
        end
    end
    return totals
end

function Outfit.SetChanges(before, after)
    local rows, uncertain = {}, false
    local ids = {}
    for setID in pairs(before.sets) do ids[#ids + 1] = setID end
    for setID in pairs(after.sets) do
        if before.sets[setID] == nil then ids[#ids + 1] = setID end
    end
    if #ids > 1 then sort(ids) end
    for i = 1, #ids do
        local setID = ids[i]
        local was, now = before.sets[setID] or 0, after.sets[setID] or 0
        if was ~= now then
            local bonuses, complete = ns.Stats.SetBonuses(setID)
            if not bonuses or not complete then uncertain = true end
            if bonuses then
                for j = 1, #bonuses do
                    local bonus = bonuses[j]
                    local isOn, wasOn = bonus.count <= now, bonus.count <= was
                    if isOn ~= wasOn then
                        rows[#rows + 1] = { setID = setID, name = ns.Stats.SetName(setID), change = isOn and 1 or -1,
                            count = bonus.count, effect = bonus.text, known = bonus.known }
                    end
                end
            end
        end
    end
    return rows, uncertain
end
