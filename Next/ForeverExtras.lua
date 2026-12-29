local _, ns = ...
local type, pairs, ipairs, tonumber, tostring, pcall, rawget, next, select =
    type, pairs, ipairs, tonumber, tostring, pcall, rawget, next, select
local floor, max, min, format, sort, concat = math.floor, math.max, math.min, string.format, table.sort, table.concat

local Core = ns.Core
local Forever = {}
ns.Forever = Forever

Forever.HP_PER_STAM = 15

Forever.BIOMES = {
    "forest", "desert", "tundra", "swamp", "cavern", "city",
    "mountain", "plains", "coast", "plaguelands", "volcanic",
}
Forever.CREATURE_TYPES = {
    "beast", "demon", "dragonkin", "elemental", "giant", "humanoid", "undead", "mechanical", "orc",
}
Forever.SKYBORNE_RACE_IDS = { [95] = true, [96] = true }
Forever.BLACKLIST_KINDS = { "raid", "pvp", "worldBoss", "boe", "craft", "rep", "quest" }

if Core and type(Core.Defaults) == "function" then
    Core.Defaults({
        foreverBiome = "auto",
        foreverCreature = "all",
        capPreset = "raid",
        lockedSlots = {},
        blacklistKinds = {},
        optConstraints = { minHit = 0, minDef = 0, minFireRes = 0, minNatureRes = 0, minFrostRes = 0, minShadowRes = 0, artisanLimit = 1 },
        dockSidePanel = true,
    })
end
if Core and type(Core.Ready) == "function" then
    Core.Ready(function() if ns.db then ns.db.foreverBiome = "auto" end end)
end

local function isSecret(v)
    if Core and type(Core.Secret) == "function" then return Core.Secret(v) end
    return type(issecretvalue) == "function" and issecretvalue(v) == true
end

local function safeNum(v)
    if isSecret(v) then return nil end
    if type(v) == "number" and v == v then return v end
    return nil
end

local function safeStr(v)
    if isSecret(v) then return nil end
    if type(v) == "string" and v ~= "" then return v end
    return nil
end

local function inCombat()
    if Core and type(Core.InCombat) == "function" then return Core.InCombat() == true end
    return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

local function textT(ko, en)
    if type(ns.T) == "function" then
        local out = ns.T(ko, en)
        if type(out) == "string" and out ~= "" then return out end
    end
    local loc = type(GetLocale) == "function" and GetLocale() or "koKR"
    return (loc == "koKR" and ko) or en or ko or ""
end

local function isKoLocale()
    if type(ns.GetActiveLocale) == "function" then
        local ok, loc = pcall(ns.GetActiveLocale)
        if ok and type(loc) == "string" then return loc == "koKR" end
    end
    return type(GetLocale) ~= "function" or GetLocale() == "koKR"
end

-- Dungeon & raid entrance metadata (normalized 0..1 UI map coordinates)
local DUNGEON_LIST = {
    { key = "rfc", en = "Ragefire Chasm", ko = "성난불길 협곡", mapID = 1454, x = 0.530, y = 0.489, kind = "dungeon" },
    { key = "thanes", en = "The Hall of Thanes", ko = "영주의 전당", mapID = 1455, x = 0.436, y = 0.517, kind = "dungeon", aliases = { "Hall of Thanes" } },
    { key = "wc", en = "Wailing Caverns", ko = "통곡의 동굴", mapID = 1413, x = 0.460, y = 0.363, kind = "dungeon" },
    { key = "dm", en = "The Deadmines", ko = "죽음의 폐광", mapID = 1436, x = 0.425, y = 0.717, kind = "dungeon", aliases = { "Deadmines" } },
    { key = "rol", en = "Ruins of Lordaeron", ko = "로데론의 폐허", mapID = 1420, x = 0.633, y = 0.675, kind = "dungeon" },
    { key = "sfk", en = "Shadowfang Keep", ko = "그림자송곳니 성채", mapID = 1421, x = 0.447, y = 0.678, kind = "dungeon" },
    { key = "bfd", en = "Blackfathom Deeps", ko = "검은심연 나락", mapID = 1440, x = 0.165, y = 0.110, kind = "dungeon", aliases = { "검은심연의 나락" } },
    { key = "stocks", en = "The Stockade", ko = "스톰윈드 지하감옥", mapID = 1453, x = 0.516, y = 0.694, kind = "dungeon", aliases = { "지하감옥", "Stockade" } },
    { key = "excav", en = "Excavation Site: Wetlands", ko = "발굴 현장: 저습지", mapID = 1437, x = 0.478, y = 0.563, kind = "dungeon" },
    { key = "dala", en = "City of Dalaran", ko = "달라란", mapID = 1421, x = 0.696, y = 0.461, kind = "dungeon", aliases = { "Dalaran" } },
    { key = "gnomer", en = "Gnomeregan", ko = "놈리건", mapID = 1426, x = 0.177, y = 0.392, kind = "dungeon" },
    { key = "rfk", en = "Razorfen Kraul", ko = "가시덩굴 우리", mapID = 1413, x = 0.423, y = 0.899, kind = "dungeon" },
    { key = "smgy", en = "Scarlet Monastery Graveyard", ko = "붉은십자군 수도원 묘지", mapID = 1420, x = 0.826, y = 0.338, kind = "dungeon", aliases = { "붉은십자군 수도원 (묘지)" } },
    { key = "smlib", en = "Scarlet Monastery Library", ko = "붉은십자군 수도원 도서관", mapID = 1420, x = 0.826, y = 0.338, kind = "dungeon", aliases = { "붉은십자군 수도원 (도서관)" } },
    { key = "smarm", en = "Scarlet Monastery Armory", ko = "붉은십자군 수도원 무기고", mapID = 1420, x = 0.826, y = 0.338, kind = "dungeon", aliases = { "붉은십자군 수도원 (무기고)" } },
    { key = "smcath", en = "Scarlet Monastery Cathedral", ko = "붉은십자군 수도원 대성당", mapID = 1420, x = 0.826, y = 0.338, kind = "dungeon", aliases = { "붉은십자군 수도원 (대성당)" } },
    { key = "sm", en = "Scarlet Monastery", ko = "붉은십자군 수도원", mapID = 1420, x = 0.826, y = 0.338, kind = "dungeon" },
    { key = "drowned", en = "The Drowned City", ko = "가라앉은 도시", mapID = 1434, x = 0.214, y = 0.279, kind = "dungeon", aliases = { "Drowned City" } },
    { key = "rfd", en = "Razorfen Downs", ko = "가시덩굴 구릉", mapID = 1413, x = 0.508, y = 0.928, kind = "dungeon" },
    { key = "kroldok", en = "Krol'dok Stronghold", ko = "크롤도크 보루", mapID = 2548, x = 0.375, y = 0.375, kind = "dungeon" },
    { key = "ulda", en = "Uldaman", ko = "울다만", mapID = 1418, x = 0.442, y = 0.122, kind = "dungeon" },
    { key = "zf", en = "Zul'Farrak", ko = "줄파락", mapID = 1446, x = 0.390, y = 0.200, kind = "dungeon" },
    { key = "mara", en = "Maraudon", ko = "마라우돈", mapID = 1443, x = 0.292, y = 0.626, kind = "dungeon" },
    { key = "alcaz", en = "Alcaz Prison", ko = "알카즈 감옥", mapID = 1445, x = 0.750, y = 0.150, kind = "dungeon" },
    { key = "st", en = "Sunken Temple", ko = "가라앉은 사원", mapID = 1435, x = 0.699, y = 0.536, kind = "dungeon", aliases = { "아탈학카르 신전", "Temple of Atal'Hakkar" } },
    { key = "brd", en = "Blackrock Depths", ko = "검은바위 나락", mapID = 1428, x = 0.290, y = 0.380, kind = "dungeon" },
    { key = "blackmaw", en = "Blackmaw Hold", ko = "검은아귀 요새", mapID = 1447, x = 0.387, y = 0.334, kind = "dungeon" },
    { key = "scholo", en = "Scholomance", ko = "스칼로맨스", mapID = 1422, x = 0.694, y = 0.732, kind = "dungeon" },
    { key = "stratlive", en = "Stratholme - Main Gate", ko = "스트라솔름 정문", mapID = 1423, x = 0.309, y = 0.166, kind = "dungeon" },
    { key = "stratud", en = "Stratholme - Service Entrance", ko = "스트라솔름 정비용 입구", mapID = 1423, x = 0.482, y = 0.219, kind = "dungeon" },
    { key = "strat", en = "Stratholme", ko = "스트라솔름", mapID = 1423, x = 0.309, y = 0.166, kind = "dungeon" },
    { key = "dmeast", en = "Dire Maul - East", ko = "혈투의 전장 동쪽", mapID = 1444, x = 0.648, y = 0.302, kind = "dungeon", aliases = { "Dire Maul East" } },
    { key = "dmwest", en = "Dire Maul - West", ko = "혈투의 전장 서쪽", mapID = 1444, x = 0.603, y = 0.302, kind = "dungeon", aliases = { "Dire Maul West" } },
    { key = "dmnorth", en = "Dire Maul - North", ko = "혈투의 전장 북쪽", mapID = 1444, x = 0.625, y = 0.245, kind = "dungeon", aliases = { "Dire Maul North" } },
    { key = "diremaul", en = "Dire Maul", ko = "혈투의 전장", mapID = 1444, x = 0.625, y = 0.280, kind = "dungeon" },
    { key = "lbrs", en = "Lower Blackrock Spire", ko = "검은바위 첨탑 하층", mapID = 1428, x = 0.290, y = 0.380, kind = "dungeon" },
    { key = "ubrs", en = "Upper Blackrock Spire", ko = "검은바위 첨탑 상층", mapID = 1428, x = 0.290, y = 0.380, kind = "dungeon" },
    { key = "brs", en = "Blackrock Spire", ko = "검은바위 첨탑", mapID = 1428, x = 0.290, y = 0.380, kind = "dungeon" },
    { key = "shaper", en = "The Shaper's Terrace", ko = "구체자의 정원", mapID = 1449, x = 0.481, y = 0.061, kind = "dungeon", aliases = { "Shaper's Terrace" } },
    { key = "barrow-deeps", en = "The Barrow Deeps", ko = "지하굴", mapID = 1452, x = 0.498, y = 0.470, kind = "raid", aliases = { "Barrow Deeps" } },
    { key = "hyjal-summit", en = "Hyjal Summit", ko = "하이잘 정상", mapID = 2482, x = 0.898, y = 0.327, kind = "raid", aliases = { "하이잘" } },
    { key = "onyxia", en = "Onyxia's Lair", ko = "오닉시아의 둥지", mapID = 1445, x = 0.529, y = 0.776, kind = "raid", aliases = { "오닉시아" } },
    { key = "mc", en = "Molten Core", ko = "화산 심장부", mapID = 1428, x = 0.290, y = 0.380, kind = "raid" },
    { key = "bwl", en = "Blackwing Lair", ko = "검은날개 둥지", mapID = 1428, x = 0.290, y = 0.380, kind = "raid" },
    { key = "zg", en = "Zul'Gurub", ko = "줄구룹", mapID = 1434, x = 0.539, y = 0.176, kind = "raid" },
    { key = "aq20", en = "Ruins of Ahn'Qiraj", ko = "안퀴라즈 폐허", mapID = 1451, x = 0.290, y = 0.920, kind = "raid" },
    { key = "aq40", en = "Temple of Ahn'Qiraj", ko = "안퀴라즈 사원", mapID = 1451, x = 0.290, y = 0.920, kind = "raid", aliases = { "안퀴라즈" } },
    { key = "naxx", en = "Naxxramas", ko = "낙스라마스", mapID = 1423, x = 0.394, y = 0.258, kind = "raid" },
}

local DUNGEON_BY_KEY = {}
local DUNGEON_BY_TOKEN = {}

local function normToken(s)
    s = safeStr(s)
    if not s then return nil end
    s = s:lower():gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
    return s ~= "" and s or nil
end

for i = 1, #DUNGEON_LIST do
    local d = DUNGEON_LIST[i]
    DUNGEON_BY_KEY[d.key] = d
    local tokens = { d.key, d.ko, d.en }
    if type(d.aliases) == "table" then
        for j = 1, #d.aliases do tokens[#tokens + 1] = d.aliases[j] end
    end
    for j = 1, #tokens do
        local tok = normToken(tokens[j])
        if tok and not DUNGEON_BY_TOKEN[tok] then
            DUNGEON_BY_TOKEN[tok] = d
        end
    end
end

local function matchDungeonMeta(raw)
    local tok = normToken(raw)
    if not tok then return nil end
    if DUNGEON_BY_KEY[tok] then return DUNGEON_BY_KEY[tok] end
    if DUNGEON_BY_TOKEN[tok] then return DUNGEON_BY_TOKEN[tok] end
    for i = 1, #DUNGEON_LIST do
        local d = DUNGEON_LIST[i]
        local ko = normToken(d.ko)
        local en = normToken(d.en)
        if (ko and (tok:find(ko, 1, true) or ko:find(tok, 1, true)))
            or (en and (tok:find(en, 1, true) or en:find(tok, 1, true))) then
            return d
        end
        if type(d.aliases) == "table" then
            for j = 1, #d.aliases do
                local al = normToken(d.aliases[j])
                if al and (tok:find(al, 1, true) or al:find(tok, 1, true)) then
                    return d
                end
            end
        end
    end
    return nil
end

function Forever.IsSkyborne()
    if type(UnitRace) == "function" then
        local ok, _, token, raceID = pcall(UnitRace, "player")
        if ok then
            if Forever.SKYBORNE_RACE_IDS[tonumber(raceID) or 0] then return true end
            if type(token) == "string" and token:lower():find("skyborne", 1, true) then return true end
        end
    end
    return false
end

function Forever.IsNightTime()
    if type(GetGameTime) == "function" then
        local ok, hour = pcall(GetGameTime)
        hour = ok and tonumber(hour) or 12
        return hour < 6 or hour >= 20
    end
    return false
end

function Forever.ReadActiveTraitRanks()
    local ranks = {}
    if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetConfigInfo) then
        return ranks
    end
    local okId, cfgId = pcall(C_ClassTalents.GetActiveConfigID)
    if not (okId and type(cfgId) == "number" and cfgId > 0) then return ranks end
    local okCfg, cfg = pcall(C_Traits.GetConfigInfo, cfgId)
    if not (okCfg and type(cfg) == "table" and type(cfg.treeIDs) == "table") then return ranks end
    for _, treeID in ipairs(cfg.treeIDs) do
        local okN, nodes = pcall(C_Traits.GetTreeNodes, treeID)
        if okN and type(nodes) == "table" then
            for _, nodeID in ipairs(nodes) do
                local okI, info = pcall(C_Traits.GetNodeInfo, cfgId, nodeID)
                if okI and type(info) == "table" and (tonumber(info.activeRank) or 0) > 0 then
                    ranks[nodeID] = info.activeRank
                end
            end
        end
    end
    return ranks
