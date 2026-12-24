local ADDON, ns = ...

local type, pairs, pcall, tostring, tonumber = type, pairs, pcall, tostring, tonumber
local max, min, floor, huge = math.max, math.min, math.floor, math.huge
local sort = table.sort

local Core, Rules = ns.Core, ns.Rules

local Score = {}
ns.Score = Score

Core.Defaults({ reviewProfiles = {}, reviewWishes = {}, capPreset = "raid" })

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
    else
        local hit = ask(_G.GetHitModifier)
        if hit == nil then f.hit = 0 else f.hit = fact(f, "hit", hit) end
        hit = ask(_G.GetSpellHitModifier)
        if hit == nil then f.spellHit = 0 else f.spellHit = fact(f, "spellHit", hit) end
    end

    return f
end

local function currentFacts()
    if not facts then facts = readFacts() end
    return facts
end

local function build(spec, level, power, scale, speedScale, assumed, f, rating, bracket, presetKey)
    local values, kind, class = spec.values, spec.kind, spec.class
    local m, R = Rules.model, Rules.model.ratings
    local topLevel = Rules.caps.level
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

    local survFactor, activeThreat = 1, nil
    if spec.surv and spec.threatShare then
        local a0 = (bracket and bracket.threatShare) or (level < topLevel and 0.45 or spec.threatShare)
        activeThreat = a0
        if ns.db and type(ns.db.tankThreatShare) == "number" then
            local a = max(0.20, min(0.80, ns.db.tankThreatShare))
            activeThreat = a
            if a ~= a0 then
                survFactor = ((1 - a) / (1 - a0)) / (a / a0)
            end
        end
    end
    local d = survFactor - 1
    local normKey = (Rules.tankNormStat and Rules.tankNormStat[class]) or "ap"
    local norm = 1 + d * ((spec.surv and spec.surv[normKey]) or 0)
    if norm <= 0 then norm = 1 end
    local function tuned(k, baseVal)
        local sv = spec.surv and spec.surv[k]
        local val = (sv and d ~= 0) and (baseVal + d * sv) or baseVal
        if baseVal >= 0 and val < 0 then val = 0 end
        return val
    end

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
    w.sta = tuned("sta", values.sta or 0) + (bracket and bracket.staAdd or 0)
    if level >= topLevel and presetKey == "pvp" then
        local ps = spec.pvpSurv
        local staAdd = ps and ps.sta or (spec.role == "tank" and 0 or (isSpell and 1.2 or 2.2))
        w.sta = w.sta + staAdd
    end
    if values.int ~= nil then
        w.int = values.int + (bracket and bracket.intAdd or 0)
    else
        w.int = (values.intCrit and critPerInt * crit or 0) + (bracket and bracket.intAdd or 0)
    end
    w.spi = (values.spi or 0) + (bracket and bracket.spiAdd or 0)
    w.mp5 = (values.mp5 or 0) + (bracket and bracket.mp5Add or 0)

    w.ap = tuned("ap", apWorth)
    w.rap = values.ranged and w.ap or 0
    w.feralAp = values.feral and w.ap or 0

    w.sp = tuned("sp", values.sp or values.heal or 0)
    w.spDamage = tuned("sdmg", values.sdmg or values.sp or 0)
    w.heal = values.heal or 0
    local share = values.school or {}
    for school, key in pairs(SCHOOL_KEYS) do w[key] = w.spDamage * (share[school] or 0) end
    w.armor = tuned(values.armorItem and "armorItem" or "armor", values.armorItem or values.armor or 0)
        + (bracket and bracket.armorAdd or 0)
    if level >= topLevel and presetKey == "pvp" then
        local ps = spec.pvpSurv
        local armAdd = ps and ps.armor or (spec.role == "tank" and 0 or (isSpell and 0.02 or 0.04))
        w.armor = w.armor + armAdd
    end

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
    local defBelow = tuned("def", values.def or 0)
    local defOverBase = values.defOver ~= nil and values.defOver or (values.def or 0)
    local defOver = (spec.surv and spec.surv.def and d ~= 0) and max(0, defOverBase * survFactor)
        or tuned("def", defOverBase)
    local capped = {
        hit = { below = hitWorth, over = swingWorth, per = physRating },
        spellHit = { below = (values.spellHit or 0) * scale, over = (values.spellHitOver or 0) * scale,
            per = rating[R.HIT_SPELL] },
        expertise = { below = (values.exp or 0) * scale, over = (values.expOver or 0) * scale, per = rating[R.EXPERTISE] },
        def = { below = defBelow, over = defOver, per = rating[R.DEFENSE] },
    }
    if norm ~= 1 then
        for key, worth in pairs(w) do w[key] = worth / norm end
        for _, entry in pairs(capped) do
            entry.below = entry.below / norm
            entry.over = entry.over / norm
        end
    end

    local effectLinear = {}
    for key, worth in pairs(w) do
        if worth ~= 0 then effectLinear[key] = worth end
    end
    local rMult = f and f.raceID and Rules.racialMultipliers and Rules.racialMultipliers[f.raceID]
    if rMult then
        if rMult.spi then w.spi = w.spi * rMult.spi end
        if rMult.int then w.int = w.int * rMult.int end
    end
    local linear, linearKeys, linearVals, linearN = {}, {}, {}, 0
    for key, worth in pairs(w) do
        if worth ~= 0 then
            linear[key] = worth
            linearN = linearN + 1
            linearKeys[linearN] = key
            linearVals[linearN] = worth
        end
    end
    w.hit = capped.hit.below * capped.hit.per
    if w.hit == 0 then w.hit = capped.spellHit.below * capped.spellHit.per end
    w.spellHit = capped.spellHit.below * capped.spellHit.per
    w.expertise = capped.expertise.below * capped.expertise.per
    w.def = capped.def.below * capped.def.per

    local hands = spec.dps or {}
    local mainDps = hands.main or 0
    local offDps = hands.off
    if offDps == nil then
        if kind == "phys" and not values.ranged and not values.feral and Rules.DualWield(class, level) then
            offDps = 0.5 * mainDps
        else
            offDps = 0
        end
    end
    local ranged = hands.ranged or 0
    if level < topLevel and hands.wand ~= nil then
        ranged = hands.wand + (bracket and bracket.wandAdd or 0)
    end
    if norm ~= 1 then
        mainDps, offDps, ranged = mainDps / norm, offDps / norm, ranged / norm
    end
    local weaponSpeed = spec.weaponSpeed
    if weaponSpeed and norm ~= 1 then
        local copy = {}
        for k, v in pairs(weaponSpeed) do copy[k] = v / norm end
        weaponSpeed = copy
    end
    local weaponType = spec.weaponType
    if weaponType and norm ~= 1 then
        local copy = {}
        for k, v in pairs(weaponType) do copy[k] = v / norm end
        weaponType = copy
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
        kind = kind, level = level, spec = spec, power = power, scale = scale, speedScale = speedScale,
        assumed = assumed, own = f ~= nil, bracket = bracket, threatShare = activeThreat,
        survScale = survFactor / norm,
        ratingsAssumed = rating.assumed == true,
        weights = w, linear = linear, effectLinear = effectLinear, capped = capped, hitCaps = hitCaps,
        _lKeys = linearKeys, _lVals = linearVals, _lCount = linearN,
        penHit = level >= topLevel and spec.penHit or nil,
        dps = { main = mainDps, off = offDps, ranged = ranged },
        refSpeed = spec.refSpeed, speedCurve = spec.speedCurve,
        weaponSpeed = weaponSpeed, weaponType = weaponType,
        caps = Rules.Caps(level, spec, presetKey), relics = relics,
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
    local bracket = Rules.LevelBracket(spec, level)
    local power, scale, speedScale, assumed
    local explicitPower = type(hints) == "table" and Core.Num(hints.power) or nil
    if explicitPower then
        power = explicitPower
        assumed = hints.assumed == true
        local ref = Rules.model.reference[spec.kind] or Rules.model.reference.phys
        scale = power / ref
        speedScale = scale
    else
        power = bracket.nominalPower
        scale = bracket.pctScale
        speedScale = bracket.speedScale
        assumed = false
    end
    local presetKey = (type(hints) == "table" and Core.Str(hints.capPreset))
        or (ns.db and ns.db.capPreset) or "raid"
    if level < Rules.caps.level then presetKey = "leveling" end
    local threatKey = ""
    if spec.surv and ns.db and type(ns.db.tankThreatShare) == "number" then
        threatKey = ":" .. tostring(ns.db.tankThreatShare)
    end
    profiles = profiles or ns.Stats.NewCache(48)
    local key = spec.key .. ":" .. level .. ":" .. tostring(power) .. ":" .. presetKey .. threatKey
        .. (own and ":own" or ":view") .. (assumed and "?" or "")
    local profile = profiles.get(key)
    if not profile then
        all.rating.assumed = all.ratingsAssumed
        profile = build(spec, level, power, scale, speedScale, assumed, f, all.rating, bracket, presetKey)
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
        local worn = ns.Outfit and ns.Outfit.Worn and ns.Outfit.Worn()
        local items = worn and worn.items
        local enchTable = Rules.enchantStats
        if items and enchTable then
            for slot = 1, 18 do
                local item = items[slot]
                if item then
                    local eid = item.enchantID
                    if not eid then
                        local link = Core.Str(item.link)
                        if link then eid = tonumber(link:match("item:%-?%d+:(%d+)")) end
                    end
                    local e = eid and enchTable[eid] or nil
                    if e then
                        if values.ranged then
                            base.hit = base.hit + (e.m or 0) + (e.r or 0)
                        elseif values.hit then
                            base.hit = base.hit + (e.m or 0)
                        end
                        if values.spellHit then
                            base.spellHit = base.spellHit + (e.s or 0)
                        end
                        if e.d then
                            base.defense = base.defense + e.d
                        end
                    end
                end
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
local function evalSpeedDelta(delta, curve, linearWeight, spdScale, isTopLevel)
    if isTopLevel and type(curve) == "table" then
        local pts = delta < 0 and curve.fast or curve.slow
        if type(pts) == "table" and pts[1] ~= nil then
            local dist = delta < 0 and -delta or delta
            local step = Rules.model.speedCurveStep or 0.4
            local x0, y0, slope = 0, 0, 0
            for i = 1, #pts do
                local y = pts[i]
                local x = i * step
                slope = (y - y0) / step
                if dist <= x then return y0 + slope * (dist - x0) end
                x0, y0 = x, y
            end
            return y0 + slope * (dist - x0)
        end
    end
    if not linearWeight or linearWeight == 0 then return 0 end
    return delta * 10 * linearWeight * spdScale
