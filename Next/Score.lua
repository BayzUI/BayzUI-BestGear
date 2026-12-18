local ADDON, ns = ...

local type, pairs, pcall, tostring = type, pairs, pcall, tostring
local max, min, floor, huge = math.max, math.min, math.floor, math.huge
local sort = table.sort

local Core, Rules = ns.Core, ns.Rules

local Score = {}
ns.Score = Score

Core.Defaults({ reviewProfiles = {}, reviewWishes = {} })

local function model(name) return Rules.model[name] end

local SCHOOL_KEYS = { arcane = "spArcane", fire = "spFire", frost = "spFrost", nature = "spNature",
    shadow = "spShadow", holy = "spHoly" }
local CAPPED = { hit = true, spellHit = true, expertise = true, def = true }

local function ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e = pcall(fn, ...)
    if not ok then return nil end
    return a, b, c, d, e
end

local facts
local last = {}
local stamp = 0
local profiles

local function bump()
    facts = nil
    stamp = stamp + 1
    if profiles then profiles.wipe() end
end

function Score.Stamp() return stamp end
function Score.Refresh() bump() end

local function fact(f, name, value)
    if Core.Secret(value) then
        f.incomplete = true
        return last[name]
    end
    value = Core.Num(value)
    if value ~= nil then last[name] = value end
    return value
end

local function readFacts()
    local f = { rating = {} }
    local fallback = Rules.model.ratingFallback
    for _, id in pairs(Rules.model.ratings) do
        local points = fallback[id]
        f.rating[id] = (points and points > 0) and (1 / points) or 0
    end

    local full = fact(f, "critAgi", ask(_G.GetCritChanceFromStat, 2, 100))
    local none = fact(f, "critAgi0", ask(_G.GetCritChanceFromStat, 2, 0)) or 0
    if full and full > none then f.critPerAgi = full - none end
    full = fact(f, "critInt", ask(_G.GetSpellCritChanceFromStat, 4, 100))
    none = fact(f, "critInt0", ask(_G.GetSpellCritChanceFromStat, 4, 0)) or 0
    if full and full > none then f.critPerInt = full - none end

    local value = fact(f, "strAP", ask(_G.GetAttackPowerForStat, 1, 100))
    if value and value > 0 then f.strAP = value / 100 end
    value = fact(f, "agiAP", ask(_G.GetAttackPowerForStat, 2, 100))
    if value then f.agiAP = value / 100 end
    value = fact(f, "agiRAP", ask(_G.GetRangedAttackPowerForStat, 2, 100))
    if value and value > 0 then f.agiRAP = value / 100 end

    local base, plus, minus = ask(_G.UnitAttackPower, "player")
    base = fact(f, "ap", base)
    if base then f.ap = base + (fact(f, "apPlus", plus) or 0) + (fact(f, "apMinus", minus) or 0) end
    base, plus, minus = ask(_G.UnitRangedAttackPower, "player")
    base = fact(f, "rap", base)
    if base then f.rap = base + (fact(f, "rapPlus", plus) or 0) + (fact(f, "rapMinus", minus) or 0) end
    local form = ask(_G.GetShapeshiftFormID)
    if Core.Secret(form) then f.incomplete = true else f.form = Core.Num(form) end
    local _, agility = ask(_G.UnitStat, "player", 2)
    f.agility = fact(f, "agility", agility)

    f.healing = fact(f, "healing", ask(_G.GetSpellBonusHealing))
    local schools = model("spellSchools")
    for i = 1, #schools do
        local bonus = fact(f, "spell" .. schools[i], ask(_G.GetSpellBonusDamage, schools[i]))
        if bonus and (f.spell == nil or bonus > f.spell) then f.spell = bonus end
    end

    local hit = ask(_G.GetHitModifier)
    if hit == nil then f.hit = 0 else f.hit = fact(f, "hit", hit) end
    hit = ask(_G.GetSpellHitModifier)
    if hit == nil then f.spellHit = 0 else f.spellHit = fact(f, "spellHit", hit) end

    local _, _, raceID = ask(_G.UnitRace, "player")
    raceID = Core.Num(raceID)
    f.raceID = raceID
    local rHit = raceID and Rules.raceHit and Rules.raceHit[raceID] or nil
    local traitNodes, tRanks = 0, {}
    local CT, T = _G.C_ClassTalents, _G.C_Traits
    if type(CT) == "table" and type(T) == "table" and type(CT.GetActiveConfigID) == "function" then
        local cfg = Core.Num(ask(CT.GetActiveConfigID))
        local info = cfg and ask(T.GetConfigInfo, cfg) or nil
        local treeIDs = type(info) == "table" and info.treeIDs or nil
        for i = 1, treeIDs and #treeIDs or 0 do
            local nodes = ask(T.GetTreeNodes, treeIDs[i])
            for j = 1, nodes and #nodes or 0 do
                local n = ask(T.GetNodeInfo, cfg, nodes[j])
                if type(n) == "table" then
                    traitNodes = traitNodes + 1
                    local rk = Core.Num(n.currentRank or n.ranksPurchased) or 0
                    if rk > 0 then
                        local eid = (type(n.activeEntry) == "table" and n.activeEntry.entryID)
                            or (type(n.entryIDs) == "table" and n.entryIDs[1]) or nil
                        local e = eid and ask(T.GetEntryInfo, cfg, eid) or nil
                        local def = type(e) == "table" and e.definitionID and ask(T.GetDefinitionInfo, e.definitionID) or nil
                        local sid = type(def) == "table" and Core.Num(def.spellID) or nil
                        if sid and ((Rules.hitTalents and Rules.hitTalents[sid])
                            or (Rules.defenseTalents and Rules.defenseTalents[sid])
                            or (Rules.expertiseTalents and Rules.expertiseTalents[sid])
                            or (Rules.penTalents and Rules.penTalents[sid])) then
                            tRanks[sid] = rk
                        end
                    end
                end
            end
        end
    end
    if traitNodes > 0 then
        f.traitRanks = tRanks
        f.racialHitM = rHit and (rHit.m or 0) or 0
        f.racialHitS = rHit and (rHit.s or 0) or 0
        local pM, pS = 0, 0
        local knownFn = _G.IsPlayerSpell or (_G.C_SpellBook and _G.C_SpellBook.IsSpellKnown)
        if type(knownFn) == "function" and Rules.hitPassives then
            for sid, pv in pairs(Rules.hitPassives) do
                if ask(knownFn, sid) == true then
                    pM = pM + (pv.m or 0)
                    pS = pS + (pv.s or 0)
                end
            end
        end
        f.passiveHitM, f.passiveHitS = pM, pS
    end

    local items = ns.Outfit.Worn().items
    f.mainDPS = items[16] and items[16].dps or 0
    f.rangedDPS = items[18] and items[18].dps or 0
    return f
