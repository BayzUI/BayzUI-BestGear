local ADDON, ns = ...

local type, pairs, ipairs, tonumber, tostring, pcall, rawget = type, pairs, ipairs, tonumber, tostring, pcall, rawget
local floor, ceil, max, min, sort, format, match = math.floor, math.ceil, math.max, math.min, table.sort, string.format, string.match

local Core = ns.Core

local Recommend = {}
ns.Recommend = Recommend

local EQUIP_JOB = "bgf.equipbest"
local PREFIX = "|cffF1BD57BayzUI - Best Gear|r: "

local function say(msg, r, g, b)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. tostring(msg))
    end
    if UIErrorsFrame and r then
        UIErrorsFrame:AddMessage(tostring(msg), r, g, b)
    end
end

-- keep: resistance only, worth no points here; still listed, below the ones with a gain
local ENCHANTS = {

    { groups = { HEAD = true, LEGS = true }, req = 50, itemID = 18330, stats = { sp = 8, heal = 8 },
      ko = "집중의 영석 (주문력/치유 +8)", en = "Arcanum of Focus (+8 Spell Power)", srcKo = "혈투의 전장 고서", srcEn = "Dire Maul Libram" },
    { groups = { HEAD = true, LEGS = true }, req = 50, itemID = 18329, stats = { hastePct = 1 },
      ko = "신속의 영석 (가속 +1%)", en = "Arcanum of Rapidity (+1% Haste)", srcKo = "혈투의 전장 고서", srcEn = "Dire Maul Libram" },
    { groups = { HEAD = true, LEGS = true }, req = 50, itemID = 18331, stats = { dodgePct = 1 },
      ko = "보호의 영석 (회피 +1%)", en = "Arcanum of Protection (+1% Dodge)", srcKo = "혈투의 전장 고서", srcEn = "Dire Maul Libram" },
    { groups = { HEAD = true, LEGS = true }, req = 50, itemID = 11645, stats = { str = 8 },
      ko = "하급 탐욕의 영약 (힘 +8)", en = "Lesser Arcanum of Voracity (+8 Strength)", srcKo = "불타는 평원 성서", srcEn = "Burning Steppes Libram" },
    { groups = { HEAD = true, LEGS = true }, req = 50, itemID = 11647, stats = { agi = 8 },
      ko = "하급 탐욕의 영약 (민첩성 +8)", en = "Lesser Arcanum of Voracity (+8 Agility)", srcKo = "불타는 평원 성서", srcEn = "Burning Steppes Libram" },
    { groups = { HEAD = true, LEGS = true }, req = 50, itemID = 11648, stats = { int = 8 },
      ko = "하급 탐욕의 영약 (지능 +8)", en = "Lesser Arcanum of Voracity (+8 Intellect)", srcKo = "불타는 평원 성서", srcEn = "Burning Steppes Libram" },
    { groups = { HEAD = true, LEGS = true }, req = 50, itemID = 11642, stats = { sta = 10 },
      ko = "하급 골격의 영약 (생명력 +150)", en = "Lesser Arcanum of Constitution (+150 HP)", srcKo = "불타는 평원 성서", srcEn = "Burning Steppes Libram" },
    { groups = { HEAD = true, LEGS = true }, req = 50, itemID = 11643, stats = { armor = 125 },
      ko = "하급 불굴의 영약 (방어도 +125)", en = "Lesser Arcanum of Tenacity (+125 Armor)", srcKo = "불타는 평원 성서", srcEn = "Burning Steppes Libram" },

    { groups = { SHOULDER = true }, req = 55, itemID = 18182, keep = true, stats = { resArcane = 5, resFire = 5, resFrost = 5, resNature = 5, resShadow = 5, resHoly = 5 },
      ko = "여명의 오색 장막 (모든 저항 +5)", en = "Chromatic Mantle of the Dawn (+5 All Res)", srcKo = "은빛여명회 평판", srcEn = "Argent Dawn Rep" },

    { groups = { CLOAK = true }, skill = 300, spellID = 1219587, stats = { agi = 5 },
      ko = "망토 마법부여 - 민첩성 (+5)", en = "Enchant Cloak - Agility (+5)", srcKo = "마법부여 300 (상인 도안)", srcEn = "Enchanting 300" },
    { groups = { CLOAK = true }, skill = 225, spellID = 13882, stats = { agi = 3 },
      ko = "망토 마법부여 - 하급 민첩성 (+3)", en = "Enchant Cloak - Lesser Agility (+3)", srcKo = "마법부여 225", srcEn = "Enchanting 225" },
    { groups = { CLOAK = true }, skill = 285, spellID = 20015, stats = { armor = 70 },
      ko = "망토 마법부여 - 최상급 보호 (방어도 +70)", en = "Enchant Cloak - Superior Defense (+70 Armor)", srcKo = "마법부여 285", srcEn = "Enchanting 285" },
    { groups = { CLOAK = true }, skill = 205, spellID = 13746, stats = { armor = 60 },
      ko = "망토 마법부여 - 상급 보호 (방어도 +60)", en = "Enchant Cloak - Greater Defense (+60 Armor)", srcKo = "마법부여 205", srcEn = "Enchanting 205" },
    { groups = { CLOAK = true }, skill = 265, spellID = 20014, keep = true, stats = { resArcane = 5, resFire = 5, resFrost = 5, resNature = 5, resShadow = 5, resHoly = 5 },
      ko = "망토 마법부여 - 상급 저항 (모든 저항 +5)", en = "Enchant Cloak - Greater Resistance (+5 All Res)", srcKo = "마법부여 265", srcEn = "Enchanting 265" },

    { groups = { CHEST = true }, skill = 300, spellID = 20025, stats = { str = 4, agi = 4, sta = 4, int = 4, spi = 4 },
      ko = "가슴보호구 마법부여 - 상급 능력치 (모든 능력치 +4)", en = "Enchant Chest - Greater Stats (+4 All)", srcKo = "마법부여 300", srcEn = "Enchanting 300" },
    { groups = { CHEST = true }, skill = 245, spellID = 13941, stats = { str = 3, agi = 3, sta = 3, int = 3, spi = 3 },
      ko = "가슴보호구 마법부여 - 능력치 (모든 능력치 +3)", en = "Enchant Chest - Stats (+3 All)", srcKo = "마법부여 245", srcEn = "Enchanting 245" },
    { groups = { CHEST = true }, skill = 275, spellID = 20026, stats = { sta = 10 },
      ko = "가슴보호구 마법부여 - 일급 체력 (+10)", en = "Enchant Chest - Major Stamina (+10)", srcKo = "마법부여 275", srcEn = "Enchanting 275" },
    { groups = { CHEST = true }, skill = 290, spellID = 20028, stats = { int = 10 },
      ko = "가슴보호구 마법부여 - 일급 지능 (+10)", en = "Enchant Chest - Major Intellect (+10)", srcKo = "마법부여 290", srcEn = "Enchanting 290" },
    { groups = { CHEST = true }, skill = 150, spellID = 13626, stats = { str = 1, agi = 1, sta = 1, int = 1, spi = 1 },
      ko = "가슴보호구 마법부여 - 최하급 능력치 (모든 능력치 +1)", en = "Enchant Chest - Minor Stats (+1 All)", srcKo = "마법부여 150", srcEn = "Enchanting 150" },

    { groups = { WRIST = true }, skill = 300, spellID = 1220624, stats = { sp = 16, heal = 16 },
      ko = "손목보호구 마법부여 - 상급 주문력 (+16)", en = "Enchant Bracer - Greater Spellpower (+16)", srcKo = "마법부여 300 (상인 도안)", srcEn = "Enchanting 300" },
    { groups = { WRIST = true }, skill = 300, spellID = 23802, stats = { heal = 24, sp = 8 },
      ko = "손목보호구 마법부여 - 치유 마법 강화 (+24)", en = "Enchant Bracer - Healing Power (+24)", srcKo = "마법부여 300 (은빛여명회)", srcEn = "Enchanting 300 (Argent Dawn)" },
    { groups = { WRIST = true }, skill = 295, spellID = 20010, stats = { str = 9 },
      ko = "손목보호구 마법부여 - 최상급 힘 (+9)", en = "Enchant Bracer - Superior Strength (+9)", srcKo = "마법부여 295", srcEn = "Enchanting 295" },
    { groups = { WRIST = true }, skill = 295, spellID = 1248599, stats = { agi = 9 },
      ko = "손목보호구 마법부여 - 최상급 민첩성 (+9)", en = "Enchant Bracer - Superior Agility (+9)", srcKo = "마법부여 295", srcEn = "Enchanting 295" },
    { groups = { WRIST = true }, skill = 300, spellID = 20011, stats = { sta = 9 },
      ko = "손목보호구 마법부여 - 최상급 체력 (+9)", en = "Enchant Bracer - Superior Stamina (+9)", srcKo = "마법부여 300", srcEn = "Enchanting 300" },
    { groups = { WRIST = true }, skill = 290, spellID = 23801, stats = { mp5 = 4 },
      ko = "손목보호구 마법부여 - 마나 재생 (5초당 4)", en = "Enchant Bracer - Mana Regeneration (4 mp5)", srcKo = "마법부여 290 (은빛여명회)", srcEn = "Enchanting 290" },
    { groups = { WRIST = true }, skill = 235, spellID = 13931, stats = { defSkill = 7 },
      ko = "손목보호구 마법부여 - 회피 (방어 숙련 +7)", en = "Enchant Bracer - Deflection (+7 Defense)", srcKo = "마법부여 235", srcEn = "Enchanting 235" },
    { groups = { WRIST = true }, skill = 180, spellID = 13661, stats = { str = 5 },
      ko = "손목보호구 마법부여 - 힘 (+5)", en = "Enchant Bracer - Strength (+5)", srcKo = "마법부여 180", srcEn = "Enchanting 180" },
    { groups = { WRIST = true }, skill = 190, spellID = 1248497, stats = { agi = 5 },
      ko = "손목보호구 마법부여 - 민첩성 (+5)", en = "Enchant Bracer - Agility (+5)", srcKo = "마법부여 190", srcEn = "Enchanting 190" },
    { groups = { WRIST = true }, skill = 210, spellID = 13822, stats = { int = 5 },
      ko = "손목보호구 마법부여 - 지능 (+5)", en = "Enchant Bracer - Intellect (+5)", srcKo = "마법부여 210", srcEn = "Enchanting 210" },

    { groups = { HAND = true }, skill = 270, spellID = 20012, stats = { agi = 10 },
      ko = "장갑 마법부여 - 상급 민첩성 (+10)", en = "Enchant Gloves - Greater Agility (+10)", srcKo = "마법부여 270", srcEn = "Enchanting 270" },
    { groups = { HAND = true }, skill = 295, spellID = 20013, stats = { str = 10 },
      ko = "장갑 마법부여 - 상급 힘 (+10)", en = "Enchant Gloves - Greater Strength (+10)", srcKo = "마법부여 295", srcEn = "Enchanting 295" },
    { groups = { HAND = true }, skill = 300, spellID = 1213622, stats = { spHoly = 20 },
      ko = "장갑 마법부여 - 신성한 힘 (신성 주문력 +20)", en = "Enchant Gloves - Holy Power (+20)", srcKo = "마법부여 300 (상인 도안)", srcEn = "Enchanting 300" },
    { groups = { HAND = true }, skill = 300, spellID = 1213626, stats = { spArcane = 20 },
      ko = "장갑 마법부여 - 신비의 마법 강화 (비전 주문력 +20)", en = "Enchant Gloves - Arcane Power (+20)", srcKo = "마법부여 300 (상인 도안)", srcEn = "Enchanting 300" },
    { groups = { HAND = true }, skill = 250, spellID = 13948, stats = { hastePct = 1 },
      ko = "장갑 마법부여 - 최하급 가속 (가속 +1%)", en = "Enchant Gloves - Minor Haste (+1% Haste)", srcKo = "마법부여 250", srcEn = "Enchanting 250" },
    { groups = { HAND = true }, skill = 210, spellID = 13815, stats = { agi = 7 },
      ko = "장갑 마법부여 - 민첩성 (+7)", en = "Enchant Gloves - Agility (+7)", srcKo = "마법부여 210", srcEn = "Enchanting 210" },
    { groups = { HAND = true }, skill = 225, spellID = 13887, stats = { str = 7 },
      ko = "장갑 마법부여 - 힘 (+7)", en = "Enchant Gloves - Strength (+7)", srcKo = "마법부여 225", srcEn = "Enchanting 225" },

    { groups = { FEET = true }, skill = 295, spellID = 20023, stats = { agi = 7 },
      ko = "장화 마법부여 - 상급 민첩성 (+7)", en = "Enchant Boots - Greater Agility (+7)", srcKo = "마법부여 295", srcEn = "Enchanting 295" },
    { groups = { FEET = true }, skill = 260, spellID = 20020, stats = { sta = 7 },
      ko = "장화 마법부여 - 상급 체력 (+7)", en = "Enchant Boots - Greater Stamina (+7)", srcKo = "마법부여 260", srcEn = "Enchanting 260" },
    { groups = { FEET = true }, skill = 275, spellID = 20024, stats = { spi = 5 },
      ko = "장화 마법부여 - 정신력 (+5)", en = "Enchant Boots - Spirit (+5)", srcKo = "마법부여 275", srcEn = "Enchanting 275" },
    { groups = { FEET = true }, skill = 225, spellID = 13890, stats = { sta = 2 },
      ko = "장화 마법부여 - 최하급 속도 (이동 속도 증가)", en = "Enchant Boots - Minor Speed", srcKo = "마법부여 225", srcEn = "Enchanting 225" },
    { groups = { FEET = true }, skill = 235, spellID = 13935, stats = { agi = 5 },
      ko = "장화 마법부여 - 민첩성 (+5)", en = "Enchant Boots - Agility (+5)", srcKo = "마법부여 235", srcEn = "Enchanting 235" },

    { groups = { CHEST = true, HAND = true, LEGS = true, FEET = true }, req = 40, spellID = 19058, itemID = 15564, stats = { sta = 5, armor = 40 },
      ko = "튼튼한 방어구 키트 (체력 +5, 방어도 +40)", en = "Rugged Armor Kit (+5 Sta, +40 Armor)", srcKo = "가죽세공 225", srcEn = "Leatherworking 225" },
    { groups = { CHEST = true, HAND = true, LEGS = true, FEET = true }, req = 30, spellID = 10487, itemID = 8173, stats = { sta = 4, armor = 32 },
      ko = "두꺼운 방어구 키트 (체력 +4, 방어도 +32)", en = "Thick Armor Kit (+4 Sta, +32 Armor)", srcKo = "가죽세공 175", srcEn = "Leatherworking 175" },
    { groups = { CHEST = true, HAND = true, LEGS = true, FEET = true }, req = 20, spellID = 3780, itemID = 4265, stats = { sta = 3, armor = 24 },
      ko = "고급 방어구 키트 (체력 +3, 방어도 +24)", en = "Heavy Armor Kit (+3 Sta, +24 Armor)", srcKo = "가죽세공 125", srcEn = "Leatherworking 125" },

    { groups = { MAIN1H = true, MAIN2H = true }, skill = 300, spellID = 20034, stats = { str = 28, ap = 10 },
      ko = "무기 마법부여 - 성전사 (발동 힘 +100 / 치유)", en = "Enchant Weapon - Crusader", srcKo = "마법부여 300", srcEn = "Enchanting 300" },
    { groups = { MAIN2H = true }, skill = 300, spellID = 1219580, stats = { sp = 65, heal = 65 },
      ko = "양손 무기 마법부여 - 주문 작렬 (주문력 +65)", en = "Enchant 2H Weapon - Spellblasting (+65)", srcKo = "마법부여 300 (상인 도안)", srcEn = "Enchanting 300" },
    { groups = { MAIN2H = true }, skill = 300, spellID = 1248636, stats = { heal = 100, sp = 34 },
      ko = "양손 무기 마법부여 - 강력한 치유 (치유 +100 / 주문력 +34)", en = "Enchant 2H Weapon - Mighty Healing (+100)", srcKo = "마법부여 300 (상인 도안)", srcEn = "Enchanting 300" },
    { groups = { MAIN2H = true }, skill = 290, spellID = 27837, stats = { agi = 25 },
      ko = "양손 무기 마법부여 - 민첩성 (+25)", en = "Enchant 2H Weapon - Agility (+25)", srcKo = "마법부여 290 (나무구렁)", srcEn = "Enchanting 290 (Timbermaw)" },
    { groups = { MAIN2H = true }, skill = 295, spellID = 20030, stats = { wpndmg = 9 },
      ko = "양손 무기 마법부여 - 최상급 충격 (무기 공격력 +9)", en = "Enchant 2H Weapon - Superior Impact (+9)", srcKo = "마법부여 295", srcEn = "Enchanting 295" },
    { groups = { MAIN2H = true }, req = 23, spellID = 7222, itemID = 6043, stats = { meleeSpeedPct = 3 },
      ko = "무기 평형추 (근접 공격 속도 +3%)", en = "Weapon Counterweight (+3% Attack Speed)", srcKo = "대장기술 140", srcEn = "Blacksmithing 140" },
    { groups = { MAIN1H = true }, skill = 290, spellID = 23800, stats = { agi = 15 },
      ko = "무기 마법부여 - 민첩성 (+15)", en = "Enchant Weapon - Agility (+15)", srcKo = "마법부여 290 (나무구렁)", srcEn = "Enchanting 290 (Timbermaw)" },
    { groups = { MAIN1H = true }, skill = 290, spellID = 23799, stats = { str = 15 },
      ko = "무기 마법부여 - 힘 (+15)", en = "Enchant Weapon - Strength (+15)", srcKo = "마법부여 290 (토륨 대장조합)", srcEn = "Enchanting 290 (Thorium)" },
    { groups = { MAIN1H = true }, skill = 300, spellID = 20031, stats = { wpndmg = 5 },
      ko = "무기 마법부여 - 최상급 공격력 (무기 공격력 +5)", en = "Enchant Weapon - Superior Striking (+5)", srcKo = "마법부여 300", srcEn = "Enchanting 300" },
    { groups = { MAIN1H = true, MAIN2H = true }, skill = 300, spellID = 23804, stats = { int = 22 },
      ko = "무기 마법부여 - 뛰어난 지능 (+22)", en = "Enchant Weapon - Mighty Intellect (+22)", srcKo = "마법부여 300 (토륨 대장조합)", srcEn = "Enchanting 300" },
    { groups = { MAIN1H = true, MAIN2H = true }, skill = 300, spellID = 23803, stats = { spi = 22 },
      ko = "무기 마법부여 - 강한 정신력 (+22)", en = "Enchant Weapon - Mighty Spirit (+22)", srcKo = "마법부여 300 (토륨 대장조합)", srcEn = "Enchanting 300" },
    { groups = { MAIN1H = true, MAIN2H = true }, skill = 265, spellID = 13898, stats = { ap = 22 },
      ko = "무기 마법부여 - 불타는 무기 (화염 추가 피해)", en = "Enchant Weapon - Fiery Weapon", srcKo = "마법부여 265", srcEn = "Enchanting 265" },

    { groups = { OFF = true }, hand = "SHIELD", skill = 300, spellID = 1219581, stats = { sta = 12 },
      ko = "방패 마법부여 - 탁월한 체력 (+12)", en = "Enchant Shield - Excellent Stamina (+12)", srcKo = "마법부여 300 (퀘스트 도안)", srcEn = "Enchanting 300" },
    { groups = { OFF = true }, hand = "SHIELD", skill = 300, spellID = 1220623, stats = { critPct = 1 },
      ko = "방패 마법부여 - 치명타 및 극대화 (+1%)", en = "Enchant Shield - Critical Strike (+1%)", srcKo = "마법부여 300 (퀘스트 도안)", srcEn = "Enchanting 300" },
    { groups = { OFF = true }, hand = "SHIELD", skill = 265, spellID = 20017, stats = { sta = 9 },
      ko = "방패 마법부여 - 상급 체력 (+9)", en = "Enchant Shield - Greater Stamina (+9)", srcKo = "마법부여 265", srcEn = "Enchanting 265" },
    { groups = { OFF = true }, hand = "SHIELD", skill = 280, spellID = 20016, stats = { spi = 9 },
      ko = "방패 마법부여 - 최상급 정신력 (+9)", en = "Enchant Shield - Superior Spirit (+9)", srcKo = "마법부여 280", srcEn = "Enchanting 280" },
    { groups = { OFF = true }, hand = "SHIELD", skill = 195, spellID = 13689, stats = { blockPct = 2 },
      ko = "방패 마법부여 - 하급 방어 (방패 막기 +2%)", en = "Enchant Shield - Lesser Block (+2%)", srcKo = "마법부여 195", srcEn = "Enchanting 195" },
    { groups = { OFF = true }, hand = "SHIELD", req = 45, spellID = 16651, itemID = 12645, stats = { blockValue = 12, ap = 8 },
      ko = "토륨 방패 쐐기 (막기 시 20~30 피해)", en = "Thorium Shield Spike (20-30 Dmg)", srcKo = "대장기술 250", srcEn = "Blacksmithing 250" },
    { groups = { OFF = true }, hand = "HOLDABLE", skill = 300, spellID = 1219577, stats = { int = 9 },
      ko = "보조장비 마법부여 - 최상급 지능 (+9)", en = "Enchant Off-Hand - Superior Intellect (+9)", srcKo = "마법부여 300 (퀘스트 도안)", srcEn = "Enchanting 300" },
    { groups = { OFF = true }, hand = "HOLDABLE", skill = 300, spellID = 1219578, stats = { spi = 12 },
      ko = "보조장비 마법부여 - 탁월한 정신력 (+12)", en = "Enchant Off-Hand - Excellent Spirit (+12)", srcKo = "마법부여 300 (퀘스트 도안)", srcEn = "Enchanting 300" },
    { groups = { OFF = true }, hand = "HOLDABLE", skill = 300, spellID = 1219579, stats = { int = 6, spi = 5 },
      ko = "보조장비 마법부여 - 지혜 (지능 +6, 정신력 +5)", en = "Enchant Off-Hand - Wisdom (+6 Int, +5 Spi)", srcKo = "마법부여 300 (상인 도안)", srcEn = "Enchanting 300" },
    { groups = { OFF = true }, hand = "WEAPON", skill = 290, spellID = 23800, stats = { agi = 15 },
      ko = "보조 무기 마법부여 - 민첩성 (+15)", en = "Enchant Off-Hand Weapon - Agility (+15)", srcKo = "마법부여 290", srcEn = "Enchanting 290" },
    { groups = { OFF = true }, hand = "WEAPON", skill = 300, spellID = 20034, stats = { str = 18, ap = 6 },
      ko = "보조 무기 마법부여 - 성전사", en = "Enchant Off-Hand Weapon - Crusader", srcKo = "마법부여 300", srcEn = "Enchanting 300" },

    { groups = { RANGED = true }, hand = "SCOPED", req = 40, spellID = 12620, itemID = 10548, stats = { wpndmg = 7 },
      ko = "저격용 조준경 (원거리 공격력 +7)", en = "Sniper Scope (+7 Ranged Damage)", srcKo = "기계공학 240", srcEn = "Engineering 240" },
    { groups = { RANGED = true }, hand = "SCOPED", req = 30, spellID = 12597, itemID = 10546, stats = { wpndmg = 5 },
      ko = "초정밀 조준경 (원거리 공격력 +5)", en = "Deadly Scope (+5 Ranged Damage)", srcKo = "기계공학 210", srcEn = "Engineering 210" },
    { groups = { RANGED = true }, hand = "SCOPED", req = 20, spellID = 3979, itemID = 4407, stats = { wpndmg = 3 },
      ko = "정밀한 조준경 (원거리 공격력 +3)", en = "Accurate Scope (+3 Ranged Damage)", srcKo = "기계공학 180", srcEn = "Engineering 180" },
}

