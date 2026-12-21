local ADDON, ns = ...

local type, pairs, next, tonumber, tostring, pcall = type, pairs, next, tonumber, tostring, pcall
local floor, max, min, huge = math.floor, math.max, math.min, math.huge
local sort, remove, insert = table.sort, table.remove, table.insert

local Core = ns.Core

local Ranking = {}
ns.Ranking = Ranking

Ranking.rowCap = 40
Ranking.futureCap = 20
Ranking.nextLevels = 5
Ranking.memoCap = 4000
Ranking.warmDelay = 1.5

local JOB = "ranking"
local RELIC_FIRST = 1e9
local DISPLAY_ONLY = { perSlot = true, upgradeOnly = true }
local CAPPED = { "hit", "spellHit", "expertise", "def" }
local HANDS = { MAIN1H = true, MAIN2H = true, OFF = true }

local wired = false
local Rules, Stats, Outfit, Score, Compare, Sources, Catalog

local results = {}
local queue, queued = {}, {}
local running, mode, current = false, nil, nil
local memo, memoCount = {}, 0

local kindNow, kindNext = {}, {}
local primaryCache = {}
local lastOutfit
local toTell = {}
local bagRev = 0
local counts = { builds = 0, evaluated = 0, patches = 0, starts = 0 }
local again, whyNow = {}, nil
local settleTimer = false
local groupOfSlot

local kick, schedule

local function viewedClass() return ns.viewClass or ns.player.class end

local function tellNow()
    local list = toTell
    toTell = {}
    for _, result in pairs(list) do Core.Tell("ranking", result.spec, result.group) end
end

local function announce(result)
    toTell[result.key] = result
    Core.Defer("ranking.tell", tellNow)
end

local function windowOpen()
    local all = ns.Widgets and ns.Widgets.windows
    if type(all) ~= "table" then return false end
    for _, win in pairs(all) do
        if type(win) == "table" and win.open then return true end
    end
    return false
end

local function validSpec(spec)
    spec = Core.Num(spec)
    local class = viewedClass()
    if spec and class and Rules.Spec(class, spec) then return spec end
    return nil
end

local function defaultSpec()
    if ns.viewClass then return 1 end
    return (Score.Active())
end

local function resultOf(spec, groupKey, make)
    local bySpec = results[spec]
    if not bySpec then
        if not make then return nil end
        bySpec = {}
        results[spec] = bySpec
    end
    local result = bySpec[groupKey]
    if not result and make then
        result = { key = spec .. ":" .. groupKey, spec = spec, group = groupKey, rows = {}, held = {}, quiet = {}, keys = {},
            ties = {},
            full = true, token = 0, pending = 0, complete = false, stale = false, state = {} }
        bySpec[groupKey] = result
    end
    return result
end

local function forgetMemo()
    if memoCount > 0 then memo, memoCount = {}, 0 end
    if next(kindNow) ~= nil then kindNow = {} end
    if next(kindNext) ~= nil then kindNext = {} end
    if next(primaryCache) ~= nil then primaryCache = {} end
end

local function primaryOf(id)
    local cached = primaryCache[id]
    if cached ~= nil then return cached or nil end
    local src = Sources.Primary(id)
    primaryCache[id] = src or false
    return src
end

local function forgetKind(id)
    for _, known in pairs(kindNow) do known[id], known[-id] = nil, nil end
    for _, known in pairs(kindNext) do known[id], known[-id] = nil, nil end
end

local function signature(spec)
    local class = viewedClass()
    local profile = class and Score.Profile(class, spec, ns.player.level)
    if not profile then return "" end
    local base = Score.Base(profile)
    return tostring(profile.power) .. "|" .. tostring(profile.scale) .. "|" .. tostring(profile.level) .. "|"
        .. tostring(profile.assumed) .. "|" .. tostring(profile.caps and profile.caps.preset or "") .. "|"
        .. tostring(profile.survScale or 1) .. "|" .. tostring(base.hit) .. "|" .. tostring(base.spellHit) .. "|"
        .. tostring(base.expertise) .. "|" .. tostring(base.defense) .. "|" .. tostring(base.known)
end

local function outdate(result)
    result.token = result.token + 1
    result.full, result.dirty, result.patching = true, nil, nil
    if result.built and not result.stale then
        if whyNow then
            again[whyNow] = (again[whyNow] or 0) + 1
            whyNow = nil
        end
        result.stale, result.complete = true, false

        result.ranks = nil
        local rows = result.rows
        for i = 1, #rows do rows[i].rank, rows[i].bis = nil, nil end
        rows = result.future
        for i = 1, rows and #rows or 0 do rows[i].rank, rows[i].bis = nil, nil end
        announce(result)
    end
end

local function outdateAll()
    for _, bySpec in pairs(results) do
        for _, result in pairs(bySpec) do outdate(result) end
    end
end

local function eachResult(fn, a, b)
    for _, bySpec in pairs(results) do
        for _, result in pairs(bySpec) do fn(result, a, b) end
    end
end

local function checkStamp()
    local stamp = Score.Stamp()
    local sigs = {}
    for spec, bySpec in pairs(results) do
        for _, result in pairs(bySpec) do
            if result.built and result.stamp ~= stamp then
                local sig = sigs[spec]
                if sig == nil then
                    sig = signature(spec)
                    sigs[spec] = sig
                end
                if sig == result.sig then result.stamp = stamp else outdate(result) end
            end
        end
    end
