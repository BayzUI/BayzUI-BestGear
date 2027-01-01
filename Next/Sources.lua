local ADDON, ns = ...

local type, pairs, tonumber, tostring, pcall = type, pairs, tonumber, tostring, pcall
local floor, sort, concat = math.floor, table.sort, table.concat
local find, sub, gsub, match, format, char = string.find, string.sub, string.gsub, string.match, string.format, string.char

local Core = ns.Core
local Rules = ns.Rules

local Sources = {}
ns.Sources = Sources
local Text = {}
Sources.Text = Text

Sources.cacheLimit = 512

local OWNER = "BayzUI-BestGear"
local JOB, JOB_SHARED = "sources", "sources-shared"
local SLOW = { combat = "slow" }
local SHARED_GAP = 60
local RECIPE = "도안 필요"
local RECORD_KINDS = { "drops", "vendors", "quests", "craft" }
local RECORD_KIND = { drops = true, vendors = true, quests = true, craft = true }
local EXTRA_TABLES = { "CraftData", "ForeverExtra", "DungeonData", "WorldData", "ItemSources" }
local ONLY_NEW_KINDS = { WorldData = true, ItemSources = true }

local LOWER = {}
for code = 65, 90 do LOWER[char(code)] = char(code + 32) end
local function lowerLatin(text)
    return (gsub(text, "[A-Z]", LOWER))
end

local function hasBit(mask, bit)
    if type(mask) ~= "number" or mask == 0 or not bit then return true end
    return floor(mask / bit) % 2 == 1
end

local function viewClass()
    return ns.viewClass or ns.player.class
end

local function classBit()
    local number = Rules.classNumber[viewClass()]
    return number and 2 ^ (number - 1) or nil
end

local function raceBit()
    local race = ns.player.raceID
    return race and 2 ^ (race - 1) or nil
end

local function playerSide()
    local faction = ns.player.faction
    return type(faction) == "string" and lowerLatin(faction) or ""
end

local function sideOK(entry, side)
    return not entry.side or entry.side == "both" or entry.side == side
end

local function shareLib()
    local share = rawget(_G, "BayzUI_Share")
    if type(share) == "table" then return share end
    return nil
end

local CITY_SIDE = {
    ["Stormwind City"] = "alliance", ["Ironforge"] = "alliance", ["Darnassus"] = "alliance",
    ["Orgrimmar"] = "horde", ["Thunder Bluff"] = "horde", ["Undercity"] = "horde",
}

local CITY_AREA = { [1519] = "alliance", [1537] = "alliance", [1657] = "alliance",
    [1637] = "horde", [1638] = "horde", [1497] = "horde" }
local cityNames

local function citySide(zone)
    if type(zone) ~= "string" or zone == "" then return nil end
    local side = CITY_SIDE[zone]
    if side then return side end
    if not cityNames then
        cityNames = {}
        local maps = C_Map
        if type(maps) == "table" and type(maps.GetAreaInfo) == "function" then
            for area, of in pairs(CITY_AREA) do
                local ok, name = pcall(maps.GetAreaInfo, area)
                name = ok and Core.Str(name) or nil
                if name and name ~= "" then cityNames[name] = of end
            end
        end
    end
    return cityNames[zone]
end

local function otherSideShop(zone, npc, side)
    if side ~= "alliance" and side ~= "horde" then return false end
    local city = citySide(zone)
    if city then return city ~= side end
    local share = shareLib()
    if share and type(npc) == "number" and type(share.IsOtherSide) == "function" then
        local ok, other = pcall(share.IsOtherSide, npc)
        return ok and other == true
    end
    return false
end

local function seedOf(share, kind)
    if type(share.Seed) ~= "function" then return nil end
    local ok, seed = pcall(share.Seed, kind)
    if ok and type(seed) == "table" then return seed end
    return nil
end

local function isGear(id)
    local catalog = ns.Catalog
    if catalog then
        if catalog.Facts(id) ~= nil or catalog.Has(id) then return true end
    end
    local api = C_Item
    local instant = api and api.GetItemInfoInstant
    if type(instant) ~= "function" then return false end
    local ok, _, _, _, loc = pcall(instant, id)
    loc = ok and Core.Str(loc) or nil
    return loc ~= nil and Rules.equipLocs[loc] == true
end
Sources.IsGear = isGear

local function owned(id)
    local api = C_Item
    local count = api and api.GetItemCount
    if type(count) ~= "function" then return false end
    local ok, have = pcall(count, id, false)
    have = ok and Core.Num(have) or nil
    return have ~= nil and have > 0
end
Sources.Owned = owned

local function questInfo(quest)
    local t = ns.ItemSources
    t = t and t.questInfo
    return type(t) == "table" and t[quest] or nil
end

local function questRecord(quest)
    local quests = ns.QUESTS
    return quest and type(quests) == "table" and quests[quest] or nil
end

function Sources.QuestMinLevel(quest, fallback)
    local info = questInfo(quest)
    if info and type(info.minLevel) == "number" then return info.minLevel end
    local q = questRecord(quest)
    return (q and tonumber(q[3])) or tonumber(fallback) or 0
end
local questMinLevel = Sources.QuestMinLevel

local cache, slots, cursor, cached, ringSize = {}, {}, 0, 0, nil
local estimates, estimateCount = {}, 0
local zoneCache, zoneCount = {}, 0

local function keep(id, rows)
    local limit = floor(tonumber(Sources.cacheLimit) or 0)
    if limit ~= ringSize then

        cache, slots, cursor, cached, ringSize = {}, {}, 0, 0, limit
    end
    if limit < 1 then return end
    if cache[id] == nil then cached = cached + 1 end
    cache[id] = rows
    cursor = cursor % limit + 1
    local old = slots[cursor]
    if old ~= nil and old ~= id and cache[old] ~= nil then
        cache[old] = nil
        cached = cached - 1
    end
    slots[cursor] = id
end

function Sources.Forget(id)
    if id ~= nil then
        if cache[id] ~= nil then
            cache[id] = nil
            cached = cached - 1
        end
        estimates, estimateCount = {}, 0
        return
    end
    cache, slots, cursor, cached = {}, {}, 0, 0
    estimates, estimateCount = {}, 0
    zoneCache, zoneCount = {}, 0
end

local tellAll = false
local function tellSoon(text)
    if not text then tellAll = true end
    Core.Defer("sources-tell", function()
        local all = tellAll
        tellAll = false
        if all then Core.Tell("sources") else Core.Tell("sources", nil, "text") end
    end)
end

local hooked
local verdictOf, reasonOf, gateOfItem, verdictCount, verdictStamp = {}, {}, {}, 0, nil
local VERDICT_CAP = 2000

local function forgetVerdicts()
    verdictOf, reasonOf, gateOfItem, verdictCount = {}, {}, {}, 0
end

local itemVerdict

local function onDataChange(key, detail)
    if key ~= "verdict" then return end
    local D = hooked
    if D and type(detail) == "table" and type(detail.item) == "table" then
        for id in pairs(detail.item) do
            if type(id) == "number" then
                local word, reason, gate = verdictOf[id], reasonOf[id], gateOfItem[id]
                if word ~= nil then
                    verdictOf[id], reasonOf[id], gateOfItem[id] = nil, nil, nil
                    verdictCount = verdictCount - 1
                else
                    word = "hold"
                end
                local now, why, key2 = itemVerdict(D, id)
                now = now or false
                if now ~= word or (now == "excluded" and (why ~= reason or key2 ~= gate)) then
                    Sources.Forget(id)
                    Core.Tell("sources", id)
                end
            end
        end
        return
    end
    forgetVerdicts()
    Sources.Forget()
    tellSoon()
end

local function dataAddon()
    local D = rawget(_G, "BayzUI_Data")
    if type(D) ~= "table" or type(D.Verdict) ~= "function" or type(D.GateOf) ~= "function"
        or type(D.IsGateOpen) ~= "function" then
        return nil
    end
    if hooked ~= D then
        hooked = D
        if type(D.OnChange) == "function" then pcall(D.OnChange, OWNER, onDataChange) end
    end
    return D
