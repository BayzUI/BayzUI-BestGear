local ADDON, ns = ...

local type, pairs, ipairs, tonumber = type, pairs, ipairs, tonumber
local max, min = math.max, math.min

local Effects = {}
ns.Effects = Effects

local ICONIC = {
    [11815] = { phys = { ap = 44 }, tank = { ap = 36 }, scale = "dps" },
    [13965] = { phys = { physCrit = 28 }, tank = { physCrit = 28 } },
    [13968] = { caster = { spellCrit = 28 }, heal = { spellCrit = 28 } },
    [12930] = { caster = { sp = 29 }, heal = { heal = 29 } },
    [19379] = { caster = { sp = 44, spellHit = 20 } },
    [19406] = { phys = { ap = 56, hit = 20 }, tank = { ap = 56, hit = 20, dodge = 12 } },
    [20130] = { phys = { ap = 42 }, tank = { ap = 30, sta = 18 } },
    [21180] = { phys = { ap = 47 }, tank = { ap = 38 } },
    [23570] = { phys = { ap = 58 }, tank = { ap = 42 } },
    [23041] = { phys = { ap = 107 }, tank = { ap = 92 } },
    [22954] = { phys = { physCrit = 14, hit = 10, haste = 34 }, tank = { physCrit = 14, hit = 10, haste = 26 } },
    [19950] = { caster = { sp = 34 }, heal = { heal = 64 } },
    [19339] = { caster = { haste = 48 } },
    [19395] = { heal = { mp5 = 24 } },
    [19288] = { heal = { mp5 = 20 }, caster = { mp5 = 12 } },
    [19289] = { phys = { ap = 26 }, tank = { ap = 22 }, scale = "dps" },
    [19949] = { phys = { ap = 24, haste = 20 }, tank = { ap = 20 } },
    [19431] = { tank = { def = 13, block = 25, blockValue = 24 } },
    [19341] = { tank = { sta = 48 } },
    [13966] = { tank = { armor = 180, dodge = 12 } },
    [11810] = { tank = { def = 7, armor = 140, sta = 14 } },
    [17774] = { tank = { armor = 150, sta = 10 } },
    [18470] = { tank = { armor = 160 } },
    [8345]  = { spec = { DRUID_CAT = { ap = 160 } } },
    [871]   = { phys = { ap = 38 }, off = { ap = 18 }, scale = "dps" },
    [11684] = { phys = { ap = 78 }, off = { ap = 32 }, scale = "dps" },
    [19170] = { phys = { ap = 36 }, scale = "dps" },
    [17182] = { phys = { ap = 46 }, scale = "dps" },
    [19019] = { tank = { ap = 95, armor = 120 }, phys = { ap = 75 }, scale = "dps" },
    [19901] = { phys = { ap = 34 }, tank = { ap = 28 } },
    [22321] = { phys = { ap = 30 }, caster = { sp = 18 }, heal = { heal = 24 } },
    [18371] = { heal = { mp5 = 11 } },
    [11819] = { heal = { mp5 = 10 } },
    [18469] = { heal = { mp5 = 16 } },
    [19344] = { caster = { sp = 22, mp5 = 8 } },
    [23046] = { caster = { sp = 42 } },
    [23047] = { heal = { heal = 88 } },
}

local function levelFactor(scaleKind, level)
    level = tonumber(level) or 60
    if level >= 60 or not scaleKind then return 1 end
    if scaleKind == "dps" then
        return max(0.25, min(1.0, (level / 60) * (level / 60) * 0.75 + 0.25))
    end
    return max(0.35, min(1.0, level / 60))
end