end

local function currentFacts()
    if not facts then facts = readFacts() end
    return facts
end

local function presentPower(spec, level, f)
    local values = spec.values
    if spec.kind == "phys" then
        if f then
            if values.ranged then
                if f.rap then return max(model("physFloor"), f.rap + model("dpsPower") * f.rangedDPS), false end
            elseif f.ap then
                local ap = f.ap

                if values.feral and not (f.form and model("forms")[f.form]) then
                    ap = ap + model("feralFormPerLevel") * (ns.player.level or level) + (f.agility or 0)
                end
                return max(model("physFloor"), ap + model("dpsPower") * f.mainDPS), false
            end
        end
        return max(model("physFloor"), level * level / model("assumedPhysDivisor")), true
    end
    local bonus
    if f then
        if spec.kind == "heal" then bonus = f.healing else bonus = f.spell end
    end
    if bonus then return max(model("spellFloor"), model("spellPerLevel") * level + bonus), false end
    return max(model("spellFloor"), (model("spellPerLevel") + model("assumedSpellPerLevel")) * level), true
end

local function build(spec, level, power, assumed, f, rating)
    local values, kind, class = spec.values, spec.kind, spec.class
    local m, R = Rules.model, Rules.model.ratings
    local topLevel = Rules.caps.level
    local scale = power / (m.reference[kind] or m.reference.phys)
    local isSpell = kind ~= "phys"
    local crit, haste = (values.crit or 0) * scale, (values.haste or 0) * scale
    local apWorth = values.ap or (kind == "phys" and 1 or 0)

    local critPerAgi = f and f.critPerAgi
        or 1 / max(1, (m.agiCrit60[class] or model("agiCritDefault")) * level / topLevel)
    local critPerInt = f and f.critPerInt
        or 1 / max(1, (m.intCrit60[class] or model("intCritDefault")) * level / topLevel)
    local strAP = values.strAP or (f and f.strAP) or m.strAP[class] or 0
    local agiAP = values.agiAP
    if agiAP == nil and values.ranged then agiAP = (f and f.agiRAP) or m.hunterAgiRAP end
    if agiAP == nil then
        agiAP = f and f.agiAP
        if agiAP == nil then agiAP = m.agiAP[class] or 0 end
    end

    local survFactor = 1
    if spec.surv and spec.threatShare and ns.db and type(ns.db.tankThreatShare) == "number" then
        local a0 = level < topLevel and 0.45 or spec.threatShare
        local a = max(0.20, min(0.80, ns.db.tankThreatShare))
        if a ~= a0 then
            survFactor = ((1 - a) / (1 - a0)) / (a / a0)
        end
    end
    local function tuned(k, baseVal)
        local sv = spec.surv and spec.surv[k]
        if sv and survFactor ~= 1 then return baseVal + (survFactor - 1) * sv end
        return baseVal
    end

    local lvAdj = Rules.LevelAdjust and Rules.LevelAdjust(spec, level) or nil

    local w = {}
    if values.str ~= nil then
        w.str = tuned("str", values.str)
    else
        w.str = (strAP * apWorth) + tuned("blockv", values.blockv or 0) / model("blockValuePerStr")
    end
    if values.agi ~= nil then
        w.agi = tuned("agi", values.agi)
    else
        w.agi = agiAP * apWorth + (kind == "phys" and critPerAgi * crit or 0) + critPerAgi * tuned("dodge", values.dodge or 0)
            + model("armorPerAgi") * tuned("armor", values.armor or 0)
    end
    w.sta = tuned("sta", values.sta or 0) + (lvAdj and lvAdj.sta or 0)
    if values.int ~= nil then
        w.int = values.int + (lvAdj and lvAdj.int or 0)
    else
        w.int = (values.intCrit and critPerInt * crit or 0) + (lvAdj and lvAdj.int or 0)
    end
    w.spi = (values.spi or 0) + (lvAdj and lvAdj.spi or 0)
    w.mp5 = (values.mp5 or 0) + (lvAdj and lvAdj.mp5 or 0)

    local rMult = f and f.raceID and Rules.racialMultipliers and Rules.racialMultipliers[f.raceID]
    if rMult then
        if rMult.spi then w.spi = w.spi * rMult.spi end
        if rMult.int then w.int = w.int * rMult.int end
    end

    w.ap = apWorth
    w.rap = values.ranged and apWorth or 0
    w.feralAp = values.feral and apWorth or 0

    w.sp = values.sp or values.heal or 0
    w.spDamage = values.sdmg or values.sp or 0
    w.heal = values.heal or 0
    local share = values.school or {}
    for school, key in pairs(SCHOOL_KEYS) do w[key] = w.spDamage * (share[school] or 0) end
    w.armor = tuned(values.armorItem and "armorItem" or "armor", values.armorItem or values.armor or 0) + (lvAdj and lvAdj.armor or 0)

    local spellCritShare = spec.spellCritShare
    if spellCritShare == nil then spellCritShare = isSpell and 1 or 0 end
    local critRate = rating[isSpell and R.CRIT_SPELL or (values.ranged and R.CRIT_RANGED or R.CRIT_MELEE)]
    w.crit = crit * critRate
    w.physCrit = (1 - spellCritShare) * crit * rating[values.ranged and R.CRIT_RANGED or R.CRIT_MELEE]
    w.spellCrit = spellCritShare * crit * rating[R.CRIT_SPELL]

    w.haste = haste * rating[isSpell and R.HASTE_SPELL or (values.ranged and R.HASTE_RANGED or R.HASTE_MELEE)]
    w.spellHaste = isSpell and w.haste or 0
    w.spellPen = (values.pierce or 0) * scale
    w.dodge = tuned("dodge", values.dodge or 0) * rating[R.DODGE]
    w.parry = tuned("parry", values.parry or 0) * rating[R.PARRY]
    w.block = tuned("block", values.block or 0) * rating[R.BLOCK]
    w.blockValue = tuned("blockv", values.blockv or 0)

    local physRating = rating[values.ranged and R.HIT_RANGED or R.HIT_MELEE]
    local hitWorth = (values.hit or 0) * scale
    local swingWorth = values.hitOver ~= nil and values.hitOver * scale or hitWorth * Rules.caps.hit.dualShare
    if swingWorth > hitWorth and hitWorth > 0 then swingWorth = hitWorth end
    local capped = {
        hit = { below = hitWorth, over = swingWorth, per = physRating },
        spellHit = { below = (values.spellHit or 0) * scale, over = (values.spellHitOver or 0) * scale,
            per = rating[R.HIT_SPELL] },
        expertise = { below = (values.exp or 0) * scale, over = (values.expOver or 0) * scale, per = rating[R.EXPERTISE] },
        def = { below = tuned("def", values.def or 0), over = values.defOver or tuned("def", values.def or 0), per = rating[R.DEFENSE] },
    }
    local linear = {}
    for key, worth in pairs(w) do
        if worth ~= 0 then linear[key] = worth end
    end
    w.hit = capped.hit.below * capped.hit.per
    if w.hit == 0 then w.hit = capped.spellHit.below * capped.spellHit.per end
    w.spellHit = capped.spellHit.below * capped.spellHit.per
    w.expertise = capped.expertise.below * capped.expertise.per
    w.def = capped.def.below * capped.def.per

    local hands = spec.dps or {}
    local ranged = hands.ranged or 0
    if level < topLevel and hands.wand ~= nil then
        ranged = hands.wand + (lvAdj and lvAdj.wand or 0)
    end
    local relics = {}
    for order = 1, #(spec.relics or {}) do relics[spec.relics[order]] = order end

    local hitCaps = {}
    if type(spec.hitCaps) == "table" then
        for i = 1, #spec.hitCaps do hitCaps[spec.hitCaps[i]] = true end
    else
        if values.ranged then hitCaps.ranged = true
        elseif values.hit then hitCaps.melee = true end
        if values.spellHit then hitCaps.spell = true end
    end

    return {
        class = class, index = spec.index, key = spec.key, name = ns.T(spec.ko, spec.en), role = spec.role,
        kind = kind, level = level, spec = spec, power = power, scale = scale, assumed = assumed, own = f ~= nil,
        ratingsAssumed = rating.assumed == true,
        weights = w, linear = linear, capped = capped, hitCaps = hitCaps, penHit = level >= topLevel and spec.penHit or nil,
        dps = { main = hands.main or 0, off = hands.off or 0, ranged = ranged },
        weaponSpeed = spec.weaponSpeed, weaponType = spec.weaponType,
        caps = Rules.Caps(level, spec), relics = relics,
    }
