local ADDON, ns = ...
local L = ns.L

ns.CLASS_WEAPON, ns.CLASS_ARMOR = 2, 4
local W = { AXE1 = 0, AXE2 = 1, BOW = 2, GUN = 3, MACE1 = 4, MACE2 = 5, POLE = 6,
            SWORD1 = 7, SWORD2 = 8, STAFF = 10, FIST = 13, DAGGER = 15, THROWN = 16,
            XBOW = 18, WAND = 19 }
local A = { CLOTH = 1, LEATHER = 2, MAIL = 3, PLATE = 4, SHIELD = 6, LIBRAM = 7, IDOL = 8, TOTEM = 9 }

local function set(...) local t = {} for i = 1, select("#", ...) do t[select(i, ...)] = true end return t end

ns.ReputationItems = {
    [4996] = true, [20041] = true, [20042] = true, [20043] = true, [20044] = true, [20045] = true, [20046] = true, [20047] = true,
    [20048] = true, [20049] = true, [20050] = true, [20051] = true, [20052] = true, [20053] = true, [20054] = true, [20055] = true,
    [20056] = true, [20057] = true, [20058] = true, [20059] = true, [20060] = true, [20061] = true, [20068] = true, [20069] = true,
    [20070] = true, [20071] = true, [20072] = true, [20073] = true, [20088] = true, [20089] = true, [20090] = true, [20091] = true,
    [20092] = true, [20093] = true, [20094] = true, [20095] = true, [20096] = true, [20097] = true, [20098] = true, [20099] = true,
    [20100] = true, [20101] = true, [20102] = true, [20103] = true, [20104] = true, [20105] = true, [20106] = true, [20107] = true,
    [20108] = true, [20109] = true, [20110] = true, [20111] = true, [20112] = true, [20113] = true, [20114] = true, [20115] = true,
    [20116] = true, [20117] = true, [20118] = true, [20119] = true, [20120] = true, [20121] = true, [20122] = true, [20123] = true,
    [20124] = true, [20125] = true, [20126] = true, [20127] = true, [20128] = true, [20129] = true, [20150] = true, [20151] = true,
    [20152] = true, [20153] = true, [20154] = true, [20155] = true, [20156] = true, [20157] = true, [20158] = true, [20159] = true,
    [20160] = true, [20161] = true, [20162] = true, [20163] = true, [20164] = true, [20165] = true, [20166] = true, [20167] = true,
    [20168] = true, [20169] = true, [20170] = true, [20171] = true, [20172] = true, [20173] = true, [20174] = true, [20175] = true,
    [20176] = true, [20177] = true, [20178] = true, [20179] = true, [20180] = true, [20181] = true, [20182] = true, [20183] = true,
    [20184] = true, [20185] = true, [20186] = true, [20187] = true, [20188] = true, [20189] = true, [20190] = true, [20191] = true,
    [20192] = true, [20193] = true, [20194] = true, [20195] = true, [20196] = true, [20197] = true, [20198] = true, [20199] = true,
    [20200] = true, [20201] = true, [20202] = true, [20203] = true, [20204] = true, [20205] = true, [20206] = true, [20207] = true,
    [20208] = true, [20209] = true, [20210] = true, [20211] = true, [20212] = true, [20214] = true, [20220] = true, [21115] = true,
    [21116] = true, [21117] = true, [21118] = true, [21119] = true, [21120] = true, [21196] = true, [21197] = true, [21198] = true,
    [21199] = true, [21200] = true, [21201] = true, [21202] = true, [21203] = true, [21204] = true, [21205] = true, [21206] = true,
    [21207] = true, [21208] = true, [21209] = true, [21210] = true, [21326] = true, [271903] = true, [271904] = true, [271905] = true,
    [271906] = true, [271908] = true, [271909] = true, [271910] = true, [271911] = true, [271913] = true, [271914] = true, [271915] = true,
    [271916] = true, [271917] = true, [271918] = true, [271919] = true, [271920] = true, [271940] = true, [271941] = true, [271945] = true,
    [271946] = true, [271955] = true, [272059] = true, [272060] = true, [272061] = true, [272062] = true, [272064] = true, [272065] = true,
    [272066] = true, [272067] = true, [272068] = true, [272069] = true, [272070] = true, [272071] = true, [272072] = true, [272073] = true,
    [272074] = true, [272075] = true, [272095] = true, [272096] = true, [272097] = true, [272098] = true, [272105] = true, [274021] = true,
    [274022] = true, [274023] = true, [274024] = true, [274740] = true, [274741] = true, [274742] = true, [274743] = true, [274744] = true,
    [274745] = true, [274746] = true, [274747] = true, [274748] = true, [274749] = true, [274750] = true, [274751] = true, [274752] = true,
    [274753] = true, [274754] = true, [274755] = true, [274756] = true, [274757] = true, [274758] = true, [274759] = true, [274760] = true,
    [274761] = true, [275968] = true, [275969] = true, [275970] = true, [275971] = true, [275972] = true, [275973] = true, [275974] = true,
    [275975] = true, [275976] = true, [275977] = true, [275979] = true, [275980] = true, [275981] = true, [275982] = true, [275983] = true,
    [275984] = true, [276199] = true, [276200] = true, [276201] = true, [276202] = true, [276203] = true, [276204] = true,
}