end

local function hasCappedOrSet(rec)
    if not rec then return false end
    if rec.setID then return true end
    local stats = rec.stats
    if stats then
        for i = 1, #CAPPED do
            if (stats[CAPPED[i]] or 0) ~= 0 then return true end
        end
    end
    return false
end

local function outfitChanged(slots)
    local old, new = lastOutfit, Outfit.Worn()
    lastOutfit = new
    local all = type(slots) ~= "table" or #slots == 0 or old == nil or next(new.loading) ~= nil
    local touched = {}
    if not all then
        for i = 1, #slots do
            local slot = slots[i]
            if hasCappedOrSet(old.items[slot]) or hasCappedOrSet(new.items[slot]) or old.loading[slot] then
                all = true
                break
            end
            local keys = groupOfSlot[slot]
            if keys then
                for j = 1, #keys do touched[keys[j]] = true end
            end
        end
    end
    for _, bySpec in pairs(results) do
        for groupKey, result in pairs(bySpec) do
            if all or touched[groupKey] then
                outdate(result)
            elseif result.built and not result.full then
                result.gen = new.gen
            end
        end
    end
    Core.Defer("ranking.stamp", checkStamp)
end

local function isCandidateOf(result, id)
    return result.held[id] == true or result.quiet[id] == true or result.keys[id] ~= nil
        or (result.ids ~= nil and result.ids[id] == true)
end

local function touchItem(result, id, always)
    if not result then return false end
    local onIt = current ~= nil and current.key == result.key

    if result.full and not onIt then return false end

    if not always and not (onIt and result.making) and not isCandidateOf(result, id) then return false end
    result.dirty = result.dirty or {}
    result.dirty[id] = true
    schedule(result.spec, result.group, 4, false)
    return true
end

local function itemChanged(id, always)
    id = Core.Num(id)
    if not id then
        forgetMemo()
        return outdateAll()
    end
    forgetKind(id)
    local entry = Catalog.Get(id)
    if not entry then return end
    local any = false
    for _, bySpec in pairs(results) do
        if touchItem(bySpec[entry.group], id, always) then any = true end
        if entry.loc == "INVTYPE_WEAPON" and entry.group ~= "OFF" and touchItem(bySpec.OFF, id, always) then any = true end
    end
    if any then kick() end
end

local function sourcesChanged(id)
    id = Core.Num(id)
    if not id then
        forgetMemo()
        return outdateAll()
    end
    if memo[id] ~= nil then
        memo[id] = nil
        memoCount = memoCount - 1
    end
    primaryCache[id] = nil
    itemChanged(id, true)
end

local function invalidate(reason, arg)
    if reason == "item" then
        itemChanged(arg)
    elseif reason == "outfit" then
        outfitChanged(arg)
    elseif reason == "sources" then
        sourcesChanged(arg)
    elseif reason == "filters" then
        if DISPLAY_ONLY[arg] then return end
        forgetMemo()
        outdateAll()
    elseif reason == "class-view" then

        eachResult(function(result) result.token = result.token + 1 end)
        results, queue, queued = {}, {}, {}
        forgetMemo()
    else
        if reason == "language" then
            if next(primaryCache) ~= nil then primaryCache = {} end
        else
            forgetMemo()
        end
        outdateAll()
    end
end

function Ranking.Invalidate(reason, arg)
    if not wired then return end
    whyNow = type(reason) == "string" and reason or nil
    invalidate(reason, arg)
    whyNow = nil
end

local function context(spec, priority, wantNext)
    local player = ns.player
    local class = viewedClass()
    local level = player.level or 1
    local lo, hi
    if ns.Options and ns.Options.Range then lo, hi = ns.Options.Range() end
    if not (lo and hi) then lo, hi = max(1, level - 10), level end
    local ctx = {
        spec = spec, class = class, other = ns.viewClass ~= nil, level = level, lo = lo, hi = hi,
        sourceLevel = min(level, hi), priority = priority or 4, next = wantNext and true or false,
        outfit = Outfit.Worn(), db = ns.db,
        profile = Score.Profile(class, spec, level),
    }

    ctx.upper = min(hi, level)
    if ctx.next then ctx.upper = max(hi, level + Ranking.nextLevels) end

    local heaviest = Rules.Armor(class, level) or 0
    local chosen = type(ctx.db.armorMaterials) == "table" and ctx.db.armorMaterials[class] or nil
    if type(chosen) == "table" then
        for kind = 1, heaviest do
            if chosen[kind] == false then
                ctx.kinds, ctx.heaviest = chosen, heaviest
                break
            end
        end
    end
    return ctx
end

local function passesSources(ctx, id)
    local known = memo[id]
    if known ~= nil then return known end
    local ok = Sources.ItemAllowed(nil, id, ctx.sourceLevel) and true or false
    if ok and ctx.db.mobCut then
        local creature = Sources.Levels(id)
        if creature and creature > ctx.hi + 8 then
            local rows = Sources.Of(id)
            local craft, quest = false, false
            for i = 1, rows and #rows or 0 do
                local kind = rows[i].kind
                if kind == "craft" then craft = true elseif kind == "quest" then quest = true end
            end
            if not ((craft and ctx.db.crafting) or (quest and ctx.db.quests)) then ok = false end
        end
    end
    if memoCount >= Ranking.memoCap then forgetMemo() end
    memo[id] = ok
    memoCount = memoCount + 1
    return ok
