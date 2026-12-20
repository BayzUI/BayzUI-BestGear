local ADDON, ns = ...

local type, pairs, tonumber, tostring, next, rawget = type, pairs, tonumber, tostring, next, rawget
local floor, max, min, abs = math.floor, math.max, math.min, math.abs
local char, sort = string.char, table.sort

local Core = ns.Core

local Stats = {}
ns.Stats = Stats

local KEPT_READER, BUILT_FORMAT = 1, 1
local fixed = _G.BayzUICatalogV1

function Stats.NewCache(limit)
    local half = max(1, floor((tonumber(limit) or 2) / 2))
    local young, old, youngCount, oldCount = {}, {}, 0, 0
    local cache = { limit = half * 2 }
    function cache.set(key, value)
        if young[key] == nil then
            if old[key] ~= nil then
                old[key] = nil
                oldCount = oldCount - 1
            end
            if youngCount >= half then
                old, oldCount, young, youngCount = young, youngCount, {}, 0
            end
            youngCount = youngCount + 1
        end
        young[key] = value
    end
    function cache.get(key)
        local value = young[key]
        if value ~= nil then return value end
        value = old[key]
        if value ~= nil then cache.set(key, value) end
        return value
    end
    function cache.drop(key)
        if young[key] ~= nil then
            young[key] = nil
            youngCount = youngCount - 1
        end
        if old[key] ~= nil then
            old[key] = nil
            oldCount = oldCount - 1
        end
    end
    function cache.wipe()
        if youngCount + oldCount > 0 then young, old, youngCount, oldCount = {}, {}, 0, 0 end
    end
    function cache.size() return youngCount + oldCount end
    return cache
end

Stats.Keys = {
    { key = "armor", ko = "방어도", en = "Armor" },
    { key = "str", ko = "힘", en = "Strength" },
    { key = "agi", ko = "민첩성", en = "Agility" },
    { key = "sta", ko = "체력", en = "Stamina" },
    { key = "int", ko = "지능", en = "Intellect" },
    { key = "spi", ko = "정신력", en = "Spirit" },
    { key = "ap", ko = "전투력", en = "Attack power" },
    { key = "rap", ko = "원거리 전투력", en = "Ranged attack power" },
    { key = "feralAp", ko = "야성 전투력", en = "Feral attack power" },
    { key = "sp", ko = "주문력", en = "Spell power" },
    { key = "spDamage", ko = "주문 공격력", en = "Spell damage" },
    { key = "spArcane", ko = "비전 주문력", en = "Arcane spell damage" },
    { key = "spFire", ko = "화염 주문력", en = "Fire spell damage" },
    { key = "spFrost", ko = "냉기 주문력", en = "Frost spell damage" },
    { key = "spNature", ko = "자연 주문력", en = "Nature spell damage" },
    { key = "spShadow", ko = "암흑 주문력", en = "Shadow spell damage" },
    { key = "spHoly", ko = "신성 주문력", en = "Holy spell damage" },
    { key = "heal", ko = "치유량", en = "Healing" },
    { key = "mp5", ko = "5초당 마나 회복", en = "Mana per 5 sec" },
    { key = "hp5", ko = "5초당 생명력 회복", en = "Health per 5 sec" },
    { key = "hit", ko = "적중도", en = "Hit rating" },
    { key = "spellHit", ko = "주문 적중도", en = "Spell hit rating" },
    { key = "crit", ko = "치명타", en = "Critical strike" },
    { key = "physCrit", ko = "물리 치명타", en = "Physical critical strike" },
    { key = "spellCrit", ko = "주문 치명타", en = "Spell critical strike" },
    { key = "haste", ko = "가속", en = "Haste" },
    { key = "spellHaste", ko = "주문 가속", en = "Spell haste" },
    { key = "wpndmg", ko = "무기 공격력", en = "Weapon damage" },
    { key = "expertise", ko = "숙련도", en = "Expertise rating" },
    { key = "spellPen", ko = "주문 관통력", en = "Spell penetration" },
    { key = "def", ko = "방어 숙련도", en = "Defense" },
    { key = "dodge", ko = "회피", en = "Dodge" },
    { key = "parry", ko = "무기 막기", en = "Parry" },
    { key = "block", ko = "방패 막기", en = "Block" },
    { key = "blockValue", ko = "방패 피해 방어량", en = "Block value" },
    { key = "resArcane", ko = "비전 저항력", en = "Arcane resistance" },
    { key = "resFire", ko = "화염 저항력", en = "Fire resistance" },
    { key = "resFrost", ko = "냉기 저항력", en = "Frost resistance" },
    { key = "resNature", ko = "자연 저항력", en = "Nature resistance" },
    { key = "resShadow", ko = "암흑 저항력", en = "Shadow resistance" },
    { key = "resHoly", ko = "신성 저항력", en = "Holy resistance" },
}