end

function itemVerdict(D, id)
    local stamp = floor(Core.ServerTime() / 60)
    if stamp ~= verdictStamp or verdictCount >= VERDICT_CAP then
        forgetVerdicts()
        verdictStamp = stamp
    end
    local verdict = verdictOf[id]
    if verdict == nil then
        local ok, word, reason, gate = pcall(D.Verdict, "item", id)
        verdict = ok and type(word) == "string" and word or false
        verdictOf[id], reasonOf[id], gateOfItem[id] = verdict, ok and reason or nil, ok and gate or nil
        verdictCount = verdictCount + 1
    end
    return verdict or nil, reasonOf[id], gateOfItem[id]
end

function Sources.Verdict(id)
    local D = dataAddon()
    if not D or type(id) ~= "number" then return nil end
    return itemVerdict(D, id)
end

local function dataGate(D, row)
    local gate
    if row.map ~= nil then gate = D.GateOf("map", row.map) end
    if not gate and type(row.inst) == "string" and row.inst ~= "" then gate = D.GateOf("place", row.inst) end
    if not gate and type(row.qid) == "number" then gate = D.GateOf("quest", row.qid) end
    if not gate and type(row.creature) == "number" then gate = D.GateOf("npc", row.creature) end
    return gate
end

local function ownGate(key)
    local open, reason, opens = Rules.GateOpen(key, Core.ServerTime())
    if open then return true, nil, key end
    return false, reason or "closed", key, opens
end

function Sources.Open(row, itemID)
    if type(row) ~= "table" then return false, "closed" end
    local own = row.contentGate
    local D = dataAddon()
    if not D then
        if own then return ownGate(own) end
        return true
    end
    itemID = itemID or row.item

    if type(itemID) == "number" and not (row.learned or row.shared) then
        local verdict, reason, gate = itemVerdict(D, itemID)
        if verdict == "excluded" then return false, reason or "closed", gate end
    end
    local ok, gate = pcall(dataGate, D, row)
    if ok and gate then
        local asked, open, reason = pcall(D.IsGateOpen, gate)
        if asked then
            if open then return true, nil, gate end
            return false, reason or "closed", gate
        end
        ok = false
    end
    if not own then return true end

    if ok and Rules.gates[own] and Rules.gates[own].instance then return true end
    return ownGate(own)
end
local isOpen = Sources.Open

local PLACE_EN = {
    ["검은바위 첨탑"] = "Blackrock Spire", ["가라앉은 사원"] = "Sunken Temple", ["마라우돈"] = "Maraudon",
    ["검은바위 나락"] = "Blackrock Depths", ["혈투의 전장"] = "Dire Maul", ["스트라솔름"] = "Stratholme",
    ["스칼로맨스"] = "Scholomance", ["줄파락"] = "Zul'Farrak", ["안퀴라즈 폐허"] = "Ruins of Ahn'Qiraj",
    ["줄구룹"] = "Zul'Gurub", ["화산 심장부"] = "Molten Core", ["검은날개 둥지"] = "Blackwing Lair",
    ["안퀴라즈 사원"] = "Temple of Ahn'Qiraj", ["낙스라마스"] = "Naxxramas", ["월드 보스"] = "World Boss",
    ["붉은십자군 수도원"] = "Scarlet Monastery", ["울다만"] = "Uldaman", ["놈리건"] = "Gnomeregan",
    ["가시덩굴 구릉"] = "Razorfen Downs", ["가시덩굴 우리"] = "Razorfen Kraul",
    ["스톰윈드 지하감옥"] = "The Stockade", ["검은심연의 나락"] = "Blackfathom Deeps",
    ["그림자송곳니 성채"] = "Shadowfang Keep", ["죽음의 폐광"] = "The Deadmines",
    ["통곡의 동굴"] = "Wailing Caverns", ["성난불길 협곡"] = "Ragefire Chasm",
    ["하이잘 정상"] = "Hyjal Summit", ["오닉시아의 둥지"] = "Onyxia's Lair", ["지하 심굴"] = "The Barrow Deeps",
    ["대장기술"] = "Blacksmithing", ["재봉술"] = "Tailoring", ["가죽세공"] = "Leatherworking",
    ["기계공학"] = "Engineering", ["마법부여"] = "Enchanting", ["연금술"] = "Alchemy", ["요리"] = "Cooking",
    ["채광"] = "Mining", ["응급치료"] = "First Aid", ["제작"] = "Crafting",
}

local dungeonNames
local function isDungeonName(name)
    if not dungeonNames then
        dungeonNames = {}
        local maps = ns.GearDB and ns.GearDB.maps
        if type(maps) == "table" then
            for map, place in pairs(maps) do
                local known = Rules.dungeonMaps[map] and type(place) == "table" and place.name
                if type(known) == "string" then
                    dungeonNames[lowerLatin(known)] = true
                    local english = PLACE_EN[known]
                    if english then dungeonNames[lowerLatin(english)] = true end
                end
            end
        end
    end
    return dungeonNames[lowerLatin(name)] == true
end

function Sources.InstanceType(row)
    local gate = row.contentGate
    local rule = gate and Rules.gates[gate]
    if rule and rule.instance then return rule.instance end
    if row.instanceType then return row.instanceType end
    if Rules.dungeonMaps[row.map] then return "party" end
    if row.map or row.kind == "quest" or type(row.inst) ~= "string" then return nil end

    if isDungeonName(row.inst) then return "party" end
    return nil
end

function Sources.Visible(row)
    if not isOpen(row) or row.otherSide then return false end
    local db = ns.db
    if not db then return true end
    if row.kind == "vendor" then
        if db.currencyOffers == false and (row.extendedCost or row.cost or row.contentGate == "darkmoon") then
            return false
        end
        if db.reputationOffers == false and Rules.reputationItems[row.item] then return false end
    end
    if db.dungeonSources == false or db.raidSources == false then
        local kind = Sources.InstanceType(row)
        if kind == "party" and db.dungeonSources == false then return false end
        if kind == "raid" and db.raidSources == false then return false end
    end
    return true
end

function Sources.Allowed(row)
    if not Sources.Visible(row) then return false end
    local db = ns.db
    if not db then return true end
    local kind = row.kind
    if kind == "craft" then return db.crafting and true or false end
    if kind == "unknown" then return (db.unknownItems and not db.sourcedOnly) and true or false end
    if row.worldDrop then return (db.auction and not db.sourcedOnly) and true or false end
    local rare = type(row.chance) == "number" and row.chance < (tonumber(db.minChance) or 0)
    if db.sourcedOnly and rare then return false end
    if kind == "quest" then return db.quests and true or false end
    if rare then return db.auction and true or false end
    return true
end
local isAllowed = Sources.Allowed

local ready, failed = false, false
local questsOf = {}
local sharedQuests = {}
local placeOfCreature = {}

local SHARED_GEAR_MAPS = {
    [33] = { name = "그림자송곳니 성채" }, [34] = { name = "스톰윈드 지하감옥" },
    [36] = { name = "죽음의 폐광" }, [43] = { name = "통곡의 동굴" },
    [47] = { name = "가시덩굴 우리" }, [48] = { name = "검은심연의 나락" },
    [70] = { name = "울다만" }, [90] = { name = "놈리건" },
    [109] = { name = "가라앉은 사원" }, [129] = { name = "가시덩굴 구릉" },
    [189] = { name = "붉은십자군 수도원" }, [209] = { name = "줄파락" },
    [229] = { name = "검은바위 첨탑" }, [230] = { name = "검은바위 나락" },
    [249] = { name = "오닉시아의 둥지" }, [289] = { name = "스칼로맨스" },
    [309] = { name = "줄구룹" }, [329] = { name = "스트라솔름" },
    [349] = { name = "마라우돈" }, [389] = { name = "성난불길 협곡" },
    [409] = { name = "화산 심장부" }, [429] = { name = "혈투의 전장" },
    [469] = { name = "검은날개 둥지" }, [509] = { name = "안퀴라즈 폐허" },
    [531] = { name = "안퀴라즈 사원" }, [533] = { name = "낙스라마스" },
    [2959] = { name = "달라란" }, [2970] = { name = "가라앉은 도시" },
    [2974] = { name = "검은아귀 요새" }, [2981] = { name = "하이잘 정상" },
    [2994] = { name = "알카즈 감옥" }, [2998] = { name = "발굴 현장: 저습지" },
    [2999] = { name = "로데론의 폐허" }, [3001] = { name = "구체자의 정원" },
    [3039] = { name = "크롤도크 보루" }, [3052] = { name = "지하 심굴" },
    [3065] = { name = "영주의 전당" },
}
local sharedGearMounted, sharedGearPending = false, false
local englishOf