local function handKindOf(groupKey, rec, class)
    local loc = rec and rec.equipLoc
    if groupKey == "OFF" then
        if loc == "INVTYPE_SHIELD" then return "SHIELD" end
        if loc == "INVTYPE_HOLDABLE" then return "HOLDABLE" end
        if loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONOFFHAND" then return "WEAPON" end
        local rule = ns.Rules and ns.Rules.classes[class]
        if rule and rule.shield then return "SHIELD" end
        if rule and rule.dualWield then return "WEAPON" end
        return "HOLDABLE"
    elseif groupKey == "RANGED" then
        if loc == "INVTYPE_RELIC" or loc == "INVTYPE_RANGEDRIGHT" or loc == "INVTYPE_THROWN" then
            if rec and (rec.subID == 19 or loc == "INVTYPE_RELIC" or loc == "INVTYPE_THROWN") then return "NONE" end
        end
        if class == "HUNTER" or class == "WARRIOR" or class == "ROGUE" then return "SCOPED" end
        return "NONE"
    end
    return nil
end

local function scoreEnchant(entry, profile, groupKey, rec)
    local w = profile.weights or {}
    local values = profile.spec and profile.spec.values or {}
    local scale = profile.scale or 1
    local score = 0
    for stat, val in pairs(entry.stats or {}) do
        if stat == "wpndmg" then
            if not values.feral then
                local speed = (rec and tonumber(rec.speed) and rec.speed > 0.5) and rec.speed
                    or (groupKey == "MAIN2H" and 3.3 or (groupKey == "RANGED" and 2.8 or 2.4))
                local dpsW = groupKey == "RANGED" and (profile.dps.ranged or 0)
                    or (groupKey == "OFF" and (profile.dps.off or 0) or (profile.dps.main or 0))
                score = score + (val / speed) * dpsW
            end
        elseif stat == "hastePct" then
            score = score + val * ((values.haste or 0) * scale)
        elseif stat == "attackSpeedPct" or stat == "meleeSpeedPct" then
            -- speeds up weapon swings (and shots) only: worth nothing to casters, whose haste value is for casting
            if profile.kind == "phys" and not (stat == "meleeSpeedPct" and values.ranged) then
                score = score + val * ((values.haste or 0) * scale)
            end
        elseif stat == "critPct" then
            score = score + val * ((values.crit or 0) * scale)
        elseif stat == "hitPct" then
            local hw = values.hit or values.spellHit or 0
            score = score + val * (hw * scale)
        elseif stat == "dodgePct" then
            score = score + val * (values.dodge or 0)
        elseif stat == "blockPct" then
            score = score + val * (values.block or 0)
        elseif stat == "defSkill" then
            score = score + val * (values.def or 0)
        elseif stat == "heal" then
            if profile.kind == "heal" then
                score = score + val * (w.heal or 0)
            end
        elseif stat == "sp" then
            if profile.kind ~= "heal" then
                score = score + val * (w.sp or 0)
            end
        else
            score = score + val * (w[stat] or 0)
        end
    end
    return score