end

function Forever.ConditionalBonus(item, ctx)
    if type(item) ~= "table" then return 0 end
    ctx = ctx or {}
    local bonus = 0
    if item.biome and ctx.biome and ctx.biome ~= "auto" and item.biome == ctx.biome then
        bonus = bonus + (tonumber(item.biomeBonus) or 0)
    end
    if item.timeOfDay and ((item.timeOfDay == "night" and ctx.night) or (item.timeOfDay == "day" and not ctx.night)) then
        bonus = bonus + (tonumber(item.timeBonus) or 0)
    end
    if item.vsCreature and ctx.creature and ctx.creature ~= "all" and item.vsCreature == ctx.creature then
        bonus = bonus + (tonumber(item.creatureBonus) or 0)
    end
    if item.skyborneBonus and ctx.skyborne then
        bonus = bonus + (tonumber(item.skyborneBonus) or 0)
    end
    return bonus
end

function Forever.IsSlotLocked(slotKey)
    local t = ns.db and ns.db.lockedSlots
    return type(t) == "table" and t[slotKey] == true
end

function Forever.SetSlotLocked(slotKey, locked)
    if not ns.db then return end
    ns.db.lockedSlots = type(ns.db.lockedSlots) == "table" and ns.db.lockedSlots or {}
    ns.db.lockedSlots[slotKey] = locked and true or nil
end

function Forever.IsBlacklistedKind(kind)
    local t = ns.db and ns.db.blacklistKinds
    return type(t) == "table" and t[kind] == true
end

function Forever.SetBlacklistKind(kind, blocked)
    if not ns.db then return end
    ns.db.blacklistKinds = type(ns.db.blacklistKinds) == "table" and ns.db.blacklistKinds or {}
    ns.db.blacklistKinds[kind] = blocked and true or nil
end

function Forever.SetCapPreset(presetKey)
    if ns.Options and type(ns.Options.SetCapPreset) == "function" then
        return ns.Options.SetCapPreset(presetKey)
    end
    local db = ns.db
    local presets = ns.Rules and ns.Rules.capPresets
    if not (db and presets and type(presetKey) == "string" and presets[presetKey]) then return false end
    if db.capPreset == presetKey then return false end
    db.capPreset = presetKey
    if ns.Score and type(ns.Score.Refresh) == "function" then ns.Score.Refresh() end
    if ns.Ranking and type(ns.Ranking.Invalidate) == "function" then ns.Ranking.Invalidate("score") end
    if Core and type(Core.Tell) == "function" then
        Core.Tell("score", "capPreset")
        Core.Tell("spec")
    end
    return true
end

function Forever.SetTankThreatShare(share)
    local db = ns.db
    share = safeNum(share) or tonumber(share)
    if not (db and share) then return false end
    share = max(0.20, min(0.80, share))
    if db.tankThreatShare == share then return false end
    db.tankThreatShare = share
    if ns.Score and type(ns.Score.Refresh) == "function" then ns.Score.Refresh() end
    if ns.Ranking and type(ns.Ranking.Invalidate) == "function" then ns.Ranking.Invalidate("score") end
    if Core and type(Core.Tell) == "function" then
        Core.Tell("score", "tankThreatShare")
        Core.Tell("spec")
    end
    return true
end