ns.CLASS_RULES = {
    WARRIOR = { armor = { {1, A.MAIL}, {40, A.PLATE} }, shield = true, dualWield = true,
        weapons = set(W.AXE1, W.AXE2, W.BOW, W.GUN, W.MACE1, W.MACE2, W.POLE, W.SWORD1, W.SWORD2, W.STAFF, W.FIST, W.DAGGER, W.THROWN, W.XBOW) },
    PALADIN = { armor = { {1, A.MAIL}, {40, A.PLATE} }, shield = true, relic = A.LIBRAM,
        weapons = set(W.AXE1, W.AXE2, W.MACE1, W.MACE2, W.POLE, W.SWORD1, W.SWORD2) },
    HUNTER  = { armor = { {1, A.LEATHER}, {40, A.MAIL} }, dualWield = true,
        weapons = set(W.AXE1, W.AXE2, W.BOW, W.GUN, W.POLE, W.SWORD1, W.SWORD2, W.STAFF, W.FIST, W.DAGGER, W.XBOW, W.THROWN) },
    ROGUE   = { armor = { {1, A.LEATHER} }, dualWield = true,
        weapons = set(W.DAGGER, W.FIST, W.MACE1, W.SWORD1, W.BOW, W.GUN, W.XBOW, W.THROWN) },
    PRIEST  = { armor = { {1, A.CLOTH} },
        weapons = set(W.MACE1, W.DAGGER, W.STAFF, W.WAND) },
    SHAMAN  = { armor = { {1, A.LEATHER}, {40, A.MAIL} }, shield = true, relic = A.TOTEM, dualWield = true,
        weapons = set(W.AXE1, W.AXE2, W.MACE1, W.MACE2, W.STAFF, W.FIST, W.DAGGER) },
    MAGE    = { armor = { {1, A.CLOTH} },
        weapons = set(W.SWORD1, W.DAGGER, W.STAFF, W.WAND) },
    WARLOCK = { armor = { {1, A.CLOTH} },
        weapons = set(W.SWORD1, W.DAGGER, W.STAFF, W.WAND) },
    DRUID   = { armor = { {1, A.LEATHER} }, relic = A.IDOL,
        weapons = set(W.MACE1, W.MACE2, W.STAFF, W.FIST, W.DAGGER, W.POLE) },
}

ns.DUAL_WIELD_LEVEL = { WARRIOR = 20, ROGUE = 10, HUNTER = 20, SHAMAN = 40 }

ns.ARMOR_LOCS = set("INVTYPE_HEAD", "INVTYPE_SHOULDER", "INVTYPE_CHEST", "INVTYPE_ROBE",
    "INVTYPE_WAIST", "INVTYPE_LEGS", "INVTYPE_FEET", "INVTYPE_WRIST", "INVTYPE_HAND")

