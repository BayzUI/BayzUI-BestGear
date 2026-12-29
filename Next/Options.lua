local ADDON, ns = ...

local type, pairs, ipairs, tonumber, next, pcall, error = type, pairs, ipairs, tonumber, next, pcall, error
local floor, max, min = math.floor, math.max, math.min

local Core = ns.Core
local O = {}
ns.Options = O

local W
local window

local TITLE = "BayzUI - Best Gear"
local NAME = "BayzUIBestGearConfig"
local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Libs\\BayzUISkin\\Media\\"
local TOOLTIP_ADDON, TOOLTIP_TITLE = "BayzUI-Tooltip", "BayzUI - Tooltip"
local FILTER_WIDTH, FILTER_HEIGHT = 700, 360

O.FILTER_WIDTH, O.FILTER_HEIGHT = FILTER_WIDTH, FILTER_HEIGHT

Core.Defaults({ sortStats = {}, mainAlpha = 0.92, capPreset = "raid", tooltipMultiSpec = true, tooltipCompact = false })

local TOPIC = {
    upgradeOnly = "filters", sourcedOnly = "filters", classFilter = "filters", mobCut = "filters",
    crafting = "filters", quests = "filters", dungeonSources = "filters", raidSources = "filters",
    auction = "filters", unknownItems = "filters", currencyOffers = "filters", reputationOffers = "filters",
    rankOffers = "filters",
    minChance = "filters", perSlot = "filters",
    itemTooltip = "tooltip", showEquipCompare = "tooltip", lootRollBadge = "tooltip", lootRollHistory = "roll-log",
    lootRollAuto = "roll-log", lootRollClose = "roll-log",
    tooltipMultiSpec = "tooltip", tooltipCompact = "tooltip", groupUpgrade = "tooltip",
    iconShown = "icon", learn = "learn", learnNotify = "learn", mainAlpha = "look",
    capPreset = "score",
}
local LIMITS = { lootRollClose = { 0, 60 }, minChance = { 0, 20 }, perSlot = { 2, 10 }, mainAlpha = { 0.3, 1 } }

function O.SetCapPreset(presetKey)
    local db = ns.db
    local presets = ns.Rules and ns.Rules.capPresets
    if not (db and presets and type(presetKey) == "string" and presets[presetKey]) then return false end
    if db.capPreset == presetKey then return false end
    db.capPreset = presetKey
    if ns.Score and type(ns.Score.Refresh) == "function" then ns.Score.Refresh() end
    if ns.Ranking and type(ns.Ranking.Invalidate) == "function" then ns.Ranking.Invalidate("score") end
    Core.Tell("score", "capPreset")
    Core.Tell("spec")
    return true
end

function O.Set(key, value)
    if key == "capPreset" then return O.SetCapPreset(value) end
    local db, topic = ns.db, TOPIC[key]
    if not (db and topic) then return false end
    local limit = LIMITS[key]
    if limit then
        value = tonumber(value)
        if not value or value ~= value then return false end
        if value < limit[1] then value = limit[1] elseif value > limit[2] then value = limit[2] end
        if key == "perSlot" then value = floor(value + 0.5) end
    else
        value = value and true or false
    end
    if db[key] == value then return false end
    db[key] = value
    Core.Tell(topic, key)
    return true
end

function O.ViewClass()
    return ns.viewClass or ns.player.class
end

function O.Range()
    local level = ns.player.level or 1
    local rows, key = ns.db and ns.db.range, ns.player.key
    local row = type(rows) == "table" and key and rows[key] or nil
    if type(row) == "table" and type(row.min) == "number" and type(row.max) == "number" then
        return row.min, row.max, false
    end
    return max(1, level - 10), level, true
end

local function level(value, fallback)
    value = tonumber(value) or fallback
    return max(1, min(99, floor(value)))
end

function O.SetRange(lowest, highest)
    local lo, hi, automatic = O.Range()
    local key = ns.player.key
    if not (ns.db and key) then return lo, hi end
    lowest, highest = level(lowest, lo), level(highest, hi)
    if lowest > highest then lowest, highest = highest, lowest end
    if not automatic and lowest == lo and highest == hi then return lo, hi end
    ns.db.range[key] = { min = lowest, max = highest }
    Core.Tell("filters", "range")
    return lowest, highest
end

function O.ResetRange()
    local key = ns.player.key
    if not (ns.db and key) or ns.db.range[key] == nil then return false end
    ns.db.range[key] = nil
    Core.Tell("filters", "range")
    return true
end

function O.MaterialOn(kind, class)
    class = class or O.ViewClass()
    local chosen = ns.db and class and ns.db.armorMaterials[class] or nil
    return type(chosen) ~= "table" or chosen[kind] ~= false
end

function O.SetMaterial(kind, on, class)
    class = class or O.ViewClass()
    if not (ns.db and class) or type(kind) ~= "number" then return false end
    on = on and true or false
    if O.MaterialOn(kind, class) == on then return false end
    local all = ns.db.armorMaterials
    local chosen = type(all[class]) == "table" and all[class] or {}
    if on then chosen[kind] = nil else chosen[kind] = false end
    all[class] = next(chosen) ~= nil and chosen or nil
    Core.Tell("filters", "armorMaterials")
    return true
end

function O.SetQuality(quality, on)
    local chosen = ns.db and ns.db.qual
    if type(chosen) ~= "table" or type(quality) ~= "number" then return false end
    local value = on and true or nil
    if chosen[quality] == value then return false end
    chosen[quality] = value
    Core.Tell("filters", "qual")
    return true