function Forever.OptimizeSet(candidatesBySlot, constraints)
    constraints = constraints or (ns.db and ns.db.optConstraints) or {}
    local minHit = tonumber(constraints.minHit) or 0
    local minDef = tonumber(constraints.minDef) or 0
    local minFire = tonumber(constraints.minFireRes) or 0
    local minNature = tonumber(constraints.minNatureRes) or 0
    local minFrost = tonumber(constraints.minFrostRes) or 0
    local minShadow = tonumber(constraints.minShadowRes) or 0
    local artisanCap = tonumber(constraints.artisanLimit) or 1
    local forcedSetID = tonumber(constraints.forcedSetID)
    local forcedSetCount = tonumber(constraints.forcedSetCount) or 0

    local slots = {}
    for slotKey, list in pairs(candidatesBySlot or {}) do
        if type(list) == "table" and #list > 0 then
            local trimmed = {}
            for i = 1, min(#list, 5) do
                local cand = list[i]
                if not (cand.sourceKind and Forever.IsBlacklistedKind(cand.sourceKind)) then
                    trimmed[#trimmed + 1] = cand
                end
            end
            if #trimmed > 0 then
                sort(trimmed, function(a, b) return (a.score or 0) > (b.score or 0) end)
                slots[#slots + 1] = { key = slotKey, list = trimmed }
            end
        end
    end
    sort(slots, function(a, b) return tostring(a.key) < tostring(b.key) end)
    local nSlots = #slots
    if nSlots == 0 then return { items = {}, score = 0, satisfied = true } end

    local suffixMax = {}
    suffixMax[nSlots + 1] = 0
    for i = nSlots, 1, -1 do
        suffixMax[i] = suffixMax[i + 1] + (slots[i].list[1].score or 0)
    end

    local bestScore, bestChoice, bestTotals, bestSatisfied = -1e12, nil, nil, false
    local cur = {}
    local visited = 0
    local MAX_NODES = 6000

    local function dfs(idx, score, hit, def, fr, nr, fzr, sr, artisan1, artisan2, setCnt)
        visited = visited + 1
        if visited > MAX_NODES then return end
        if bestSatisfied and (score + suffixMax[idx]) <= bestScore then return end
        if idx > nSlots then
            local ok = (hit >= minHit) and (def >= minDef)
                and (fr >= minFire) and (nr >= minNature) and (fzr >= minFrost) and (sr >= minShadow)
                and (not forcedSetID or setCnt >= forcedSetCount)
            if (ok and (not bestSatisfied or score > bestScore))
                or (not bestSatisfied and not ok and score > bestScore) then
                bestSatisfied = ok
                bestScore = score
                bestChoice = {}
                for k, v in pairs(cur) do bestChoice[k] = v end
                bestTotals = { hit = hit, def = def, fireRes = fr, natureRes = nr, frostRes = fzr, shadowRes = sr, setCount = setCnt }
            end
            return
        end
        local slot = slots[idx]
        for i = 1, #slot.list do
            local item = slot.list[i]
            local a1 = artisan1 + (item.artisanTier == 1 and 1 or 0)
            local a2 = artisan2 + (item.artisanTier == 2 and 1 or 0)
            if a1 <= artisanCap and a2 <= artisanCap then
                local st = item.stats or {}
                cur[slot.key] = item
                dfs(idx + 1,
                    score + (item.score or 0),
                    hit + (st.hit or 0),
                    def + (st.def or st.defSkill or 0),
                    fr + (st.fireRes or 0),
                    nr + (st.natureRes or 0),
                    fzr + (st.frostRes or 0),
                    sr + (st.shadowRes or 0),
                    a1, a2,
                    setCnt + ((forcedSetID and item.setID == forcedSetID) and 1 or 0))
            end
        end
        cur[slot.key] = nil
    end

    dfs(1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    return {
        items = bestChoice or {},
        score = bestScore > -1e11 and bestScore or 0,
        totals = bestTotals or {},
        satisfied = bestSatisfied,
    }
end

local function jsonEscape(s)
    return tostring(s or ""):gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("[\1-\31]", "")
end

local SIM_SLOT_ORDER = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }
local SIM_SLOT_TO_GROUP = {
    [1] = "HEAD", [2] = "NECK", [3] = "SHOULDER", [15] = "CLOAK", [5] = "CHEST",
    [9] = "WRIST", [10] = "HAND", [6] = "WAIST", [7] = "LEGS", [8] = "FEET",
    [11] = "FINGER", [12] = "FINGER", [13] = "TRINKET", [14] = "TRINKET",
    [16] = "MAIN1H", [17] = "OFF", [18] = "RANGED",
}

local function parseEquippedSlot(slot)
    local link = type(GetInventoryItemLink) == "function" and GetInventoryItemLink("player", slot) or nil
    if not safeStr(link) then return 0, 0, 0 end
    local a, b, _, _, _, _, c = link:match("item:(%d+):(%d*):(%d*):(%d*):(%d*):(%d*):([%-]?%d*):?(%d*)")
    return tonumber(a) or 0, tonumber(b) or 0, tonumber(c) or 0
end

local function pickBis60ForSlot(slot, usedIDs)
    local ranking = ns.Ranking
    local scoreMod = ns.Score
    if not (ranking and type(ranking.Rows) == "function" and scoreMod and type(scoreMod.Active) == "function") then
        return 0
    end
    local specIdx = scoreMod.Active()
    local gKey = SIM_SLOT_TO_GROUP[slot]
    if not gKey then return 0 end
    local ok, rows = pcall(ranking.Rows, specIdx, gKey)
    if (not ok or type(rows) ~= "table" or #rows == 0) and slot == 16 then
        ok, rows = pcall(ranking.Rows, specIdx, "MAIN2H")
    end
    if not (ok and type(rows) == "table") then return 0 end
    for i = 1, #rows do
        local row = rows[i]
        local rid = row and (row.id or (row.item and row.item.id))
        if type(rid) == "number" and rid > 0 and not usedIDs[rid] then
            usedIDs[rid] = true
            return rid
        end
    end
    return 0
end

function Forever.ExportGearJSON(mode)
    local wantBis = (mode == "bis60" or mode == "bis" or mode == "60")
    local classFile = "WARRIOR"
    if type(UnitClass) == "function" then
        local ok, _, cf = pcall(UnitClass, "player")
        if ok and safeStr(cf) then classFile = cf end
    end
    local raceFile = "Human"
    if type(UnitRace) == "function" then
        local ok, _, rf = pcall(UnitRace, "player")
        if ok and safeStr(rf) then raceFile = rf end
    end
    local level = wantBis and 60 or 60
    if not wantBis and type(UnitLevel) == "function" then
        local ok, lv = pcall(UnitLevel, "player")
        if ok and safeNum(lv) then level = lv end
    end
    local items, usedIDs = {}, {}
    for idx = 1, #SIM_SLOT_ORDER do
        local slot = SIM_SLOT_ORDER[idx]
        local id, ench, suffix = parseEquippedSlot(slot)
        if wantBis then
            local bisID = pickBis60ForSlot(slot, usedIDs)
            if bisID > 0 then
                id, ench, suffix = bisID, 0, 0
            elseif id > 0 then
                usedIDs[id] = true
            end
        end
        if id > 0 then
            items[#items + 1] = format('{"slot":%d,"id":%d,"enchant":%d,"random_suffix":%d}', slot, id, ench, suffix)
        else
            items[#items + 1] = format('{"slot":%d,"id":0,"enchant":0,"random_suffix":0}', slot)
        end
    end
    return format('{"mode":"%s","class":"%s","race":"%s","level":%d,"gear":{"items":[%s]}}',
        wantBis and "bis60" or "equipped",
        jsonEscape(classFile), jsonEscape(raceFile), tonumber(level) or 60, concat(items, ","))
end

Forever.ExportWowSimsJSON = Forever.ExportGearJSON

function Forever.SearchAuctionHouse(itemName)
    itemName = safeStr(itemName)
    if not itemName then return false end
    if C_AuctionHouse and type(C_AuctionHouse.SendBrowseQuery) == "function"
        and _G.AuctionHouseFrame and _G.AuctionHouseFrame.IsShown and _G.AuctionHouseFrame:IsShown() then
        local ok = pcall(C_AuctionHouse.SendBrowseQuery, { searchString = itemName, sorts = {}, filters = {} })
        return ok
    end
    if _G.BrowseName and _G.AuctionFrameBrowse_Search and _G.AuctionFrame and _G.AuctionFrame:IsShown() then
        pcall(_G.BrowseName.SetText, _G.BrowseName, itemName)
        pcall(_G.AuctionFrameBrowse_Search)
        return true
    end
    return false
end

-- ============================================================================
-- Market Price Lookup (Local AH -> BayzUI_Share v38 Community Price Fallback)
-- ============================================================================

local function extractCopperValue(raw)
    if isSecret(raw) then return nil end
    local n = safeNum(raw)
    if n and n > 0 then return floor(n) end
    if type(raw) == "table" then
        local u = safeNum(raw.unit) or safeNum(raw.price) or safeNum(raw.copper)
            or safeNum(raw.market) or safeNum(raw.buyout)
            or safeNum(raw.median) or safeNum(raw.mean) or safeNum(raw.avg)
            or safeNum(raw.min) or safeNum(raw[1])
        if u and u > 0 then return floor(u) end
    end
    return nil
end

local function currentMarketKey()
    local realm, faction
    if type(GetRealmName) == "function" then
        local ok, r = pcall(GetRealmName)
        if ok then realm = safeStr(r) end
    end
    if type(UnitFactionGroup) == "function" then
        local ok, f = pcall(UnitFactionGroup, "player")
        if ok then faction = safeStr(f) end
    end
    if realm and faction then return realm .. ":" .. faction end
    return nil
end

local function isCommunityPrice(res, meta)
    return (type(meta) == "table" and meta.community == true)
        or (type(res) == "table" and res.community == true)
end

function Forever.GetItemMarketPrice(itemID)
    if isSecret(itemID) then return nil, nil end
    local id = safeNum(itemID) or tonumber(itemID)
    if not id or id <= 0 then return nil, nil end
    id = floor(id)

    local commCopper = nil
    local ttReturnedCommunity = false

    -- 1. BayzUI-Bags public API (defer community fallback so fresh local sources win)
    local bagsAPI = rawget(_G, "BayzUI_BagsAPI")
    if type(bagsAPI) == "table" and type(bagsAPI.GetItemMarketPrice) == "function" then
        local ok, res, meta = pcall(bagsAPI.GetItemMarketPrice, id)
        local copper = ok and extractCopperValue(res) or nil
        if copper then
            if isCommunityPrice(res, meta) then
                commCopper = commCopper or copper
            else
                return copper, "bags"
            end
        end
    end

    -- 2. BayzUI-Tooltip public API (defer community fallback so fresh local DBs win)
    local ttAPI = rawget(_G, "BayzUI_Tooltip")
    if type(ttAPI) == "table" and type(ttAPI.GetMarketPrice) == "function" then
        local ok, res, meta = pcall(ttAPI.GetMarketPrice, id)
        local copper = ok and extractCopperValue(res) or nil
        if copper then
            if isCommunityPrice(res, meta) then
                commCopper = commCopper or copper
                ttReturnedCommunity = true
            else
                return copper, "tooltip"
            end
        end
    end

    -- 3. BayzUI_BagsDB local scan
    local bagsDB = rawget(_G, "BayzUI_BagsDB")
    if type(bagsDB) == "table" and type(bagsDB.markets) == "table" then
        local mKey = currentMarketKey()
        local market = mKey and bagsDB.markets[mKey]
        if type(market) == "table" and type(market.items) == "table" then
            local copper = extractCopperValue(market.items[id] or market.items[tostring(id)])
            if copper then return copper, "bagsDB" end
        end
        local bestCopper, bestTime = nil, -1
        for _, m in pairs(bagsDB.markets) do
            if type(m) == "table" and type(m.items) == "table" then
                local entry = m.items[id] or m.items[tostring(id)]
                local copper = extractCopperValue(entry)
                if copper then
                    local t = type(entry) == "table" and (safeNum(entry.time) or 0) or 0
                    if t >= bestTime then
                        bestTime = t
                        bestCopper = copper
                    end
                end
            end
        end
        if bestCopper then return bestCopper, "bagsDB" end
    end

    -- 4. BayzUI_TooltipDB local scan (skip if Tooltip API already superseded stale DB with community)
    if not ttReturnedCommunity then
        local ttDB = rawget(_G, "BayzUI_TooltipDB")
        if type(ttDB) == "table" and type(ttDB.auctionPrices) == "table" then
            local copper = extractCopperValue(ttDB.auctionPrices[id] or ttDB.auctionPrices[tostring(id)])
            if copper then return copper, "tooltipDB" end
        end
    end

    -- 5. Community AH Price fallback (from Bags/Tooltip API meta or BayzUI_Share v38 directly)
    if commCopper then return commCopper, "community" end
    local share = rawget(_G, "BayzUI_Share")
    if type(share) == "table" and type(share.GetCommunityPrice) == "function" then
        local ok, res = pcall(share.GetCommunityPrice, id)
        local copper = ok and extractCopperValue(res) or nil
        if copper then return copper, "community" end
    end

    return nil, nil
end

function Forever.IsTradableOrCraftable(itemID, itemRec, sourceRows)
    if isSecret(itemID) then return false end
    local id = safeNum(itemID) or tonumber(itemID)
    if not id or id <= 0 then return false end
    id = floor(id)

    -- Craftable check via CraftData
    local craftData = ns.CraftData
    if type(craftData) == "table" and type(craftData.craft) == "table" and craftData.craft[id] ~= nil then
        return true
    end

    -- Check supplied source rows (or query Sources.Of when available)
    local rows = sourceRows
    if type(rows) ~= "table" and ns.Sources and type(ns.Sources.Of) == "function" then
        local ok, fetched = pcall(ns.Sources.Of, id)
        if ok and type(fetched) == "table" then rows = fetched end
    end
    if type(rows) == "table" then
        for i = 1, #rows do
            local r = rows[i]
            if type(r) == "table" then
                local k = safeStr(r.kind)
                if k == "craft" or k == "auction" or k == "boe" or k == "world" then
                    return true
                end
            end
        end
    end

    -- BoE bind check (Enum.ItemBind.OnEquip == 2; Stats records use .bind, legacy callers may pass .bindType)
    if type(itemRec) == "table" and safeNum(itemRec.bind or itemRec.bindType) == 2 then
        return true
    end
    if C_Item and type(C_Item.GetItemInfo) == "function" then
        local ok, _, _, _, _, _, _, _, _, _, _, _, _, _, bindType = pcall(C_Item.GetItemInfo, id)
        if ok and safeNum(bindType) == 2 then return true end
    elseif type(rawget(_G, "GetItemInfo")) == "function" then
        local ok, _, _, _, _, _, _, _, _, _, _, _, _, _, bindType = pcall(_G.GetItemInfo, id)
        if ok and safeNum(bindType) == 2 then return true end
    end
    return false
end

function Forever.FormatGoldCompact(copper)
    copper = safeNum(copper)
    if not copper or copper <= 0 then return nil end
    if copper >= 1000000 then
        return format("%dg", floor(copper / 10000 + 0.5))
    elseif copper >= 10000 then
        return format("%.1fg", copper / 10000)
    elseif copper >= 100 then
        return format("%ds", floor(copper / 100))
    end
    return format("%dc", floor(copper))
end

function Forever.FormatMarketPriceBadge(itemID, itemRec, sourceRows, colored)
    if not Forever.IsTradableOrCraftable(itemID, itemRec, sourceRows) then return nil, nil, nil end
    local copper, src = Forever.GetItemMarketPrice(itemID)
    if not copper or copper <= 0 then return nil, nil, nil end
    local goldTxt = Forever.FormatGoldCompact(copper)
    if not goldTxt then return nil, nil, nil end
    if src == "community" then
        local tag = textT("공유", "Share")
        if colored then
            return "|cffffd35f" .. goldTxt .. "|r |cff7adad4(" .. tag .. ")|r", copper, src
        end
        return goldTxt .. " (" .. tag .. ")", copper, src
    end
    if colored then
        return "|cffffd35f" .. goldTxt .. "|r", copper, src
    end
    return goldTxt, copper, src
end

function Forever.CurrentInstanceName()
    if type(GetInstanceInfo) ~= "function" then return nil end
    local ok, name, instType = pcall(GetInstanceInfo)
    if ok and safeStr(name) and (instType == "party" or instType == "raid") then
        return name
    end
    return nil
end

-- ============================================================================
-- Wishlist Ecosystem API (cached, reactive, cross-addon safe)
-- ============================================================================

local wishlistListeners = {}
local wishlistCache = nil
local wishlistSig = nil
local wishlistTellCount = 0
local refreshDockIfShown
local refreshWishlistModalIfShown

local function collectRawWishIDs()
    local ids = {}
    local raw = ns.db and ns.db.reviewWishes
    if type(raw) ~= "table" then return ids end
    local guid = ns.player and safeStr(ns.player.guid)
    if guid and type(raw[guid]) == "table" then
        for id, on in pairs(raw[guid]) do
            local n = safeNum(id)
            if n and on == true then ids[n] = true end
        end
    end
    for id, on in pairs(raw) do
        local n = safeNum(id)
        if n and on == true then ids[n] = true end
    end
    return ids
end

local function wishlistFingerprint(ids)
    local keys = {}
    for id in pairs(ids) do keys[#keys + 1] = id end
    sort(keys)
    local specTag = ""
    if ns.Score and type(ns.Score.Active) == "function" then
        local ok, sp = pcall(ns.Score.Active)
        if ok and sp then specTag = tostring(sp) end
    end
    return (isKoLocale() and "ko|" or "en|") .. specTag .. "|" .. concat(keys, ",")
end

local function activeSpecName()
    local class = ns.viewClass or (ns.player and ns.player.class)
    if not (class and ns.Rules and type(ns.Rules.Spec) == "function") then return "" end
    local idx = 1
    if ns.Score and type(ns.Score.Active) == "function" then
        local ok, active = pcall(ns.Score.Active)
        if ok and safeNum(active) then idx = active end
    end
    local spec = ns.Rules.Spec(class, idx)
    if type(spec) == "table" then
        return textT(spec.ko or spec.en or "", spec.en or spec.ko or "")
    end
    return ""
end

local function resolveItemInfo(id)
    local name, icon, quality, equipLoc, link
    local cat = rawget(_G, "BayzUICatalogV1")
    if type(cat) == "table" then
        if type(cat.name) == "function" then
            local ok, n = pcall(cat.name, id)
            if ok and safeStr(n) then name = n end
        end
        if type(cat.info) == "function" then
            local ok, n, lk, q, _, _, _, _, _, loc, tex = pcall(cat.info, id)
            if ok then
                if not name and safeStr(n) then name = n end
                if safeStr(lk) then link = lk end
                if safeNum(q) then quality = q end
                if safeStr(loc) then equipLoc = loc end
                if safeNum(tex) or safeStr(tex) then icon = tex end
            end
        end
    end
    if ns.Stats and type(ns.Stats.Item) == "function" then
        local ok, rec = pcall(ns.Stats.Item, id, false)
        if ok and type(rec) == "table" then
            if not name and safeStr(rec.name) then name = rec.name end
            if not link and safeStr(rec.link) then link = rec.link end
            if not quality and safeNum(rec.quality) then quality = rec.quality end
            if not equipLoc and safeStr(rec.equipLoc) then equipLoc = rec.equipLoc end
            if not icon and (safeNum(rec.icon) or safeStr(rec.icon)) then icon = rec.icon end
        end
    end
    if not name and isKoLocale() and type(ns.NamesKO) == "table" and safeStr(ns.NamesKO[id]) then
        name = ns.NamesKO[id]
    end
    if not name and C_Item and type(C_Item.GetItemNameByID) == "function" then
        local ok, n = pcall(C_Item.GetItemNameByID, id)
        if ok and safeStr(n) then name = n end
    end
    if (not equipLoc or not icon) and C_Item and type(C_Item.GetItemInfoInstant) == "function" then
        local ok, _, _, _, loc, tex = pcall(C_Item.GetItemInfoInstant, id)
        if ok then
            if not equipLoc and safeStr(loc) then equipLoc = loc end
            if not icon and (safeNum(tex) or safeStr(tex)) then icon = tex end
        end
    end
    if not icon and C_Item and type(C_Item.GetItemIconByID) == "function" then
        local ok, tex = pcall(C_Item.GetItemIconByID, id)
        if ok and (safeNum(tex) or safeStr(tex)) then icon = tex end
    end
    local slot = ""
    if equipLoc then
        if ns.Rules and type(ns.Rules.GroupsOf) == "function" then
            local ok, grpKey = pcall(ns.Rules.GroupsOf, equipLoc)
            if ok and safeStr(grpKey) then
                slot = grpKey
            end
        end
        if slot == "" then slot = equipLoc end
    end
    return name or ("#" .. id), icon or 134400, quality or 1, slot, link
end

local function normalizeCoord(v)
    v = safeNum(v)
    if not v then return nil end
    if v > 1 then v = v / 100 end
    if v < 0 or v > 1 then return nil end
    return v
end

local function projectNpcSpawn(npcID)
    npcID = safeNum(npcID)
    if not npcID then return nil, nil, nil end
    local api = rawget(_G, "BayzUIMapFinderAPI")
    if type(api) ~= "table" or type(api.EntityIndex) ~= "function" then return nil, nil, nil end
    local okIdx, index = pcall(api.EntityIndex)
    if not (okIdx and type(index) == "table" and type(index.npc) == "table") then return nil, nil, nil end
    local entity = index.npc[npcID]
    local sp = type(entity) == "table" and type(entity.spawns) == "table" and entity.spawns[1] or nil
    if type(sp) ~= "table" then return nil, nil, nil end
    if type(api.ProjectSpawn) == "function" then
        local okP, mID, mx, my = pcall(api.ProjectSpawn, sp)
        if okP and safeNum(mID) and normalizeCoord(mx) and normalizeCoord(my) then
            return mID, normalizeCoord(mx), normalizeCoord(my)
        end
    end
    local cont = safeNum(sp[1] or sp.c)
    local wx = safeNum(sp[2] or sp.x)
    local wy = safeNum(sp[3] or sp.y)
    if cont and wx and wy and C_Map and type(C_Map.GetMapPosFromWorldPos) == "function" then
        local okW, uiMapID, pos = pcall(C_Map.GetMapPosFromWorldPos, cont, { x = wx, y = wy })
        if okW and safeNum(uiMapID) and type(pos) == "table" then
            local mx, my = normalizeCoord(pos.x), normalizeCoord(pos.y)
            if mx and my then return uiMapID, mx, my end
        end
    end
    return nil, nil, nil
end

local function resolveCraftSpellID(id, rows)
    if type(rows) == "table" then
        for i = 1, #rows do
            local row = rows[i]
            if type(row) == "table" and row.kind == "craft" then
                local sp = safeNum(row.spell or row.spellID)
                if sp then return sp end
            end
        end
    end
    local craftData = ns.CraftData
    if type(craftData) == "table" and type(craftData.craft) == "table" then
        local entry = craftData.craft[id]
        if type(entry) == "table" then
            local sp = safeNum(entry.spell or entry.spellID)
            if sp then return sp end
            if type(entry[1]) == "table" then
                local sp1 = safeNum(entry[1].spell or entry[1].spellID)
                if sp1 then return sp1 end
            end
        end
    end
    return nil
end

local function buildWishlistEntry(id, specLabel)
    local name, icon, quality, slot, link = resolveItemInfo(id)
    local rows = ns.Sources and type(ns.Sources.Of) == "function" and ns.Sources.Of(id) or nil
    local primary
    if type(rows) == "table" and #rows > 0 then
        if ns.Sources and type(ns.Sources.Primary) == "function" then
            local okP, p = pcall(ns.Sources.Primary, rows)
            if okP and type(p) == "table" then primary = p end
        end
        primary = primary or rows[1]
    end

    local sourceText = ""
    if primary and ns.Sources and type(ns.Sources.Text) == "table" and type(ns.Sources.Text.Compact) == "function" then
        local okT, s = pcall(ns.Sources.Text.Compact, primary, id)
        if okT and safeStr(s) then sourceText = s end
    end

    local rawDungeon, boss, kind
    local mapID, x, y
    local dungeonMeta

    if type(primary) == "table" then
        kind = safeStr(primary.kind) or "drop"
        rawDungeon = safeStr(primary.inst) or safeStr(primary.place) or safeStr(primary.zone)
        if ns.Sources and type(ns.Sources.Text) == "table" and type(ns.Sources.Text.Boss) == "function" then
            local okB, b = pcall(ns.Sources.Text.Boss, primary)
            if okB and safeStr(b) then boss = b end
        end
        if not boss then boss = safeStr(primary.boss) end
        if sourceText == "" then
            if rawDungeon and boss and rawDungeon ~= boss then
                sourceText = rawDungeon .. " - " .. boss
            else
                sourceText = rawDungeon or boss or ""
            end
        end
        if rawDungeon then dungeonMeta = matchDungeonMeta(rawDungeon) end

        -- Direct coordinates on row (if provided)
        local rowMap = safeNum(primary.mapID or primary.uiMapID)
        local rowX, rowY = normalizeCoord(primary.x), normalizeCoord(primary.y)
        if rowMap and rowX and rowY then
            mapID, x, y = rowMap, rowX, rowY
        end

        -- Dungeon entrance takes priority for instance drops so Smart Travel routes to the portal
        if not mapID and dungeonMeta then
            mapID, x, y = dungeonMeta.mapID, dungeonMeta.x, dungeonMeta.y
            kind = dungeonMeta.kind or kind
        end

        -- Outdoor NPC / vendor / world boss spawn via MapFinder EntityIndex
        if not mapID then
            local npcID = safeNum(primary.creature or primary.npc)
            if npcID then
                mapID, x, y = projectNpcSpawn(npcID)
            end
        end
    end

    -- Scan remaining rows for dungeon/coords if primary lacked them
    if type(rows) == "table" and (not dungeonMeta or not mapID) then
        for i = 1, #rows do
            local r = rows[i]
            if type(r) == "table" then
                if not dungeonMeta then
                    local cand = safeStr(r.inst) or safeStr(r.place) or safeStr(r.zone)
                    if cand then
                        local dm = matchDungeonMeta(cand)
                        if dm then
                            dungeonMeta = dm
                            if not rawDungeon then rawDungeon = cand end
                        end
                    end
                end
                if not mapID then
                    local rm = safeNum(r.mapID or r.uiMapID)
                    local rx, ry = normalizeCoord(r.x), normalizeCoord(r.y)
                    if rm and rx and ry then
                        mapID, x, y = rm, rx, ry
                    elseif dungeonMeta then
                        mapID, x, y = dungeonMeta.mapID, dungeonMeta.x, dungeonMeta.y
                    else
                        local npcID = safeNum(r.creature or r.npc)
                        if npcID then
                            mapID, x, y = projectNpcSpawn(npcID)
                        end
                    end
                end
            end
        end
    end

    local craftSpellID = resolveCraftSpellID(id, rows)
    if craftSpellID and not kind then kind = "craft" end

    local dungeonName
    if dungeonMeta then
        dungeonName = isKoLocale() and dungeonMeta.ko or dungeonMeta.en
    elseif rawDungeon then
        dungeonName = rawDungeon
    end

    return {
        itemID = id,
        name = name,
        spec = specLabel,
        slot = slot,
        sourceText = sourceText,
        dungeon = dungeonName,
        dungeonKey = dungeonMeta and dungeonMeta.key or (rawDungeon and normToken(rawDungeon) or nil),
        dungeonKo = dungeonMeta and dungeonMeta.ko or rawDungeon,
        dungeonEn = dungeonMeta and dungeonMeta.en or nil,
        boss = boss,
        mapID = mapID,
        x = x,
        y = y,
        craftSpellID = craftSpellID,
        kind = kind or (dungeonMeta and dungeonMeta.kind) or "drop",
        icon = icon,
        quality = quality,
        link = link,
    }
end

local function invalidateWishlistCache()
    wishlistCache = nil
    wishlistSig = nil
end

function Forever.NotifyWishlistChanged(itemID, state)
    invalidateWishlistCache()
    local snapshot = (#wishlistListeners > 0) and Forever.GetWishlist() or nil
    for i = 1, #wishlistListeners do
        local cb = wishlistListeners[i]
        if type(cb) == "function" then
            pcall(cb, itemID, state, snapshot)
        end
    end
    if refreshWishlistModalIfShown then refreshWishlistModalIfShown() end
    if refreshDockIfShown then refreshDockIfShown() end
end

function Forever.IsWishlisted(itemID)
    if isSecret(itemID) then return false end
    local id = type(itemID) == "number" and itemID or tonumber(itemID)
    if not id then return false end
    if type(ns.IsReviewWish) == "function" and ns.IsReviewWish(id) then return true end
    local raw = ns.db and ns.db.reviewWishes
    if type(raw) ~= "table" then return false end
    local guid = ns.player and safeStr(ns.player.guid)
    if guid and type(raw[guid]) == "table" and raw[guid][id] == true then return true end
    return raw[id] == true
end

function Forever.GetWishlist()
    local ids = collectRawWishIDs()
    local sig = wishlistFingerprint(ids)
    if wishlistCache and wishlistSig == sig then
        return wishlistCache
    end
    local specLabel = activeSpecName()
    local out = {}
    for id in pairs(ids) do
        out[id] = buildWishlistEntry(id, specLabel)
    end
    wishlistCache = out
    wishlistSig = sig
    return out
end

local function entryMatchesDungeon(entry, queryTok, queryMeta)
    if type(entry) ~= "table" then return false end
    if queryMeta and entry.dungeonKey then
        if entry.dungeonKey == queryMeta.key then return true end
        -- Wing matching (e.g., Scarlet Monastery matches smgy/smlib/smarm/smcath, Dire Maul matches dmeast/dmwest/dmnorth, Stratholme matches stratlive/stratud)
        if queryMeta.key == "sm" and entry.dungeonKey:sub(1, 2) == "sm" then return true end
        if queryMeta.key == "diremaul" and (entry.dungeonKey == "dmeast" or entry.dungeonKey == "dmwest" or entry.dungeonKey == "dmnorth") then return true end
        if queryMeta.key == "strat" and entry.dungeonKey:sub(1, 5) == "strat" then return true end
        if queryMeta.key == "brs" and (entry.dungeonKey == "lbrs" or entry.dungeonKey == "ubrs") then return true end
    end
    if not queryTok then return false end
    local fields = { entry.dungeonKey, entry.dungeon, entry.dungeonKo, entry.dungeonEn, entry.sourceText }
    for i = 1, #fields do
        local ft = normToken(fields[i])
        if ft and (ft == queryTok or ft:find(queryTok, 1, true) or queryTok:find(ft, 1, true)) then
            return true
        end
    end
    if queryMeta then
        local qKo, qEn = normToken(queryMeta.ko), normToken(queryMeta.en)
        for i = 1, #fields do
            local ft = normToken(fields[i])
            if ft then
                if qKo and (ft:find(qKo, 1, true) or qKo:find(ft, 1, true)) then return true end
                if qEn and (ft:find(qEn, 1, true) or qEn:find(ft, 1, true)) then return true end
            end
        end
    end
    return false
end

function Forever.GetWishlistByDungeon(dungeonKeyOrName)
    local queryTok = normToken(dungeonKeyOrName)
    if not queryTok then return {} end
    local queryMeta = matchDungeonMeta(queryTok)
    local all = Forever.GetWishlist()
    local list = {}
    for _, entry in pairs(all) do
        if entryMatchesDungeon(entry, queryTok, queryMeta) then
            list[#list + 1] = entry
        end
    end
    sort(list, function(a, b)
        if a.name ~= b.name then return tostring(a.name) < tostring(b.name) end
        return (a.itemID or 0) < (b.itemID or 0)
    end)
    return list
end

function Forever.GetWishlistDungeonCounts()
    local all = Forever.GetWishlist()
    local counts = {}
    for _, entry in pairs(all) do
        local dk = entry.dungeonKey
        if dk and dk ~= "" then
            local bucket = counts[dk]
            if not bucket then
                bucket = { count = 0, items = {} }
                counts[dk] = bucket
            end
            bucket.count = bucket.count + 1
            bucket.items[#bucket.items + 1] = entry
        end
    end
    for _, bucket in pairs(counts) do
        sort(bucket.items, function(a, b)
            if a.name ~= b.name then return tostring(a.name) < tostring(b.name) end
            return (a.itemID or 0) < (b.itemID or 0)
        end)
    end
    return counts
end

function Forever.GetWishlistPins()
    local all = Forever.GetWishlist()
    local pins = {}
    for _, entry in pairs(all) do
        if safeNum(entry.mapID) and normalizeCoord(entry.x) and normalizeCoord(entry.y) then
            local label = entry.name or ("#" .. tostring(entry.itemID))
            if safeStr(entry.sourceText) then
                label = label .. " (" .. entry.sourceText .. ")"
            elseif safeStr(entry.dungeon) then
                label = label .. " (" .. entry.dungeon .. ")"
            end
            pins[#pins + 1] = {
                itemID = entry.itemID,
                name = entry.name,
                label = label,
                mapID = entry.mapID,
                x = entry.x,
                y = entry.y,
                kind = entry.kind or "drop",
            }
        end
    end
    sort(pins, function(a, b)
        if a.mapID ~= b.mapID then return a.mapID < b.mapID end
        if a.name ~= b.name then return tostring(a.name) < tostring(b.name) end
        return (a.itemID or 0) < (b.itemID or 0)
    end)
    return pins
end

function Forever.OnWishlistChanged(cb)
    if type(cb) ~= "function" then return nil end
    for i = 1, #wishlistListeners do
        if wishlistListeners[i] == cb then
            return function()
                for j = #wishlistListeners, 1, -1 do
                    if wishlistListeners[j] == cb then
                        table.remove(wishlistListeners, j)
                    end
                end
            end
        end
    end
    wishlistListeners[#wishlistListeners + 1] = cb
    return function()
        for j = #wishlistListeners, 1, -1 do
            if wishlistListeners[j] == cb then
                table.remove(wishlistListeners, j)
            end
        end
    end
end

function Forever.RemoveWish(itemID)
    local id = safeNum(itemID) or tonumber(itemID)
    if not id then return false end
    local was = Forever.IsWishlisted(id)
    if not was then return false end
    local beforeCount = wishlistTellCount
    if ns.Compare and type(ns.Compare.SetWish) == "function" then
        ns.Compare.SetWish(id, false)
    end
    local raw = ns.db and ns.db.reviewWishes
    if type(raw) == "table" then
        local guid = ns.player and safeStr(ns.player.guid)
        if guid and type(raw[guid]) == "table" then raw[guid][id] = nil end
        if raw[id] then raw[id] = nil end
    end
    if wishlistTellCount == beforeCount then
        Forever.NotifyWishlistChanged(id, false)
    end
    return true
end

function Forever.TravelToWishlistItem(entry)
    if not isSecret(entry) and type(entry) == "number" then
        local wl = Forever.GetWishlist()
        entry = (wl and wl[entry]) or buildWishlistEntry(entry, activeSpecName())
    end
    if type(entry) ~= "table" then return false end
    local label = entry.name or ("#" .. tostring(entry.itemID or ""))
    if safeStr(entry.dungeon) then
        label = entry.dungeon .. ": " .. label
    elseif safeStr(entry.sourceText) then
        label = entry.sourceText .. ": " .. label
    end
    local mapID, x, y = safeNum(entry.mapID), normalizeCoord(entry.x), normalizeCoord(entry.y)
    if mapID and x and y then
        local mf = rawget(_G, "BayzUIMapFinderAPI")
        if type(mf) == "table" and type(mf.PlanSmartRoute) == "function" then
            local ok, res = pcall(mf.PlanSmartRoute, mapID, x, y, label, { source = "BayzUI - Best Gear" })
            if ok and res == true then return true end
        end
        local setOk = false
        if type(C_Map) == "table" and type(rawget(C_Map, "SetUserWaypoint")) == "function"
            and type(rawget(_G, "UiMapPoint")) == "table" and type(rawget(_G.UiMapPoint, "CreateFromCoordinates")) == "function" then
            local canSet = true
            if type(rawget(C_Map, "CanSetUserWaypointOnMap")) == "function" then
                local okC, allowed = pcall(C_Map.CanSetUserWaypointOnMap, mapID)
                if okC and allowed == false then canSet = false end
            end
            if canSet then
                local okPt, pt = pcall(_G.UiMapPoint.CreateFromCoordinates, mapID, x, y)
                if okPt and pt then
                    local okSet = pcall(C_Map.SetUserWaypoint, pt)
                    if okSet then
                        setOk = true
                        local st = rawget(_G, "C_SuperTrack")
                        if type(st) == "table" and type(rawget(st, "SetSuperTrackedUserWaypoint")) == "function" then
                            pcall(st.SetSuperTrackedUserWaypoint, true)
                        end
                    end
                end
            end
        end
        local fm = rawget(_G, "BayzUI_FlightMapAPI")
        local arrowLabel = label
        if type(fm) == "table" and type(fm.PlanTrip) == "function" then
            local ok, trip = pcall(fm.PlanTrip, mapID, x, y, label, { source = "BayzUI - Best Gear" })
            if ok and type(trip) == "table" and type(trip.nodeName) == "string" and trip.nodeName ~= "" then
                local shortNode = trip.nodeName:match("^([^,]+)") or trip.nodeName
                local notice = (GetLocale and GetLocale() == "koKR")
                    and ("✈ 추천 비행: " .. shortNode) or ("✈ Recommended Flight: " .. shortNode)
                arrowLabel = (label and (label .. "\n|cffffd240" .. notice .. "|r")) or ("|cffffd240" .. notice .. "|r")
            end
        end
        if setOk then
            local arrow = rawget(_G, "BayzUI_WaypointArrow")
            if type(arrow) == "table" then
                if type(arrow.SetLabel) == "function" and arrowLabel then pcall(arrow.SetLabel, arrowLabel, "BayzUI - Best Gear") end
                if type(arrow.Refresh) == "function" then pcall(arrow.Refresh) end
            end
            return true
        end
    end
    if type(ns.OpenInMapFinder) == "function" and safeNum(entry.itemID) then
        local ok, opened = pcall(ns.OpenInMapFinder, ns, entry.itemID, nil, entry.link)
        if ok and opened then return true end
    end
    local slash = rawget(_G, "SlashCmdList")
    if type(slash) == "table" and type(slash.BAYZUIMAPFINDER) == "function" then
        local query = safeStr(entry.boss) or safeStr(entry.dungeon) or (safeStr(entry.name) and ("I " .. entry.name))
        if query then
            local ok = pcall(slash.BAYZUIMAPFINDER, query)
            if ok then return true end
        end
    end
    return false
end

function Forever.OpenCraftRecipe(itemID)
    local id = safeNum(itemID) or tonumber(itemID)
    if not id then return false end
    local prof = rawget(_G, "BayzUI_ProfessionsAPI")
    if type(prof) ~= "table" and not inCombat() and C_AddOns and type(C_AddOns.LoadAddOn) == "function" then
        pcall(C_AddOns.LoadAddOn, "BayzUI-Professions")
        prof = rawget(_G, "BayzUI_ProfessionsAPI")
    end
    if type(prof) == "table" and type(prof.OpenRecipeForItem) == "function" then
        local ok, opened = pcall(prof.OpenRecipeForItem, id, true)
        return ok and opened ~= false
    end
    if _G.DEFAULT_CHAT_FRAME then
        _G.DEFAULT_CHAT_FRAME:AddMessage("|cffF1BD57BayzUI - Best Gear|r: " .. textT(
            "전문기술 제작법을 열려면 BayzUI - Professions 애드온이 필요합니다.",
            "Install or enable BayzUI - Professions to open crafting recipes."))
    end
    return false
end

function Forever.SortedWishlist(currentInst)
    local all = Forever.GetWishlist()
    currentInst = safeStr(currentInst) or Forever.CurrentInstanceName()
    local instTok = normToken(currentInst)
    local instMeta = instTok and matchDungeonMeta(instTok) or nil
    local out = {}
    for id, entry in pairs(all) do
        local here = false
        if instTok then
            here = entryMatchesDungeon(entry, instTok, instMeta)
        end
        out[#out + 1] = {
            id = id,
            itemID = id,
            name = entry.name,
            icon = entry.icon,
            quality = entry.quality,
            link = entry.link,
            inCurrentDungeon = here,
            source = entry.sourceText or "",
            sourceText = entry.sourceText or "",
            dungeon = entry.dungeon,
            boss = entry.boss,
            mapID = entry.mapID,
            x = entry.x,
            y = entry.y,
            craftSpellID = entry.craftSpellID,
            kind = entry.kind,
        }
    end
    sort(out, function(a, b)
        if a.inCurrentDungeon ~= b.inCurrentDungeon then return a.inCurrentDungeon end
        if a.name ~= b.name then return tostring(a.name) < tostring(b.name) end
        return (a.id or 0) < (b.id or 0)
    end)
    return out
end

-- A wished item says "received" only when it is the player's own. A roll for it, or somebody else getting it, says that
-- it dropped, once for each drop: every further line about the same item keeps it quiet.
local SAME_DROP = 300
local wishDrop, wishMine = {}, {}
local function wishToast(id, mine)
    local t = type(GetTime) == "function" and GetTime() or 0
    local last = wishDrop[id]
    wishDrop[id] = t
    if mine then
        if wishMine[id] and t - wishMine[id] < 2 then return false end
        wishMine[id] = t
    elseif last and t - last < SAME_DROP then
        return false
    end
    local words = mine and textT("|cffff8000[위시리스트 획득!]|r %s", "|cffff8000[Wishlist item received!]|r %s")
        or textT("|cffff8000[위시리스트 아이템 나옴]|r %s", "|cffff8000[Wishlist item dropped]|r %s")
    local text = format(words, tostring(resolveItemInfo(id)))
    if _G.UIErrorsFrame and type(_G.UIErrorsFrame.AddMessage) == "function" then
        pcall(_G.UIErrorsFrame.AddMessage, _G.UIErrorsFrame, text, 1, 0.55, 0.12)
    end
    if _G.DEFAULT_CHAT_FRAME then _G.DEFAULT_CHAT_FRAME:AddMessage(text) end
    if type(PlaySound) == "function" then pcall(PlaySound, 888) end
    return true
end

function Forever.OnLootChat(msg)
    msg = safeStr(msg)
    local Log = ns.RollLog
    if not (msg and Log and Log.ReadLoot) then return false end
    local kind, id, me = Log.ReadLoot(msg)
    if not (kind and id and Forever.IsWishlisted(id)) then return false end
    return wishToast(id, me and (kind == "got" or kind == "handed"))
end

function Forever.OnLootRoll(rollID)
    local get = rawget(_G, "GetLootRollItemLink")
    if type(get) ~= "function" then return false end
    local ok, link = pcall(get, rollID)
    link = ok and safeStr(link) or nil
    local id = link and tonumber(link:match("item:(%d+)"))
    return id ~= nil and Forever.IsWishlisted(id) and wishToast(id, false) or false
end

function Forever.InspectMouseover()
    if inCombat() then return false end
    if type(UnitExists) == "function" and UnitExists("mouseover") and type(CanInspect) == "function" and CanInspect("mouseover") then
        if type(InspectUnit) == "function" then
            pcall(InspectUnit, "mouseover")
            return true
        elseif type(NotifyInspect) == "function" then
            pcall(NotifyInspect, "mouseover")
            return true
        end
    end
    return false
end

-- Expose Clean Public Ecosystem API on BayzUI_BestGear (ns)
ns.IsWishlisted = Forever.IsWishlisted
ns.GetWishlist = Forever.GetWishlist
ns.GetWishlistByDungeon = Forever.GetWishlistByDungeon
ns.GetWishlistDungeonCounts = Forever.GetWishlistDungeonCounts
ns.GetWishlistPins = Forever.GetWishlistPins
ns.OnWishlistChanged = Forever.OnWishlistChanged
ns.GetItemMarketPrice = Forever.GetItemMarketPrice
ns.FormatMarketPriceBadge = Forever.FormatMarketPriceBadge
if type(ns.GetRecommendedEnchant) ~= "function" then
    ns.GetRecommendedEnchant = function(slotID)
        if ns.Recommend and type(ns.Recommend.ForSlot) == "function" then
            return ns.Recommend.ForSlot(slotID)
        end
        return nil
    end
end

local pub = rawget(_G, "BayzUI_BestGear")
if type(pub) == "table" and pub ~= ns then
    pub.IsWishlisted = ns.IsWishlisted
    pub.GetWishlist = ns.GetWishlist
    pub.GetWishlistByDungeon = ns.GetWishlistByDungeon
    pub.GetWishlistDungeonCounts = ns.GetWishlistDungeonCounts
    pub.GetWishlistPins = ns.GetWishlistPins
    pub.OnWishlistChanged = ns.OnWishlistChanged
    pub.GetRecommendedEnchant = ns.GetRecommendedEnchant
    pub.SlotHasEnchantGain = ns.SlotHasEnchantGain
    pub.GetItemMarketPrice = ns.GetItemMarketPrice
    pub.FormatMarketPriceBadge = ns.FormatMarketPriceBadge
end

-- ============================================================================
-- BayzUILook / BayzUISettings-Standard UI Helpers (zero Blizzard templates)
-- ============================================================================

local ACCENT = { 1.00, 0.83, 0.37 }
local ADDON_ICON = "Interface\\AddOns\\BayzUI-BestGear\\Media\\icon"

local FALLBACK_TONES = {
    steel = { 0.220, 0.318, 0.380, 0.125, 0.173, 0.212, 0.94, 0.96, 0.98 },
    gold  = { 0.898, 0.690, 0.290, 0.212, 0.165, 0.094, 0.98, 0.88, 0.62 },
    green = { 0.290, 0.720, 0.440, 0.098, 0.200, 0.125, 0.94, 0.98, 0.94 },
    red   = { 0.878, 0.388, 0.361, 0.227, 0.110, 0.118, 1.00, 0.94, 0.94 },
    teal  = { 0.280, 0.710, 0.680, 0.090, 0.195, 0.205, 0.90, 0.98, 0.98 },
}

local QUALITY_COLORS = {
    [0] = { 0.62, 0.62, 0.62 },
    [1] = { 1.00, 1.00, 1.00 },
    [2] = { 0.12, 1.00, 0.00 },
    [3] = { 0.25, 0.62, 1.00 },
    [4] = { 0.76, 0.40, 1.00 },
    [5] = { 1.00, 0.50, 0.00 },
}

local function qualityRGB(q)
    if type(GetItemQualityColor) == "function" and safeNum(q) then
        local ok, r, g, b = pcall(GetItemQualityColor, q)
        if ok and safeNum(r) and safeNum(g) and safeNum(b) then return r, g, b end
    end
    local c = QUALITY_COLORS[q or 1] or QUALITY_COLORS[1]
    return c[1], c[2], c[3]
end

local function lookLib()
    local lib = rawget(_G, "BayzUILook")
    return type(lib) == "table" and lib or nil
end

local function styleOutline(fs)
    local look = lookLib()
    if look and type(look.Text) == "function" then
        if pcall(look.Text, fs, "outline") then return end
    end
    if fs.GetFont and fs.SetFont then
        local p, sz, fl = fs:GetFont()
        if p and sz and not (fl or ""):find("OUTLINE", 1, true) then
            pcall(fs.SetFont, fs, p, sz, "OUTLINE")
        end
    end
end

local function addSpecialFrame(name)
    local list = rawget(_G, "UISpecialFrames")
    if type(list) ~= "table" or not safeStr(name) then return end
    for i = 1, #list do
        if list[i] == name then return end
    end
    list[#list + 1] = name
end

local function createLookButton(parent, w, h, labelText, toneName, iconKey)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(w, h)
    btn:EnableMouse(true)

    local lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetJustifyH("CENTER")
    lbl:SetJustifyV("MIDDLE")
    lbl:SetPoint("LEFT", btn, "LEFT", 6, 0)
    lbl:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
    lbl:SetText(labelText or "")
    styleOutline(lbl)
    btn.label = lbl

    local look = lookLib()
    local toneKey = toneName or "steel"
    local toneMap = { steel = "gray", gold = "orange", teal = "blue", green = "green", red = "red", blue = "blue", purple = "purple" }
    local hl = btn:CreateTexture(nil, "ARTWORK")
    hl:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(1, 1, 1, 0.14)
    hl:Hide()
    btn._hl = hl

    if look and type(look.Plate) == "function" then
        local mappedTone = toneMap[toneKey] or "gray"
        btn.plate = look.Plate(btn, mappedTone)
        if toneKey == "teal" and btn.plate and btn.plate.rim and btn.plate.face then
            local tc = FALLBACK_TONES.teal
            btn.plate.rim:SetColorTexture(tc[1], tc[2], tc[3], 1)
            btn.plate.face:SetColorTexture(tc[4], tc[5], tc[6], 1)
            lbl:SetTextColor(tc[7], tc[8], tc[9])
        elseif toneKey == "gold" then
            lbl:SetTextColor(0.98, 0.88, 0.62)
        elseif toneKey == "red" then
            lbl:SetTextColor(1.0, 0.96, 0.95)
        elseif toneKey == "green" then
            lbl:SetTextColor(0.75, 0.96, 0.82)
        end
    else
        local c = FALLBACK_TONES[toneKey] or FALLBACK_TONES.steel
        local rim = btn:CreateTexture(nil, "BACKGROUND")
        rim:SetAllPoints(btn)
        rim:SetColorTexture(c[1], c[2], c[3], 1)
        local face = btn:CreateTexture(nil, "BORDER")
        face:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
        face:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
        face:SetColorTexture(c[4], c[5], c[6], 1)
        btn._rim, btn._face = rim, face
        lbl:SetTextColor(c[7], c[8], c[9])
    end

    local function snapshotLabelPoints(self)
        local pts = {}
        local n = self.label.GetNumPoints and self.label:GetNumPoints() or 0
        for i = 1, n do
            local pt, rel, relPt, x, y = self.label:GetPoint(i)
            if pt then
                pts[#pts + 1] = { pt, rel or self, relPt or pt, x or 0, y or 0 }
            end
        end
        if #pts == 0 then
            pts[1] = { "LEFT", self, "LEFT", 6, 0 }
            pts[2] = { "RIGHT", self, "RIGHT", -6, 0 }
        end
        return pts
    end

    local function setPressed(self, down)
        local face = (self.plate and self.plate.face) or self._face
        if face and face.SetAlpha then face:SetAlpha(down and 0.68 or 1) end
        if look and type(look.ControlState) == "function" then
            pcall(look.ControlState, self, down)
        end
        if not self._baseLabelPts then
            self._baseLabelPts = snapshotLabelPoints(self)
        end
        local dy = down and -1 or 0
        self.label:ClearAllPoints()
        for i = 1, #self._baseLabelPts do
            local p = self._baseLabelPts[i]
            self.label:SetPoint(p[1], p[2], p[3], p[4], p[5] + dy)
        end
    end
    btn:SetScript("OnEnter", function(self)
        if not self._disabled then self._hl:Show() end
    end)
    btn:SetScript("OnLeave", function(self)
        self._hl:Hide()
        if self._pressed then
            self._pressed = nil
            setPressed(self, false)
        end
    end)
    btn:SetScript("OnMouseDown", function(self)
        if self._disabled then return end
        self._pressed = true
        setPressed(self, true)
    end)
    btn:SetScript("OnMouseUp", function(self)
        if self._pressed then
            self._pressed = nil
            setPressed(self, false)
        end
    end)

    if iconKey and look and type(look.ControlIcon) == "function" then
        local iconOnly = (labelText or "") == "" or (w <= 28)
        pcall(look.ControlIcon, btn, iconKey, min(14, h - 8), lbl, iconOnly)
    end

    function btn:SetText(txt)
        self.label:SetText(txt or "")
        if iconKey and look and type(look.ControlIcon) == "function" then
            local iconOnly = (txt or "") == "" or (w <= 28)
            pcall(look.ControlIcon, self, iconKey, min(14, h - 8), self.label, iconOnly)
            if not self._pressed then self._baseLabelPts = nil end
        end
    end

    function btn:SetTone(nextTone)
        local key = nextTone or "steel"
        if self.plate and type(self.plate.SetTone) == "function" then
            pcall(self.plate.SetTone, self.plate, toneMap[key] or "gray")
            if type(self.plate.SetRim) == "function" then
                pcall(self.plate.SetRim, self.plate, key == "gold" and "gold" or nil)
            end
            if key == "gold" then
                self.label:SetTextColor(0.98, 0.88, 0.62)
            elseif key == "red" then
                self.label:SetTextColor(1.0, 0.96, 0.95)
            elseif key == "green" then
                self.label:SetTextColor(0.75, 0.96, 0.82)
            else
                self.label:SetTextColor(0.88, 0.92, 0.96)
            end
        elseif self._rim and self._face then
            local c = FALLBACK_TONES[key] or FALLBACK_TONES.steel
            self._rim:SetColorTexture(c[1], c[2], c[3], 1)
            self._face:SetColorTexture(c[4], c[5], c[6], 1)
            self.label:SetTextColor(c[7], c[8], c[9])
        end
    end

    function btn:SetDisabledState(disabled)
        self._disabled = disabled and true or false
        if self.SetEnabled then pcall(self.SetEnabled, self, not self._disabled) end
        if self._hl and self._disabled then self._hl:Hide() end
        if self.plate and self.plate.SetState then
            pcall(self.plate.SetState, self.plate, self._disabled and "disabled" or "normal")
        else
            self:SetAlpha(self._disabled and 0.45 or 1)
        end
        if self.label and self.label.SetAlpha then
            self.label:SetAlpha(self._disabled and 0.65 or 1)
        end
    end

    return btn
end

local function styleModalPanel(frame, w, h, titleText, subtitleText, showIcon, headerH)
    headerH = headerH or 46
    frame:SetSize(w, h)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)

    local look = lookLib()
    if look and type(look.Panel) == "function" then
        frame._panel = look.Panel(frame, "window")
    else
        local rim = frame:CreateTexture(nil, "BACKGROUND")
        rim:SetAllPoints(frame)
        rim:SetColorTexture(0.18, 0.25, 0.33, 1)
        local bg = frame:CreateTexture(nil, "BACKGROUND", 1)
        bg:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
        bg:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
        bg:SetColorTexture(0.06, 0.08, 0.13, 0.97)
    end
    if look and type(look.WindowRim) == "function" then
        frame._rim = look.WindowRim(frame, ACCENT)
    else
        local topBar = frame:CreateTexture(nil, "ARTWORK")
        topBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
        topBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
        topBar:SetHeight(2)
        topBar:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.95)
    end

    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
    header:SetHeight(headerH)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        if not inCombat() then frame:StartMoving() end
    end)
    header:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        if frame.SetUserPlaced then pcall(frame.SetUserPlaced, frame, false) end
    end)
    local hBg = header:CreateTexture(nil, "BACKGROUND")
    hBg:SetAllPoints(header)
    hBg:SetColorTexture(0.085, 0.118, 0.165, 0.96)
    local hLine = header:CreateTexture(nil, "ARTWORK")
    hLine:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
    hLine:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
    hLine:SetHeight(1)
    hLine:SetColorTexture(0.20, 0.29, 0.36, 0.9)
    frame.header = header

    local leftPad = 14
    if showIcon then
        local ic = header:CreateTexture(nil, "OVERLAY")
        ic:SetSize(28, 28)
        ic:SetPoint("LEFT", header, "LEFT", 12, 0)
        ic:SetTexture(ADDON_ICON)
        frame.brand = ic
        leftPad = 48
    end

    local title = header:CreateFontString(nil, "OVERLAY", showIcon and "GameFontNormalLarge" or "GameFontNormal")
    title:SetPoint("TOPLEFT", header, "TOPLEFT", leftPad, subtitleText and -7 or -11)
    title:SetPoint("RIGHT", header, "RIGHT", -40, 0)
    title:SetJustifyH("LEFT")
    title:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
    styleOutline(title)
    title:SetText(titleText or "")
    frame.title = title

    if subtitleText then
        local sub = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        sub:SetPoint("RIGHT", header, "RIGHT", -40, 0)
        sub:SetJustifyH("LEFT")
        sub:SetTextColor(0.72, 0.78, 0.86)
        sub:SetText(subtitleText)
        frame.subtitle = sub
    end

    local closeX = createLookButton(header, 24, 24, "X", "red", "close")
    closeX:SetPoint("RIGHT", header, "RIGHT", -10, 0)
    closeX:SetScript("OnClick", function() frame:Hide() end)
    frame.closeButton = closeX

    local gp = rawget(_G, "BayzUI_GamePad")
    if type(gp) == "table" then
        if type(gp.KeepOnScreen) == "function" then pcall(gp.KeepOnScreen, frame) end
        if type(gp.RegisterWindow) == "function" then
            pcall(gp.RegisterWindow, frame, { close = function() frame:Hide() end })
        end
    end

    return frame
end

local function createInsetPanel(parent)
    local box = CreateFrame("Frame", nil, parent)
    local look = lookLib()
    if look and type(look.Panel) == "function" then
        box._panel = look.Panel(box, "input")
    else
        local rim = box:CreateTexture(nil, "BACKGROUND")
        rim:SetAllPoints(box)
        rim:SetColorTexture(0.20, 0.29, 0.36, 1)
        local bg = box:CreateTexture(nil, "BORDER")
        bg:SetPoint("TOPLEFT", box, "TOPLEFT", 1, -1)
        bg:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -1, 1)
        bg:SetColorTexture(0.045, 0.062, 0.098, 0.96)
        box._rim = rim
    end
    return box
end

-- ============================================================================
-- Modal 1: BayzUIBestGearDock (Modernized to BayzUILook standards)
-- ============================================================================

local CAP_PILLS = {
    { key = "raid", label = "+3" },
    { key = "plus2", label = "+2" },
    { key = "plus1", label = "+1" },
    { key = "pvp", label = "PvP" },
}

local TANK_PILLS = {
    { share = 0.35, ko = "생존", en = "Surv" },
    { share = 0.55, ko = "균형", en = "Bal" },
    { share = 0.75, ko = "위협", en = "Threat" },
}

local function activeSpecIsTank()
    local class = ns.viewClass or (ns.player and ns.player.class)
    if not (class and ns.Rules and type(ns.Rules.Spec) == "function") then return false end
    local idx = 1
    if ns.Score and type(ns.Score.Active) == "function" then
        local ok, active = pcall(ns.Score.Active)
        if ok and safeNum(active) then idx = active end
    end
    local spec = ns.Rules.Spec(class, idx)
    return type(spec) == "table" and spec.role == "tank"
end

local dockPanel
local function updateDockPills(f)
    if not f then return end
    local activeCap = (ns.db and ns.db.capPreset) or "raid"
    for i = 1, #(f.capPills or {}) do
        local pill = f.capPills[i]
        pill:SetTone(pill._capKey == activeCap and "gold" or "steel")
    end
    local isTank = activeSpecIsTank()
    if f.tankLabel then f.tankLabel:SetShown(isTank) end
    local curShare = (ns.db and type(ns.db.tankThreatShare) == "number") and ns.db.tankThreatShare or 0.55
    local bestIdx, bestDist = 2, 99
    for i = 1, #TANK_PILLS do
        local dist = curShare - TANK_PILLS[i].share
        if dist < 0 then dist = -dist end
        if dist < bestDist then bestDist, bestIdx = dist, i end
    end
    for i = 1, #(f.tankPills or {}) do
        local pill = f.tankPills[i]
        pill:SetShown(isTank)
        if isTank then pill:SetTone(i == bestIdx and "gold" or "steel") end
    end
    local baseY = isTank and -182 or -140
    local btnOrder = { f.btnOpen, f.btnEquip, f.btnWish, f.btnSim, f.btnHide }
    for i = 1, #btnOrder do
        local b = btnOrder[i]
        if b then
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", f, "TOPLEFT", 10, baseY - (i - 1) * 28)
        end
    end
    f:SetHeight(isTank and 328 or 286)
end

local function updateDockSummary(f)
    if not f or not f.summary then return end
    local cnt = 0
    if ns.Recommend and type(ns.Recommend.PreviewBagUpgrades) == "function" then
        local ok, n = pcall(ns.Recommend.PreviewBagUpgrades)
        if ok and type(n) == "number" then cnt = n end
    end
    local wishes = Forever.SortedWishlist()
    local hereCnt = 0
    for i = 1, #wishes do
        if wishes[i].inCurrentDungeon then hereCnt = hereCnt + 1 end
    end
    f.summary:SetText(textT(
        format("가방 업그레이드: |cff70e088%d|r개\n위시리스트: |cffffd45e%d|r개 (현재 던전 %d)", cnt, #wishes, hereCnt),
        format("Bag upgrades: |cff70e088%d|r\nWishlist: |cffffd45e%d|r (%d here)", cnt, #wishes, hereCnt)))
    updateDockPills(f)
end

local function ensureDockPanel()
    if dockPanel then return dockPanel end
    local f = CreateFrame("Frame", "BayzUIBestGearDock", UIParent)
    f:Hide()
    styleModalPanel(f, 208, 286, "BayzUI - BiS", nil, true, 38)
    f:SetFrameStrata("HIGH")

    local sumBox = createInsetPanel(f)
    sumBox:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -46)
    sumBox:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -46)
    sumBox:SetHeight(42)

    f.summary = sumBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.summary:SetPoint("TOPLEFT", sumBox, "TOPLEFT", 8, -6)
    f.summary:SetPoint("BOTTOMRIGHT", sumBox, "BOTTOMRIGHT", -8, 6)
    f.summary:SetJustifyH("LEFT")
    f.summary:SetJustifyV("MIDDLE")
    styleOutline(f.summary)

    local capLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    capLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -94)
    capLabel:SetTextColor(0.84, 0.88, 0.94)
    capLabel:SetText(textT("목표 상한", "Caps"))
    styleOutline(capLabel)
    f.capLabel = capLabel

    f.capPills = {}
    for i = 1, #CAP_PILLS do
        local spec = CAP_PILLS[i]
        local pill = createLookButton(f, 44, 22, spec.label, "steel")
        pill:SetPoint("TOPLEFT", f, "TOPLEFT", 10 + (i - 1) * 48, -110)
        pill._capKey = spec.key
        pill:SetScript("OnClick", function(self)
            Forever.SetCapPreset(self._capKey)
            updateDockPills(f)
        end)
        pill:HookScript("OnEnter", function(self)
            local presets = ns.Rules and ns.Rules.capPresets
            local p = presets and presets[self._capKey]
            if not (GameTooltip and p) then return end
            pcall(GameTooltip.SetOwner, GameTooltip, self, "ANCHOR_RIGHT")
            pcall(GameTooltip.SetText, GameTooltip, textT(p.ko, p.en), ACCENT[1], ACCENT[2], ACCENT[3])
            pcall(GameTooltip.AddLine, GameTooltip,
                textT(
                    format("근접/원거리 %.1f%% · 주문 %d%% · 숙련 %.1f%%", p.melee, p.spell, p.dodge),
                    format("Melee/Ranged %.1f%% · Spell %d%% · Exp %.1f%%", p.melee, p.spell, p.dodge)),
                0.85, 0.92, 0.98, true)
            pcall(GameTooltip.Show, GameTooltip)
        end)
        pill:HookScript("OnLeave", function(self)
            if GameTooltip and (not GameTooltip.IsOwned or GameTooltip:IsOwned(self)) then
                pcall(GameTooltip.Hide, GameTooltip)
            end
        end)
        f.capPills[i] = pill
    end

    local tankLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tankLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -138)
    tankLabel:SetTextColor(0.84, 0.88, 0.94)
    tankLabel:SetText(textT("탱커 비율", "Tank Focus"))
    styleOutline(tankLabel)
    tankLabel:Hide()
    f.tankLabel = tankLabel

    f.tankPills = {}
    for i = 1, #TANK_PILLS do
        local tp = TANK_PILLS[i]
        local pill = createLookButton(f, 60, 22, textT(tp.ko, tp.en), "steel")
        pill:SetPoint("TOPLEFT", f, "TOPLEFT", 10 + (i - 1) * 64, -154)
        pill._share = tp.share
        pill:SetScript("OnClick", function(self)
            Forever.SetTankThreatShare(self._share)
            updateDockPills(f)
        end)
        pill:HookScript("OnEnter", function(self)
            if not GameTooltip then return end
            local tPct = floor(self._share * 100 + 0.5)
            pcall(GameTooltip.SetOwner, GameTooltip, self, "ANCHOR_RIGHT")
            pcall(GameTooltip.SetText, GameTooltip, textT("탱커 비율", "Tank Focus"), ACCENT[1], ACCENT[2], ACCENT[3])
            pcall(GameTooltip.AddLine, GameTooltip,
                textT(format("위협 %d%% / 생존 %d%%", tPct, 100 - tPct),
                    format("Threat %d%% / Survival %d%%", tPct, 100 - tPct)),
                0.85, 0.92, 0.98, true)
            pcall(GameTooltip.Show, GameTooltip)
        end)
        pill:HookScript("OnLeave", function(self)
            if GameTooltip and (not GameTooltip.IsOwned or GameTooltip:IsOwned(self)) then
                pcall(GameTooltip.Hide, GameTooltip)
            end
        end)
        pill:Hide()
        f.tankPills[i] = pill
    end

    local function makeBtn(y, labelText, tone, tipKo, tipEn, onClick)
        local b = createLookButton(f, 188, 24, labelText, tone)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", 10, y)
        b:SetScript("OnClick", onClick)
        b:HookScript("OnEnter", function(self)
            if not GameTooltip then return end
            pcall(GameTooltip.SetOwner, GameTooltip, self, "ANCHOR_RIGHT")
            pcall(GameTooltip.SetText, GameTooltip, labelText, ACCENT[1], ACCENT[2], ACCENT[3])
            pcall(GameTooltip.AddLine, GameTooltip, textT(tipKo, tipEn), 0.88, 0.93, 0.97, true)
            if GameTooltip.AddDoubleLine then pcall(GameTooltip.AddDoubleLine, GameTooltip, " ", "BayzUI - Best Gear", 0, 0, 0, 0.5, 0.5, 0.5) end
            pcall(GameTooltip.Show, GameTooltip)
            if _G.BayzUITooltipTagSizer and _G.BayzUITooltipTagSizer.Refit then pcall(_G.BayzUITooltipTagSizer.Refit, GameTooltip) end
        end)
        b:HookScript("OnLeave", function(self)
            if GameTooltip and (not GameTooltip.IsOwned or GameTooltip:IsOwned(self)) then pcall(GameTooltip.Hide, GameTooltip) end
        end)
        return b
    end
    f.btnOpen = makeBtn(-140, textT("추천 장비 창 (/bzgear)", "Open Gear Finder (/bzgear)"), "gold",
        "슬롯별 추천 장비·득템처 비교 창을 엽니다.", "Opens the BestGear slot & drop comparison window.", function()
        if ns.Window and ns.Window.Toggle then ns.Window.Toggle() end
    end)
    f.btnEquip = makeBtn(-168, textT("가방 최적 장비 착용", "Auto-Equip Best"), "green",
        "가방에서 현재 특성에 가장 높은 점수 장비를 비전투 중 자동으로 착용합니다.", "Automatically equips your highest-scoring bag upgrades out of combat.", function()
        if ns.Recommend and ns.Recommend.EquipBest then ns.Recommend.EquipBest() end
    end)
    f.btnWish = makeBtn(-196, textT("위시리스트 보기", "Wish List"), "steel",
        "등록해 둔 목표 장비와 드랍 출처를 한눈에 확인합니다.", "View your tracked wishlist items and their drop sources.", function()
        Forever.OpenWishlistModal()
    end)
    f.btnSim = makeBtn(-224, textT("장비 JSON 내보내기", "Gear JSON Export"), "steel",
        "현재 착용 장비 데이터를 시뮬레이터용 JSON으로 복사합니다.", "Exports your equipped gear as simulator-ready JSON.", function()
        Forever.OpenSimExportModal()
    end)
    f.btnHide = makeBtn(-252, textT("도킹 패널 숨기기", "Hide Dock"), "steel",
        "캐릭터 창 옆 도킹 패널을 숨깁니다. (/bzgear 설정에서 다시 켤 수 있습니다)", "Hides the character-window side dock. (Re-enable in /bzgear settings)", function()
        if ns.db then ns.db.dockSidePanel = false end
        f:Hide()
    end)

    dockPanel = f
    return f
end

refreshDockIfShown = function()
    if dockPanel and dockPanel:IsShown() then
        updateDockSummary(dockPanel)
    end
end

function Forever.AnchorDockTo(host)
    if not (ns.db and ns.db.dockSidePanel ~= false) or inCombat() then return end
    if not (host and host.IsShown and host:IsShown()) then return end
    local f = ensureDockPanel()
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", host, "TOPRIGHT", 4, -12)
    updateDockSummary(f)
    f:Show()
end

-- ============================================================================
-- Modal 2: BayzUIBestGearWishlist (Scrollable list + Travel + Craft + Red Delete)
-- ============================================================================

local wishModal, simModal
local WISH_VISIBLE = 9
local WISH_ROW_H = 36

local function showRowItemTooltip(owner, item)
    if not (GameTooltip and item and item.itemID) then return end
    pcall(GameTooltip.SetOwner, GameTooltip, owner, "ANCHOR_RIGHT")
    local shown = false
    if safeStr(item.link) and type(GameTooltip.SetHyperlink) == "function" then
        shown = pcall(GameTooltip.SetHyperlink, GameTooltip, item.link)
    end
    if not shown and type(GameTooltip.SetItemByID) == "function" then
        shown = pcall(GameTooltip.SetItemByID, GameTooltip, item.itemID)
    end
    if not shown and type(GameTooltip.SetText) == "function" then
        local r, g, b = qualityRGB(item.quality)
        pcall(GameTooltip.SetText, GameTooltip, item.name or ("#" .. item.itemID), r, g, b)
        if safeStr(item.sourceText) and type(GameTooltip.AddLine) == "function" then
            pcall(GameTooltip.AddLine, GameTooltip, item.sourceText, 0.72, 0.80, 0.88, true)
        end
    end
    local priceBadge, _, priceSrc = Forever.FormatMarketPriceBadge(item.itemID, item, nil, false)
    if priceBadge and type(GameTooltip.AddDoubleLine) == "function" then
        local lbl = (priceSrc == "community") and textT("경매장 시세 (공유)", "AH Price (Community)") or textT("경매장 시세", "AH Price")
        pcall(GameTooltip.AddDoubleLine, GameTooltip, lbl, priceBadge, 0.72, 0.85, 0.96, 1.0, 0.83, 0.37)
    end
    pcall(GameTooltip.Show, GameTooltip)
end

local function hideTipIfOwned(owner)
    if GameTooltip and (not GameTooltip.IsOwned or GameTooltip:IsOwned(owner)) then
        pcall(GameTooltip.Hide, GameTooltip)
    end
end

local function renderWishlistModal()
    local f = wishModal
    if not f then return end
    local items = f._items or {}
    local total = #items
    local maxOff = max(0, total - WISH_VISIBLE)
    local off = max(0, min(maxOff, f._offset or 0))
    f._offset = off

    f.title:SetText(textT(format("위시리스트 (%d)", total), format("Wish List (%d)", total)))
    if total == 0 then
        f.emptyText:Show()
        f.footerText:SetText(textT("0개 항목", "0 items"))
    else
        f.emptyText:Hide()
        local firstIdx = off + 1
        local lastIdx = min(total, off + WISH_VISIBLE)
        f.footerText:SetText(textT(
            format("%d–%d / 총 %d개  ·  마우스 휠로 스크롤", firstIdx, lastIdx, total),
            format("%d–%d of %d  ·  Mouse wheel to scroll", firstIdx, lastIdx, total)))
    end

    -- Scrollbar visibility & thumb geometry
    if f.scrollTrack and f.scrollThumb then
        if maxOff > 0 then
            f.scrollTrack:Show()
            local trackH = max(32, (f.scrollTrack:GetHeight() or (WISH_VISIBLE * WISH_ROW_H)) - 4)
            local thumbH = max(24, floor(trackH * WISH_VISIBLE / total))
            local travel = max(1, trackH - thumbH)
            local thumbY = floor(travel * (off / maxOff))
            f.scrollThumb:SetHeight(thumbH)
            f.scrollThumb:ClearAllPoints()
            f.scrollThumb:SetPoint("TOPLEFT", f.scrollTrack, "TOPLEFT", 2, -2 - thumbY)
            f.scrollThumb:SetPoint("TOPRIGHT", f.scrollTrack, "TOPRIGHT", -2, -2 - thumbY)
            f.scrollThumb:Show()
        else
            f.scrollTrack:Hide()
            f.scrollThumb:Hide()
        end
    end

    for i = 1, WISH_VISIBLE do
        local row = f.rows[i]
        local item = items[off + i]
        row._item = item
        if item then
            local r, g, b = qualityRGB(item.quality)
            row.icon:SetTexture(item.icon or 134400)
            row.iconRim:SetColorTexture(r, g, b, 0.85)

            local prefix = item.inCurrentDungeon and ("|cffff8000" .. textT("[현재 던전] ", "[Here] ") .. "|r") or ""
            row.nameText:SetText(prefix .. (item.name or ("#" .. tostring(item.id))))
            if item.inCurrentDungeon then
                row.nameText:SetTextColor(1.0, 0.92, 0.72)
            else
                row.nameText:SetTextColor(r, g, b)
            end

            local srcLine = safeStr(item.sourceText) or safeStr(item.dungeon) or textT("획득처 정보 없음", "Source unknown")
            local priceBadge = Forever.FormatMarketPriceBadge(item.id, item, nil, true)
            if priceBadge then
                srcLine = srcLine .. "  ·  " .. priceBadge
            end
            row.sourceText:SetText(srcLine)

            -- Action buttons right-to-left: Delete (red) <- Craft (gold, if craftable) <- Cart (steel) <- Party (blue, if dungeon) <- Travel (teal)
            local rightEdge = -6
            row.del:ClearAllPoints()
            row.del:SetPoint("RIGHT", row, "RIGHT", rightEdge, 0)
            row.del._id = item.id
            row.del:Show()
            rightEdge = rightEdge - 32

            if item.craftSpellID then
                row.craft:ClearAllPoints()
                row.craft:SetPoint("RIGHT", row, "RIGHT", rightEdge, 0)
                row.craft._id = item.id
                row.craft:Show()
                rightEdge = rightEdge - 54
            else
                row.craft._id = nil
                row.craft:Hide()
            end

            if row.cart then
                row.cart:ClearAllPoints()
                row.cart:SetPoint("RIGHT", row, "RIGHT", rightEdge, 0)
                row.cart._item = item
                row.cart:Show()
                rightEdge = rightEdge - 60
            end

            local hasDungeon = (safeStr(item.dungeon) ~= nil) or item.kind == "dungeon" or item.kind == "raid"
            if row.gf and hasDungeon then
                row.gf:ClearAllPoints()
                row.gf:SetPoint("RIGHT", row, "RIGHT", rightEdge, 0)
                row.gf._item = item
                row.gf:Show()
                rightEdge = rightEdge - 60
            elseif row.gf then
                row.gf._item = nil
                row.gf:Hide()
            end

            local canTravel = (safeNum(item.mapID) and normalizeCoord(item.x) and normalizeCoord(item.y))
                or safeStr(item.boss) or safeStr(item.dungeon) or safeStr(item.name)
            if canTravel then
                row.travel:ClearAllPoints()
                row.travel:SetPoint("RIGHT", row, "RIGHT", rightEdge, 0)
                row.travel._item = item
                row.travel:Show()
                rightEdge = rightEdge - 60
            else
                row.travel._item = nil
                row.travel:Hide()
            end

            row.nameText:ClearAllPoints()
            row.nameText:SetPoint("TOPLEFT", row.iconFrame, "TOPRIGHT", 8, -1)
            row.nameText:SetPoint("RIGHT", row, "RIGHT", rightEdge - 6, 0)
            row.sourceText:ClearAllPoints()
            row.sourceText:SetPoint("BOTTOMLEFT", row.iconFrame, "BOTTOMRIGHT", 8, 1)
            row.sourceText:SetPoint("RIGHT", row, "RIGHT", rightEdge - 6, 0)

            row._name = item.name
            row:Show()
        else
            row._name = nil
            row.del._id = nil
            row.craft._id = nil
            if row.cart then row.cart._item = nil end
            if row.gf then row.gf._item = nil end
            row.travel._item = nil
            row:Hide()
        end
    end
end

refreshWishlistModalIfShown = function()
    if wishModal and wishModal:IsShown() then
        wishModal._items = Forever.SortedWishlist()
        renderWishlistModal()
    end
end

function Forever.OpenWishlistModal()
    if not wishModal then
        local f = CreateFrame("Frame", "BayzUIBestGearWishlist", UIParent)
        f:Hide()
        styleModalPanel(
            f, 672, 444,
            textT("위시리스트", "Wish List"),
            textT("우클릭: 경매장 검색  ·  마우스 올려 아이템 툴팁 확인", "Right-Click: AH Search  ·  Hover for item tooltip"),
            true, 50)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)

        local listBox = createInsetPanel(f)
        listBox:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -58)
        listBox:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 48)
        listBox:EnableMouseWheel(true)
        listBox:SetScript("OnMouseWheel", function(_, delta)
            local total = #(f._items or {})
            local maxOff = max(0, total - WISH_VISIBLE)
            f._offset = max(0, min(maxOff, (f._offset or 0) - delta * 2))
            renderWishlistModal()
        end)
        f.listBox = listBox

        -- Scrollbar track + thumb (click track to jump; zero continuous OnUpdate)
        local track = CreateFrame("Frame", nil, listBox)
        track:SetPoint("TOPRIGHT", listBox, "TOPRIGHT", -4, -4)
        track:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -4, 4)
        track:SetWidth(12)
        track:EnableMouse(true)
        local trackBg = track:CreateTexture(nil, "BACKGROUND")
        trackBg:SetAllPoints(track)
        trackBg:SetColorTexture(0.06, 0.09, 0.13, 0.9)
        local thumb = CreateFrame("Button", nil, track)
        thumb:SetPoint("TOPLEFT", track, "TOPLEFT", 2, -2)
        thumb:SetPoint("TOPRIGHT", track, "TOPRIGHT", -2, -2)
        thumb:SetHeight(32)
        local thumbTex = thumb:CreateTexture(nil, "ARTWORK")
        thumbTex:SetAllPoints(thumb)
        thumbTex:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.72)
        thumb:SetScript("OnEnter", function() thumbTex:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.95) end)
        thumb:SetScript("OnLeave", function() thumbTex:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.72) end)
        track:SetScript("OnMouseDown", function(self)
            local total = #(f._items or {})
            local maxOff = max(0, total - WISH_VISIBLE)
            if maxOff <= 0 then return end
            local _, cy = GetCursorPosition()
            local scale = (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
            local top, bottom = self:GetTop(), self:GetBottom()
            if cy and top and bottom and top > bottom then
                local frac = max(0, min(1, (top - (cy / scale)) / (top - bottom)))
                f._offset = floor(frac * maxOff + 0.5)
                renderWishlistModal()
            end
        end)
        f.scrollTrack = track
        f.scrollThumb = thumb

        f.emptyText = listBox:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        f.emptyText:SetPoint("CENTER", listBox, "CENTER", 0, 0)
        f.emptyText:SetWidth(460)
        f.emptyText:SetJustifyH("CENTER")
        f.emptyText:SetTextColor(0.68, 0.76, 0.84)
        f.emptyText:SetText(textT(
            "위시리스트가 비어 있습니다.\n추천 장비 창이나 /bzwish 명령어로 원하는 장비를 추가하세요.",
            "Your wish list is empty.\nAdd target gear from Best Gear or with /bzwish."))
        f.emptyText:Hide()

        f.rows = {}
        for i = 1, WISH_VISIBLE do
            local r = CreateFrame("Button", nil, listBox)
            r:SetPoint("TOPLEFT", listBox, "TOPLEFT", 6, -6 - (i - 1) * WISH_ROW_H)
            r:SetPoint("TOPRIGHT", listBox, "TOPRIGHT", -20, -6 - (i - 1) * WISH_ROW_H)
            r:SetHeight(WISH_ROW_H - 2)
            r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            r:EnableMouseWheel(true)

            local rowBg = r:CreateTexture(nil, "BACKGROUND")
            rowBg:SetAllPoints(r)
            rowBg:SetColorTexture(0.085, 0.118, 0.170, i % 2 == 0 and 0.65 or 0.45)
            local rowHl = r:CreateTexture(nil, "ARTWORK")
            rowHl:SetAllPoints(r)
            rowHl:SetColorTexture(1, 0.92, 0.65, 0.10)
            rowHl:Hide()
            r._hl = rowHl

            local iconFrame = CreateFrame("Frame", nil, r)
            iconFrame:SetSize(26, 26)
            iconFrame:SetPoint("LEFT", r, "LEFT", 6, 0)
            local iconRim = iconFrame:CreateTexture(nil, "BACKGROUND")
            iconRim:SetAllPoints(iconFrame)
            iconRim:SetColorTexture(0.5, 0.5, 0.5, 0.85)
            local iconTex = iconFrame:CreateTexture(nil, "ARTWORK")
            iconTex:SetPoint("TOPLEFT", iconFrame, "TOPLEFT", 1, -1)
            iconTex:SetPoint("BOTTOMRIGHT", iconFrame, "BOTTOMRIGHT", -1, 1)
            r.iconFrame = iconFrame
            r.iconRim = iconRim
            r.icon = iconTex

            r.nameText = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            r.nameText:SetJustifyH("LEFT")
            r.nameText:SetWordWrap(false)
            styleOutline(r.nameText)
            r.label = r.nameText

            r.sourceText = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            r.sourceText:SetJustifyH("LEFT")
            r.sourceText:SetWordWrap(false)
            r.sourceText:SetTextColor(0.62, 0.70, 0.78)

            -- 1-click MapFinder / Smart Travel button
            r.travel = createLookButton(r, 56, 22, textT("이동", "Go"), "teal", "pin")
            r.travel:SetScript("OnClick", function(self)
                if self._item then Forever.TravelToWishlistItem(self._item) end
            end)
            r.travel:HookScript("OnEnter", function(self)
                if not (GameTooltip and self._item) then return end
                pcall(GameTooltip.SetOwner, GameTooltip, self, "ANCHOR_RIGHT")
                pcall(GameTooltip.SetText, GameTooltip, textT("길찾기 · 위치 이동", "Smart Travel / Waypoint"), ACCENT[1], ACCENT[2], ACCENT[3])
                local it = self._item
                if safeNum(it.mapID) and normalizeCoord(it.x) and normalizeCoord(it.y) then
                    pcall(GameTooltip.AddLine, GameTooltip,
                        format("%s (%.1f, %.1f)", it.dungeon or it.sourceText or "", it.x * 100, it.y * 100),
                        0.85, 0.92, 0.98, true)
                end
                pcall(GameTooltip.Show, GameTooltip)
            end)
            r.travel:HookScript("OnLeave", function(self) hideTipIfOwned(self) end)

            -- 1-click Auction Cart button
            r.cart = createLookButton(r, 56, 22, textT("장바구니", "Cart"), "steel")
            r.cart:SetScript("OnClick", function(self)
                local it = self._item
                if not it then return end
                local bags = rawget(_G, "BayzUI_BagsAPI")
                if type(bags) == "table" and type(bags.AddToAuctionCart) == "function" then
                    local ok, added = pcall(bags.AddToAuctionCart, {
                        { itemID = it.id, name = it.name, count = 1, source = "BayzUI-BestGear" },
                    })
                    if ok and (tonumber(added) or 0) > 0 and _G.DEFAULT_CHAT_FRAME then
                        _G.DEFAULT_CHAT_FRAME:AddMessage("|cffF1BD57BayzUI - Best Gear|r: "
                            .. textT(format("장바구니에 담았습니다: %s", it.name or ("#" .. tostring(it.id))),
                                format("Added to Auction Cart: %s", it.name or ("#" .. tostring(it.id)))))
                    end
                elseif _G.DEFAULT_CHAT_FRAME then
                    _G.DEFAULT_CHAT_FRAME:AddMessage("|cffF1BD57BayzUI - Best Gear|r: "
                        .. textT("BayzUI - Bags 애드온이 필요합니다.", "Install or enable BayzUI - Bags."))
                end
            end)
            r.cart:HookScript("OnEnter", function(self)
                if not GameTooltip then return end
                pcall(GameTooltip.SetOwner, GameTooltip, self, "ANCHOR_RIGHT")
                pcall(GameTooltip.SetText, GameTooltip, textT("BayzUI - Bags 장바구니에 담기", "Add to BayzUI - Bags Auction Cart"), ACCENT[1], ACCENT[2], ACCENT[3])
                pcall(GameTooltip.Show, GameTooltip)
            end)
            r.cart:HookScript("OnLeave", function(self) hideTipIfOwned(self) end)

            -- 1-click Group Finder button (shown for dungeon/raid items)
            r.gf = createLookButton(r, 56, 22, textT("파티 찾기", "Party"), "teal")
            r.gf:SetScript("OnClick", function(self)
                local it = self._item
                if not it then return end
                local gf = rawget(_G, "BayzUI_GroupFinderAPI")
                if type(gf) == "table" and type(gf.OpenForDungeon) == "function" then
                    pcall(gf.OpenForDungeon, it.dungeon, it.dungeon)
                elseif _G.DEFAULT_CHAT_FRAME then
                    _G.DEFAULT_CHAT_FRAME:AddMessage("|cffF1BD57BayzUI - Best Gear|r: "
                        .. textT("BayzUI - Group Finder 애드온이 필요합니다.", "Install or enable BayzUI - Group Finder."))
                end
            end)
            r.gf:HookScript("OnEnter", function(self)
                if not (GameTooltip and self._item) then return end
                pcall(GameTooltip.SetOwner, GameTooltip, self, "ANCHOR_RIGHT")
                pcall(GameTooltip.SetText, GameTooltip, textT("BayzUI - Group Finder 파티 찾기", "Open in BayzUI - Group Finder"), ACCENT[1], ACCENT[2], ACCENT[3])
                if self._item.dungeon then
                    pcall(GameTooltip.AddLine, GameTooltip, self._item.dungeon, 0.85, 0.92, 0.98, true)
                end
                pcall(GameTooltip.Show, GameTooltip)
            end)
            r.gf:HookScript("OnLeave", function(self) hideTipIfOwned(self) end)
            r.gf:Hide()

            -- 1-click Craft button (shown only for craftable items)
            r.craft = createLookButton(r, 50, 22, textT("제작", "Craft"), "gold")
            r.craft:SetScript("OnClick", function(self)
                if self._id then Forever.OpenCraftRecipe(self._id) end
            end)
            r.craft:HookScript("OnEnter", function(self)
                if not GameTooltip then return end
                pcall(GameTooltip.SetOwner, GameTooltip, self, "ANCHOR_RIGHT")
                pcall(GameTooltip.SetText, GameTooltip, textT("전문기술 제작법 열기", "Open Crafting Recipe"), ACCENT[1], ACCENT[2], ACCENT[3])
                pcall(GameTooltip.Show, GameTooltip)
            end)
            r.craft:HookScript("OnLeave", function(self) hideTipIfOwned(self) end)

            -- Red delete button (AGENTS.md: dangerous deletion in red)
            r.del = createLookButton(r, 26, 22, "X", "red", "delete")
            r.del:SetScript("OnClick", function(self)
                if self._id then
                    Forever.RemoveWish(self._id)
                    f._items = Forever.SortedWishlist()
                    renderWishlistModal()
                end
            end)
            r.del:HookScript("OnEnter", function(self)
                if not GameTooltip then return end
                pcall(GameTooltip.SetOwner, GameTooltip, self, "ANCHOR_RIGHT")
                pcall(GameTooltip.SetText, GameTooltip, textT("위시리스트에서 삭제", "Remove from Wish List"), 1.0, 0.45, 0.42)
                pcall(GameTooltip.Show, GameTooltip)
            end)
            r.del:HookScript("OnLeave", function(self) hideTipIfOwned(self) end)

            r:SetScript("OnEnter", function(self)
                self._hl:Show()
                showRowItemTooltip(self, self._item)
            end)
            r:SetScript("OnLeave", function(self)
                self._hl:Hide()
                hideTipIfOwned(self)
            end)
            r:SetScript("OnClick", function(self, btn)
                if btn == "RightButton" and self._name then
                    Forever.SearchAuctionHouse(self._name)
                end
            end)
            r:SetScript("OnMouseWheel", function(_, delta)
                local fn = listBox:GetScript("OnMouseWheel")
                if fn then fn(listBox, delta) end
            end)
            f.rows[i] = r
        end

        f.footerText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.footerText:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 17)
        f.footerText:SetTextColor(0.72, 0.78, 0.86)

        local closeFoot = createLookButton(f, 108, 28, textT("닫기", "Close"), "green", "close")
        closeFoot:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 10)
        closeFoot:SetScript("OnClick", function() f:Hide() end)
        f.closeFoot = closeFoot

        function f:ScrollBy(delta)
            local total = #(self._items or {})
            local maxOff = max(0, total - WISH_VISIBLE)
            self._offset = max(0, min(maxOff, (self._offset or 0) + (delta or 0)))
            renderWishlistModal()
        end

        addSpecialFrame("BayzUIBestGearWishlist")
        wishModal = f
    end

    wishModal._items = Forever.SortedWishlist()
    wishModal._offset = wishModal._offset or 0
    renderWishlistModal()
    wishModal:Show()
    if wishModal.Raise then pcall(wishModal.Raise, wishModal) end
    return wishModal