ns.GROUPS = {
    { key = "HEAD",     label = L["머리"], labelKo = "머리",      locs = set("INVTYPE_HEAD"), inv = {1} },
    { key = "NECK",     label = L["목걸이"], labelKo = "목걸이",    locs = set("INVTYPE_NECK"), inv = {2} },
    { key = "SHOULDER", label = L["어깨"], labelKo = "어깨",      locs = set("INVTYPE_SHOULDER"), inv = {3} },
    { key = "CLOAK",    label = L["등"], labelKo = "등",        locs = set("INVTYPE_CLOAK"), inv = {15} },
    { key = "CHEST",    label = L["가슴"], labelKo = "가슴",      locs = set("INVTYPE_CHEST", "INVTYPE_ROBE"), inv = {5} },
    { key = "WRIST",    label = L["손목"], labelKo = "손목",      locs = set("INVTYPE_WRIST"), inv = {9} },
    { key = "HAND",     label = L["손"], labelKo = "손",        locs = set("INVTYPE_HAND"), inv = {10} },
    { key = "WAIST",    label = L["허리"], labelKo = "허리",      locs = set("INVTYPE_WAIST"), inv = {6} },
    { key = "LEGS",     label = L["다리"], labelKo = "다리",      locs = set("INVTYPE_LEGS"), inv = {7} },
    { key = "FEET",     label = L["발"], labelKo = "발",        locs = set("INVTYPE_FEET"), inv = {8} },
    { key = "FINGER",   label = L["반지"], labelKo = "반지",      locs = set("INVTYPE_FINGER"), inv = {11, 12} },
    { key = "TRINKET",  label = L["장신구"], labelKo = "장신구",    locs = set("INVTYPE_TRINKET"), inv = {13, 14} },
    { key = "MAIN1H",   label = L["한손 무기"], labelKo = "한손 무기", locs = set("INVTYPE_WEAPON", "INVTYPE_WEAPONMAINHAND"), inv = {16} },
    { key = "MAIN2H",   label = L["양손 무기"], labelKo = "양손 무기", locs = set("INVTYPE_2HWEAPON"), inv = {16} },
    { key = "OFF",      label = L["보조 장비"], labelKo = "보조 장비", locs = set("INVTYPE_SHIELD", "INVTYPE_HOLDABLE", "INVTYPE_WEAPONOFFHAND"), inv = {17} },
    { key = "RANGED",   label = L["원거리/성물"], labelKo = "원거리/성물", locs = set("INVTYPE_RANGED", "INVTYPE_RANGEDRIGHT", "INVTYPE_THROWN", "INVTYPE_RELIC"), inv = {18} },
}

ns.OFF_EXTRA_LOCS = set("INVTYPE_WEAPON")

ns.EQUIP_LOCS = {}
for _, g in ipairs(ns.GROUPS) do
    for loc in pairs(g.locs) do ns.EQUIP_LOCS[loc] = true end
end

local STR, AGI, STA, INT, SPI = "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_STAMINA_SHORT", "ITEM_MOD_INTELLECT_SHORT", "ITEM_MOD_SPIRIT_SHORT"
local AP, RAP = "ITEM_MOD_ATTACK_POWER_SHORT", "ITEM_MOD_RANGED_ATTACK_POWER_SHORT"
local MP5, DPS, ARMOR = "ITEM_MOD_MANA_REGENERATION_SHORT", "ITEM_MOD_DAMAGE_PER_SECOND_SHORT", "RESISTANCE0_NAME"
local DEF = "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT"