end

local waiting={}
local function retryLocal(id,token)
    if waiting[id]~=token then return end
    local rec,state=Stats.Item(id)
    token.tries=token.tries+1
    if state=="loading" and token.tries<3 then
        Core.Later(0.5,function() retryLocal(id,token) end)
        return
    end
    if state=="loading" then token.state="silent" else waiting[id]=nil end
    Core.Tell("item",id,rec~=nil,token)
end
function Ranking.ReadLocal(id,priority)
    local entry=waiting[id]
    if entry then return nil,entry.state end
    local rec,state=Stats.Item(id,priority)
    if not rec and state=="loading" then
        local token={tries=1,state=state}
        waiting[id]=token
        Core.Later(0.5,function() retryLocal(id,token) end)
    end
    return rec,state
end

local function waitFor(state)
    if state == "loading" then return "held" end
    if state == "silent" then return "silent" end
    return nil
end

local function classifyNow(ctx, groupKey, id, extra)
    local entry = Catalog.Get(id)
    if not entry then return nil end
    local loc = entry.loc
    if extra then
        if loc ~= "INVTYPE_WEAPON" then return nil end
    elseif entry.group ~= groupKey then
        return nil
    end
    local req, ilvl, quality = entry.req, entry.ilvl, entry.quality
    if entry.noFacts then
        local rec, state = Ranking.ReadLocal(id, ctx.priority)
        if not rec then return waitFor(state), true end
        req, ilvl, quality = rec.req, rec.ilvl, rec.quality
    end
    req, ilvl = req or 0, ilvl or 0
    local kind
    if req > ctx.level then
        if not (ctx.next and req <= ctx.upper) then return nil end
        kind = "future"
    elseif req > 0 then
        if req < ctx.lo or req > ctx.hi then return nil end
        kind = "now"
    elseif ilvl <= ctx.hi + 10 and ilvl >= ctx.hi - 2 then
        kind = "now"
    else
        return nil
    end
    if not (quality and type(ctx.db.qual) == "table" and ctx.db.qual[quality]) then return nil end

    local at = max(ctx.level, req)
    local ok, reason = Catalog.Usable(entry, ctx.class, at)
    if ok == nil then

        local rec, state = Ranking.ReadLocal(id, ctx.priority)
        if not rec then return waitFor(state), true end
        ok, reason = Catalog.Usable(entry, ctx.class, at)
        if ok == nil then return nil, true end
    end
    local blocked = false
    if ok == false then
        if reason == "level" and kind == "now" and ctx.next
            and Catalog.Usable(entry, ctx.class, ctx.level + Ranking.nextLevels) == true then
            kind = "future"
        elseif reason == "class" and ctx.db.classFilter == false
            and Rules.Wearable(ctx.class, at, loc, entry.classID, entry.subID) == true then
            blocked = true
        else
            return nil
        end
    end
    if loc == "INVTYPE_RELIC" and not ctx.profile.relics[id] then return nil, true end
    if ctx.kinds and entry.classID == Rules.ITEM_CLASS.ARMOR and Rules.armorLocs[loc] then
        local sub = entry.subID
        if not (type(sub) == "number" and sub >= 1 and sub <= ctx.heaviest and ctx.kinds[sub] ~= false) then return nil end
    end
    if not passesSources(ctx, id) then return nil, loc == "INVTYPE_RELIC" end
    return blocked and "blocked" or kind, loc == "INVTYPE_RELIC"
end

local function classify(ctx, groupKey, id, extra)
    local byGroup = ctx.next and kindNext or kindNow
    local known = byGroup[groupKey]
    if not known then
        known = {}
        byGroup[groupKey] = known
    end
    local key = extra and -id or id
    local kind = known[key]
    if kind ~= nil then return kind or nil end
    local open
    kind, open = classifyNow(ctx, groupKey, id, extra)
    if not open then known[key] = kind or false end
    return kind
end

local askOpts = {}

local function compare(ctx, key, slot)
    askOpts.spec, askOpts.priority, askOpts.slot = ctx.spec, ctx.priority, slot
    if ctx.other then
        askOpts.class, askOpts.level = ctx.class, ctx.level
    else
        askOpts.class, askOpts.level = nil, nil
    end
    return Compare.Item(key, askOpts)
end

local function spare(ctx, id)
    local ok, have = pcall(C_Item.GetItemCount, id, true)
    have = ok and Core.Num(have) or 0
    if have <= 0 then return false end
    local worn = 0
    if not ctx.other then
        for _, wornID in pairs(ctx.outfit.ids) do
            if wornID == id then worn = worn + 1 end
        end
    end
    return have > worn
end

local function sortValue(ctx, rec)
    local chosen = ctx.sortKeys
    if not chosen then return nil end
    local total = 0
    for i = 1, #chosen do
        local keys, best = chosen[i], 0
        for j = 1, #keys do
            local value = keys[j] == "dps" and (rec.dps or 0) or (rec.stats[keys[j]] or 0)
            if value > best then best = value end
        end
        total = total + best
    end
    return total