end

-- ============================================================================
-- Modal 3: BayzUIBestGearSimExport (Modernized to BayzUILook standards)
-- ============================================================================

function Forever.OpenSimExportModal(mode)
    if not simModal then
        local f = CreateFrame("Frame", "BayzUIBestGearSimExport", UIParent)
        f:Hide()
        styleModalPanel(
            f, 540, 316,
            textT("장비 JSON 내보내기 (Ctrl+C)", "Gear JSON Export (Ctrl+C)"),
            textT("현재 착용 장비 또는 레벨 60 BiS 17슬롯 구성을 JSON으로 복사합니다.", "Copy currently equipped gear or Level 60 BiS 17-slot build as JSON."),
            true, 50)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        f.exportMode = "equipped"

        local box = createInsetPanel(f)
        box:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -58)
        box:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 48)

        local eb = CreateFrame("EditBox", nil, box)
        eb:SetMultiLine(true)
        eb:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -8)
        eb:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -8, 8)
        eb:SetFontObject(rawget(_G, "ChatFontNormal") or "GameFontHighlightSmall")
        eb:SetTextColor(0.95, 0.97, 1.0)
        eb:SetAutoFocus(false)
        eb:SetScript("OnEscapePressed", function(self) self:ClearFocus(); f:Hide() end)
        eb:SetScript("OnMouseUp", function(self) if self.HighlightText then self:HighlightText() end end)
        f:SetScript("OnHide", function() if eb.ClearFocus then eb:ClearFocus() end end)
        f.eb = eb

        local function loadMode(nextMode)
            f.exportMode = (nextMode == "bis60") and "bis60" or "equipped"
            local json = Forever.ExportGearJSON(f.exportMode)
            eb:SetText(json)
            if eb.HighlightText then eb:HighlightText() end
            if eb.SetFocus then eb:SetFocus() end
        end
        f.loadMode = loadMode

        local wornBtn = createLookButton(f, 118, 28, textT("착용 장비", "Equipped"), "blue", "equipped")
        wornBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 10)
        wornBtn:SetScript("OnClick", function() loadMode("equipped") end)
        wornBtn:SetScript("OnEnter", function(self)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(textT("현재 착용 중인 17슬롯 장비·마법부여·접미사를 JSON으로 생성합니다.", "Export currently equipped 17-slot gear, enchants, and suffixes as JSON."), 0.9, 0.95, 1, 1, true)
                GameTooltip:Show()
            end
        end)
        wornBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        f.wornBtn = wornBtn

        local bisBtn = createLookButton(f, 118, 28, textT("Lv.60 BiS", "Lv.60 BiS"), "gold", "bis60")
        bisBtn:SetPoint("LEFT", wornBtn, "RIGHT", 6, 0)
        bisBtn:SetScript("OnClick", function() loadMode("bis60") end)
        bisBtn:SetScript("OnEnter", function(self)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(textT("현재 특성 기준 레벨 60 추천 BiS 17슬롯 구성을 JSON으로 생성합니다.", "Export active spec's Level 60 BiS 17-slot build as JSON."), 0.9, 0.95, 1, 1, true)
                GameTooltip:Show()
            end
        end)
        bisBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        f.bisBtn = bisBtn

        local refreshBtn = createLookButton(f, 96, 28, textT("새로고침", "Refresh"), "steel", "refresh")
        refreshBtn:SetPoint("LEFT", bisBtn, "RIGHT", 6, 0)
        refreshBtn:SetScript("OnClick", function() loadMode(f.exportMode) end)
        f.refreshBtn = refreshBtn

        local closeFoot = createLookButton(f, 108, 28, textT("닫기", "Close"), "green", "close")
        closeFoot:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 10)
        closeFoot:SetScript("OnClick", function() f:Hide() end)
        f.closeFoot = closeFoot

        addSpecialFrame("BayzUIBestGearSimExport")
        simModal = f
    end
    simModal.loadMode(mode == "bis60" and "bis60" or (mode == "bis" and "bis60" or "equipped"))
    simModal:Show()
    if simModal.Raise then pcall(simModal.Raise, simModal) end
    return simModal