local USE_STAT_PATTERNS = {
    { "전투력이?%s*(%d+)", "ap" },
    { "주문력이?%s*(%d+)", "sp" },
    { "피해와 치유량이?%s*최대%s*(%d+)", "sp" },
    { "치유 주문.*효력이?%s*최대%s*(%d+)", "heal" },
    { "치유량이?%s*최대?%s*(%d+)", "heal" },
    { "힘이?%s*(%d+)", "str" },
    { "민첩성이?%s*(%d+)", "agi" },
    { "체력이?%s*(%d+)", "sta" },
    { "지능이?%s*(%d+)", "int" },
    { "방어도가?%s*(%d+)", "armor" },
    { "공격 속도가?%s*(%d+)%%", "haste", 10 },
    { "시전 속도가?%s*(%d+)%%", "spellHaste", 10 },
    { "[Ii]ncreases attack power by (%d+)", "ap" },
    { "[Ii]ncreases damage and healing done by magical spells and effects by up to (%d+)", "sp" },
    { "[Ii]ncreases spell power by (%d+)", "sp" },
    { "[Ii]ncreases healing done by spells and effects by up to (%d+)", "heal" },
    { "[Ii]ncreases [Ss]trength by (%d+)", "str" },
    { "[Ii]ncreases [Aa]gility by (%d+)", "agi" },
    { "[Ii]ncreases [Ss]tamina by (%d+)", "sta" },
    { "[Ii]ncreases [Ii]ntellect by (%d+)", "int" },
    { "[Ii]ncreases armor by (%d+)", "armor" },
    { "[Ii]ncreases attack speed by (%d+)%%", "haste", 10 },
    { "[Ii]ncreases spell casting speed by (%d+)%%", "spellHaste", 10 },
}

local parsedUseCache = {}

local function parseOnUseLines(rec)
    local id = rec and rec.id
    if id and parsedUseCache[id] ~= nil then
        return parsedUseCache[id] or nil
    end
    local lines = rec and rec.effects
    if type(lines) ~= "table" or #lines == 0 then
        if id then parsedUseCache[id] = false end
        return nil
    end
    local out
    for i = 1, #lines do
        local line = lines[i]
        if type(line) == "string" and (line:find("사용 효과", 1, true) or line:find("Use:", 1, true)) then
            local dur = tonumber(line:match("(%d+)초%s*동안")) or tonumber(line:match("for%s+(%d+)%s*sec"))
            if dur and dur > 0 and dur <= 120 then
                local cdSec = tonumber(line:match("재사용 대기시간%s*(%d+)초")) or tonumber(line:match("(%d+)%s*[Ss]ec%s*[Cc]ooldown"))
                local cdMin = tonumber(line:match("재사용 대기시간%s*(%d+)분")) or tonumber(line:match("(%d+)%s*[Mm]in%s*[Cc]ooldown"))
                local cd = cdSec or (cdMin and cdMin * 60) or 120
                if cd < dur then cd = dur end
                local duty = min(0.5, (dur / cd) * 1.15)
                for p = 1, #USE_STAT_PATTERNS do
                    local pat = USE_STAT_PATTERNS[p]
                    local val = tonumber(line:match(pat[1]))
                    if val and val > 0 then
                        out = out or {}
                        local mult = pat[3] or 1
                        out[pat[2]] = (out[pat[2]] or 0) + val * mult * duty
                        break
                    end
                end
            end
        end
    end
    if id then parsedUseCache[id] = out or false end
    return out
end

function Effects.StatsFor(rec, slot, profile)
    if type(rec) ~= "table" or type(profile) ~= "table" then return nil end
    local entry = ICONIC[rec.id]
    if entry then
        local bucket
        local offMult = 1
        local isOff = slot == 17
        if entry.spec and entry.spec[profile.key] then
            bucket = entry.spec[profile.key]
        elseif isOff and type(entry.off) == "table" and (profile.kind == "phys" or profile.role == "tank") then
            bucket = entry.off
        else
            if profile.role == "tank" and entry.tank then
                bucket = entry.tank
            elseif profile.kind == "heal" and entry.heal then
                bucket = entry.heal
            elseif profile.kind == "caster" and entry.caster then
                bucket = entry.caster
            elseif profile.kind == "phys" and entry.phys then
                bucket = entry.phys
            end
            if isOff then
                if type(entry.off) == "number" then
                    offMult = entry.off
                elseif entry.off == nil and rec.classID == 2 and entry.scale == "dps" then
                    offMult = 0.5
                end
            end
        end
        if bucket then
            local factor = levelFactor(entry.scale, profile.level) * offMult
            if factor == 1 then return bucket end
            local scaled = {}
            for k, v in pairs(bucket) do scaled[k] = v * factor end
            return scaled
        end
    end
    return parseOnUseLines(rec)
end