end

function O.SetSortStat(key, on)
    local db = ns.db
    if not db or key == nil then return false end
    if type(db.sortStats) ~= "table" then db.sortStats = {} end
    local value = on and true or nil
    if db.sortStats[key] == value then return false end
    db.sortStats[key] = value
    Core.Tell("filters", "sortStats")
    return true
end

function O.ClearSortStats()
    local db = ns.db
    if not db or type(db.sortStats) ~= "table" or next(db.sortStats) == nil then return false end
    db.sortStats = {}
    Core.Tell("filters", "sortStats")
    return true
end

function O.CompareOwner()
    local tip = _G.BayzUI_Tooltip
    if type(tip) ~= "table" or type(tip.SyncEquipCompare) ~= "function" then return nil end
    local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, TOOLTIP_ADDON)
    if ok and loaded then return TOOLTIP_TITLE, tip end
    return nil
end

local function compareOn()
    local owner, tip = O.CompareOwner()
    if owner then
        local item = type(tip.db) == "table" and tip.db.item or nil
        return type(item) == "table" and item.showEquipCompare == true
    end
    return ns.db.showEquipCompare == true
end

function O.ResetPlaces()
    local db = ns.db
    if not db then return end
    db.point, db.searchPoint, db.cfgPoint, db.iconPos, db.rollLogPoint, db.rollLogSize = nil, nil, nil, nil, nil, nil
    db.rollLivePoint = nil
    Core.FirstPlace(db, "point")
    Core.FirstPlace(db, "searchPoint")
    local all = ns.Widgets and ns.Widgets.windows
    if all then
        for _, win in pairs(all) do win:ResetPlace() end
    end
    if window then window:ResetPlace() end
    Core.Tell("icon")
end

local function donateURL()
    local get = C_AddOns.GetAddOnMetadata
    if type(get) ~= "function" then return nil end
    local ok, url = pcall(get, ADDON, "X-Donate")
    url = ok and Core.Str(url) or nil
    if url and url:find("^https://[%w%-%._~/%?#%[%]@!%$&'%(%)%*%+,;=%%]+$") then return url end
    return nil
end

