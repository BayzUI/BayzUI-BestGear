local ADDON, ns = ...

local type, pairs, tonumber = type, pairs, tonumber

local Rules = {}
ns.Rules = Rules

local function set(list)
    local out = {}
    for i = 1, #list do out[list[i]] = true end
    return out
end

Rules.ITEM_CLASS = { WEAPON = 2, ARMOR = 4 }
Rules.WEAPON = { AXE1 = 0, AXE2 = 1, BOW = 2, GUN = 3, MACE1 = 4, MACE2 = 5, POLE = 6, SWORD1 = 7, SWORD2 = 8,
    STAFF = 10, FIST = 13, DAGGER = 15, THROWN = 16, XBOW = 18, WAND = 19 }
Rules.ARMOR = { CLOTH = 1, LEATHER = 2, MAIL = 3, PLATE = 4, SHIELD = 6, LIBRAM = 7, IDOL = 8, TOTEM = 9 }

local W, A = Rules.WEAPON, Rules.ARMOR

Rules.groups = {
    { key = "HEAD", ko = "머리", en = "Head", locs = { INVTYPE_HEAD = true }, slots = { 1 } },
    { key = "NECK", ko = "목걸이", en = "Neck", locs = { INVTYPE_NECK = true }, slots = { 2 } },
    { key = "SHOULDER", ko = "어깨", en = "Shoulders", locs = { INVTYPE_SHOULDER = true }, slots = { 3 } },
    { key = "CLOAK", ko = "등", en = "Back", locs = { INVTYPE_CLOAK = true }, slots = { 15 } },
    { key = "CHEST", ko = "가슴", en = "Chest", locs = { INVTYPE_CHEST = true, INVTYPE_ROBE = true }, slots = { 5 } },
    { key = "WRIST", ko = "손목", en = "Wrists", locs = { INVTYPE_WRIST = true }, slots = { 9 } },
    { key = "HAND", ko = "손", en = "Hands", locs = { INVTYPE_HAND = true }, slots = { 10 } },
    { key = "WAIST", ko = "허리", en = "Waist", locs = { INVTYPE_WAIST = true }, slots = { 6 } },
    { key = "LEGS", ko = "다리", en = "Legs", locs = { INVTYPE_LEGS = true }, slots = { 7 } },
    { key = "FEET", ko = "발", en = "Feet", locs = { INVTYPE_FEET = true }, slots = { 8 } },
    { key = "FINGER", ko = "반지", en = "Rings", locs = { INVTYPE_FINGER = true }, slots = { 11, 12 } },
    { key = "TRINKET", ko = "장신구", en = "Trinkets", locs = { INVTYPE_TRINKET = true }, slots = { 13, 14 } },
    { key = "MAIN1H", ko = "한손 무기", en = "One-hand", locs = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true }, slots = { 16 } },
    { key = "MAIN2H", ko = "양손 무기", en = "Two-hand", locs = { INVTYPE_2HWEAPON = true }, slots = { 16 } },
    { key = "OFF", ko = "보조 장비", en = "Off-hand / Shield", locs = { INVTYPE_HOLDABLE = true, INVTYPE_SHIELD = true, INVTYPE_WEAPONOFFHAND = true }, slots = { 17 } },
    { key = "RANGED", ko = "원거리/성물", en = "Ranged / Relic", locs = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_RELIC = true, INVTYPE_THROWN = true }, slots = { 18 } },
}

Rules.armorLocs = set{ "INVTYPE_HEAD", "INVTYPE_SHOULDER", "INVTYPE_CHEST", "INVTYPE_ROBE", "INVTYPE_WAIST",
    "INVTYPE_LEGS", "INVTYPE_FEET", "INVTYPE_WRIST", "INVTYPE_HAND" }
Rules.dualWieldLocs = set{ "INVTYPE_WEAPON" }

local groupByKey, groupsByLoc = {}, {}
Rules.equipLocs = {}
for i = 1, #Rules.groups do
    local group = Rules.groups[i]
    group.index = i
    groupByKey[group.key] = group
    for loc in pairs(group.locs) do
        Rules.equipLocs[loc] = true
        local list = groupsByLoc[loc]
        if not list then
            list = {}
            groupsByLoc[loc] = list
        end
        list[#list + 1] = group
    end
end

function Rules.Group(key) return groupByKey[key] end
function Rules.GroupsOf(equipLoc) return groupsByLoc[equipLoc] end

Rules.classList = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

Rules.classNumber = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8,
    WARLOCK = 9, DRUID = 11 }

Rules.classes = {
    WARRIOR = { armor = { { 1, A.MAIL }, { 40, A.PLATE } }, shield = true, dualWield = 20,
        weapons = set{ W.AXE1, W.AXE2, W.BOW, W.GUN, W.MACE1, W.MACE2, W.POLE, W.SWORD1, W.SWORD2, W.STAFF, W.FIST,
            W.DAGGER, W.THROWN, W.XBOW } },
    PALADIN = { armor = { { 1, A.MAIL }, { 40, A.PLATE } }, shield = true, relic = A.LIBRAM,
        weapons = set{ W.AXE1, W.AXE2, W.MACE1, W.MACE2, W.POLE, W.SWORD1, W.SWORD2 } },
    HUNTER = { armor = { { 1, A.LEATHER }, { 40, A.MAIL } }, shield = false, dualWield = 20,
        weapons = set{ W.AXE1, W.AXE2, W.BOW, W.GUN, W.POLE, W.SWORD1, W.SWORD2, W.STAFF, W.FIST, W.DAGGER, W.XBOW,
            W.THROWN } },
    ROGUE = { armor = { { 1, A.LEATHER } }, shield = false, dualWield = 10,
        weapons = set{ W.DAGGER, W.FIST, W.MACE1, W.SWORD1, W.BOW, W.GUN, W.XBOW, W.THROWN } },
    PRIEST = { armor = { { 1, A.CLOTH } }, shield = false,
        weapons = set{ W.MACE1, W.DAGGER, W.STAFF, W.WAND } },
    SHAMAN = { armor = { { 1, A.LEATHER }, { 40, A.MAIL } }, shield = true, relic = A.TOTEM,
        weapons = set{ W.AXE1, W.AXE2, W.MACE1, W.MACE2, W.STAFF, W.FIST, W.DAGGER } },
    MAGE = { armor = { { 1, A.CLOTH } }, shield = false,
        weapons = set{ W.SWORD1, W.DAGGER, W.STAFF, W.WAND } },
    WARLOCK = { armor = { { 1, A.CLOTH } }, shield = false,
        weapons = set{ W.SWORD1, W.DAGGER, W.STAFF, W.WAND } },
    DRUID = { armor = { { 1, A.LEATHER } }, shield = false, relic = A.IDOL,
        weapons = set{ W.MACE1, W.MACE2, W.STAFF, W.FIST, W.DAGGER, W.POLE } },
}

function Rules.Armor(class, level)
    local rule = Rules.classes[class]
    if not rule then return nil end
    level = tonumber(level) or 1
    local kind
    for i = 1, #rule.armor do
        if level >= rule.armor[i][1] then kind = rule.armor[i][2] end
    end
    return kind
end

function Rules.DualWield(class, level)
    local rule = Rules.classes[class]
    local from = rule and rule.dualWield
    return from ~= nil and (tonumber(level) or 0) >= from
end

local ARMOR_LOCS, KINDS_WITH_WEIGHT