end

local function tieOf(row)
    return (row.ready and 0 or 1) * 2199023255552 + (row.owned and 0 or 1) * 1099511627776
        + min(row.req or 0, 255) * 4194304 + row.id
end

local function evaluate(ctx, groupKey, id, kind)
    counts.evaluated = counts.evaluated + 1
    local group = Rules.Group(groupKey)
    local outfit = ctx.outfit
    local wornSlot, wornNear = nil, false
    if not ctx.other then
        for i = 1, #group.slots do
            if outfit.ids[group.slots[i]] == id then
                wornSlot = group.slots[i]
                break
            end
        end

        if not wornSlot and HANDS[groupKey] and (outfit.ids[16] == id or outfit.ids[17] == id) then wornNear = true end
    end
    local key = id
    if wornSlot and outfit.items[wornSlot] then key = outfit.items[wornSlot].link or id end
    if key==id then
        local localRecord,status=Ranking.ReadLocal(id,ctx.priority)
        if not localRecord then return nil,status end
    end
    local result, state = compare(ctx, key, wornSlot)
    if not result then return nil, (state == "loading" or state == "silent") and state or "skip" end

    local best, classBlocked
    for i = 1, #result.options do
        local option = result.options[i]
        if option.group == groupKey then
            if option.blocked then
                if option.blocked == "class" then classBlocked = option end
            elseif not best or option.delta > best.delta then
                best = option
            end
        end
    end
    local rec = result.item
    if ctx.profile and ctx.profile.role == "tank" and Rules.notTankItems and Rules.notTankItems[id] then
        return nil, "skip"
    end
    local future = kind == "future"
    if kind == "blocked" then
        if not classBlocked then return nil, "skip" end
        best = nil
    elseif not best then
        return nil, "skip"
    else
        if not future and not result.ready then
            if not ctx.next then return nil, "skip" end
            future = true
        end
        if future and result.level > ctx.upper then return nil, "skip" end
    end

    local row = {
        id = id, link = rec.link or Stats.Link(id, rec.name, rec.quality),
        name = rec.name, quality = rec.quality, icon = rec.icon, req = rec.req or 0,
        group = groupKey, option = best or classBlocked, spec = ctx.spec, gen = outfit.gen, level = result.level,
        ready = result.ready and true or false, future = future or nil, relic = result.relic,
        worn = wornSlot ~= nil, owned = spare(ctx, id),
        partial = ((best and best.partial) or result.partial) and true or false,
        unscored = result.unscored and true or false,
    }
    row.sortVal = sortValue(ctx, rec)
    if not best then
        row.blocked, row.order = "class", -huge
    elseif ctx.other then
        row.score, row.order = best.score, best.score
    else
        row.score, row.prior, row.delta, row.percent = best.score, best.prior, best.delta, best.percent
        row.order = best.delta
        local empty = #best.old == 0
        if row.worn or (wornNear and not row.owned) then
            row.upgrade = false
        elseif row.relic then
            row.upgrade = empty or (result.relicWorn ~= nil and row.relic < result.relicWorn)
        elseif empty then
            row.upgrade = best.score > 0
        else
            row.upgrade = best.delta > best.prior * Rules.margin.pct + Rules.margin.abs
        end
    end
    if row.relic and best then row.order = RELIC_FIRST - row.relic end
    row.tie = tieOf(row)
    return row
end