ns.SORT_STATS = {
    { key = "armor", label = "방어도", tokens = { ARMOR } },
    { key = "dps",   label = "초당 공격력", tokens = { DPS } },
    { key = "str",   label = "힘", tokens = { STR } },
    { key = "agi",   label = "민첩성", tokens = { AGI } },
    { key = "sta",   label = "체력", tokens = { STA } },
    { key = "int",   label = "지능", tokens = { INT } },
    { key = "spi",   label = "정신력", tokens = { SPI } },
    { key = "sp",    label = "주문력", tokens = { "ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT" } },
    { key = "heal",  label = "치유량", tokens = { "ITEM_MOD_HEALING_DONE_SHORT", "ITEM_MOD_SPELL_HEALING_DONE_SHORT" } },
    { key = "ap",    label = "전투력", tokens = { AP, RAP } },
    { key = "mp5",   label = "5초당 마나 회복", tokens = { MP5 } },
    { key = "def",   label = "방어 숙련도", tokens = { DEF } },
    { key = "hit",   label = "적중도", tokens = { "ITEM_MOD_HIT_RATING_SHORT" } },
    { key = "crit",  label = "치명타", tokens = { "ITEM_MOD_CRIT_RATING_SHORT" } },
}

local function relicOrder(...)
    local priority = {}
    for i = 1, select("#", ...) do
        local id = select(i, ...)
        priority[id] = i
    end
    return priority
end