function Rules.Wearable(class, level, equipLoc, classID, subID)
    local rule = Rules.classes[class]
    if not rule or not Rules.equipLocs[equipLoc] then return false, "class" end
    level = tonumber(level) or 1
    if equipLoc == "INVTYPE_SHIELD" then
        if rule.shield then return true end
        return false, "class"
    end
    if equipLoc == "INVTYPE_RELIC" then
        if rule.relic ~= nil and rule.relic == subID then return true end
        return false, "class"
    end
    if classID == Rules.ITEM_CLASS.ARMOR then
        ARMOR_LOCS = ARMOR_LOCS or Rules.armorLocs
        KINDS_WITH_WEIGHT = KINDS_WITH_WEIGHT or { [A.CLOTH] = true, [A.LEATHER] = true, [A.MAIL] = true, [A.PLATE] = true }
        if ARMOR_LOCS[equipLoc] and KINDS_WITH_WEIGHT[subID] then
            if subID <= Rules.Armor(class, level) then return true end
            if subID <= rule.armor[#rule.armor][2] then return false, "level" end
            return false, "class"
        end
        return true
    end
    if classID == Rules.ITEM_CLASS.WEAPON then
        if not rule.weapons[subID] then return false, "class" end
        if equipLoc == "INVTYPE_WEAPONOFFHAND" then
            if not rule.dualWield then return false, "class" end
            if level < rule.dualWield then return false, "level" end
        end
        return true
    end
    return true
end

Rules.specs = {
    WARRIOR = {
        { key = "WARRIOR_DPS", ko = "쌍수 분노 (딜)", en = "Dual-Wield Fury (DPS)", role = "dps", kind = "phys", tree = 2, trees = { 2 },
          hitCaps = { "melee", "white" }, spellCritShare = 0.02,
          values = { str = 2.20, agi = 1.50, sta = 0.20, armor = 0.01, hit = 46.3, hitOver = 20.5, capMelee = 8,
                     exp = 26.5, expOver = 0, crit = 26.7, haste = 18.1 },
          pvpSurv = { sta = 2.75, armor = 0.04 },
          dps = { main = 10.8, off = 3.55, ranged = 0.4 },
          refSpeed = { main = 2.8, off = 1.5 },
          weaponSpeed = { main = 18.7, off = -2.14 },
          speedCurve = {
              main = { fast = { -75.9, -151.8, -219.1 }, slow = { 73.7, 149.2, 226.0 } },
              off  = { fast = { 16.4, 55.1 }, slow = { -0.7, -5.1, -8.6 } },
          },
          weaponType = { dagger = -78.4, ohDagger = -20.7 },
          relics = {} },
        { key = "WARRIOR_TANK", ko = "방어 (탱)", en = "Protection (Tank)", role = "tank", kind = "phys", tree = 3, trees = { 3 },
          hitCaps = { "melee" }, spellCritShare = 0.03, threatShare = 0.55,
          values = { str = 2.30, agi = 3.33, sta = 4.51, armor = 0.20, blockv = 2.17, def = 3.56, defOver = 1.5,
                     block = 0.32, dodge = 30.4, parry = 32.5, hit = 38.1, capMelee = 8, exp = 93.2, expOver = 56.5,
                     crit = 23.7, haste = 8.7 },
          surv = { agi = 2.61, sta = 4.83, armor = 0.215, def = 4.70, dodge = 38.5, parry = 36.8, block = 0.41, blockv = 1.97 },
          dps = { main = 5.3, off = 0, ranged = 0 },
          refSpeed = { main = 2.4 },
          weaponSpeed = { main = 3.06 },
          speedCurve = {
              main = { fast = { -8.8, -14.7, -10.1 }, slow = { 15.7, 27.6, 45.6 } },
          },
          relics = {} },
        { key = "WARRIOR_2H", ko = "양손 무기/분노 (딜)", en = "Two-Hand Arms/Fury (DPS)", role = "dps", kind = "phys", tree = 1, trees = { 1 },
          hitCaps = { "melee" }, spellCritShare = 0.03,
          values = { str = 2.20, agi = 1.80, sta = 0.20, armor = 0.01, hit = 50.3, hitOver = 0, capMelee = 8,
                     exp = 21.6, expOver = 0, crit = 33.1, haste = 14.2 },
          pvpSurv = { sta = 3.85, armor = 0.06 },
          dps = { main = 16.7, off = 0, ranged = 0.4 },
          refSpeed = { main = 3.6 },
          weaponSpeed = { main = 27.5 },
          speedCurve = {
              main = { fast = { -109.3, -216.9, -327.8 }, slow = { 110.7, 224.5, 335.6 } },
          },
          weaponType = { thSword = 170, thAxePole = 81 },
          relics = {} },
    },
    PALADIN = {
        { key = "PALADIN_RET", ko = "징벌 (딜)", en = "Retribution (DPS)", role = "dps", kind = "phys", tree = 3, trees = { 3 },
          hitCaps = { "melee", "spell" }, spellCritShare = 0.10,
          values = { str = 2.40, agi = 1.88, ap = 1.0, sp = 1.96, school = { holy = 0.81, shadow = 0.10, fire = 0.08 },
                     pierce = 0.65, int = 1.48, sta = 0.20, hit = 42.0, spellHit = 29.3, hitOver = 8.9, capMelee = 8,
                     exp = 53.9, expOver = 0, crit = 37.9, haste = 24.6 },
          pvpSurv = { sta = 5.40, armor = 0.08 },
          dps = { main = 14.1, off = 0, ranged = 0 },
          refSpeed = { main = 3.6 },
          weaponSpeed = { main = 32.6 },
          speedCurve = {
              main = { fast = { -130.8, -219.9, -298.2 }, slow = { 130.3, 211.8, 318.2 } },
          },
          relics = { 23203, 272435, 272434, 249442, 22401 } },
        { key = "PALADIN_HOLY", ko = "신성 (힐)", en = "Holy (Heal)", role = "heal", kind = "heal", tree = 1, trees = { 1 },
          hitCaps = {}, spellCritShare = 1.0,
          values = { heal = 1.0, sdmg = 0, int = 1.91, intCrit = true, spi = 0.44, mp5 = 2.92, sta = 0.10, crit = 27.3,
                     haste = 8.3 },
          pvpSurv = { sta = 1.50, armor = 0.02 },
          dps = { main = 0, off = 0, ranged = 0, wand = 0.5 },
          relics = { 272436, 279248, 228175, 23201, 22400 } },
        { key = "PALADIN_PROT", ko = "보호 (탱)", en = "Protection (Tank)", role = "tank", kind = "caster", tree = 2, trees = { 2 },
          hitCaps = { "melee", "spell" }, spellCritShare = 0.17, threatShare = 0.55,
          values = { sp = 1.03, sdmg = 1.0, school = { holy = 1 }, str = 0.51, agi = 1.74, int = 0.06, intCrit = true,
                     sta = 2.80, armor = 0.11, blockv = 0.71, def = 2.88, defOver = 0.8, block = 3.92, dodge = 17.8,
                     parry = 18.6, hit = 13.9, spellHit = 6.6, hitOver = 6.6, capMelee = 8, exp = 31.7, expOver = 18.9,
                     crit = 11.3, haste = 11.0 },
          surv = { agi = 1.37, sta = 2.72, armor = 0.102, def = 2.97, dodge = 19.6, parry = 19.6, block = 1.66, blockv = 1.33 },
          dps = { main = 2.8, off = 0, ranged = 0 },
          refSpeed = { main = 1.8 },
          weaponSpeed = { main = -13.9 },
          speedCurve = {
              main = { fast = { 74.6, 208.4, 502.5 }, slow = { -36.4, -62.3, -76.8 } },
          },
          relics = { 279247, 272435, 272434, 23203, 23201, 249442, 22401 } },
        { key = "PALADIN_SHOCK", ko = "신충기사 (딜)", en = "Shockadin (DPS)", role = "dps", kind = "phys",
          hitCaps = { "melee", "spell" }, spellCritShare = 0.19,
          values = { str = 2.40, agi = 1.83, ap = 1.0, sp = 2.33, school = { holy = 0.84, shadow = 0.08, fire = 0.07 },
                     pierce = 0.70, int = 1.06, sta = 0.20, hit = 38.4, spellHit = 29.0, hitOver = 5.2, capMelee = 8,
                     exp = 48.0, expOver = 0, crit = 40.6, haste = 24.2 },
          dps = { main = 14.2, off = 0, ranged = 0 },
          weaponSpeed = { main = 24.0 },
          relics = { 272435, 23203, 272434, 249442, 22401 } },
    },
    HUNTER = {
        { key = "HUNTER", ko = "사격/야수 (원거리)", en = "Ranged BM/MM (DPS)", role = "dps", kind = "phys", tree = 2, trees = { 1, 2 },
          hitCaps = { "ranged" }, spellCritShare = 0.01,
          values = { agi = 3.00, int = 1.40, spi = 0.20, sta = 0.15, hit = 39.2, capMelee = 8, crit = 39.4, haste = 20.0,
                     exp = 10.5, expOver = 0, ranged = true },
          dps = { main = 1.2, off = 0.5, ranged = 9.9 },
          weaponSpeed = { ranged = -2.5, rangedLevel = 8.0 },
          relics = {} },
        { key = "HUNTER_WEAVE", ko = "생존 위빙 (딜)", en = "Survival Weave (DPS)", role = "dps", kind = "phys", tree = 3, trees = { 3 },
          hitCaps = { "ranged" }, spellCritShare = 0.04,
          values = { str = 0.85, agi = 4.75, int = 2.02, spi = 0.16, sta = 0.20, hit = 65.0, capMelee = 8, exp = 28.5,
                     expOver = 0, crit = 56.0, haste = 29.3, ranged = true },
          dps = { main = 11.0, off = 0, ranged = 8.8 },
          weaponSpeed = { main = 30.8, ranged = 4.0 },
          relics = {} },
        { key = "HUNTER_MELEE", ko = "근접 생존 (딜)", en = "Melee Survival (DPS)", role = "dps", kind = "phys",
          hitCaps = { "melee", "white" }, spellCritShare = 0.06,
          values = { str = 1.00, agi = 2.56, int = 1.58, sta = 0.25, hit = 59.1, hitOver = 23.4, capMelee = 8,
                     exp = 48.3, expOver = 0, crit = 42.6, haste = 22.2 },
          dps = { main = 11.2, off = 2.9, ranged = 0.8 },
          weaponSpeed = { main = 14.0, off = -20.6 },
          weaponType = { dagger = -84 },
          relics = {} },
    },
    ROGUE = {
        { key = "ROGUE", ko = "전투/맹독 (딜)", en = "Combat / Venom (DPS)", role = "dps", kind = "phys", tree = 2, trees = { 2 },
          hitCaps = { "melee", "white" }, spellCritShare = 0.07,
          values = { str = 1.10, agi = 1.85, sta = 0.10, hit = 22.1, spellHit = 9.0, hitOver = 18.1, capMelee = 8,
                     exp = 22.0, expOver = 0, crit = 21.2, haste = 12.7 },
          pvpSurv = { sta = 1.85, armor = 0.05 },
          dps = { main = 9.6, off = 3.4, ranged = 0.5 },
          refSpeed = { main = 2.8, off = 1.5 },
          weaponSpeed = { main = 16.1, off = -7.46 },
          speedCurve = {
              main = { fast = { -64.8, -125.0, -179.7 }, slow = { 64.2, 130.6, 199.2 } },
              off  = { fast = { 36.2, 104.8 }, slow = { -23.5, -41.1, -54.6 } },
          },
          weaponType = { dagger = -103.1, ohDagger = -18, ohAxeSword = 38.5 },
          relics = {} },
        { key = "ROGUE_ASSASSIN", ko = "암살/잠행 (딜)", en = "Assassination/Subtlety", role = "dps", kind = "phys", tree = 1, trees = { 1, 3 },
          hitCaps = { "melee", "white" }, spellCritShare = 0.11,
          values = { str = 1.10, agi = 2.00, sta = 0.12, hit = 30.3, spellHit = 12.0, hitOver = 22.0, capMelee = 8,
                     exp = 25.7, expOver = 0, crit = 26.7, haste = 13.8 },
          pvpSurv = { sta = 2.50, armor = 0.06 },
          dps = { main = 7.4, off = 2.8, ranged = 0.5 },
          refSpeed = { main = 1.7, off = 1.3 },
          weaponSpeed = { main = 0.02, off = -4.82 },
          speedCurve = {
              main = { fast = { 12.6, 89.9 }, slow = { 12.7, 38.2, 75.5 } },
              off  = { fast = { 30.4 }, slow = { -8.2, -8.6, -3.3 } },
          },
          relics = {} },
    },
    PRIEST = {
        { key = "PRIEST_HEAL", ko = "신성/수양 (힐)", en = "Holy/Discipline (Heal)", role = "heal", kind = "heal", tree = 1, trees = { 1, 2 },
          hitCaps = {}, spellCritShare = 1.0,
          values = { heal = 1.0, sdmg = 0, int = 0.75, intCrit = true, spi = 0.55, mp5 = 1.36, sta = 0.08, crit = 6.0,
                     haste = 2.9 },
          dps = { main = 0, off = 0, ranged = 0, wand = 0.5 },
          relics = {} },
        { key = "PRIEST_SHADOW", ko = "암흑 (딜)", en = "Shadow (DPS)", role = "dps", kind = "caster", tree = 3, trees = { 3 },
          hitCaps = { "spell" }, spellCritShare = 1.0,
          values = { sp = 1.07, sdmg = 1.0, school = { shadow = 1 }, pierce = 3.24, int = 0.26, intCrit = true,
                     spi = 0.12, sta = 0.10, spellHit = 10.5, crit = 13.8, haste = 3.2 },
          dps = { main = 0, off = 0, ranged = 0.37, wand = 0.5 },
          relics = {} },
    },
    SHAMAN = {
        { key = "SHAMAN_ELE", ko = "정기 (딜)", en = "Elemental (DPS)", role = "dps", kind = "caster", tree = 1, trees = { 1 },
          hitCaps = { "spell" }, spellCritShare = 1.0,
          values = { sp = 1.01, sdmg = 1.0, school = { fire = 0.12, nature = 0.88 }, pierce = 2.38, int = 0.23,
                     intCrit = true, spi = 0.05, mp5 = 0.08, sta = 0.08, spellHit = 15.9, crit = 11.1, haste = 9.3 },
          dps = { main = 0, off = 0, ranged = 0, wand = 0.5 },
          relics = { 23199, 228176, 272433, 22395, 263412, 249398, 263436 } },
        { key = "SHAMAN_ENH", ko = "고양 양손 (질풍)", en = "Enhancement 2H (Windfury)", role = "dps", kind = "phys", tree = 2, trees = { 2 },
          hitCaps = { "melee", "spell" }, spellCritShare = 0.37,
          values = { str = 2.20, agi = 1.52, sp = 1.95, sdmg = 1.94, school = { fire = 0.38, nature = 0.52, shadow = 0.08 },
                     pierce = 4.41, int = 2.27, spi = 0.10, sta = 0.20, hit = 45.0, spellHit = 30.0, hitOver = 16.0, capMelee = 8,
                     exp = 47.6, expOver = 0, crit = 43.5, haste = 36.1 },
          dps = { main = 14.0, off = 0, ranged = 0 },
          weaponSpeed = { main = 22.0 },
          relics = { 272432, 22395, 272433, 228176, 263412, 263436 } },
        { key = "SHAMAN_RESTO", ko = "복원 (힐)", en = "Restoration (Heal)", role = "heal", kind = "heal", tree = 3, trees = { 3 },
          hitCaps = {}, spellCritShare = 1.0,
          values = { heal = 1.0, sdmg = 0, int = 0.73, intCrit = true, spi = 0.43, mp5 = 1.71, sta = 0.08, crit = 8.9,
                     haste = 6.3 },
          dps = { main = 0, off = 0, ranged = 0, wand = 0.5 },
          relics = { 272431, 279249, 22345, 249398, 23200, 263436 } },
        { key = "SHAMAN_ENH_1H", ko = "고양 한손+방패 (불꽃)", en = "Enhancement 1H+Shield (Flame)", role = "dps", kind = "phys",
          hitCaps = { "melee", "spell" }, spellCritShare = 0.48,
          values = { str = 1.75, agi = 1.35, sp = 3.40, sdmg = 3.40, school = { fire = 0.58, nature = 0.35, shadow = 0.07 },
                     pierce = 4.80, int = 3.28, spi = 0.12, sta = 0.22, hit = 42.0, spellHit = 34.0, hitOver = 22.0, capMelee = 8,
                     exp = 34.0, expOver = 0, crit = 44.0, haste = 50.9 },
          dps = { main = 9.0, off = 0, ranged = 0 },
          weaponSpeed = { main = -10.0 },
          relics = { 272432, 22395, 272433, 228176, 263412, 263436 } },
    },
    MAGE = {
        { key = "MAGE", ko = "화염/비전 (딜)", en = "Fire / Arcane (DPS)", role = "dps", kind = "caster", tree = 2, trees = { 2 },
          hitCaps = { "spell" }, spellCritShare = 1.0,
          values = { sp = 1.0, school = { arcane = 0.35, fire = 0.65 }, pierce = 2.50, int = 0.68, intCrit = true,
                     spi = 0.20, mp5 = 0.28, sta = 0.06, spellHit = 15.9, crit = 11.3, haste = 9.8 },
          dps = { main = 0, off = 0, ranged = 0, wand = 0.5 },
          relics = {} },
        { key = "MAGE_FROST", ko = "냉기 (딜)", en = "Frost (DPS)", role = "dps", kind = "caster", tree = 3, trees = { 3 },
          hitCaps = { "spell" }, spellCritShare = 1.0, penHit = 6,
          values = { sp = 1.0, school = { frost = 1.0 }, pierce = 2.15, int = 0.24, intCrit = true, spi = 0.09,
                     mp5 = 0.12, sta = 0.05, spellHit = 13.9, crit = 9.5, haste = 10.9 },
          dps = { main = 0, off = 0, ranged = 0, wand = 0.5 },
          relics = {} },
        { key = "MAGE_ARCANE", ko = "비전 (딜)", en = "Arcane (DPS)", role = "dps", kind = "caster", tree = 1, trees = { 1 },
          hitCaps = { "spell" }, spellCritShare = 1.0,
          values = { sp = 1.0, school = { arcane = 0.89, fire = 0.11 }, pierce = 2.99, int = 0.98, intCrit = true,
                     spi = 0.24, mp5 = 0.29, sta = 0.07, spellHit = 15.4, crit = 9.1, haste = 15.9 },
          dps = { main = 0, off = 0, ranged = 0, wand = 0.5 },
          relics = {} },
    },
    WARLOCK = {
        { key = "WARLOCK", ko = "파괴/고통 (딜)", en = "Destruction/Affliction", role = "dps", kind = "caster", tree = 3, trees = { 1, 3 },
          hitCaps = { "spell" }, spellCritShare = 1.0,
          values = { sp = 1.0, school = { fire = 0.50, shadow = 0.50 }, pierce = 2.10, int = 0.35, intCrit = true,
                     spi = 0.12, mp5 = 0.30, sta = 0.12, spellHit = 11.5, crit = 10.3, haste = 6.5 },
          dps = { main = 0, off = 0, ranged = 0.2, wand = 0.8 },
          relics = {} },
        { key = "WARLOCK_DEMO", ko = "악마/화염낙인 (딜)", en = "Demonology / Fire Brand", role = "dps", kind = "caster", tree = 2, trees = { 2 },
          hitCaps = { "spell" }, spellCritShare = 1.0,
          values = { sp = 1.0, school = { fire = 0.74, shadow = 0.26 }, pierce = 1.52, int = 0.32, intCrit = true,
                     spi = 0.09, mp5 = 0.31, sta = 0.15, spellHit = 12.5, crit = 9.4, haste = 7.3 },
          dps = { main = 0, off = 0, ranged = 1.0, wand = 1.0 },
          relics = {} },
    },
    DRUID = {
        { key = "DRUID_BALANCE", ko = "조화 (딜)", en = "Balance (DPS)", role = "dps", kind = "caster", tree = 1, trees = { 1 },
          hitCaps = { "spell" }, spellCritShare = 1.0,
          values = { sp = 1.0, school = { arcane = 0.64, nature = 0.36 }, pierce = 2.05, int = 0.20, intCrit = true,
                     spi = 0.10, mp5 = 0.05, sta = 0.06, spellHit = 10.7, crit = 9.9, haste = 9.5 },
          dps = { main = 0, off = 0, ranged = 0, wand = 0.5 },
          relics = { 23197, 272430, 249441, 249396 } },
        { key = "DRUID_CAT", ko = "야성 (딜)", en = "Feral (DPS)", role = "dps", kind = "phys", tree = 2, trees = { 2 },
          hitCaps = { "melee" }, spellCritShare = 0,
          values = { str = 2.42, agi = 2.79, int = 0.05, spi = 0.05, sta = 0.20, hit = 22.0, capMelee = 8, exp = 22.3,
                     expOver = 0, crit = 30.9, haste = 12.1, feral = true },
          dps = { main = 8.7, off = 0, ranged = 0 },
          relics = { 22397, 220606, 272427, 263411 } },
        { key = "DRUID_BEAR", ko = "야성 (탱)", en = "Feral (Tank)", role = "tank", kind = "phys", tree = 2, trees = { 2 },
          hitCaps = { "melee" }, spellCritShare = 0.01, threatShare = 0.55,
          values = { str = 2.20, agi = 3.19, sta = 3.35, armor = 0.25, armorItem = 0.50, def = 4.68, defOver = 1.5,
                     dodge = 32.7, hit = 32.3, capMelee = 8, exp = 78.3, expOver = 46.5, crit = 23.3, haste = 7.6, feral = true },
          surv = { agi = 2.10, sta = 3.30, armor = 0.25, armorItem = 0.50, def = 4.68, dodge = 32.7 },
          dps = { main = 14.0, off = 0, ranged = 0 },
          relics = { 23198, 272428, 279251, 263435, 272427 } },
        { key = "DRUID_RESTO", ko = "회복 (힐)", en = "Restoration (Heal)", role = "heal", kind = "heal", tree = 3, trees = { 3 },
          hitCaps = {}, spellCritShare = 1.0,
          values = { heal = 1.0, sdmg = 0, int = 0.69, intCrit = true, spi = 1.57, mp5 = 2.13, sta = 0.08, crit = 5.4,
                     haste = 8.1 },
          dps = { main = 0, off = 0, ranged = 0, wand = 0.5 },
          relics = { 272429, 279250, 22398, 249396 } },
    },
}

Rules.notTankItems = { [12641] = true, [10721] = true }

Rules.hitTalents = {
    [20189] = { m = { 1, 2, 3 }, s = { 1, 2, 3 } },
    [13705] = { m = { 1, 2, 3 }, s = { 1, 2, 3 } },
    [29438] = { s = { 2, 4, 6 } },
    [19290] = { m = { 1, 2, 3 }, s = { 1, 2, 3 } },
    [16819] = { m = { 2, 4 }, s = { 2, 4 } },
    [16179] = { m = { 1, 2, 3, 4, 5 }, s = { 1, 2, 3, 4, 5 } },
    [408498] = { s = { 1, 3, 5, 7, 9 } },
    [18174] = { m = { 1, 2, 3, 4, 5 }, s = { 1, 2, 3, 4, 5 } },
    [15260] = { s = { 1, 2, 3, 4, 5 }, spec = "PRIEST_SHADOW" },
}
Rules.defenseTalents = {
    [12297] = { 4, 8, 12, 16, 20 },
    [20096] = { 4, 8, 12, 16, 20 },
}
Rules.expertiseTalents = {
    [30919] = { 1, 2 },
}
Rules.penTalents = {
    [11210] = { 8, 15 },
}
Rules.feralFormSpeed = { DRUID_CAT = 1.0, DRUID_BEAR = 2.5 }
Rules.wandClasses = { PRIEST = true, MAGE = true, WARLOCK = true }
Rules.tankNormStat = { PALADIN = "sdmg" }
Rules.enchantStats = {
    [2523] = { r = 3 },
    [8057] = { r = 3 },
    [2586] = { m = 1 },
    [2588] = { s = 1 },
    [7098] = { m = 2 },
    [7614] = { m = 1, s = 1 },
    [7617] = { m = 1, s = 1 },
    [7625] = { m = 1, s = 1 },
    [7627] = { m = 1, s = 1 },
    [7630] = { m = 1, s = 1 },
    [7631] = { m = 1, s = 1, d = 7 },
    [7866] = { m = 3, s = 3 },
    [923] = { d = 7 },
    [924] = { d = 3 },
    [925] = { d = 5 },
    [2503] = { d = 3 },
    [2583] = { d = 7 },
    [2584] = { d = 7 },
    [7616] = { d = 7 },
    [7618] = { d = 7 },
    [7624] = { d = 7 },
    [7629] = { d = 7 },
    [7633] = { d = 7 },
    [7885] = { d = 7 },
    [8214] = { d = 9 },
    [8719] = { d = 4 },
}
Rules.racialMultipliers = {
    [1] = { spi = 1.10 },
    [7] = { int = 1.05 },
}
Rules.hitPassives = {
    [1281744] = { m = 1, s = 1 },
    [16180] = { m = 1, s = 1 }, [16196] = { m = 2, s = 2 }, [16198] = { m = 3, s = 3 },
}
Rules.raceHit = { [3] = { m = 1, s = 1 } }

local specByKey = {}
for class, list in pairs(Rules.specs) do
    for index = 1, #list do
        local spec = list[index]
        spec.class, spec.index = class, index
        specByKey[spec.key] = spec
    end
end

function Rules.Spec(class, index)
    local list = Rules.specs[class]
    return list and list[index] or nil
end
function Rules.SpecByKey(key) return specByKey[key] end

Rules.caps = {
    level = 60,
    hit = { low = 5, boss = 8, dualLow = 24, dualBoss = 27, dualShare = 0.22 },
    spellHit = { low = 4, boss = 17 },
    expertise = { soft = 6.5, hard = 14 },
    defense = { boss = 440, perLevel = 5 },
}

Rules.capPresetOrder = { "raid", "plus2", "plus1", "pvp" }
Rules.capPresets = {
    raid = { key = "raid", ko = "레이드 (+3)", en = "Raid Boss (+3)", melee = 8, ranged = 8, spell = 17, white = 27,
        dodge = 6.5, parry = 14, defense = 440 },
    plus2 = { key = "plus2", ko = "던전 (+2)", en = "Dungeon (+2)", melee = 6, ranged = 6, spell = 6, white = 25,
        dodge = 6, parry = 6, defense = 440 },
    plus1 = { key = "plus1", ko = "정예 (+1)", en = "Target (+1)", melee = 5.5, ranged = 5.5, spell = 5, white = 24.5,
        dodge = 5.5, parry = 5.5, defense = 440 },
    pvp = { key = "pvp", ko = "PvP (+0)", en = "PvP (+0)", melee = 5, ranged = 5, spell = 4, white = 24,
        dodge = 5, parry = 5, defense = 440 },
}

function Rules.Caps(level, spec, presetKey)
    local caps = Rules.caps
    level = tonumber(level) or 0
    if level < caps.level then
        return {
            enforced = false,
            preset = "leveling",
            hit = { cap = math.huge, second = math.huge },
            spellHit = math.huge,
            expertise = { soft = math.huge, hard = math.huge },
            defense = math.huge,
        }
    end
    local key = presetKey or (ns.db and ns.db.capPreset) or "raid"
    local preset = Rules.capPresets[key] or Rules.capPresets.raid
    local values = type(spec) == "table" and spec.values or nil
    local isRanged = values and values.ranged == true
    local isDualWieldDps = values and spec.kind == "phys" and spec.role == "dps"
        and not isRanged and not values.feral and Rules.DualWield(spec.class, level)
    local hitCap = isRanged and preset.ranged or preset.melee
    local second = isDualWieldDps and preset.white or hitCap
    local isTank = type(spec) == "table" and spec.role == "tank"
    return {
        enforced = true,
        preset = preset.key,
        hit = { cap = hitCap, second = second },
        spellHit = preset.spell,
        expertise = { soft = preset.dodge, hard = isTank and preset.parry or preset.dodge },
        defense = preset.defense,
    }
end

Rules.model = {

    reference = { phys = 2000, caster = 900, heal = 1200 },

    ratings = { DEFENSE = 2, DODGE = 3, PARRY = 4, BLOCK = 5, HIT_MELEE = 6, HIT_RANGED = 7, HIT_SPELL = 8,
        CRIT_MELEE = 9, CRIT_RANGED = 10, CRIT_SPELL = 11, HASTE_MELEE = 18, HASTE_RANGED = 19, HASTE_SPELL = 20,
        EXPERTISE = 24 },
    ratingFallback = { [2] = 1, [3] = 12, [4] = 15, [5] = 5, [6] = 10, [7] = 10, [8] = 10, [9] = 14, [10] = 14, [11] = 14,
        [18] = 10, [19] = 10, [20] = 10, [24] = 10 },

    strAP = { WARRIOR = 2, PALADIN = 2, SHAMAN = 2, DRUID = 2, ROGUE = 1, HUNTER = 1, MAGE = 1, PRIEST = 1, WARLOCK = 1 },
    agiAP = { ROGUE = 1, HUNTER = 1 },
    hunterAgiRAP = 2,

    agiCrit60 = { WARRIOR = 20, PALADIN = 20, SHAMAN = 20, DRUID = 20, ROGUE = 29, HUNTER = 53 },
    intCrit60 = { MAGE = 59.5, PRIEST = 59.2, WARLOCK = 60.5, DRUID = 60, SHAMAN = 59, PALADIN = 54 },
    agiCritDefault = 20, intCritDefault = 60,

    dpsPower = 14,
    physFloor = 60,
    spellFloor = 30,
    spellPerLevel = 10,
    assumedSpellPerLevel = 5,
    assumedPhysDivisor = 2,
    feralFormPerLevel = 2,
    forms = { [1] = true, [5] = true, [8] = true },
    spellSchools = { 2, 3, 4, 5, 6, 7 },
    blockValuePerStr = 20,
    armorPerAgi = 2,
    retryDefault = 5,
    refSpeed = { main1h = 2.4, main2h = 3.3, off = 2.0, ranged = 2.8 },
    speedCurveStep = 0.4,
}

local LEVEL_BRACKETS = {
    { from = 1,  upTo = 9,  pctScale = 0.12, speedScale = 0.08 },
    { from = 10, upTo = 14, pctScale = 0.18, speedScale = 0.14 },
    { from = 15, upTo = 19, pctScale = 0.24, speedScale = 0.20 },
    { from = 20, upTo = 24, pctScale = 0.31, speedScale = 0.26 },
    { from = 25, upTo = 29, pctScale = 0.39, speedScale = 0.33 },
    { from = 30, upTo = 34, pctScale = 0.47, speedScale = 0.42 },
    { from = 35, upTo = 39, pctScale = 0.56, speedScale = 0.51 },
    { from = 40, upTo = 44, pctScale = 0.65, speedScale = 0.61 },
    { from = 45, upTo = 49, pctScale = 0.74, speedScale = 0.72 },
    { from = 50, upTo = 54, pctScale = 0.82, speedScale = 0.81 },
    { from = 55, upTo = 59, pctScale = 0.90, speedScale = 0.90 },
}

function Rules.LevelAdjust(spec, level)
    level = tonumber(level) or Rules.caps.level
    if level >= 58 or type(spec) ~= "table" then return nil end
    local lv = math.min(1, math.max(0, (58 - level) / 48))
    if spec.role == "tank" then
        return { sta = 1.80 * lv, armor = 0.08 * lv, spi = 0.25 * lv }
    elseif spec.kind == "heal" then
        return { int = 1.20 * lv, spi = 0.85 * lv, mp5 = 1.80 * lv, sta = 0.25 * lv, wand = 0.8 * lv }
    elseif spec.kind == "caster" then
        return { int = 0.55 * lv, spi = 0.45 * lv, mp5 = 1.40 * lv, sta = 0.35 * lv, wand = 1.1 * lv }
    elseif spec.values and spec.values.ranged then
        return { sta = 0.70 * lv, spi = 0.45 * lv, mp5 = 1.20 * lv }
    else
        return { sta = 1.05 * lv, spi = 0.60 * lv, armor = 0.025 * lv }
    end
end

function Rules.LevelBracket(spec, level)
    local top = Rules.caps.level
    level = tonumber(level) or top
    local kind = (type(spec) == "table" and spec.kind) or "phys"
    local ref = Rules.model.reference[kind] or Rules.model.reference.phys
    if level >= top then
        return {
            from = top, upTo = top, pctScale = 1.0, speedScale = 1.0,
            threatShare = (type(spec) == "table" and spec.threatShare) or 0.55,
            staAdd = 0, intAdd = 0, spiAdd = 0, mp5Add = 0, armorAdd = 0, wandAdd = 0,
            nominalPower = ref,
        }
    end
    local picked = LEVEL_BRACKETS[1]
    for i = 1, #LEVEL_BRACKETS do
        if level <= LEVEL_BRACKETS[i].upTo then
            picked = LEVEL_BRACKETS[i]
            break
        end
    end
    local adj = Rules.LevelAdjust(spec, level)
    return {
        from = picked.from, upTo = picked.upTo,
        pctScale = picked.pctScale, speedScale = picked.speedScale,
        threatShare = 0.45,
        staAdd = adj and adj.sta or 0,
        intAdd = adj and adj.int or 0,
        spiAdd = adj and adj.spi or 0,
        mp5Add = adj and adj.mp5 or 0,
        armorAdd = adj and adj.armor or 0,
        wandAdd = adj and adj.wand or 0,
        nominalPower = ref * picked.pctScale,
    }
end

Rules.margin = { pct = 0.05, abs = 0.5 }

Rules.sortStats = {
    { key = "armor", ko = "방어도", en = "Armor", stats = { "armor" },
      tokens = { "RESISTANCE0_NAME" } },
    { key = "dps", ko = "초당 공격력", en = "DPS", stats = { "dps" },
      tokens = { "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" } },
    { key = "str", ko = "힘", en = "Strength", stats = { "str" },
      tokens = { "ITEM_MOD_STRENGTH_SHORT" } },
    { key = "agi", ko = "민첩성", en = "Agility", stats = { "agi" },
      tokens = { "ITEM_MOD_AGILITY_SHORT" } },
    { key = "sta", ko = "체력", en = "Stamina", stats = { "sta" },
      tokens = { "ITEM_MOD_STAMINA_SHORT" } },
    { key = "int", ko = "지능", en = "Intellect", stats = { "int" },
      tokens = { "ITEM_MOD_INTELLECT_SHORT" } },
    { key = "spi", ko = "정신력", en = "Spirit", stats = { "spi" },
      tokens = { "ITEM_MOD_SPIRIT_SHORT" } },
    { key = "sp", ko = "주문력", en = "Spell power", stats = { "sp" },
      tokens = { "ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT" } },
    { key = "heal", ko = "치유량", en = "Healing", stats = { "heal" },
      tokens = { "ITEM_MOD_HEALING_DONE_SHORT", "ITEM_MOD_SPELL_HEALING_DONE_SHORT" } },
    { key = "ap", ko = "전투력", en = "Attack power", stats = { "ap", "rap" },
      tokens = { "ITEM_MOD_ATTACK_POWER_SHORT", "ITEM_MOD_RANGED_ATTACK_POWER_SHORT" } },
    { key = "mp5", ko = "5초당 마나 회복", en = "Mana per 5 sec", stats = { "mp5" },
      tokens = { "ITEM_MOD_MANA_REGENERATION_SHORT" } },
    { key = "def", ko = "방어 숙련도", en = "Defense", stats = { "def" },
      tokens = { "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT" } },
    { key = "hit", ko = "적중도", en = "Hit rating", stats = { "hit" },
      tokens = { "ITEM_MOD_HIT_RATING_SHORT" } },
    { key = "crit", ko = "치명타", en = "Critical strike", stats = { "crit" },
      tokens = { "ITEM_MOD_CRIT_RATING_SHORT" } },
}

Rules.setSpecs = {}

Rules.setSpecs.recommended = {
    [221] = "ROGUE", [281] = "WARRIOR_DPS", [282] = "WARRIOR_DPS", [301] = "SHAMAN_ENH",
    [341] = "MAGE", [343] = "MAGE", [344] = "PRIEST_SHADOW", [345] = "WARLOCK",
    [346] = "WARLOCK", [347] = "ROGUE", [348] = "ROGUE", [361] = "HUNTER",
    [362] = "HUNTER", [383] = "WARRIOR_DPS", [384] = "WARRIOR_DPS", [386] = "SHAMAN_ENH",
    [387] = "MAGE", [388] = "MAGE", [389] = "PRIEST_SHADOW", [390] = "PRIEST_SHADOW",
    [391] = "WARLOCK", [392] = "WARLOCK", [393] = "ROGUE", [394] = "ROGUE",
    [395] = "HUNTER", [396] = "HUNTER", [401] = "PALADIN_HOLY", [402] = "PALADIN_HOLY",
    [475] = "PALADIN_HOLY", [476] = "SHAMAN_ELE", [477] = "HUNTER", [478] = "ROGUE",
    [479] = "DRUID_BALANCE", [480] = "PRIEST_HEAL", [481] = "WARLOCK", [482] = "MAGE",
    [493] = "DRUID_BEAR", [494] = "DRUID_CAT", [497] = "ROGUE", [498] = "ROGUE",
    [499] = "WARLOCK", [500] = "WARLOCK", [502] = "SHAMAN_ELE", [503] = "MAGE",
    [504] = "MAGE", [507] = "PRIEST_HEAL", [508] = "PRIEST_SHADOW", [509] = "HUNTER",
    [510] = "HUNTER", [521] = "DRUID_RESTO", [522] = "ROGUE", [523] = "WARRIOR_TANK",
    [524] = "ROGUE", [525] = "PRIEST_HEAL", [526] = "MAGE", [527] = "SHAMAN_RESTO",
    [528] = "PALADIN_HOLY", [529] = "WARLOCK", [530] = "HUNTER", [537] = "WARRIOR_DPS",
    [538] = "SHAMAN_ENH", [539] = "DRUID_RESTO", [540] = "PRIEST_SHADOW", [541] = "WARLOCK",
    [542] = "MAGE", [543] = "HUNTER", [545] = "WARRIOR_DPS", [546] = "MAGE",
    [547] = "WARLOCK", [548] = "ROGUE", [549] = "PRIEST_SHADOW", [550] = "HUNTER",
    [551] = "DRUID_RESTO", [1940] = "PALADIN_RET", [1941] = "PALADIN_HOLY", [2072] = "PRIEST_HEAL",
    [2073] = "PRIEST_HEAL", [2074] = "PRIEST_HEAL", [2075] = "PRIEST_HEAL", [2076] = "DRUID_RESTO",
    [2077] = "DRUID_RESTO", [2078] = "DRUID_BALANCE", [2079] = "DRUID_BALANCE", [2080] = "DRUID_BALANCE",
    [2081] = "DRUID_BALANCE", [2082] = "PALADIN_HOLY", [2083] = "PALADIN_HOLY", [2084] = "PALADIN_RET",
    [2085] = "PALADIN_RET", [2086] = "PALADIN_RET", [2087] = "PALADIN_RET", [2088] = "SHAMAN_ENH",
    [2089] = "SHAMAN_ENH", [2090] = "SHAMAN_RESTO", [2091] = "SHAMAN_RESTO", [2092] = "SHAMAN_RESTO",
    [2093] = "SHAMAN_RESTO", [2094] = "SHAMAN_ELE", [2095] = "SHAMAN_ELE", [2096] = "SHAMAN_ELE",
    [2097] = "SHAMAN_ELE", [2098] = "MAGE", [2099] = "ROGUE", [2100] = "WARLOCK",
    [2101] = "HUNTER", [2102] = "WARRIOR_DPS", [2103] = "WARRIOR_TANK", [2104] = "PRIEST_HEAL",
    [2105] = "PRIEST_SHADOW", [2106] = "PALADIN_RET", [2107] = "PALADIN_HOLY", [2108] = "PALADIN_PROT",
    [2109] = "SHAMAN_RESTO", [2110] = "SHAMAN_ENH", [2111] = "SHAMAN_ELE", [2112] = "DRUID_RESTO",
    [2113] = "DRUID_BEAR", [2114] = "DRUID_BALANCE", [2115] = "DRUID_CAT",
}

Rules.setSpecs.variants = {
    [1667] = {
        DRUID_BALANCE = { 226772, 226773, 226774, 226775, 226776, 226777, 226778, 226779 },
        DRUID_CAT = { 226788, 226789, 226790, 226791, 226792, 226793, 226794, 226795 },
        DRUID_BEAR = { 226796, 226797, 226798, 226799, 226801, 226802, 226803, 226804 },
        DRUID_RESTO = { 226780, 226781, 226782, 226783, 226784, 226785, 226786, 226787 },
    },
    [1669] = {
        HUNTER = { 226881, 226882, 226883, 226884, 226885, 226886, 226887, 226888 },
    },
    [1671] = {
        MAGE = { 226929, 226930, 226931, 226932, 226933, 226934, 226935, 226936 },
    },
    [1673] = {
        PALADIN_RET = { 226969, 226970, 226971, 226972, 226973, 226974, 226975, 226976 },
        PALADIN_HOLY = { 226977, 226978, 226979, 226980, 226981, 226982, 226983, 226984 },
        PALADIN_PROT = { 226985, 226986, 226987, 226988, 226989, 226990, 226991, 226992 },
    },
    [1675] = {
        PRIEST_HEAL = { 226945, 226946, 226947, 226948, 226949, 226950, 226951, 226952 },
        PRIEST_SHADOW = { 226953, 226954, 226955, 226956, 226957, 226958, 226959, 226960 },
    },
    [1676] = {
        ROGUE = { 226825, 226826, 226827, 226828, 226829, 226830, 226831, 226832 },
    },
    [1679] = {
        SHAMAN_ELE = { 227001, 227002, 227003, 227004, 227005, 227006, 227007, 227008 },
        SHAMAN_ENH = { 227017, 227018, 227019, 227020, 227021, 227022, 227023, 227024 },
        SHAMAN_RESTO = { 227009, 227010, 227011, 227012, 227013, 227014, 227015, 227016 },
    },
    [1681] = {
        WARLOCK = { 226905, 226906, 226907, 226908, 226909, 226910, 226911, 226912 },
    },
    [1778] = {
        WARRIOR_DPS = { 226857, 226858, 226859, 226860, 226861, 226862, 226863, 226864 },
        WARRIOR_TANK = { 226865, 226866, 226867, 226868, 226869, 226870, 226871, 226872 },
    },
}

Rules.reputationItems = set{
    4996, 20041, 20042, 20043, 20044, 20045, 20046, 20047, 20048, 20049,
    20050, 20051, 20052, 20053, 20054, 20055, 20056, 20057, 20058, 20059,
    20060, 20061, 20068, 20069, 20070, 20071, 20072, 20073, 20088, 20089,
    20090, 20091, 20092, 20093, 20094, 20095, 20096, 20097, 20098, 20099,
    20100, 20101, 20102, 20103, 20104, 20105, 20106, 20107, 20108, 20109,
    20110, 20111, 20112, 20113, 20114, 20115, 20116, 20117, 20118, 20119,
    20120, 20121, 20122, 20123, 20124, 20125, 20126, 20127, 20128, 20129,
    20150, 20151, 20152, 20153, 20154, 20155, 20156, 20157, 20158, 20159,
    20160, 20161, 20162, 20163, 20164, 20165, 20166, 20167, 20168, 20169,
    20170, 20171, 20172, 20173, 20174, 20175, 20176, 20177, 20178, 20179,
    20180, 20181, 20182, 20183, 20184, 20185, 20186, 20187, 20188, 20189,
    20190, 20191, 20192, 20193, 20194, 20195, 20196, 20197, 20198, 20199,
    20200, 20201, 20202, 20203, 20204, 20205, 20206, 20207, 20208, 20209,
    20210, 20211, 20212, 20214, 20220, 21115, 21116, 21117, 21118, 21119,
    21120, 21196, 21197, 21198, 21199, 21200, 21201, 21202, 21203, 21204,
    21205, 21206, 21207, 21208, 21209, 21210, 21326, 271903, 271904, 271905,
    271906, 271908, 271909, 271910, 271911, 271913, 271914, 271915, 271916, 271917,
    271918, 271919, 271920, 271940, 271941, 271945, 271946, 271955, 272059, 272060,
    272061, 272062, 272064, 272065, 272066, 272067, 272068, 272069, 272070, 272071,
    272072, 272073, 272074, 272075, 272095, 272096, 272097, 272098, 272105, 274021,
    274022, 274023, 274024, 274740, 274741, 274742, 274743, 274744, 274745, 274746,
    274747, 274748, 274749, 274750, 274751, 274752, 274753, 274754, 274755, 274756,
    274757, 274758, 274759, 274760, 274761, 275968, 275969, 275970, 275971, 275972,
    275973, 275974, 275975, 275976, 275977, 275979, 275980, 275981, 275982, 275983,
    275984, 276199, 276200, 276201, 276202, 276203, 276204,
}

local FIRST_RAIDS_OPEN = 1796857200

Rules.gates = {
    launch = 1793833200,
    order = { "legacyRaid", "firstRaid", "darkmoonDeck", "darkmoon" },

    legacyRaid = {
        instance = "raid",
        maps = set{ 309, 409, 469, 509, 531, 533 },
        names = set{ "줄구룹", "zul'gurub", "화산 심장부", "molten core", "검은날개 둥지", "blackwing lair",
            "안퀴라즈 폐허", "ruins of ahn'qiraj", "안퀴라즈 사원", "ahn'qiraj temple", "temple of ahn'qiraj",
            "낙스라마스", "naxxramas", "월드 보스", "world boss" },
        npcs = set{ 6109, 12397, 14887, 14888, 14889, 14890 },
        quests = set{ 7782, 7784, 7787, 8181, 8183, 8201, 8544, 8559, 8560, 8561, 8562, 8620, 8729, 8730, 8736, 8745,
            8789, 8790, 8791, 8802, 9023, 9120, 9230, 9232, 9257, 9269, 9270, 9271 },
        questRanges = { { 8041, 8113 }, { 8116, 8119 }, { 8141, 8148 }, { 8592, 8596 }, { 8602, 8603 }, { 8621, 8669 },
            { 8689, 8712 }, { 8747, 8766 }, { 9034, 9050 }, { 9054, 9093 }, { 9095, 9118 }, { 9234, 9246 } },
    },

    firstRaid = {
        instance = "raid",
        opens = FIRST_RAIDS_OPEN,
        maps = set{ 249, 2981, 3052 },
        names = set{ "오닉시아의 둥지", "onyxia's lair", "지하 심굴", "지하굴", "지하 동굴", "barrow deeps",
            "the barrow deeps", "하이잘 정상", "hyjal summit" },
        npcs = set{ 10184, 12129 },
        quests = set{ 7491, 7496, 7509 },
    },

    darkmoonDeck = {
        opens = FIRST_RAIDS_OPEN - 2 * 60 * 60,
        kind = "quest",
        quests = set{ 7907, 7927, 7928, 7929 },
    },

    darkmoon = {
        kind = "vendor",
        offer = true,
        vendor = 14828,
        token = 19182,
    },
}

Rules.dungeonMaps = set{ 33, 34, 36, 43, 47, 48, 70, 90, 109, 129, 189, 209, 229, 230, 289, 329, 349, 389, 429,
    2959, 2970, 2974, 2994, 2998, 2999, 3001, 3039, 3065 }

local function plainName(name)
    if type(name) ~= "string" then return nil end
    return (name:gsub("[A-Z]", function(letter) return string.char(letter:byte() + 32) end))
end

local function questIn(gate, quest)
    if type(quest) ~= "number" then return false end
    if gate.quests and gate.quests[quest] then return true end
    local ranges = gate.questRanges
    if ranges then
        for i = 1, #ranges do
            if quest >= ranges[i][1] and quest <= ranges[i][2] then return true end
        end
    end
    return false
end

function Rules.GateOf(kind, value)
    local gates = Rules.gates
    if value == nil then return nil end
    if kind == "map" then
        if gates.legacyRaid.maps[value] then return "legacyRaid" end
        if gates.firstRaid.maps[value] then return "firstRaid" end
    elseif kind == "place" then
        local name = plainName(value)
        if name == nil then return nil end
        if gates.legacyRaid.names[name] then return "legacyRaid" end
        if gates.firstRaid.names[name] then return "firstRaid" end
    elseif kind == "quest" then
        if questIn(gates.legacyRaid, value) then return "legacyRaid" end
        if questIn(gates.firstRaid, value) then return "firstRaid" end
        if questIn(gates.darkmoonDeck, value) then return "darkmoonDeck" end
    elseif kind == "npc" then
        if gates.legacyRaid.npcs[value] then return "legacyRaid" end
        if gates.firstRaid.npcs[value] then return "firstRaid" end
        if value == gates.darkmoon.vendor then return "darkmoon" end
    end
    return nil
end

function Rules.GateOfRow(row)
    if type(row) ~= "table" then return nil end
    local gates = Rules.gates
    local name = plainName(row.inst)
    local legacy, first = gates.legacyRaid, gates.firstRaid
    if legacy.maps[row.map] or legacy.npcs[row.creature] or (name and legacy.names[name]) or questIn(legacy, row.qid) then return "legacyRaid" end
    if first.maps[row.map] or first.npcs[row.creature] or (name and first.names[name]) or questIn(first, row.qid) then
        return "firstRaid"
    end
    if row.kind == "quest" and questIn(gates.darkmoonDeck, row.qid) then return "darkmoonDeck" end
    if row.kind == "vendor" then
        local faire = gates.darkmoon
        if row.creature == faire.vendor then return "darkmoon" end
        if type(row.cost) == "string" and ("," .. row.cost):find("," .. faire.token .. ":", 1, true) then return "darkmoon" end
    end
    return nil
end

local gateByKey = {}
for i = 1, #Rules.gates.order do
    local key = Rules.gates.order[i]
    gateByKey[key] = Rules.gates[key]
end

function Rules.GateOpen(key, serverTime)
    local gate = key and gateByKey[key]
    if not gate or gate.offer then return true end
    if not gate.opens then return false, "closed" end
    if (tonumber(serverTime) or 0) >= gate.opens then return true end
    return false, "opens", gate.opens
end