local OTHER_LABELS = {
    dps = { ko = "초당 공격력", en = "DPS" },
    dpsMain = { ko = "주무기 초당 공격력", en = "Main-hand DPS" },
    dpsOff = { ko = "보조 무기 초당 공격력", en = "Off-hand DPS" },
    dpsRanged = { ko = "원거리 무기 초당 공격력", en = "Ranged weapon DPS" },
    speed = { ko = "무기 속도", en = "Weapon speed" },
    weaponType = { ko = "무기 종류", en = "Weapon type" },
    effects = { ko = "발동·사용 효과", en = "Proc / Use effects" },
}
local keyRows = {}
for i = 1, #Stats.Keys do keyRows[Stats.Keys[i].key] = Stats.Keys[i] end

function Stats.Label(key)
    local row = keyRows[key] or OTHER_LABELS[key]
    if row then return ns.T(row.ko, row.en) end
    return type(key) == "string" and key or ""
end

local TOKENS = {
    { "ITEM_MOD_STRENGTH_SHORT", "str" }, { "ITEM_MOD_AGILITY_SHORT", "agi" }, { "ITEM_MOD_STAMINA_SHORT", "sta" },
    { "ITEM_MOD_INTELLECT_SHORT", "int" }, { "ITEM_MOD_SPIRIT_SHORT", "spi" },
    { "RESISTANCE0_NAME", "armor" }, { "ITEM_MOD_EXTRA_ARMOR_SHORT", "armor" },
    { "ITEM_MOD_DAMAGE_PER_SECOND_SHORT", "dps" },
    { "ITEM_MOD_ATTACK_POWER_SHORT", "ap" }, { "ITEM_MOD_MELEE_ATTACK_POWER_SHORT", "ap" },
    { "ITEM_MOD_RANGED_ATTACK_POWER_SHORT", "rap" }, { "ITEM_MOD_FERAL_ATTACK_POWER_SHORT", "feralAp" },
    { "ITEM_MOD_SPELL_POWER_SHORT", "spBoth" }, { "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT", "spHurt" },
    { "ITEM_MOD_HEALING_DONE_SHORT", "spHeal" }, { "ITEM_MOD_SPELL_HEALING_DONE_SHORT", "spHeal" },
    { "ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT", "spArcane" }, { "ITEM_MOD_FIRE_DAMAGE_DONE_SHORT", "spFire" },
    { "ITEM_MOD_FROST_DAMAGE_DONE_SHORT", "spFrost" }, { "ITEM_MOD_NATURE_DAMAGE_DONE_SHORT", "spNature" },
    { "ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT", "spShadow" }, { "ITEM_MOD_HOLY_DAMAGE_DONE_SHORT", "spHoly" },
    { "ITEM_MOD_MANA_REGENERATION_SHORT", "mp5" }, { "ITEM_MOD_POWER_REGEN0_SHORT", "mp5" },
    { "ITEM_MOD_HEALTH_REGEN_SHORT", "hp5" }, { "ITEM_MOD_HEALTH_REGENERATION_SHORT", "hp5" },
    { "ITEM_MOD_HIT_RATING_SHORT", "hit" }, { "ITEM_MOD_HIT_MELEE_RATING_SHORT", "hit" },
    { "ITEM_MOD_HIT_RANGED_RATING_SHORT", "hit" }, { "ITEM_MOD_HIT_SPELL_RATING_SHORT", "hitSpell" },
    { "ITEM_MOD_CRIT_RATING_SHORT", "crit" }, { "ITEM_MOD_CRIT_MELEE_RATING_SHORT", "crit" },
    { "ITEM_MOD_CRIT_RANGED_RATING_SHORT", "crit" }, { "ITEM_MOD_CRIT_SPELL_RATING_SHORT", "critSpell" },
    { "ITEM_MOD_HASTE_RATING_SHORT", "haste" }, { "ITEM_MOD_HASTE_MELEE_RATING_SHORT", "haste" },
    { "ITEM_MOD_HASTE_RANGED_RATING_SHORT", "haste" }, { "ITEM_MOD_HASTE_SPELL_RATING_SHORT", "hasteSpell" },
    { "ITEM_MOD_EXPERTISE_RATING_SHORT", "expertise" }, { "ITEM_MOD_SPELL_PENETRATION_SHORT", "spellPen" },
    { "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT", "def" }, { "ITEM_MOD_DODGE_RATING_SHORT", "dodge" },
    { "ITEM_MOD_PARRY_RATING_SHORT", "parry" }, { "ITEM_MOD_BLOCK_RATING_SHORT", "block" },
    { "ITEM_MOD_BLOCK_VALUE_SHORT", "blockValue" },
    { "ITEM_MOD_WEAPON_DAMAGE_SHORT", "wpndmg" },
    { "RESISTANCE1_NAME", "resHoly" }, { "RESISTANCE2_NAME", "resFire" }, { "RESISTANCE3_NAME", "resNature" },
    { "RESISTANCE4_NAME", "resFrost" }, { "RESISTANCE5_NAME", "resShadow" }, { "RESISTANCE6_NAME", "resArcane" },
    { "ITEM_MOD_HOLY_RESISTANCE_SHORT", "resHoly" }, { "ITEM_MOD_FIRE_RESISTANCE_SHORT", "resFire" },
    { "ITEM_MOD_NATURE_RESISTANCE_SHORT", "resNature" }, { "ITEM_MOD_FROST_RESISTANCE_SHORT", "resFrost" },
    { "ITEM_MOD_SHADOW_RESISTANCE_SHORT", "resShadow" }, { "ITEM_MOD_ARCANE_RESISTANCE_SHORT", "resArcane" },
}
local readingOf = {}
for i = 1, #TOKENS do readingOf[TOKENS[i][1]] = TOKENS[i][2] end