ns.SPECS = {
    WARRIOR = {
        { name = L["분노/무기 (딜)"], nameKo = "분노/무기 (딜)", v = { role = "phys",
            crit = 30, hit = 30, hitOver = 5, exp = 25, haste = 12, sta = 0.2, armor = 0.005, capMelee = 8,
            dps = { main = 20, off = 10, ranged = 0 } } },
        { name = L["방어 (탱)"], nameKo = "방어 (탱)", v = { role = "phys",
            sta = 12, armor = 0.3, blockv = 0.4, def = 5.5, defOver = 2, block = 10, dodge = 25, parry = 25,
            exp = 115, expOver = 46, hit = 60, crit = 34, haste = 21, capMelee = 8,
            dps = { main = 10, off = 0, ranged = 0 } } },
    },
    PALADIN = {
        { name = L["징벌 (딜)"], nameKo = "징벌 (딜)", relics = relicOrder(23203, 272435, 272434, 249442, 22401),
            v = { role = "phys", ap = 0.5, sp = 1.3, school = { holy = 1 }, int = 1.1, sta = 0.2,
            crit = 10, hit = 30, exp = 24, haste = 6, capMelee = 8,
            dps = { main = 40, off = 0, ranged = 0 } } },
        { name = L["신성 (힐)"], nameKo = "신성 (힐)", relics = relicOrder(272436, 279248, 228175, 23201, 22400),
            v = { role = "heal", heal = 1, sdmg = 0,
            int = 0.6, intCrit = true, spi = 0.25, mp5 = 1.2, sta = 0.05, crit = 7, haste = 5 } },
        { name = L["보호 (탱)"], nameKo = "보호 (탱)", relics = relicOrder(279247, 272435, 272434, 23203, 23201, 249442, 22401),
            v = { role = "caster", sp = 1, school = { holy = 1 },
            sta = 2.2, def = 1.2, defOver = 0.5, armor = 0.05, blockv = 0.3, int = 0.15, intCrit = true, str = 0.1,
            hit = 12, spellHit = 9, exp = 15, expOver = 7.5, crit = 12, haste = 7, dodge = 6, parry = 6, block = 2, capMelee = 8,
            dps = { main = 3, off = 0, ranged = 0 } } },
    },
    HUNTER = {
        { name = L["사냥꾼 (딜)"], nameKo = "사냥꾼 (딜)", v = { role = "phys", ranged = true,
            hit = 46, crit = 40, haste = 10, int = 1.2, spi = 0.2, sta = 0.15, str = 0.1, capMelee = 8,
            dps = { main = 2, off = 1, ranged = 30 } } },
    },
    ROGUE = {
        { name = L["도적 (딜)"], nameKo = "도적 (딜)", v = { role = "phys",
            crit = 20, hit = 13, spellHit = 17, exp = 26, haste = 14.3, sta = 0.2, capMelee = 8,
            dps = { main = 20, off = 10, ranged = 0 } } },
    },
    PRIEST = {
        { name = L["신성/수양 (힐)"], nameKo = "신성/수양 (힐)", v = { role = "heal", heal = 1, sdmg = 0,
            int = 0.5, intCrit = true, mp5 = 0.6, spi = 0.52, sta = 0.05, crit = 7, haste = 5 } },
        { name = L["암흑 (딜)"], nameKo = "암흑 (딜)", v = { role = "caster", sp = 1, school = { shadow = 1 },
            int = 0.3, intCrit = true, spi = 0.2, sta = 0.05, pierce = 0.6, spellHit = 15, crit = 12, haste = 6 } },
    },
    SHAMAN = {
        { name = L["정기 (딜)"], nameKo = "정기 (딜)", relics = relicOrder(23199, 228176, 272433, 22395, 263412, 249398, 263436),
            v = { role = "caster", sp = 1, school = { nature = 0.8, fire = 0.3 },
            pierce = 1.6, int = 0.3, intCrit = true, spi = 0.1, sta = 0.05, haste = 12, spellHit = 11, crit = 10 } },
        { name = L["고양 (딜)"], nameKo = "고양 (딜)", relics = relicOrder(272432, 22395, 272433, 228176, 263412, 263436),
            v = { role = "phys", school = { nature = 0.4, fire = 0.3, frost = 0.2 },
            int = 2.2, sp = 2.1, sdmg = 2.1, pierce = 1.9, spi = 0.3, sta = 0.2,
            haste = 18, crit = 24, hit = 20, spellHit = 10, exp = 25, capMelee = 8,
            dps = { main = 20, off = 10, ranged = 0 } } },
        { name = L["복원 (힐)"], nameKo = "복원 (힐)", relics = relicOrder(272431, 279249, 22345, 249398, 23200, 263436),
            v = { role = "heal", heal = 1, sdmg = 0,
            int = 0.5, intCrit = true, spi = 0.4, mp5 = 0.35, sta = 0.05, crit = 11, haste = 7 } },
    },
    MAGE = {
        { name = L["마법사 (딜)"], nameKo = "마법사 (딜)", v = { role = "caster", sp = 1, school = { fire = 0.45, frost = 0.45, arcane = 0.3 },
            pierce = 0.9, int = 0.35, intCrit = true, spi = 0.12, sta = 0.05, spellHit = 15, crit = 12, haste = 7 } },
    },
    WARLOCK = {
        { name = L["흑마법사 (딜)"], nameKo = "흑마법사 (딜)", v = { role = "caster", sp = 1, school = { shadow = 0.8, fire = 0.4 },
            pierce = 1.25, int = 0.25, intCrit = true, spi = 0.12, sta = 0.1, crit = 10, spellHit = 9, haste = 5 } },
    },
    DRUID = {
        { name = L["조화 (딜)"], nameKo = "조화 (딜)", relics = relicOrder(23197, 272430, 249441, 249396),
            v = { role = "caster", sp = 1, school = { arcane = 0.6, nature = 0.5 },
            pierce = 1.0, int = 0.3, intCrit = true, spi = 0.15, sta = 0.05, spellHit = 15, crit = 9, haste = 6 } },
        { name = L["야성 (딜)"], nameKo = "야성 (딜)", relics = relicOrder(22397, 220606, 272427, 263411),
            v = { role = "phys", feral = true, agiAP = 1,
            sta = 0.2, int = 0.05, spi = 0.05, crit = 30, hit = 27, exp = 24, haste = 18, capMelee = 8,
            dps = { main = 8, off = 0, ranged = 0 } } },
        { name = L["야성 (탱)"], nameKo = "야성 (탱)", relics = relicOrder(23198, 272428, 279251, 263435, 272427),
            v = { role = "phys", feral = true, agiAP = 0,
            sta = 10, armorItem = 1.2, armor = 0.3, def = 4, defOver = 1.5, dodge = 25, hit = 30, exp = 30, crit = 20, haste = 15, capMelee = 8,
            dps = { main = 5, off = 0, ranged = 0 } } },
        { name = L["회복 (힐)"], nameKo = "회복 (힐)", relics = relicOrder(272429, 279250, 22398, 249396),
            v = { role = "heal", heal = 1, sdmg = 0,
            int = 0.45, intCrit = true, spi = 0.62, mp5 = 0.4, sta = 0.05, crit = 9, haste = 6 } },
    },
}