end

-- ============================================================================
-- Hooks & Event Wiring
-- ============================================================================

local hookedDock = {}
local function hookHost(frame)
    if not frame or hookedDock[frame] or not frame.HookScript then return end
    hookedDock[frame] = true
    pcall(frame.HookScript, frame, "OnShow", function(self) Forever.AnchorDockTo(self) end)
    pcall(frame.HookScript, frame, "OnHide", function()
        if dockPanel and not ((CharacterFrame and CharacterFrame:IsShown()) or (InspectFrame and InspectFrame:IsShown())) then
            dockPanel:Hide()
        end
    end)
end

function Forever.RefreshModalLocales()
    if dockPanel then
        if dockPanel.capLabel then dockPanel.capLabel:SetText(textT("목표 상한", "Caps")) end
        if dockPanel.tankLabel then dockPanel.tankLabel:SetText(textT("탱커 비율", "Tank Focus")) end
        for i = 1, #(dockPanel.tankPills or {}) do
            local tp = TANK_PILLS[i]
            if tp then dockPanel.tankPills[i]:SetText(textT(tp.ko, tp.en)) end
        end
        if dockPanel.btnOpen then dockPanel.btnOpen:SetText(textT("추천 장비 창 (/bzgear)", "Open Gear Finder (/bzgear)")) end
        if dockPanel.btnEquip then dockPanel.btnEquip:SetText(textT("가방 최적 장비 착용", "Auto-Equip Best")) end
        if dockPanel.btnWish then dockPanel.btnWish:SetText(textT("위시리스트 보기", "Wish List")) end
        if dockPanel.btnSim then dockPanel.btnSim:SetText(textT("장비 JSON 내보내기", "Gear JSON Export")) end
        if dockPanel.btnHide then dockPanel.btnHide:SetText(textT("도킹 패널 숨기기", "Hide Dock")) end
        if dockPanel:IsShown() then updateDockSummary(dockPanel) end
    end
    if wishModal then
        if wishModal.subtitle then
            wishModal.subtitle:SetText(textT("우클릭: 경매장 검색  ·  마우스 올려 아이템 툴팁 확인", "Right-Click: AH Search  ·  Hover for item tooltip"))
        end
        if wishModal.emptyText then
            wishModal.emptyText:SetText(textT(
                "위시리스트가 비어 있습니다.\n추천 장비 창이나 /bzwish 명령어로 원하는 장비를 추가하세요.",
                "Your wish list is empty.\nAdd target gear from Best Gear or with /bzwish."))
        end
        if wishModal.closeFoot then wishModal.closeFoot:SetText(textT("닫기", "Close")) end
        for i = 1, #(wishModal.rows or {}) do
            local r = wishModal.rows[i]
            if r.travel then r.travel:SetText(textT("이동", "Go")) end
            if r.craft then r.craft:SetText(textT("제작", "Craft")) end
        end
        if wishModal:IsShown() then
            wishModal._items = Forever.SortedWishlist()
            renderWishlistModal()
        end
    end
    if simModal then
        if simModal.title then simModal.title:SetText(textT("장비 JSON 내보내기 (Ctrl+C)", "Gear JSON Export (Ctrl+C)")) end
        if simModal.subtitle then simModal.subtitle:SetText(textT("현재 착용 중인 장비와 마법부여를 JSON으로 복사합니다.", "Copy currently equipped gear and enchants as JSON.")) end
        if simModal.refreshBtn then simModal.refreshBtn:SetText(textT("다시 생성", "Refresh")) end
        if simModal.closeFoot then simModal.closeFoot:SetText(textT("닫기", "Close")) end
    end