local NAMES = {
    upgradeOnly = { "업그레이드만", "Upgrades only" },
    sourcedOnly = { "출처가 확인된 것만", "Known sources only" },
    classFilter = { "다른 직업 전용 숨김", "Hide other-class items" },
    mobCut = { "몹 레벨 제한 (범위+8)", "Mob level limit (range+8)" },
    crafting = { "제작템 포함", "Include crafted items" },
    quests = { "퀘스트 보상", "Quest rewards" },
    dungeonSources = { "던전", "Dungeons" },
    raidSources = { "공격대", "Raids" },
    auction = { "월드 드랍 (저확률)", "World drops (low chance)" },
    unknownItems = { "출처 불명 (신규)", "New - source unknown" },
    minChance = { "기준 드랍률", "Drop rate cutoff" },
    currencyOffers = { "화폐 구매", "Currency purchase" },
    reputationOffers = { "평판 필요", "Reputation required" },
    rankOffers = { "계급 필요", "Honor rank required" },
    perSlot = { "슬롯당 표시 개수", "Items per slot" },
    auto = { "자동 범위", "Auto range" },
    recommended = { "추천순 (기본)", "Recommended (default)" },
    sortNote = { "여러 개를 고르면 합계가 큰 순서", "Several checked: sorted by their total" },
    itemTooltip = { "아이템 툴팁에 획득처 표시", "Show sources in item tooltips" },
    tooltipMultiSpec = { "툴팁에 다른 특성·역할 업그레이드 요약 표시", "Show multi-spec upgrade hints in tooltips" },
    groupUpgrade = { "파티·공격대에서 누구에게 좋은 장비인지 표시", "Show who in the group gains most" },
    tooltipCompact = { "툴팁 1줄 접기 모드 (Shift 누르면 전체 펼침)", "Compact 1-line tooltip (hold Shift to expand)" },
    lootRollBadge = { "주사위 굴림 창에 업그레이드 % 표시", "Show upgrade % on loot roll frames" },
    lootRollHistory = { "주사위·경매·획득 기록", "Record rolls, auctions and loot" },
    lootRollAuto = { "주사위가 시작되면 기록 창 열기", "Open the record when a roll starts" },
    lootRollClose = { "끝난 뒤 저절로 닫기 (초)", "Close by itself after (sec)" },
    showEquipCompare = { "착용 장비 비교 툴팁 자동 표시", "Auto-compare equipped gear" },
    iconShown = { "화면에 아이콘 표시", "Show on-screen icon" },
    learn = { "획득처 자동 기록", "Record sources automatically" },
    learnNotify = { "기록하면 채팅으로 알림", "Say in chat when a source is recorded" },
    mainAlpha = { "배경 불투명도", "Background opacity" },
    capPreset = { "목표 상한 프리셋", "Target Cap Preset" },
}
local TIPS = {
    upgradeOnly = { "현재 착용 장비보다 점수가 높은 것만 보여줍니다.",
        "Only shows items that score higher than what you have equipped." },
    sourcedOnly = {
        "던전·제작·퀘스트 등 획득처가 확인된 아이템만 보여줍니다. 출처를 알 수 없는 신규 아이템과 저확률 월드 드랍은 제외됩니다.",
        "Only shows items with a known source (dungeon, crafting, quest). New items with unknown sources and low-chance world drops are hidden." },
    classFilter = { "툴팁에 직업 제한이 있고 내 직업이 아니면 제외합니다.",
        "Excludes items whose tooltip restricts them to another class." },
    mobCut = { "출처 몬스터의 레벨이 요구 레벨 상한+8을 넘으면 제외합니다.",
        "Excludes items whose source mob level is above the max required level + 8." },
    crafting = { "전문기술로 만드는 장비를 포함합니다.", "Includes gear made with professions." },
    quests = { "퀘스트 보상을 포함합니다. (완료 여부와 상관없이 표시)",
        "Includes quest rewards (shown whether or not you have completed the quest)." },
    auction = { "던전이 아닌 월드의 여러 잡몹이 아주 낮은 확률로 떨어뜨리는 아이템을 포함합니다.",
        "Includes items that many open-world mobs drop at a very low chance." },
    unknownItems = { "획득처를 알 수 없는 신규 아이템을 포함합니다. 아직 나오지 않은 아이템이 섞여 있을 수 있습니다.",
        "Includes new items whose source is unknown. Some of them may not be in the game yet." },
    minChance = { "드랍률이 이 값보다 낮은 출처는 '월드 드랍'으로 분류합니다. (0~20%)",
        "Sources with a drop chance below this value count as 'world drop'. (0~20%)" },
    rankOffers = { "명예 계급이 필요한 장비를 포함합니다. 끄면 지금 계급으로 쓸 수 있는 것만 나옵니다.",
        "Includes gear that needs an honor rank. When off, only what your rank can use is listed." },
    perSlot = { "부위마다 역할별로 보여 줄 후보 수입니다. (2~10)",
        "How many candidates to show per slot for each role. (2~10)" },
    auto = { "현재 레벨 -10 ~ 현재 레벨로 되돌립니다. 레벨업하면 같이 올라갑니다.",
        "Resets to your level -10 ~ your level. Follows you as you level up." },
    itemTooltip = { "가방·채팅 링크·상인 창 등 게임의 아이템 툴팁에 이 애드온이 아는 획득처와 BiS 여부를 붙입니다.",
        "Adds the sources this addon knows and the BiS mark to the game's item tooltips (bags, chat links, vendors and so on)." },
    tooltipMultiSpec = { "현재 특성 외에 같은 직업의 다른 특성(탱·힐·딜 등)에서도 업그레이드되는 아이템이면 툴팁에 한 줄로 함께 표시합니다.",
        "Adds a compact summary line showing if the item is also an upgrade for your class's other specs or roles." },
    groupUpgrade = { "파티나 공격대에 있을 때 장비 툴팁에 가장 이득이 큰 세 명을 보여줍니다. 착용 장비 전체 점수 대비 상승률이며, 가까이 있는 파티원의 장비를 전투 밖에서 차례로 확인합니다. ~는 특성을 확인하지 못한 추정값입니다.",
        "In a group, gear tooltips list the three members who gain most, as a share of their whole gear score. Nearby members are checked one by one out of combat. ~ marks an estimate without known talents." },
    tooltipCompact = { "아이템 툴팁을 기본 1줄 요약으로 접어 깔끔하게 보여주고, Shift 키를 누르고 있을 때만 출처·다른 특성 상세 줄을 펼칩니다.",
        "Folds the tooltip section into a single compact score line and expands full sources and spec hints while holding Shift." },
    lootRollBadge = { "던전·공격대 주사위 굴림 창 아래에 내 특성별 업그레이드 비율을 바로 표시합니다.",
        "Shows your spec upgrade percentage right under dungeon and raid loot roll frames." },
    lootRollHistory = { "누가 무엇을 골라 몇을 굴렸는지, 공격대 경매에서 얼마에 낙찰됐는지, 누가 무엇을 받았는지 저장합니다. (/bzgear rolls)",
        "Saves who picked and rolled what, raid auction bids and prices, and who received what. (/bzgear rolls)" },
    lootRollAuto = { "전리품 주사위, 파티 /주사위, 공격대 경매가 시작되면 기록 창을 엽니다. 게임의 주사위 단추는 가리지 않게 비켜 섭니다.",
        "Opens the record when a loot roll, a group /roll or a raid auction starts. It moves aside from the game's roll buttons." },
    lootRollClose = { "저절로 열린 창을 마지막 결과가 나온 뒤 몇 초 뒤에 닫을지 정합니다. 마우스를 올려 두면 닫히지 않습니다. 0이면 닫지 않습니다.",
        "How long a window that opened by itself stays after the last result. It stays while your mouse is over it. 0 keeps it open." },
    showEquipCompare = {
        "아이템에 마우스를 올리면 Shift 키를 누르지 않아도 현재 착용 중인 장비 비교 툴팁을 나란히 표시합니다.",
        "Automatically displays your currently equipped item comparison tooltip side-by-side without holding Shift." },
    iconShown = { "게임 화면에 떠 있는 실행 아이콘을 보여줍니다. 드래그해서 옮길 수 있습니다.",
        "Shows a launcher icon on the game screen. You can drag it anywhere." },
    learn = {
        "던전·필드에서 줍거나 퀘스트 보상·상인에서 본 장비 중 데이터에 획득처가 없는 것을 자동으로 기록해, 툴팁과 목록에 '(직접 확인)'으로 보여줍니다.",
        "Gear you loot, get as quest rewards or see at vendors that has no source in the data is recorded "
            .. "automatically and shown as '(seen by you)' in tooltips and lists." },
    mainAlpha = { "추천 장비 창 배경의 불투명도입니다. 값이 클수록 배경이 진해집니다. (30~100%)",
        "Background opacity of the gear window. Higher is more solid. (30~100%)" },
    capPreset = { "60레벨 적중·숙련 상한 기준을 고릅니다. 레이드(+3), 던전(+2), 정예(+1), PvP(+0) 중 선택합니다.",
        "Choose the level-60 hit and expertise cap target: Raid Boss (+3), Dungeon (+2), Target (+1), or PvP (+0)." },
    reset = { "추천 장비 창과 화면 실행 아이콘의 위치를 초기 위치로 되돌립니다.",
        "Resets the gear window and floating launcher icon back to their default positions." },
}