ns.SET_RECOMMENDED_SPEC = {
    [221] = "도적 (딜)",

    [281] = "분노/무기 (딜)",
    [282] = "분노/무기 (딜)",
    [301] = "고양 (딜)",
    [341] = "마법사 (딜)",
    [343] = "마법사 (딜)",
    [344] = "암흑 (딜)",
    [345] = "흑마법사 (딜)",
    [346] = "흑마법사 (딜)",
    [347] = "도적 (딜)",
    [348] = "도적 (딜)",
    [361] = "사냥꾼 (딜)",
    [362] = "사냥꾼 (딜)",
    [383] = "분노/무기 (딜)",
    [384] = "분노/무기 (딜)",
    [386] = "고양 (딜)",
    [387] = "마법사 (딜)",
    [388] = "마법사 (딜)",
    [389] = "암흑 (딜)",
    [390] = "암흑 (딜)",
    [391] = "흑마법사 (딜)",
    [392] = "흑마법사 (딜)",
    [393] = "도적 (딜)",
    [394] = "도적 (딜)",
    [395] = "사냥꾼 (딜)",
    [396] = "사냥꾼 (딜)",
    [401] = "신성 (힐)",
    [402] = "신성 (힐)",
    [522] = "도적 (딜)",
    [537] = "분노/무기 (딜)",
    [538] = "고양 (딜)",
    [539] = "회복 (힐)",
    [540] = "암흑 (딜)",
    [541] = "흑마법사 (딜)",
    [542] = "마법사 (딜)",
    [543] = "사냥꾼 (딜)",
    [545] = "분노/무기 (딜)",
    [546] = "마법사 (딜)",
    [547] = "흑마법사 (딜)",
    [548] = "도적 (딜)",
    [549] = "암흑 (딜)",
    [550] = "사냥꾼 (딜)",
    [551] = "회복 (힐)",
    [2072] = "신성/수양 (힐)",
    [2073] = "신성/수양 (힐)",
    [2074] = "신성/수양 (힐)",
    [2075] = "신성/수양 (힐)",
    [2076] = "회복 (힐)",
    [2077] = "회복 (힐)",
    [2078] = "조화 (딜)",
    [2079] = "조화 (딜)",
    [2080] = "조화 (딜)",
    [2081] = "조화 (딜)",
    [2082] = "신성 (힐)",
    [2083] = "신성 (힐)",
    [2084] = "징벌 (딜)",
    [2085] = "징벌 (딜)",
    [2086] = "징벌 (딜)",
    [2087] = "징벌 (딜)",
    [2088] = "고양 (딜)",
    [2089] = "고양 (딜)",
    [2090] = "복원 (힐)",
    [2091] = "복원 (힐)",
    [2092] = "복원 (힐)",
    [2093] = "복원 (힐)",
    [2094] = "정기 (딜)",
    [2095] = "정기 (딜)",
    [2096] = "정기 (딜)",
    [2097] = "정기 (딜)",

    [475] = "신성 (힐)",
    [476] = "정기 (딜)",
    [477] = "사냥꾼 (딜)",
    [478] = "도적 (딜)",
    [479] = "조화 (딜)",
    [480] = "신성/수양 (힐)",
    [481] = "흑마법사 (딜)",
    [482] = "마법사 (딜)",
    [493] = "야성 (탱)",
    [494] = "야성 (딜)",
    [497] = "도적 (딜)",
    [498] = "도적 (딜)",
    [499] = "흑마법사 (딜)",
    [500] = "흑마법사 (딜)",
    [502] = "정기 (딜)",
    [503] = "마법사 (딜)",
    [504] = "마법사 (딜)",
    [507] = "신성/수양 (힐)",
    [508] = "암흑 (딜)",
    [509] = "사냥꾼 (딜)",
    [510] = "사냥꾼 (딜)",
    [521] = "회복 (힐)",
    [523] = "방어 (탱)",
    [524] = "도적 (딜)",
    [525] = "신성/수양 (힐)",
    [526] = "마법사 (딜)",
    [527] = "복원 (힐)",
    [528] = "신성 (힐)",
    [529] = "흑마법사 (딜)",
    [530] = "사냥꾼 (딜)",
    [1940] = "징벌 (딜)",
    [1941] = "신성 (힐)",
    [2098] = "마법사 (딜)",
    [2099] = "도적 (딜)",
    [2100] = "흑마법사 (딜)",
    [2101] = "사냥꾼 (딜)",
    [2102] = "분노/무기 (딜)",
    [2103] = "방어 (탱)",
    [2104] = "신성/수양 (힐)",
    [2105] = "암흑 (딜)",
    [2106] = "징벌 (딜)",
    [2107] = "신성 (힐)",
    [2108] = "보호 (탱)",
    [2109] = "복원 (힐)",
    [2110] = "고양 (딜)",
    [2111] = "정기 (딜)",
    [2112] = "회복 (힐)",
    [2113] = "야성 (탱)",
    [2114] = "조화 (딜)",
    [2115] = "야성 (딜)",
}