end

if Core and type(Core.Listen) == "function" then
    Core.Listen("wishlist", function(_, itemID, state)
        wishlistTellCount = wishlistTellCount + 1
        Forever.NotifyWishlistChanged(itemID, state)
    end)
    Core.Listen("language", function()
        invalidateWishlistCache()
        Forever.RefreshModalLocales()
    end)
    Core.Listen("sources", invalidateWishlistCache)
    Core.Listen("spec", function()
        invalidateWishlistCache()
        refreshDockIfShown()
    end)
    Core.Listen("score", refreshDockIfShown)
end

if Core and type(Core.On) == "function" then
    Core.On("ACTIVE_TALENT_GROUP_CHANGED", function()
        if ns.Score and ns.Score.Refresh then ns.Score.Refresh() end
        if Core.Tell then Core.Tell("spec") end
    end)
    Core.On("CHAT_MSG_LOOT", function(_, msg) Forever.OnLootChat(msg) end)
    Core.On("START_LOOT_ROLL", function(_, rollID) Forever.OnLootRoll(rollID) end)
    Core.On("PLAYER_LOGIN", function()
        hookHost(rawget(_G, "CharacterFrame"))
        hookHost(rawget(_G, "InspectFrame"))
    end)
    Core.On("ADDON_LOADED", function(_, name)
        if name == "Blizzard_InspectUI" then hookHost(rawget(_G, "InspectFrame")) end
    end)
end