end

function Score.Specs(class)
    local out = {}
    local list = Rules.specs[class or ns.player.class]
    if not list then return out end
    for i = 1, #list do
        local spec = list[i]
        out[i] = { index = i, key = spec.key, name = ns.T(spec.ko, spec.en), role = spec.role, kind = spec.kind }
    end
    return out
end

function Score.Profile(class, index, level, hints)
    local spec = Rules.Spec(class, index)
    if not spec then return nil end
    level = Core.Num(level) or ns.player.level or Rules.caps.level
    local all = currentFacts()
    local own = class == ns.player.class and not (type(hints) == "table" and hints.other)
    local f = own and all or nil
    local power, assumed
    if type(hints) == "table" and Core.Num(hints.power) then
        power, assumed = hints.power, hints.assumed == true
    else
        power, assumed = presentPower(spec, level, f)
    end
    profiles = profiles or ns.Stats.NewCache(48)
    local key = spec.key .. ":" .. level .. ":" .. tostring(power) .. (own and ":own" or ":view") .. (assumed and "?" or "")
    local profile = profiles.get(key)
    if not profile then
        all.rating.assumed = all.ratingsAssumed
        profile = build(spec, level, power, assumed, f, all.rating)
        profiles.set(key, profile)
    end
    return profile
end