end

local function weaponHandPoints(profile, totals)
    local hands, worn = profile.dps, totals.dps or {}
    local speed, subID, equipLoc = totals.speed or {}, totals.subID or {}, totals.equipLoc or {}
    local ref = Rules.model.refSpeed
    local sRef = profile.refSpeed
    local sCurve = profile.speedCurve
    local sw, wt = profile.weaponSpeed, profile.weaponType
    local scale = profile.scale or 1
    local spdScale = profile.speedScale or scale
    local isTop = (profile.level or 0) >= Rules.caps.level

    local mainDps = hands.main * (worn.main or 0)
    local mainSpd, mainType = 0, 0
    if (worn.main or 0) > 0 then
        local is2H = equipLoc.main == "INVTYPE_2HWEAPON"
        if speed.main and speed.main > 0 and ((sw and sw.main) or (isTop and sCurve and sCurve.main)) then
            local refSpd = (sRef and sRef.main) or (is2H and ref.main2h or ref.main1h)
            mainSpd = evalSpeedDelta(speed.main - refSpd, sCurve and sCurve.main, sw and sw.main, spdScale, isTop)
        end
        if wt and subID.main then
            if subID.main == W.DAGGER and wt.dagger then mainType = mainType + wt.dagger * scale end
            if is2H and subID.main == W.SWORD2 and wt.thSword then mainType = mainType + wt.thSword * scale end
            if is2H and (subID.main == W.AXE2 or subID.main == W.POLE) and wt.thAxePole then
                mainType = mainType + wt.thAxePole * scale
            end
        end
    end
    local mainPts = mainDps + mainSpd + mainType
    if mainPts < 0 then
        local cut = -mainPts
        mainPts = 0
        if mainType < 0 then
            local adj = min(cut, -mainType)
            mainType, cut = mainType + adj, cut - adj
        end
        if cut > 0 and mainSpd < 0 then
            local adj = min(cut, -mainSpd)
            mainSpd = mainSpd + adj
        end
    end

    local offDps = hands.off * (worn.off or 0)
    local offSpd, offType = 0, 0
    if (worn.off or 0) > 0 then
        if speed.off and speed.off > 0 and ((sw and sw.off) or (isTop and sCurve and sCurve.off)) then
            local refSpd = (sRef and sRef.off) or ref.off
            offSpd = evalSpeedDelta(speed.off - refSpd, sCurve and sCurve.off, sw and sw.off, spdScale, isTop)
        end
        if wt and subID.off then
            if subID.off == W.DAGGER and wt.ohDagger then offType = offType + wt.ohDagger * scale end
            if (subID.off == W.AXE1 or subID.off == W.SWORD1) and wt.ohAxeSword then
                offType = offType + wt.ohAxeSword * scale
            end
        end
    end
    local offPts = offDps + offSpd + offType
    if offPts < 0 then
        local cut = -offPts
        offPts = 0
        if offType < 0 then
            local adj = min(cut, -offType)
            offType, cut = offType + adj, cut - adj
        end
        if cut > 0 and offSpd < 0 then
            local adj = min(cut, -offSpd)
            offSpd = offSpd + adj
        end
    end

    local rangedDps = hands.ranged * (worn.ranged or 0)
    local rangedSpd = 0
    if (worn.ranged or 0) > 0 and speed.ranged and speed.ranged > 0 then
        local rSw = sw and ((profile.level < Rules.caps.level and sw.rangedLevel) or sw.ranged) or nil
        if rSw or (isTop and sCurve and sCurve.ranged) then
            local refSpd = (sRef and sRef.ranged) or ref.ranged
            rangedSpd = evalSpeedDelta(speed.ranged - refSpd, sCurve and sCurve.ranged, rSw, spdScale, isTop)
        end
    end
    local rangedPts = rangedDps + rangedSpd
    if rangedPts < 0 then
        rangedSpd = rangedSpd - rangedPts
        rangedPts = 0
    end

    local total = mainPts + offPts + rangedPts
    local dpsPart = mainDps + offDps + rangedDps
    local speedPart = mainSpd + offSpd + rangedSpd
    local typePart = mainType + offType
    return total, dpsPart, speedPart, typePart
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
    local lKeys, lVals, lCount = profile._lKeys, profile._lVals, profile._lCount
    if lKeys then
        for i = 1, lCount do
            local key = lKeys[i]
            local amount = stats[key]
            if amount then
                local val = amount * lVals[i]
                points = points + val
                if parts then parts[key] = val end
            end
        end
    else
        for key, worth in pairs(profile.linear) do
            local amount = stats[key]
            if amount then
                points = points + amount * worth
                if parts then parts[key] = amount * worth end
            end
        end
    end

    local wpndmg = stats.wpndmg
    if wpndmg and wpndmg ~= 0 then
        local feralSpd = Rules.feralFormSpeed and Rules.feralFormSpeed[profile.key]
        local wDmgPts = 0
        if feralSpd and feralSpd > 0 then
            wDmgPts = wpndmg * ((profile.dps.main or 0) / feralSpd)
        else
            local ref = Rules.model.refSpeed
            local equipLoc = totals.equipLoc or {}
            local mainRef = equipLoc.main == "INVTYPE_2HWEAPON" and ref.main2h or ref.main1h
            local isWandClass = Rules.wandClasses and Rules.wandClasses[profile.class]
            wDmgPts = wpndmg * ((profile.dps.main or 0) / mainRef
                + (totals.offWeapon and ((profile.dps.off or 0) / ref.off) or 0)
                + (((profile.dps.ranged or 0) > 0 and not isWandClass) and ((profile.dps.ranged or 0) / ref.ranged) or 0))
        end
        points = points + wDmgPts
        if parts and wDmgPts ~= 0 then parts.wpndmg = wDmgPts end
    end

    local effectPts, effHit, effSpellHit, effExp, effDef = 0, 0, 0, 0, 0
    local itemsList = totals.items
    local effMod = ns.Effects
    local effLinear = profile.effectLinear or profile.linear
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
        local effCache
        if effMod then
            if profile._effMod ~= effMod then
                profile._effMod = effMod
                profile._effCache = {}
            end
            effCache = profile._effCache
        end
        for i = 1, #itemsList do
            local pair = itemsList[i]
            if effMod then
                local rec = pair.rec
                local rid = rec and rec.id
                if type(rid) == "number" then
                    local ekey = rid * 2 + (pair.slot == 17 and 1 or 0)
                    local cached = effCache[ekey]
                    if cached == nil then
                        local es = effMod.StatsFor(rec, pair.slot, profile)
                        if es then
                            local ep, eh, esh, ee, ed = 0, 0, 0, 0, 0
                            for k, v in pairs(es) do
                                if k == "hit" then
                                    eh = eh + v
                                elseif k == "spellHit" then
                                    esh = esh + v
                                elseif k == "expertise" then
                                    ee = ee + v
                                elseif k == "def" then
                                    ed = ed + v
                                else
                                    local worth = effLinear[k]
                                    if worth then ep = ep + v * worth end
                                end
                            end
                            if ep ~= 0 or eh ~= 0 or esh ~= 0 or ee ~= 0 or ed ~= 0 then
                                cached = { ep, eh, esh, ee, ed }
                            else
                                cached = false
                            end
                        else
                            cached = false
                        end
                        effCache[ekey] = cached
                    end
                    if cached then
                        effectPts = effectPts + cached[1]
                        effHit = effHit + cached[2]
                        effSpellHit = effSpellHit + cached[3]
                        effExp = effExp + cached[4]
                        effDef = effDef + cached[5]
                    end
                else
                    local es = effMod.StatsFor(rec, pair.slot, profile)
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
                                local worth = effLinear[k]
                                if worth then effectPts = effectPts + v * worth end
                            end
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

    local weaponTotal, dpsPart, speedPart, typePart = weaponHandPoints(profile, totals)
    points = points + weaponTotal

    local rating = (stats.hit or 0) + effHit
    local pureSpellRating = (stats.spellHit or 0) + effSpellHit
    local hitCaps = profile.hitCaps or {}
    local hit, cap = rating * capped.hit.per, caps.hit.cap
    local second = cap
    if hitCaps.white and totals.offWeapon and caps.hit.second > cap then second = caps.hit.second end

    local hitPoints, spellPoints = 0, 0
    local spellCap = caps.spellHit
    local spellHit = (rating + pureSpellRating) * capped.spellHit.per
    local enforced = caps.enforced ~= false

    if not enforced then
        if hitCaps.melee and hitCaps.spell then
            hitPoints = hit * max(capped.hit.below, capped.spellHit.below)
            if pureSpellRating ~= 0 then
                spellPoints = pureSpellRating * capped.spellHit.per * capped.spellHit.below
            end
        elseif hitCaps.melee or hitCaps.ranged then
            hitPoints = hit * capped.hit.below
            if pureSpellRating ~= 0 and capped.spellHit.below > 0 then
                spellPoints = pureSpellRating * capped.spellHit.per * capped.spellHit.below
            end
        elseif hitCaps.spell then
            spellPoints = spellHit * capped.spellHit.below
        end
    elseif hitCaps.melee and hitCaps.spell then
        local hi = max(capped.hit.below, capped.spellHit.below)
        local lo = min(hi, capped.hit.over > 0 and capped.hit.over or capped.spellHit.below)
        local c1, c2 = min(cap, spellCap), max(cap, spellCap)
        local mid = (spellCap < cap) and max(0, hi - lo) or lo
        hitPoints = steps(base.hit + hit, c1, c2, hi, mid) - steps(base.hit, c1, c2, hi, mid)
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
        local penHit = profile.penHit
        local baseS = base.spellHit + ((penHit and penHit > 0) and ((base.spellPen or 0) / penHit) or 0)
        local gearS = spellHit + ((penHit and penHit > 0) and ((stats.spellPen or 0) / penHit) or 0)
        spellPoints = steps(baseS + gearS, spellCap, huge, capped.spellHit.below, capped.spellHit.over)
            - steps(baseS, spellCap, huge, capped.spellHit.below, capped.spellHit.over)
        if penHit and penHit > 0 and stats.spellPen and stats.spellPen ~= 0 and profile.linear.spellPen then
            points = points - stats.spellPen * profile.linear.spellPen
            if parts then parts.spellPen = nil end
        end
    end

    local expertise = ((stats.expertise or 0) + effExp) * capped.expertise.per
    local soft, hard = caps.expertise.soft, caps.expertise.hard
    local expertisePoints
    if not enforced or soft == huge then
        expertisePoints = expertise * capped.expertise.below
    else
        expertisePoints = steps(base.expertise + expertise, soft, hard, capped.expertise.below, capped.expertise.over)
            - steps(base.expertise, soft, hard, capped.expertise.below, capped.expertise.over)
    end

    local defense = ((stats.def or 0) + effDef) * capped.def.per
    local defensePoints
    if not enforced or caps.defense == huge then
        defensePoints = defense * capped.def.below
    else
        defensePoints = steps(base.defense + defense, caps.defense, huge, capped.def.below, capped.def.over)
            - steps(base.defense, caps.defense, huge, capped.def.below, capped.def.over)
    end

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
        if dpsPart ~= 0 then parts.dps = dpsPart end
        if speedPart ~= 0 then parts.speed = speedPart end
        if typePart ~= 0 then parts.weaponType = typePart end
        if effectPts ~= 0 then parts.effects = effectPts end
        if hitPoints ~= 0 then parts.hit = hitPoints end
        if spellPoints ~= 0 then parts.spellHit = spellPoints end
        if expertisePoints ~= 0 then parts.expertise = expertisePoints end
        if defensePoints ~= 0 then parts.def = defensePoints end
    end
    return points, detail