local function wornOf(ctx, groupKey)
    local list, prior = {}, {}
    if ctx.other then return list, prior, 0 end
    local group = Rules.Group(groupKey)
    local weakest
    for i = 1, #group.slots do
        local slot = group.slots[i]
        local rec = ctx.outfit.items[slot]
        local worth = 0
        if rec then
            list[#list + 1] = rec
            local result = compare(ctx, rec.link or rec.id, slot)
            local option = result and result.options[1]
            if option and option.prior then worth = option.prior end
        end
        prior[slot] = worth
        if not weakest or worth < weakest then weakest = worth end
    end
    return list, prior, weakest or 0
end

local function usualOrder(a, b)
    if a.order ~= b.order then return a.order > b.order end
    return a.tie < b.tie
end

local function statOrder(a, b)
    if a.sortVal ~= b.sortVal then return a.sortVal > b.sortVal end
    return usualOrder(a, b)
end

local function cut(rows, cap, keepOwn)
    local count = #rows
    if count <= cap then return end
    local kept = cap
    for i = cap + 1, count do
        local row = rows[i]
        rows[i] = nil
        if keepOwn and (row.worn or row.owned) then
            kept = kept + 1
            rows[kept] = row
        end
    end
end

local rankIDs = {}
local rankKeys, rankTies

local function byKey(a, b)
    local ka, kb = rankKeys[a], rankKeys[b]
    if ka ~= kb then return ka > kb end
    return rankTies[a] < rankTies[b]
end

local function place(result, row)
    if not result.complete then
        row.rank, row.bis = nil, nil
        return
    end
    local rank = result.ranks[row.id]
    row.rank = rank
    if rank and not row.future then
        local slots = result.slots
        row.bis = (rank <= slots and 2) or (rank <= slots + 2 and 1) or nil
    else
        row.rank, row.bis = nil, nil
    end
end

local function settle(result, ctx)
    local rows, future = result.rows, result.future
    local order = ctx.sortKeys and statOrder or usualOrder
    sort(rows, order)
    cut(rows, Ranking.rowCap, true)
    for i = 1, #rows do
        local row = rows[i]
        if row.source == nil then row.source = primaryOf(row.id) end
    end
    if future then
        sort(future, order)
        cut(future, Ranking.futureCap, false)
        for i = 1, #future do
            local row = future[i]
            if row.source == nil then row.source = primaryOf(row.id) end
        end
    end
    local pending = 0
    for _ in pairs(result.held) do pending = pending + 1 end
    result.pending = pending
    local state = Catalog.State()
    result.complete = pending == 0 and (ctx.other or next(ctx.outfit.loading) == nil)
        and (state == "ready" or state == "empty")
    if result.complete then
        local n = 0
        for id in pairs(result.keys) do
            n = n + 1
            rankIDs[n] = id
        end
        for i = #rankIDs, n + 1, -1 do rankIDs[i] = nil end
        rankKeys, rankTies = result.keys, result.ties
        sort(rankIDs, byKey)
        local ranks = {}
        for i = 1, n do ranks[rankIDs[i]] = i end
        result.ranks = ranks
    else
        result.ranks = nil
    end
    for i = 1, #rows do place(result, rows[i]) end
    local merged
    if future then
        merged = {}
        for i = 1, #rows do merged[i] = rows[i] end
        for i = 1, #future do
            place(result, future[i])
            merged[#merged + 1] = future[i]
        end
        sort(merged, order)
    end
    result.merged = merged
    result.bagRev = bagRev
    result.rev = (result.rev or 0) + 1
    local ids = {}
    for i = 1, #rows do ids[rows[i].id] = true end
    for i = 1, future and #future or 0 do ids[future[i].id] = true end
    result.ids = ids
end

local function setRow(result, row, worth)
    local id = row.id
    if row.future then
        result.future[#result.future + 1] = row
        return
    end
    if row.worn and worth then
        row.order = (worth.prior[row.option.slot] or 0) - worth.weakest
        if row.relic then row.order = RELIC_FIRST - row.relic end
    end
    result.rows[#result.rows + 1] = row
    if not row.blocked and (row.relic or (row.score or 0) > 0) then
        result.keys[id], result.ties[id] = row.order, row.tie
    end
end

local function sortKeysOf(db)
    local chosen = type(db.sortStats) == "table" and next(db.sortStats) ~= nil and db.sortStats or nil
    if not chosen then return nil end
    local keys = {}
    for i = 1, #Rules.sortStats do
        local entry = Rules.sortStats[i]
        if chosen[entry.key] then keys[#keys + 1] = entry.stats end
    end
    return #keys > 0 and keys or nil
end

local function reqOf(id)
    if Catalog.ReqOf then return Catalog.ReqOf(id) or 0 end
    return (Catalog.Facts(id)) or 0
end

local function firstAt(list, level)
    local lo, hi = 1, #list
    while lo <= hi do
        local mid = floor((lo + hi) / 2)
        if reqOf(list[mid]) < level then lo = mid + 1 else hi = mid - 1 end
    end
    return lo
end

local function walk(job, result, token, ctx, list, extra, take)
    if not list then return true end
    local count = #list
    local steps = 0

    local i = 1
    while i <= count and reqOf(list[i]) <= 0 do
        local heavy = take(list[i], extra)
        steps = steps + (heavy and 4 or 1)
        if steps >= 4 then
            steps = 0
            job:Pause()
            if result.token ~= token then return false end
        end
        i = i + 1
    end
    i = max(i, firstAt(list, ctx.lo))
    while i <= count do
        local id = list[i]
        if reqOf(id) > ctx.upper then break end
        local heavy = take(id, extra)
        steps = steps + (heavy and 4 or 1)
        if steps >= 4 then
            steps = 0
            job:Pause()
            if result.token ~= token then return false end
        end
        i = i + 1
    end
    if steps > 0 then
        job:Pause()
        if result.token ~= token then return false end
    end
    return true
end

local function finish(result, ctx, token, wantNext)
    result.built, result.full, result.stale = true, false, false
    result.gen, result.slots = ctx.outfit.gen, #Rules.Group(result.group).slots
    result.stamp, result.sig = Score.Stamp(), signature(result.spec)
    result.hasNext = wantNext
    settle(result, ctx)
    announce(result)
end

local function buildNow(job, result, task)
    local token = result.token
    local spec, groupKey = result.spec, result.group
    local wantNext = result.wantNext and true or false
    result.dirty = nil
    local ctx = context(spec, task.priority, wantNext)
    ctx.sortKeys = sortKeysOf(ctx.db)
    lastOutfit = lastOutfit or ctx.outfit
    counts.builds = counts.builds + 1

    local rows, future, keys, ties, held, quiet = {}, wantNext and {} or nil, {}, {}, {}, {}
    local fresh = { rows = rows, future = future or {}, keys = keys, ties = ties }
    local wornList, prior, weakest = wornOf(ctx, groupKey)
    local worth = { prior = prior, weakest = weakest }
    local function take(id, extra)
        local kind = classify(ctx, groupKey, id, extra)
        if kind == "held" then
            held[id] = true
        elseif kind == "silent" then
            quiet[id] = true
        elseif kind then
            local row, state = evaluate(ctx, groupKey, id, kind)
            if row then
                setRow(fresh, row, worth)
            elseif state == "loading" then
                held[id] = true
            elseif state == "silent" then
                quiet[id] = true
            end
            return true
        end
        return false
    end
    local state = Catalog.State()
    if state == "ready" then
        if not walk(job, result, token, ctx, Catalog.Ids(groupKey), false, take) then return false end
        if groupKey == "OFF" and (Outfit.DualWield(ctx.class, ctx.level)
            or (wantNext and Outfit.DualWield(ctx.class, ctx.level + Ranking.nextLevels))) then
            if not walk(job, result, token, ctx, Catalog.Ids("MAIN1H"), true, take) then return false end
        end
    end

    if result.token ~= token or (not ctx.other and Outfit.Worn() ~= ctx.outfit) then return false end
    job:Pause()
    if result.token ~= token or (not ctx.other and Outfit.Worn() ~= ctx.outfit) then return false end

    result.rows, result.future, result.keys, result.ties, result.held = rows, future, keys, ties, held
    result.quiet = quiet
    result.worn = wornList
    finish(result, ctx, token, wantNext)
    return true
end

local function build(job, result, task)
    result.making = true
    local done = buildNow(job, result, task)
    result.making = nil
    return done
end

local function patch(job, result, task)
    local token = result.token
    local dirty = result.dirty
    result.dirty = nil
    result.patching = dirty
    local ctx = context(result.spec, task.priority, result.hasNext)
    ctx.sortKeys = sortKeysOf(ctx.db)
    if not ctx.other and ctx.outfit.gen ~= result.gen then
        result.full, result.patching = true, nil
        return false
    end
    counts.patches = counts.patches + 1
    local _, prior, weakest = wornOf(ctx, result.group)
    local worth = { prior = prior, weakest = weakest }
    result.future = result.future or (result.hasNext and {} or nil)
    for id in pairs(dirty) do
        for _, rows in pairs({ result.rows, result.future or false }) do
            if rows then
                for i = #rows, 1, -1 do
                    if rows[i].id == id then remove(rows, i) end
                end
            end
        end
        result.keys[id], result.ties[id], result.held[id], result.quiet[id] = nil, nil, nil, nil
        local entry = Catalog.Get(id)
        local extra = result.group == "OFF" and entry ~= nil and entry.group ~= "OFF"
        local kind = classify(ctx, result.group, id, extra)
        if kind == "held" then
            result.held[id] = true
        elseif kind == "silent" then
            result.quiet[id] = true
        elseif kind then
            local row, state = evaluate(ctx, result.group, id, kind)
            if row then
                if row.future and not result.future then
                    row = nil
                else
                    setRow(result, row, worth)
                end
            elseif state == "loading" then
                result.held[id] = true
            elseif state == "silent" then
                result.quiet[id] = true
            end
        end
        job:Pause()
        if result.token ~= token then
            result.patching = nil
            return false
        end
    end
    result.patching = nil
    job:Pause()
    if result.token ~= token then return false end
    settle(result, ctx)
    announce(result)
    return true
end

local function needsWork(result)
    return (result.full or result.dirty ~= nil or (result.wantNext and not result.hasNext)) and true or false
end

local function work(job)
    while true do
        local task = remove(queue, 1)
        if not task then break end
        queued[task.key] = nil
        local result = resultOf(task.spec, task.group, false)
        if result and needsWork(result) then
            current = task
            local done
            if result.full or (result.wantNext and not result.hasNext) then
                done = build(job, result, task)
            else
                done = patch(job, result, task)
            end
            current = nil
            if needsWork(result) and not queued[task.key] then

                queued[task.key] = task
                queue[#queue + 1] = task
                if not done then job:Pause(0) end
            end
        end
    end
    running = false
end

function kick()
    if #queue == 0 and not running then return false end
    local state = Catalog.State()
    if state == "idle" then state = Catalog.Ensure() end
    if state ~= "ready" and state ~= "empty" then return false end

    if not Sources.Ready() then
        Sources.Prepare()
        return false
    end

    if not windowOpen() and not Sources.Settled() then
        if not settleTimer then
            settleTimer = true
            Core.Later(0.5, function()
                settleTimer = false
                kick()
            end)
        end
        return false
    end
    local wanted = windowOpen() and "slow" or "pause"
    if running and mode == wanted then return true end
    if running and current and not queued[current.key] then

        local result = resultOf(current.spec, current.group, false)
        if result and result.patching then
            local dirty = result.dirty or {}
            for id in pairs(result.patching) do dirty[id] = true end
            result.dirty, result.patching = dirty, nil
        end
        queued[current.key] = current
        insert(queue, 1, current)
    end
    current = nil
    if #queue == 0 then
        running = false
        return false
    end
    running, mode = true, wanted
    counts.starts = counts.starts + 1
    Core.Job(JOB, work, { combat = wanted })
    return true
end

function schedule(spec, groupKey, priority, front)
    local result = resultOf(spec, groupKey, true)
    if not needsWork(result) then return false end
    local task = queued[result.key]
    if task then
        if priority < task.priority then task.priority = priority end
        if front and queue[1] ~= task then
            for i = 1, #queue do
                if queue[i] == task then
                    remove(queue, i)
                    break
                end
            end
            insert(queue, 1, task)
        end
        return true
    end
    if current and current.key == result.key then return true end
    task = { key = result.key, spec = spec, group = groupKey, priority = priority }
    queued[result.key] = task
    if front then insert(queue, 1, task) else queue[#queue + 1] = task end
    return true
end

local function refresh(result)
    if result.built and not result.full and result.stamp ~= Score.Stamp() then
        if signature(result.spec) == result.sig then result.stamp = Score.Stamp() else outdate(result) end
    end
end

function Ranking.Want(spec, groupKey, view)
    if not wired or not ns.player.class then return false end
    spec = validSpec(spec) or (spec == nil and defaultSpec()) or nil
    if not spec then return false end
    local scheduled = false
    local first = type(groupKey) == "string" and Rules.Group(groupKey) and groupKey or nil
    if first then
        local result = resultOf(spec, first, true)
        if view == "next" then result.wantNext = true end
        refresh(result)
        scheduled = schedule(spec, first, 2, true)
    end
    for i = 1, #Rules.groups do
        local key = Rules.groups[i].key
        if key ~= first then
            local result = resultOf(spec, key, true)
            refresh(result)
            if schedule(spec, key, 4, false) then scheduled = true end
        end
    end
    kick()
    return scheduled
end

local NOTHING = { complete = false, pending = 0, building = false, stale = false, rev = 0 }

local function stateOf(result)
    local state = result.state
    local waits = queued[result.key] ~= nil or (current ~= nil and current.key == result.key)
    state.complete = result.complete and not result.stale and not waits
    state.pending, state.stale, state.gen, state.rev = result.pending, result.stale, result.gen, result.rev or 0
    state.building = waits or needsWork(result)
    return state
end

local function ownedAgain(result)
    if result.bagRev == bagRev then return end
    result.bagRev = bagRev
    local ctx = { other = ns.viewClass ~= nil, outfit = Outfit.Worn() }
    local ids = ctx.outfit.ids
    local again = false
    for _, rows in pairs({ result.rows, result.future or false }) do
        for i = 1, rows and #rows or 0 do
            local row = rows[i]
            local owned = spare(ctx, row.id)
            if owned ~= row.owned then
                row.owned = owned

                if HANDS[result.group] and not ctx.other and (ids[16] == row.id or ids[17] == row.id)
                    and touchItem(result, row.id, true) then
                    again = true
                end
            end
        end
    end
    if again then kick() end
end

function Ranking.Get(spec, groupKey, view)
    if not wired or not ns.player.class then return nil, NOTHING end
    spec = validSpec(spec) or (spec == nil and defaultSpec()) or nil
    if not spec or type(groupKey) ~= "string" or not Rules.Group(groupKey) then return nil, NOTHING end
    local result = resultOf(spec, groupKey, true)
    if view == "next" then result.wantNext = true end
    refresh(result)
    if needsWork(result) and schedule(spec, groupKey, 2, true) then kick() end
    if not result.built then return nil, stateOf(result) end
    ownedAgain(result)
    if view == "next" and result.merged then return result.merged, stateOf(result) end
    return result.rows, stateOf(result)
end

function Ranking.Peek(spec, groupKey)
    if not wired or not ns.player.class then return nil, NOTHING end
    spec = validSpec(spec) or (spec == nil and defaultSpec()) or nil
    if not spec or type(groupKey) ~= "string" then return nil, NOTHING end
    local result = resultOf(spec, groupKey, false)
    if not result then return nil, NOTHING end
    refresh(result)
    if not result.built then return nil, stateOf(result) end
    return result.rows, stateOf(result)
end

local function groupOfItem(id)
    local key = Catalog.GroupOf(id)
    if key then return key end
    local entry = Catalog.Get(id)
    return entry and entry.group or nil
end

function Ranking.Rank(spec, id)
    if not wired or not ns.player.class then return nil, false end
    spec = validSpec(spec) or (spec == nil and defaultSpec()) or nil
    id = Core.Num(id)
    if not spec or not id then return nil, false end
    local groupKey = groupOfItem(id)
    if not groupKey then return nil, false end
    local result = resultOf(spec, groupKey, false)
    if result then refresh(result) end
    if not result or needsWork(result) then

        if not Core.InCombat() and schedule(spec, groupKey, 3, false) then kick() end
        return nil, false
    end
    if not result.complete or result.stale or not result.ranks then return nil, false end
    local rank = result.ranks[id] or 0
    local bis
    if rank > 0 then bis = (rank <= result.slots and 2) or (rank <= result.slots + 2 and 1) or nil end
    return rank, true, bis
end

local function byGain(a, b)
    if a.gain ~= b.gain then return a.gain > b.gain end
    return a.index < b.index
end

function Ranking.Slots(spec)
    local out = {}
    if not wired or not ns.player.class then return out end
    spec = validSpec(spec) or (spec == nil and defaultSpec()) or nil
    if not spec then return out end
    local outfit = ns.viewClass == nil and Outfit.Worn() or nil
    local asked = false
    for i = 1, #Rules.groups do
        local group = Rules.groups[i]
        local result = resultOf(spec, group.key, true)
        refresh(result)
        if schedule(spec, group.key, 4, false) then asked = true end
        local entry = { group = group.key, index = i, gain = 0, worn = {}, complete = false, pending = result.pending }
        if outfit then
            for j = 1, #group.slots do
                local rec = outfit.items[group.slots[j]]
                if rec then entry.worn[#entry.worn + 1] = rec end
            end
        end
        if result.built then
            entry.complete = stateOf(result).complete
            local rows = result.rows
            for j = 1, #rows do
                local row = rows[j]
                if row.upgrade and not row.future and not row.blocked then
                    if not entry.best or row.delta > entry.best.delta then entry.best = row end
                end
            end
            if not entry.best and ns.viewClass and rows[1] and not rows[1].blocked then entry.best = rows[1] end
            entry.gain = entry.best and entry.best.delta or 0
        end
        out[i] = entry
    end
    if asked then kick() end
    sort(out, byGain)
    return out
end

function Ranking.SetViewClass(class)
    if not wired then return false end
    if class == ns.player.class then class = nil end
    if class ~= nil and not (type(class) == "string" and Rules.specs[class]) then return false end
    if ns.viewClass == class then return false end
    ns.viewClass = class
    Core.Tell("class-view", class)
    return true
end

function Ranking.Counts()
    local n, rows = 0, 0
    for _, bySpec in pairs(results) do
        for _, result in pairs(bySpec) do
            n = n + 1
            rows = rows + #result.rows + (result.future and #result.future or 0)
        end
    end
    return { results = n, rows = rows, queued = #queue, builds = counts.builds, evaluated = counts.evaluated,
        patches = counts.patches, starts = counts.starts, memo = memoCount, again = again }
end

Core.Ready(function()
    Rules, Stats, Outfit, Score = ns.Rules, ns.Stats, ns.Outfit, ns.Score
    Compare, Sources, Catalog = ns.Compare, ns.Sources, ns.Catalog
    if not (Rules and Stats and Outfit and Score and Compare and Sources and Catalog) then return end
    groupOfSlot = {}
    for i = 1, #Rules.groups do
        local group = Rules.groups[i]
        for j = 1, #group.slots do
            local slot = group.slots[j]
            groupOfSlot[slot] = groupOfSlot[slot] or {}
            insert(groupOfSlot[slot], group.key)
        end
    end

    groupOfSlot[16] = { "MAIN1H", "MAIN2H", "OFF" }
    groupOfSlot[17] = groupOfSlot[16]
    wired = true

    local function rewarm()
        if type(Ranking.warmDelay) ~= "number" or Core.InCombat() or ns.viewClass ~= nil or windowOpen() then return end
        local spec = defaultSpec()
        local bySpec = spec and results[spec] or nil
        if not bySpec then return end
        for _, result in pairs(bySpec) do
            if result.built and needsWork(result) then
                Ranking.Want(spec)
                return
            end
        end
    end
    local function scheduleRewarm()
        if type(Ranking.warmDelay) ~= "number" or windowOpen() then return end
        Core.Defer("ranking.rewarm", rewarm, 0.5)
    end

    Core.Listen("item", function(_, id, ok, token)
        if id and waiting[id]~=token then waiting[id]=nil end
        Ranking.Invalidate("item", id)
    end)
    Core.Listen("outfit", function(_, slots)
        Ranking.Invalidate("outfit", slots)
        scheduleRewarm()
    end)
    Core.Listen("sources", function(_, id, what)
        if what == "text" then return end
        Ranking.Invalidate("sources", id)
        if id == nil then
            kick()
            scheduleRewarm()
        end
    end)
    Core.Listen("filters", function(_, what) Ranking.Invalidate("filters", what) end)
    Core.Listen("score", function() Ranking.Invalidate("score") end)
    Core.Listen("level", function() Ranking.Invalidate("level") end)
    Core.Listen("language", function() Ranking.Invalidate("language") end)
    Core.Listen("class-view", function() Ranking.Invalidate("class-view") end)
    Core.Listen("catalog", function(_, id)

        if Core.Num(id) then return Ranking.Invalidate("sources", id) end
        Ranking.Invalidate("catalog")
        kick()
    end)
    Core.Listen("job-failed", function(_, key)
        if key ~= JOB then return end

        running, current = false, nil
        kick()
    end)

    local function warm()
        if type(Ranking.warmDelay) ~= "number" then return end
        if Core.InCombat() then return Core.Later(Ranking.warmDelay, warm) end
        if ns.viewClass == nil then Ranking.Want(nil) end
    end
    Core.On("PLAYER_ENTERING_WORLD", function(_, login, reload)
        if (login == true or reload == true) and type(Ranking.warmDelay) == "number" then
            Core.Later(Ranking.warmDelay, warm)
        end
    end)
    local function sheetChanged() Core.Defer("ranking.stamp", checkStamp) end
    Core.On("CHARACTER_POINTS_CHANGED", sheetChanged)
    Core.On("PLAYER_TALENT_UPDATE", sheetChanged)
    Core.On("TRAIT_CONFIG_UPDATED", sheetChanged)
    Core.On("PLAYER_REGEN_ENABLED", function()
        sheetChanged()
        scheduleRewarm()
    end)
    Core.On("BAG_UPDATE_DELAYED", function() bagRev = bagRev + 1 end)
end)