local SETTLED = { spBoth = "sp", spHurt = "spDamage", spHeal = "heal", hitSpell = "spellHit", critSpell = "spellCrit",
    hasteSpell = "spellHaste" }
local SPELL_ONLY = { { "hit", "hitSpell", "spellHit" }, { "crit", "critSpell", "spellCrit" },
    { "haste", "hasteSpell", "spellHaste" } }

local OWN_LINE = { str = true, agi = true, sta = true, int = true, spi = true, armor = true, dps = true }

local function gameText(name)
    local value = rawget(_G, name)
    if type(value) == "string" and value ~= "" and not Core.Secret(value) then return value end
    return nil
end

local function lowerLatin(letter) return char(letter:byte() + 32) end

local function fold(text) return (text:gsub("[A-Z]", lowerLatin)) end

local function trim(text)
    text = text:gsub("^[ \t]+", "")
    text = text:gsub("[ \t]+$", "")
    return text
end

local function toNumber(text)
    if type(text) ~= "string" then return nil end
    text = text:gsub("[,%+]", "")
    return tonumber(text)
end

local MAGIC = "[%^%$%(%)%.%[%]%*%+%-%?]"
local function patternOf(fmt, numeric)
    if not fmt then return nil end
    if numeric then fmt = fmt:gsub("%%c%%s", "%%s") end
    local out, at, n, places = {}, 1, #fmt, 0
    while at <= n do
        local ch = fmt:sub(at, at)
        if ch == "%" then
            if fmt:sub(at + 1, at + 1) == "%" then
                out[#out + 1] = "%%"
                at = at + 2
            else
                local stop, conv = fmt:match("^%%[%d%$%.%-%+ #]*()(%a)", at)
                if not conv then return nil end
                if numeric then
                    out[#out + 1] = "([%+%-]?%d[%d,%.]*)"
                elseif conv == "d" then
                    out[#out + 1] = "(%d+)"
                else
                    out[#out + 1] = "(.-)"
                end
                places = places + 1
                at = stop + 1
            end
        else
            out[#out + 1] = ch:find(MAGIC) and ("%" .. ch) or ch
            at = at + 1
        end
    end
    if places == 0 then return nil end
    return "^" .. table.concat(out) .. "$"
end

local words
local function gameWords()
    local locale = type(GetLocale) == "function" and GetLocale() or ""
    if words and words.locale == locale then return words end
    local w = { locale = locale, sentences = {}, labels = {}, classOf = {} }
    w.use = gameText("ITEM_SPELL_TRIGGER_ONUSE")
    w.proc = gameText("ITEM_SPELL_TRIGGER_ONPROC")
    w.equip = gameText("ITEM_SPELL_TRIGGER_ONEQUIP")
    w.loading = gameText("RETRIEVING_ITEM_INFO")
    w.unique = gameText("ITEM_UNIQUE")
    w.uniqueWorn = gameText("ITEM_UNIQUE_EQUIPPABLE")
    w.uniqueMany = patternOf(gameText("ITEM_UNIQUE_MULTIPLE"))
    w.family = patternOf(gameText("ITEM_LIMIT_CATEGORY_MULTIPLE"))
    w.classes = patternOf(gameText("ITEM_CLASSES_ALLOWED"))
    w.setName = patternOf(gameText("ITEM_SET_NAME"))
    w.setOn = patternOf(gameText("ITEM_SET_BONUS"))
    w.setOff = patternOf(gameText("ITEM_SET_BONUS_GRAY"))
    w.speed = gameText("SPEED")
    for i = 1, #TOKENS do
        local token, reading = TOKENS[i][1], TOKENS[i][2]
        local key = SETTLED[reading] or reading
        local label = gameText(token)
        if label and w.labels[fold(label)] == nil then w.labels[fold(label)] = key end
        local long = token:match("^(ITEM_MOD_.+)_SHORT$")
        local pattern = long and patternOf(gameText(long), true)
        if pattern then w.sentences[#w.sentences + 1] = { pattern = pattern, key = key } end
    end
    for _, name in pairs({ "LOCALIZED_CLASS_NAMES_MALE", "LOCALIZED_CLASS_NAMES_FEMALE" }) do
        local names = rawget(_G, name)
        if type(names) == "table" then
            for class, text in pairs(names) do
                if type(text) == "string" and type(class) == "string" then w.classOf[text] = class end
            end
        end
    end
    words = w
    return w
end

function Stats.Read(text)
    if type(text) ~= "string" or Core.Secret(text) then return nil end
    local w = gameWords()
    text = trim(text)
    for i = 1, #w.sentences do
        local entry = w.sentences[i]
        local amount = toNumber(text:match(entry.pattern))
        if amount and entry.key ~= "dps" then return { [entry.key] = amount } end
    end
    text = text:gsub("%.$", "")
    local amount, label = text:match("^([%+%-]?%d+) (.+)$")
    if not amount then label, amount = text:match("^(.+) ([%+%-]?%d+)$") end
    if not amount then return nil end
    local key = w.labels[fold(trim(label))]
    amount = toNumber(amount)
    if key and key ~= "dps" and amount then return { [key] = amount } end
    return nil
end

local function whole(value)
    value = Core.Num(value)
    if value and value > 0 and value == floor(value) then return value end
    return nil
end

local function parse(value)
    if type(value) == "number" then return whole(value) end
    if type(value) ~= "string" or Core.Secret(value) then return nil end
    local body = value:match("|Hitem:([%-%d:]+)|h") or value:match("^item:([%-%d:]+)$")
    if not body then return whole(tonumber(value)) end
    local id, enchant = body:match("^(%d+):?(%d*)")
    return whole(tonumber(id)), whole(tonumber(enchant))
end
Stats.Parse = parse

local sets = {}
local setStamp, seen = 0, {}
function Stats.SetStamp() return setStamp end
local function syncSet(id)
    local source=ns.SetText and ns.SetText[id] or false
    local data=ns.SetData and ns.SetData[id] or false
    local old=seen[id]
    if old and (old.source~=source or old.data~=data) then
        sets[id]=nil
        setStamp=setStamp+1
        seen[id]={source=source,data=data}
    end
end
function Stats.SetName(setID)
    local row = ns.SetText and ns.SetText[setID]
    if row then return row[1] end
    local data = ns.SetData and ns.SetData[setID]
    return data and data.name
end
local FOREVER_SET_PATTERNS = {
    { "모든 주문 및 효과에 의한 피해와 치유량이 최대 (%d+)만큼 증가", "sp", 1 },
    { "치유 주문 및 효과의 효력이 최대 (%d+)만큼 증가", "heal", 1 },
    { "주문력이 (%d+)만큼 증가", "sp", 1 },
    { "치유량이 (%d+)만큼 증가", "heal", 1 },
    { "전투력이 (%d+)만큼 증가", "ap", 1 },
    { "원거리 전투력이 (%d+)만큼 증가", "rap", 1 },
    { "매 5초마다 (%d+)의 마나가 회복", "mp5", 1 },
    { "5초당 (%d+)의 마나가 회복", "mp5", 1 },
    { "방어 숙련도가 (%d+)만큼 증가", "def", 1 },
    { "방패의 피해 방어량이 (%d+)만큼 증가", "blockValue", 1 },
    { "방어도가 (%d+)만큼 증가", "armor", 1 },
    { "주문 적중률이 ([%d%.]+)%%만큼 증가", "spellHit", 10 },
    { "적중률이 ([%d%.]+)%%만큼 증가", "hit", 10 },
    { "주문 극대화 적중률이 ([%d%.]+)%%만큼 증가", "spellCrit", 14 },
    { "주문 극대화 확률이 ([%d%.]+)%%만큼 증가", "spellCrit", 14 },
    { "치명타 적중률이 ([%d%.]+)%%만큼 증가", "crit", 14 },
    { "치명타 확률이 ([%d%.]+)%%만큼 증가", "crit", 14 },
    { "숙련도가 ([%d%.]+)%%만큼 증가", "expertise", 10 },
    { "회피 확률이 ([%d%.]+)%%만큼 증가", "dodge", 12 },
    { "무기 막기 확률이 ([%d%.]+)%%만큼 증가", "parry", 15 },
    { "방패 막기 확률이 ([%d%.]+)%%만큼 증가", "block", 5 },
    { "공격 속도가 ([%d%.]+)%%만큼 증가", "haste", 10 },
    { "주문 시전 속도가 ([%d%.]+)%%만큼 증가", "spellHaste", 10 },
    { "무기 공격력이 (%d+)만큼 증가", "wpndmg", 1 },
    { "[Ii]ncreases damage and healing done by magical spells and effects by up to (%d+)", "sp", 1 },
    { "[Ii]ncreases healing done by spells and effects by up to (%d+)", "heal", 1 },
    { "[Ii]ncreases attack power by (%d+)", "ap", 1 },
    { "[Rr]estores (%d+) mana per 5 sec", "mp5", 1 },
    { "[Ii]ncreased [Dd]efense %+(%d+)", "def", 1 },
    { "[Ii]ncreases the block value of your shield by (%d+)", "blockValue", 1 },
    { "[Ii]mproves your chance to hit with spells by ([%d%.]+)%%", "spellHit", 10 },
    { "[Ii]mproves your chance to hit by ([%d%.]+)%%", "hit", 10 },
    { "[Ii]mproves your chance to get a critical strike with spells by ([%d%.]+)%%", "spellCrit", 14 },
    { "[Ii]mproves your chance to get a critical strike by ([%d%.]+)%%", "crit", 14 },
    { "[Ii]ncreases your chance to dodge an attack by ([%d%.]+)%%", "dodge", 12 },
    { "[Ii]ncreases your chance to parry an attack by ([%d%.]+)%%", "parry", 15 },
    { "[Ii]ncreases your chance to block attacks with a shield by ([%d%.]+)%%", "block", 5 },
}

local function readSetSentence(text)
    if type(text) ~= "string" then return nil end
    for i = 1, #FOREVER_SET_PATTERNS do
        local p = FOREVER_SET_PATTERNS[i]
        local n = tonumber(text:match(p[1]))
        if n and n > 0 then
            return { [p[2]] = n * p[3] }
        end
    end
    return nil
end

function Stats.SetBonuses(setID)
    if not whole(setID) then return nil,false end
    syncSet(setID)
    seen[setID]=seen[setID] or {source=ns.SetText and ns.SetText[setID] or false,data=ns.SetData and ns.SetData[setID] or false}
    local row = sets[setID]
    if row then return row, row.complete end
    local source = ns.SetText and ns.SetText[setID]
    local data = ns.SetData and ns.SetData[setID]
    if not source or #source < 2 then
        if data and data.bonuses then return data.bonuses, data.complete == true end
        return nil, false
    end
    local counts = data and data[2]
    if counts and #counts ~= #source - 1 then return nil, false end
    row = { complete = true }
    for i = 2, #source do
        local bonus = source[i]
        if counts and counts[i - 1] ~= bonus[1] then return nil, false end
        local text = bonus[2]
        if not text then row.complete = false end

        local stats
        if text then
            local label, value = text:match("^(.+) %+(%d+)$")
            if label then
                for j = 1, #Stats.Keys do
                    local key = Stats.Keys[j]
                    if key.ko == label then stats = { [key.key] = tonumber(value) }; break end
                end
            end
            if not stats then stats = Stats.Read(text) end
            if not stats then stats = readSetSentence(text) end
        end
        row[i - 1] = { count = bonus[1], text = text or ns.T("효과 미확인", "Unconfirmed effect"), stats = stats, known = stats ~= nil }
    end
    sets[setID] = row
    return row, row.complete
end

function Stats.Link(id, name, quality)
    if not name then
        local item = fixed and fixed.item(id)
        if not item then return nil end
        name, quality = item.name, item.quality
    end
    if type(name) ~= "string" or name == "" or name:find("|", 1, true) then return nil end
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
    local hex = color and color.hex or "|cffffffff"
    local level = ns.player and ns.player.level or 0
    return hex .. "|Hitem:" .. id .. "::::::::" .. level .. ":::::::::|h[" .. name .. "]|h|r"
end
local function client()
    local a,b = "", ""
    if GetBuildInfo then a,b = GetBuildInfo() end
    return tostring(a) .. "." .. tostring(b), GetLocale and GetLocale() or ""
end
local SEP, STOP = "\31", "\30"
local builtData

local function built()
    if builtData ~= nil then return builtData or nil end
    builtData = false
    local data = ns.GearStats
    if type(data) ~= "table" or data.format ~= BUILT_FORMAT then return nil end
    local build, locale = client()
    local span = Core.Num(data.span)
    builtData = {
        sameBuild = data.build == build,
        pages = (type(data.pages) == "table" and span and span > 0 and data.reader == KEPT_READER
            and (data.locale == locale or fixed)) and data.pages or nil,
        span = span,
        missing = type(data.missing) == "string" and data.missing or nil,
        count = Core.Num(data.count) or 0, gone = Core.Num(data.gone) or 0,
    }
    return builtData
end

local function numbersOf(text)
    local out, n = {}, 0
    for field in (text .. ","):gmatch("([^,]*),") do
        n = n + 1
        out[n] = tonumber(field)
    end
    return out
end

local function builtRecord(id)
    local data = built()
    local pages = data and data.pages
    if not pages then return nil end
    local page = pages[floor(id / data.span)]
    if type(page) ~= "string" then return nil end
    local from, upto = page:find(STOP .. id .. SEP, 1, true)
    if not from then return nil end
    local stop = page:find(STOP, upto + 1, true)
    if not stop then return nil end
    local fields, n = {}, 0
    for field in (page:sub(upto + 1, stop - 1) .. SEP):gmatch("([^" .. SEP .. "]*)" .. SEP) do
        n = n + 1
        fields[n] = field
    end
    if n < 6 or fields[1] == "" then return nil end
    local num = numbersOf(fields[2])
    local flags = num[10] or 0
    local rec = {
        id = id, name = fields[1], quality = num[1] or 1, ilvl = num[2] or 0, req = num[3] or 0, bind = num[4],
        classID = num[5], subID = num[6], icon = num[7], setID = num[8], uniqueLimit = num[9],
        dps = num[11], speed = num[12], equipLoc = fields[3] ~= "" and ("INVTYPE_" .. fields[3]) or "",
        stats = {}, effects = {},
        round = data.sameBuild and 1 or 0,
    }
    if flags % 2 >= 1 then rec.partial = true end
    if flags % 4 >= 2 then rec.unscored = true end
    if flags % 8 >= 4 then rec.uniqueSelf = true end
    local unique = fields[4]
    if unique == "i" then
        rec.unique = "item:" .. id
    elseif unique:sub(1, 1) == "f" then
        rec.unique = "family:" .. unique:sub(2)
    end
    for key, amount in fields[5]:gmatch("([%a%d]+)=([%-%d%.]+)") do rec.stats[key] = tonumber(amount) end
    if fields[6] ~= "" then
        local classes = {}
        for class in fields[6]:gmatch("[^,]+") do classes[class] = true end
        rec.classes = classes
    end
    for i = 7, n do rec.effects[i - 6] = fields[i] end
    return rec
end

function Stats.Brief(id)
    if fixed then
        local item = fixed.item(id)
        if item then
            local detail = fixed.gear(id)
            return item.name, detail and detail.raw, item.classID, item.subID
        end
        return nil
    end
    local data = built()
    local pages = data and data.pages
    if not pages or type(id) ~= "number" then return nil end
    local page = pages[floor(id / data.span)]
    if type(page) ~= "string" then return nil end
    local _, upto = page:find(STOP .. id .. SEP, 1, true)
    if not upto then return nil end
    local name, numbers, stats = page:match("^([^\31\30]*)\31([^\31\30]*)\31[^\31\30]*\31[^\31\30]*\31([^\31\30]*)", upto + 1)
    if not name or name == "" then return nil end
    local classID, subID = numbers:match("^[^,]*,[^,]*,[^,]*,[^,]*,([^,]*),([^,]*)")
    return name, stats, tonumber(classID), tonumber(subID)
end

function Stats.Built(legacyOnly)
    if not legacyOnly and fixed and fixed.ready and (fixed.version or 0)>=2 then return 12501,0,true,false end
    local data = built()
    if not data then return 0, 0, false, false end
    return data.count, data.gone, data.pages ~= nil, data.sameBuild
end

function Stats.KeepAll() return false end
function Stats.Kept()
    local box = ns.db and ns.db.itemStats
    if type(box) ~= "table" then return 0,0,0 end
    return tonumber(box.n) or 0, tonumber(box.q) or 0, tonumber(box.m) or 0
end
local links = Stats.NewCache(256)
local cache, serial = Stats.NewCache(2048), 0
function Stats.Held() return cache.size(),cache.limit end
function Stats.Epoch(id)
    local row = cache.get(id)
    return row and row.stamp or 0
end

local tokenNames={}
for _,entry in ipairs(TOKENS) do tokenNames[entry[1]]=entry[2] end
local function normalize(stats)
    local values={}
    for token,n in pairs(stats) do
        local key=tokenNames[token] or token
        if key~="dps" and (not values[key] or values[key]<n) then values[key]=n end
    end
    local damage,heal=values.spHurt,values.spHeal
    local base=values.spBoth or 0
    if damage and heal then base=math.max(base,math.min(damage,heal)) end
    if base~=0 then values.sp=base end
    if damage and damage>base then values.spDamage=damage-base end
    if heal and heal>base then values.heal=heal-base end
    values.spBoth,values.spHurt,values.spHeal=nil,nil,nil
    for _,pair in ipairs(SPELL_ONLY) do
        local general,specific=values[pair[1]],values[pair[2]]
        if specific then
            local amount=specific-(general or 0)
            if amount>0 or not general then values[pair[3]]=amount end
            values[pair[2]]=nil
        end
    end
    return values
end
local function sharedRecord(base, gear)
    local record = {id=base.id,name=base.name,icon=base.icon,quality=base.quality,ilvl=base.level or 0,
        req=base.required or 0,bind=base.bind,classID=base.classID,subID=base.subID,
        setID=gear.setID,uniqueLimit=gear.uniqueLimit,dps=gear.dps,speed=gear.speed,
        equipLoc=gear.slot and "INVTYPE_"..gear.slot or base.slot or "",
        stats=gear.stats,effects=gear.effects,sourceBuild=gear.sourceBuild}
    if gear.raw and (gear.raw:find("ITEM_MOD_",1,true) or gear.raw:find("RESISTANCE",1,true)) then
        record.stats=normalize(gear.stats)
    end
    local mask = gear.flags or 0
    if mask%2==1 then record.partial=true end
    if mask%4>=2 then record.unscored=true end
    if mask%8>=4 then record.uniqueSelf=true end
    if gear.unique=="i" then record.unique="item:"..base.id
    elseif gear.unique and gear.unique:sub(1,1)=="f" then record.unique="family:"..gear.unique:sub(2) end
    if gear.classes then
        local classes={}
        for key in gear.classes:gmatch("[^,]+") do classes[key]=true end
        record.classes=classes
    end
    return record
end

function Stats.Item(value)
    local id,enchant = parse(value)
    if not id then return nil,"missing" end
    local record = cache.get(id)
    fixed = _G.BayzUICatalogV1 or fixed
    if not record then
        local base = fixed and fixed.item(id)
        local gear, status
        if fixed and base then gear,status = fixed.gear(id) end
        if status=="unavailable" then return nil,"loading" end
        if fixed and not gear then return nil,"missing" end
        record = gear and gear.effects and sharedRecord(base,gear) or builtRecord(id)
        if not record then return nil,"missing" end
        if record.setID then syncSet(record.setID) end
        serial = serial + 1
        record.stamp = serial
        cache.set(id,record)
    end
    if type(value)=="string" and value:find("item:",1,true) then

        local variants = links.get(id)
        if not variants or variants.stamp~=record.stamp then
            variants = {stamp=record.stamp, next=1}
            links.set(id,variants)
        end
        for i=1,#variants do if variants[i].link==value then return variants[i],"ready" end end
        local copy = {}
        for k,v in pairs(record) do copy[k]=v end
        copy.link,copy.enchantID = value,enchant
        if enchant or value:match("item:%d*:%d*:%d*:%d*:%d*:%d*:%-?[1-9]") then copy.partial=true end
        variants[variants.next]=copy
        variants.next=variants.next%4+1
        return copy,"ready"
    end
    return record,"ready"
end
function Stats.Waiting() return 0 end
function Stats.Unanswered() return 0,{} end
function Stats.Want() return false end
function Stats.Watch(key,on)
    if key then Core.Front("window."..tostring(key),not not on) end
end
function Stats.Forget(id,ok)
    if whole(id) then cache.drop(id);links.drop(id);Core.Tell("item",id,ok~=false) end
end