end

local function capNumberText(val)
    if val == floor(val) then return ("%d"):format(val) end
    return ("%.1f"):format(val)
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
    local powerText
    if caps.enforced ~= false then
        local preset = Rules.capPresets and (Rules.capPresets[caps.preset] or Rules.capPresets.raid) or nil
        local presetName = preset and ns.T(preset.ko, preset.en) or ""
        local lvText = ns.F("레벨 %d 기준", "Based on level %d", profile.level)
        powerText = presetName ~= "" and (lvText .. " · " .. presetName) or lvText
    else
        local br = profile.bracket or Rules.LevelBracket(profile.spec, profile.level)
        powerText = ns.F("레벨 구간 %d~%d", "Level bracket %d-%d", br.from, br.upTo)
    end
    rows[#rows + 1] = { kind = "power", label = label, value = profile.power, scale = profile.scale,
        assumed = profile.assumed, level = profile.level, preset = caps.preset, text = powerText }

    if profile.role == "tank" and type(profile.threatShare) == "number" then
        local threatPct = floor(profile.threatShare * 100 + 0.5)
        local survPct = 100 - threatPct
        rows[#rows + 1] = { kind = "tank", key = "threatShare", threatShare = profile.threatShare,
            text = ns.F("위협 %d%% / 생존 %d%%", "Threat %d%% / Survival %d%%", threatPct, survPct) }
    end

    local _, detail
    if type(totals) == "table" then _, detail = Score.Points(profile, totals, base) end
    if caps.enforced ~= false then
        if values.hit and caps.hit.cap < huge then
            local now = base.hit + (detail and profile.capped.hit.per * (totals.stats.hit or 0) or 0)
            rows[#rows + 1] = { kind = "cap", key = "hit", value = now, cap = caps.hit.cap, second = caps.hit.second,
                text = ns.F("적중 %.1f%% / 상한 %s%%", "Hit %.1f%% / cap %s%%", now, capNumberText(caps.hit.cap)) }
        end
        if values.spellHit and caps.spellHit < huge then
            local now = base.spellHit + (detail and detail.spellHit or 0)
            rows[#rows + 1] = { kind = "cap", key = "spellHit", value = now, cap = caps.spellHit,
                text = ns.F("주문 적중 %.1f%% / 상한 %s%%", "Spell hit %.1f%% / cap %s%%", now, capNumberText(caps.spellHit)) }
        end
        if values.exp and caps.expertise.soft < huge then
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