local function mountSharedGear(m)
    if sharedGearMounted then return true end
    if type(m) ~= "table" or type(m.gearDrops) ~= "table" then return false end
    ns.GearDB = {
        version = m.gearVersion,
        sources = m.gearDrops,
        crafting = m.gearCrafting,
        known = m.gearKnown,
        maps = SHARED_GEAR_MAPS,
    }
    ns.CraftData = { craft = m.craft, info = m.craftInfo, names = m.craftNames }
    ns.ForeverExtra = {
        version = m.foreverVersion,
        drops = m.foreverDrops,
        quests = m.foreverQuests,
        vendors = m.foreverVendors,
        craft = m.foreverCraft,
    }
    ns.DungeonData = { drops = m.bossDrops, quests = m.dungeonQuests }
    ns.WorldData = { drops = m.worldDrops, vendors = m.worldVendors, quests = m.worldQuests }
    ns.ItemSources = m.guide
    ns.NamesKO = m.namesKO
    ns.QUESTS = m.questRewards
    sharedGearMounted, sharedGearPending = true, false
    dungeonNames, englishOf = nil, nil
    return true
end

local function ensureSharedGear()
    if not ns._sharedGearData or sharedGearMounted then return true end
    local D = rawget(_G, "BayzUI_Data")
    if type(D) ~= "table" or D.formatVersion ~= 2 or type(D.Load) ~= "function" then
        ns._sharedGearData = nil
        return true
    end
    local m = type(D.Peek) == "function" and D.Peek("Gear") or nil
    if m and mountSharedGear(m) then return true end
    if sharedGearPending then return false end
    sharedGearPending = true
    local sync = true
    local ok = pcall(D.Load, "Gear", function(_, loaded)
        sharedGearPending = false
        if loaded then
            local mod = type(D.Peek) == "function" and D.Peek("Gear") or nil
            if mod and mountSharedGear(mod) then
                if not sync then
                    ready = false
                    Sources.Forget()
                    Sources.Prepare()
                    Core.Tell("sources")
                end
                return
            end
        end
        ns._sharedGearData = nil
        if not sync then
            Sources.Prepare()
        end
    end)
    sync = false
    if not ok then
        sharedGearPending = false
        ns._sharedGearData = nil
        return true
    end
    return sharedGearMounted
end
Sources.EnsureData = ensureSharedGear

