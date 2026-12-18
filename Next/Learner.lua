local ADDON, ns = ...

local type, pairs, tonumber, pcall, rawget = type, pairs, tonumber, pcall, rawget
local find, gsub, match = string.find, string.gsub, string.match

local Core = ns.Core

local Learner = {}
ns.Learner = Learner

local OWNER = "BayzUI-BestGear"
local PENDING_LIMIT, NOTICE_LIMIT, NAME_LIMIT = 200, 10, 64
local COUNTED = { "drops", "quests", "vendors" }

local function itemOf(link)
    link = Core.Str(link)
    if not link then return nil end
    return tonumber(match(link, "item:(%d+)")), link
end

local function creatureOf(guid)
    return tonumber(match(guid, "^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
end

local function whereAmI()
    if type(GetInstanceInfo) == "function" then
        local name, kind, _, _, _, _, _, map = GetInstanceInfo()
        name, kind = Core.Str(name), Core.Str(kind)
        if name and kind and kind ~= "none" then return name, Core.Num(map), kind end
    end
    local zone
    if type(GetRealZoneText) == "function" then zone = Core.Str(GetRealZoneText()) end
    if (zone == nil or zone == "") and type(GetZoneText) == "function" then zone = Core.Str(GetZoneText()) end
    if zone == nil or zone == "" then zone = "?" end
    return zone
end

local function isGrey(id, link)
    local catalog = ns.Catalog
    local quality
    if catalog then
        local _, _, known = catalog.Facts(id)
        quality = known
    end
    if quality == nil then
        local data = _G.BayzUICatalogV1
        if data then quality = data.quality(id) end
    end
    if quality ~= nil then return quality == 0 end

    if type(link) ~= "string" then return false end
    if find(link, "|cnIQ0:", 1, true) then return true end
    local colour = match(link, "|c(%x%x%x%x%x%x%x%x)")
    return colour ~= nil and gsub(colour, "[A-F]", { A = "a", B = "b", C = "c", D = "d", E = "e", F = "f" }) == "ff9d9d9d"
end

local function wanted(id, link)
    local sources = ns.Sources
    return id ~= nil and sources ~= nil and sources.IsGear(id) and not isGrey(id, link)
end

local names, nameRing, nameAt = {}, {}, 0

function Learner.Note(unit)
    local guid, name = Core.Str(UnitGUID(unit)), Core.Str(UnitName(unit))
    if not guid or not name or name == "" then return end
    if names[guid] == nil then
        nameAt = nameAt % NAME_LIMIT + 1
        local old = nameRing[nameAt]
        if old ~= nil then names[old] = nil end
        nameRing[nameAt] = guid
    end
    names[guid] = name

    local id = tonumber(string.match(guid, "^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
    local db = ns.db
    if id and id > 0 and db and ns.Text.Client() == "koKR" and #name <= 256 then
        if db.npcNames == nil then db.npcNames = {} end
        if type(db.npcNames) == "table" and not db.npcNames[id] then
            db.npcNames[id] = name
        end
    end
end

local notices, noticeCount = {}, 0

local function flushNotices()
    if noticeCount == 0 or Core.InCombat() then return end
    local list, count = notices, noticeCount
    notices, noticeCount = {}, 0
    for i = 1, count do print(list[i]) end
end

local function notice(link)
    local db = ns.db
    if not db or not db.learnNotify or type(link) ~= "string" then return end
    local text = "|cffF1BD57BayzUI - Best Gear|r: " .. ns.T("획득처를 기록했습니다: ", "Source recorded: ") .. link
    if Core.InCombat() then

        if noticeCount < NOTICE_LIMIT then
            noticeCount = noticeCount + 1
            notices[noticeCount] = text
        end
    else
        print(text)
    end
end

local pending, pendingCount = {}, 0

local function take(id, kind, entry, link)
    local db, sources = ns.db, ns.Sources
    if not db or db.learn == false or not sources then return end
    local _, complete = sources.Of(id)
    if complete == false then

        if pendingCount < PENDING_LIMIT then
            pendingCount = pendingCount + 1
            pending[pendingCount] = { id, kind, entry, link }
        end
        return
    end
    local known = sources.Known(id)
    if known and kind ~= "vendors" then return end
    if sources.Learn(kind, id, entry) then
        local catalog = ns.Catalog
        if catalog then catalog.Add(id) end
        if not known and kind ~= "vendors" then notice(link) end
    end
end

local function flushPending()
    local sources = ns.Sources
    if pendingCount == 0 or not sources or not sources.Ready() then return end
    local list, count = pending, pendingCount
    pending, pendingCount = {}, 0
    for i = 1, count do
        local p = list[i]
        take(p[1], p[2], p[3], p[4])
    end
end

function Learner.Pending() return pendingCount end

function Learner.Count()
    local learned = ns.db and ns.db.learned
    local count = 0
    if type(learned) ~= "table" then return count end
    for i = 1, #COUNTED do
        local byItem = learned[COUNTED[i]]
        if type(byItem) == "table" then
            for _ in pairs(byItem) do count = count + 1 end
        end
    end
    return count
end

local function enabled()
    local db = ns.db
    return db ~= nil and db.learn ~= false
end

local function onLoot()
    if not enabled() or type(GetNumLootItems) ~= "function" or type(GetLootSlotLink) ~= "function" then return end
    local count = Core.Num(GetNumLootItems()) or 0
    if count < 1 then return end
    local place, map, kind = whereAmI()
    for slot = 1, count do
        local id, link = itemOf(GetLootSlotLink(slot))
        if wanted(id, link) then
            local boss, creature
            local source
            if type(GetLootSourceInfo) == "function" then source = GetLootSourceInfo(slot) end
            local hidden = Core.Secret(source)
            local guid = (not hidden) and Core.Str(source) or nil

            local own = guid ~= nil and find(guid, "^Item") ~= nil
            if guid and not own then
                if find(guid, "^GameObject") then
                    boss = ns.T("상자", "Chest")
                else
                    creature, boss = creatureOf(guid), names[guid]
                end
            end
            if not own and not boss and type(UnitIsDead) == "function" then
                local dead = UnitIsDead("target")
                if not Core.Secret(dead) and dead == true then boss = Core.Str(UnitName("target")) end
            end
            if not own and (guid or hidden or boss) then
                take(id, "drops", { inst = place, boss = boss or ns.T("몹", "Mob"), npc = creature, map = map,
                    instanceType = kind }, link)
            end
        end
    end
end

local function onQuestComplete()
    if not enabled() or type(GetQuestID) ~= "function" or type(GetQuestItemLink) ~= "function" then return end
    local quest = Core.Num(GetQuestID())
    local title = type(GetTitleText) == "function" and Core.Str(GetTitleText()) or nil
    if not quest or quest < 1 or not title then return end
    local _, map, kind = whereAmI()
    local function each(part, count)
        for index = 1, Core.Num(count) or 0 do
            local id, link = itemOf(GetQuestItemLink(part, index))
            if wanted(id, link) then
                take(id, "quests", { qid = quest, title = title, choice = part == "choice", map = map,
                    instanceType = kind }, link)
            end
        end
    end
    if type(GetNumQuestChoices) == "function" then each("choice", GetNumQuestChoices()) end
    if type(GetNumQuestRewards) == "function" then each("reward", GetNumQuestRewards()) end
end

local function asksCurrency(index)
    local frame = C_MerchantFrame
    if type(frame) == "table" and type(frame.GetItemInfo) == "function" then
        local info = frame.GetItemInfo(index)
        local extended = type(info) == "table" and info.hasExtendedCost or nil
        if not Core.Secret(extended) and type(extended) == "boolean" then return extended end
    end
    if type(GetMerchantItemCostInfo) == "function" then
        local count = Core.Num((GetMerchantItemCostInfo(index)))
        if count then return count > 0 end
    end
    return nil
end

local function onMerchant()
    if not enabled() or type(GetMerchantNumItems) ~= "function" or type(GetMerchantItemLink) ~= "function" then return end
    local name = Core.Str(UnitName("npc"))
    if not name or name == "" then return end
    local guid = Core.Str(UnitGUID("npc"))
    local creature = guid and creatureOf(guid) or nil
    local zone, map, kind = whereAmI()
    for index = 1, Core.Num(GetMerchantNumItems()) or 0 do
        local id, link = itemOf(GetMerchantItemLink(index))
        if wanted(id, link) then
            take(id, "vendors", { zone = zone, boss = name, npc = creature, map = map, instanceType = kind,
                extendedCost = asksCurrency(index) }, link)
        end
    end
end

local craftPatterns
local function patternOf(template)
    if type(template) ~= "string" or template == "" then return nil end
    local marked, places = gsub(template, "%%[%d$]*[sd]", "\001")
    if places == 0 then return nil end
    marked = gsub(marked, "([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    return "^" .. gsub(marked, "\001", ".-") .. "$"
end

local function onCraft(_, message)
    if not enabled() then return end
    message = Core.Str(message)
    if not message then return end
    if not craftPatterns then
        craftPatterns = {}
        local one, many = patternOf(rawget(_G, "LOOT_ITEM_CREATED_SELF")), patternOf(rawget(_G, "LOOT_ITEM_CREATED_SELF_MULTIPLE"))
        if one then craftPatterns[#craftPatterns + 1] = one end
        if many then craftPatterns[#craftPatterns + 1] = many end
    end
    for i = 1, #craftPatterns do
        if find(message, craftPatterns[i]) then
            local id = tonumber(match(message, "item:(%d+)"))
            local link = match(message, "(|c.-|Hitem:.-|h.-|h|r)")
            if wanted(id, link or message) then take(id, "craft", {}, link) end
            return
        end
    end
end

Core.Ready(function()
    Core.On("LOOT_OPENED", onLoot)
    Core.On("QUEST_COMPLETE", onQuestComplete)
    Core.On("MERCHANT_SHOW", onMerchant)
    Core.On("CHAT_MSG_LOOT", onCraft)
    Core.On("PLAYER_TARGET_CHANGED", function() Learner.Note("target") end)
    Core.On("UPDATE_MOUSEOVER_UNIT", function() Learner.Note("mouseover") end)
    Core.On("PLAYER_REGEN_ENABLED", flushNotices)
    Core.Listen("sources", flushPending)

    local sources, share = ns.Sources, rawget(_G, "BayzUI_Share")
    if sources and type(share) == "table" then
        if type(share.RegisterCallback) == "function" then pcall(share.RegisterCallback, OWNER, sources.SharedChanged) end
        if type(share.OnLookupReady) == "function" then pcall(share.OnLookupReady, OWNER, sources.LookupReady) end
    end
end)