local function treePoints(inspected)
    local traits, talents = _G.C_Traits, _G.C_ClassTalents
    if type(traits) == "table" and type(talents) == "table" then

        local consts = type(_G.Constants) == "table" and _G.Constants.TraitConsts or nil
        local config
        if inspected then
            config = type(consts) == "table" and Core.Num(consts.INSPECT_TRAIT_CONFIG_ID) or -1
        else
            config = Core.Num(ask(talents.GetActiveConfigID))
        end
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

                local out, any = {}, false
                for place = 1, #ids do
                    out[place] = byGroup[ids[place]] or 0
                    if out[place] > 0 then any = true end
                end
                if any or not inspected then return out end
            end
        end
    end
    local count = Core.Num(ask(_G.GetNumTalentTabs, inspected)) or 0
    if count < 1 then return nil end
    local out = {}
    for tab = 1, min(count, 5) do

        local a, _, c, _, e = ask(_G.GetTalentTabInfo, tab, inspected)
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

function Score.InspectedSpec(class, role)
    local list = Rules.specs[class]
    if not list then return nil end
    local points = treePoints(true)
    local best, most = nil, 0
    for tree = 1, #(points or {}) do
        if points[tree] > most then best, most = tree, points[tree] end
    end
    if not best then return nil end
    for i = 1, #list do
        for _, tree in pairs(list[i].trees or {}) do
            if tree == best and list[i].role == role then return i end
        end
    end
    return specOfTree(list, best)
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
Core.On("ACTIVE_COMBAT_CONFIG_CHANGED", talentsChanged)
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