local function percent(value) return ("%d%%"):format(floor(value * 100 + 0.5)) end
local function chance(value) return ("<%.1f%%"):format(value) end
local function count(value) return ("%d"):format(value) .. ns.T("개", "") end

local function column(parent, x)
    return { parent = parent, x = x, y = 0 }
end

local function put(col, region, height, dx, gap)
    col.y = col.y + (gap or 0)
    region:SetPoint("TOPLEFT", col.parent, "TOPLEFT", col.x + (dx or 0), -col.y)
    col.y = col.y + height
    return region
end

local function section(col, ko, en)
    return put(col, W.Section(col.parent, { ko, en }), 22, 10, col.y > 0 and 12 or 2)
end

local function boolCheck(parent, key)
    return W.Check(parent, {
        text = NAMES[key], tip = TIPS[key],
        get = function() return ns.db[key] == true end,
        set = function(on) O.Set(key, on) end,
    })
end

local QUALITIES = {
    [0] = { "하급", "Poor" }, { "일반", "Common" }, { "고급", "Uncommon" }, { "희귀", "Rare" },
    { "영웅", "Epic" }, { "전설", "Legendary" },
}
local MATERIALS = { { "천", "Cloth" }, { "가죽", "Leather" }, { "사슬", "Mail" }, { "판금", "Plate" } }
local PANEL_TOPICS = { "filters", "level", "class-view", "language" }