end

function Recommend.EnchantsFor(class, specIndex, groupKey, rec, level)
    if not (class and specIndex and groupKey and ns.Score) then return {} end
    level = Core.Num(level) or ns.player.level or 60
    local profile = ns.Score.Profile(class, specIndex, level)
    if not profile then return {} end
    local handKind = handKindOf(groupKey, rec, class)
    if handKind == "NONE" then return {} end

    local list = {}
    for i = 1, #ENCHANTS do
        local e = ENCHANTS[i]
        if e.groups[groupKey] and (not e.hand or e.hand == handKind) then
            local minLv = e.req or (e.skill and ceil(e.skill / 5)) or 1
            if minLv <= level then
                local pts = scoreEnchant(e, profile, groupKey, rec)
                if pts >= 0.3 or e.keep then
                    list[#list + 1] = {
                        keep = e.keep,
                        name = ns.T(e.ko, e.en),
                        source = ns.T(e.srcKo, e.srcEn),
                        spellID = e.spellID,
                        itemID = e.itemID,
                        score = pts,
                        minLv = minLv,
                    }
                end
            end
        end
    end
    sort(list, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.minLv > b.minLv
    end)
    local out = {}
    for i = 1, #list do
        if i <= 3 or list[i].keep then out[#out + 1] = list[i] end
    end
    return out
end

function Recommend.TopUpgrades(maxCount, specIndex)
    maxCount = tonumber(maxCount) or 3
    if not (ns.Ranking and ns.Score and ns.Rules) or ns.viewClass then return {} end
    local spec = specIndex or ns.Score.Active()
    local slots = ns.Ranking.Slots(spec)
    local out = {}
    for i = 1, #slots do
        local s = slots[i]
        if s.complete and type(s.best) == "table" and type(s.gain) == "number" and s.gain > 0 then
            local grp = ns.Rules.Group(s.group)
            local b = s.best
            out[#out + 1] = {
                groupKey = s.group,
                groupName = grp and ns.T(grp.ko, grp.en) or s.group,
                id = b.id,
                link = b.link,
                name = b.name,
                gain = s.gain,
                owned = b.owned == true,
                source = ns.Sources and ns.Sources.Text and ns.Sources.Text.Compact(b.source, b.id) or "",
            }
            if #out >= maxCount then break end
        end
    end
    return out
end

local function isSlotBound(bag, slot)
    if C_Container and type(C_Container.GetContainerItemInfo) == "function" then
        local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        if ok and type(info) == "table" and info.isBound ~= nil then
            return info.isBound == true
        end
    end
    if C_Item and type(C_Item.IsBound) == "function" and ItemLocation and type(ItemLocation.CreateFromBagAndSlot) == "function" then
        local okL, loc = pcall(ItemLocation.CreateFromBagAndSlot, bag, slot)
        if okL and loc then
            local okB, bound = pcall(C_Item.IsBound, loc)
            if okB and bound ~= nil then return bound == true end
        end
    end
    return false
end

local function freeNormalBagSlots()
    if not (C_Container and type(C_Container.GetContainerNumFreeSlots) == "function") then return 99 end
    local free = 0
    local last = tonumber(rawget(_G, "NUM_BAG_SLOTS")) or 4
    for bag = 0, last do
        local ok, n, family = pcall(C_Container.GetContainerNumFreeSlots, bag)
        if ok and (tonumber(family) or 0) == 0 then
            free = free + (tonumber(n) or 0)
        end
    end
    return free
end

local function scanBagCandidates()
    local boundList, boeList, seen = {}, {}, {}
    if not (C_Container and ns.Sources) then return boundList, boeList end
    local last = tonumber(rawget(_G, "NUM_BAG_SLOTS")) or 4
    for bag = 0, last do
        local okS, size = pcall(C_Container.GetContainerNumSlots, bag)
        size = okS and Core.Num(size) or 0
        for slot = 1, size do
            local okL, link = pcall(C_Container.GetContainerItemLink, bag, slot)
            link = okL and Core.Str(link) or nil
            local id = link and tonumber(match(link, "item:(%d+)")) or nil
            if id and ns.Sources.IsGear(id) then
                local bound = isSlotBound(bag, slot)
                local key = tostring(bag) .. ":" .. tostring(slot)
                local entry = { key = key, bag = bag, slot = slot, id = id, link = link, bound = bound }
                if bound then
                    boundList[#boundList + 1] = entry
                elseif not seen[id] then
                    seen[id] = true
                    boeList[#boeList + 1] = entry
                end
            end
        end
    end
    return boundList, boeList
end

function Recommend.PreviewBagUpgrades(specIndex)
    if not (ns.Compare and ns.Outfit and ns.Score and ns.Rules) or ns.viewClass then
        return 0, 0, {}
    end
    local spec = specIndex or ns.Score.Active()
    local worn = ns.Outfit.Worn()
    if next(worn.loading) then return 0, 0, {} end
    local boundList, boeList = scanBagCandidates()
    local items = {}
    for slot, rec in pairs(worn.items) do items[slot] = rec end
    local current = worn
    local swaps, totalGain = {}, 0
    local used = {}
    local isTank = false
    local ruleSpec = ns.Rules.Spec(ns.player.class, spec)
    if ruleSpec and ruleSpec.role == "tank" then isTank = true end

    for _ = 1, 16 do
        local best, bestRec, bestEntry
        for i = 1, #boundList do
            local entry = boundList[i]
            if not used[entry.key] and not (isTank and ns.Rules.notTankItems and ns.Rules.notTankItems[entry.id]) then
                local result = ns.Compare.Item(entry.link, { spec = spec, outfit = current, priority = 3 })
                if result and not result.unscored and result.ready and result.best and not result.best.blocked then
                    local opt = result.best
                    local need = #opt.old == 0 and 0 or (opt.prior * ns.Rules.margin.pct + ns.Rules.margin.abs)
                    if opt.delta > need and (not best or opt.delta > best.delta) then
                        best, bestRec, bestEntry = opt, result.item, entry
                    end
                end
            end
        end
        if not best then break end
        local places = ns.Outfit.Placements(current, bestRec, ns.player.class, ns.player.level)
        local place
        for i = 1, #places do
            if places[i].key == best.key then place = places[i] break end
        end
        if not place then break end
        local targetSlot
        for slot in pairs(place.put) do
            if not targetSlot or slot < targetSlot then targetSlot = slot end
        end
        if not targetSlot then break end

        if bestRec.equipLoc == "INVTYPE_2HWEAPON" and items[16] and items[17] and freeNormalBagSlots() < 1 then
            used[bestEntry.key] = true
        else
            used[bestEntry.key] = true
            for slot, rec in pairs(place.put) do items[slot] = rec end
            for i = 1, place.clear and #place.clear or 0 do items[place.clear[i]] = nil end
            current = ns.Outfit.Make(items)
            totalGain = totalGain + best.delta
            swaps[#swaps + 1] = {
                bag = bestEntry.bag,
                slot = bestEntry.slot,
                invSlot = targetSlot,
                id = bestEntry.id,
                link = bestEntry.link,
                label = best.label,
                delta = best.delta,
            }
        end
    end

    local boeUpgrades = {}
    for i = 1, #boeList do
        local entry = boeList[i]
        local result = ns.Compare.Item(entry.link, { spec = spec, outfit = current, priority = 3 })
        if result and not result.unscored and result.ready and result.best and not result.best.blocked then
            local opt = result.best
            local need = #opt.old == 0 and 0 or (opt.prior * ns.Rules.margin.pct + ns.Rules.margin.abs)
            if opt.delta > need then
                boeUpgrades[#boeUpgrades + 1] = entry.link
            end
        end
    end
    return #swaps, totalGain, swaps, boeUpgrades
end

function Recommend.EquipBest()
    if Core.InCombat() then
        say(ns.T("전투 중에는 장비를 교체할 수 없습니다.", "Cannot equip gear in combat."), 1, 0.35, 0.35)
        return false
    end
    if ns.viewClass then
        say(ns.T("'내 캐릭터' 보기 상태에서 사용해 주세요.", "Switch back to 'My character' first."), 1, 0.82, 0.2)
        return false
    end
    if Core.Busy(EQUIP_JOB) then
        return false
    end

    Core.Job(EQUIP_JOB, function(job)

        local waits = 0
        while next(ns.Outfit.Worn().loading) and waits < 12 do
            waits = waits + 1
            job:Pause(0.2)
        end
        local count, totalGain, swaps, boeSkipped = Recommend.PreviewBagUpgrades()
        if count == 0 then
            if #boeSkipped > 0 then
                say(ns.F("귀속된 교체 장비가 없습니다. (거래 가능 착귀 제외: %s)",
                    "No soulbound upgrades in bags. (Skipped BoE: %s)", table.concat(boeSkipped, ", ")), 1, 0.82, 0.2)
            else
                say(ns.T("현재 가방에 지금 장비보다 더 좋은 귀속 장비가 없습니다.",
                    "You are already wearing your best soulbound gear."), 0.45, 0.92, 0.55)
            end
            return
        end

        local equippedCount, gained = 0, 0
        for i = 1, #swaps do
            if Core.InCombat() then break end
            local s = swaps[i]

            local foundBag, foundSlot
            local curLink = C_Container and C_Container.GetContainerItemLink(s.bag, s.slot)
            if curLink and tonumber(match(curLink, "item:(%d+)")) == s.id and isSlotBound(s.bag, s.slot) then
                foundBag, foundSlot = s.bag, s.slot
            else
                local last = tonumber(rawget(_G, "NUM_BAG_SLOTS")) or 4
                local getSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
                local getLink = (C_Container and C_Container.GetContainerItemLink) or GetContainerItemLink
                for b = 0, last do
                    local sz = (type(getSlots) == "function" and getSlots(b)) or 0
                    for sl = 1, sz do
                        local lk = type(getLink) == "function" and getLink(b, sl) or nil
                        if lk and tonumber(match(lk, "item:(%d+)")) == s.id and isSlotBound(b, sl) then
                            foundBag, foundSlot = b, sl
                            break
                        end
                    end
                    if foundBag then break end
                end
            end

            if foundBag and foundSlot then
                if ClearCursor then ClearCursor() end
                pcall(C_Container.PickupContainerItem, foundBag, foundSlot)
                if CursorHasItem and CursorHasItem() then
                    pcall(EquipCursorItem, s.invSlot)
                    if StaticPopup_Visible and (StaticPopup_Visible("EQUIP_BIND") or StaticPopup_Visible("EQUIP_BIND_TRADEABLE")) then
                        if StaticPopup_Hide then
                            StaticPopup_Hide("EQUIP_BIND")
                            StaticPopup_Hide("EQUIP_BIND_TRADEABLE")
                        end
                        if ClearCursor then ClearCursor() end
                    else
                        if ClearCursor then ClearCursor() end
                        equippedCount = equippedCount + 1
                        gained = gained + (s.delta or 0)
                        say(format("%s: %s  (%+.1f)", tostring(s.label or ""), tostring(s.link or s.id), s.delta or 0))
                    end
                end
                job:Pause(0.22)
            end
        end

        if equippedCount > 0 then
            say(ns.F("추천 장비 %d개 착용 완료 (점수 %+.1f)", "Equipped %d upgrade(s) (Score %+.1f)", equippedCount, gained),
                0.35, 0.95, 0.45)
        end
        if #boeSkipped > 0 then
            say(ns.F("거래 가능(착귀) 아이템 제외: %s", "Left out tradeable (BoE): %s", table.concat(boeSkipped, ", ")),
                1, 0.82, 0.2)
        end
    end)
    return true
end

local SLOT_TO_GROUP = {
    [1] = "HEAD",
    [3] = "SHOULDER",
    [5] = "CHEST",
    [7] = "LEGS",
    [8] = "FEET",
    [9] = "WRIST",
    [10] = "HAND",
    [15] = "CLOAK",
    [16] = "MAIN1H",
    [17] = "OFF",
    [18] = "RANGED",
}

local function enchantsOf(slotID, specIndex, class)
    slotID = Core.Num(slotID)
    local groupKey = slotID and SLOT_TO_GROUP[slotID] or nil
    if not groupKey then return nil end
    if not class and type(UnitClass) == "function" then
        local ok, _, cf = pcall(UnitClass, "player")
        if ok and type(cf) == "string" then class = cf end
    end
    if not class then return nil end
    local spec = Core.Num(specIndex) or (ns.Score and ns.Score.Active and ns.Score.Active()) or 1
    local level = (ns.player and Core.Num(ns.player.level)) or 60
    local rec
    if ns.Outfit and type(ns.Outfit.Worn) == "function" then
        local ok, worn = pcall(ns.Outfit.Worn)
        if ok and type(worn) == "table" and type(worn.items) == "table" then
            rec = worn.items[slotID]
        end
    end
    if slotID == 16 then
        if rec and rec.equipLoc == "INVTYPE_2HWEAPON" then
            groupKey = "MAIN2H"
        elseif not rec and ns.Rules and ns.Rules.classes and ns.Rules.classes[class] then
            local rule = ns.Rules.classes[class]
            if not rule.shield and not rule.dualWield then groupKey = "MAIN2H" end
        end
    end
    return Recommend.EnchantsFor(class, spec, groupKey, rec, level), class, spec, level
end

function Recommend.ForSlot(slotID, specIndex)
    local list = enchantsOf(slotID, specIndex, ns.viewClass or (ns.player and ns.player.class))
    local top = type(list) == "table" and list[1] or nil
    -- an enchant worth no points is listed, but an empty slot is not missing it
    if not top or top.score <= 0 then return nil end
    return { name = top.name, spellID = top.spellID, itemID = top.itemID }
end

-- For my own character: true or false, nil when it cannot be told.
function Recommend.SlotHasGain(slotID)
    local list, class, spec, level = enchantsOf(slotID, nil, ns.player and ns.player.class)
    if type(list) ~= "table" or not (ns.Score and ns.Score.Profile(class, spec, level)) then return nil end
    return list[1] ~= nil and list[1].score > 0
end

function ns.SlotHasEnchantGain(slotID)
    return Recommend.SlotHasGain(slotID)
end

function ns.GetRecommendedEnchant(slotID)
    return Recommend.ForSlot(slotID)
end

function ns:GetTopUpgradeRecommendations(maxCount, specIndex)
    return Recommend.TopUpgrades(maxCount, specIndex)
end

function ns:EquipBagUpgrades()
    return Recommend.EquipBest()
end