ns.SET_SPEC_VARIANTS = {
    [1667] = {
        ["조화 (딜)"] = { 226772, 226773, 226774, 226775, 226776, 226777, 226778, 226779 },
        ["야성 (딜)"] = { 226788, 226789, 226790, 226791, 226792, 226793, 226794, 226795 },
        ["야성 (탱)"] = { 226796, 226797, 226798, 226799, 226801, 226802, 226803, 226804 },
        ["회복 (힐)"] = { 226780, 226781, 226782, 226783, 226784, 226785, 226786, 226787 },
    },
    [1669] = {
        ["사냥꾼 (딜)"] = { 226881, 226882, 226883, 226884, 226885, 226886, 226887, 226888 },
    },
    [1671] = {
        ["마법사 (딜)"] = { 226929, 226930, 226931, 226932, 226933, 226934, 226935, 226936 },
    },
    [1673] = {
        ["징벌 (딜)"] = { 226969, 226970, 226971, 226972, 226973, 226974, 226975, 226976 },
        ["신성 (힐)"] = { 226977, 226978, 226979, 226980, 226981, 226982, 226983, 226984 },
        ["보호 (탱)"] = { 226985, 226986, 226987, 226988, 226989, 226990, 226991, 226992 },
    },
    [1675] = {
        ["신성/수양 (힐)"] = { 226945, 226946, 226947, 226948, 226949, 226950, 226951, 226952 },
        ["암흑 (딜)"] = { 226953, 226954, 226955, 226956, 226957, 226958, 226959, 226960 },
    },
    [1676] = {
        ["도적 (딜)"] = { 226825, 226826, 226827, 226828, 226829, 226830, 226831, 226832 },
    },
    [1679] = {
        ["정기 (딜)"] = { 227001, 227002, 227003, 227004, 227005, 227006, 227007, 227008 },
        ["고양 (딜)"] = { 227017, 227018, 227019, 227020, 227021, 227022, 227023, 227024 },
        ["복원 (힐)"] = { 227009, 227010, 227011, 227012, 227013, 227014, 227015, 227016 },
    },
    [1681] = {
        ["흑마법사 (딜)"] = { 226905, 226906, 226907, 226908, 226909, 226910, 226911, 226912 },
    },
    [1778] = {
        ["분노/무기 (딜)"] = { 226857, 226858, 226859, 226860, 226861, 226862, 226863, 226864 },
        ["방어 (탱)"] = { 226865, 226866, 226867, 226868, 226869, 226870, 226871, 226872 },
    },
}

ns.ILVL_WEIGHT = 0.001

ns.UPGRADE_MARGIN_PCT = 0.05
ns.UPGRADE_MARGIN_ABS = 0.5

function ns.RelabelData()
    for _, g in ipairs(ns.GROUPS or {}) do
        if g.labelKo then g.label = L[g.labelKo] end
    end
    for _, list in pairs(ns.SPECS or {}) do
        for _, sp in ipairs(list) do
            if sp.nameKo then sp.name = L[sp.nameKo] end
        end
    end
end