function O.Filters(parent)
    W = W or ns.Widgets
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetSize(FILTER_WIDTH, FILTER_HEIGHT)
    local parts = {}
    local function keep(part)
        parts[#parts + 1] = part
        return part
    end
    local function check(col, key)
        return put(col, keep(boolCheck(panel, key)), 22)
    end

    local left = column(panel, 0)
    section(left, "요구 레벨", "Required level")
    local lowest = keep(W.Number(panel, { min = 1, max = 99, step = 1, bigStep = 5, width = 92, maxLetters = 2,
        get = function() return (O.Range()) end,
        set = function(value)
            local _, hi = O.Range()
            O.SetRange(value, max(value, hi))
        end }))
    put(left, lowest.frame, 26, 0, 2)
    local dash = W.Label(panel, "~")
    dash:SetPoint("LEFT", lowest.frame, "RIGHT", 5, 0)
    local highest = keep(W.Number(panel, { min = 1, max = 99, step = 1, bigStep = 5, width = 92, maxLetters = 2,
        get = function()
            local _, hi = O.Range()
            return hi
        end,
        set = function(value)
            local lo = O.Range()
            O.SetRange(min(lo, value), value)
        end }))
    highest.frame:SetPoint("LEFT", lowest.frame, "RIGHT", 18, 0)
    local auto = W.Button(panel, { text = NAMES.auto, width = 92, tip = TIPS.auto,
        onClick = function() O.ResetRange() end })
    put(left, auto, 24, 0, 0)
    local autoNote = W.Label(panel, nil, "GameFontDisableSmall")
    autoNote:SetPoint("LEFT", auto, "RIGHT", 8, 0)
    panel.lowest, panel.highest, panel.auto = lowest, highest, auto

    section(left, "조건", "Conditions")
    for _, key in ipairs({ "upgradeOnly", "sourcedOnly", "classFilter", "mobCut" }) do
        panel[key] = check(left, key)
    end

    section(left, "방어구 재질", "Armor materials")
    panel.materials = {}
    local materialY = left.y
    for kind, name in ipairs(MATERIALS) do
        local box = keep(W.Check(panel, { text = name, width = 100,
            get = function() return O.MaterialOn(kind) end,
            set = function(on) O.SetMaterial(kind, on) end }))
        box:SetPoint("TOPLEFT", panel, "TOPLEFT", ((kind - 1) % 2) * 110, -(materialY + floor((kind - 1) / 2) * 22))
        panel.materials[kind] = box
    end
    left.y = materialY + 44

    section(left, "등급", "Quality")
    panel.qualities = {}
    local qualityY = left.y
    for quality = 0, 5 do
        local box = keep(W.Check(panel, { text = QUALITIES[quality], width = 72,
            get = function() return ns.db.qual[quality] == true end,
            set = function(on) O.SetQuality(quality, on) end }))
        box:SetPoint("TOPLEFT", panel, "TOPLEFT", (quality % 3) * 74, -(qualityY + floor(quality / 3) * 22))
        box.text:SetTextColor(W.QualityColor(quality))
        panel.qualities[quality] = box
    end
    left.y = qualityY + 44

    local middle = column(panel, 240)
    section(middle, "출처", "Sources")
    for _, key in ipairs({ "crafting", "quests", "dungeonSources", "raidSources", "auction", "unknownItems" }) do
        panel[key] = check(middle, key)
    end
    local chanceLabel = put(middle, W.Label(panel, NAMES.minChance), 22, 2, 6)
    local dropRate = keep(W.Number(panel, { min = 0, max = 20, step = 0.5, bigStep = 2, width = 96, input = false,
        text = NAMES.minChance, tip = TIPS.minChance, format = chance,
        get = function() return ns.db.minChance end,
        set = function(value) O.Set("minChance", value) end }))
    dropRate.frame:SetPoint("LEFT", chanceLabel, "LEFT", 112, 0)
    panel.minChance = dropRate

    section(middle, "구매 조건", "Purchase requirements")
    for _, key in ipairs({ "currencyOffers", "reputationOffers", "rankOffers" }) do
        panel[key] = check(middle, key)
    end
    local rowsLabel = put(middle, W.Label(panel, NAMES.perSlot), 22, 2, 8)
    local perSlot = keep(W.Number(panel, { min = 2, max = 10, step = 1, width = 96, input = false,
        text = NAMES.perSlot, tip = TIPS.perSlot, format = count,
        get = function() return ns.db.perSlot end,
        set = function(value) O.Set("perSlot", value) end }))
    perSlot.frame:SetPoint("LEFT", rowsLabel, "LEFT", 112, 0)
    panel.perSlot = perSlot

    local right = column(panel, 480)
    section(right, "정렬", "Sort")
    local sorted = ns.Rules and ns.Rules.sortStats or {}
    panel.recommended = put(right, keep(W.Check(panel, { text = NAMES.recommended,
        get = function()
            local chosen = ns.db.sortStats
            return type(chosen) ~= "table" or next(chosen) == nil
        end,
        set = function() O.ClearSortStats() end })), 24)
    panel.sortStats = {}
    local sortY = right.y
    for i, stat in ipairs(sorted) do
        local key = stat.key
        local box = keep(W.Check(panel, { text = { stat.ko, stat.en }, width = 106,
            get = function()
                local chosen = ns.db.sortStats
                return type(chosen) == "table" and chosen[key] == true
            end,
            set = function(on) O.SetSortStat(key, on) end }))
        box:SetPoint("TOPLEFT", panel, "TOPLEFT", 480 + ((i - 1) % 2) * 110, -(sortY + floor((i - 1) / 2) * 22))
        panel.sortStats[key] = box
    end
    right.y = sortY + floor((#sorted + 1) / 2) * 22
    local sortNote = W.Label(panel, NAMES.sortNote, "GameFontDisableSmall")
    put(right, sortNote, 16, 4, 6)

    function panel:Sync()
        for i = 1, #parts do parts[i]:Sync() end
        local _, _, automatic = O.Range()
        if automatic then
            W.SetText(autoNote, "자동(현재-10)", "Auto (Lv-10)")
        else
            W.SetText(autoNote, nil)
        end

        local heaviest = ns.Rules and ns.Rules.Armor(O.ViewClass(), ns.player.level) or 4
        for kind, box in ipairs(self.materials) do W.Enable(box, kind <= heaviest) end
    end

    local function sync()
        if panel:IsVisible() then panel:Sync() end
    end
    local function later() Core.Defer(panel, sync) end
    local function shown()
        for i = 1, #PANEL_TOPICS do Core.Listen(PANEL_TOPICS[i], later) end
        panel:Sync()
    end
    panel:SetScript("OnShow", shown)
    panel:SetScript("OnHide", function()
        for i = 1, #PANEL_TOPICS do Core.Unlisten(PANEL_TOPICS[i], later) end
        Core.Cancel(panel)
    end)
    if panel:IsVisible() then shown() end
    return panel
end

function O.Donate()
    local url = donateURL()
    if not url then return false end
    W = W or ns.Widgets
    local lib = ns.BzSettings or _G.BayzUISettings
    if type(lib) == "table" and type(lib.OpenDonate) == "function" then
        return lib.OpenDonate({
            addon = ADDON,
            icon = W and W.ICON,
            accent = W and W.ACCENT,
            url = url,
            text = ns.T,
            title = { "후원", "Support" },
            prompt = { "도움이 되셨다면 커피 한 잔으로 응원해 주세요! (Ctrl+C로 복사)",
                "If you find this useful, you can support me with a coffee! (Ctrl+C to copy)" },
        }) ~= nil
    end
    return false
end

local changing = false

local function own(fn)
    return function(...)
        changing = true
        local ok, problem = pcall(fn, ...)
        changing = false
        if not ok then error(problem, 0) end
    end
end

local WINDOW_TOPICS = { "filters", "tooltip", "roll-log", "roll-log", "roll-log", "roll-log", "roll-log", "roll-log", "icon", "learn", "look", "level", "class-view", "language", "score", "spec" }

local function redraw()
    if window then window:Refresh() end
end

local function noticed()
    if not changing then Core.Defer(WINDOW_TOPICS, redraw) end
end

local function onOff(key)
    return { kind = "toggle", key = key, text = NAMES[key], tip = TIPS[key],
        get = function() return ns.db[key] == true end,
        set = own(function(on) O.Set(key, on) end) }
end

local function languageEntries()
    local entries = {}
    for i, option in ipairs(ns.LANGUAGE_OPTIONS) do
        entries[i] = { value = option.code, text = { option.ko, option.en } }
    end
    return entries
end

local function chosenLanguage()
    local choice = ns.NormalizeLang(ns.db.lang)
    if choice == "esMX" then choice = "esES" end
    return choice
end

local function capPresetEntries()
    local entries = {}
    local order = ns.Rules and ns.Rules.capPresetOrder or {}
    local presets = ns.Rules and ns.Rules.capPresets or {}
    for i = 1, #order do
        local preset = presets[order[i]]
        if preset then entries[#entries + 1] = { value = preset.key, text = { preset.ko, preset.en } } end
    end
    return entries
end

local function chosenCapPreset()
    local key = ns.db and ns.db.capPreset
    local presets = ns.Rules and ns.Rules.capPresets
    if type(key) == "string" and presets and presets[key] then return key end
    return "raid"
end

local function has(name)
    local part = ns[name]
    return type(part) == "table" and type(part.Toggle) == "function"
end

local function toggleOther(name)
    if has(name) then ns[name].Toggle() end
end

local function describe()
    local materials, qualities, stats = {}, {}, {}
    for kind, name in ipairs(MATERIALS) do

        materials[kind] = { value = kind, text = name, enabled = function()
            return kind <= (ns.Rules and ns.Rules.Armor(O.ViewClass(), ns.player.level) or 4)
        end }
    end
    for quality = 0, 5 do
        qualities[quality + 1] = { value = quality, text = QUALITIES[quality],
            color = function() return { W.QualityColor(quality) } end }
    end
    for i, stat in ipairs(ns.Rules and ns.Rules.sortStats or {}) do
        stats[i] = { value = stat.key, text = { stat.ko, stat.en } }
    end

    local general = { key = "general", text = { "기본 설정", "General" }, sections = {
        { column = 1, text = { "툴팁", "Tooltips" }, rows = {
            onOff("itemTooltip"),
            onOff("tooltipMultiSpec"),
            onOff("groupUpgrade"),
            onOff("tooltipCompact"),
            onOff("lootRollBadge"),
            { kind = "toggle", key = "showEquipCompare", text = NAMES.showEquipCompare, tip = TIPS.showEquipCompare,
              enabled = function() return O.CompareOwner() == nil end,
              get = compareOn, set = own(function(on) O.Set("showEquipCompare", on) end) },
            { kind = "note", key = "compareNote", hidden = function() return O.CompareOwner() == nil end,
              text = function() return { "%s에서 설정합니다", "Set in %s", O.CompareOwner() or "" } end },
        } },
        { column = 1, text = { "주사위 기록", "Roll record" }, rows = {
            onOff("lootRollHistory"),
            onOff("lootRollAuto"),
            { kind = "number", key = "lootRollClose", text = NAMES.lootRollClose, tip = TIPS.lootRollClose, min = 0, max = 60, step = 5,
              get = function() return ns.db.lootRollClose end, set = own(function(value) O.Set("lootRollClose", value) end) },
        } },
        { column = 1, text = { "획득처 기록", "Source records" }, rows = { onOff("learn"), onOff("learnNotify") } },
        { column = 1, text = { "점수 기준", "Scoring" }, rows = {
            { kind = "choice", key = "capPreset", text = NAMES.capPreset, tip = TIPS.capPreset, list = true,
              options = capPresetEntries, get = chosenCapPreset, set = own(function(value) O.SetCapPreset(value) end) },
        } },
        { column = 2, text = { "화면", "Screen" }, rows = {
            { kind = "choice", key = "language", text = { "언어", "Language" }, list = true, options = languageEntries,
              get = chosenLanguage, set = own(function(code) ns.SetLang(code) end) },
            onOff("iconShown"),
            { kind = "number", key = "mainAlpha", text = NAMES.mainAlpha, tip = TIPS.mainAlpha, min = 0.3, max = 1,
              step = 0.05, format = percent,
              get = function() return ns.db.mainAlpha end, set = own(function(value) O.Set("mainAlpha", value) end) },
            { kind = "action", key = "reset", text = { "창 위치 초기화", "Reset Window Pos" }, tip = TIPS.reset,
              run = own(function(win)
                  O.ResetPlaces()
                  win:Notice({ "창 위치를 초기화했습니다.", "Window position reset." })
              end) },
        } },
        { column = 2, text = { "창", "Windows" }, rows = {

            { kind = "action", key = "openMain", text = { "추천 장비 창", "Gear window" }, button = { "열기", "Open" },
              enabled = function() return has("Window") end, run = function() toggleOther("Window") end },
            { kind = "action", key = "openSearch", text = { "아이템 검색", "Item search" }, button = { "열기", "Open" },
              enabled = function() return has("Search") end, run = function() toggleOther("Search") end },
            { kind = "action", key = "openWish", text = { "위시리스트", "Wish List" }, button = { "열기", "Open" },
              enabled = function() return ns.Forever ~= nil and type(ns.Forever.OpenWishlistModal) == "function" end,
              run = function() if ns.Forever and ns.Forever.OpenWishlistModal then ns.Forever.OpenWishlistModal() end end },
            { kind = "action", key = "openRollLog", text = { "주사위 입찰 기록", "Loot Roll History" }, button = { "열기", "Open" },
              enabled = function() return ns.LootRollBadge ~= nil and type(ns.LootRollBadge.ToggleHistory) == "function" end,
              run = function() if ns.LootRollBadge and ns.LootRollBadge.ToggleHistory then ns.LootRollBadge.ToggleHistory() end end },
            { kind = "action", key = "openSimExport", text = { "장비 JSON 내보내기", "Export Gear JSON" }, button = { "열기", "Open" },
              enabled = function() return ns.Forever ~= nil and type(ns.Forever.OpenSimExportModal) == "function" end,
              run = function() if ns.Forever and ns.Forever.OpenSimExportModal then ns.Forever.OpenSimExportModal() end end },
        } },
    } }

    local filters = { key = "filters", text = { "필터", "Filters" }, sections = {
        { column = 1, text = { "요구 레벨", "Required level" }, rows = {
            { kind = "number", key = "lowest", text = { "최저 레벨", "Lowest level" }, min = 1, max = 99, step = 1,
              bigStep = 5,
              get = function() return (O.Range()) end,
              set = own(function(value)
                  local _, hi = O.Range()
                  O.SetRange(value, max(value, hi))
              end) },
            { kind = "number", key = "highest", text = { "최고 레벨", "Highest level" }, min = 1, max = 99, step = 1,
              bigStep = 5,
              get = function()
                  local _, hi = O.Range()
                  return hi
              end,
              set = own(function(value)
                  local lo = O.Range()
                  O.SetRange(min(lo, value), value)
              end) },
            { kind = "action", key = "auto", text = NAMES.auto, tip = TIPS.auto,
              button = function()
                  local _, _, automatic = O.Range()
                  if automatic then return { "자동(현재-10)", "Auto (Lv-10)" } end
                  return { "켜기", "Turn on" }
              end,
              run = own(function() O.ResetRange() end) },
        } },
        { column = 1, text = { "등급", "Quality" }, rows = {
            { kind = "multi", key = "qualities", columns = 2, options = qualities,
              get = function(quality) return ns.db.qual[quality] == true end,
              set = own(function(quality, on) O.SetQuality(quality, on) end) },
        } },
        { column = 2, text = { "조건", "Conditions" }, rows = {
            onOff("upgradeOnly"), onOff("sourcedOnly"), onOff("classFilter"), onOff("mobCut"),
        } },
        { column = 2, text = { "방어구 재질", "Armor materials" }, rows = {
            { kind = "multi", key = "materials", columns = 2, options = materials,
              get = function(kind) return O.MaterialOn(kind) end,
              set = own(function(kind, on) O.SetMaterial(kind, on) end) },
        } },
    } }

    local sources = { key = "sources", text = { "출처", "Sources" }, sections = {
        { column = 1, text = { "출처", "Sources" }, rows = {
            onOff("crafting"), onOff("quests"), onOff("dungeonSources"), onOff("raidSources"), onOff("auction"),
            onOff("unknownItems"),
            { kind = "number", key = "minChance", text = NAMES.minChance, tip = TIPS.minChance, min = 0, max = 20,
              step = 0.5, bigStep = 2, format = chance,
              get = function() return ns.db.minChance end, set = own(function(value) O.Set("minChance", value) end) },
        } },
        { column = 2, text = { "구매 조건", "Purchase requirements" }, rows = {
            onOff("currencyOffers"), onOff("reputationOffers"), onOff("rankOffers"),
        } },
    } }

    local lists = { key = "lists", text = { "목록", "Lists" }, sections = {
        { column = 1, text = { "표시", "Display" }, rows = {
            { kind = "number", key = "perSlot", text = NAMES.perSlot, tip = TIPS.perSlot, min = 2, max = 10, step = 1,
              format = count,
              get = function() return ns.db.perSlot end, set = own(function(value) O.Set("perSlot", value) end) },
        } },
        { column = 1, text = { "정렬", "Sort" }, rows = {
            { kind = "toggle", key = "recommended", text = NAMES.recommended,
              get = function()
                  local chosen = ns.db.sortStats
                  return type(chosen) ~= "table" or next(chosen) == nil
              end,
              set = own(function() O.ClearSortStats() end) },
            { kind = "note", key = "sortNote", text = NAMES.sortNote, lines = 2 },
        } },
        { column = 2, text = { "정렬 스탯", "Sort by stats" }, rows = {
            { kind = "multi", key = "sortStats", columns = 2, options = stats,
              get = function(key)
                  local chosen = ns.db.sortStats
                  return type(chosen) == "table" and chosen[key] == true
              end,
              set = own(function(key, on) O.SetSortStat(key, on) end) },
        } },
    } }

    local Swap = ns.SetSwap
    local swapOn = function() return ns.db.setSwap == true end
    local function setChoice(key, ko, en)
        return { kind = "choice", key = "set_" .. key, text = { ko, en }, list = true, enabled = swapOn,
            tip = { "게임의 장비 관리 창에서 만든 세트 가운데 고릅니다. 고르는 것만으로는 장비가 바뀌지 않습니다.",
                "Pick one of the sets made in the game's equipment manager. Picking one does not change your gear." },
            options = function()
                local chosen, listed = Swap.Get(key), false
                local entries = { { value = "", text = { "사용 안 함", "Not used" } } }
                for _, name in ipairs(Swap.Names()) do
                    entries[#entries + 1] = { value = name, text = name }
                    if name == chosen then listed = true end
                end
                if chosen ~= "" and not listed then entries[#entries + 1] = { value = chosen, text = chosen } end
                return entries
            end,
            get = function() return Swap.Get(key) end,
            set = own(function(name) Swap.Set(key, name) end) }
    end
    local gearSets = { key = "sets", text = { "세트 교체", "Set swap" }, sections = {
        { column = 1, text = { "장비 세트 자동 교체", "Automatic set swap" }, rows = {
            { kind = "toggle", key = "setSwap", text = { "특성·장소가 바뀌면 세트 교체", "Swap sets on spec or place change" },
              tip = { "특성을 바꾸거나 던전·공격대·전장에 드나들 때 아래에서 고른 세트를 입습니다. 전투 중이거나 낚싯대를 들고 있으면 끝난 뒤에 바꿉니다.",
                  "Puts on the set picked here when you change spec or enter or leave a dungeon, raid or battleground. In combat or with a fishing pole in hand it waits until that ends." },
              get = swapOn, set = own(function(on) Swap.SetOn(on) end) },
            { kind = "note", key = "setSwapNote", lines = 2,
              text = { "장소 세트를 먼저 쓰고, 없으면 특성 세트를 입습니다.", "The place set comes first; without one, the spec set is used." } },
        } },
        { column = 1, text = { "특성별 세트", "Sets by spec" }, rows = {
            setChoice("spec1", "첫 번째 특성", "First spec"), setChoice("spec2", "두 번째 특성", "Second spec"),
        } },
        { column = 2, text = { "장소별 세트", "Sets by place" }, rows = {
            setChoice("dungeon", "던전", "Dungeon"), setChoice("raid", "공격대", "Raid"),
            setChoice("pvp", "전장", "Battleground"), setChoice("world", "그 밖의 곳", "Everywhere else"),
        } },
    } }

    local about = { key = "about", text = { "정보", "About" }, sections = {
        { column = 1, text = { "점수", "Scores" }, rows = {
            { kind = "note", key = "estimate", lines = 1,
              text = { "직업·역할별 가중치 추정 점수", "Role-based stat weight estimates" } },
        } },
        { column = 2, text = { "후원", "Support" }, rows = {
            { kind = "action", key = "donate", text = { "후원", "Support" }, tone = "gold",
              hidden = function() return donateURL() == nil end, run = function() O.Donate() end },
        } },
    } }

    return {
        name = NAME, icon = W.ICON, accent = W.ACCENT, media = nil, text = ns.T,
        title = { "BayzUI 추천 장비 설정", "BayzUI Best Gear Finder Settings" },
        help = { "항목에 마우스를 올리면 설명이 여기에 나옵니다.", "Point at a setting to read about it here." },

        words = {
            on = { "켬", "On" }, off = { "끔", "Off" }, close = { "닫기", "Close" },
            hint = { "제목을 끌어 창 이동  ·  설정은 변경 즉시 적용",
                "Drag the title to move this window. Changes apply immediately." },
        },
        place = function() return ns.db and ns.db.cfgPoint or nil end,
        onMove = function(point, relPoint, x, y)
            if ns.db then ns.db.cfgPoint = { point, relPoint, x, y } end
        end,
        onShow = function() for i = 1, #WINDOW_TOPICS do Core.Listen(WINDOW_TOPICS[i], noticed) end end,
        onHide = function()
            for i = 1, #WINDOW_TOPICS do Core.Unlisten(WINDOW_TOPICS[i], noticed) end
            Core.Cancel(WINDOW_TOPICS)
        end,
        -- a new file is only read after the game is restarted: until then there is no such tab
        tabs = Swap and { general, filters, sources, lists, gearSets, about }
            or { general, filters, sources, lists, about },
    }
end

local function settingsWindow()
    if window then return window end
    local lib = ns.BzSettings or _G.BayzUISettings
    if type(lib) ~= "table" or type(lib.New) ~= "function" then return nil end
    W = W or ns.Widgets
    window = lib.New(describe())
    return window
end

function O.IsOpen()
    return window ~= nil and window:IsOpen()
end

function O.Open(section)
    local win = settingsWindow()
    if not win then return nil end
    return win:Open(section)
end

function O.Close()
    if window then window:Close() end
end

function O.Toggle()
    if O.IsOpen() then
        O.Close()
        return false
    end
    return O.Open() ~= nil
end

function _G.BayzUI_BestGear_OnAddonCompartmentClick(_, button)
    if button == "RightButton" then O.Toggle() elseif ns.Window and ns.Window.Toggle then ns.Window.Toggle() end
end

local canvas

local function registerCanvas()
    if canvas then return end
    if Core.InCombat() then return end
    Core.Off("PLAYER_REGEN_ENABLED", registerCanvas)
    local lib = ns.BzSettings or _G.BayzUISettings
    if type(lib) ~= "table" or type(lib.RegisterCanvas) ~= "function" then return end
    W = W or ns.Widgets
    local panel, category = lib.RegisterCanvas({
        name = TITLE,
        title = TITLE,
        icon = W and W.ICON,
        accent = W and W.ACCENT,
        command = "/bzgear config",
        text = ns.T,
        description = { "내 직업과 레벨에 맞는 추천 장비와 획득처를 역할별로 비교합니다.",
            "Compares recommended gear and where it comes from for your class and level, by role." },
        openLabel = function() return ns.T("설정", "Settings") .. " (/bzgear config)" end,
        onOpen = function() O.Open() end,
        secondaryLabel = function() return ns.T("추천 장비 열기", "Open Best Gear Finder") .. " (/bzgear)" end,
        onSecondary = function() if ns.Window and ns.Window.Toggle then ns.Window.Toggle() end end,
        slashHint = { "채팅창에 /bzgear config 명령어를 입력해도 설정을 열 수 있습니다.",
            "Type /bzgear config in chat to open settings." },
    })
    if panel then
        canvas = panel
        O.canvas = panel
        O.category = category
    end
end

Core.Ready(function()
    if Core.InCombat() then
        Core.On("PLAYER_REGEN_ENABLED", registerCanvas)
    else
        registerCanvas()
    end
end)
