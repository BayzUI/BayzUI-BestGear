local ADDON, ns = ...

local GearScoringEngine = ns.GearScoringEngine or {}
ns.GearScoringEngine = GearScoringEngine
local L = ns.L
_G.BayzUI_BestGear = ns
_G.BayzUI_BestGear = ns

local DEFAULTS = { currencyOffers = true, reputationOffers = true, dungeonSources = true, raidSources = true, armorMaterials = {}, perSlot = 3, upgradeOnly = true, range = {}, qual = { [2] = true, [3] = true, [4] = true }, allModules = false, crafting = true, quests = true, minChance = 1, auction = true, iconShown = true, mobCut = true, classFilter = true, sourcedOnly = false, unknownItems = false, scan = {}, collapsed = {}, spec = {}, itemTooltip = true, showEquipCompare = true, learn = true, learnNotify = true }

ns.index = {}
ns.indexState = "idle"
ns.indexStats = { bosses = 0, items = 0, modules = 0 }
ns.views = {}
ns.bands = {}
ns.stats = { candidates = 0, ready = 0, pending = 0 }

local savedDB, observedLevels
local scoreCache = {}
local workFrame = CreateFrame("Frame")
workFrame:Hide()
local requested, queueHi, queue, queueLo = {}, {}, {}, {}
local queueSearch, queued = {}, {}
local queueHiHead, queueHead, queueLoHead, searchHead = 1, 1, 1, 1
function GearScoringEngine.enqueue(id, tier)
    local previousVal = queued[id]
    if previousVal and previousVal <= tier then return end
    queued[id] = tier
    local priorityQueue = tier == 1 and queueSearch or (tier == 2 and queueHi or (tier == 3 and queue or queueLo))
    priorityQueue[#priorityQueue + 1] = id
    workFrame:Show()
end
function GearScoringEngine.popQueue(priorityQueue, head, tier)
    while head <= #priorityQueue do
        local id = priorityQueue[head]
        head = head + 1
        if queued[id] == tier then
            queued[id] = nil
            return id, head
        end
    end
    wipe(priorityQueue)
    return nil, 1
end
local attempts, dead = {}, {}
local qdone = {}

local resolveItemInfoInstantC = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local resolveItemInfoC = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local resolveItemStatsC = (C_Item and C_Item.GetItemStats) or GetItemStats
local resolveItemCountC = (C_Item and C_Item.GetItemCount) or GetItemCount

function GearScoringEngine.printAddonChatMessage(msg) DEFAULT_CHAT_FRAME:AddMessage("|cffF1BD57BayzUI - Best Gear|r " .. tostring(msg)) end
ns.Print = GearScoringEngine.printAddonChatMessage

function GearScoringEngine.bootstrapDB()
    if type(BayzUI_BestGearDB) ~= "table" then
        if type(BayzUI_BestGearDB) == "table" then
            BayzUI_BestGearDB = BayzUI_BestGearDB
        else
            BayzUI_BestGearDB = { firstLayout = 1 }
        end
    end
    BayzUI_BestGearDB = BayzUI_BestGearDB
    savedDB = BayzUI_BestGearDB
    for entryKey, entryValue in pairs(DEFAULTS) do
        if savedDB[entryKey] == nil then
            if type(entryValue) == "table" then savedDB[entryKey] = {} for kkVal, vvVal in pairs(entryValue) do savedDB[entryKey][kkVal] = vvVal end else savedDB[entryKey] = entryValue end
        end
    end
    if type(savedDB.perSlot) ~= "number" or savedDB.perSlot < 2 then savedDB.perSlot = 2 elseif savedDB.perSlot > 10 then savedDB.perSlot = 10 end
    savedDB.bisPriority = nil
    GearScoringEngine.loadMissing()
    local build = GearScoringEngine.currentBuild()
    local meta = savedDB.itemLevels
    if type(meta) ~= "table" or meta.build ~= build or type(meta.ids) ~= "table"
        or type(meta.at) ~= "number" or time() - meta.at > 7 * 86400 then
        meta = { build = build, at = time(), ids = {} }
        savedDB.itemLevels = meta
    end
    observedLevels = meta.ids
    ns.db = savedDB
    if ns.SetLang then ns.SetLang(savedDB.lang) end
    if ns.RelabelData then ns.RelabelData() end
end

function ns:GetActiveClassToken()
    local _, class = UnitClass("player")
    return ns.viewClass or class
end
function ns:GetActiveClassDisplayName()
    local classToken = ns:GetActiveClassToken()
    if ns.viewClass then
        local resolvedValue = LOCALIZED_CLASS_NAMES_MALE
        return (resolvedValue and resolvedValue[classToken]) or classToken
    end
    return (UnitClass("player"))
end
function ns:GetCharacterProfileKey() return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?") end

function ns:GetSpecList()
    local class = ns:GetActiveClassToken()
    return ns.SPECS[class] or ns.SPECS.WARRIOR
end

function ns:GetLevelFilterRange()
    local level = UnitLevel("player")
    local rowEntry = savedDB.range[self:GetCharacterProfileKey()]
    if rowEntry and rowEntry.min and rowEntry.max then return rowEntry.min, rowEntry.max, false end
    return math.max(1, level - 10), level, true
end

function ns:SetLevelFilterRange(lo, hi)
    local loVal, hiVal = self:GetLevelFilterRange()
    lo, hi = tonumber(lo) or loVal, tonumber(hi) or hiVal
    lo = math.max(1, math.min(99, math.floor(lo)))
    hi = math.max(1, math.min(99, math.floor(hi)))
    if lo > hi then lo, hi = hi, lo end
    savedDB.range[self:GetCharacterProfileKey()] = { min = lo, max = hi }
    return lo, hi
end

function ns:ResetLevelFilterRange()
    savedDB.range[self:GetCharacterProfileKey()] = nil
end

function GearScoringEngine.resolveArmorType(rules, level)
    local resolvedValue = rules.armor[1][2]
    for _, alphaVal in ipairs(rules.armor) do
        if level >= alphaVal[1] then resolvedValue = alphaVal[2] end
    end
    return resolvedValue
end

local frameBudget = 0.90
local budgetStart = 0
local yieldSteps = 0
function GearScoringEngine.maybeYield()
    yieldSteps = yieldSteps + 1
    if yieldSteps >= 48 then
        yieldSteps = 0
        if debugprofilestop() - budgetStart >= frameBudget then coroutine.yield() end
    end
end

function ns:GetWearableArmorMaterial()
    local rules = ns.CLASS_RULES[self:GetActiveClassToken()]
    return rules and GearScoringEngine.resolveArmorType(rules, UnitLevel("player") or 1) or 4
end

function ns:GetArmorMaterialEnabled(material)
    local selected = savedDB and savedDB.armorMaterials and savedDB.armorMaterials[self:GetActiveClassToken()]
    return not selected or selected[material] ~= false
end

function ns:SetArmorMaterialEnabled(material, enabled)
    local class = self:GetActiveClassToken()
    local selected = savedDB.armorMaterials[class] or {}
    if enabled then selected[material] = nil else selected[material] = false end
    savedDB.armorMaterials[class] = next(selected) and selected or nil
    self:RefreshGearFilters()
end

function ns:IsArmorMaterialAllowed(rec)
    if rec.classID ~= ns.CLASS_ARMOR or not ns.ARMOR_LOCS[rec.loc] then return true end
    local selected = savedDB and savedDB.armorMaterials and savedDB.armorMaterials[self:GetActiveClassToken()]
    if not selected then return true end
    local material, maxMaterial = rec.subID, self:GetWearableArmorMaterial()

    for wearable = 1, maxMaterial do
        if selected[wearable] == false then
            return type(material) == "number" and material >= 1 and material <= maxMaterial and selected[material] ~= false
        end
    end
    return true
end

local legacyRaidMaps = { [309] = true, [409] = true, [469] = true, [509] = true, [531] = true, [533] = true }
local dungeonMaps = {
    [33] = true, [34] = true, [36] = true, [43] = true, [47] = true, [48] = true, [70] = true,
    [90] = true, [109] = true, [129] = true, [189] = true, [209] = true, [229] = true, [230] = true,
    [289] = true, [329] = true, [349] = true, [389] = true, [429] = true,
    [2959] = true, [2970] = true, [2974] = true, [2994] = true, [2998] = true, [2999] = true,
    [3001] = true, [3039] = true, [3065] = true,
}
local dungeonNames
local legacyRaidNames = {
    ["줄구룹"] = true, ["zul'gurub"] = true, ["화산 심장부"] = true, ["molten core"] = true,
    ["검은날개 둥지"] = true, ["blackwing lair"] = true, ["안퀴라즈 폐허"] = true, ["ruins of ahn'qiraj"] = true,
    ["안퀴라즈 사원"] = true, ["ahn'qiraj temple"] = true, ["temple of ahn'qiraj"] = true,
    ["낙스라마스"] = true, ["naxxramas"] = true,
}
local firstRaidMaps = { [249] = true, [2981] = true, [3052] = true }
local firstRaidNames = {
    ["오닉시아의 둥지"] = true, ["onyxia's lair"] = true,
    ["지하 심굴"] = true, ["지하굴"] = true, ["지하 동굴"] = true, ["barrow deeps"] = true, ["the barrow deeps"] = true,
    ["하이잘 정상"] = true, ["hyjal summit"] = true,
}

local firstRaidEarliest = 1796857200

local darkmoonDeckEarliest = firstRaidEarliest - 2 * 60 * 60
local darkmoonDeckQuests = { [7907] = true, [7927] = true, [7928] = true, [7929] = true }
local foreverLaunch = 1793833200
local firstRaidQuests = { [7491] = true, [7496] = true, [7509] = true }
local legacyRaidQuests = {
    [7782] = true, [7784] = true, [7787] = true, [8181] = true, [8183] = true, [8201] = true,
    [8544] = true, [8559] = true, [8560] = true, [8561] = true, [8562] = true,
    [8620] = true, [8729] = true, [8730] = true, [8736] = true, [8745] = true,
    [8789] = true, [8790] = true, [8791] = true, [8802] = true, [9023] = true,
    [9120] = true, [9230] = true, [9232] = true, [9257] = true, [9269] = true, [9270] = true, [9271] = true,
}
local legacyRaidQuestRanges = {
    {8041, 8113}, {8116, 8119}, {8141, 8148},
    {8592, 8596}, {8602, 8603}, {8621, 8669}, {8689, 8712}, {8747, 8766},
    {9034, 9050}, {9054, 9093}, {9095, 9118}, {9234, 9246},
}
for _, range in ipairs(legacyRaidQuestRanges) do
    for qid = range[1], range[2] do legacyRaidQuests[qid] = true end
end

function GearScoringEngine.classifySource(source)
    local name = (source.inst or ""):lower()
    if legacyRaidMaps[source.map] or legacyRaidNames[name] or legacyRaidQuests[source.qid] then return "legacyRaid" end
    if firstRaidMaps[source.map] or source.creature == 10184 or source.creature == 12129
        or firstRaidNames[name] or firstRaidQuests[source.qid] then return "firstRaid" end
    if source.kind == "quest" and darkmoonDeckQuests[source.qid] then return "darkmoonDeck" end

    if source.kind == "vendor" and (source.creature == 14828
        or (type(source.cost) == "string" and ("," .. source.cost):find(",19182:", 1, true))) then return "darkmoon" end
end

function GearScoringEngine.isSourceAvailable(source)
    local gate = source.contentGate
    if gate == "legacyRaid" then return false end
    if gate == "firstRaid" then return GetServerTime and GetServerTime() >= firstRaidEarliest or false end
    if gate == "darkmoonDeck" then return GetServerTime and GetServerTime() >= darkmoonDeckEarliest or false end
    return true
end
ns.IsContentSourceAvailable = GearScoringEngine.isSourceAvailable

function GearScoringEngine.sourceInstanceType(source)
    if source.contentGate == "legacyRaid" or source.contentGate == "firstRaid" then return "raid" end
    if source.instanceType then return source.instanceType end
    if dungeonMaps[source.map] then return "party" end
    if source.map or source.kind == "quest" or not source.inst then return end

    if not dungeonNames then
        dungeonNames = {}
        for map, place in pairs(ns.GearDB and ns.GearDB.maps or {}) do
            if dungeonMaps[map] and place.name then
                dungeonNames[place.name:lower()] = true
                local translated = L[place.name]
                if translated then dungeonNames[translated:lower()] = true end
            end
        end
    end
    if dungeonNames[source.inst:lower()] then return "party" end
end

local sourceFilterRevision = 0
function ns.IsItemSourceVisible(source)
    if not GearScoringEngine.isSourceAvailable(source) then return false end
    if not savedDB then return true end
    if source.kind == "vendor" then
        if savedDB.currencyOffers == false and (source.extendedCost or source.cost or source.contentGate == "darkmoon") then return false end
        if savedDB.reputationOffers == false and ns.ReputationItems and ns.ReputationItems[source.item] then return false end
    end
    if savedDB.dungeonSources == false or savedDB.raidSources == false then
        local instanceType = GearScoringEngine.sourceInstanceType(source)
        if instanceType == "party" and savedDB.dungeonSources == false then return false end
        if instanceType == "raid" and savedDB.raidSources == false then return false end
    end
    return true
end

function GearScoringEngine.addSource(rec, inst, boss, minLvl, kind, skill, extra)
    rec.kinds[kind] = true
    rec.searchText = nil
    extra = extra or {}
    for _, stateFlag in ipairs(rec.src) do
        if stateFlag.kind == kind then

            if kind == "vendor" and extra.creature and stateFlag.creature == extra.creature then
                if (stateFlag.inst == nil or stateFlag.inst == "") and inst and inst ~= "" then stateFlag.inst = inst end
                if extra.learned and stateFlag.shared then stateFlag.shared = nil; stateFlag.learned = true end
                stateFlag.map = stateFlag.map or extra.map
                stateFlag.instanceType = extra.instanceType or stateFlag.instanceType
                if extra.extendedCost ~= nil then
                    stateFlag.extendedCost, stateFlag.cost = extra.extendedCost, extra.cost
                elseif extra.cost then
                    stateFlag.cost = extra.cost
                end
                stateFlag.contentGate = GearScoringEngine.classifySource(stateFlag)
                return
            end
            if (kind == "quest" and stateFlag.qid == extra.qid)
                or (kind ~= "quest" and stateFlag.inst == inst and stateFlag.boss == boss and stateFlag.creature == extra.creature and stateFlag.map == extra.map) then

                if extra.learned and stateFlag.shared then stateFlag.shared = nil; stateFlag.learned = true end
                stateFlag.instanceType = extra.instanceType or stateFlag.instanceType
                if stateFlag.contentGate == "firstRaid" then
                    stateFlag.learned = stateFlag.learned or extra.learned
                    stateFlag.shared = not stateFlag.learned and (stateFlag.shared or extra.shared) or nil
                end
                return
            end
        end
    end
    local sourceData = { inst = inst, boss = boss, kind = kind, skill = skill }
    for entryKey, entryValue in pairs(extra) do sourceData[entryKey] = entryValue end
    sourceData.contentGate = GearScoringEngine.classifySource(sourceData)
    rec.src[#rec.src + 1] = sourceData
    if not GearScoringEngine.isSourceAvailable(sourceData) then return end
    if kind == "drop" and minLvl and minLvl > 0 then
        if not rec.minLvl or minLvl < rec.minLvl then rec.minLvl = minLvl end
        if not rec.estLvl or minLvl < rec.estLvl then rec.estLvl = minLvl end
    elseif kind == "quest" then
        local qlVal = (extra.ml and extra.ml > 0 and extra.ml) or (extra.ql and extra.ql > 0 and extra.ql) or 0
        if qlVal > 0 and (not rec.estLvl or qlVal < rec.estLvl) then rec.estLvl = qlVal end
    elseif kind == "craft" and skill and skill > 0 then
        local clVal = math.max(1, math.floor(skill / 5))
        if not rec.estLvl or clVal < rec.estLvl then rec.estLvl = clVal end
    end
end

local CLASS_BIT = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024 }
function GearScoringEngine.containsBit(mask, bitv)
    return (mask == 0) or not bitv or (math.floor(mask / bitv) % 2 == 1)
end
function GearScoringEngine.resolveQuestInfo(qid)
    return ns.ItemSources and ns.ItemSources.questInfo and ns.ItemSources.questInfo[qid]
end
function GearScoringEngine.resolveQuestMinLevel(qid, fallback)
    local apiInfo = GearScoringEngine.resolveQuestInfo(qid)
    if apiInfo and type(apiInfo.minLevel) == "number" then return apiInfo.minLevel end
    local priorityQueue = qid and ns.QUESTS and ns.QUESTS[qid]
    return (priorityQueue and priorityQueue[3]) or fallback or 0
end
ns.QuestMinLevel = GearScoringEngine.resolveQuestMinLevel
function GearScoringEngine.indexQuests()
    local questLookupTable = ns.QUESTS
    local stateEntry = ns.indexStats
    stateEntry.quest = 0
    if not questLookupTable then return end
    local entryIndex = ns.index
    local class = ns:GetActiveClassToken()
    local cbit = CLASS_BIT[class]
    local raceID = select(3, UnitRace("player"))
    local rbit = raceID and 2 ^ (raceID - 1) or nil
    for qid, priorityQueue in pairs(questLookupTable) do
        if GearScoringEngine.containsBit(priorityQueue[4], cbit) and GearScoringEngine.containsBit(priorityQueue[5], rbit) then
            for pass = 1, 2 do
                local itemList = (pass == 1) and priorityQueue[6] or priorityQueue[7]
                for _, id in ipairs(itemList) do
                    local rec = entryIndex[id]
                    if rec == nil then
                        local _, _, _, localeTbl, iconTex, cID, sID = resolveItemInfoInstantC(id)
                        if localeTbl and ns.EQUIP_LOCS[localeTbl] then
                            rec = { loc = localeTbl, classID = cID, subID = sID, icon = iconTex, src = {}, kinds = {} }
                            entryIndex[id] = rec
                            stateEntry.items = stateEntry.items + 1
                        else
                            entryIndex[id] = false
                        end
                    end
                    if rec then
                        if not rec.kinds.quest then stateEntry.quest = stateEntry.quest + 1 end
                        local apiInfo = GearScoringEngine.resolveQuestInfo(qid)
                        GearScoringEngine.addSource(rec, (apiInfo and apiInfo.title) or priorityQueue[1], "", nil, "quest", nil, {
                            qid = qid, ql = (apiInfo and apiInfo.level) or priorityQueue[2], ml = GearScoringEngine.resolveQuestMinLevel(qid, priorityQueue[3]),
                            choice = (pass == 1), titleEn = (apiInfo and apiInfo.titleEn) or priorityQueue[1],
                        })
                    end
                end
            end
            GearScoringEngine.maybeYield()
        end
    end
end

function GearScoringEngine.constructRecord(id)
    local _, _, _, localeTbl, iconTex, cID, sID = resolveItemInfoInstantC(id)
    if localeTbl and ns.EQUIP_LOCS[localeTbl] then
        return { loc = localeTbl, classID = cID, subID = sID, icon = iconTex, src = {}, kinds = {} }
    end
    return false
end

local SCAN_MAX = 400000
function GearScoringEngine.inspectNewItems()
    local dungeonCatalog = ns.GearDB
    local knVal = dungeonCatalog and dungeonCatalog.known
    if type(knVal) ~= "table" or #knVal == 0 then return end
    local stateEntry = ns.indexStats

    local build = GearScoringEngine.currentBuild()
    local lookupCache = savedDB.scan
    local ids
    if type(lookupCache) == "table" and lookupCache.build == build and lookupCache.max == SCAN_MAX and lookupCache.ver == dungeonCatalog.version and type(lookupCache.ids) == "table" then
        ids = lookupCache.ids
    else
        local known = {}
        for index = 1, #knVal, 2 do
            for id = knVal[index], knVal[index + 1] do known[id] = true end
        end
        GearScoringEngine.maybeYield()
        ids = {}
        for id = 1, SCAN_MAX do
            if not known[id] then
                local _, _, _, localeTbl = resolveItemInfoInstantC(id)
                if localeTbl and ns.EQUIP_LOCS[localeTbl] then ids[#ids + 1] = id end
            end
            if id % 2000 == 0 then
                stateEntry.scanned = id
                yieldSteps = 250
                GearScoringEngine.maybeYield()
            end
        end
        savedDB.scan = { build = build, max = SCAN_MAX, ver = dungeonCatalog.version, ids = ids }
    end
    stateEntry.scanned = nil
    stateEntry.new = 0
    local function shouldIncludeGearCandidate(id)
        if ns.index[id] == nil then
            local rec = GearScoringEngine.constructRecord(id)
            if rec then
                rec.new = true
                GearScoringEngine.addSource(rec, L["Forever 신규"], L["획득처 불명"], nil, "unknown", nil, { item = id })
                ns.index[id] = rec
                stateEntry.items = stateEntry.items + 1
                stateEntry.new = stateEntry.new + 1
            end
        end
        GearScoringEngine.maybeYield()
    end

    for _, id in ipairs((ns.ItemSources and ns.ItemSources.items) or {}) do shouldIncludeGearCandidate(id) end
    for _, id in ipairs(ns.ReferenceGearItems or {}) do shouldIncludeGearCandidate(id) end
    for _, id in ipairs(ids) do shouldIncludeGearCandidate(id) end
end

function GearScoringEngine.containsKnown(rec)
    for _, stateFlag in ipairs(rec.src) do
        if stateFlag.kind ~= "unknown" and not stateFlag.learned and not stateFlag.shared
            and GearScoringEngine.isSourceAvailable(stateFlag) then return true end
    end
    return false
end
function ns:HasKnownSource(id)
    if self.indexState ~= "done" then return nil end
    local rec = self.index[id]
    return rec and GearScoringEngine.containsKnown(rec) or false
end

function ns:IsItemConfirmed(rec)
    for _, source in ipairs(rec and rec.src or {}) do
        if source.kind ~= "unknown" and GearScoringEngine.isSourceAvailable(source) then return true end
    end
    return false
end

function ns:HasOnlyUnknownSource(rec)
    for _, source in ipairs(rec and rec.src or {}) do
        if source.kind ~= "unknown" then return false end
    end
    return true
end

function ns:LearnSource(id, kind, entry)
    if type(id) ~= "number" or not savedDB then return false end
    savedDB.learned = savedDB.learned or {}
    local rows = savedDB.learned
    rows[kind] = rows[kind] or {}
    local list = rows[kind][id] or {}
    local recorded
    for _, other in ipairs(list) do
        if (other.t or 0) >= foreverLaunch and ((kind == "quests" and other.qid == entry.qid)
            or (kind ~= "quests" and other.npc == entry.npc and other.boss == entry.boss
                and (other.inst or other.zone) == (entry.inst or entry.zone) and other.map == entry.map)) then
            local changed = false
            for _, key in ipairs({ "instanceType", "extendedCost" }) do
                if entry[key] ~= nil and entry[key] ~= other[key] then other[key], changed = entry[key], true end
            end
            if not changed then return false end
            recorded = other
            break
        end
    end
    if recorded then
        entry = recorded
    else
        entry.t = time()
        list[#list + 1] = entry
        rows[kind][id] = list
    end
    if self.indexState == "done" then
        if self.IsCatalogSearchRunning and self:IsCatalogSearchRunning() then
            GearScoringEngine.onSharedRecords({ drops = true })
        else
            GearScoringEngine.addRecordedSource(id, kind, entry, true)
            if self.frame and self.frame:IsShown() then self:ScheduleRefresh(0.25) end
            if self.RefreshCatalogSearchForClass then self:RefreshCatalogSearchForClass() end
        end
    end
    return true
end

function GearScoringEngine.sharedSources(yieldFn)
    local share = _G.BayzUI_Share
    if type(share) ~= "table" or type(share.Data) ~= "function" then return nil end
    local okData, data = pcall(share.Data)
    if not okData or type(data) ~= "table" then return nil end
    local seed = type(share.Seed) == "function" and share.Seed or function() return nil end
    local function step()
        if yieldFn then yieldFn() end
    end
    local function keysOf(t)
        local list = {}
        for key in pairs(type(t) == "table" and t or {}) do list[#list + 1] = key end
        return list
    end

    local zoneCache = {}
    local map = _G.BayzUIMapFinderAPI
    local directory = map and map.EntityIndex and map.EntityIndex()
    local npc = directory and directory.npc
    local spawnByNpc, instByCreature
    local function zoneOf(npcID)
        if zoneCache[npcID] ~= nil then return zoneCache[npcID] or nil end
        if not npc and not spawnByNpc then
            spawnByNpc = {}
            for _, e in ipairs(_G.BayzUIMapFinderData or {}) do
                if type(e) == "table" and e.kind == "npc" and type(e.id) == "number" and not spawnByNpc[e.id]
                    and type(e.spawns) == "table" and type(e.spawns[1]) == "table" then
                    spawnByNpc[e.id] = e.spawns[1]
                end
            end
        end
        local entry = npc and npc[npcID]
        local sp = entry and entry.spawns and entry.spawns[1] or (spawnByNpc and spawnByNpc[npcID])
        local name
        if sp and C_Map and C_Map.GetMapPosFromWorldPos and C_Map.GetMapInfo and CreateVector2D then
            local ok, mapID = pcall(C_Map.GetMapPosFromWorldPos, sp[1], CreateVector2D(sp[2], sp[3]))
            if ok and type(mapID) == "number" then
                local okInfo, info = pcall(C_Map.GetMapInfo, mapID)
                if okInfo and type(info) == "table" and type(info.name) == "string" then name = info.name end
            end
        end

        local function dungeonName(mapID)
            if type(mapID) ~= "number" or type(GetRealZoneText) ~= "function" then return nil end
            local okZone, zone = pcall(GetRealZoneText, mapID)
            return okZone and type(zone) == "string" and zone ~= "" and zone or nil
        end
        if not name and sp and type(sp[1]) == "number" and sp[1] > 1 and sp[1] ~= 530 then
            name = dungeonName(sp[1])
        end
        if not name and type(share.InstanceOf) == "function" then
            local okInst, instanceMap = pcall(share.InstanceOf, npcID)
            if okInst then name = dungeonName(instanceMap) end
        end
        if not name then
            local shipped = seed("instances")
            name = shipped and dungeonName(shipped[npcID]) or nil
        end
        if not name then
            if not instByCreature then
                instByCreature = {}
                local db = ns.GearDB
                for _, list in pairs(db and type(db.sources) == "table" and db.sources or {}) do
                    if type(list) == "table" then
                        for _, e in ipairs(list) do
                            if type(e) == "table" and type(e.creature) == "number" and type(e.inst) == "string"
                                and not instByCreature[e.creature] then
                                instByCreature[e.creature] = e.inst
                            end
                        end
                    end
                end
            end
            name = instByCreature[npcID]
        end
        zoneCache[npcID] = name or false
        return name
    end
    local function mapOf(npcID)
        local map
        if type(share.InstanceOf) == "function" then
            local okInst, instanceMap = pcall(share.InstanceOf, npcID)
            map = okInst and instanceMap or nil
        end
        if not map then
            local shipped = seed("instances")
            map = shipped and shipped[npcID]
        end
        return type(map) == "number" and map or nil
    end
    local function nameOf(npcID)
        if type(share.SourceName) ~= "function" then return nil end
        local ok, n = pcall(share.SourceName, "n" .. npcID, ns.GetActiveLocale and ns.GetActiveLocale() or nil)
        return ok and type(n) == "string" and n ~= "" and n or nil
    end

    local out = { drops = {}, vendors = {}, quests = {} }
    local seenPair = {}
    local function add(kind, itemID, npcID)
        if type(itemID) ~= "number" or type(npcID) ~= "number" then return end

        local okInfo, _, _, _, equipLoc = pcall(resolveItemInfoInstantC, itemID)
        if not (okInfo and equipLoc and ns.EQUIP_LOCS and ns.EQUIP_LOCS[equipLoc]) then return end
        local key = kind .. itemID .. ":" .. npcID
        if seenPair[key] then return end
        seenPair[key] = true

        if kind == "vendors" and type(share.IsOtherSide) == "function" then
            local okSide, other = pcall(share.IsOtherSide, npcID)
            if okSide and other then return end
        end
        local name = nameOf(npcID)
        if not name then return end
        local zone = zoneOf(npcID) or ""
        local list = out[kind][itemID]
        if not list then
            list = {}
            out[kind][itemID] = list
        end
        if kind == "drops" then
            list[#list + 1] = { inst = zone, boss = name, npc = npcID, map = mapOf(npcID) }
        else
            list[#list + 1] = { zone = zone, boss = name, npc = npcID }
        end
    end
    local function npcOf(src)
        return type(src) == "string" and src:sub(1, 1) == "n" and tonumber(src:sub(2)) or nil
    end
    local drops = type(data.drops) == "table" and data.drops or {}
    for _, src in ipairs(keysOf(drops)) do
        local npcID, items = npcOf(src), drops[src]
        if npcID and type(items) == "table" then
            for itemID in pairs(items) do add("drops", itemID, npcID) end
        end
        step()
    end
    for src, items in pairs(seed("drops") or {}) do
        local npcID = npcOf(src)
        if npcID and type(items) == "table" then
            for _, itemID in ipairs(items) do add("drops", itemID, npcID) end
        end
        step()
    end
    local shops = type(share.Store) == "function" and share.Store("M") or {}
    shops = type(shops) == "table" and shops or {}
    for _, npcID in ipairs(keysOf(shops)) do
        local row = shops[npcID]
        if type(npcID) == "number" and type(row) == "table" then
            for _, itemID in ipairs(type(row.own) == "table" and row.own or {}) do add("vendors", itemID, npcID) end
            for itemID, ok in pairs(type(row.got) == "table" and row.got or {}) do
                if ok == true then add("vendors", itemID, npcID) end
            end
        end
        step()
    end
    for npcID, items in pairs(seed("vendors") or {}) do
        if type(npcID) == "number" and type(items) == "table" then
            for _, itemID in ipairs(items) do add("vendors", itemID, npcID) end
        end
        step()
    end

    local function addReward(itemID, questID, choice)
        if type(itemID) ~= "number" or type(questID) ~= "number" then return end
        local okInfo, _, _, _, equipLoc = pcall(resolveItemInfoInstantC, itemID)
        if not (okInfo and equipLoc and ns.EQUIP_LOCS and ns.EQUIP_LOCS[equipLoc]) then return end
        local key = "q" .. itemID .. ":" .. questID
        if seenPair[key] then return end
        seenPair[key] = true
        local list = out.quests[itemID]
        if not list then
            list = {}
            out.quests[itemID] = list
        end
        list[#list + 1] = { qid = questID, choice = choice }
    end
    local function addRewards(questID, fixed, choice)
        for _, itemID in ipairs(type(fixed) == "table" and fixed or {}) do addReward(itemID, questID, false) end
        for _, itemID in ipairs(type(choice) == "table" and choice or {}) do addReward(itemID, questID, true) end
    end
    if type(share.Store) == "function" and type(share.GetQuestRewards) == "function" then
        local okRows, rows = pcall(share.Store, "W")
        for _, questID in ipairs(keysOf(okRows and rows or nil)) do
            if type(questID) == "number" then
                local okRw, rw = pcall(share.GetQuestRewards, questID)
                if okRw and type(rw) == "table" then addRewards(questID, rw.r, rw.c) end
            end
            step()
        end
    end
    for questID, row in pairs(seed("rewards") or {}) do
        if type(questID) == "number" and type(row) == "table" then addRewards(questID, row.r, row.c) end
        step()
    end
    return out
end

function GearScoringEngine.dropUnknownSource(rec)
    local known = false
    for _, stateFlag in ipairs(rec.src) do
        if stateFlag.kind ~= "unknown" then
            known = true
            break
        end
    end
    if not known then return end
    for index = #rec.src, 1, -1 do
        if rec.src[index].kind == "unknown" then table.remove(rec.src, index) end
    end
    rec.kinds.unknown = nil
    if rec.new then
        rec.new = nil
        rec.junk = nil
        local stateEntry = ns.indexStats
        if (stateEntry.new or 0) > 0 then stateEntry.new = stateEntry.new - 1 end
    end
end

function GearScoringEngine.indexForeverExtra()
    local qcbit = CLASS_BIT[ns:GetActiveClassToken()]
    local raceID = select(3, UnitRace("player"))
    local qrbit = raceID and 2 ^ (raceID - 1) or nil
    local stateEntry = ns.indexStats
    stateEntry.extra = 0
    local entryIndex = ns.index
    local function ensureItemIndexRecord(id)
        local rec = entryIndex[id]
        if rec == nil then
            rec = GearScoringEngine.constructRecord(id)
            entryIndex[id] = rec
            if rec then stateEntry.items = stateEntry.items + 1 end
        end
        return rec or nil
    end
    local function iterateEquipmentLocations(tbl, fn)
        if type(tbl) ~= "table" then return end
        for id, itemList in pairs(tbl) do
            local rec = ensureItemIndexRecord(id)
            if rec then
                stateEntry.extra = stateEntry.extra + 1
                for _, e in ipairs(itemList) do fn(rec, e, id) end
            end
            GearScoringEngine.maybeYield()
        end
    end

    local function containsBoss(rec, boss)
        local buttonWidget = tostring(boss or ""):lower()
        for _, stateFlag in ipairs(rec.src) do
            if stateFlag.kind == "drop" and tostring(stateFlag.boss or ""):lower() == buttonWidget then return true end
        end
        return false
    end

    local function containsCraft(rec, skill)
        for _, stateFlag in ipairs(rec.src) do
            if stateFlag.kind == "craft" and stateFlag.inst == skill then return true end
        end
        return false
    end
    local myFaction = (UnitFactionGroup and UnitFactionGroup("player") or ""):lower()
    local function resolveSideOK(e) return not e.side or e.side == "both" or e.side == myFaction end
    for _, coordinateHelper in ipairs({ ns.CraftData or false, ns.ForeverExtra or false, ns.DungeonData or false,
        ns.WorldData or false, ns.ItemSources or false }) do
        local onlyNew = (coordinateHelper == ns.WorldData or coordinateHelper == ns.ItemSources)
        if type(coordinateHelper) == "table" then
            iterateEquipmentLocations(coordinateHelper.drops, function(rec, e) if not containsBoss(rec, e.boss) then GearScoringEngine.addSource(rec, e.inst, e.boss, nil, "drop", nil, { creature = e.npc }) end end)
            iterateEquipmentLocations(coordinateHelper.quests, function(rec, e)

                local priorityQueue = e.qid and e.qid > 0 and ns.QUESTS and ns.QUESTS[e.qid]
                if priorityQueue and not (GearScoringEngine.containsBit(priorityQueue[4], qcbit) and GearScoringEngine.containsBit(priorityQueue[5], qrbit)) then return end
                if not resolveSideOK(e) then return end
                if not (onlyNew and rec.kinds.quest) then
                    local apiInfo = GearScoringEngine.resolveQuestInfo(e.qid)
                    GearScoringEngine.addSource(rec, (apiInfo and apiInfo.title) or e.title, "", nil, "quest", nil, {
                        qid = e.qid, ql = (apiInfo and apiInfo.level) or (priorityQueue and priorityQueue[2]) or e.lvl,
                        ml = GearScoringEngine.resolveQuestMinLevel(e.qid, e.minLevel), choice = e.choice == true,
                        titleEn = (apiInfo and apiInfo.titleEn) or e.titleEn,
                    })
                end
            end)
            iterateEquipmentLocations(coordinateHelper.vendors, function(rec, e, id)
                if not resolveSideOK(e) then return end
                if not (onlyNew and rec.kinds.vendor) then
                    GearScoringEngine.addSource(rec, e.zone, e.boss, nil, "vendor", nil, { creature = e.npc, item = id })
                end
            end)
            iterateEquipmentLocations(coordinateHelper.craft, function(rec, e)
                if not containsCraft(rec, e.skill) then
                    GearScoringEngine.addSource(rec, e.skill, e.recipe and "도안 필요" or "", nil, "craft", e.lvl, e.spell and { spell = e.spell } or {})
                end
            end)
        end
    end
end

local sourceCountKey = { drop = "bosses", quest = "quest", craft = "craft" }

function GearScoringEngine.mergeVendorOffer(rec, kind, source)
    if kind ~= "vendor" or not source.creature then return end
    for _, stateFlag in ipairs(rec.src) do
        if stateFlag.kind == "vendor" and stateFlag.creature == source.creature then
            stateFlag.item = stateFlag.item or source.item
            if source.extendedCost ~= nil then stateFlag.extendedCost = source.extendedCost end
            stateFlag.cost = source.cost or stateFlag.cost
            stateFlag.contentGate = GearScoringEngine.classifySource(stateFlag)
        end
    end
end

function GearScoringEngine.addRecordedSource(id, kind, entry, learned)
    local info, name, boss, skill
    local source = { learned = learned or nil, shared = not learned or nil, creature = entry.npc, map = entry.map,
        item = id, instanceType = entry.instanceType }
    if kind == "drops" then
        kind, name, boss = "drop", entry.inst, entry.boss
    elseif kind == "vendors" then
        kind, name, boss = "vendor", entry.zone, entry.boss
        source.cost, source.extendedCost = entry.cost, entry.extendedCost
    elseif kind == "quests" then
        local qid = entry.qid
        local quest = ns.QUESTS and ns.QUESTS[qid]
        local raceID = select(3, UnitRace("player"))
        if quest and not (GearScoringEngine.containsBit(quest[4], CLASS_BIT[ns:GetActiveClassToken()])
            and GearScoringEngine.containsBit(quest[5], raceID and 2 ^ (raceID - 1))) then return end
        info = GearScoringEngine.resolveQuestInfo(qid)
        kind, name = "quest", (info and info.title) or entry.title or (quest and quest[1])
        source.qid, source.choice = qid, entry.choice == true
        source.ql = (info and info.level) or entry.lvl or (quest and quest[2])
        source.ml = GearScoringEngine.resolveQuestMinLevel(qid, entry.minLevel)
        source.titleEn = (info and info.titleEn) or (quest and quest[1])
    elseif kind == "craft" then
        local recipes = ns.CraftData and ns.CraftData.craft and ns.CraftData.craft[id]
        local recipe = recipes and recipes[1]
        name, skill = (recipe and recipe.skill) or L["제작"], recipe and recipe.lvl
        source.spell = recipe and recipe.spell
    else
        return
    end
    local rec = ns.index[id]
    if rec == nil then
        rec = GearScoringEngine.constructRecord(id)
        ns.index[id] = rec
        if rec then ns.indexStats.items = ns.indexStats.items + 1 end
    end
    if rec and GearScoringEngine.containsKnown(rec) then

        GearScoringEngine.mergeVendorOffer(rec, kind, source)
    elseif rec then
        local before = #rec.src
        GearScoringEngine.addSource(rec, name, boss, entry.minLvl, kind, skill, source)
        local key = sourceCountKey[kind]
        if key and #rec.src > before then ns.indexStats[key] = (ns.indexStats[key] or 0) + 1 end
        if rec.new then GearScoringEngine.dropUnknownSource(rec) end
    end
end

function GearScoringEngine.indexRecordedSources(records, learned)
    for _, kind in ipairs({ "drops", "vendors", "quests", "craft" }) do
        for id, entries in pairs(records and records[kind] or {}) do
            for _, entry in ipairs(entries) do
                if not learned or (entry.t or 0) >= foreverLaunch then
                    GearScoringEngine.addRecordedSource(id, kind, entry, learned)
                end
            end
            GearScoringEngine.maybeYield()
        end
    end
end

function GearScoringEngine.indexBody()
    local entryIndex = ns.index
    local stateEntry = ns.indexStats
    stateEntry.bosses, stateEntry.items, stateEntry.modules, stateEntry.craft = 0, 0, 1, 0

    local dungeonCatalog = ns.GearDB
    if dungeonCatalog and type(dungeonCatalog.sources) == "table" then
        for itemID, sources in pairs(dungeonCatalog.sources) do
            if type(itemID) == "number" and type(sources) == "table" then
                local rec = entryIndex[itemID]
                if rec == nil then
                    rec = GearScoringEngine.constructRecord(itemID)
                    entryIndex[itemID] = rec
                    if rec then stateEntry.items = stateEntry.items + 1 end
                end
                if rec then
                    for _, sourceData in ipairs(sources) do
                        stateEntry.bosses = stateEntry.bosses + 1
                        GearScoringEngine.addSource(rec, sourceData.inst or "?", sourceData.boss or "?", sourceData.minLvl, "drop", nil, {
                            creature = sourceData.creature, map = sourceData.map, chance = sourceData.chance,
                            worldDrop = sourceData.worldDrop
                        })
                    end
                end
                GearScoringEngine.maybeYield()
            end
        end
    end

    local categoryColors = dungeonCatalog and dungeonCatalog.crafting
    if type(categoryColors) == "table" then
        for itemID, sources in pairs(categoryColors) do
            local rec = entryIndex[itemID]
            if rec == nil then
                rec = GearScoringEngine.constructRecord(itemID)
                entryIndex[itemID] = rec
                if rec then stateEntry.items = stateEntry.items + 1 end
            end
            if rec then
                for _, sourceData in ipairs(sources) do
                    stateEntry.craft = stateEntry.craft + 1
                    GearScoringEngine.addSource(rec, sourceData.inst or L["제작"], sourceData.boss or "", nil, "craft", sourceData.skill, { spell = sourceData.spell })
                end
            end
            GearScoringEngine.maybeYield()
        end
    end

    GearScoringEngine.indexQuests()
    GearScoringEngine.indexForeverExtra()
    GearScoringEngine.indexRecordedSources(savedDB and savedDB.learned, true)

    GearScoringEngine.indexRecordedSources(GearScoringEngine.sharedSources(GearScoringEngine.maybeYield))
    ns.indexBaseReady = true
    GearScoringEngine.inspectNewItems()
end

local SHARED_FORMAT = 2

function GearScoringEngine.sharedDataAPI()
    local D = _G.BayzUI_Data
    if type(D) ~= "table" or D.formatVersion ~= SHARED_FORMAT then return nil end
    if type(D.Load) ~= "function" or type(D.Peek) ~= "function" then return nil end
    return D
end

function GearScoringEngine.buildSharedTables(D)
    local g = D.Peek("Gear")
    if type(g) ~= "table" or g.formatVersion ~= SHARED_FORMAT then return nil end
    local need = { g.gearDrops, g.gearKnown, g.gearCrafting, g.questRewards, g.craft, g.craftInfo, g.craftNames,
                   g.foreverDrops, g.foreverQuests, g.foreverVendors, g.foreverCraft, g.bossDrops, g.dungeonQuests,
                   g.worldDrops, g.worldVendors, g.worldQuests, g.guide, g.namesKO }
    for i = 1, 18 do
        if type(need[i]) ~= "table" then return nil end
    end
    if type(g.namesKO.boss) ~= "table" or type(g.namesKO.zone) ~= "table" then return nil end

    return {
        GearDB = { version = g.gearVersion, sources = g.gearDrops, crafting = g.gearCrafting, known = g.gearKnown },
        QUESTS = g.questRewards,
        CraftData = { craft = g.craft, info = g.craftInfo, names = g.craftNames },
        ForeverExtra = { version = g.foreverVersion, drops = g.foreverDrops, quests = g.foreverQuests,
                         vendors = g.foreverVendors, craft = g.foreverCraft },
        DungeonData = { drops = g.bossDrops, quests = g.dungeonQuests },
        WorldData = { drops = g.worldDrops, vendors = g.worldVendors, quests = g.worldQuests },
        ItemSources = g.guide,
        NamesKO = g.namesKO,
    }
end

function GearScoringEngine.hasBundledData()
    local own = ns.GearDB
    return type(own) == "table" and type(own.sources) == "table" and next(own.sources) ~= nil
end

function GearScoringEngine.useSharedData(D)
    if ns.indexState ~= "idle" then return end
    if GearScoringEngine.hasBundledData() then return end
    local isCallOk, shared = pcall(GearScoringEngine.buildSharedTables, D)
    if not isCallOk or type(shared) ~= "table" then return end
    for key, value in pairs(shared) do ns[key] = value end
    ns.sharedData = true
end

function GearScoringEngine.loadSharedData()

    if GearScoringEngine.hasBundledData() then return end
    local D = GearScoringEngine.sharedDataAPI()
    if not D then return end
    pcall(D.Load, "Gear", function(_, ok)
        if ok then GearScoringEngine.useSharedData(D) end
    end)
end

local indexCo, passiveCo

local SHARED_SOURCE_KINDS = { drops = true, vendors = true, rewards = true, instances = true, M = true, W = true, Z = true }
local SHARED_MERGE_GAP = 60
local mergeCo
local sharedStale, lastSharedMerge, mergeTimer = false, -SHARED_MERGE_GAP, false

function GearScoringEngine.mergeSharedBody()
    local shared = GearScoringEngine.sharedSources(GearScoringEngine.maybeYield)
    if type(shared) ~= "table" then return end
    GearScoringEngine.indexRecordedSources(savedDB and savedDB.learned, true)
    GearScoringEngine.indexRecordedSources(shared)
end

function ns:MergeStaleSharedSources()
    if not sharedStale or mergeCo or self.indexState ~= "done" then return end
    if InCombatLockdown and InCombatLockdown() then return end
    local now = GetTime()
    if now - lastSharedMerge < SHARED_MERGE_GAP then return end
    lastSharedMerge = now
    sharedStale = false
    passiveCo = nil
    mergeCo = coroutine.create(GearScoringEngine.mergeSharedBody)
    workFrame:Show()
end

function GearScoringEngine.hasOpenSourceWindow()
    return GearScoringEngine.ranksVisible() or (ns.IsCatalogSearchOpen and ns:IsCatalogSearchOpen())
end

function GearScoringEngine.ranksVisible()
    return (ns.frame and ns.frame:IsShown()) or (ns.BisPreview and ns.BisPreview.IsShown and ns.BisPreview.IsShown())
end

function GearScoringEngine.scheduleSharedMerge()
    if mergeTimer or not GearScoringEngine.hasOpenSourceWindow() or not (C_Timer and C_Timer.After) then return end
    mergeTimer = true
    C_Timer.After(math.max(1, SHARED_MERGE_GAP - (GetTime() - lastSharedMerge)), function()
        mergeTimer = false
        if GearScoringEngine.hasOpenSourceWindow() then ns:MergeStaleSharedSources() end
    end)
end

function GearScoringEngine.finishSharedMerge(ok, err)
    if not ok then ns.sharedMergeError = tostring(err) end
    if GearScoringEngine.ranksVisible() then ns:ScheduleRefresh(0.25) end
    if ok and ns.RefreshCatalogSearchForClass then ns:RefreshCatalogSearchForClass() end

    if sharedStale then GearScoringEngine.scheduleSharedMerge() end
end

function GearScoringEngine.onSharedRecords(kinds)
    if type(kinds) ~= "table" then return end
    local any = false
    for kind in pairs(SHARED_SOURCE_KINDS) do
        if kinds[kind] then
            any = true
            break
        end
    end
    if not any then return end
    sharedStale = true
    GearScoringEngine.scheduleSharedMerge()
end

do
    local share = _G.BayzUI_Share
    if type(share) == "table" and type(share.RegisterCallback) == "function" then
        pcall(share.RegisterCallback, "BayzUI-BestGear", GearScoringEngine.onSharedRecords)
    end
end

function ns:EnsureIndex()
    if self.indexState == "done" then
        self:MergeStaleSharedSources()
        if sharedStale then GearScoringEngine.scheduleSharedMerge() end
    end
    if self.indexState == "running" or self.indexState == "done" or self.indexState == "empty" then return end
    wipe(self.index)
    self.indexBaseReady = false
    scoreCache = {}
    self.indexState = "running"

    sharedStale, mergeCo = false, nil
    indexCo = coroutine.create(GearScoringEngine.indexBody)
    workFrame:Show()
end

function ns:ResetIndex()
    self.indexState = "idle"
    self.indexBaseReady = false
    indexCo, passiveCo = nil, nil
    mergeCo = nil
end

local locToGroups = {}
for _, greenVal in ipairs(ns.GROUPS) do
    for localeTbl in pairs(greenVal.locs) do
        locToGroups[localeTbl] = locToGroups[localeTbl] or {}
        table.insert(locToGroups[localeTbl], greenVal)
    end
end

local EFFECT_TOKENS = {
    "ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_HEALING_DONE_SHORT", "ITEM_MOD_SPELL_HEALING_DONE_SHORT",
    "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT", "ITEM_MOD_ATTACK_POWER_SHORT", "ITEM_MOD_RANGED_ATTACK_POWER_SHORT",
    "ITEM_MOD_FERAL_ATTACK_POWER_SHORT", "ITEM_MOD_MANA_REGENERATION_SHORT",
    "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT", "ITEM_MOD_DODGE_RATING_SHORT", "ITEM_MOD_PARRY_RATING_SHORT",
    "ITEM_MOD_BLOCK_VALUE_SHORT",
}
local effectPatterns
function GearScoringEngine.escapeLuaPatternChars(str) return (str:gsub("([%^%$%(%)%.%[%]%*%+%-%?%%])", "%%%1")) end
function GearScoringEngine.assembleEffectPatterns()
    effectPatterns = {}
    for _, queryToken in ipairs(EFFECT_TOKENS) do
        local pats = {}
        local base = queryToken:gsub("_SHORT$", "")
        local long, short = _G[base], _G[queryToken]
        if type(long) == "string" and long:find("%%d") then
            pats[#pats + 1] = GearScoringEngine.escapeLuaPatternChars(long):gsub("%%%%d", "(%%d+)")
        end
        if type(short) == "string" and short ~= "" then
            local e = GearScoringEngine.escapeLuaPatternChars(short)
            pats[#pats + 1] = "^%+?(%d+)%s*" .. e
            pats[#pats + 1] = e .. "%s*%+(%d+)"
        end
        if #pats > 0 then effectPatterns[queryToken] = pats end
    end
end

local skipLinePatterns
function GearScoringEngine.assembleSkipPatterns()
    skipLinePatterns = {}
    for _, globalName in ipairs({ "ITEM_SPELL_TRIGGER_ONUSE", "ITEM_SPELL_TRIGGER_ONPROC", "ITEM_SET_BONUS", "ITEM_SET_BONUS_GRAY" }) do
        local text = _G[globalName]
        if type(text) == "string" and text ~= "" then
            local head = text:match("^(.-)%%s") or text
            head = GearScoringEngine.escapeLuaPatternChars(head):gsub("%%%%d", "%%d+")
            if head ~= "" then skipLinePatterns[#skipLinePatterns + 1] = "^" .. head end
        end
    end
end

local PERCENT_LINES = {
    { key = "ITEM_MOD_HIT_SPELL_RATING_SHORT", cr = 8, pats = { "주문.-적중률이 ([%d%.]+)%%", "chance to hit with spells by ([%d%.]+)%%" } },
    { key = "ITEM_MOD_CRIT_SPELL_RATING_SHORT", cr = 11, pats = { "주문.-극대화율이 ([%d%.]+)%%", "주문.-치명타율이 ([%d%.]+)%%", "critical strike with spells by ([%d%.]+)%%" } },
    { key = "ITEM_MOD_HIT_RATING_SHORT", cr = 6, pats = { "적중률이 ([%d%.]+)%%", "chance to hit by ([%d%.]+)%%" } },
    { key = "ITEM_MOD_CRIT_RATING_SHORT", cr = 9, pats = { "극대화율이 ([%d%.]+)%%", "치명타율이 ([%d%.]+)%%", "critical strike by ([%d%.]+)%%" } },
    { key = "ITEM_MOD_EXPERTISE_RATING_SHORT", cr = 24, pats = { "막힐 확률이 ([%d%.]+)%%", "dodged or parried by ([%d%.]+)%%" } },
    { key = "ITEM_MOD_SPELL_PENETRATION_SHORT", pats = { "저항력을 (%d+)만큼 관통", "resistances of your spell targets by (%d+)" } },
}
local tooltipStatsByID = {}
function GearScoringEngine.tooltipStats(id)
    if not id then return nil end
    if tooltipStatsByID[id] ~= nil then return tooltipStatsByID[id] end
    local rec = ns.index[id]
    local equipLoc = rec and rec.loc
    if not equipLoc and resolveItemInfoInstantC then equipLoc = select(4, resolveItemInfoInstantC(id)) end
    if equipLoc == "INVTYPE_RELIC" then

        tooltipStatsByID[id] = {}
        return tooltipStatsByID[id]
    end
    if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return nil end
    local isCallOk, payloadData = pcall(C_TooltipInfo.GetItemByID, id)
    if not isCallOk or type(payloadData) ~= "table" or type(payloadData.lines) ~= "table" or #payloadData.lines == 0 then return nil end
    if not effectPatterns then GearScoringEngine.assembleEffectPatterns() end
    if not skipLinePatterns then GearScoringEngine.assembleSkipPatterns() end
    local outputList = {}
    for _, lnVal in ipairs(payloadData.lines) do
        local resolvedValue = lnVal.leftText
        if type(resolvedValue) == "string" and not (issecretvalue and issecretvalue(resolvedValue))
            and resolvedValue == RETRIEVING_ITEM_INFO then return nil end
        if type(resolvedValue) == "string" and not (issecretvalue and issecretvalue(resolvedValue)) and resolvedValue ~= "" and resolvedValue:find("%d") then
            resolvedValue = resolvedValue:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            local skipLine = false
            for _, skipPat in ipairs(skipLinePatterns) do
                if resolvedValue:find(skipPat) then skipLine = true; break end
            end
            if not skipLine then
                for queryToken, pats in pairs(effectPatterns) do
                    for _, anchorTarget in ipairs(pats) do
                        local entryValue = tonumber(resolvedValue:match(anchorTarget))
                        if entryValue then
                            if (outputList[queryToken] or 0) < entryValue then outputList[queryToken] = entryValue end
                            break
                        end
                    end
                end
                for _, pctLine in ipairs(PERCENT_LINES) do
                    local matched
                    for _, anchorTarget in ipairs(pctLine.pats) do
                        local pct = tonumber(resolvedValue:match(anchorTarget))
                        if pct then
                            local rating = pctLine.cr and math.floor(pct / ns.StatWeights.PerRating(pctLine.cr) + 0.5) or pct
                            if (outputList[pctLine.key] or 0) < rating then outputList[pctLine.key] = rating end
                            matched = true
                            break
                        end
                    end
                    if matched then break end
                end
            end
        end
    end
    tooltipStatsByID[id] = outputList
    return outputList
end
ns.TooltipStats = GearScoringEngine.tooltipStats

local statsCache, statsLinks = {}, {}
function GearScoringEngine.resolveStats(link)
    local stateEntry = statsCache[link]
    if stateEntry == nil then
        local base = resolveItemStatsC and resolveItemStatsC(link) or false
        local id = tonumber(link:match("item:(%d+)"))
        local tipWidget = id and GearScoringEngine.tooltipStats(id)
        if tipWidget and (type(base) == "table" or not resolveItemStatsC) then
            local merged = {}
            if base then for entryKey, entryValue in pairs(base) do merged[entryKey] = entryValue end end
            for entryKey, entryValue in pairs(tipWidget) do
                if (merged[entryKey] or 0) < entryValue then merged[entryKey] = entryValue end
            end
            stateEntry = merged
            statsCache[link] = stateEntry
            statsLinks[id] = statsLinks[id] or {}
            statsLinks[id][link] = true
        else
            stateEntry = base

            if base and not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then
                statsCache[link] = base
                if id then
                    statsLinks[id] = statsLinks[id] or {}
                    statsLinks[id][link] = true
                end
            end
        end
    end
    return stateEntry, statsCache[link] ~= nil
end
ns.GetStats = GearScoringEngine.resolveStats

function GearScoringEngine.evaluateItemRoleScore(link, ilvl, weights)
    local stats, complete = GearScoringEngine.resolveStats(link)
    local score = stats and ns.StatWeights.Score(stats, weights) or 0
    return score, complete
end

local function candidateComesFirst(a, b)
    if a.relicPriority ~= b.relicPriority then
        return (a.relicPriority or math.huge) < (b.relicPriority or math.huge)
    end
    if a.score ~= b.score then return a.score > b.score end
    if a.e.ilvl ~= b.e.ilvl then return a.e.ilvl > b.e.ilvl end
    return a.e.id < b.e.id
end

local inspectTip, classPrefix
local allowCache = {}
function GearScoringEngine.invalidateItemCaches(id)
    local links = statsLinks[id]
    if links then
        for link in pairs(links) do statsCache[link] = nil end
        for _, groups in pairs(scoreCache) do
            for _, cache in pairs(groups) do cache.s[id] = nil end
        end
    end
    statsLinks[id] = nil
    tooltipStatsByID[id] = nil
    allowCache[id] = nil
    local rec = ns.index and ns.index[id]
    if type(rec) == "table" then rec.junk = nil end
end

function GearScoringEngine.hasClassAllowed(id)
    local themeColor = allowCache[id]
    if themeColor ~= nil then return themeColor end
    if not classPrefix then
        classPrefix = ((ITEM_CLASSES_ALLOWED or "Classes: %s"):gsub("%%s", ""))
    end

    local lines = {}
    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local okInfo, payloadData = pcall(C_TooltipInfo.GetItemByID, id)
        if okInfo and type(payloadData) == "table" and type(payloadData.lines) == "table" then
            for index, lnVal in ipairs(payloadData.lines) do
                local txt = lnVal.leftText
                if type(txt) == "string" and not (issecretvalue and issecretvalue(txt)) then lines[index] = txt else lines[index] = false end
            end
        end
    end
    if #lines == 0 then
        if not inspectTip then
            inspectTip = CreateFrame("GameTooltip", "BayzUIBestGearScanTip", UIParent, "GameTooltipTemplate")
        end
        inspectTip:SetOwner(UIParent, "ANCHOR_NONE")
        inspectTip:ClearLines()
        local isCallOk = pcall(inspectTip.SetHyperlink, inspectTip, "item:" .. id)
        local nodeEntry = isCallOk and inspectTip:NumLines() or 0
        for index = 1, nodeEntry do
            local labelRegion = _G["BayzUIBestGearScanTipTextLeft" .. index]
            lines[index] = (labelRegion and labelRegion:GetText()) or false
        end
    end
    if #lines == 0 then return nil end
    local classToken = ns:GetActiveClassToken()
    local names = { ns:GetActiveClassDisplayName() }
    if LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classToken] then names[#names + 1] = LOCALIZED_CLASS_NAMES_MALE[classToken] end
    if LOCALIZED_CLASS_NAMES_FEMALE and LOCALIZED_CLASS_NAMES_FEMALE[classToken] then names[#names + 1] = LOCALIZED_CLASS_NAMES_FEMALE[classToken] end
    local result = true
    for index = 2, #lines do
        local resolvedValue = lines[index]
        if resolvedValue then
            local _, e = resolvedValue:find(classPrefix, 1, true)
            if e then
                local rest = resolvedValue:sub(e + 1)
                result = false
                for _, nmVal in ipairs(names) do
                    if type(nmVal) == "string" and nmVal ~= "" and rest:find(nmVal, 1, true) then result = true; break end
                end
                break
            end
        end
    end
    allowCache[id] = result
    return result
end

function GearScoringEngine.hasJunkName(name)
    if not name then return false end
    return name:find("^[Tt][Ee][Ss][Tt]") or name:find("^TEST") or name:lower():find("deprecated", 1, true)
        or name:find("^zz") or name:find("^ZZ") or name:find("^OLD") or name:find("^%[") or name:find("%[PH%]")
        or name:find("^Monster") or name:find("^PH ") or false
end

local resolveItemSpellC = (C_Item and C_Item.GetItemSpell) or GetItemSpell

function GearScoringEngine.containsUseLine(id)
    if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return nil end
    local isCallOk, payloadData = pcall(C_TooltipInfo.GetItemByID, id)
    if not isCallOk or type(payloadData) ~= "table" or type(payloadData.lines) ~= "table" then return nil end
    local prefix = ITEM_SPELL_TRIGGER_ONUSE or "Use:"
    for _, lnVal in ipairs(payloadData.lines) do
        local resolvedValue = lnVal.leftText
        if type(resolvedValue) == "string" and resolvedValue:sub(1, #prefix) == prefix then return true end
    end
    return false
end
function GearScoringEngine.hasAbilityRelic(id, rec)
    if rec.loc ~= "INVTYPE_RELIC" then return false end
    local unitRef = GearScoringEngine.containsUseLine(id)
    if unitRef ~= nil then return unitRef end
    if not resolveItemSpellC then return false end
    local isCallOk, spell = pcall(resolveItemSpellC, id)
    return isCallOk and spell ~= nil
end

function GearScoringEngine.isItemUsableByClass(rec, rules, armorType, dwOK)
    local localeTbl, cID, sID = rec.loc, rec.classID, rec.subID
    if cID == ns.CLASS_WEAPON then
        if not rules.weapons[sID] then return false end
        if localeTbl == "INVTYPE_WEAPONOFFHAND" and not dwOK then return false end
        return true
    elseif cID == ns.CLASS_ARMOR then
        if ns.ARMOR_LOCS[localeTbl] then

            return type(sID) == "number" and sID >= 1 and sID <= armorType
        end
        if localeTbl == "INVTYPE_SHIELD" then return rules.shield and sID == 6 end
        if localeTbl == "INVTYPE_RELIC" then return rules.relic == sID end
        if localeTbl == "INVTYPE_RANGED" or localeTbl == "INVTYPE_RANGEDRIGHT" or localeTbl == "INVTYPE_THROWN" then return false end
    elseif cID ~= nil then
        return false
    end
    return true
end

function GearScoringEngine.computeEquippedSlotScore(group, weights)
    local base, baseLink, complete = nil, nil, true
    if ns.viewClass then return 0, nil, false end
    for _, slot in ipairs(group.inv) do
        local link = GetInventoryItemLink("player", slot)
        local score = 0
        if link then
            local name, _, _, ilvl = resolveItemInfoC(link)
            if not name then
                complete = false
            else
                local ready
                score, ready = GearScoringEngine.evaluateItemRoleScore(link, ilvl, weights)
                if not ready then complete = false end
            end
        end
        if not base or score < base then base, baseLink = score, link end
    end
    return base or 0, baseLink, complete
end

function ns.FormatStatComparisonDelta(link, baseLink, weights, maxN)
    local alphaVal = GearScoringEngine.resolveStats(link) or {}
    local buttonWidget = (baseLink and GearScoringEngine.resolveStats(baseLink)) or {}
    local itemList = {}
    local visitedMap = {}
    for entryKey in pairs(alphaVal) do visitedMap[entryKey] = true end
    for entryKey in pairs(buttonWidget) do visitedMap[entryKey] = true end
    for entryKey in pairs(visitedMap) do
        local matchRef = weights[entryKey]
        if matchRef and matchRef > 0 then
            local dataEntry = (alphaVal[entryKey] or 0) - (buttonWidget[entryKey] or 0)
            if math.abs(dataEntry) >= 0.5 then itemList[#itemList + 1] = { k = entryKey, d = dataEntry, w = math.abs(dataEntry) * matchRef } end
        end
    end
    table.sort(itemList, function(x, y) return x.w > y.w end)
    local outputList = {}
    for index = 1, math.min(maxN or 4, #itemList) do
        local e = itemList[index]
        local formatLocalizedLabel = ns.StatWeights.Label(e.k)
        outputList[#outputList + 1] = format("%s %+d", formatLocalizedLabel, (e.d >= 0 and math.floor(e.d + 0.5) or math.ceil(e.d - 0.5)))
    end
    return table.concat(outputList, ", ")
end

function GearScoringEngine.resolveEquippedIlvl(group)
    local best
    if ns.viewClass then return nil end
    for _, slot in ipairs(group.inv) do
        local link = GetInventoryItemLink("player", slot)
        if link then
            local _, _, _, ilvl = resolveItemInfoC(link)
            if ilvl and (not best or ilvl < best) then best = ilvl end
        end
    end
    return best
end

local hasCached = C_Item and C_Item.IsItemDataCachedByID

local MISSING_KEEP = 7 * 24 * 3600
function GearScoringEngine.currentBuild()
    local version, buildNum = GetBuildInfo()
    return tostring(version or "") .. "." .. tostring(buildNum or "")
end
function GearScoringEngine.loadMissing()
    if not savedDB then return end
    local build, now = GearScoringEngine.currentBuild(), time()
    local missing = savedDB.missing
    if type(missing) ~= "table" or missing.confirmed ~= true or missing.build ~= build or type(missing.ids) ~= "table"
        or type(missing.t) ~= "number" or now - missing.t > MISSING_KEEP then
        missing = { confirmed = true, build = build, t = now, ids = {} }
        savedDB.missing = missing
    end
    for id in pairs(missing.ids) do dead[id] = true end
end
function GearScoringEngine.markMissing(id)
    dead[id] = true
    local missing = savedDB and savedDB.missing
    if type(missing) == "table" and type(missing.ids) == "table" then missing.ids[id] = true end
end
function GearScoringEngine.unmarkMissing(id)
    dead[id] = nil
    local missing = savedDB and savedDB.missing
    if type(missing) == "table" and type(missing.ids) == "table" then missing.ids[id] = nil end
end

local requestUncachedItemData
function requestUncachedItemData(id, prio)
    if dead[id] then return false end
    local tier = type(prio) == "number" and prio or (prio and 2 or 3)
    if queued[id] then GearScoringEngine.enqueue(id, tier); return true end
    local resolvedValue = requested[id]
    if resolvedValue and GetTime() - resolvedValue < 10 then return true end
    if (attempts[id] or 0) >= 3 then
        if resolvedValue and GetTime() - resolvedValue < 60 then return true end
        attempts[id] = nil
    end
    GearScoringEngine.enqueue(id, tier)
    return true
end

function ns:RequestItem(id)
    return requestUncachedItemData(id, 1)
end
function ns:CancelSearchRequests()
    for id, tier in pairs(queued) do
        if tier == 1 then queued[id] = nil end
    end
    wipe(queueSearch)
    searchHead = 1
end
function ns:IsItemQueued(id) return queued[id] ~= nil end
function ns:IsItemDead(id) return dead[id] and true or false end
function ns:GetCachedItemInfo(id)
    local rec = self.index and self.index[id]
    if type(rec) == "table" and rec.name then
        return rec.name, rec.link, rec.quality, rec.ilvl, rec.req, nil, nil, nil, rec.loc, rec.icon
    end
    if hasCached and not hasCached(id) then return nil end
    local name, link, quality, ilvl, req, alphaVal, buttonWidget, themeColor, localeTbl, iconTex = resolveItemInfoC(id)
    if name and link and type(rec) == "table" then
        rec.name, rec.link, rec.quality, rec.ilvl, rec.req = name, link, quality, ilvl or 0, req or 0
        if observedLevels and type(req) == "number" then observedLevels[id] = req end
        if iconTex then rec.icon = iconTex end
    end

    if name and dead[id] then GearScoringEngine.unmarkMissing(id) end
    return name, link, quality, ilvl, req, alphaVal, buttonWidget, themeColor, localeTbl, iconTex
end
ns.GetItemInfoC = resolveItemInfoC

function GearScoringEngine.inRange(req, minReq, maxReq, ilvl, isBis)
    if req and req > 0 then return req >= minReq and req <= maxReq end
    if isBis then return true end
    local lvVal = ilvl or 0
    return lvVal <= maxReq + 10 and lvVal >= maxReq - 2
end

local function knownRequirement(id)
    return observedLevels[id] or (ns.FixedRequiredLevels and ns.FixedRequiredLevels[id])
end

local bisRanks = {}
local rankedLists = {}
local RANK_KEEP = 6
ns.rankedLists = rankedLists

function ns:RefreshGearFilters()
    passiveCo = nil
    sourceFilterRevision = sourceFilterRevision + 1
    wipe(bisRanks)
    wipe(rankedLists)
    if self.BisPreview and self.BisPreview.OnFiltersChanged then self.BisPreview.OnFiltersChanged() end
    if self.frame and self.frame:IsShown() then
        self:Refresh(true)
    elseif self.BisPreview and self.BisPreview.RefreshFilteredRanks then
        self.BisPreview.RefreshFilteredRanks()
    end
    if self.RefreshCatalogSearchForClass then self:RefreshCatalogSearchForClass() end
end

function ns:IsItemUsableByActiveClass(rec, id)
    local rules = ns.CLASS_RULES[ns:GetActiveClassToken()]
    if not rules then return true end
    local level = UnitLevel("player")
    local class = ns:GetActiveClassToken()
    local dwOK = rules.dualWield and level >= (ns.DUAL_WIELD_LEVEL[class] or 99) or false
    return GearScoringEngine.isItemUsableByClass(rec, rules, GearScoringEngine.resolveArmorType(rules, level), dwOK)
        and (not id or GearScoringEngine.hasClassAllowed(id) ~= false)
end

function ns:SetViewClass(classToken)
    local _, mine = UnitClass("player")
    if classToken == mine then classToken = nil end
    ns.viewClass = classToken
    wipe(allowCache)
    wipe(bisRanks)
    wipe(rankedLists)
    scoreCache = {}
    ns.StatWeights.Reset()
    self:ResetIndex()
end

local lastRankRun = 0
function ns:MaybeRankBis()
    if GearScoringEngine.ranksVisible() then return end
    if self.indexState ~= "done" or not savedDB then return end
    if InCombatLockdown and InCombatLockdown() then return end
    local now = GetTime()
    if now - lastRankRun < 30 or mergeCo or passiveCo then return end
    lastRankRun = now
    passiveCo = coroutine.create(function() ns:EvaluateAllSlotCandidates() end)
    workFrame:Show()
end

function ns:IsBestInSlotCandidate(id)
    return false
end
function ns:GetBestInSlotRank(si, id)
    local ranks = bisRanks[si]
    return ranks and ranks[id] or 0
end
ns.bisRanks = bisRanks

function ns:EvaluateAllSlotCandidates()
    local passive = passiveCo and coroutine.running() == passiveCo
    if not passive then passiveCo = nil end
    local class = ns:GetActiveClassToken()
    local other = ns.viewClass ~= nil
    local rules = ns.CLASS_RULES[class]
    if not rules then return end
    local level = UnitLevel("player")
    local minReq, maxReq = self:GetLevelFilterRange()
    local sourceLevel = math.min(level, maxReq)
    wipe(qdone)
    local armorType = GearScoringEngine.resolveArmorType(rules, level)
    local dwOK = rules.dualWield and level >= (ns.DUAL_WIELD_LEVEL[class] or 99) or false
    local specs = self:GetSpecList()

    local buckets = {}
    for _, greenVal in ipairs(ns.GROUPS) do buckets[greenVal.key] = {} end
    local cand, ready, pending, skipped = 0, 0, 0, 0
    local pendingGroups, pendingIDs = {}, {}
    local function markPending(id)
        if pendingIDs[id] then return end
        pendingIDs[id] = true
        pending = pending + 1
    end
    local function waitForItem(id, rec)
        markPending(id)
        for _, group in ipairs(locToGroups[rec.loc] or {}) do pendingGroups[group.key] = true end
        if rec.loc == "INVTYPE_WEAPON" and dwOK then pendingGroups.OFF = true end
    end
    local errCount, firstErr = 0, nil
    local function handle(id, rec)
        if rec and GearScoringEngine.isItemUsableByClass(rec, rules, armorType, dwOK) and ns:IsArmorMaterialAllowed(rec)
           and ns:IsItemSourceAllowed(rec, id, sourceLevel)
           and not (savedDB.mobCut and rec.minLvl and not ((rec.kinds.craft and savedDB.crafting) or (rec.kinds.quest and savedDB.quests)) and rec.minLvl > maxReq + 8) then
            cand = cand + 1
            local name, link, quality, ilvl, reqLevel = rec.name, rec.link, rec.quality, rec.ilvl, rec.req
            if not name and (not hasCached or hasCached(id)) then
                name, link, quality, ilvl, reqLevel = resolveItemInfoC(id)
                if name and link then
                    rec.name, rec.link, rec.quality, rec.ilvl, rec.req = name, link, quality, ilvl or 0, reqLevel or 0
                    if type(reqLevel) == "number" then observedLevels[id] = reqLevel end
                end
            end
            if not name or not link then
                local knownLevel = knownRequirement(id)
                if type(knownLevel) == "number" and knownLevel > 0 and (knownLevel < minReq or knownLevel > maxReq) then return end
                local elVal = rec.estLvl or rec.minLvl
                local tier = knownLevel and 2 or (rec.new and 4 or ((elVal and elVal >= minReq - 8 and elVal <= maxReq + 10) and 2 or 3))
                requestUncachedItemData(id, tier)
                if dead[id] then skipped = skipped + 1 else waitForItem(id, rec) end
            else
                ready = ready + 1
                if rec.junk == nil then
                    if rec.new and GearScoringEngine.hasJunkName(name) then
                        rec.junk = true
                    elseif rec.loc == "INVTYPE_RELIC" then
                        local unitRef = GearScoringEngine.containsUseLine(id)
                        if unitRef ~= nil then rec.junk = unitRef end
                    else
                        rec.junk = false
                    end
                end
                local hasJunk = rec.junk or (rec.junk == nil and GearScoringEngine.hasAbilityRelic(id, rec))
                if quality and savedDB.qual[quality] and not hasJunk and GearScoringEngine.inRange(reqLevel, minReq, maxReq, ilvl, ns:IsBestInSlotCandidate(id)) then
                    local entry = { id = id, name = name, link = link, ilvl = ilvl or 0, req = reqLevel or 0, rec = rec, quality = quality }
                    for _, greenVal in ipairs(locToGroups[rec.loc]) do
                        table.insert(buckets[greenVal.key], entry)
                    end
                    if rec.loc == "INVTYPE_WEAPON" and dwOK then
                        table.insert(buckets.OFF, entry)
                    end
                end
            end
        end
    end
    for id, rec in pairs(self.index) do
        if passive then GearScoringEngine.maybeYield() end
        local isCallOk, errorObj = pcall(handle, id, rec)
        if not isCallOk then
            errCount = errCount + 1
            firstErr = firstErr or (tostring(id) .. ": " .. tostring(errorObj))
        end
    end
    local twoHanded = false
    local mhVal = (not other) and GetInventoryItemLink("player", 16) or nil
    if mhVal then
        local _, _, _, localeTbl = resolveItemInfoInstantC(mhVal)

        twoHanded = (localeTbl == "INVTYPE_2HWEAPON" or localeTbl == "INVTYPE_RANGED")
    end

    local perSlot = savedDB.perSlot

    local finalRanks, finalLists = bisRanks, rankedLists
    local bisRanks, rankedLists, funnel, views, slotError = {}, {}, {}, {}, nil
    for si, spec in ipairs(specs) do
        scoreCache[si] = scoreCache[si] or {}
        local specCache = scoreCache[si]
        bisRanks[si] = {}
        local specRanked = {}
        rankedLists[si] = specRanked
        local picks = {}
        for _, greenVal in ipairs(ns.GROUPS) do
            local okSlot, errSlot = pcall(function()

                local weights = ns.StatWeights.For(si, spec, greenVal)
                local cache = specCache[greenVal.key]
                if not cache or cache.w ~= weights then
                    cache = { w = weights, s = {} }
                    specCache[greenVal.key] = cache
                end
                local scVal = cache.s
                local itemList = {}

                local sortTokens
                if savedDB.sortStats and next(savedDB.sortStats) then
                    sortTokens = {}
                    for _, stateEntry in ipairs(ns.SORT_STATS or {}) do
                        if savedDB.sortStats[stateEntry.key] then sortTokens[#sortTokens + 1] = stateEntry.tokens end
                    end
                end
                for _, e in ipairs(buckets[greenVal.key]) do
                    local relic = e.rec.loc == "INVTYPE_RELIC"
                    local relicPriority = relic and spec.relics and spec.relics[e.id] or nil
                    if not relic or relicPriority then
                        local score = scVal[e.id]
                        if not score then
                            local complete
                            score, complete = GearScoringEngine.evaluateItemRoleScore(e.link, e.ilvl, weights)
                            if complete then scVal[e.id] = score else waitForItem(e.id, e.rec) end
                        end
                        local svVal
                        if sortTokens then
                            svVal = 0
                            local stt = GearScoringEngine.resolveStats(e.link)
                            if stt then
                                for _, grp in ipairs(sortTokens) do
                                    local matchRef = 0
                                    for _, tkVal in ipairs(grp) do if (stt[tkVal] or 0) > matchRef then matchRef = stt[tkVal] end end
                                    svVal = svVal + matchRef
                                end
                            end
                        end
                        itemList[#itemList + 1] = { e = e, score = score, bis = 0, sv = svVal, relicPriority = relicPriority }
                    end
                end
                table.sort(itemList, candidateComesFirst)
                local base, baseLink, baseReady = GearScoringEngine.computeEquippedSlotScore(greenVal, weights)
                local equippedRelicID = greenVal.key == "RANGED" and spec.relics and baseLink and tonumber(baseLink:match("item:(%d+)"))
                local baseRelicPriority = equippedRelicID and spec.relics[equippedRelicID]
                local weaponSwitch = (greenVal.key == "MAIN1H" or greenVal.key == "OFF") and twoHanded
                if greenVal.key == "MAIN2H" and not other and not twoHanded then
                    local offLink = GetInventoryItemLink("player", 17)
                    if offLink then
                        local name, _, _, ilvl = resolveItemInfoC(offLink)
                        if name then

                            local offScore, offReady = GearScoringEngine.evaluateItemRoleScore(offLink, ilvl, ns.StatWeights.For(si, spec, greenVal, "OFF"))
                            base = base + offScore
                            baseReady = baseReady and offReady
                        else baseReady = false end
                        baseLink = nil
                    end
                end
                local comparable = not other and baseReady and not weaponSwitch
                if not other and not baseReady then
                    pendingGroups[greenVal.key] = true
                    local slots = greenVal.key == "MAIN2H" and { 16, 17 } or greenVal.inv
                    for _, invSlot in ipairs(slots) do
                        local id = GetInventoryItemID and GetInventoryItemID("player", invSlot)
                        if id then markPending(id) end
                    end
                end
                local compareNote = other and L["다른 직업 보기"] or (not baseReady and L["착용 장비 확인 중"])
                    or (weaponSwitch and L["무기 조합 확인 필요"])
                    or (greenVal.key == "MAIN2H" and not twoHanded and not baseLink and base > 0 and L["주무기 + 보조 장비 합산 비교"])
                local presentReference = other or weaponSwitch or not baseReady
                if si == 1 then funnel[greenVal.key] = { cand = #itemList, base = base, top = itemList[1] and itemList[1].score or 0, topId = itemList[1] and itemList[1].e.id } end
                local baseIlvl = GearScoringEngine.resolveEquippedIlvl(greenVal)
                local picked = {}

                local worn = {}

                local wornSlots = (greenVal.key == "MAIN1H" or greenVal.key == "OFF") and { 16, 17 } or greenVal.inv
                for _, invSlot in ipairs(wornSlots) do
                    local wid = (not other) and GetInventoryItemID and GetInventoryItemID("player", invSlot)
                    if wid then worn[wid] = true end
                end
                local priorityQueue = ns.searchText
                if priorityQueue == "" then priorityQueue = nil end
                local function doesCandidateMatchFilter(e)
                    if string.find(string.lower(e.name or ""), priorityQueue, 1, true) then return true end
                    return string.find(ns:SourceSearchText(e.rec), priorityQueue, 1, true) ~= nil
                end

                local emptySlot = (base or 0) <= 0 and not baseLink
                local function isUpgrade(boxWidth)

                    if not comparable or worn[boxWidth.e.id] then return false end
                    if boxWidth.relicPriority then
                        return emptySlot or (baseRelicPriority and boxWidth.relicPriority < baseRelicPriority) or false
                    end
                    if emptySlot then return boxWidth.score > 0 end
                    return boxWidth.score > base * (1 + ns.UPGRADE_MARGIN_PCT) + ns.UPGRADE_MARGIN_ABS
                end
                local function allowed(e)
                    if not savedDB.classFilter then return true end
                    local usable = GearScoringEngine.hasClassAllowed(e.id)
                    if usable == nil then waitForItem(e.id, e.rec) end
                    return usable
                end
                local function pick(boxWidth, hasUpgrade)
                    local e = boxWidth.e
                    picked[#picked + 1] = { id = e.id, link = e.link, ilvl = e.ilvl, req = e.req, rec = e.rec,
                        quality = e.quality, score = boxWidth.score, relic = boxWidth.relicPriority ~= nil,
                        upgrade = hasUpgrade, baseIlvl = baseIlvl, baseScore = base,
                        bis = boxWidth.bis, rank = boxWidth.rank, worn = worn[e.id] and true or false,
                        baseLink = baseLink, weights = weights, sortVal = boxWidth.sv, comparable = comparable, compareNote = compareNote }
                end

                local bisCount = #greenVal.inv
                local limit = priorityQueue and 30 or perSlot
                local listMode = not sortTokens and not priorityQueue

                local keep = math.max(bisCount + 2, RANK_KEEP)
                local rankedList = {}
                specRanked[greenVal.key] = rankedList
                local rank = 0
                for _, boxWidth in ipairs(itemList) do
                    local e = boxWidth.e
                    local hasUpgrade = isUpgrade(boxWidth)
                    if rank >= keep then
                        if not listMode or #picked >= limit then break end

                        if savedDB.upgradeOnly and not presentReference and not hasUpgrade and not worn[e.id] then break end
                    end
                    if allowed(e) then
                        if boxWidth.relicPriority or boxWidth.score > 0 then
                            rank = rank + 1
                            boxWidth.rank = rank
                            if rank <= bisCount + 2 then
                                boxWidth.bis = (rank <= bisCount) and 2 or 1
                            end
                            if rank <= keep then
                                rankedList[#rankedList + 1] = { id = e.id, link = e.link, ilvl = e.ilvl, req = e.req, rec = e.rec,
                                    quality = e.quality, score = boxWidth.score, relic = boxWidth.relicPriority ~= nil,
                                    rank = rank, bis = boxWidth.bis,
                                    worn = worn[e.id] and true or false, upgrade = hasUpgrade }
                            end
                        end
                        if listMode and #picked < limit then
                            local isBis = boxWidth.rank and boxWidth.rank <= bisCount
                            if isBis or presentReference or not savedDB.upgradeOnly or hasUpgrade then pick(boxWidth, hasUpgrade) end
                        end
                    end
                end

                if not listMode then
                    local order = itemList
                    if sortTokens then
                        order = {}
                        for i, x in ipairs(itemList) do order[i] = x end
                        table.sort(order, function(alphaVal, buttonWidget)
                            if alphaVal.sv ~= buttonWidget.sv then return alphaVal.sv > buttonWidget.sv end
                            return candidateComesFirst(alphaVal, buttonWidget)
                        end)
                    end
                    for _, boxWidth in ipairs(order) do
                        local hasUpgrade = isUpgrade(boxWidth)
                        if priorityQueue and not doesCandidateMatchFilter(boxWidth.e) then

                        elseif (priorityQueue or presentReference or not savedDB.upgradeOnly or hasUpgrade) and allowed(boxWidth.e) then
                            pick(boxWidth, hasUpgrade)
                            if #picked >= limit then break end
                        end
                    end
                end

                if listMode and #picked == 0 and not other then
                    for _, invSlot in ipairs(greenVal.inv) do
                        local link = GetInventoryItemLink("player", invSlot)
                        local wid = GetInventoryItemID and GetInventoryItemID("player", invSlot)
                        local wornLoc = link and select(4, resolveItemInfoInstantC(link))
                        local inGroup = wornLoc and (greenVal.locs[wornLoc] or (greenVal.key == "OFF" and ns.OFF_EXTRA_LOCS[wornLoc]))
                        if link and wid and inGroup then
                            local name, _, quality, ilvl, reqLevel = resolveItemInfoC(link)
                            if name then
                                local rec = type(self.index[wid]) == "table" and self.index[wid]
                                    or { src = {}, icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(wid) }
                                picked[#picked + 1] = { id = wid, link = link, ilvl = ilvl or 0, req = reqLevel or 0, rec = rec,
                                    quality = quality, score = (GearScoringEngine.evaluateItemRoleScore(link, ilvl, weights)), upgrade = false,
                                    baseIlvl = baseIlvl, baseScore = base, bis = 0, worn = true, baseLink = baseLink, weights = weights,
                                    relic = wornLoc == "INVTYPE_RELIC",
                                    comparable = comparable, compareNote = compareNote }
                            end
                        end
                    end
                end
                if #picked > 0 then picks[greenVal.key] = picked end
            end)
            if not okSlot then slotError = greenVal.key .. ": " .. tostring(errSlot) end
            if passive and debugprofilestop() - budgetStart >= frameBudget then coroutine.yield() end
        end
        views[si] = picks
    end

    local bands = {}
    for _, greenVal in ipairs(ns.GROUPS) do
        local matchRef = 0
        for si = 1, #specs do
            local pkVal = views[si][greenVal.key]
            if pkVal and #pkVal > matchRef then matchRef = #pkVal end
        end
        if matchRef > 0 then bands[#bands + 1] = { group = greenVal, count = matchRef } end
    end

    local scanning = self.indexState == "running" and savedDB.unknownItems and not savedDB.sourcedOnly
    for si, groups in ipairs(rankedLists) do
        local ranks = bisRanks[si]
        for key, list in pairs(groups) do
            if scanning or pendingGroups[key] or errCount > 0 or slotError then
                for _, row in ipairs(list) do row.provisional, row.bis = true, 0 end
                for _, row in ipairs(views[si][key] or {}) do row.provisional, row.bis = true, 0 end
            else
                for _, row in ipairs(list) do
                    if row.bis and row.bis > (ranks[row.id] or 0) then ranks[row.id] = row.bis end
                end
            end
        end
    end
    wipe(finalRanks)
    wipe(finalLists)
    for si, ranks in pairs(bisRanks) do finalRanks[si] = ranks end
    for si, groups in pairs(rankedLists) do finalLists[si] = groups end
    self.funnel, self.slotError = funnel, slotError
    self.itemErrors, self.firstItemError = errCount, firstErr
    self.pendingRankItems = pendingIDs
    self.views, self.bands = views, bands
    self.stats.candidates, self.stats.ready, self.stats.pending = cand, ready, pending
    self.stats.skipped = skipped

    if ns.BisPreview and ns.BisPreview.OnRanksUpdated then pcall(ns.BisPreview.OnRanksUpdated) end
    return pending
end

local hasQuestDone = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted
function GearScoringEngine.resolveQuestDone(qid)
    local entryValue = qdone[qid]
    if entryValue == nil then
        entryValue = false
        if hasQuestDone then
            local isCallOk, rowEntry = pcall(hasQuestDone, qid)
            entryValue = isCallOk and rowEntry and true or false
        end
        qdone[qid] = entryValue
    end
    return entryValue
end

function GearScoringEngine.resolveSrcAllowed(sourceData)
    if not ns.IsItemSourceVisible(sourceData) then return false end
    local entryKey = sourceData.kind
    if entryKey == "craft" then return savedDB.crafting and true or false end
    if entryKey == "unknown" then return savedDB.unknownItems and not savedDB.sourcedOnly or false end
    if sourceData.worldDrop then return savedDB.auction and not savedDB.sourcedOnly or false end
    if savedDB.sourcedOnly and sourceData.chance and sourceData.chance < (savedDB.minChance or 0) then return false end
    if entryKey == "quest" then return savedDB.quests and true or false end

    if sourceData.chance and sourceData.chance < (savedDB.minChance or 0) then return savedDB.auction and true or false end
    return true
end
ns.IsDropSourceCategoryAllowed = GearScoringEngine.resolveSrcAllowed
ns.searchText = ""

function ns:IsItemSourceAllowed(rec, id, level)
    if not level then
        local _, maxReq = self:GetLevelFilterRange()
        level = math.min(UnitLevel("player") or maxReq, maxReq)
    end
    local enabled = false
    for _, stateFlag in ipairs(rec.src) do
        if GearScoringEngine.resolveSrcAllowed(stateFlag) then
            enabled = true
            if stateFlag.kind ~= "quest" or GearScoringEngine.resolveQuestMinLevel(stateFlag.qid, stateFlag.ml) <= level then return true end
        end
    end

    if enabled and id and resolveItemCountC then
        local isCallOk, totalCount = pcall(resolveItemCountC, id, false)
        return isCallOk and type(totalCount) == "number" and totalCount > 0
    end
    return false
end

local titleRequested = {}
function ns:QuestTitle(stateFlag)

    if L["요구 레벨"] ~= "요구 레벨" then
        if stateFlag.titleEn then return stateFlag.titleEn end
        if stateFlag.inst and not stateFlag.inst:find("[\128-\255]") then return stateFlag.inst end
    end
    local apiInfo = GearScoringEngine.resolveQuestInfo(stateFlag.qid)
    if L["요구 레벨"] == "요구 레벨" and apiInfo and type(apiInfo.title) == "string" and apiInfo.title:find("[\128-\255]") then
        return apiInfo.title
    end
    local resolvedValue
    if C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local isCallOk, rowEntry = pcall(C_QuestLog.GetTitleForQuestID, stateFlag.qid)
        if isCallOk and type(rowEntry) == "string" and rowEntry ~= "" then resolvedValue = rowEntry end
    end
    if not resolvedValue then
        if not titleRequested[stateFlag.qid] and C_QuestLog and C_QuestLog.RequestLoadQuestByID then
            titleRequested[stateFlag.qid] = true
            pcall(C_QuestLog.RequestLoadQuestByID, stateFlag.qid)
        end

        resolvedValue = stateFlag.inst or ("#" .. tostring(stateFlag.qid or "?"))
    end
    return resolvedValue
end

local KIND_PRIORITY = { drop = 1, quest = 2, craft = 3, vendor = 4 }

function ns:PrimarySource(rec)
    local best, bestP
    for _, stateFlag in ipairs(rec.src) do
        if GearScoringEngine.resolveSrcAllowed(stateFlag) then
            local anchorTarget = KIND_PRIORITY[stateFlag.kind] or 4
            if not bestP or anchorTarget < bestP then best, bestP = stateFlag, anchorTarget end
        end
    end
    return best
end

function GearScoringEngine.hasKorean() return L["요구 레벨"] == "요구 레벨" end

local npcAsked = {}
function GearScoringEngine.resolveNpcName(id)
    if type(id) ~= "number" or id <= 0 then return nil end
    local lookupCache = savedDB and savedDB.npcNames
    if lookupCache and lookupCache[id] then return lookupCache[id] end
    if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return nil end
    local isCallOk, payloadData = pcall(C_TooltipInfo.GetHyperlink, ("unit:Creature-0-0-0-0-%d-0000000000"):format(id))
    local line = isCallOk and type(payloadData) == "table" and payloadData.lines and payloadData.lines[1]
    local name = line and line.leftText
    if type(name) == "string" and not (issecretvalue and issecretvalue(name)) and name ~= "" then
        if savedDB then savedDB.npcNames = savedDB.npcNames or {}; savedDB.npcNames[id] = name end
        return name
    end
    npcAsked[id] = true
    return nil
end

local zoneEnglish, zoneEnglishFrom
function GearScoringEngine.englishZoneName(name)
    local nk = ns.NamesKO
    if type(nk) ~= "table" then return nil end
    if zoneEnglishFrom ~= nk then
        zoneEnglishFrom, zoneEnglish = nk, {}
        for _, tbl in ipairs({ nk.boss or false, nk.zone or false }) do
            if type(tbl) == "table" then
                for en, ko in pairs(tbl) do
                    if type(en) == "string" and type(ko) == "string" then zoneEnglish[ko] = en end
                end
            end
        end
    end
    return zoneEnglish[name]
end

function GearScoringEngine.locInst(name)
    if not name then return "?" end
    if GearScoringEngine.hasKorean() then
        local koVal = (ns.NamesKO and ns.NamesKO.zone[name]) or (ns.ItemSources and ns.ItemSources.names and ns.ItemSources.names[name])
        if koVal then return koVal end
        return L[name]
    end
    local text = L[name]

    if text == name and type(name) == "string" and name:find("[\128-\255]") then
        text = GearScoringEngine.englishZoneName(name) or text
    end
    return text
end
function GearScoringEngine.locBoss(boss, npc)
    if not boss then return "?" end
    local base, nodeEntry = boss:match("^(.-) 외 (%d+)$")
    local name = base or boss
    if GearScoringEngine.hasKorean() then
        local koVal = (ns.NamesKO and ns.NamesKO.boss[name]) or (ns.ItemSources and ns.ItemSources.names and ns.ItemSources.names[name]) or (npc and GearScoringEngine.resolveNpcName(npc))
        if koVal then name = koVal end
    end
    if base then name = name .. string.format(L[" 외 %d"], tonumber(nodeEntry)) end
    local chest = name:match("^상자: (.+)$")
    if chest then name = L["상자: "] .. chest end
    return name
end
ns.GetLocalizedInstanceName, ns.GetLocalizedBossName = GearScoringEngine.locInst, GearScoringEngine.locBoss

function ns:SourceSearchText(rec)
    if type(rec) ~= "table" then return "" end
    local lang = (ns.GetActiveLocale and ns.GetActiveLocale()) or ""
    if rec.searchText and rec.searchLang == lang and rec.searchFilterRevision == sourceFilterRevision then return rec.searchText end
    local parts = {}
    local hasSchedule
    for _, stateFlag in ipairs(rec.src or {}) do
        hasSchedule = hasSchedule or stateFlag.contentGate
        if ns.IsItemSourceVisible(stateFlag) then
            parts[#parts + 1] = stateFlag.boss or ""
            parts[#parts + 1] = stateFlag.inst or ""
            if stateFlag.map == 3052 or stateFlag.inst == "지하 심굴" then
                parts[#parts + 1] = "지하심굴 지하굴 Barrow Deeps"
            elseif stateFlag.map == 2981 or stateFlag.inst == "하이잘 정상" then
                parts[#parts + 1] = "하이잘정상 Hyjal Summit"
            end
            if stateFlag.boss and stateFlag.boss ~= "" and stateFlag.boss ~= "?" then
                local ok, name = pcall(GearScoringEngine.locBoss, stateFlag.boss, stateFlag.creature)
                if ok and type(name) == "string" then parts[#parts + 1] = name end
            end
            if stateFlag.kind == "quest" then
                local ok, title = pcall(ns.QuestTitle, ns, stateFlag)
                if ok and type(title) == "string" then parts[#parts + 1] = title end
            elseif stateFlag.inst and stateFlag.inst ~= "" then
                local ok, name = pcall(GearScoringEngine.locInst, stateFlag.inst)
                if ok and type(name) == "string" then parts[#parts + 1] = name end
            end
        end
    end
    local text = string.lower(table.concat(parts, " "))
    if not hasSchedule then
        rec.searchText, rec.searchLang, rec.searchFilterRevision = text, lang, sourceFilterRevision
    end
    return text
end

function GearScoringEngine.placeName(inst)
    if type(inst) ~= "string" or inst == "" or inst == "?" then return nil end
    local name = GearScoringEngine.locInst(inst)
    if type(name) ~= "string" or name == "" then return nil end
    return name
end

do
    local TEXT = { "우두머리 처치", "퀘스트 보상", "상인 판매", "월드 드랍", "업적", "전문 기술", "교역소" }
    local KIND = { [1] = "drop", [2] = "quest", [3] = "vendor", [4] = "drop", [6] = "craft" }
    local cache = {}
    local function plain(v) return type(v) == "number" and not (issecretvalue and issecretvalue(v)) end
    function GearScoringEngine.gameSource(itemID)
        if type(itemID) ~= "number" then return nil end
        local t = cache[itemID]
        if t == nil then
            local tc = C_TransmogCollection
            if not (tc and tc.GetItemInfo and tc.GetSourceInfo) then return nil end
            local ok, _, sourceID = pcall(tc.GetItemInfo, itemID)
            if not (ok and plain(sourceID)) then

                local loaded = C_Item and C_Item.IsItemDataCachedByID and C_Item.IsItemDataCachedByID(itemID)
                if loaded then cache[itemID] = false end
                return nil
            end
            local ok2, info = pcall(tc.GetSourceInfo, sourceID)
            t = ok2 and type(info) == "table" and info.sourceType
            if not plain(t) or t <= 0 then t = false end
            cache[itemID] = t
        end
        if not t then return nil end
        local text = TEXT[t] and L[TEXT[t]] or _G["TRANSMOG_SOURCE_" .. t]
        if type(text) ~= "string" or text == "" then return nil end
        return text, KIND[t]
    end
end

function GearScoringEngine.dropPlace(stateFlag)
    local place = GearScoringEngine.placeName(stateFlag.inst)
    if place then return place end
    if stateFlag.boss and stateFlag.boss ~= "" and stateFlag.boss ~= "?" then
        return GearScoringEngine.locBoss(stateFlag.boss, stateFlag.creature)
    end
    return L["월드 드랍"]
end

function ns:FormatCompactDropSource(rec, id)
    local stateFlag = self:PrimarySource(rec)
    if not stateFlag then
        local est = id and self:EstimateSource(id)
        return est and (L["추정: "] .. est.short) or "?"
    end
    if stateFlag.kind == "unknown" then
        local est = id and self:EstimateSource(id)
        if est then return L["추정: "] .. est.short end
        local gameText = GearScoringEngine.gameSource(id or stateFlag.item)
        if gameText then return string.format(L["%s (신규)"], gameText) end
        return L["출처 불명 (신규)"]
    end
    if stateFlag.kind == "craft" then return L["제작:"] .. GearScoringEngine.locInst(stateFlag.inst) end
    if stateFlag.kind == "quest" then return L["퀘스트:"] .. self:QuestTitle(stateFlag) end
    if stateFlag.kind == "vendor" then return L["상인:"] .. GearScoringEngine.locBoss(stateFlag.boss or "?", stateFlag.creature) end
    if stateFlag.worldDrop or (stateFlag.chance and stateFlag.chance < (savedDB.minChance or 0)) then return L["월드 드랍"] end
    return GearScoringEngine.dropPlace(stateFlag)
end

function ns:FormatDetailedDropSource(stateFlag)
    local displayText = self:FormatPrimaryDropSource(stateFlag)
    if stateFlag.learned then displayText = displayText .. L[" (직접 확인)"] end
    return displayText
end
function ns:FormatPrimaryDropSource(stateFlag)
    if stateFlag.kind == "unknown" then
        local gameText = GearScoringEngine.gameSource(stateFlag.item)
        if gameText then return string.format(L["획득처: %s (Forever 신규 아이템)"], gameText) end
        return L["획득처 불명 (Forever 신규 아이템)"]
    end
    if stateFlag.kind == "craft" then
        local resolvedValue = L["제작: "] .. GearScoringEngine.locInst(stateFlag.inst)
        if stateFlag.boss == "도안 필요" then resolvedValue = resolvedValue .. L[" [도안 필요]"] end
        if stateFlag.skill and stateFlag.skill > 0 then resolvedValue = resolvedValue .. L[" (숙련 "] .. stateFlag.skill .. ")" end
        return resolvedValue
    elseif stateFlag.kind == "quest" then
        local resolvedValue = L["퀘스트: "] .. self:QuestTitle(stateFlag) .. " (Lv." .. (stateFlag.ql or "?")
        local minimum = GearScoringEngine.resolveQuestMinLevel(stateFlag.qid, stateFlag.ml)
        if minimum > 0 then resolvedValue = resolvedValue .. L[", 수락 Lv."] .. minimum end
        return resolvedValue .. ") · " .. (stateFlag.choice and L["선택 보상"] or L["확정 보상"])
    end
    if stateFlag.kind == "vendor" then
        local vendorZone = GearScoringEngine.placeName(stateFlag.inst)
        return L["상인: "] .. GearScoringEngine.locBoss(stateFlag.boss or "?", stateFlag.creature) .. (vendorZone and (" (" .. vendorZone .. ")") or "")
    end
    if stateFlag.chance and stateFlag.chance < (savedDB.minChance or 0) then
        return string.format(L["월드 드랍 - 잡몹 (%.3f%%)"], stateFlag.chance)
    end
    local dropZone = GearScoringEngine.placeName(stateFlag.inst)
    local dropBoss = (stateFlag.boss and stateFlag.boss ~= "" and stateFlag.boss ~= "?") and GearScoringEngine.locBoss(stateFlag.boss, stateFlag.creature) or nil
    local resolvedValue = (dropZone and dropBoss) and (dropZone .. " - " .. dropBoss) or dropZone or dropBoss or L["월드 드랍"]
    if stateFlag.worldDrop then return resolvedValue .. " (" .. L["월드 드랍"] .. ")" end
    if stateFlag.chance then resolvedValue = resolvedValue .. string.format(" (%.1f%%)", stateFlag.chance) end
    return resolvedValue
end

local EST_WINDOW = 3
local EST_WIDE = 25
local EST_KIND = { drop = 1, quest = 2, vendor = 3, craft = 4 }
function GearScoringEngine.resolveKnownSource(rec)
    local best, bpVal
    for _, stateFlag in ipairs(rec.src) do
        local anchorTarget = EST_KIND[stateFlag.kind]
        if anchorTarget and GearScoringEngine.isSourceAvailable(stateFlag)
            and (not bpVal or anchorTarget < bpVal) then best, bpVal = stateFlag, anchorTarget end
    end
    return best
end

function ns:EstimateSource(id)
    local est = self:EstimateSourceByNumber(id)
    if not est then return nil end
    local gameText, gameKind = GearScoringEngine.gameSource(id)
    if gameText and gameKind ~= est.kind then return nil end
    return est
end

function ns:EstimateSourceByNumber(id)
    if type(id) ~= "number" or self.indexState ~= "done" then return nil end

    local function sourceAt(number)
        local rec = self.index[number]
        return rec and GearScoringEngine.resolveKnownSource(rec)
    end
    if sourceAt(id) then return nil end
    local best, bestD
    for dataEntry = 1, EST_WINDOW do
        if sourceAt(id - dataEntry) then best, bestD = id - dataEntry, dataEntry
        elseif sourceAt(id + dataEntry) then best, bestD = id + dataEntry, dataEntry end
        if best then break end
    end
    if not best then

        local kinds, insts, nodeEntry, nearest, ndVal = {}, {}, 0, nil, nil
        for dataEntry = EST_WINDOW + 1, EST_WIDE do
            for side = -1, 1, 2 do
                local cand = id + dataEntry * side
                local optionRef = sourceAt(cand)
                if optionRef then
                    nodeEntry = nodeEntry + 1
                    kinds[optionRef.kind] = true
                    insts[optionRef.inst or "?"] = true
                    if not nearest then nearest, ndVal = cand, dataEntry end
                end
            end
        end
        if nodeEntry < 2 then return nil end
        local kind, nkVal = nil, 0
        for entryKey in pairs(kinds) do kind = entryKey; nkVal = nkVal + 1 end
        if nkVal ~= 1 then return nil end
        local inst, niVal = nil, 0
        for entryKey in pairs(insts) do inst = entryKey; niVal = niVal + 1 end
        local extractSafeTooltipText
        if kind == "quest" then extractSafeTooltipText = L["퀘스트 보상"]
        elseif kind == "vendor" then extractSafeTooltipText = L["상인 판매"]
        elseif kind == "craft" then extractSafeTooltipText = L["제작"]
        elseif niVal == 1 and GearScoringEngine.placeName(inst) then extractSafeTooltipText = GearScoringEngine.placeName(inst) .. L[" 드랍"]
        else return nil end
        return { short = extractSafeTooltipText, long = extractSafeTooltipText, near = nearest, dist = ndVal, sure = false, wide = true, kind = kind }
    end
    local stateFlag = GearScoringEngine.resolveKnownSource(self.index[best])
    local short, long
    if stateFlag.kind == "drop" then
        local zone = GearScoringEngine.placeName(stateFlag.inst)
        local boss = (stateFlag.boss and stateFlag.boss ~= "" and stateFlag.boss ~= "?") and GearScoringEngine.locBoss(stateFlag.boss, stateFlag.creature) or nil
        if not zone and not boss then return nil end
        short = zone or boss
        long = (zone and boss) and (zone .. " - " .. boss) or short
    elseif stateFlag.kind == "quest" then
        short = L["퀘스트:"] .. self:QuestTitle(stateFlag)
        long = L["퀘스트: "] .. self:QuestTitle(stateFlag) .. L[" 근처 퀘스트"]
    elseif stateFlag.kind == "vendor" then
        short = L["상인:"] .. GearScoringEngine.locBoss(stateFlag.boss or "?", stateFlag.creature)
        local vendorZone = GearScoringEngine.placeName(stateFlag.inst)
        long = L["상인: "] .. GearScoringEngine.locBoss(stateFlag.boss or "?", stateFlag.creature) .. (vendorZone and (" (" .. vendorZone .. ")") or "")
    else
        short = L["제작:"] .. GearScoringEngine.locInst(stateFlag.inst)
        long = L["제작: "] .. GearScoringEngine.locInst(stateFlag.inst)
    end

    local sure = false
    for dataEntry = 1, EST_WINDOW * 2 do
        local other = (best < id) and (id + dataEntry) or (id - dataEntry)
        local optionRef = sourceAt(other)
        if optionRef then
            sure = (optionRef.kind == stateFlag.kind and optionRef.inst == stateFlag.inst)
            break
        end
    end
    return { short = short, long = long, near = best, dist = bestD, sure = sure, kind = stateFlag.kind }
end

function GearScoringEngine.resolveItemNameOf(id)
    local nodeEntry
    if C_Item and C_Item.GetItemNameByID then
        local isCallOk, rowEntry = pcall(C_Item.GetItemNameByID, id)
        if isCallOk and type(rowEntry) == "string" then nodeEntry = rowEntry end
    end
    if not nodeEntry then
        local isCallOk, rowEntry = pcall(resolveItemInfoC, id)
        if isCallOk and type(rowEntry) == "string" then nodeEntry = rowEntry end
    end
    if not nodeEntry then
        local nmVal = ns.CraftData and ns.CraftData.names and ns.CraftData.names[id]
        if nmVal then nodeEntry = (L["요구 레벨"] ~= "요구 레벨") and nmVal[2] or nmVal[1] end
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    end
    return nodeEntry or ("#" .. id)
end
function ns:CraftDetailLines(id)
    local apiInfo = ns.CraftData and ns.CraftData.info and ns.CraftData.info[id]
    if not apiInfo then return nil end
    local outputList = {}
    if apiInfo.reag and #apiInfo.reag > 0 then
        local parts = {}
        for _, rowEntry in ipairs(apiInfo.reag) do
            parts[#parts + 1] = GearScoringEngine.resolveItemNameOf(rowEntry[1]) .. ((rowEntry[2] or 1) > 1 and (" x" .. rowEntry[2]) or "")
        end
        outputList[#outputList + 1] = L["  재료: "] .. table.concat(parts, ", ")
    end
    local english = L["요구 레벨"] ~= "요구 레벨"
    local sourceData = english and apiInfo.srcEn or apiInfo.src
    local data = _G.BayzUI_Data
    if type(sourceData) == "string" and type(data) == "table" and type(data.OpenText) == "function" then
        local ok, kept = pcall(data.OpenText, sourceData)
        if ok and type(kept) == "string" then sourceData = kept end
    end
    if sourceData and sourceData ~= "" then outputList[#outputList + 1] = L["  배우는 곳: "] .. sourceData end
    return outputList
end

function ns:BuildFullSourceDescription(rec)
    local stateFlag = self:PrimarySource(rec)
    if not stateFlag then return L["출처 불명"] end
    local nodeEntry = 0
    for _, optionRef in ipairs(rec.src) do if GearScoringEngine.resolveSrcAllowed(optionRef) then nodeEntry = nodeEntry + 1 end end
    local displayText = self:FormatDetailedDropSource(stateFlag)
    if nodeEntry > 1 then displayText = displayText .. string.format(L[" 외 %d곳"], nodeEntry - 1) end
    return displayText
end

local syncScheduled = false
local syncDue = 0
local syncToken = 0
local lastPending, stall = -1, 0

function ns:ScheduleRefresh(delay)
    delay = delay or 0.25
    local targetKey = GetTime() + delay
    if syncScheduled and targetKey >= syncDue - 0.05 then return end
    syncScheduled = true
    syncDue = targetKey
    syncToken = syncToken + 1
    local myToken = syncToken
    C_Timer.After(delay, function()
        if myToken ~= syncToken then return end
        syncScheduled = false
        ns:Refresh()
    end)
end

local uiScheduled = false
function ns:ScheduleUIUpdate()
    if uiScheduled then return end
    uiScheduled = true
    C_Timer.After(0.25, function()
        uiScheduled = false
        if ns.frame and ns.frame:IsShown() and (ns.indexState == "done" or ns.indexBaseReady) and not ns.lastError then ns:UpdateUI() end
    end)
end

function ns:Prewarm()
    if not savedDB then return end
    local class = self:GetActiveClassToken()
    local rules = ns.CLASS_RULES[class]
    if not rules then return end
    local level = UnitLevel("player") or 1
    local minReq, maxReq = self:GetLevelFilterRange()
    local armorType = GearScoringEngine.resolveArmorType(rules, level)
    local dwOK = rules.dualWield and level >= (ns.DUAL_WIELD_LEVEL[class] or 99) or false
    for id, rec in pairs(self.index) do
        if passiveCo and coroutine.running() == passiveCo then GearScoringEngine.maybeYield() end
        if rec and not rec.new and not rec.name and GearScoringEngine.isItemUsableByClass(rec, rules, armorType, dwOK) and self:IsArmorMaterialAllowed(rec)
            and self:IsItemConfirmed(rec) then
            if not hasCached or not hasCached(id) then
                local elVal = rec.estLvl or rec.minLvl
                local known = knownRequirement(id)
                if type(known) == "number" and known > 0 then
                    if known >= minReq and known <= maxReq then requestUncachedItemData(id, 2) end
                elseif (elVal and elVal >= minReq - 8 and elVal <= maxReq + 10) or self:IsBestInSlotCandidate(id) then
                    requestUncachedItemData(id, 2)
                elseif not elVal then
                    requestUncachedItemData(id, 3)
                end
            end
        end
    end
end

function ns:Refresh(userAction)
    local mainOpen = self.frame and self.frame:IsShown()
    if not GearScoringEngine.ranksVisible() then return end
    if userAction then stall = 0; lastPending = -1; self.pendingStalled = false end
    self:EnsureIndex()
    if self.indexState == "idle" or (self.indexState == "running" and not self.indexBaseReady) then
        if mainOpen then self:UpdateUI() end
        return
    end
    if self.indexState == "done" or self.indexBaseReady then
        self.lastError = nil
        local isCallOk, evalResult = xpcall(function() return self:EvaluateAllSlotCandidates() end, function(e)
            return tostring(e) .. "\n" .. (debugstack and debugstack(2, 6, 0) or "")
        end)
        if not isCallOk then
            self.lastError = evalResult
            if self.lastErrorPrinted ~= evalResult then
                self.lastErrorPrinted = evalResult
                GearScoringEngine.printAddonChatMessage(L["|cffff5555계산 중 오류:|r "] .. tostring(evalResult))
            end
            if mainOpen then self:UpdateUI() end
            return
        end
        local pending = evalResult or 0
        if pending > 0 then
            if pending >= lastPending and lastPending >= 0 then stall = stall + 1 else stall = 0 end
            lastPending = pending
            self.pendingStalled = stall >= 8
            self:ScheduleRefresh(stall < 2 and 0.8 or 10)
        else
            lastPending, stall = -1, 0
            self.pendingStalled = false
        end
    end
    if mainOpen then self:UpdateUI() end
end

function ns:ForceRefresh()
    scoreCache = {}
    ns.StatWeights.Reset()
    wipe(statsCache)
    wipe(statsLinks)
    wipe(tooltipStatsByID)
    wipe(allowCache)
    wipe(requested)
    wipe(queueHi)
    wipe(queue)
    wipe(queueLo)
    wipe(queueSearch)
    wipe(queued)
    queueHiHead, queueHead, queueLoHead, searchHead = 1, 1, 1, 1
    wipe(attempts)
    wipe(dead)
    GearScoringEngine.loadMissing()
    if self.indexState == "empty" then self:ResetIndex() end
    self:Refresh(true)
end

local elapsedAcc = 0
local baseNotified = false
workFrame:SetScript("OnUpdate", function(self, dt)

    if not indexCo and not mergeCo and not passiveCo and queueHiHead > #queueHi and queueHead > #queue
        and queueLoHead > #queueLo and searchHead > #queueSearch then
        elapsedAcc = 0
        wipe(queueHi)
        wipe(queue)
        wipe(queueLo)
        wipe(queueSearch)
        queueHiHead, queueHead, queueLoHead, searchHead = 1, 1, 1, 1
        self:Hide()
        return
    end

    local inCombat = InCombatLockdown and InCombatLockdown()
    if (indexCo or mergeCo or passiveCo) and not inCombat then
        local share = _G.BayzUI_Share
        frameBudget = share and share.WorkBudget and share.WorkBudget("gear", false) or 0.90
        budgetStart = debugprofilestop()
    end
    if indexCo and ns.indexState == "running" and not inCombat then
        local isCallOk, errorObj = coroutine.resume(indexCo)
        if not isCallOk then
            ns.indexState = "empty"
            indexCo = nil
            baseNotified = false
            GearScoringEngine.printAddonChatMessage(L["데이터 읽기 오류: "] .. tostring(errorObj))
            ns:Refresh()
        elseif coroutine.status(indexCo) == "dead" then
            indexCo = nil
            baseNotified = false
            ns.indexState = "done"
            if ns.indexState == "done" and ns.FlushPendingLearn then pcall(ns.FlushPendingLearn) end
            if GearScoringEngine.ranksVisible() then
                local okR, errR = pcall(ns.Refresh, ns)
                if not okR then ns.lastError = tostring(errR); GearScoringEngine.printAddonChatMessage(L["|cffff5555화면 갱신 오류:|r "] .. tostring(errR)) end
            elseif ns.indexState == "done" and not mergeCo then
                passiveCo = coroutine.create(function() ns:Prewarm() end)
            end
        else
            if ns.indexBaseReady and not baseNotified then
                baseNotified = true
                if GearScoringEngine.ranksVisible() then
                    pcall(ns.Refresh, ns)
                end
            elseif ns.frame and ns.frame:IsShown() and ns.UpdateProgress then
                ns:UpdateProgress()
            end
        end
    end

    if mergeCo and ns.indexState == "done" and not inCombat and debugprofilestop() - budgetStart < frameBudget
        and not (ns.IsCatalogSearchRunning and ns:IsCatalogSearchRunning()) then
        local isCallOk, errorObj = coroutine.resume(mergeCo)
        if not isCallOk or coroutine.status(mergeCo) == "dead" then
            mergeCo = nil
            GearScoringEngine.finishSharedMerge(isCallOk, errorObj)
        end
    end

    if passiveCo and not inCombat then
        if GearScoringEngine.ranksVisible() or ns.indexState ~= "done" or mergeCo then
            passiveCo = nil
        elseif debugprofilestop() - budgetStart < frameBudget then
            local job = passiveCo
            local ok, err = coroutine.resume(job)
            if not ok then ns.lastPassiveError = tostring(err) end
            if passiveCo == job and (not ok or coroutine.status(job) == "dead") then passiveCo = nil end
        end
    end
    elapsedAcc = elapsedAcc + dt
    local activeLoad = ns.fastLoad or (GearScoringEngine.ranksVisible() and (ns.stats.pending or 0) > 0)
    if inCombat and not activeLoad then elapsedAcc = 0 end
    if elapsedAcc >= (activeLoad and 0.025 or 0.05) then
        elapsedAcc = 0
        local limit = activeLoad and 80 or 40
        local sent = 0
        while sent < limit do
            local id
            id, searchHead = GearScoringEngine.popQueue(queueSearch, searchHead, 1)
            if not id then id, queueHiHead = GearScoringEngine.popQueue(queueHi, queueHiHead, 2) end
            if not id then id, queueHead = GearScoringEngine.popQueue(queue, queueHead, 3) end
            if not id then id, queueLoHead = GearScoringEngine.popQueue(queueLo, queueLoHead, 4) end
            if not id then break end
            if not dead[id] and not (hasCached and hasCached(id)) then
                sent = sent + 1
                requested[id] = GetTime()
                attempts[id] = (attempts[id] or 0) + 1
                if C_Item and C_Item.RequestLoadItemDataByID then
                    C_Item.RequestLoadItemDataByID(id)
                else
                    resolveItemInfoC(id)
                end
            end
        end
    end
end)

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_LEVEL_UP")
eventFrame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
eventFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")

pcall(eventFrame.RegisterEvent, eventFrame, "ITEM_DATA_LOAD_RESULT")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")

pcall(eventFrame.RegisterEvent, eventFrame, "QUEST_TURNED_IN")
pcall(eventFrame.RegisterEvent, eventFrame, "QUEST_DATA_LOAD_RESULT")
pcall(eventFrame.RegisterEvent, eventFrame, "BAG_UPDATE_DELAYED")

local TALENT_EVENTS = { CHARACTER_POINTS_CHANGED = true, PLAYER_TALENT_UPDATE = true, TRAIT_CONFIG_UPDATED = true }
for talentEvent in pairs(TALENT_EVENTS) do pcall(eventFrame.RegisterEvent, eventFrame, talentEvent) end
eventFrame:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON then GearScoringEngine.bootstrapDB() end
    elseif event == "PLAYER_LOGIN" then
        pcall(GearScoringEngine.loadSharedData)
        if ns.UpdateLauncher then pcall(ns.UpdateLauncher, ns) end
        if ns.RegisterOptionsPanel then pcall(ns.RegisterOptionsPanel, ns) end

        C_Timer.After(0.5, function()
            if ns.UpdateLauncher then pcall(ns.UpdateLauncher, ns) end
        end)
    elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
        local rec = ns.index[arg1]
        local wasReq = requested[arg1] ~= nil
        local inPending = ns.pendingRankItems and ns.pendingRankItems[arg1]
        local refreshRank = inPending
            or (arg2 == true and type(rec) == "table" and (dead[arg1] or not rec.name))
        if arg2 == true then
            if wasReq or rec or inPending or statsLinks[arg1] or tooltipStatsByID[arg1] or dead[arg1] then
                requested[arg1], attempts[arg1] = nil, nil
                GearScoringEngine.unmarkMissing(arg1)
                GearScoringEngine.invalidateItemCaches(arg1)
            end
        elseif arg2 == false and wasReq and (attempts[arg1] or 0) >= 3 then
            GearScoringEngine.markMissing(arg1)
        end
        if refreshRank and GearScoringEngine.ranksVisible() then
            ns:ScheduleRefresh(0.25)
        end
        if ns.HandleItemInfoReceived and (wasReq or rec or inPending or (ns.frame and ns.frame:IsShown())) then
            ns.HandleItemInfoReceived(arg1, arg2)
        end
    elseif event == "QUEST_TURNED_IN" then
        ns:ScheduleRefresh(0.8)
    elseif event == "QUEST_DATA_LOAD_RESULT" then
        if ns.frame and ns.frame:IsShown() then ns:ScheduleUIUpdate() end
    elseif event == "PLAYER_LEVEL_UP" then
        C_Timer.After(0.5, function() ns:Refresh(true) end)
    elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "BAG_UPDATE_DELAYED" or TALENT_EVENTS[event] then
        ns:ScheduleRefresh(0.3)
    elseif event == "PLAYER_REGEN_ENABLED" then
        if ns.indexState == "idle" or ns.indexState == "empty" then ns:Refresh(true) end

        if ns.indexState == "done" and GearScoringEngine.hasOpenSourceWindow() then ns:MergeStaleSharedSources() end
    end
end)

SLASH_BAYZUIBESTGEAR1 = "/bzgear"
SLASH_BAYZUIBESTGEAR2 = "/bgf"
SLASH_BAYZUIBESTGEAR3 = "/내템"
SLASH_BAYZUIBESTGEAR4 = "/bestgear"
SlashCmdList["BAYZUIBESTGEAR"] = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local priorityQueue = msg:match("^find%s*(.*)$") or msg:match("^검색%s*(.*)$")
    if priorityQueue then
        if ns.SearchFor then ns:SearchFor(priorityQueue) end
    elseif msg == "config" or msg == "opt" or msg == "options" or msg == "settings" or msg == "설정" then
        if ns.ToggleSettingsWindow then ns:ToggleSettingsWindow() end
    elseif msg == "bis" or msg == "tryon" or msg == "착용" then
        if ns.ToggleBisPreview then ns:ToggleBisPreview() end
    elseif msg == "debug" or msg == "diag" or msg == "진단" then
        if ns.indexState == "done" and ns.frame then ns:Refresh(true) end
        GearScoringEngine.printAddonChatMessage(string.format(L["상태=%s, 모듈=%d, 보스=%d, 장비 아이템=%d(제작 %d, 퀘스트 %d), 후보=%d, 로딩완료=%d, 대기=%d"],
            ns.indexState, ns.indexStats.modules, ns.indexStats.bosses, ns.indexStats.items, ns.indexStats.craft or 0, ns.indexStats.quest or 0,
            ns.stats.candidates, ns.stats.ready, ns.stats.pending))
        GearScoringEngine.printAddonChatMessage(L["아이템 처리 오류 수: "] .. tostring(ns.itemErrors or 0) .. (ns.firstItemError and (L[" / 첫 오류: "] .. ns.firstItemError) or ""))
        if ns.slotError then GearScoringEngine.printAddonChatMessage(L["슬롯 처리 오류: "] .. ns.slotError) end
        if ns.lastError then GearScoringEngine.printAddonChatMessage(L["마지막 오류: "] .. ns.lastError) end
        local dataEntry = ns.GearDB or {}
        local sourceItems, sourceCount = 0, 0
        if type(dataEntry.sources) == "table" then
            for _, sourceData in pairs(dataEntry.sources) do sourceItems = sourceItems + 1; if type(sourceData) == "table" then sourceCount = sourceCount + #sourceData end end
        end
        GearScoringEngine.printAddonChatMessage(L["신규 아이템(출처 불명): "] .. tostring(ns.indexStats.new or 0))
        GearScoringEngine.printAddonChatMessage(L["기본 데이터: 아이템="] .. sourceItems .. L[", 출처="] .. sourceCount .. L[", 버전="] .. tostring(dataEntry.version or "?"))
    elseif msg:match("^why%s+%d+$") or msg:match("^왜%s+%d+$") then
        local id = tonumber(msg:match("%d+"))
        local rec = ns.index and ns.index[id]
        local function platformHelper(resolvedValue) GearScoringEngine.printAddonChatMessage("[why " .. id .. "] " .. resolvedValue) end
        if not rec then platformHelper("not in index (not equippable, or not in data)"); return end
        local _, class = UnitClass("player")
        local rules = ns.CLASS_RULES[class]
        if not rules then platformHelper("no class rules for " .. tostring(class)); return end
        local level = UnitLevel("player")
        local dwVal = rules.dualWield and level >= (ns.DUAL_WIELD_LEVEL[class] or 99) or false
        local minReq, maxReq = ns:GetLevelFilterRange()
        platformHelper(("loc=%s class=%s sub=%s"):format(tostring(rec.loc), tostring(rec.classID), tostring(rec.subID)))
        for _, srVal in ipairs(rec.src) do
            platformHelper(("src kind=%s inst=%s allowed=%s%s"):format(tostring(srVal.kind), tostring(srVal.inst), tostring(GearScoringEngine.resolveSrcAllowed(srVal)),
                srVal.qid and (" qid=" .. srVal.qid .. " done=" .. tostring(GearScoringEngine.resolveQuestDone(srVal.qid))) or ""))
        end
        platformHelper("sourceAllowed=" .. tostring(ns:IsItemSourceAllowed(rec, id)) .. " usable=" .. tostring(GearScoringEngine.isItemUsableByClass(rec, rules, GearScoringEngine.resolveArmorType(rules, level), dwVal)))
        local name, _, quality, ilvl, req = resolveItemInfoC(id)
        platformHelper(("name=%s quality=%s ilvl=%s req=%s inRange=%s range=%d-%d"):format(tostring(name), tostring(quality), tostring(ilvl), tostring(req), tostring(name and GearScoringEngine.inRange(req, minReq, maxReq, ilvl, ns:IsBestInSlotCandidate(id))), minReq, maxReq))
        do
            local _, link = resolveItemInfoC(id)
            local stateEntry = link and GearScoringEngine.resolveStats(link)
            if type(stateEntry) == "table" then
                local parts = {}
                for entryKey, entryValue in pairs(stateEntry) do parts[#parts + 1] = entryKey:gsub("^ITEM_MOD_", ""):gsub("_SHORT$", "") .. "=" .. tostring(entryValue) end
                table.sort(parts)
                platformHelper("stats: " .. (#parts > 0 and table.concat(parts, ", ") or "(none)"))
                local whyGroup = locToGroups[rec.loc] and locToGroups[rec.loc][1]
                for siVal, spawnCoord in ipairs(ns:GetSpecList()) do
                    local whyScore = GearScoringEngine.evaluateItemRoleScore(link, ilvl, ns.StatWeights.For(siVal, spawnCoord, whyGroup))
                    platformHelper(("score[%s]=%.1f bis=%d"):format(spawnCoord.nameKo or spawnCoord.name, whyScore, ns:GetBestInSlotRank(siVal, id)))
                end
            else
                platformHelper("stats: not available (" .. tostring(link and "no stats" or "not loaded") .. ")")
            end
        end
        do
            local tsVal = ns.TooltipStats(id)
            if tsVal then
                local parts = {}
                for entryKey, entryValue in pairs(tsVal) do parts[#parts + 1] = entryKey:gsub("^ITEM_MOD_", ""):gsub("_SHORT$", "") .. "=" .. entryValue end
                table.sort(parts)
                platformHelper("tooltip stats: " .. (#parts > 0 and table.concat(parts, ", ") or "(none read)"))
            else
                platformHelper("tooltip stats: tooltip not readable")
            end
        end
        platformHelper("qualityAllowed=" .. tostring(quality and savedDB.qual[quality]) .. " junkName=" .. tostring(name and GearScoringEngine.hasJunkName(name) and true or false))
        platformHelper(("abilityRelic=%s useLine=%s itemSpell=%s"):format(tostring(GearScoringEngine.hasAbilityRelic(id, rec)), tostring(GearScoringEngine.containsUseLine(id)), tostring(resolveItemSpellC and select(1, resolveItemSpellC(id)))))
    elseif msg == "reset" or msg == "초기화" then
        savedDB.point = nil
        if ns.frame then ns.frame:ClearAllPoints() ns.frame:SetPoint("CENTER") end
        ns:ResetLauncher()
        if ns.ResetExtraWindowPositions then ns:ResetExtraWindowPositions() end
        GearScoringEngine.printAddonChatMessage(L["창 위치를 초기화했습니다."])
    elseif msg:match("^%d+%s*[~%-%s]%s*%d+$") then
        local alphaVal, buttonWidget = msg:match("^(%d+)%s*[~%-%s]%s*(%d+)$")
        local lo, hi = ns:SetLevelFilterRange(alphaVal, buttonWidget)
        GearScoringEngine.printAddonChatMessage(string.format(L["요구 레벨 범위: %d ~ %d"], lo, hi))
        if ns.frame and ns.frame:IsShown() then ns:ForceRefresh() else ns:ToggleMainGearWindow() end
    elseif msg == "craft" or msg == "crafting" or msg == "제작" then
        savedDB.crafting = not savedDB.crafting
        GearScoringEngine.printAddonChatMessage(L["제작템 포함: "] .. (savedDB.crafting and L["켜짐"] or L["꺼짐"]))
        ns:Refresh(true)
    elseif msg == "quest" or msg == "quests" or msg == "퀘스트" then
        savedDB.quests = not savedDB.quests
        GearScoringEngine.printAddonChatMessage(L["퀘스트 보상 포함: "] .. (savedDB.quests and L["켜짐"] or L["꺼짐"]))
        ns:Refresh(true)
    elseif msg:match("^확률%s*[%d%.]+$") or msg:match("^chance%s*[%d%.]+$") then
        savedDB.minChance = tonumber(msg:match("([%d%.]+)$")) or 1
        GearScoringEngine.printAddonChatMessage(string.format(L["최소 드랍률: %.1f%%"], savedDB.minChance))
        ns:Refresh(true)
    elseif msg:match("^등급") or msg:match("^quality") then
        local want = { ["하"] = 0, ["일"] = 1, ["녹"] = 2, ["청"] = 3, ["보"] = 4, ["주"] = 5 }
        local any = false
        savedDB.qual = {}
        for chVal, priorityQueue in pairs(want) do if msg:find(chVal, 1, true) then savedDB.qual[priorityQueue] = true; any = true end end
        for word, priorityQueue in pairs({ gray = 0, grey = 0, white = 1, green = 2, blue = 3, rare = 3, epic = 4, purple = 4, legendary = 5, orange = 5 }) do
            if msg:find(word, 1, true) then savedDB.qual[priorityQueue] = true; any = true end
        end
        if not any then savedDB.qual = { [2] = true, [3] = true, [4] = true } end
        GearScoringEngine.printAddonChatMessage(L["등급 필터를 바꿨습니다. 예: /bzgear 등급 녹청"])
        ns:Refresh(true)
    elseif msg == "슬롯" or msg == "slot" then
        if not ns.funnel then GearScoringEngine.printAddonChatMessage(L["먼저 창을 열어 검색하세요."]) else
            for _, greenVal in ipairs(ns.GROUPS) do
                local windowFrame = ns.funnel[greenVal.key]
                if windowFrame then GearScoringEngine.printAddonChatMessage(string.format(L["%s: 후보 %d개, 착용 점수 %.1f, 최고 후보 점수 %.1f (id %s)"], tostring(greenVal.name or greenVal.key), windowFrame.cand, windowFrame.base, windowFrame.top, tostring(windowFrame.topId))) end
            end
        end
    elseif msg == "월드드랍" or msg == "경매장" or msg == "auction" or msg == "worlddrop" then
        savedDB.auction = not savedDB.auction
        GearScoringEngine.printAddonChatMessage(L["월드 드랍(저확률 잡몹 드랍) 포함: "] .. (savedDB.auction and L["켜짐"] or L["꺼짐"]))
        ns:Refresh(true)
    elseif msg:match("^lang") or msg:match("^언어") then
        local alphaVal = msg:match("^%S+%s+(%S+)")
        if not alphaVal then
            GearScoringEngine.printAddonChatMessage("/bzgear lang auto | ko | en | de | fr | es | ru | cn | tw")
            return
        end
        if alphaVal == "auto" or alphaVal == "자동" then
            savedDB.lang = nil
        else
            local normalizeFullwidthCodepoint = ns.NormalizeLang and ns.NormalizeLang(alphaVal)
            if not normalizeFullwidthCodepoint then
                GearScoringEngine.printAddonChatMessage("/bzgear lang auto | ko | en | de | fr | es | ru | cn | tw")
                return
            end
            savedDB.lang = normalizeFullwidthCodepoint
        end
        ns.SetLang(savedDB.lang)
        if ns.RelabelData then ns.RelabelData() end
        if ns.RebuildMainGearWindow then ns:RebuildMainGearWindow() end
        GearScoringEngine.printAddonChatMessage("Language: " .. (savedDB.lang or "auto") .. " (" .. (ns.GetActiveLocale and ns.GetActiveLocale() or "enUS") .. ")")
    elseif msg == "tip" or msg == "툴팁" then
        if ns.PrintTooltipDiagnostics then ns:PrintTooltipDiagnostics() end
    elseif msg == "export" or msg == "내보내기" then
        if ns.ShowLearnedExport then ns:ShowLearnedExport() end
    elseif msg == "learned" or msg == "기록" then
        GearScoringEngine.printAddonChatMessage(string.format(L["게임에서 직접 기록한 획득처: 아이템 %d개"], ns.LearnedCount and ns:LearnedCount() or 0))
    elseif msg == "icon" or msg == "아이콘" then
        savedDB.iconShown = not savedDB.iconShown
        ns:UpdateLauncher()
        GearScoringEngine.printAddonChatMessage(L["화면 아이콘: "] .. (savedDB.iconShown and L["켜짐"] or L["꺼짐"]))
    elseif msg == "new" or msg == "신규" then
        savedDB.unknownItems = not savedDB.unknownItems
        GearScoringEngine.printAddonChatMessage(L["신규 아이템(출처 불명) 포함: "] .. (savedDB.unknownItems and L["켜짐"] or L["꺼짐"]))
        ns:RefreshGearFilters()
    elseif msg == "rescan" or msg == "재검색" then
        savedDB.scan = {}
        wipe(observedLevels)

        savedDB.missing = nil
        wipe(dead)
        GearScoringEngine.loadMissing()
        GearScoringEngine.printAddonChatMessage(L["신규 아이템을 처음부터 다시 검색합니다."])
        ns:ResetIndex()
        ns:Refresh(true)
    elseif msg == "help" or msg == "?" or msg == "도움말" then
        for _, line in ipairs({
            L["/bzgear : 추천 장비 창 열기/닫기"], L["/bzgear bis : BiS 착용 보기"], L["/bzgear config : 설정창"], L["/bzgear find 이름 : 전체 아이템 검색 창"],
            L["/bzgear 20-35 : 요구 레벨 범위 지정"], L["/bzgear icon : 아이콘 숨기기 / 보이기"], L["/bzgear reset : 창·아이콘 위치 초기화"],
            L["/bzgear diag : 상태 진단"],
        }) do GearScoringEngine.printAddonChatMessage(line) end
    elseif msg == "donate" or msg == "후원" then
        ns:ShowDonate()
    elseif msg == "all" or msg == "전체" then
        GearScoringEngine.printAddonChatMessage(L["기본 데이터 범위는 추출 옵션으로 결정됩니다."])
    else
        ns:ToggleMainGearWindow()
    end
end

function ns:OpenInMapFinder(id, rec, link)
    local fn = _G.SlashCmdList and _G.SlashCmdList.BAYZUIMAPFINDER
    if type(fn) ~= "function" then
        local loader = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        if loader then
            pcall(loader, "BayzUI-MapFinder")
            pcall(loader, "BayzUI_MapFinder")
        end
        fn = _G.SlashCmdList and _G.SlashCmdList.BAYZUIMAPFINDER
    end
    if type(fn) ~= "function" then return false end
    local query
    local itemName = (id and resolveItemInfoC and resolveItemInfoC(id)) or (type(link) == "string" and link:match("%[(.-)%]"))
    rec = rec or (id and self.index and self.index[id])
    local stateFlag = rec and self:PrimarySource(rec)
    if stateFlag then
        if stateFlag.kind == "quest" and type(stateFlag.inst) == "string" and stateFlag.inst ~= "" then
            query = "Q " .. stateFlag.inst
        elseif stateFlag.kind == "vendor" and type(stateFlag.boss) == "string" and stateFlag.boss ~= "" then
            local cleanBoss = stateFlag.boss:gsub("%s+외%s+%d+.*$", "")
            query = "N " .. cleanBoss
        elseif stateFlag.kind == "drop" and type(stateFlag.boss) == "string" and stateFlag.boss ~= "" and stateFlag.boss ~= "?" then
            local cleanBoss = stateFlag.boss:gsub("%s+외%s+%d+.*$", "")
            query = cleanBoss
        end
    end
    if not query and type(itemName) == "string" and itemName ~= "" then
        query = "I " .. itemName
    end
    if query and query ~= "" then
        pcall(fn, query)
        return true
    end
    return false
end

ns.DONATE_URL = "https://buymeacoffee.com/qqhrqqhr2"
local gearDonateFrame
function ns:ShowDonate()
    if not gearDonateFrame then
        local windowFrame = CreateFrame("Frame", "BayzUIBestGearDonate", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        windowFrame:SetSize(380, 132)
        windowFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
        ns.UIKit:ElevateModal(windowFrame, 260)
        windowFrame:EnableMouse(true)
        windowFrame:SetMovable(true)
        windowFrame:RegisterForDrag("LeftButton")
        windowFrame:SetScript("OnDragStart", windowFrame.StartMoving)
        windowFrame:SetScript("OnDragStop", windowFrame.StopMovingOrSizing)
        if windowFrame.SetBackdrop then
            ns.UIKit:ApplyBackdrop(windowFrame, 1, 1)
            windowFrame:SetBackdropColor(0.071, 0.094, 0.122, 0.97)
            windowFrame:SetBackdropBorderColor(0.945, 0.741, 0.341, 1.00)
            if ns.Skin then ns.Skin.Window(windowFrame) end
        end

        local titleStr = windowFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        titleStr:SetPoint("TOP", windowFrame, "TOP", 0, -12)
        titleStr:SetTextColor(0.945, 0.741, 0.341)
        titleStr:SetText("BayzUI - Best Gear · " .. (L["후원"] or "Donate"))
        windowFrame.title = titleStr

        local desc = windowFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        desc:SetPoint("TOP", titleStr, "BOTTOM", 0, -8)
        desc:SetWidth(344)
        windowFrame.desc = desc

        local inputBox = CreateFrame("EditBox", nil, windowFrame, BackdropTemplateMixin and "BackdropTemplate" or nil)
        inputBox:SetSize(340, 24)
        inputBox:SetFrameLevel(windowFrame:GetFrameLevel() + 5)
        inputBox:SetPoint("BOTTOM", windowFrame, "BOTTOM", 0, 16)
        inputBox:SetFontObject(ChatFontNormal)
        inputBox:SetTextInsets(6, 6, 0, 0)
        inputBox:SetAutoFocus(false)
        if inputBox.SetBackdrop then
            ns.UIKit:ApplyBackdrop(inputBox, 1, 1)
            inputBox:SetBackdropColor(0.047, 0.067, 0.086, 0.96)
            inputBox:SetBackdropBorderColor(0.204, 0.298, 0.357, 1.00)
            if ns.Skin then ns.Skin.Input(inputBox) end
        end
        inputBox:SetText(ns.DONATE_URL)
        inputBox:SetScript("OnEditFocusGained", function(self)
            if self.SetBackdropBorderColor then
                self:SetBackdropBorderColor(0.945, 0.741, 0.341, 1.00)
            end
        end)
        inputBox:SetScript("OnEditFocusLost", function(self)
            if self.SetBackdropBorderColor then
                self:SetBackdropBorderColor(0.204, 0.298, 0.357, 1.00)
            end
        end)
        inputBox:SetScript("OnTextChanged", function(self, userInput)
            if userInput then
                self:SetText(ns.DONATE_URL)
                self:HighlightText()
            end
        end)
        inputBox:SetScript("OnEscapePressed", function() windowFrame:Hide() end)
        inputBox:SetScript("OnEnterPressed", function() windowFrame:Hide() end)
        inputBox:SetScript("OnMouseUp", function(self) self:HighlightText() end)
        windowFrame.eb = inputBox

        local close = CreateFrame("Button", nil, windowFrame, BackdropTemplateMixin and "BackdropTemplate" or nil)
        close:SetSize(22, 22)
        close:SetFrameLevel(windowFrame:GetFrameLevel() + 5)
        close:SetPoint("TOPRIGHT", windowFrame, "TOPRIGHT", -6, -6)
        if close.SetBackdrop then
            ns.UIKit:ApplyBackdrop(close)
            close:SetBackdropColor(0.114, 0.157, 0.192, 0.96)
            close:SetBackdropBorderColor(0.204, 0.298, 0.357, 1.00)
            if ns.Skin then ns.Skin.Button(close, "red") end
        end
        local dismissTxt = close:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        dismissTxt:SetPoint("CENTER", 0, 0)
        dismissTxt:SetText("X")
        dismissTxt:SetTextColor(0.655, 0.725, 0.773, 1.00)
        close:SetScript("OnEnter", function(self)
            if self.SetBackdropBorderColor then self:SetBackdropBorderColor(0.906, 0.486, 0.439, 1.00) end
            dismissTxt:SetTextColor(0.906, 0.486, 0.439, 1.00)
        end)
        close:SetScript("OnLeave", function(self)
            if self.SetBackdropBorderColor then self:SetBackdropBorderColor(0.204, 0.298, 0.357, 1.00) end
            dismissTxt:SetTextColor(0.655, 0.725, 0.773, 1.00)
        end)
        close:SetScript("OnClick", function() windowFrame:Hide() end)
        if UISpecialFrames then tinsert(UISpecialFrames, "BayzUIBestGearDonate") end
        gearDonateFrame = windowFrame
    end
    gearDonateFrame.title:SetText("BayzUI - Best Gear · " .. (L["후원"] or "Donate"))
    gearDonateFrame.desc:SetText(L["도움이 되셨다면 커피 한 잔으로 응원해 주세요! (Ctrl+C로 복사)"])
    ns.UIKit:ElevateModal(gearDonateFrame, 260)
    gearDonateFrame:Show()
    if gearDonateFrame.Raise then gearDonateFrame:Raise() end
    gearDonateFrame.eb:SetText(ns.DONATE_URL)
    gearDonateFrame.eb:SetFocus()
    gearDonateFrame.eb:HighlightText()
end

GearScoringEngine.GetActiveClassToken = ns.GetActiveClassToken
GearScoringEngine.GetActiveClassDisplayName = ns.GetActiveClassDisplayName
GearScoringEngine.GetBestInSlotRank = ns.GetBestInSlotRank
GearScoringEngine.GetCharacterProfileKey = ns.GetCharacterProfileKey
GearScoringEngine.ResetLevelFilterRange = ns.ResetLevelFilterRange
GearScoringEngine.EvaluateAllSlotCandidates = ns.EvaluateAllSlotCandidates
GearScoringEngine.FormatDetailedDropSource = ns.FormatDetailedDropSource
GearScoringEngine.FormatPrimaryDropSource = ns.FormatPrimaryDropSource
GearScoringEngine.GetLevelFilterRange = ns.GetLevelFilterRange
GearScoringEngine.IsBestInSlotCandidate = ns.IsBestInSlotCandidate
GearScoringEngine.GetLocalizedBossName = ns.GetLocalizedBossName
GearScoringEngine.SetLevelFilterRange = ns.SetLevelFilterRange
GearScoringEngine.FormatCompactDropSource = ns.FormatCompactDropSource
GearScoringEngine.IsItemSourceAllowed = ns.IsItemSourceAllowed
GearScoringEngine.BuildFullSourceDescription = ns.BuildFullSourceDescription
GearScoringEngine.IsDropSourceCategoryAllowed = ns.IsDropSourceCategoryAllowed
GearScoringEngine.FormatStatComparisonDelta = ns.FormatStatComparisonDelta
GearScoringEngine.IsItemUsableByActiveClass = ns.IsItemUsableByActiveClass