function Score.Base(profile)
    local base = profile.base
    if base then return base end
    local values = profile.spec.values
    base = { hit = 0, spellHit = 0, expertise = 0, spellPen = 0, defense = profile.level * Rules.caps.defense.perLevel, known = true }
    if profile.own then
        local f = currentFacts()
        if f.traitRanks then
            local mHit, sHit, defBonus, expBonus, penBonus = (f.racialHitM or 0) + (f.passiveHitM or 0),
                (f.racialHitS or 0) + (f.passiveHitS or 0), 0, 0, 0
            for sid, rk in pairs(f.traitRanks) do
                local ht = Rules.hitTalents and Rules.hitTalents[sid]
                if ht and (not ht.spec or ht.spec == profile.key) then
                    if ht.m then mHit = mHit + (ht.m[min(rk, #ht.m)] or 0) end
                    if ht.s then sHit = sHit + (ht.s[min(rk, #ht.s)] or 0) end
                end
                local dt = Rules.defenseTalents and Rules.defenseTalents[sid]
                if dt then defBonus = defBonus + (dt[min(rk, #dt)] or 0) end
                local et = Rules.expertiseTalents and Rules.expertiseTalents[sid]
                if et then expBonus = expBonus + (et[min(rk, #et)] or 0) end
                local pt = Rules.penTalents and Rules.penTalents[sid]
                if pt then penBonus = penBonus + (pt[min(rk, #pt)] or 0) end
            end
            if values.hit then base.hit = mHit end
            if values.spellHit then base.spellHit = sHit end
            base.expertise = expBonus
            base.spellPen = penBonus
            base.defense = base.defense + defBonus
        else
            if values.hit then
                if f.hit then base.hit = f.hit else base.known = false end
            end
            if values.spellHit then
                if f.spellHit then base.spellHit = f.spellHit else base.known = false end
            end
        end
    end
    profile.base = base
    return base
end

local function steps(x, cap, second, below, over)
    if x <= cap then return x * below end
    if x <= second then return cap * below + (x - cap) * over end
    return cap * below + (second - cap) * over
end

local W = Rules.WEAPON
local function weaponHandPoints(profile, totals)
    local hands, worn = profile.dps, totals.dps or {}
    local speed, subID, equipLoc = totals.speed or {}, totals.subID or {}, totals.equipLoc or {}
    local ref = Rules.model.refSpeed
    local sw, wt = profile.weaponSpeed, profile.weaponType
    local scale = profile.scale or 1

    local mainPts = hands.main * (worn.main or 0)
    if (worn.main or 0) > 0 then
        local is2H = equipLoc.main == "INVTYPE_2HWEAPON"
        if sw and sw.main and speed.main and speed.main > 0 then
            local refSpd = is2H and ref.main2h or ref.main1h
            mainPts = mainPts + (speed.main - refSpd) * 10 * sw.main * scale
        end
        if wt and subID.main then
            if subID.main == W.DAGGER and wt.dagger then mainPts = mainPts + wt.dagger * scale end
            if is2H and subID.main == W.SWORD2 and wt.thSword then mainPts = mainPts + wt.thSword * scale end
            if is2H and (subID.main == W.AXE2 or subID.main == W.POLE) and wt.thAxePole then
                mainPts = mainPts + wt.thAxePole * scale
            end
        end
        if mainPts < 0 then mainPts = 0 end
    end

    local offPts = hands.off * (worn.off or 0)
    if (worn.off or 0) > 0 then
        if sw and sw.off and speed.off and speed.off > 0 then
            offPts = offPts + (speed.off - ref.off) * 10 * sw.off * scale
        end
        if wt and subID.off then
            if subID.off == W.DAGGER and wt.ohDagger then offPts = offPts + wt.ohDagger * scale end
            if (subID.off == W.AXE1 or subID.off == W.SWORD1) and wt.ohAxeSword then
                offPts = offPts + wt.ohAxeSword * scale
            end
        end
        if offPts < 0 then offPts = 0 end
    end

    local rangedPts = hands.ranged * (worn.ranged or 0)
    if (worn.ranged or 0) > 0 and sw and speed.ranged and speed.ranged > 0 then
        local rSw = (profile.level < Rules.caps.level and sw.rangedLevel) or sw.ranged
        if rSw then
            rangedPts = rangedPts + (speed.ranged - ref.ranged) * 10 * rSw * scale
            if rangedPts < 0 then rangedPts = 0 end
        end
    end

    return mainPts + offPts + rangedPts
end

function Score.Points(profile, totals, base, into, wantParts)
    base = base or Score.Base(profile)
    local stats, capped, caps = totals.stats, profile.capped, profile.caps
    local detail = type(into) == "table" and into or {}
    local parts
    if wantParts then
        parts = detail.parts
        if parts then
            for key in pairs(parts) do parts[key] = nil end
        else
            parts = {}
        end
    end
    detail.parts = parts

    local points = 0
    for key, worth in pairs(profile.linear) do
        local amount = stats[key]
        if amount then
            points = points + amount * worth
            if parts then parts[key] = amount * worth end
        end
    end

    local wpndmg = stats.wpndmg
    if wpndmg and wpndmg ~= 0 and not (profile.spec and profile.spec.values and profile.spec.values.feral) then
        local ref = Rules.model.refSpeed
        local equipLoc = totals.equipLoc or {}
        local mainRef = equipLoc.main == "INVTYPE_2HWEAPON" and ref.main2h or ref.main1h
        local wDmgPts = wpndmg * ((profile.dps.main or 0) / mainRef
            + (totals.offWeapon and ((profile.dps.off or 0) / ref.off) or 0))
        points = points + wDmgPts
        if parts and wDmgPts ~= 0 then parts.wpndmg = wDmgPts end
    end

    local effectPts, effHit, effSpellHit, effExp, effDef = 0, 0, 0, 0, 0
    local itemsList = totals.items
    local effMod = ns.Effects
    local forever = ns.Forever
    local condCtx
    if forever and ns.db and (ns.db.foreverBiome ~= "auto" or ns.db.foreverCreature ~= "all") then
        condCtx = {
            biome = ns.db.foreverBiome,
            creature = ns.db.foreverCreature,
            night = forever.IsNightTime(),
            skyborne = forever.IsSkyborne(),
        }
    end
    if itemsList and (effMod or condCtx) then
        for i = 1, #itemsList do
            local pair = itemsList[i]
            if effMod then
                local es = effMod.StatsFor(pair.rec, pair.slot, profile)
                if es then
                    for k, v in pairs(es) do
                        if k == "hit" then
                            effHit = effHit + v
                        elseif k == "spellHit" then
                            effSpellHit = effSpellHit + v
                        elseif k == "expertise" then
                            effExp = effExp + v
                        elseif k == "def" then
                            effDef = effDef + v
                        else
                            local worth = profile.linear[k]
                            if worth then effectPts = effectPts + v * worth end
                        end
                    end
                end
            end
            if condCtx then
                effectPts = effectPts + (forever.ConditionalBonus(pair.rec, condCtx) or 0)
            end
        end
    end
    points = points + effectPts

    local dpsPoints = weaponHandPoints(profile, totals)
    points = points + dpsPoints

    local rating = (stats.hit or 0) + effHit
    local pureSpellRating = (stats.spellHit or 0) + effSpellHit
    local hitCaps = profile.hitCaps or {}
    local hit, cap = rating * capped.hit.per, caps.hit.cap
    local second = cap
    if hitCaps.white and totals.offWeapon and caps.hit.second > cap then second = caps.hit.second end

    local hitPoints, spellPoints = 0, 0
    local spellCap = caps.spellHit
    local spellHit = (rating + pureSpellRating) * capped.spellHit.per

    if hitCaps.melee and hitCaps.spell then
        local hi = max(capped.hit.below, capped.spellHit.below)
        local lo = min(hi, capped.hit.over > 0 and capped.hit.over or capped.spellHit.below)
        local c1, c2 = min(cap, spellCap), max(cap, spellCap)
        hitPoints = steps(base.hit + hit, c1, c2, hi, lo) - steps(base.hit, c1, c2, hi, lo)
        if pureSpellRating ~= 0 then
            local curS = base.spellHit + hit
            local addS = pureSpellRating * capped.spellHit.per
            spellPoints = steps(curS + addS, spellCap, huge, capped.spellHit.below, capped.spellHit.over)
                - steps(curS, spellCap, huge, capped.spellHit.below, capped.spellHit.over)
        end
    elseif hitCaps.melee or hitCaps.ranged then
        hitPoints = steps(base.hit + hit, cap, second, capped.hit.below, capped.hit.over)
            - steps(base.hit, cap, second, capped.hit.below, capped.hit.over)
        if pureSpellRating ~= 0 and capped.spellHit.below > 0 then
            local addS = pureSpellRating * capped.spellHit.per
            spellPoints = steps(base.spellHit + addS, spellCap, huge, capped.spellHit.below, capped.spellHit.over)
                - steps(base.spellHit, spellCap, huge, capped.spellHit.below, capped.spellHit.over)
        end
    elseif hitCaps.spell then
        local penAsHit = 0
        if profile.penHit and profile.penHit > 0 then
            penAsHit = ((base.spellPen or 0) + (stats.spellPen or 0)) / profile.penHit
        end
        local baseS = base.spellHit + (profile.penHit and ((base.spellPen or 0) / profile.penHit) or 0)
        local gearS = spellHit + (profile.penHit and ((stats.spellPen or 0) / profile.penHit) or 0)
        spellPoints = steps(baseS + gearS, spellCap, huge, capped.spellHit.below, capped.spellHit.over)
            - steps(baseS, spellCap, huge, capped.spellHit.below, capped.spellHit.over)
        if penAsHit > 0 and stats.spellPen and profile.linear.spellPen then
            points = points - stats.spellPen * profile.linear.spellPen
        end
    end

    local expertise = ((stats.expertise or 0) + effExp) * capped.expertise.per
    local soft, hard = caps.expertise.soft, caps.expertise.hard
    local expertisePoints = steps(base.expertise + expertise, soft, hard, capped.expertise.below, capped.expertise.over)
        - steps(base.expertise, soft, hard, capped.expertise.below, capped.expertise.over)

    local defense = ((stats.def or 0) + effDef) * capped.def.per
    local defensePoints = steps(base.defense + defense, caps.defense, huge, capped.def.below, capped.def.over)
        - steps(base.defense, caps.defense, huge, capped.def.below, capped.def.over)

    points = points + hitPoints + spellPoints + expertisePoints + defensePoints

    if capped.hit.below ~= 0 then
        detail.hit, detail.cap, detail.second = hit, max(0, cap - base.hit), max(0, second - base.hit)
    elseif capped.spellHit.below ~= 0 then
        detail.hit, detail.cap = spellHit, max(0, spellCap - base.spellHit)
        detail.second = detail.cap
    else
        detail.hit, detail.cap, detail.second = 0, 0, 0
    end
    detail.spellHit, detail.spellCap = spellHit, spellCap
    detail.expertise, detail.defense = base.expertise + expertise, base.defense + defense
    if parts then
        if dpsPoints ~= 0 then parts.dps = dpsPoints end
        if effectPts ~= 0 then parts.effects = effectPts end
        if hitPoints ~= 0 then parts.hit = hitPoints end
        if spellPoints ~= 0 then parts.spellHit = spellPoints end
        if expertisePoints ~= 0 then parts.expertise = expertisePoints end
        if defensePoints ~= 0 then parts.def = defensePoints end
    end
    return points, detail
end

function Score.Explain(profile, totals)
    local rows = {}
    if type(profile) ~= "table" then return rows end
    local base, caps, values = Score.Base(profile), profile.caps, profile.spec.values
    local label
    if profile.kind == "phys" then
        label = ns.T("전투력 기준", "in attack power")
    elseif profile.kind == "heal" then
        label = ns.T("치유량 기준", "in healing")
    else
        label = ns.T("주문력 기준", "in spell power")
    end
    rows[#rows + 1] = { kind = "power", label = label, value = profile.power, scale = profile.scale,
        assumed = profile.assumed, level = profile.level, text = ns.F("레벨 %d 기준", "Based on level %d", profile.level) }

    local _, detail
    if type(totals) == "table" then _, detail = Score.Points(profile, totals, base) end
    if values.hit then
        local now = base.hit + (detail and profile.capped.hit.per * (totals.stats.hit or 0) or 0)
        rows[#rows + 1] = { kind = "cap", key = "hit", value = now, cap = caps.hit.cap, second = caps.hit.second,
            text = ns.F("적중 %.1f%% / 상한 %d%%", "Hit %.1f%% / cap %d%%", now, caps.hit.cap) }
    end
    if values.spellHit then
        local now = base.spellHit + (detail and detail.spellHit or 0)
        rows[#rows + 1] = { kind = "cap", key = "spellHit", value = now, cap = caps.spellHit,
            text = ns.F("주문 적중 %.1f%% / 상한 %d%%", "Spell hit %.1f%% / cap %d%%", now, caps.spellHit) }
    end
    if values.exp then
        local now = detail and detail.expertise or base.expertise
        rows[#rows + 1] = { kind = "cap", key = "expertise", value = now, cap = caps.expertise.soft,
            second = caps.expertise.hard,
            text = ns.F("숙련 %.1f%% / %.1f%%", "Expertise %.1f%% / %.1f%%", now, caps.expertise.soft) }
    end
    if values.def and caps.defense < huge then
        local now = detail and detail.defense or base.defense
        rows[#rows + 1] = { kind = "cap", key = "def", value = now, cap = caps.defense,
            text = ns.F("방어 숙련 %d / %d", "Defense %d / %d", floor(now), caps.defense) }
    end

    local list = {}
    for key, worth in pairs(profile.weights) do
        if worth ~= 0 then list[#list + 1] = { kind = "weight", key = key, label = ns.Stats.Label(key), value = worth } end
    end
    sort(list, function(a, b)
        if a.value ~= b.value then return a.value > b.value end
        return a.key < b.key
    end)
    for i = 1, #list do rows[#rows + 1] = list[i] end
    local hands = { { "dpsMain", profile.dps.main }, { "dpsOff", profile.dps.off }, { "dpsRanged", profile.dps.ranged } }
    for i = 1, #hands do
        if hands[i][2] ~= 0 then
            rows[#rows + 1] = { kind = "dps", key = hands[i][1], label = ns.Stats.Label(hands[i][1]), value = hands[i][2] }
        end
    end
    return rows
end

local activeIndex, activeSource, activeAt

local function treePoints()
    local traits, talents = _G.C_Traits, _G.C_ClassTalents
    if type(traits) == "table" and type(talents) == "table" then

        local config = Core.Num(ask(talents.GetActiveConfigID))
        local info = config and ask(traits.GetConfigInfo, config) or nil
        local tree = type(info) == "table" and type(info.treeIDs) == "table" and Core.Num(info.treeIDs[1]) or nil
        local groups = tree and ask(traits.GetGroupDisplayInfoByTreeID, tree) or nil
        if type(groups) == "table" and #groups > 0 and #groups <= 5 then
            local ids, order, sound = {}, {}, true
            for i = 1, #groups do
                local group = groups[i]
                local id = type(group) == "table" and Core.Num(group.groupID) or nil
                if id then
                    ids[#ids + 1] = id
                    order[id] = Core.Num(group.orderIndex) or i
                else
                    sound = false
                end
            end
            local spent = sound and ask(traits.GetGroupCurrencyInfo, config, ids) or nil
            if type(spent) == "table" and #spent > 0 then
                sort(ids, function(a, b) return order[a] < order[b] end)
                local byGroup = {}
                for i = 1, #spent do
                    local entry = spent[i]
                    if type(entry) == "table" then
                        local id = Core.Num(entry.traitNodeGroupID)
                        local money = type(entry.currencyInfos) == "table" and entry.currencyInfos[1] or nil
                        local points = type(money) == "table" and (Core.Num(money.spent) or Core.Num(money.spentInTree)) or nil
                        if id and points then byGroup[id] = points end
                    end
                end

                local out = {}
                for place = 1, #ids do out[place] = byGroup[ids[place]] or 0 end
                return out
            end
        end
    end
    local count = Core.Num(ask(_G.GetNumTalentTabs)) or 0
    if count < 1 then return nil end
    local out = {}
    for tab = 1, min(count, 5) do

        local a, _, c, _, e = ask(_G.GetTalentTabInfo, tab)
        local points
        if Core.Num(a) then points = Core.Num(e) else points = Core.Num(c) end
        out[tab] = points or 0
    end
    return out
end

local function specOfTree(list, tree)
    for i = 1, #list do
        local trees = list[i].trees
        if trees then
            for j = 1, #trees do
                if trees[j] == tree then return i end
            end
        end
    end
    return nil
end

local function tellSpec()
    if activeIndex then Core.Tell("spec", activeIndex) end
end

function Score.Active()
    if activeIndex and (activeSource ~= "default" or Core.Now() - activeAt < model("retryDefault")) then
        return activeIndex, activeSource
    end
    local guessed = activeIndex ~= nil
    local player = ns.player
    local list = Rules.specs[player.class]
    if not list then return 1, "default" end
    local index, source
    local saved = ns.db and type(ns.db.reviewProfiles) == "table" and player.guid and ns.db.reviewProfiles[player.guid]
    saved = Core.Num(saved)
    if saved and list[saved] then
        index, source = saved, "manual"
    elseif #list == 1 then
        index, source = 1, "single"
    else
        local points = treePoints()
        local best, most = nil, 0
        for tree = 1, #(points or {}) do
            if points[tree] > most then best, most = tree, points[tree] end
        end
        index = best and specOfTree(list, best) or nil
        if index then source = "tree" else index, source = 1, "default" end
    end
    activeIndex, activeSource, activeAt = index, source, Core.Now()

    if guessed and source ~= "default" then Core.Defer("score.spec", tellSpec, 0) end
    return index, source
end

function Score.SetActive(index)
    local db, player = ns.db, ns.player
    if not db or not player.guid then return false end
    local list = Rules.specs[player.class]
    index = Core.Num(index)
    if index ~= nil and not (list and list[index]) then return false end
    if type(db.reviewProfiles) ~= "table" then db.reviewProfiles = {} end
    local oldIndex, oldSource = Score.Active()
    db.reviewProfiles[player.guid] = index
    activeIndex = nil
    local newIndex, newSource = Score.Active()
    if newIndex ~= oldIndex or newSource ~= oldSource then Core.Tell("spec", newIndex) end
    return true
end

local function talentsChanged()
    local oldIndex, oldSource = activeIndex, activeSource
    activeIndex = nil
    bump()
    if oldIndex then
        local newIndex, newSource = Score.Active()
        if newIndex ~= oldIndex or newSource ~= oldSource then Core.Tell("spec", newIndex) end
    end
end

Core.On("CHARACTER_POINTS_CHANGED", talentsChanged)
Core.On("PLAYER_TALENT_UPDATE", talentsChanged)
Core.On("TRAIT_CONFIG_UPDATED", talentsChanged)
Core.On("PLAYER_REGEN_ENABLED", function()

    if facts and facts.incomplete then bump() end
end)
Core.Listen("outfit", bump)
Core.Listen("level", function()
    activeIndex = nil
    bump()
end)
Core.Listen("language", function()
    if profiles then profiles.wipe() end
end)