local function add(rows, kinds, id, inst, boss, kind, skill, row)
    kinds[kind] = true
    local creature, map, quest = row.creature, row.map, row.qid
    for i = 1, #rows do
        local have = rows[i]
        if have.kind == kind then

            if kind == "vendor" and creature and have.creature == creature then
                if (have.inst == nil or have.inst == "") and inst and inst ~= "" then have.inst = inst end
                if row.learned and have.shared then have.shared, have.learned = nil, true end
                have.map = have.map or map
                have.instanceType = row.instanceType or have.instanceType
                if row.extendedCost ~= nil then
                    have.extendedCost, have.cost = row.extendedCost, row.cost
                elseif row.cost then
                    have.cost = row.cost
                end
                have.contentGate = Rules.GateOfRow(have)
                return have, false
            end
            if (kind == "quest" and have.qid == quest)
                or (kind ~= "quest" and have.inst == inst and have.boss == boss and have.creature == creature
                    and have.map == map) then
                if row.learned and have.shared then have.shared, have.learned = nil, true end
                have.instanceType = row.instanceType or have.instanceType
                if have.contentGate == "firstRaid" then
                    have.learned = have.learned or row.learned
                    have.shared = (not have.learned and (have.shared or row.shared)) or nil
                end
                return have, false
            end
        end
    end
    row.inst, row.boss, row.kind, row.skill = inst, boss, kind, skill
    row.item = row.item or id
    if kind == "quest" then row.title = inst end
    row.contentGate = Rules.GateOfRow(row)
    rows[#rows + 1] = row
    return row, true
end

local function hasBoss(rows, boss)
    local want = lowerLatin(tostring(boss or ""))
    for i = 1, #rows do
        local row = rows[i]
        if row.kind == "drop" and lowerLatin(tostring(row.boss or "")) == want then return true end
    end
    return false
end

local function hasCraft(rows, skill)
    for i = 1, #rows do
        if rows[i].kind == "craft" and rows[i].inst == skill then return true end
    end
    return false
end

local function hasKnown(rows, id)
    for i = 1, #rows do
        local row = rows[i]
        if row.kind ~= "unknown" and not row.learned and not row.shared and isOpen(row, id) then return true end
    end
    return false
end

local function mergeOffer(rows, kind, offer)
    if kind ~= "vendor" or not offer.creature then return end
    for i = 1, #rows do
        local row = rows[i]
        if row.kind == "vendor" and row.creature == offer.creature then
            row.item = row.item or offer.item
            if offer.extendedCost ~= nil then row.extendedCost = offer.extendedCost end
            row.cost = offer.cost or row.cost
            row.contentGate = Rules.GateOfRow(row)
        end
    end
end

local function newShop(rows, creature, boss)
    if creature == nil then return false end
    for i = 1, #rows do
        local row = rows[i]
        if row.kind == "vendor" and (row.creature == creature or (row.creature == nil and row.boss == boss)) then
            return false
        end
    end
    return true
end

local heldNow = false
local function addRecord(rows, kinds, id, kind, entry, learned)
    local row = { learned = learned or nil, shared = (not learned) or nil, creature = entry.npc, map = entry.map,
        item = id, instanceType = entry.instanceType }
    local rowKind, name, boss, skill
    if kind == "drops" then
        rowKind, name, boss = "drop", entry.inst, entry.boss
        row.minLvl = entry.minLvl
    elseif kind == "vendors" then

        if (kinds.theirs and kinds.theirs[entry.npc]) or otherSideShop(entry.zone, entry.npc, playerSide()) then
            kinds.otherSide = true
            return
        end
        rowKind, name, boss = "vendor", entry.zone, entry.boss
        row.cost, row.extendedCost = entry.cost, entry.extendedCost
    elseif kind == "quests" then
        local quest = entry.qid
        local q = questRecord(quest)
        if q and not (hasBit(q[4], classBit()) and hasBit(q[5], raceBit())) then return end
        local info = questInfo(quest)
        rowKind, name, boss = "quest", (info and info.title) or entry.title or (q and q[1]), ""
        row.qid, row.choice = quest, entry.choice == true
        row.ql = (info and info.level) or entry.lvl or (q and q[2])
        row.ml = questMinLevel(quest, entry.minLevel)
        row.titleEn = (info and info.titleEn) or (q and q[1])
    elseif kind == "craft" then
        local recipes = ns.CraftData and ns.CraftData.craft
        local recipe = type(recipes) == "table" and type(recipes[id]) == "table" and recipes[id][1] or nil
        rowKind, name, boss = "craft", (recipe and recipe.skill) or "제작", ""
        skill = recipe and recipe.lvl
        row.spell = recipe and recipe.spell
    else
        return
    end
    if hasKnown(rows, id) then
        mergeOffer(rows, rowKind, row)

        if not heldNow and not (rowKind == "vendor" and newShop(rows, row.creature, boss)) then return end

    end
    add(rows, kinds, id, name, boss, rowKind, skill, row)
end

local function inKnownRanges(id)
    local known = ns.GearDB and ns.GearDB.known
    if type(known) ~= "table" then return nil end
    local lo, hi = 1, floor(#known / 2)
    while lo <= hi do
        local mid = floor((lo + hi) / 2)
        local first, last = known[mid * 2 - 1], known[mid * 2]
        if id < first then
            hi = mid - 1
        elseif id > last then
            lo = mid + 1
        else
            return true
        end
    end
    return false
end

local function dungeonName(map)
    if type(map) ~= "number" or type(GetRealZoneText) ~= "function" then return nil end
    local ok, name = pcall(GetRealZoneText, map)
    name = ok and Core.Str(name) or nil
    if name == "" then return nil end
    return name
end

local function instanceMapOf(share, creature)
    local map
    if type(share.InstanceOf) == "function" then
        local ok, found = pcall(share.InstanceOf, creature)
        map = ok and found or nil
    end
    if type(map) ~= "number" then
        local seed = seedOf(share, "instances")
        map = seed and seed[creature] or nil
    end
    return type(map) == "number" and map or nil
end

local function zoneOf(share, creature)
    local known = zoneCache[creature]
    if known ~= nil then return known or nil end
    local name

    local api = rawget(_G, "BayzUIMapFinderAPI")
    local spot
    if type(api) == "table" and type(api.EntityIndex) == "function" then
        local ok, index = pcall(api.EntityIndex)
        local entry = ok and type(index) == "table" and type(index.npc) == "table" and index.npc[creature] or nil
        spot = type(entry) == "table" and type(entry.spawns) == "table" and entry.spawns[1] or nil
        if type(spot) ~= "table" then spot = nil end
    end
    if spot then
        local maps = C_Map
        if type(maps) == "table" and type(maps.GetMapPosFromWorldPos) == "function"
            and type(maps.GetMapInfo) == "function" and type(CreateVector2D) == "function" then
            local ok, map = pcall(maps.GetMapPosFromWorldPos, spot[1], CreateVector2D(spot[2], spot[3]))
            if ok and Core.Num(map) then
                local okInfo, info = pcall(maps.GetMapInfo, map)
                if okInfo and type(info) == "table" then name = Core.Str(info.name) end
            end
        end

        if not name and type(spot[1]) == "number" and spot[1] > 1 and spot[1] ~= 530 then
            name = dungeonName(spot[1])
        end
    end
    name = name or dungeonName(instanceMapOf(share, creature)) or placeOfCreature[creature]
    if zoneCount >= 500 then zoneCache, zoneCount = {}, 0 end
    zoneCache[creature] = name or false
    zoneCount = zoneCount + 1
    return name
end

local function sharedName(share, creature)
    if type(share.SourceName) ~= "function" then return nil end
    local ok, name = pcall(share.SourceName, "n" .. creature, ns.GetActiveLocale())
    name = ok and Core.Str(name) or nil
    if name == "" then return nil end
    return name
end

local function addShared(rows, kinds, id)
    local share = shareLib()
    if not share then return end
    if type(share.GetDropSources) == "function" then
        local ok, list = pcall(share.GetDropSources, id)
        if ok and type(list) == "table" then
            for i = 1, #list do
                local src = type(list[i]) == "table" and list[i].src
                local creature = type(src) == "string" and sub(src, 1, 1) == "n" and tonumber(sub(src, 2)) or nil
                local name = creature and sharedName(share, creature)
                if name then
                    addRecord(rows, kinds, id, "drops", { inst = zoneOf(share, creature) or "", boss = name,
                        npc = creature, map = instanceMapOf(share, creature) }, false)
                end
            end
        end
    end
    if type(share.GetVendors) == "function" then
        local ok, list = pcall(share.GetVendors, id)
        if ok and type(list) == "table" then
            for i = 1, #list do
                local creature = list[i]
                local name = type(creature) == "number" and sharedName(share, creature)
                if name then
                    addRecord(rows, kinds, id, "vendors", { zone = zoneOf(share, creature) or "", boss = name,
                        npc = creature }, false)
                end
            end
        end
    end
    local quests = sharedQuests[id]
    if quests then
        local ids, n = {}, 0
        for quest in pairs(quests) do
            n = n + 1
            ids[n] = quest
        end
        sort(ids)
        for i = 1, n do
            addRecord(rows, kinds, id, "quests", { qid = ids[i], choice = quests[ids[i]] }, false)
        end
    end
end

local function poor(id)
    local catalog = ns.Catalog
    if not catalog then return false end
    local _, _, quality = catalog.Facts(id)
    return quality == 0
end

local function addQuestsOfTable(rows, kinds, id)
    local found = questsOf[id]
    if found == nil then return end
    local class, race = classBit(), raceBit()
    local count = type(found) == "table" and #found or 1
    for n = 1, count do
        local quest = type(found) == "table" and found[n] or found
        local q = questRecord(quest)
        if type(q) == "table" and hasBit(q[4], class) and hasBit(q[5], race) then
            local info = questInfo(quest)
            for part = 6, 7 do
                local list = q[part]
                for i = 1, type(list) == "table" and #list or 0 do
                    if list[i] == id then
                        add(rows, kinds, id, (info and info.title) or q[1], "", "quest", nil, {
                            qid = quest, ql = (info and info.level) or q[2], ml = questMinLevel(quest, q[3]),
                            choice = part == 6, titleEn = (info and info.titleEn) or q[1],
                        })
                    end
                end
            end
        end
    end
end

local function addExtraTable(rows, kinds, id, name, side)
    local t = ns[name]
    if type(t) ~= "table" then return end
    local onlyNew = ONLY_NEW_KINDS[name]
    local list = type(t.drops) == "table" and t.drops[id]
    for i = 1, type(list) == "table" and #list or 0 do
        local e = list[i]
        if not hasBoss(rows, e.boss) then
            add(rows, kinds, id, e.inst, e.boss, "drop", nil, { creature = e.npc })
        end
    end
    list = type(t.quests) == "table" and t.quests[id]
    for i = 1, type(list) == "table" and #list or 0 do
        local e = list[i]
        local q = type(e.qid) == "number" and e.qid > 0 and questRecord(e.qid) or nil
        local mine = not q or (hasBit(q[4], classBit()) and hasBit(q[5], raceBit()))
        if mine and sideOK(e, side) and not (onlyNew and kinds.quest) then
            local info = questInfo(e.qid)
            add(rows, kinds, id, (info and info.title) or e.title, "", "quest", nil, {
                qid = e.qid, ql = (info and info.level) or (q and q[2]) or e.lvl,
                ml = questMinLevel(e.qid, e.minLevel), choice = e.choice == true,
                titleEn = (info and info.titleEn) or e.titleEn, side = e.side,
            })
        end
    end
    list = type(t.vendors) == "table" and t.vendors[id]
    for i = 1, type(list) == "table" and #list or 0 do
        local e = list[i]
        if not sideOK(e, side) or (not e.side and otherSideShop(e.zone, e.npc, side)) then
            kinds.otherSide = true
            if type(e.npc) == "number" then
                local theirs = kinds.theirs or {}
                theirs[e.npc], kinds.theirs = true, theirs
            end
        elseif not (onlyNew and kinds.vendor) then
            add(rows, kinds, id, e.zone, e.boss, "vendor", nil, { creature = e.npc, item = id, side = e.side })
        end
    end
    list = type(t.craft) == "table" and t.craft[id]
    for i = 1, type(list) == "table" and #list or 0 do
        local e = list[i]
        if not hasCraft(rows, e.skill) then
            add(rows, kinds, id, e.skill, e.recipe and RECIPE or "", "craft", e.lvl, { spell = e.spell })
        end
    end
end

local function dropRows(page)
    if type(page) ~= "string" then return page end
    local rows = {}
    for line in page:gmatch("[^\n]+") do
        local inst,boss,level,chance,creature,map,n,world =
            line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
        rows[#rows + 1] = {inst=inst, boss=boss, minLvl=tonumber(level), chance=tonumber(chance),
            creature=tonumber(creature), map=tonumber(map), n=tonumber(n), worldDrop=world=="true" or nil}
    end
    return rows
end

local function build(id)
    local rows, kinds = {}, {}
    local db = ns.GearDB
    local list = db and type(db.sources) == "table" and dropRows(db.sources[id])
    for i = 1, type(list) == "table" and #list or 0 do
        local e = list[i]
        add(rows, kinds, id, e.inst or "?", e.boss or "?", "drop", nil,
            { creature = e.creature, map = e.map, chance = e.chance, worldDrop = e.worldDrop, minLvl = e.minLvl })
    end
    list = db and type(db.crafting) == "table" and db.crafting[id]
    for i = 1, type(list) == "table" and #list or 0 do
        local e = list[i]
        add(rows, kinds, id, e.inst or "제작", e.boss or "", "craft", e.skill, { spell = e.spell })
    end
    addQuestsOfTable(rows, kinds, id)
    local side = playerSide()
    for i = 1, #EXTRA_TABLES do addExtraTable(rows, kinds, id, EXTRA_TABLES[i], side) end

    local D = dataAddon()
    heldNow = D ~= nil and itemVerdict(D, id) == "hold"
    local learned = ns.db and ns.db.learned
    if type(learned) == "table" and not poor(id) then
        local launch = Rules.gates.launch
        for k = 1, #RECORD_KINDS do
            local kind = RECORD_KINDS[k]
            local entries = type(learned[kind]) == "table" and learned[kind][id]
            for i = 1, type(entries) == "table" and #entries or 0 do
                local entry = entries[i]

                if type(entry) == "table" and (tonumber(entry.t) or 0) >= launch then
                    addRecord(rows, kinds, id, kind, entry, true)
                end
            end
        end
    end
    addShared(rows, kinds, id)

    if #rows == 0 then
        if kinds.otherSide then

            rows[1] = { kind = "unknown", inst = "", boss = ns.T("다른 진영 상점", "Other faction's shop"), item = id,
                otherSide = true }
        else
            local fresh = inKnownRanges(id) == false
            rows[1] = { kind = "unknown", inst = fresh and ns.T("Forever 신규", "New in Forever") or "",
                boss = ns.T("획득처 불명", "Source unknown"), item = id, fresh = fresh or nil }
        end
    end

    local now, again = Core.ServerTime(), nil
    for i = 1, #rows do
        local open, reason, _, opens = isOpen(rows[i], id)
        if not open and reason == "opens" then
            local at = type(opens) == "number" and opens or (now + 600)
            if not again or at < again then again = at end
        end
    end
    rows.again = again
    return rows
end

local function noteQuest(index, item, quest)
    if type(item) ~= "number" then return end
    local have = index[item]
    if have == nil then
        index[item] = quest
    elseif type(have) == "number" then
        if have ~= quest then index[item] = { have, quest } end
    else
        for i = 1, #have do
            if have[i] == quest then return end
        end
        have[#have + 1] = quest
    end
end

local function prepareShared(job)
    local share = shareLib()
    local rewards, places = {}, {}
    if share then
        local function note(item, quest, choice)
            if type(item) ~= "number" or type(quest) ~= "number" or not isGear(item) then return end
            local of = rewards[item]
            if not of then
                of = {}
                rewards[item] = of
            end
            if of[quest] == nil then of[quest] = choice end
        end
        local function noteAll(quest, fixed, choice)
            for i = 1, type(fixed) == "table" and #fixed or 0 do note(fixed[i], quest, false) end
            for i = 1, type(choice) == "table" and #choice or 0 do note(choice[i], quest, true) end
        end
        if type(share.Store) == "function" and type(share.GetQuestRewards) == "function" then
            local ok, stored = pcall(share.Store, "W")
            if ok and type(stored) == "table" then

                local ids, n = {}, 0
                for quest in pairs(stored) do
                    if type(quest) == "number" then
                        n = n + 1
                        ids[n] = quest
                    end
                end
                for i = 1, n do
                    local okRow, row = pcall(share.GetQuestRewards, ids[i])
                    if okRow and type(row) == "table" then noteAll(ids[i], row.r, row.c) end
                    job:Pause()
                end
            end
        end
        local seed = seedOf(share, "rewards")
        if seed then
            for quest, row in pairs(seed) do
                if type(quest) == "number" and type(row) == "table" then noteAll(quest, row.r, row.c) end
                job:Pause()
            end
        end
        local sources = ns.GearDB and ns.GearDB.sources
        if ns.GearDB and ns.GearDB.places then
            places = ns.GearDB.places
        elseif type(sources) == "table" then
            for _, list in pairs(sources) do
                for i = 1, type(list) == "table" and #list or 0 do
                    local e = list[i]
                    if type(e) == "table" and type(e.creature) == "number" and type(e.inst) == "string"
                        and places[e.creature] == nil then
                        places[e.creature] = e.inst
                    end
                end
                job:Pause()
            end
        end
    end
    sharedQuests, placeOfCreature = rewards, places
end

local sharedChanges = 0
local stale, staleRewards = false, false

local function prepare(job)
    local index = {}
    local quests = ns.QUESTS
    if type(quests) == "table" then
        for quest, q in pairs(quests) do
            if type(quest) == "number" and type(q) == "table" then
                for part = 6, 7 do
                    local list = q[part]
                    for i = 1, type(list) == "table" and #list or 0 do noteQuest(index, list[i], quest) end
                end
            end
            job:Pause()
        end
    end
    for _, list in pairs(index) do
        if type(list) == "table" then sort(list) end
        job:Pause()
    end
    questsOf = index
    local seen = sharedChanges
    prepareShared(job)

    if sharedChanges == seen then stale, staleRewards = false, false end
    ready = true
    Sources.Forget()
    Core.Tell("sources")
end

function Sources.Ready() return ready end

function Sources.Prepare()
    if ready then return true end
    if ns._sharedGearData and not sharedGearMounted then
        if not ensureSharedGear() then return false end
    end
    if not Core.Busy(JOB) then Core.Job(JOB, prepare, SLOW) end
    return false
end

function Sources.Tables()
    if ns._sharedGearData and not sharedGearMounted then ensureSharedGear() end
    local out, n = {}, 0
    local function take(t)
        if type(t) == "table" then
            n = n + 1
            out[n] = t
        end
    end
    local db = ns.GearDB
    if type(db) == "table" then
        take(db.sources)
        take(db.crafting)
    end
    take(questsOf)
    for i = 1, #EXTRA_TABLES do
        local t = ns[EXTRA_TABLES[i]]
        if type(t) == "table" then
            take(t.drops)
            take(t.quests)
            take(t.vendors)
            take(t.craft)
        end
    end
    return out
end

local lastShared = -SHARED_GAP
local FIRST_LOOKUPS = { "drops", "vendors" }
local FIRST_WAIT = 6
local firstHeld = false
local settleFrom

function Sources.Stale() return stale end

function Sources.SharedChanged(kinds)
    if type(kinds) ~= "table" then return end
    if not (kinds.drops or kinds.vendors or kinds.rewards or kinds.instances or kinds.M or kinds.W or kinds.Z) then
        return
    end
    sharedChanges = sharedChanges + 1
    stale = true
    if kinds.rewards or kinds.W then staleRewards = true end
end

function Sources.Refresh()
    if not stale or not ready or Core.InCombat() then return false end
    local now = Core.Now()
    if now - lastShared < SHARED_GAP then return false end
    lastShared, stale = now, false
    Sources.Forget()
    if staleRewards then
        staleRewards = false

        Core.Job(JOB_SHARED, function(job)
            prepareShared(job)
            Sources.Forget()
            Core.Tell("sources")
        end, SLOW)
        return true
    end
    tellSoon()
    return true
end

function Sources.LookupReady(name, revision)
    if name ~= "drops" and name ~= "vendors" then return end
    if revision ~= 1 then
        stale = true
        return
    end

    Sources.Forget()
    local share = shareLib()
    local other, version = name == "drops" and "vendors" or "drops", 1
    if share and type(share.LookupVersion) == "function" then
        local ok, got = pcall(share.LookupVersion, other)
        if ok and type(got) == "number" then version = got end
    end
    if version == 0 and not firstHeld then

        firstHeld = true
        Core.Later(FIRST_WAIT, function()
            if not firstHeld then return end
            firstHeld = false
            tellSoon()
        end)
        return
    end
    firstHeld = false
    tellSoon()
end

function Sources.Settled()
    if not ready then
        Sources.Prepare()
        return false
    end
    local share = shareLib()
    if not share or type(share.LookupVersion) ~= "function" then return true end
    local waits = false
    for i = 1, #FIRST_LOOKUPS do
        local ok, version = pcall(share.LookupVersion, FIRST_LOOKUPS[i])
        if ok and version == 0 then
            waits = true
            if type(share.Lookup) == "function" then pcall(share.Lookup, FIRST_LOOKUPS[i]) end
        end
    end
    if not waits then return true end
    local now = Core.Now()
    settleFrom = settleFrom or now
    return now - settleFrom >= FIRST_WAIT
end

function Sources.Of(id)
    if type(id) ~= "number" then return nil, true end
    if stale then Sources.Refresh() end
    local rows = cache[id]
    if rows then
        if not rows.again or Core.ServerTime() < rows.again then return rows, true end
        Sources.Forget(id)
    end
    if not isGear(id) then return nil, true end
    if not ready then
        Sources.Prepare()
        return nil, false
    end
    rows = build(id)
    keep(id, rows)
    return rows, true
end
local rowsOf = Sources.Of

local function rowsFrom(what)
    if type(what) == "number" then return rowsOf(what), what end
    if type(what) ~= "table" then return nil end
    if type(what.id) == "number" then return rowsOf(what.id), what.id end
    return what, what[1] and what[1].item or nil
end

function Sources.Known(id)
    local rows = rowsOf(id)
    return rows ~= nil and hasKnown(rows, id)
end

function Sources.Unknown(id)
    local rows = rowsOf(id)
    if not rows then return false end
    for i = 1, #rows do
        if rows[i].kind ~= "unknown" then return false end
    end
    return true
end

function Sources.Levels(id)
    local rows = rowsOf(id)
    if not rows then return nil, nil end
    local creature, any
    for i = 1, #rows do
        local row = rows[i]
        if isOpen(row, id) then
            local level
            if row.kind == "drop" then
                level = tonumber(row.minLvl)
                if level and level > 0 and (not creature or level < creature) then creature = level end
            elseif row.kind == "quest" then
                level = (tonumber(row.ml) or 0) > 0 and row.ml or tonumber(row.ql)
            elseif row.kind == "craft" and (tonumber(row.skill) or 0) > 0 then
                level = floor(row.skill / 5)
                if level < 1 then level = 1 end
            end
            if level and level > 0 and (not any or level < any) then any = level end
        end
    end
    return creature, any
end

function Sources.ItemAllowed(entry, id, level)
    id = id or (type(entry) == "table" and entry.id) or nil
    local rows = rowsOf(id)
    if not rows then return false end
    level = tonumber(level) or ns.player.level or 60
    local D = dataAddon()
    local held = D ~= nil and itemVerdict(D, id) == "hold"
    local waiting = false
    for i = 1, #rows do
        local row = rows[i]
        if isAllowed(row) then
            if held and not (row.learned or row.shared) then
                waiting = true
            elseif row.kind ~= "quest" or questMinLevel(row.qid, row.ml) <= level then
                return true
            else
                waiting = true
            end
        end
    end
    return waiting and owned(id)
end

local KIND_ORDER = { drop = 1, quest = 2, craft = 3, vendor = 4 }

function Sources.Primary(what)
    local rows = rowsFrom(what)
    if not rows then return nil end
    local best, bestOrder
    for i = 1, #rows do
        local row = rows[i]
        if isAllowed(row) then
            local order = KIND_ORDER[row.kind] or 4
            if not bestOrder or order < bestOrder then best, bestOrder = row, order end
        end
    end
    return best
end

function Sources.Counts()
    return { cached = cached, limit = Sources.cacheLimit, ready = ready, failed = failed }
end

function Sources.Learn(kind, id, entry)
    local db = ns.db
    if type(id) ~= "number" or type(entry) ~= "table" or not RECORD_KIND[kind] or not db then return false end
    if type(db.learned) ~= "table" then db.learned = {} end
    local saved = db.learned
    if type(saved[kind]) ~= "table" then saved[kind] = {} end
    local list = saved[kind][id]
    if type(list) ~= "table" then list = {} end
    local launch = Rules.gates.launch
    local changed = false
    for i = 1, #list do
        local other = list[i]
        if type(other) == "table" and (tonumber(other.t) or 0) >= launch then
            local same
            if kind == "quests" then
                same = other.qid == entry.qid
            else
                same = other.npc == entry.npc and other.boss == entry.boss
                    and (other.inst or other.zone) == (entry.inst or entry.zone) and other.map == entry.map
            end
            if same then

                if entry.instanceType ~= nil and entry.instanceType ~= other.instanceType then
                    other.instanceType, changed = entry.instanceType, true
                end
                if entry.extendedCost ~= nil and entry.extendedCost ~= other.extendedCost then
                    other.extendedCost, changed = entry.extendedCost, true
                end
                if not changed then return false end
                break
            end
        end
    end
    if not changed then
        entry.t = Core.ServerTime()
        list[#list + 1] = entry
        saved[kind][id] = list
    end
    Sources.Forget(id)
    Core.Tell("sources", id)
    return true
end

local function LOADING() return ns.T("불러오는 중…", "Loading…") end
Text.LOADING = LOADING

local function hasHigh(text) return find(text, "[\128-\255]") ~= nil end

local function englishName(name)
    if ns._sharedGearData and not sharedGearMounted then ensureSharedGear() end
    local known = PLACE_EN[name]
    if known then return known end
    if not englishOf then
        englishOf = {}
        local names = ns.NamesKO
        if type(names) == "table" then

            for _, key in pairs({ "boss", "zone" }) do
                local t = names[key]
                if type(t) == "table" then
                    for en, ko in pairs(t) do
                        if type(en) == "string" and type(ko) == "string" then englishOf[ko] = en end
                    end
                end
            end
        end
    end
    return englishOf[name]
end

local function koreanOf(name, part)
    if ns._sharedGearData and not sharedGearMounted then ensureSharedGear() end
    local names = ns.NamesKO
    local found = type(names) == "table" and type(names[part]) == "table" and names[part][name] or nil
    if found then return found end
    local more = ns.ItemSources and ns.ItemSources.names
    return type(more) == "table" and more[name] or nil
end

local function placeText(inst)
    if type(inst) ~= "string" or inst == "" or inst == "?" then return nil end
    inst = gsub(inst, "&#x27;", "'")
    if inst == "World Drop" then return ns.T("월드 드랍", "World drop") end
    local korean = hasHigh(inst)
    if ns.GetActiveLocale() == "koKR" then
        if korean then return inst end
        return koreanOf(inst, "zone") or inst
    end
    if not korean then return inst end
    return ns.T(inst, englishName(inst) or inst)
end

function Text.Place(row)
    return placeText(type(row) == "table" and row.inst or nil)
end

local function creatureName(id)
    if type(id) ~= "number" or id <= 0 or id >= 2147483647 or id ~= floor(id) then return nil end
    local db = ns.db
    local saved = db and db.npcNames
    if type(saved) == "table" and type(saved[id]) == "string" and saved[id] ~= "" then return saved[id] end
    return nil
end

local function bossText(row)
    local stored = type(row) == "table" and row.boss or nil
    if type(stored) ~= "string" or stored == "" or stored == "?" then return nil end
    if stored == "상자" or stored == "Chest" then return ns.T("상자", "Chest") end
    if stored == "몹" or stored == "Mob" then return ns.T("몹", "Mob") end
    local chest = match(stored, "^상자: (.+)$")
    local name = chest or stored
    local base, more = match(name, "^(.-) 외 (%d+)$")
    name = base or name
    local locale = ns.GetActiveLocale()
    if locale ~= "enUS" and not hasHigh(name) then
        local shown = locale == "koKR" and koreanOf(name, "boss") or nil
        if not shown and locale == ns.Text.Client() and not chest then shown = creatureName(row.creature) end
        name = shown or name
    end
    if base then name = name .. ns.F(" 외 %d", " and %d more", tonumber(more) or 0) end
    if chest then name = ns.T("상자: ", "Chest: ") .. name end
    return name
end
Text.Boss = bossText

local HONOR_PLACE = "PvP"
local function sellerText(row)
    if row.inst == HONOR_PLACE then return ns.T("명예 보급관", "Honor quartermaster"), nil end
    return bossText(row), placeText(row.inst)
end

local filterRevision = 0
local waiting, order, titles, cursor = {}, {}, {}, 0
local active, count = false, 0
local function delivered(_, id, success)
    if not waiting[id] then return end
    waiting[id] = nil
    count = count - 1
    if count == 0 then
        Core.Off("QUEST_DATA_LOAD_RESULT", delivered)
        active = false
    end
    local log = _G.C_QuestLog
    if not success or not log or type(log.GetTitleForQuestID) ~= "function" then return end
    local ok, title = pcall(log.GetTitleForQuestID, id)
    title = ok and Core.Str(title) or nil
    if not title or title == "" then return end
    titles[id] = title
    filterRevision = filterRevision + 1
    tellSoon(true)
end

local function waitTitle(id)
    if type(id) ~= "number" or id <= 0 or waiting[id] then return end
    if not active then active = Core.On("QUEST_DATA_LOAD_RESULT", delivered) end
    if not active then return end
    cursor = cursor % 512 + 1
    local old = order[cursor]
    if old then
        if waiting[old] == cursor then waiting[old], count = nil, count - 1 end
        titles[old] = nil
    end
    order[cursor], waiting[id], count = id, cursor, count + 1
end

local function questTitle(row)
    if type(row) ~= "table" then return LOADING() end
    local korean = ns.GetActiveLocale() == "koKR"
    local stored = type(row.inst) == "string" and row.inst ~= "" and row.inst or nil
    if not korean then
        if type(row.titleEn) == "string" and row.titleEn ~= "" then return row.titleEn end
        if stored and not hasHigh(stored) then return stored end
    else
        local info = questInfo(row.qid)
        if info and type(info.title) == "string" and hasHigh(info.title) then return info.title end
        if stored and hasHigh(stored) then return stored end
    end
    if ns.GetActiveLocale() == ns.Text.Client() then
        if titles[row.qid] then return titles[row.qid] end
        waitTitle(row.qid)
    end
    local embedded = korean and ns.QuestTitlesKO and ns.QuestTitlesKO[row.qid]
    if embedded then return embedded end
    return stored or (type(row.titleEn) == "string" and row.titleEn ~= "" and row.titleEn) or LOADING()
end
Text.QuestTitle = questTitle

local GAME_SOURCE = {
    { "우두머리 처치", "Boss drop", "drop" }, { "퀘스트 보상", "Quest rewards", "quest" },
    { "상인 판매", "Sold by a vendor", "vendor" }, { "월드 드랍", "World drop", "drop" },
    { "업적", "Achievement" }, { "전문 기술", "Profession", "craft" }, { "교역소", "Trading Post" },
}
local gameSources, gameSourceCount = {}, 0
local function gameSource(id)
    if type(id) ~= "number" then return nil end
    local kind = gameSources[id]
    if kind == nil then
        local api = C_TransmogCollection
        if type(api) ~= "table" or type(api.GetItemInfo) ~= "function" or type(api.GetSourceInfo) ~= "function" then
            return nil
        end
        local ok, _, source = pcall(api.GetItemInfo, id)
        source = ok and Core.Num(source) or nil
        if not source then return nil end
        local okInfo, info = pcall(api.GetSourceInfo, source)
        kind = okInfo and type(info) == "table" and Core.Num(info.sourceType) or false
        if kind and not GAME_SOURCE[kind] then kind = false end
        if gameSourceCount >= 300 then gameSources, gameSourceCount = {}, 0 end
        gameSources[id] = kind
        gameSourceCount = gameSourceCount + 1
    end
    if not kind then return nil end
    local words = GAME_SOURCE[kind]
    return ns.T(words[1], words[2]), words[3]
end

local function worldDropLike(row)
    local db = ns.db
    return row.worldDrop or (type(row.chance) == "number" and row.chance < (tonumber(db and db.minChance) or 0))
end

local function dropPlace(row)
    return placeText(row.inst) or bossText(row) or ns.T("월드 드랍", "World drop")
end

local EST_ORDER = { drop = 1, quest = 2, vendor = 3, craft = 4 }
local NEAR, WIDE = 3, 25

local function openWay(id)
    local rows = rowsOf(id)
    if not rows then return nil end
    local best, bestOrder
    for i = 1, #rows do
        local row = rows[i]
        local order = EST_ORDER[row.kind]
        if order and (not bestOrder or order < bestOrder) and isOpen(row, id) then best, bestOrder = row, order end
    end
    return best
end

local function guess(id)
    if openWay(id) then return nil end
    local best, distance
    for step = 1, NEAR do
        if openWay(id - step) then
            best, distance = id - step, step
        elseif openWay(id + step) then
            best, distance = id + step, step
        end
        if best then break end
    end
    if not best then

        local kind, kinds, place, places, count, nearest, nearestStep = nil, 0, nil, 0, 0, nil, nil
        local seenKind, seenPlace = {}, {}
        for step = NEAR + 1, WIDE do
            for sign = -1, 1, 2 do
                local row = openWay(id + step * sign)
                if row then
                    count = count + 1
                    if not seenKind[row.kind] then
                        seenKind[row.kind] = true
                        kind, kinds = row.kind, kinds + 1
                    end
                    local at = row.inst or "?"
                    if not seenPlace[at] then
                        seenPlace[at] = true
                        place, places = at, places + 1
                    end
                    if not nearest then nearest, nearestStep = id + step * sign, step end
                end
            end
        end
        if count < 2 or kinds ~= 1 then return nil end
        local text
        if kind == "quest" then
            text = ns.T("퀘스트 보상", "Quest rewards")
        elseif kind == "vendor" then
            text = ns.T("상인 판매", "Sold by a vendor")
        elseif kind == "craft" then
            text = ns.T("제작", "Crafting")
        elseif places == 1 and placeText(place) then
            text = placeText(place) .. ns.T(" 드랍", " drop")
        else
            return nil
        end
        return { short = text, long = text, near = nearest, dist = nearestStep, sure = false, wide = true, kind = kind }
    end
    local row = openWay(best)
    local short, long
    if row.kind == "drop" then
        local zone, boss = placeText(row.inst), bossText(row)
        if not zone and not boss then return nil end
        short = zone or boss
        long = (zone and boss) and (zone .. " - " .. boss) or short
    elseif row.kind == "quest" then
        short = ns.T("퀘스트:", "Quest: ") .. questTitle(row)
        long = ns.T("퀘스트: ", "Quest: ") .. questTitle(row) .. ns.T(" 근처 퀘스트", " (nearby quest)")
    elseif row.kind == "vendor" then
        local who, zone = sellerText(row)
        who = who or LOADING()
        short = ns.T("상인:", "Vendor: ") .. who
        long = ns.T("상인: ", "Vendor: ") .. who .. (zone and (" (" .. zone .. ")") or "")
    else
        local skill = placeText(row.inst) or ns.T("제작", "Crafting")
        short, long = ns.T("제작:", "Craft: ") .. skill, ns.T("제작: ", "Craft: ") .. skill
    end

    local sure = false
    for step = 1, NEAR * 2 do
        local other = openWay(best < id and (id + step) or (id - step))
        if other then
            sure = other.kind == row.kind and other.inst == row.inst
            break
        end
    end
    return { short = short, long = long, near = best, dist = distance, sure = sure, kind = row.kind }
end

function Text.Estimate(id)
    if type(id) ~= "number" or not ready then return nil end
    local found = estimates[id]
    if found == nil then
        found = guess(id) or false

        if found then
            local text, kind = gameSource(id)
            if text and kind ~= found.kind then found = false end
        end
        if estimateCount >= 200 then estimates, estimateCount = {}, 0 end
        estimates[id] = found
        estimateCount = estimateCount + 1
    end
    return found or nil
end

function Text.Compact(row, id)
    id = id or (type(row) == "table" and row.item) or nil
    if type(row) == "table" and row.otherSide then return ns.T("다른 진영 상점", "Other faction's shop") end
    if type(row) ~= "table" or row.kind == "unknown" then
        local est = id and Text.Estimate(id)
        if est then return ns.T("추정: ", "Likely: ") .. est.short end
        if type(row) ~= "table" then return ns.T("출처 불명", "Source unknown") end
        local words = gameSource(id)
        if words then
            if row.fresh then return ns.F("%s (신규)", "New - %s", words) end
            return words
        end
        if row.fresh then return ns.T("출처 불명 (신규)", "New - source unknown") end
        return ns.T("출처 불명", "Source unknown")
    end
    if row.kind == "craft" then return ns.T("제작:", "Craft: ") .. (placeText(row.inst) or ns.T("제작", "Crafting")) end
    if row.kind == "quest" then return ns.T("퀘스트:", "Quest: ") .. questTitle(row) end
    if row.kind == "vendor" then
        local who, zone = sellerText(row)
        return ns.T("상인:", "Vendor: ") .. (who or zone or LOADING())
    end
    if worldDropLike(row) then return ns.T("월드 드랍", "World drop") end
    return dropPlace(row)
end

function Text.Detailed(row)
    if type(row) ~= "table" then return ns.T("출처 불명", "Source unknown") end
    local text
    if row.otherSide then
        text = ns.T("다른 진영 상점에서만 판매", "Sold only by the other faction")
    elseif row.kind == "unknown" then
        local words = gameSource(row.item)
        if not row.fresh then
            text = words or ns.T("획득처 불명", "Source unknown")
        elseif words then
            text = ns.F("획득처: %s (Forever 신규 아이템)", "Source: %s (new Forever item)", words)
        else
            text = ns.T("획득처 불명 (Forever 신규 아이템)", "Source unknown (new Forever item)")
        end
    elseif row.kind == "craft" then
        text = ns.T("제작: ", "Craft: ") .. (placeText(row.inst) or ns.T("제작", "Crafting"))
        if row.boss == RECIPE then text = text .. ns.T(" [도안 필요]", " [recipe required]") end
        if type(row.skill) == "number" and row.skill > 0 then
            text = text .. ns.T(" (숙련 ", " (Skill ") .. row.skill .. ")"
        end
    elseif row.kind == "quest" then
        text = ns.T("퀘스트: ", "Quest: ") .. questTitle(row)
        local level, from = tonumber(row.ql), questMinLevel(row.qid, row.ml)
        local inside = (level and level > 0) and ("Lv." .. level) or nil
        if from > 0 then
            local accept = ns.T(", 수락 Lv.", ", accept Lv.") .. from
            inside = inside and (inside .. accept) or gsub(accept, "^, ", "")
        end
        if inside then text = text .. " (" .. inside .. ")" end
        text = text .. " · " .. (row.choice and ns.T("선택 보상", "choice reward") or ns.T("확정 보상", "guaranteed reward"))
    elseif row.kind == "vendor" then
        local who, zone = sellerText(row)
        text = ns.T("상인: ", "Vendor: ") .. (who or LOADING()) .. (zone and (" (" .. zone .. ")") or "")
    else
        local db = ns.db
        if type(row.chance) == "number" and row.chance < (tonumber(db and db.minChance) or 0) then
            text = format(ns.T("월드 드랍 - 잡몹 (%.3f%%)", "World drop - open-world mobs (%.3f%%)"), row.chance)
        else
            local zone, boss = placeText(row.inst), bossText(row)
            text = (zone and boss) and (zone .. " - " .. boss) or zone or boss or ns.T("월드 드랍", "World drop")
            if row.worldDrop then
                text = text .. " (" .. ns.T("월드 드랍", "World drop") .. ")"
            elseif type(row.chance) == "number" then
                text = text .. format(" (%.1f%%)", row.chance)
            end
        end
    end
    if row.learned then text = text .. ns.T(" (직접 확인)", " (seen by you)") end
    return text
end

function Text.Full(id)
    local rows, complete = rowsOf(id)
    if not rows then
        if complete == false then return LOADING() end
        return ns.T("출처 불명", "Source unknown")
    end
    local primary = Sources.Primary(rows)
    if not primary then return ns.T("출처 불명", "Source unknown") end
    local count = 0
    for i = 1, #rows do
        if isAllowed(rows[i]) then count = count + 1 end
    end
    local text = Text.Detailed(primary)
    if count > 1 then text = text .. ns.F(" 외 %d곳", " and %d more", count - 1) end
    return text
end

function Text.Search(id)
    local rows = rowsOf(id)
    if not rows then return "" end
    local key = ns.GetActiveLocale() .. filterRevision
    if rows.search and rows.searchKey == key then return rows.search end
    local parts, n, dated = {}, 0, false
    local function put(text)
        if type(text) == "string" and text ~= "" then
            n = n + 1
            parts[n] = text
        end
    end
    for i = 1, #rows do
        local row = rows[i]
        dated = dated or row.contentGate ~= nil
        if Sources.Visible(row) then
            put(row.boss)
            put(row.inst)
            if row.map == 3052 or row.inst == "지하 심굴" then
                put("지하심굴 지하굴 Barrow Deeps")
            elseif row.map == 2981 or row.inst == "하이잘 정상" then
                put("하이잘정상 Hyjal Summit")
            end
            put(bossText(row))
            if row.kind == "vendor" and row.inst == HONOR_PLACE then put((sellerText(row))) end
            if row.kind == "quest" then
                put(questTitle(row))
                put(row.titleEn)
            else
                put(placeText(row.inst))
            end
        end
    end
    local text = lowerLatin(concat(parts, " "))
    if not dated then rows.search, rows.searchKey = text, key end
    return text
end

local function itemName(id)
    local name = _G.BayzUICatalogV1 and _G.BayzUICatalogV1.name(id)
    if name then return name end
    if ns._sharedGearData and not sharedGearMounted then ensureSharedGear() end
    local names = ns.CraftData and ns.CraftData.names
    local pair = type(names) == "table" and names[id] or nil
    if type(pair) == "table" then
        local name = ns.GetActiveLocale() == "koKR" and pair[1] or pair[2] or pair[1]
        if type(name) == "string" and name ~= "" then return name end
    end
    return LOADING()
end

function Text.CraftLines(id)
    if ns._sharedGearData and not sharedGearMounted then ensureSharedGear() end
    local all = ns.CraftData and ns.CraftData.info
    local info = type(all) == "table" and all[id] or nil
    if type(info) ~= "table" then return nil end
    local lines = {}
    if type(info.reag) == "table" and #info.reag > 0 then
        local parts = {}
        for i = 1, #info.reag do
            local reagent = info.reag[i]
            if type(reagent) == "table" and type(reagent[1]) == "number" then
                local count = tonumber(reagent[2]) or 1
                parts[#parts + 1] = itemName(reagent[1]) .. (count > 1 and (" x" .. count) or "")
            end
        end
        lines[#lines + 1] = ns.T("  재료: ", "  Reagents: ") .. concat(parts, ", ")
    end
    local from = ns.GetActiveLocale() == "koKR" and info.src or info.srcEn or info.src
    if type(from) == "string" and from ~= "" then lines[#lines + 1] = ns.T("  배우는 곳: ", "  Learned from: ") .. from end
    return lines
end

Core.Ready(function()
    Rules = ns.Rules
    Core.Listen("job-failed", function(_, key)
        if key ~= JOB or ready then return end

        ready, failed = true, true
        Sources.Forget()
        Core.Tell("sources")
    end)

    Core.Listen("class-view", function() Sources.Forget() end)
    Core.Listen("language", function()
        Sources.Forget()
        gameSources, gameSourceCount = {}, 0
    end)
    Core.Listen("filters", function() filterRevision = filterRevision + 1 end)
end)
